--!strict
-- The drink fountain (docs/DESIGN.md, "Drinks"). The cook takes a cup of the ticket's size (it floats in
-- hand over its stack), puts it under the tap of the ticket's flavour, pulls the ice lever first if the
-- ticket wants ice, then holds to pour. While pouring, foam rides on top of the drink; after letting go it
-- settles (Shared.Cooking.drinkLevel / foam; the Foam Guard upgrade halves the foam). The aim is to stop with
-- the drink, not the foam, on the fill line; over the top spills. The lid sends it to the ticket's serve
-- tray, scored by Shared.Scoring.drink.
--
-- The cup is made of parts here; every client draws what's inside it (the drink rising, the foam, the
-- floating ice, the stream from the tap, the glowing fill line with the Fill-Line Glow upgrade, the spill)
-- from the cup's attributes with Shared.Cooking (Controllers/DrinksController), so all players see the same
-- pour without the server streaming it. When lidded, the server sets the final drink in the cup itself.
--
-- Actions on the "Drinks" remote (every one checks types, Stations.diner, the rate and unlocked items):
--   "Cup"       { Size: string, Ticket: number }  takes a cup, "S", "M" or "L", for a ticket
--   "Place"     { Flavor: string }                puts the cup under that flavour's tap (only while it's empty)
--   "Ice"       {}                                ice in the cup (before pouring): Stations.Drinks.IceLevel
--   "PourStart" { At: number }                    starts pouring (the cup must be under a tap)
--   "PourStop"  { At: number }                    stops pouring
--   "Lid"       { Ticket: number? }               lids the drink and sends it to its ticket's tray (or to
--                                                 Ticket if its own ticket no longer needs a drink)
--   "Trash"     {}                                throws the cup away
--
-- The cup clients read: a Model "Cup" tagged "Drinks_Cup" in the diner's Live folder, its pivot (PrimaryPart
-- "Root") the middle of its underside, with attributes Owner, Diner, Ticket, Size, Flavor ("" until placed), Where
-- ("Hand" or "Tap"), Ice, IceAt, Presses ("start-stop,start-" in server time), FoamGuard, Glow, Lidded,
-- Floor, Inner (inside height), Radius (the drink's radius), Outer (the cup's radius), Cube (ice size),
-- Line, StreamTop (world height of the tap's nozzle, 0 in hand), and MoveFrom / MoveTo / MovedAt for its
-- glide from the stack to the tap. Its parts "Liquid", "Foam" and "Ice1".."Ice4" are the ones clients move.
-- The fountain's cup stacks, taps, ice lever, lids and trash are tagged "Drinks_Role" with attributes
-- DrinksRole ("Cup", "Tap", "Ice", "Lids", "Trash"), DrinksItem (size or flavour) and DrinksDiner.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Cooking)
local Scoring = require(Shared.Scoring)
local Remotes = require(Shared.Remotes)
local Menu = require(Shared.Config.Menu)
local StationsConfig = require(Shared.Config.Stations)
local Handles = require(script.Parent.Parent.World.Handles)
local Stations = require(script.Parent.Stations)
local Tickets = require(script.Parent.Tickets)
local Progression = require(script.Parent.Progression)
local Notify = require(script.Parent.Notify)
local Plots = require(script.Parent.Plots)

local Drinks = {}

type Cup = {
	Ticket: number,
	Size: string,
	Flavor: string?,
	Ice: boolean,
	Presses: { Cooking.Press },
	Model: Model,
	Where: string, -- "Hand" or "Tap"
	Inner: number, -- inside height, floor to rim
	Radius: number, -- the drink's radius
	Outer: number, -- the cup's radius
	Cube: number, -- an ice cube's size
}

type Session = {
	Diner: Handles.DinerHandles,
	Cup: Cup?,
	Tokens: number,
	Refilled: number,
}

local D = StationsConfig.Drinks

local TAG_CUP = "Drinks_Cup"
local TAG_ROLE = "Drinks_Role" -- the fountain's cup stacks, taps, ice lever, lids and trash
local SIZES: { [string]: { Height: number, Radius: number } } = {
	S = { Height = 1.0, Radius = 0.34 },
	M = { Height = 1.2, Radius = 0.39 },
	L = { Height = 1.4, Radius = 0.44 },
}
local FLOOR = 0.06 -- the cup's floor
local WALLS = 12 -- the cup's wall is this many clear panels
local ICE_CUBES = 4
local MAX_POUR = 6 -- seconds a pour can last before it stops by itself (a lost "PourStop")
local BUCKET = 12 -- rate limit: a burst of this many actions ...
local REFILL = 8 -- ... then this many a second
local TICK = 0.25

local CLEAR = Color3.fromRGB(232, 244, 250)
local CHERRY = Color3.fromRGB(214, 58, 64)
local LINE = Color3.fromRGB(176, 40, 70)
local ICE = Color3.fromRGB(214, 238, 252)
local LID = Color3.fromRGB(250, 250, 248)
local WHITE = Color3.new(1, 1, 1)

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local sessions: { [Player]: Session } = {}
local scales: { [number]: number } = {} -- diner index -> how much its cups shrink to fit under the taps

-------------------------------------------------------------------------------------------------
-- Parts

local function newPart(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- An upright disc whose underside's middle is at height `y` in `at`.
local function disc(parent: Instance, name: string, at: CFrame, y: number, diameter: number, height: number, color: Color3): Part
	return newPart(parent, name, Enum.PartType.Cylinder, Vector3.new(height, diameter, diameter), at * CFrame.new(0, y + height / 2, 0) * UPRIGHT, color)
end

-- The lowest point of a part, in world height.
local function lowest(part: BasePart): number
	local frame = part.CFrame
	local half = 0.5 * (math.abs(frame.RightVector.Y) * part.Size.X + math.abs(frame.UpVector.Y) * part.Size.Y + math.abs(frame.LookVector.Y) * part.Size.Z)
	return part.Position.Y - half
end

local function highest(part: BasePart): number
	return 2 * part.Position.Y - lowest(part)
end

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

local function flavorColor(flavor: string?): Color3
	local item = Menu.get(flavor)
	return if item then item.Color else CLEAR
end

-- Where ice cube `index` sits on the cup's floor (Controllers/DrinksController uses the same spots).
local function cubeSpot(index: number, cube: number): (number, number, number, CFrame)
	local angle = index * math.pi / 2 + math.pi / 4
	local x, z = math.cos(angle) * cube * 0.55, math.sin(angle) * cube * 0.55
	local y = cube * (if index <= 2 then 0.5 else 1.4)
	return x, y, z, CFrame.Angles(index * 0.3, index * 0.7, index * 0.2)
end

-- Builds an empty cup standing at `at`.
local function buildCup(at: CFrame, height: number, radius: number): Model
	local model = Instance.new("Model")
	model.Name = "Cup"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local root = newPart(model, "Root", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at, CLEAR)
	root.Transparency = 1
	model.PrimaryPart = root
	disc(model, "Floor", at, 0, radius * 2, FLOOR, CHERRY)
	local chord = 2 * radius * math.sin(math.pi / WALLS) * 1.12
	local lineY = FLOOR + D.Line * (height - FLOOR)
	for index = 0, WALLS - 1 do
		local angle = (index + 0.5) * 2 * math.pi / WALLS
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local wall = newPart(model, "Wall", Enum.PartType.Block, Vector3.new(0.04, height - FLOOR, chord), at * CFrame.fromMatrix(outward * (radius - 0.02) + Vector3.new(0, FLOOR + (height - FLOOR) / 2, 0), outward, Vector3.yAxis), CLEAR)
		wall.Transparency = 0.55
		wall.Reflectance = 0.1
		newPart(model, "Line", Enum.PartType.Block, Vector3.new(0.02, 0.035, chord), at * CFrame.fromMatrix(outward * (radius + 0.005) + Vector3.new(0, lineY, 0), outward, Vector3.yAxis), LINE)
		newPart(model, "Rim", Enum.PartType.Block, Vector3.new(0.06, 0.05, chord), at * CFrame.fromMatrix(outward * (radius - 0.01) + Vector3.new(0, height - 0.025, 0), outward, Vector3.yAxis), WHITE)
	end
	local inside = 2 * (radius - 0.05)
	local liquid = disc(model, "Liquid", at, FLOOR, inside, 0.01, CLEAR)
	liquid.Transparency = 1
	local foam = disc(model, "Foam", at, FLOOR, inside * 0.98, 0.01, WHITE)
	foam.Transparency = 1
	return model
end

local function addIce(cup: Cup, at: CFrame)
	for index = 1, ICE_CUBES do
		local x, y, z, turn = cubeSpot(index, cup.Cube)
		local cube = newPart(cup.Model, "Ice" .. index, Enum.PartType.Block, Vector3.one * cup.Cube, at * CFrame.new(x, FLOOR + y, z) * turn, ICE)
		cube.Material = Enum.Material.Ice
		cube.Transparency = 0.3
	end
end

-- The drink as it ends up: the contents rebuilt at the final level (clients drew them while pouring), a lid
-- and a straw, and a puddle if it spilled.
local function finish(cup: Cup, level: number)
	local model = cup.Model
	local at = model:GetPivot()
	for _, name in { "Liquid", "Foam", "Ice1", "Ice2", "Ice3", "Ice4" } do
		local part = model:FindFirstChild(name)
		if part then
			part:Destroy()
		end
	end
	local color = flavorColor(cup.Flavor)
	local height = math.min(level, 1) * cup.Inner
	if height > 0.01 then
		disc(model, "Liquid", at, FLOOR, cup.Radius * 2, height, color)
	end
	if cup.Ice then
		local surface = FLOOR + height
		for index = 1, ICE_CUBES do
			local x, y, z, turn = cubeSpot(index, cup.Cube)
			local float = math.max(FLOOR + y, surface - cup.Cube * (if index % 2 == 0 then 0.3 else 0.45))
			local cube = newPart(model, "Ice" .. index, Enum.PartType.Block, Vector3.one * cup.Cube, at * CFrame.new(x, float, z) * turn, ICE)
			cube.Material = Enum.Material.Ice
			cube.Transparency = 0.3
		end
	end
	local top = cup.Inner + FLOOR
	disc(model, "Lid", at, top, cup.Outer * 2 + 0.06, 0.06, LID)
	local dome = newPart(model, "Dome", Enum.PartType.Block, Vector3.new(cup.Outer * 1.6, 0.16, cup.Outer * 1.6), at * CFrame.new(0, top + 0.06, 0), LID)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = dome
	local strawFrom = Vector3.new(0.08, top - 0.3, 0.04)
	local strawTo = Vector3.new(0.2, top + 0.6, 0.1)
	local direction = (strawTo - strawFrom).Unit
	local side = direction:Cross(Vector3.yAxis).Unit
	newPart(model, "Straw", Enum.PartType.Cylinder, Vector3.new((strawTo - strawFrom).Magnitude, 0.07, 0.07), at * CFrame.fromMatrix((strawFrom + strawTo) / 2, direction, side:Cross(direction)), CHERRY)
	if level > 1 then
		local spill = math.min(1, (level - 1) * 5)
		disc(model, "Spill", at, 0, cup.Outer * 2 + 0.25 + 0.6 * spill, 0.02, color)
		for index = 1, 2 do
			local angle = index * 2.2
			local length = math.max(0.1, spill * cup.Inner * 0.8)
			local drip = newPart(model, "Drip", Enum.PartType.Cylinder, Vector3.new(length, 0.07, 0.07), at * CFrame.new(math.cos(angle) * (cup.Outer + 0.03), top - length / 2, math.sin(angle) * (cup.Outer + 0.03)) * UPRIGHT, color)
			drip.Transparency = 0.1
		end
	end
	model:SetAttribute("Lidded", true)
end

-------------------------------------------------------------------------------------------------
-- Sessions

local function fx(player: Player, event: string, data: { [string]: any })
	Remotes.get("StationFx"):FireClient(player, "Drinks", event, data)
end

local function clearCup(session: Session)
	local cup = session.Cup
	session.Cup = nil
	if cup then
		cup.Model:Destroy()
	end
end

local function reset(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	if session then
		clearCup(session)
	end
end

local function sessionOf(player: Player, diner: Handles.DinerHandles): Session
	local session = sessions[player]
	if session and session.Diner.Index ~= diner.Index then
		reset(player)
		session = nil
	end
	if not session then
		local made: Session = { Diner = diner, Cup = nil, Tokens = BUCKET, Refilled = os.clock() }
		sessions[player] = made
		session = made
	end
	local current = session :: Session
	local cup = current.Cup
	if cup and not cup.Model.Parent then
		-- Someone cleared the Live folder (the end of a day): the cup is gone.
		current.Cup = nil
	end
	return current
end

local function allow(session: Session): boolean
	local now = os.clock()
	session.Tokens = math.min(BUCKET, session.Tokens + (now - session.Refilled) * REFILL)
	session.Refilled = now
	if session.Tokens < 1 then
		return false
	end
	session.Tokens -= 1
	return true
end

local function pouring(cup: Cup): boolean
	local last = cup.Presses[#cup.Presses]
	return last ~= nil and last.Stop == nil
end

local function publish(cup: Cup)
	local texts = {}
	for _, press in cup.Presses do
		table.insert(texts, string.format("%.3f-%s", press.Start, if press.Stop then string.format("%.3f", press.Stop) else ""))
	end
	local model = cup.Model
	model:SetAttribute("Presses", table.concat(texts, ","))
	model:SetAttribute("Flavor", cup.Flavor or "")
	model:SetAttribute("Where", cup.Where)
	model:SetAttribute("Ice", cup.Ice)
end

local function stopPour(cup: Cup, at: number)
	local last = cup.Presses[#cup.Presses]
	if last and not last.Stop then
		last.Stop = math.max(at, last.Start)
		publish(cup)
	end
end

-- Moves the cup to `to`; clients glide it there from where it was.
local function move(cup: Cup, to: CFrame)
	local model = cup.Model
	model:SetAttribute("MoveFrom", model:GetPivot())
	model:SetAttribute("MoveTo", to)
	model:SetAttribute("MovedAt", Workspace:GetServerTimeNow())
	model:PivotTo(to)
end

-- How much the diner's cups shrink so the largest fits under its lowest nozzle.
local function scaleFor(diner: Handles.DinerHandles): number
	local known = scales[diner.Index]
	if known then
		return known
	end
	local clearance = math.huge
	for _, nozzle in diner.Stations.Drinks.Nozzles do
		local gap = lowest(nozzle.Part) - nozzle.Spot.Position.Y
		if gap > 0.6 then
			clearance = math.min(clearance, gap)
		end
	end
	local scale = if clearance < math.huge then math.clamp((clearance - 0.2) / SIZES.L.Height, 0.55, 1) else 1
	scales[diner.Index] = scale
	return scale
end

-------------------------------------------------------------------------------------------------
-- Actions

type Handler = (player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any }) -> ()
local handlers: { [string]: Handler } = {}

local function validNumber(value: any): number?
	if typeof(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

handlers.Cup = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	local ticket = validNumber(data.Ticket)
	local size = data.Size
	if typeof(size) ~= "string" or not SIZES[size] or not ticket then
		return
	end
	local handles = diner.Stations.Drinks
	local stack = handles.Cups[size]
	if not stack then
		return
	end
	if session.Cup then
		Notify.toast(player, "One cup at a time: lid this one or trash it.", "info")
		return
	end
	if not Tickets.needs(player, ticket, "Drinks") then
		Notify.toast(player, "That ticket doesn't need a drink.", "info")
		return
	end
	local scale = scaleFor(diner)
	local dims = SIZES[size]
	local height, radius = dims.Height * scale, dims.Radius * scale
	-- In hand: floating just over its stack.
	local hand = CFrame.new(stack.Position.X, highest(stack) + 0.35, stack.Position.Z)
	local model = buildCup(hand, height, radius)
	local cup: Cup = {
		Ticket = ticket,
		Size = size,
		Flavor = nil,
		Ice = false,
		Presses = {},
		Model = model,
		Where = "Hand",
		Inner = height - FLOOR,
		Radius = radius - 0.05,
		Outer = radius,
		Cube = 0.2 * scale,
	}
	model:SetAttribute("Owner", player.UserId)
	model:SetAttribute("Diner", diner.Index)
	model:SetAttribute("Ticket", ticket)
	model:SetAttribute("Size", size)
	model:SetAttribute("FoamGuard", Progression.owns(player, "foam_guard"))
	model:SetAttribute("Glow", Progression.owns(player, "fill_glow"))
	model:SetAttribute("Lidded", false)
	model:SetAttribute("IceAt", 0)
	model:SetAttribute("Floor", FLOOR)
	model:SetAttribute("Inner", cup.Inner)
	model:SetAttribute("Radius", cup.Radius)
	model:SetAttribute("Outer", cup.Outer)
	model:SetAttribute("Cube", cup.Cube)
	model:SetAttribute("Line", D.Line)
	model:SetAttribute("StreamTop", 0)
	model:SetAttribute("MoveFrom", hand * CFrame.new(0, -0.5, 0))
	model:SetAttribute("MoveTo", hand)
	model:SetAttribute("MovedAt", Workspace:GetServerTimeNow())
	publish(cup)
	model.Parent = liveOf(diner)
	CollectionService:AddTag(model, TAG_CUP)
	session.Cup = cup
end

handlers.Place = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	local flavor = data.Flavor
	local cup = session.Cup
	if typeof(flavor) ~= "string" or not cup then
		return
	end
	local item = Menu.get(flavor)
	local nozzle = diner.Stations.Drinks.Nozzles[flavor]
	if not item or item.Category ~= "Drink" or not nozzle then
		return
	end
	if cup.Flavor == flavor and cup.Where == "Tap" then
		return
	end
	if #cup.Presses > 0 then
		Notify.toast(player, "This cup already has a drink in it.", "info")
		return
	end
	if not Progression.unlocked(player)[flavor] then
		Notify.toast(player, string.format("🔒 %s unlocks at rank %d.", item.Name, item.Rank), "info")
		return
	end
	cup.Flavor = flavor
	cup.Where = "Tap"
	cup.Model:SetAttribute("StreamTop", lowest(nozzle.Part))
	move(cup, nozzle.Spot)
	publish(cup)
end

handlers.Ice = function(player: Player, session: Session, _diner: Handles.DinerHandles, _data: { [string]: any })
	local cup = session.Cup
	if not cup then
		Notify.toast(player, "Grab a cup first.", "info")
		return
	end
	if cup.Ice then
		return
	end
	if #cup.Presses > 0 then
		Notify.toast(player, "Ice goes in before the drink.", "info")
		return
	end
	cup.Ice = true
	addIce(cup, cup.Model:GetPivot())
	cup.Model:SetAttribute("IceAt", Workspace:GetServerTimeNow())
	publish(cup)
end

handlers.PourStart = function(_player: Player, session: Session, _diner: Handles.DinerHandles, data: { [string]: any })
	local cup = session.Cup
	if not cup or cup.Where ~= "Tap" or not cup.Flavor or pouring(cup) then
		return
	end
	local at = Cooking.actionTime(data.At, Workspace:GetServerTimeNow())
	local last = cup.Presses[#cup.Presses]
	if last and last.Stop then
		at = math.max(at, last.Stop)
	end
	table.insert(cup.Presses, { Start = at })
	publish(cup)
end

handlers.PourStop = function(_player: Player, session: Session, _diner: Handles.DinerHandles, data: { [string]: any })
	local cup = session.Cup
	if cup and pouring(cup) then
		stopPour(cup, Cooking.actionTime(data.At, Workspace:GetServerTimeNow()))
	end
end

handlers.Lid = function(player: Player, session: Session, _diner: Handles.DinerHandles, data: { [string]: any })
	local cup = session.Cup
	if not cup then
		Notify.toast(player, "Grab a cup first.", "info")
		return
	end
	local now = Workspace:GetServerTimeNow()
	if pouring(cup) then
		stopPour(cup, now)
	end
	if #cup.Presses == 0 or not cup.Flavor then
		Notify.toast(player, "Pour the drink first: hold on the tap.", "info")
		return
	end
	local ticketId = cup.Ticket
	if not Tickets.needs(player, ticketId, "Drinks") then
		local other = validNumber(data.Ticket)
		if other and Tickets.needs(player, other, "Drinks") then
			ticketId = other
		else
			Notify.toast(player, "No ticket needs this drink now: pick one that does, or trash it.", "info")
			return
		end
	end
	local ticket = Tickets.get(player, ticketId)
	local spec = if ticket then ticket.Order.Drink else nil
	if not spec then
		return
	end
	local last = cup.Presses[#cup.Presses]
	local level = Cooking.drinkLevel(cup.Size, cup.Presses, cup.Ice, math.max(now, last.Stop or now))
	local result: Scoring.DrinkResult = { Flavor = cup.Flavor :: string, Size = cup.Size, Level = level, Ice = cup.Ice }
	local score = Scoring.drink(spec, result)
	local model = cup.Model
	CollectionService:RemoveTag(model, TAG_CUP)
	finish(cup, level)
	model.Name = "Drink" .. ticketId
	model:SetAttribute("Ticket", ticketId)
	model:SetAttribute("Part", "Drinks")
	if not Tickets.setPart(player, ticketId, "Drinks", result, score, model) then
		-- Tickets turned it down (a race with the ticket closing): the lidded cup is no use to anyone now.
		model:Destroy()
		session.Cup = nil
		Notify.toast(player, "That ticket can't take a drink now.", "bad")
		return
	end
	session.Cup = nil
	Progression.bump(player, "DrinksPoured")
	fx(player, "Lidded", { Ticket = ticketId, Score = math.floor(score + 0.5), Level = level })
end

handlers.Trash = function(_player: Player, session: Session, _diner: Handles.DinerHandles, _data: { [string]: any })
	clearCup(session)
end

local function onAction(player: Player, action: any, data: any)
	if typeof(action) ~= "string" then
		return
	end
	local handler = handlers[action]
	if not handler then
		return
	end
	if data == nil then
		data = {}
	elseif typeof(data) ~= "table" then
		return
	end
	local diner = Stations.diner(player, "Drinks")
	if not diner then
		return
	end
	local session = sessionOf(player, diner)
	if not allow(session) then
		return
	end
	handler(player, session, diner, data)
end

-- Pours that never got their "PourStop" end by themselves.
local function tick()
	local now = Workspace:GetServerTimeNow()
	for _, session in sessions do
		local cup = session.Cup
		if cup and pouring(cup) then
			local last = cup.Presses[#cup.Presses]
			if now - last.Start > MAX_POUR then
				stopPour(cup, last.Start + MAX_POUR)
			end
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Start-up

-- Marks the fountain's cup stacks, taps, ice lever, lids and trash so clients can tell what was clicked.
local function prepare(diner: Handles.DinerHandles)
	local handles = diner.Stations.Drinks
	local function mark(part: BasePart?, role: string, item: string?)
		if part then
			part:SetAttribute("DrinksRole", role)
			part:SetAttribute("DrinksItem", item)
			part:SetAttribute("DrinksDiner", diner.Index)
			CollectionService:AddTag(part, TAG_ROLE)
		end
	end
	for size, part in handles.Cups do
		mark(part, "Cup", size)
	end
	for flavor, nozzle in handles.Nozzles do
		mark(nozzle.Part, "Tap", flavor)
	end
	mark(handles.Ice, "Ice", nil)
	mark(handles.Lids, "Lids", nil)
	mark(handles.Trash, "Trash", nil)
	scaleFor(diner)
end

function Drinks.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	local world = ctx.World
	if world then
		for _, diner in world.Diners do
			local ok, err = pcall(prepare, diner)
			if not ok then
				warn("[Drinks] couldn't set up the fountain of diner " .. diner.Index .. ": " .. tostring(err))
			end
		end
	end
end

function Drinks.start()
	Remotes.get("Drinks").OnServerEvent:Connect(onAction)
	Stations.Left:Connect(function(player: Player, station: string)
		-- Walking away lets go of the tap.
		local session = sessions[player]
		local cup = session and session.Cup
		if station == "Drinks" and cup and pouring(cup) then
			stopPour(cup, Workspace:GetServerTimeNow())
		end
	end)
	Plots.Released:Connect(function(player: Player)
		reset(player)
	end)
	Players.PlayerRemoving:Connect(reset)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(tick)
			if not ok then
				warn("[Drinks] " .. tostring(err))
			end
		end
	end)
end

return Drinks
