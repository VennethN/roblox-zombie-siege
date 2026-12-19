--!strict
-- The fryer station, server side (docs/DESIGN.md, "Fryer"; docs/CONTRACT.md, "Stations").
--
-- The cook loads a basket from a frozen bag, drops it into the oil, lifts it at golden (it tips into the
-- hopper by itself when the hopper is free, or with a click later), salts the hopper (hold the shaker), picks
-- a carton, fills it (hold the hopper: the scoop) up to the line, and boxes it for a ticket: the carton goes
-- onto that ticket's serve tray (Tickets.setPart, "Fryer"). One basket makes one carton.
--
-- The "Fryer" remote (every action checks Stations.diner, its arguments and the rate first):
--   "Load"      { Basket, Kind }        put frozen fries of an unlocked Kind in an empty basket the diner owns.
--   "Drop"      { Basket, Kind?, At }   lower it into the oil (an empty basket is loaded with Kind first).
--   "Lift"      { Basket, At }          lift it out; it tips into the hopper half a second later if that's free.
--   "Tip"       { Basket }              tip a lifted basket into the (empty) hopper.
--   "SaltStart" { At } / "SaltStop" { At }   shake salt over the hopper (Cooking.salt of the presses).
--   "Carton"    { Size }                put an empty "S", "M" or "L" carton at the fill spot (replaces one there).
--   "FillStart" { At } / "FillStop" { At }   scoop fries from the hopper into the carton (Cooking.fill).
--   "Box"       { Ticket }              finish: Scoring.FriesResult -> Tickets.setPart(player, ticket, "Fryer",
--                                       result, Scoring.fries(order fries, result), carton) if the ticket needs it.
--   "Trash"     { Basket } or { Hopper = true } or { Carton = true }
-- Feedback goes back on "StationFx" ("Fryer", event, data): "Boxed" { Ticket, Score, Result } and "Say" { Text }.
--
-- State is times only. Live.Fryer.Food holds the food models every client draws with Shared.Cooking:
-- "Fries"..n in basket n (Basket, Kind, DroppedAt, LiftedAt), the hopper's "Pile" (Kind, Cook, Salt: the
-- salt presses as "start:stop,start:" ..., FromBasket, TippedAt) and the "Carton" (Size, Fill: the scoop
-- presses, Kind, Cook). Clients move the baskets between their Up and Down spots themselves (the server never
-- moves them). Live.Fryer.Kit holds invisible click targets: "Basket"..n (attribute Basket, with an
-- ObjectValue "Model" for the world's basket), "Up"..n and "Down"..n (the basket's middle at each spot,
-- sized like it), "Bag_"..kind (Bag), "Hopper", "Salt", "Carton_"..size (Carton) and "Fill" (Role), the
-- world parts linked by an ObjectValue "Target".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Menu = require(Shared.Config.Menu)
local Cooking = require(Shared.Cooking)
local Scoring = require(Shared.Scoring)
local Handles = require(script.Parent.Parent.World.Handles)
local Progression = require(script.Parent.Progression)
local Plots = require(script.Parent.Plots)
local Tickets = require(script.Parent.Tickets)
local Stations = require(script.Parent.Stations)

local Fryer = {}

-- Geometry shared with Controllers/FryerController (keep them the same).
local CARTON: { [string]: Vector3 } = {
	S = Vector3.new(0.8, 0.9, 0.55),
	M = Vector3.new(0.95, 1.1, 0.65),
	L = Vector3.new(1.1, 1.3, 0.75),
}
local WALL = 0.05
local FLOOR = 0.06 -- the carton's bottom
local LINE = 0.82 -- the fill line, as a fraction of the inside height (Fill 1 is on the line)
local HOPPER_BOX = Vector3.new(2.4, 1.0, 1.8)
local FILL_BOX = Vector3.new(1.5, 1.6, 1.2)

local MAX_PRESSES = 24
local MAX_HOLD = 6 -- seconds one press can last (a stuck button stops counting)
local TIP_AFTER = 0.45 -- seconds a lifted basket drains before tipping into a free hopper
local BUCKET = 14
local REFILL = 9

type Press = Cooking.Press
type BasketState = { Kind: string, DroppedAt: number?, LiftedAt: number?, Model: Model }
type HopperState = { Kind: string, Cook: number, Salt: { Press }, Model: Model }
type CartonState = { Size: string, Fill: { Press }, Model: Model }

type Kitchen = {
	Player: Player,
	Diner: Handles.DinerHandles,
	Folder: Folder,
	Kit: Folder,
	Food: Folder,
	Baskets: { [number]: BasketState },
	Spots: { [number]: { Up: CFrame, Down: CFrame, Size: Vector3 } },
	Hopper: HopperState?,
	Carton: CartonState?,
}

type Bucket = { Tokens: number, At: number }

local kitchens: { [Player]: Kitchen } = {}
local buckets: { [Player]: Bucket } = {}
local fxRemote: RemoteEvent? = nil

-------------------------------------------------------------------------------------------------
-- Helpers

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function int(value: any, low: number, high: number): number?
	if typeof(value) ~= "number" or value ~= value or value % 1 ~= 0 or value < low or value > high then
		return nil
	end
	return value
end

local function allow(player: Player): boolean
	local clock = os.clock()
	local bucket = buckets[player]
	if not bucket then
		bucket = { Tokens = BUCKET, At = clock }
		buckets[player] = bucket
	end
	bucket.Tokens = math.min(BUCKET, bucket.Tokens + (clock - bucket.At) * REFILL)
	bucket.At = clock
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

local function fx(player: Player, event: string, data: { [string]: any })
	if fxRemote and player.Parent == Players then
		fxRemote:FireClient(player, "Fryer", event, data)
	end
end

local function say(player: Player, text: string)
	fx(player, "Say", { Text = text })
end

local function encodePresses(presses: { Press }): string
	local out = table.create(#presses) :: { string }
	for index, press in presses do
		out[index] = string.format("%.4f:%s", press.Start, if press.Stop then string.format("%.4f", press.Stop) else "")
	end
	return table.concat(out, ",")
end

-- Closes an open press (at `at`, at most MAX_HOLD after it started). Returns true if one was open.
local function closePress(presses: { Press }, at: number): boolean
	local last = presses[#presses]
	if last and not last.Stop then
		last.Stop = math.clamp(at, last.Start, last.Start + MAX_HOLD)
		return true
	end
	return false
end

-- Presses with any open one counted up to `at` (at most MAX_HOLD long).
local function settled(presses: { Press }, at: number): { Press }
	local out = table.create(#presses) :: { Press }
	for index, press in presses do
		out[index] = { Start = press.Start, Stop = math.min(press.Stop or at, press.Start + MAX_HOLD) }
	end
	return out
end

local function newPart(name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function ownedBaskets(kitchen: Kitchen): number
	return math.min(Plots.baskets(kitchen.Player), #kitchen.Diner.Stations.Fryer.Baskets)
end

-------------------------------------------------------------------------------------------------
-- Food models

-- Fries (sticks) or rings scattered in a box of `size` around `center`. The model's pivot is its invisible
-- PrimaryPart "Root" at `pivot`. Not parented yet: its attributes go on first, so clients get them with it.
local function makeBatch(name: string, kind: string, count: number, center: CFrame, size: Vector3, pivot: CFrame, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = newPart("Root", Enum.PartType.Block, Vector3.new(0.1, 0.1, 0.1), pivot, color, model)
	root.Transparency = 1
	model.PrimaryPart = root
	local item = Menu.get(kind)
	local rings = item ~= nil and item.Shape == "Rings"
	local rng = Random.new()
	for index = 1, count do
		local at = center
			* CFrame.new((rng:NextNumber() - 0.5) * size.X, (rng:NextNumber() - 0.5) * size.Y, (rng:NextNumber() - 0.5) * size.Z)
			* CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.5, 0.5))
		if rings then
			newPart("Bit" .. index, Enum.PartType.Cylinder, Vector3.new(0.12, 0.46, 0.46), at * CFrame.Angles(0, 0, math.pi / 2), color, model)
		else
			newPart("Bit" .. index, Enum.PartType.Block, Vector3.new(0.13, 0.13, rng:NextNumber(0.55, 0.85)), at, color, model)
		end
	end
	return model
end

-- An empty carton standing on `spot` (the model's pivot). Not parented yet.
local function makeCarton(size: string, spot: CFrame): Model
	local dims = CARTON[size] or CARTON.M
	local model = Instance.new("Model")
	model.Name = "Carton"
	local red = Color3.fromRGB(214, 58, 64)
	local cream = Color3.fromRGB(255, 248, 232)
	local gold = Color3.fromRGB(246, 182, 46)
	local x, y, z = dims.X, dims.Y, dims.Z
	newPart("Floor", Enum.PartType.Block, Vector3.new(x, FLOOR, z), spot * CFrame.new(0, FLOOR / 2, 0), red, model)
	newPart("Front", Enum.PartType.Block, Vector3.new(x, y, WALL), spot * CFrame.new(0, y / 2, -z / 2 + WALL / 2), red, model)
	newPart("Back", Enum.PartType.Block, Vector3.new(x, y, WALL), spot * CFrame.new(0, y / 2, z / 2 - WALL / 2), red, model)
	newPart("Left", Enum.PartType.Block, Vector3.new(WALL, y, z - 2 * WALL), spot * CFrame.new(-x / 2 + WALL / 2, y / 2, 0), red, model)
	newPart("Right", Enum.PartType.Block, Vector3.new(WALL, y, z - 2 * WALL), spot * CFrame.new(x / 2 - WALL / 2, y / 2, 0), red, model)
	-- A cream band round the outside, and the fill line inside.
	newPart("BandFront", Enum.PartType.Block, Vector3.new(x + 0.01, 0.14, 0.01), spot * CFrame.new(0, y * 0.38, -z / 2 - 0.004), cream, model)
	newPart("BandBack", Enum.PartType.Block, Vector3.new(x + 0.01, 0.14, 0.01), spot * CFrame.new(0, y * 0.38, z / 2 + 0.004), cream, model)
	local lineY = FLOOR + (y - FLOOR) * LINE
	local inX, inZ = x - 2 * WALL, z - 2 * WALL
	newPart("LineFront", Enum.PartType.Block, Vector3.new(inX, 0.03, 0.012), spot * CFrame.new(0, lineY, -z / 2 + WALL + 0.006), gold, model)
	newPart("LineBack", Enum.PartType.Block, Vector3.new(inX, 0.03, 0.012), spot * CFrame.new(0, lineY, z / 2 - WALL - 0.006), gold, model)
	newPart("LineLeft", Enum.PartType.Block, Vector3.new(0.012, 0.03, inZ), spot * CFrame.new(-x / 2 + WALL + 0.006, lineY, 0), gold, model)
	newPart("LineRight", Enum.PartType.Block, Vector3.new(0.012, 0.03, inZ), spot * CFrame.new(x / 2 - WALL - 0.006, lineY, 0), gold, model)
	model.PrimaryPart = model:FindFirstChild("Floor") :: BasePart
	model.WorldPivot = spot -- (sets the floor's PivotOffset: the carton's pivot is the spot it stands on)
	return model
end

-- The fries in a carton filled to `fill`: a block up to the level and, past the line, a heap on top
-- (what the carton looks like once boxed; the client draws the same while it fills).
local function fillCarton(model: Model, size: string, fill: number, color: Color3)
	local dims = CARTON[size] or CARTON.M
	local spot = model:GetPivot()
	local inside = dims.Y - FLOOR
	local height = math.clamp(fill, 0, 1 / LINE) * inside * LINE
	if height > 0.02 then
		newPart("Fries", Enum.PartType.Block, Vector3.new(dims.X - 2 * WALL - 0.02, height, dims.Z - 2 * WALL - 0.02), spot * CFrame.new(0, FLOOR + height / 2, 0), color, model)
	end
	if fill > 0.9 then
		local rise = math.clamp((fill - 0.9) / 0.35, 0, 1)
		for index = 1, 6 do
			local angle = math.rad(index * 60)
			local stick = spot
				* CFrame.new(math.cos(angle) * dims.X * 0.22, FLOOR + height + 0.12 * rise, math.sin(angle) * dims.Z * 0.2)
				* CFrame.Angles(math.rad(70 + index * 4), angle, math.rad(10 * (index % 3 - 1)))
			newPart("Heap" .. index, Enum.PartType.Block, Vector3.new(0.12, 0.12, 0.55 + 0.25 * rise), stick, color, model)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- The kit: click targets and spots for the client

local function liveOf(diner: Handles.DinerHandles): Instance
	local live = diner.Model:FindFirstChild("Live")
	if live then
		return live
	end
	local folder = Instance.new("Folder")
	folder.Name = "Live"
	folder.Parent = diner.Model
	return folder
end

local function box(name: string, cf: CFrame, size: Vector3, parent: Instance, query: boolean): Part
	local part = newPart(name, Enum.PartType.Block, size, cf, Color3.new(1, 1, 1), parent)
	part.Transparency = 1
	part.CanQuery = query
	return part
end

local function hitbox(name: string, target: BasePart, parent: Instance): Part
	local part = box(name, target.CFrame, target.Size + Vector3.new(0.2, 0.2, 0.2), parent, true)
	local link = Instance.new("ObjectValue")
	link.Name = "Target"
	link.Value = target
	link.Parent = part
	return part
end

-- The middle of a basket at its Up spot, and its size: from its PrimaryPart if it has one (the wire
-- basket), else its bounding box.
local function basketShape(basket: Handles.BasketHandles): (CFrame, Vector3)
	local model = basket.Model
	local cf, size
	if model.PrimaryPart then
		cf, size = model.PrimaryPart.CFrame, model.PrimaryPart.Size
	else
		cf, size = model:GetBoundingBox()
	end
	local relative = model:GetPivot():ToObjectSpace(cf)
	size = Vector3.new(math.clamp(size.X, 0.8, 2.4), math.clamp(size.Y, 0.4, 1.4), math.clamp(size.Z, 0.8, 2.4))
	return basket.Up * relative, size
end

-- Click targets for every basket the diner owns (the third appears with the upgrade).
local function syncBaskets(kitchen: Kitchen)
	local fryer = kitchen.Diner.Stations.Fryer
	local owned = ownedBaskets(kitchen)
	for index, basket in fryer.Baskets do
		local existing = kitchen.Kit:FindFirstChild("Basket" .. index)
		if index <= owned and not existing then
			local ok, middle, size = pcall(basketShape, basket)
			if not ok then
				middle, size = basket.Up, Vector3.new(1.4, 0.7, 1.1)
			end
			local down = basket.Down * basket.Up:ToObjectSpace(middle)
			kitchen.Spots[index] = { Up = middle, Down = down, Size = size }
			local up = box("Up" .. index, middle, size, kitchen.Kit, false)
			up:SetAttribute("Basket", index)
			local low = box("Down" .. index, down, size, kitchen.Kit, false)
			low:SetAttribute("Basket", index)
			local travel = middle:VectorToObjectSpace(down.Position - middle.Position)
			local hit = box(
				"Basket" .. index,
				middle + (down.Position - middle.Position) / 2,
				size + Vector3.new(math.abs(travel.X), math.abs(travel.Y), math.abs(travel.Z)) + Vector3.new(0.2, 0.3, 0.2),
				kitchen.Kit,
				true
			)
			hit:SetAttribute("Basket", index)
			local link = Instance.new("ObjectValue")
			link.Name = "Model"
			link.Value = basket.Model
			link.Parent = hit
		elseif index > owned and existing then
			existing:Destroy()
			for _, name in { "Up" .. index, "Down" .. index } do
				local part = kitchen.Kit:FindFirstChild(name)
				if part then
					part:Destroy()
				end
			end
		end
	end
	kitchen.Folder:SetAttribute("Baskets", owned)
end

local function clear(player: Player)
	local kitchen = kitchens[player]
	if not kitchen then
		return
	end
	kitchens[player] = nil
	kitchen.Folder:Destroy()
end

local function kitchenFor(player: Player, diner: Handles.DinerHandles): Kitchen?
	local existing = kitchens[player]
	if existing and existing.Diner == diner and existing.Folder.Parent ~= nil then
		return existing
	end
	if existing then
		clear(player)
	end
	local fryer = diner.Stations and diner.Stations.Fryer
	if not fryer or not fryer.Baskets or #fryer.Baskets == 0 then
		return nil
	end
	local live = liveOf(diner)
	local stale = live:FindFirstChild("Fryer")
	if stale then
		stale:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Fryer"
	folder:SetAttribute("OwnerId", player.UserId)
	local kit = Instance.new("Folder")
	kit.Name = "Kit"
	kit.Parent = folder
	local food = Instance.new("Folder")
	food.Name = "Food"
	food.Parent = folder
	local kitchen: Kitchen = {
		Player = player,
		Diner = diner,
		Folder = folder,
		Kit = kit,
		Food = food,
		Baskets = {},
		Spots = {},
		Hopper = nil,
		Carton = nil,
	}
	for kind, bag in fryer.Bags or {} do
		if Menu.Fries[kind] and bag:IsA("BasePart") then
			local part = hitbox("Bag_" .. kind, bag, kit)
			part:SetAttribute("Bag", kind)
		end
	end
	if fryer.Hopper then
		local part = box("Hopper", fryer.Hopper * CFrame.new(0, HOPPER_BOX.Y / 2 - 0.15, 0), HOPPER_BOX, kit, true)
		part:SetAttribute("Role", "Hopper")
	end
	if fryer.Salt and fryer.Salt:IsA("BasePart") then
		local part = hitbox("Salt", fryer.Salt, kit)
		part:SetAttribute("Role", "Salt")
	end
	for size, stack in fryer.Cartons or {} do
		if CARTON[size] and stack:IsA("BasePart") then
			local part = hitbox("Carton_" .. size, stack, kit)
			part:SetAttribute("Carton", size)
		end
	end
	if fryer.Fill then
		local part = box("Fill", fryer.Fill * CFrame.new(0, FILL_BOX.Y / 2, 0), FILL_BOX, kit, true)
		part:SetAttribute("Role", "Fill")
	end
	kitchens[player] = kitchen
	syncBaskets(kitchen)
	folder.Parent = live
	return kitchen
end

-------------------------------------------------------------------------------------------------
-- Actions

type Action = (player: Player, kitchen: Kitchen, data: { [string]: any }) -> ()

local function basketIndex(kitchen: Kitchen, value: any): number?
	return int(value, 1, ownedBaskets(kitchen))
end

local function unlockedFries(player: Player, kind: any): string?
	if typeof(kind) ~= "string" or not Menu.Fries[kind] then
		return nil
	end
	if not Progression.unlocked(player)[kind] then
		local item = Menu.get(kind)
		say(player, string.format("🔒 %s unlock at rank %d.", if item then item.Name else kind, if item then item.Rank else 1))
		return nil
	end
	return kind
end

local function load(player: Player, kitchen: Kitchen, index: number, kind: string): BasketState?
	local spot = kitchen.Spots[index]
	if kitchen.Baskets[index] or not spot then
		return nil
	end
	local model = makeBatch(
		"Fries" .. index,
		kind,
		12,
		spot.Up * CFrame.new(0, -spot.Size.Y * 0.12, 0),
		Vector3.new(spot.Size.X * 0.6, math.min(0.35, spot.Size.Y * 0.5), spot.Size.Z * 0.6),
		spot.Up,
		Cooking.friesColor(kind, 0)
	)
	model:SetAttribute("Basket", index)
	model:SetAttribute("Kind", kind)
	model.Parent = kitchen.Food
	local basket: BasketState = { Kind = kind, DroppedAt = nil, LiftedAt = nil, Model = model }
	kitchen.Baskets[index] = basket
	return basket
end

local function loadAction(player: Player, kitchen: Kitchen, data: { [string]: any })
	local index = basketIndex(kitchen, data.Basket)
	local kind = if index then unlockedFries(player, data.Kind) else nil
	if index and kind then
		load(player, kitchen, index, kind)
	end
end

local function drop(player: Player, kitchen: Kitchen, data: { [string]: any })
	local index = basketIndex(kitchen, data.Basket)
	if not index then
		return
	end
	local basket = kitchen.Baskets[index]
	if not basket then
		local kind = unlockedFries(player, data.Kind)
		basket = if kind then load(player, kitchen, index, kind) else nil
	end
	if not basket or basket.DroppedAt then
		return
	end
	local at = Cooking.actionTime(data.At, now())
	basket.DroppedAt = at
	basket.Model:SetAttribute("DroppedAt", at)
end

local function tip(player: Player, kitchen: Kitchen, index: number): boolean
	local basket = kitchen.Baskets[index]
	local spot = kitchen.Spots[index]
	local hopperSpot = kitchen.Diner.Stations.Fryer.Hopper
	if not basket or not basket.DroppedAt or not basket.LiftedAt or not spot or not hopperSpot then
		return false
	end
	if kitchen.Hopper then
		say(player, "The hopper is full: box those fries (or throw them out) first.")
		return false
	end
	local cook = Cooking.friesCook({ Kind = basket.Kind, DroppedAt = basket.DroppedAt, LiftedAt = basket.LiftedAt }, basket.LiftedAt)
	local pile = makeBatch(
		"Pile",
		basket.Kind,
		18,
		hopperSpot * CFrame.new(0, 0.2, 0),
		Vector3.new(1.6, 0.3, 1.0),
		hopperSpot,
		Cooking.friesColor(basket.Kind, cook)
	)
	pile:SetAttribute("Kind", basket.Kind)
	pile:SetAttribute("Cook", cook)
	pile:SetAttribute("DroppedAt", basket.DroppedAt)
	pile:SetAttribute("LiftedAt", basket.LiftedAt)
	pile:SetAttribute("Salt", "")
	pile:SetAttribute("FromBasket", index)
	pile:SetAttribute("TippedAt", now())
	pile.Parent = kitchen.Food
	kitchen.Hopper = { Kind = basket.Kind, Cook = cook, Salt = {}, Model = pile }
	kitchen.Baskets[index] = nil
	basket.Model:Destroy()
	return true
end

local function lift(player: Player, kitchen: Kitchen, data: { [string]: any })
	local index = basketIndex(kitchen, data.Basket)
	local basket = if index then kitchen.Baskets[index] else nil
	if not index or not basket or not basket.DroppedAt or basket.LiftedAt then
		return
	end
	local at = math.max(Cooking.actionTime(data.At, now()), basket.DroppedAt)
	basket.LiftedAt = at
	basket.Model:SetAttribute("LiftedAt", at)
	if not kitchen.Hopper then
		-- Let it drain, then tip it in (if nothing changed meanwhile).
		task.delay(TIP_AFTER, function()
			if kitchens[player] == kitchen and kitchen.Baskets[index] == basket and not kitchen.Hopper then
				tip(player, kitchen, index)
			end
		end)
	end
end

local function tipAction(player: Player, kitchen: Kitchen, data: { [string]: any })
	local index = basketIndex(kitchen, data.Basket)
	if index then
		tip(player, kitchen, index)
	end
end

local function saltStart(player: Player, kitchen: Kitchen, data: { [string]: any })
	local hopper = kitchen.Hopper
	if not hopper or #hopper.Salt >= MAX_PRESSES then
		return
	end
	local at = Cooking.actionTime(data.At, now())
	local last = hopper.Salt[#hopper.Salt]
	if last and (not last.Stop or at < last.Stop) then
		return
	end
	table.insert(hopper.Salt, { Start = at })
	hopper.Model:SetAttribute("Salt", encodePresses(hopper.Salt))
end

local function saltStop(player: Player, kitchen: Kitchen, data: { [string]: any })
	local hopper = kitchen.Hopper
	if hopper and closePress(hopper.Salt, Cooking.actionTime(data.At, now())) then
		hopper.Model:SetAttribute("Salt", encodePresses(hopper.Salt))
	end
end

local function carton(player: Player, kitchen: Kitchen, data: { [string]: any })
	local size = data.Size
	local spot = kitchen.Diner.Stations.Fryer.Fill
	if typeof(size) ~= "string" or not CARTON[size] or not spot then
		return
	end
	local current = kitchen.Carton
	if current then
		if current.Size == size and #current.Fill == 0 then
			return
		end
		current.Model:Destroy()
	end
	local model = makeCarton(size, spot)
	model:SetAttribute("Size", size)
	model:SetAttribute("Fill", "")
	model.Parent = kitchen.Food
	kitchen.Carton = { Size = size, Fill = {}, Model = model }
end

local function fillStart(player: Player, kitchen: Kitchen, data: { [string]: any })
	local current = kitchen.Carton
	local hopper = kitchen.Hopper
	if not current or not hopper or #current.Fill >= MAX_PRESSES then
		return
	end
	local at = Cooking.actionTime(data.At, now())
	local last = current.Fill[#current.Fill]
	if last and (not last.Stop or at < last.Stop) then
		return
	end
	table.insert(current.Fill, { Start = at })
	current.Model:SetAttribute("Kind", hopper.Kind)
	current.Model:SetAttribute("Cook", hopper.Cook)
	current.Model:SetAttribute("Fill", encodePresses(current.Fill))
end

local function fillStop(player: Player, kitchen: Kitchen, data: { [string]: any })
	local current = kitchen.Carton
	if current and closePress(current.Fill, Cooking.actionTime(data.At, now())) then
		current.Model:SetAttribute("Fill", encodePresses(current.Fill))
	end
end

local function boxAction(player: Player, kitchen: Kitchen, data: { [string]: any })
	local current = kitchen.Carton
	local hopper = kitchen.Hopper
	local ticketId = int(data.Ticket, 1, 2 ^ 31)
	if not current or not hopper then
		say(player, "Fill a carton from the hopper first.")
		return
	end
	if not ticketId then
		say(player, "Pick a ticket along the top to box these fries for.")
		return
	end
	local at = now()
	local salt = Cooking.salt(settled(hopper.Salt, at), at)
	local fill = Cooking.fill(current.Size, settled(current.Fill, at), at)
	if fill < 0.05 then
		say(player, "The carton is empty: hold the hopper to scoop fries in.")
		return
	end
	local ticket = Tickets.get(player, ticketId)
	local spec = if ticket then ticket.Order.Fries else nil
	if not ticket or not spec or not Tickets.needs(player, ticketId, "Fryer") then
		say(player, string.format("Ticket #%d doesn't need fries.", ticketId))
		return
	end
	local result: Scoring.FriesResult = { Kind = hopper.Kind, Cook = hopper.Cook, Salt = salt, Size = current.Size, Fill = fill }
	local score = Scoring.fries(spec, result)
	closePress(hopper.Salt, at)
	closePress(current.Fill, at)
	local model = current.Model
	fillCarton(model, current.Size, fill, Cooking.friesColor(hopper.Kind, hopper.Cook))
	model:SetAttribute("Fill", encodePresses(current.Fill))
	model:SetAttribute("Kind", hopper.Kind)
	model:SetAttribute("Cook", hopper.Cook)
	model:SetAttribute("Salt", salt)
	model:SetAttribute("Level", fill)
	model:SetAttribute("Boxed", true)
	model.Parent = liveOf(kitchen.Diner)
	if not Tickets.setPart(player, ticketId, "Fryer", result, score, model) then
		-- Not taken: back to the fill spot as it was.
		for _, child in model:GetChildren() do
			if child.Name == "Fries" or string.match(child.Name, "^Heap%d") then
				child:Destroy()
			end
		end
		model.Parent = kitchen.Food
		model:SetAttribute("Boxed", nil)
		say(player, string.format("Couldn't box these for ticket #%d.", ticketId))
		return
	end
	kitchen.Carton = nil
	kitchen.Hopper = nil
	hopper.Model:Destroy()
	Progression.bump(player, "FriesCooked")
	fx(player, "Boxed", { Ticket = ticketId, Score = math.floor(score + 0.5), Result = result })
end

local function trash(player: Player, kitchen: Kitchen, data: { [string]: any })
	local index = basketIndex(kitchen, data.Basket)
	if index then
		local basket = kitchen.Baskets[index]
		if basket then
			kitchen.Baskets[index] = nil
			basket.Model:Destroy()
		end
	elseif data.Hopper == true then
		local hopper = kitchen.Hopper
		if hopper then
			kitchen.Hopper = nil
			hopper.Model:Destroy()
		end
	elseif data.Carton == true then
		local current = kitchen.Carton
		if current then
			kitchen.Carton = nil
			current.Model:Destroy()
		end
	end
end

local ACTIONS: { [string]: Action } = {
	Load = loadAction,
	Drop = drop,
	Lift = lift,
	Tip = tipAction,
	SaltStart = saltStart,
	SaltStop = saltStop,
	Carton = carton,
	FillStart = fillStart,
	FillStop = fillStop,
	Box = boxAction,
	Trash = trash,
}

-- Stepping away mid-press lets go of the shaker and the scoop.
local function letGo(player: Player)
	local kitchen = kitchens[player]
	if not kitchen then
		return
	end
	local at = now()
	local hopper = kitchen.Hopper
	if hopper and closePress(hopper.Salt, at) then
		hopper.Model:SetAttribute("Salt", encodePresses(hopper.Salt))
	end
	local current = kitchen.Carton
	if current and closePress(current.Fill, at) then
		current.Model:SetAttribute("Fill", encodePresses(current.Fill))
	end
end

-------------------------------------------------------------------------------------------------
-- Lifecycle

function Fryer.init(_ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	fxRemote = Remotes.get("StationFx")
end

function Fryer.start()
	Remotes.get("Fryer").OnServerEvent:Connect(function(player: Player, action: any, data: any)
		if typeof(action) ~= "string" or (data ~= nil and typeof(data) ~= "table") then
			return
		end
		local handler = ACTIONS[action]
		if not handler or not allow(player) then
			return
		end
		local diner = Stations.diner(player, "Fryer")
		if not diner then
			return
		end
		local kitchen = kitchenFor(player, diner)
		if kitchen then
			handler(player, kitchen, data or {})
		end
	end)
	Plots.Assigned:Connect(function(player: Player, diner: Handles.DinerHandles)
		kitchenFor(player, diner)
	end)
	Plots.Released:Connect(function(player: Player)
		clear(player)
	end)
	Stations.Entered:Connect(function(player: Player, station: string)
		if station ~= "Fryer" then
			return
		end
		local diner = Plots.of(player)
		local kitchen = if diner then kitchenFor(player, diner) else nil
		if kitchen then
			syncBaskets(kitchen)
		end
	end)
	Stations.Left:Connect(function(player: Player, station: string)
		if station == "Fryer" then
			letGo(player)
		end
	end)
	Progression.Bumped:Connect(function(player: Player, stat: string)
		local kitchen = kitchens[player]
		if stat == "UpgradesBought" and kitchen then
			syncBaskets(kitchen)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		clear(player)
		buckets[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		local diner = Plots.of(player)
		if diner then
			kitchenFor(player, diner)
		end
	end
end

return Fryer
