--!strict
-- The grill station, server side (docs/DESIGN.md, "Grill"; docs/CONTRACT.md, "Stations" and "Grill -> Build").
--
-- The cook takes a raw patty from the cooler, lays it on an empty grill slot, flips it when the side facing
-- down reaches the ticket's doneness, may season it in its first seconds, and takes it off: it slides onto the
-- warming tray, where the Build station picks it up (Grill.tray, Grill.takeFromTray).
--
-- The "Grill" remote (every action checks Stations.diner, its arguments and the rate first):
--   "Place"  { Slot, Kind, Ticket?, At? }  lay a raw patty of an unlocked Kind on an empty slot the diner owns
--                                          (Plots.grillSlots). Ticket: the ticket picked at the station; if it
--                                          wants this kind of patty, its doneness is the patty's Target.
--   "Flip"   { Slot, At }                   turn it over (only the side facing down cooks).
--   "Season" { Slot, At }                   counts within Stations.Grill.SeasonWindow seconds of placing.
--   "Remove" { Slot, At }                   take it off onto a free warming-tray spot with its result.
--   "Trash"  { Slot } or { Tray }          throw away a patty from the grill or from the warming tray.
-- Feedback goes back on "StationFx" ("Grill", event, data): "Removed" { Slot, Tray, Score, Target, A, B,
-- Perfect } and "Say" { Text } (a short line for the station hint).
--
-- The server keeps times only (placed at, flips, removed at). Each patty is a Model in the diner's
-- Live.Grill.Patties folder with the attributes every client draws it from with Shared.Cooking: Kind,
-- PlacedAt, Flips (a comma list of times), Heat, Width, Height, Slot or Tray, RemovedAt, Seasoned,
-- SeasonedSide, Target, Ticket, and once it's off: A, B, Doneness, Score. Live.Grill.Kit holds invisible
-- click targets the client uses: grill slots ("Slot" n), warming-tray spots ("Tray" n), the cooler bins
-- ("Bin" kind) and the shaker ("Tool" "Shaker"), each bin and the shaker with an ObjectValue "Target"
-- pointing at the world part.
--
-- PerfectPatties: a patty taken off scoring 95+ (Scoring.patty, seasoning counted, no tray wait) for its
-- Target, or, when it has none, for the doneness its kind comes in that suits it best.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Menu = require(Shared.Config.Menu)
local StationsConfig = require(Shared.Config.Stations)
local Cooking = require(Shared.Cooking)
local Scoring = require(Shared.Scoring)
local Handles = require(script.Parent.Parent.World.Handles)
local Progression = require(script.Parent.Progression)
local Plots = require(script.Parent.Plots)
local Tickets = require(script.Parent.Tickets)
local Stations = require(script.Parent.Stations)

local Grill = {}

local G = StationsConfig.Grill

-- Geometry shared with Controllers/GrillController (keep them the same).
local ROT_UP = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder's axis (X) to point up
local MARK_Y = 0.025 -- a slot marker's centre above the spot
local LIFT = 0.09 -- a patty's underside above the spot

local MIN_FLIP_GAP = 0.25 -- seconds between two flips of one patty
local MAX_FLIPS = 40
local BUCKET = 12 -- actions in a burst
local REFILL = 8 -- actions per second after that

type PattyState = {
	Slot: number,
	Kind: string,
	PlacedAt: number,
	Flips: { number },
	Heat: number,
	Seasoned: boolean,
	Target: string?,
	Model: Model,
}

type TrayEntry = { Result: Scoring.PattyResult, Model: Model, Since: number }

type Kitchen = {
	Player: Player,
	Diner: Handles.DinerHandles,
	Folder: Folder,
	Kit: Folder,
	Food: Folder,
	Slots: { [number]: PattyState },
	Tray: { [number]: TrayEntry },
	MarkerSize: number,
	TraySize: number,
	PattyWidth: number,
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
		fxRemote:FireClient(player, "Grill", event, data)
	end
end

local function say(player: Player, text: string)
	fx(player, "Say", { Text = text })
end

local function encodeTimes(times: { number }): string
	local out = table.create(#times) :: { string }
	for index, t in times do
		out[index] = string.format("%.4f", t)
	end
	return table.concat(out, ",")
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

-- The smallest distance between two spots (or `default` for fewer than two).
local function spacing(spots: { CFrame }, default: number): number
	local best = math.huge
	for i = 1, #spots do
		for j = i + 1, #spots do
			local d = (spots[i].Position - spots[j].Position).Magnitude
			if d > 0.01 and d < best then
				best = d
			end
		end
	end
	return if best == math.huge then default else best
end

local function pattySize(kitchen: Kitchen, kind: string): (number, number)
	local item = Menu.get(kind)
	local width = math.min(if item then item.Width else 2.2, kitchen.PattyWidth)
	local height = if item and item.Height > 0 then item.Height else 0.35
	return width, height
end

-- Where a patty of `height` lies on a spot (its upright pivot, the middle of the patty).
local function pattyPose(spot: CFrame, height: number): CFrame
	return spot * CFrame.new(0, LIFT + height / 2, 0)
end

local function cookOf(patty: PattyState, removedAt: number?): Cooking.Patty
	return { Kind = patty.Kind, PlacedAt = patty.PlacedAt, Flips = patty.Flips, RemovedAt = removedAt, Heat = patty.Heat }
end

local function nearestDoneness(value: number): string
	local best, bestGap = "Medium", math.huge
	for _, doneness in Menu.Doneness do
		local gap = math.abs(Cooking.target(doneness) - value)
		if gap < bestGap then
			best, bestGap = doneness, gap
		end
	end
	return best
end

-- The score of a patty taken off, and the doneness it was judged against: its Target, or else the
-- doneness its kind comes in that suits it best.
local function judge(result: Scoring.PattyResult, target: string?): (number, string)
	if target then
		return Scoring.patty(result, target), target
	end
	local info = Menu.Patties[result.Kind]
	local best, bestDoneness = -1, "Medium"
	for _, doneness in (if info then info.Doneness else Menu.Doneness) do
		local score = Scoring.patty(result, doneness)
		if score > best then
			best, bestDoneness = score, doneness
		end
	end
	return math.max(best, 0), bestDoneness
end

-------------------------------------------------------------------------------------------------
-- Patty models

local CHAR = Color3.fromRGB(42, 26, 16)
local PEPPER = Color3.fromRGB(34, 30, 28)
local SALT = Color3.fromRGB(240, 238, 230)

-- Char marks show on a side as it cooks: none when raw, full by well past medium.
local function charTransparency(doneness: number): number
	return 1 - 0.85 * math.clamp((doneness - 0.2) / 0.5, 0, 1)
end

-- Colours a patty: Top shows the side facing up, Bottom the side facing down, the edge their mix.
local function paint(model: Model, kind: string, a: number, b: number, down: string, seasonedSide: string?)
	local up = if down == "A" then "B" else "A"
	local upValue = if up == "A" then a else b
	local downValue = if down == "A" then a else b
	local function set(name: string, color: Color3?, transparency: number?)
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			if color then
				part.Color = color
			end
			if transparency then
				part.Transparency = transparency
			end
		end
	end
	set("Top", Cooking.pattyColor(kind, upValue))
	set("Bottom", Cooking.pattyColor(kind, downValue))
	set("Body", Cooking.pattyColor(kind, (a + b) / 2))
	for index = 1, 3 do
		set("MarkT" .. index, nil, charTransparency(upValue))
		set("MarkB" .. index, nil, charTransparency(downValue))
	end
	for index = 1, 5 do
		set("Speck" .. index, nil, if seasonedSide == up then 0 else 1)
	end
end

-- A raw patty lying at `pose` (not parented yet: its attributes go on first, so clients get them with it).
local function makePatty(kind: string, width: number, height: number, pose: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "Patty"
	local raw = Cooking.pattyColor(kind, 0)
	local body = newPart("Body", Enum.PartType.Cylinder, Vector3.new(height, width, width), pose * ROT_UP, raw, model)
	body.CanQuery = true
	body.CastShadow = true
	body.PivotOffset = ROT_UP:Inverse()
	local face = width - 0.06
	local top = newPart("Top", Enum.PartType.Cylinder, Vector3.new(0.05, face, face), pose * CFrame.new(0, height / 2 + 0.015, 0) * ROT_UP, raw, model)
	top.CanQuery = true
	local bottom = newPart("Bottom", Enum.PartType.Cylinder, Vector3.new(0.05, face, face), pose * CFrame.new(0, -height / 2 - 0.015, 0) * ROT_UP, raw, model)
	bottom.CanQuery = true
	-- Char marks: three diagonal stripes on each face.
	local scale = width / 2.2
	for index = 1, 3 do
		local k = index - 2
		local length = face * (if k == 0 then 0.8 else 0.62)
		local offset = CFrame.Angles(0, math.rad(35), 0) * CFrame.new(k * 0.46 * scale, 0, 0)
		local size = Vector3.new(0.13 * scale, 0.025, length)
		local markT = newPart("MarkT" .. index, Enum.PartType.Block, size, pose * CFrame.new(0, height / 2 + 0.048, 0) * offset, CHAR, model)
		markT.Transparency = 1
		local markB = newPart("MarkB" .. index, Enum.PartType.Block, size, pose * CFrame.new(0, -height / 2 - 0.048, 0) * offset, CHAR, model)
		markB.Transparency = 1
	end
	-- Seasoning specks on the top face (shown while the seasoned side faces up).
	for index = 1, 5 do
		local angle = math.rad(index * 72 + 15)
		local radius = (width / 2 - 0.3) * (0.35 + 0.13 * index)
		local speck = newPart(
			"Speck" .. index,
			Enum.PartType.Ball,
			Vector3.new(0.08, 0.08, 0.08),
			pose * CFrame.new(math.cos(angle) * radius, height / 2 + 0.045, math.sin(angle) * radius),
			if index % 2 == 0 then SALT else PEPPER,
			model
		)
		speck.Transparency = 1
	end
	model.PrimaryPart = body
	return model
end

-------------------------------------------------------------------------------------------------
-- The kit: click targets for the client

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

local function marker(name: string, spot: CFrame, diameter: number, parent: Instance): Part
	local part = newPart(name, Enum.PartType.Cylinder, Vector3.new(0.04, diameter, diameter), spot * CFrame.new(0, MARK_Y, 0) * ROT_UP, Color3.fromRGB(255, 214, 110), parent)
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	part.CanQuery = true
	return part
end

local function hitbox(name: string, target: BasePart, parent: Instance): Part
	local part = newPart(name, Enum.PartType.Block, target.Size + Vector3.new(0.2, 0.2, 0.2), target.CFrame, Color3.new(1, 1, 1), parent)
	part.Transparency = 1
	part.CanQuery = true
	local link = Instance.new("ObjectValue")
	link.Name = "Target"
	link.Value = target
	link.Parent = part
	return part
end

-- Shows a slot marker for every grill slot the diner owns (more appear after a grill upgrade).
local function syncSlots(kitchen: Kitchen)
	local grill = kitchen.Diner.Stations.Grill
	local owned = math.min(Plots.grillSlots(kitchen.Player), #grill.Slots)
	for index, spot in grill.Slots do
		local name = "Slot" .. index
		local existing = kitchen.Kit:FindFirstChild(name)
		if index <= owned and not existing then
			local part = marker(name, spot, kitchen.MarkerSize, kitchen.Kit)
			part:SetAttribute("Slot", index)
		elseif index > owned and existing then
			existing:Destroy()
		end
	end
	kitchen.Folder:SetAttribute("Slots", owned)
end

local function clear(player: Player)
	local kitchen = kitchens[player]
	if not kitchen then
		return
	end
	kitchens[player] = nil
	kitchen.Folder:Destroy()
end

-- The player's grill state for their diner, made (with its kit) on first use.
local function kitchenFor(player: Player, diner: Handles.DinerHandles): Kitchen?
	local existing = kitchens[player]
	if existing and existing.Diner == diner and existing.Folder.Parent ~= nil then
		return existing
	end
	if existing then
		clear(player)
	end
	local grill = diner.Stations and diner.Stations.Grill
	if not grill or not grill.Slots or #grill.Slots == 0 then
		return nil
	end
	local live = liveOf(diner)
	local stale = live:FindFirstChild("Grill")
	if stale then
		stale:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Grill"
	folder:SetAttribute("OwnerId", player.UserId)
	local kit = Instance.new("Folder")
	kit.Name = "Kit"
	kit.Parent = folder
	local food = Instance.new("Folder")
	food.Name = "Patties"
	food.Parent = folder

	local slotGap = spacing(grill.Slots, 2.6)
	local trayGap = spacing(grill.Tray or {}, 2.6)
	local kitchen: Kitchen = {
		Player = player,
		Diner = diner,
		Folder = folder,
		Kit = kit,
		Food = food,
		Slots = {},
		Tray = {},
		MarkerSize = math.clamp(slotGap - 0.08, 1.4, 2.6),
		TraySize = math.clamp(trayGap - 0.08, 1.2, 2.6),
		PattyWidth = math.max(1.5, math.min(slotGap - 0.22, trayGap - 0.06)),
	}
	for index, spot in grill.Tray or {} do
		if index > G.TraySlots then
			break
		end
		local part = marker("Tray" .. index, spot, kitchen.TraySize, kit)
		part:SetAttribute("Tray", index)
	end
	for kind, bin in grill.Bins or {} do
		if Menu.Patties[kind] and bin:IsA("BasePart") then
			local part = hitbox("Bin_" .. kind, bin, kit)
			part:SetAttribute("Bin", kind)
		end
	end
	if grill.Shaker and grill.Shaker:IsA("BasePart") then
		local part = hitbox("Shaker", grill.Shaker, kit)
		part:SetAttribute("Tool", "Shaker")
	end
	folder:SetAttribute("TraySlots", math.min(G.TraySlots, #(grill.Tray or {})))
	kitchens[player] = kitchen
	syncSlots(kitchen)
	folder.Parent = live
	return kitchen
end

local function freeTraySlot(kitchen: Kitchen): number?
	local tray = kitchen.Diner.Stations.Grill.Tray or {}
	for index = 1, math.min(G.TraySlots, #tray) do
		if not kitchen.Tray[index] then
			return index
		end
	end
	return nil
end

-------------------------------------------------------------------------------------------------
-- Actions

type Action = (player: Player, kitchen: Kitchen, data: { [string]: any }) -> ()

local function place(player: Player, kitchen: Kitchen, data: { [string]: any })
	local grill = kitchen.Diner.Stations.Grill
	local owned = math.min(Plots.grillSlots(player), #grill.Slots)
	local slot = int(data.Slot, 1, owned)
	local kind = data.Kind
	if not slot or typeof(kind) ~= "string" then
		return
	end
	local info = Menu.Patties[kind]
	if not info then
		return
	end
	if not Progression.unlocked(player)[kind] then
		local item = Menu.get(kind)
		say(player, string.format("🔒 %s unlocks at rank %d.", if item then item.Name else kind, if item then item.Rank else 1))
		return
	end
	if kitchen.Slots[slot] then
		return
	end
	local at = Cooking.actionTime(data.At, now())
	local target: string? = nil
	local ticketId: number? = nil
	if typeof(data.Ticket) == "number" then
		local ticket = Tickets.get(player, data.Ticket)
		if ticket and ticket.Order.Burger.Patty == kind and table.find(info.Doneness, ticket.Order.Burger.Doneness) then
			target = ticket.Order.Burger.Doneness
			ticketId = ticket.Id
		end
	end
	if not target and #info.Doneness == 1 then
		target = info.Doneness[1]
	end
	local heat = if Progression.owns(player, "hot_plate") then G.HotGrill else 1
	local width, height = pattySize(kitchen, kind)
	local model = makePatty(kind, width, height, pattyPose(grill.Slots[slot], height))
	model:SetAttribute("Kind", kind)
	model:SetAttribute("PlacedAt", at)
	model:SetAttribute("Flips", "")
	model:SetAttribute("Heat", heat)
	model:SetAttribute("Width", width)
	model:SetAttribute("Height", height)
	model:SetAttribute("Slot", slot)
	model:SetAttribute("Seasoned", false)
	model:SetAttribute("Target", target)
	model:SetAttribute("Ticket", ticketId)
	model.Parent = kitchen.Food
	kitchen.Slots[slot] = {
		Slot = slot,
		Kind = kind,
		PlacedAt = at,
		Flips = {},
		Heat = heat,
		Seasoned = false,
		Target = target,
		Model = model,
	}
end

local function flip(player: Player, kitchen: Kitchen, data: { [string]: any })
	local slot = int(data.Slot, 1, G.Slots.Max)
	local patty = if slot then kitchen.Slots[slot] else nil
	if not patty or #patty.Flips >= MAX_FLIPS then
		return
	end
	local at = Cooking.actionTime(data.At, now())
	local last = patty.Flips[#patty.Flips] or patty.PlacedAt
	if at < last + MIN_FLIP_GAP * (if #patty.Flips == 0 then 0.4 else 1) then
		return
	end
	table.insert(patty.Flips, at)
	patty.Model:SetAttribute("Flips", encodeTimes(patty.Flips))
end

local function season(player: Player, kitchen: Kitchen, data: { [string]: any })
	local slot = int(data.Slot, 1, G.Slots.Max)
	local patty = if slot then kitchen.Slots[slot] else nil
	if not patty or patty.Seasoned then
		return
	end
	local at = math.max(Cooking.actionTime(data.At, now()), patty.PlacedAt)
	if at - patty.PlacedAt > G.SeasonWindow + 0.05 then
		say(player, string.format("Too late to season that one: only in its first %d seconds on the grill.", G.SeasonWindow))
		return
	end
	local _, _, down = Cooking.pattySides(cookOf(patty), at)
	patty.Seasoned = true
	patty.Model:SetAttribute("Seasoned", true)
	patty.Model:SetAttribute("SeasonedSide", if down == "A" then "B" else "A")
end

local function removePatty(player: Player, kitchen: Kitchen, data: { [string]: any })
	local slot = int(data.Slot, 1, G.Slots.Max)
	local patty = if slot then kitchen.Slots[slot] else nil
	if not slot or not patty then
		return
	end
	local traySlot = freeTraySlot(kitchen)
	if not traySlot then
		say(player, "The warming tray is full: build a burger to free a spot.")
		return
	end
	local at = Cooking.actionTime(data.At, now())
	at = math.max(at, patty.PlacedAt, patty.Flips[#patty.Flips] or patty.PlacedAt)
	local a, b, down = Cooking.pattySides(cookOf(patty, at), at)
	local result: Scoring.PattyResult = { Kind = patty.Kind, A = a, B = b, Seasoned = patty.Seasoned, TrayWait = 0 }
	local score, judgedBy = judge(result, patty.Target)
	kitchen.Slots[slot] = nil
	kitchen.Tray[traySlot] = { Result = result, Model = patty.Model, Since = at }

	local model = patty.Model
	local height = model:GetAttribute("Height")
	local spot = (kitchen.Diner.Stations.Grill.Tray :: { CFrame })[traySlot]
	paint(model, patty.Kind, a, b, down, model:GetAttribute("SeasonedSide") :: string?)
	model:PivotTo(pattyPose(spot, if typeof(height) == "number" then height else 0.35))
	model:SetAttribute("RemovedAt", at)
	model:SetAttribute("Since", at)
	model:SetAttribute("A", a)
	model:SetAttribute("B", b)
	model:SetAttribute("Doneness", nearestDoneness((a + b) / 2))
	model:SetAttribute("Score", math.floor(score + 0.5))
	model:SetAttribute("Slot", nil)
	model:SetAttribute("Tray", traySlot)

	Progression.bump(player, "PattiesCooked")
	local perfect = score >= 95
	if perfect then
		Progression.bump(player, "PerfectPatties")
	end
	fx(player, "Removed", {
		Slot = slot,
		Tray = traySlot,
		Score = math.floor(score + 0.5),
		Target = judgedBy,
		A = a,
		B = b,
		Kind = patty.Kind,
		Perfect = perfect,
	})
end

local function trash(player: Player, kitchen: Kitchen, data: { [string]: any })
	local slot = int(data.Slot, 1, G.Slots.Max)
	if slot then
		local patty = kitchen.Slots[slot]
		if patty then
			kitchen.Slots[slot] = nil
			patty.Model:Destroy()
		end
		return
	end
	local traySlot = int(data.Tray, 1, G.TraySlots)
	local entry = if traySlot then kitchen.Tray[traySlot] else nil
	if traySlot and entry then
		kitchen.Tray[traySlot] = nil
		entry.Model:Destroy()
	end
end

local ACTIONS: { [string]: Action } = {
	Place = place,
	Flip = flip,
	Season = season,
	Remove = removePatty,
	Trash = trash,
}

-------------------------------------------------------------------------------------------------
-- The warming tray (for the Build station)

local function trayWait(player: Player, since: number, at: number): number
	if Progression.owns(player, "heat_lamp") then
		return 0
	end
	return math.max(0, at - since)
end

-- The patties on the player's warming tray: tray spot -> { Result, Model, Since }. Each Result is a copy
-- whose TrayWait is the seconds it has waited so far (0 with the Heat Lamp); Since is when it came off.
function Grill.tray(player: Player): { [number]: { Result: Scoring.PattyResult, Model: Model, Since: number } }
	local out: { [number]: { Result: Scoring.PattyResult, Model: Model, Since: number } } = {}
	local kitchen = kitchens[player]
	if not kitchen then
		return out
	end
	local at = now()
	for index, entry in kitchen.Tray do
		local result = table.clone(entry.Result)
		result.TrayWait = trayWait(player, entry.Since, at)
		out[index] = { Result = result, Model = entry.Model, Since = entry.Since }
	end
	return out
end

-- Takes the patty on warming-tray spot `slot` for a burger: its result (TrayWait counted up to now, 0 with
-- the Heat Lamp) and its model, which now belongs to the caller (it is moved from the grill's folder into
-- the diner's Live folder, painted with its final colours). nil if that spot is empty.
function Grill.takeFromTray(player: Player, slot: number): (Scoring.PattyResult?, Model?)
	local kitchen = kitchens[player]
	if not kitchen or typeof(slot) ~= "number" then
		return nil, nil
	end
	local entry = kitchen.Tray[slot]
	if not entry then
		return nil, nil
	end
	kitchen.Tray[slot] = nil
	local result = table.clone(entry.Result)
	result.TrayWait = trayWait(player, entry.Since, now())
	local model = entry.Model
	model:SetAttribute("Tray", nil)
	model:SetAttribute("TrayWait", result.TrayWait)
	model.Parent = liveOf(kitchen.Diner)
	return result, model
end

-------------------------------------------------------------------------------------------------
-- Lifecycle

function Grill.init(_ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	fxRemote = Remotes.get("StationFx")
end

function Grill.start()
	Remotes.get("Grill").OnServerEvent:Connect(function(player: Player, action: any, data: any)
		if typeof(action) ~= "string" or (data ~= nil and typeof(data) ~= "table") then
			return
		end
		local handler = ACTIONS[action]
		if not handler or not allow(player) then
			return
		end
		local diner = Stations.diner(player, "Grill")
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
		if station ~= "Grill" then
			return
		end
		local diner = Plots.of(player)
		local kitchen = if diner then kitchenFor(player, diner) else nil
		if kitchen then
			syncSlots(kitchen)
		end
	end)
	Progression.Bumped:Connect(function(player: Player, stat: string)
		local kitchen = kitchens[player]
		if stat == "UpgradesBought" and kitchen then
			syncSlots(kitchen)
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

return Grill
