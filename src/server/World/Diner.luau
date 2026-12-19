--!strict
-- One diner on Maple Street (called by World/World for each lot): a 60 x 48 retro diner built around its
-- Origin (the lot's middle on the ground, looking at the road). Returns its DinerHandles (World/Handles).
--
-- Plan (diner-local: X east, Y up, Z towards the back; the glass front is at Z = -24, the road beyond it):
--   * the front: big windows over a kick plate in the diner's accent colour, the door at X 16.5..22.5 (its
--     leaves stand open), the OPEN/CLOSED sign on the pier east of the door, the nameplate above the door, a
--     neon-style "DINER" board on the roof;
--   * the lobby (Z -24..-3.5): a window bar with six stools along the glass (seats 1-6), a booth in the
--     north-west corner against the counter (seats 7-8) and one in the south-west window corner (9-10); the
--     line runs straight from just inside the door to the register (Queue[1]); the pick-up spot is in front of
--     the pass; everything customers walk between is open floor;
--   * the counter (Z -3.5..-0.5): the register at X 18.3, the pass (four tray spots) to its west, the ticket
--     rail over the pass, the menu board and signs on the header above; a gap at the east end leads behind it;
--   * the open kitchen (Z -0.5..23): see World/Kitchen.
local Handles = require(script.Parent.Handles)
local Parts = require(script.Parent.Parts)
local Style = require(script.Parent.Style)
local Kitchen = require(script.Parent.Kitchen)
local Decor = require(script.Parent.Decor)

local Diner = {}

local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local PLASTER = Enum.Material.Plaster
local DECO = Parts.DECO
local GLASS: Parts.Opts = { Transparency = 0.62, Reflectance = 0.08, Shadow = false }

-- The way in, the line and the counter (diner-local).
local DOOR_X1, DOOR_X2, DOOR_TOP = 16.5, 22.5, 9.0
local LINE_X = 18.3 -- the way in, the queue and the register
local EXIT_X = 21.0 -- the way out
local EXIT_IN = -18.2 -- where the way out starts, inside the door (walkouts from every seat reach it in a clear line)
local QUEUE_FRONT, QUEUE_STEP, QUEUE_SPOTS = -5.4, 2.5, 6
local PICKUP_X = 7.5
local PASS_X = { 13.5, 9.5, 5.5, 1.5 } -- nearest the register first
local RAIL_FIRST, RAIL_STEP, RAIL_SPOTS, RAIL_Y, RAIL_Z = 13.35, -1.75, 8, 11.42, -1.2 -- from the register end
local COUNTER_X1, COUNTER_X2 = -29.0, 25.2 -- the gap from 25.2 to the east wall leads behind the counter

local TURN = CFrame.Angles(0, math.pi, 0)

local function B(parent: Instance, o: CFrame, x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.box(parent, Vector3.new(x1, y1, z1), Vector3.new(x2, y2, z2), color, material, opts, o)
end

local function P(o: CFrame, x: number, y: number, z: number): Vector3
	return o * Vector3.new(x, y, z)
end

-- A CFrame at (x, y, z) looking along the local direction `look` (flat).
local function F(o: CFrame, x: number, y: number, z: number, look: Vector3): CFrame
	local at = Vector3.new(x, y, z)
	return o * CFrame.lookAt(at, at + look)
end

local function named(name: string, base: Parts.Opts?): Parts.Opts
	local out: Parts.Opts = {}
	if base then
		for key, value in base :: any do
			(out :: any)[key] = value
		end
	end
	out.Name = name
	return out
end

-------------------------------------------------------------------------------------------------
-- The building

type Shell = { Door: BasePart, Sign: BasePart, Nameplate: BasePart }

local function shell(model: Model, o: CFrame, index: number, accent: Color3): Shell
	local m = Parts.model(model, "Shell")
	-- floors: terrazzo in the lobby (and under the front wall), tiles behind the counter
	B(m, o, -30, -1, -24, 30, 0, -3.5, Style.Floor, Enum.Material.Marble, named("LobbyFloor"))
	B(m, o, -30, -1, -3.5, 30, 0, 24, Style.KitchenFloor, Enum.Material.CeramicTiles, named("KitchenFloor"))

	-- the front: kick plate, chrome sill, big windows, a solid pier east of the door for the sign
	for _, span in { { -29.2, DOOR_X1 - 0.4 }, { DOOR_X2 + 0.4, 29.2 } } do
		B(m, o, span[1], 0, -24, span[2], 1.6, -23, accent, SMOOTH)
		B(m, o, span[1], 1.6, -24.1, span[2], 1.8, -22.9, Style.Chrome, METAL, Parts.SOLID)
	end
	B(m, o, -29.2, 1.8, -23.65, DOOR_X1 - 0.4, 11.4, -23.35, Style.Glass, Enum.Material.Glass, named("Window", GLASS))
	B(m, o, 26.9, 1.8, -23.65, 29.2, 11.4, -23.35, Style.Glass, Enum.Material.Glass, named("Window", GLASS))
	B(m, o, DOOR_X2 + 0.4, 1.8, -24, 26.9, 11.4, -23, Style.Cream, PLASTER)
	B(m, o, DOOR_X1, DOOR_TOP + 0.4, -23.65, DOOR_X2, 11.4, -23.35, Style.Glass, Enum.Material.Glass, named("Transom", GLASS))
	for _, x in { -21.9, -14.3, -6.7, 0.9, 8.6 } do
		B(m, o, x - 0.25, 1.6, -24.1, x + 0.25, 11.4, -22.9, Style.Chrome, METAL, Parts.SOLID)
	end
	B(m, o, DOOR_X1 - 0.4, 0, -24.12, DOOR_X1, 11.4, -22.88, Style.Chrome, METAL, Parts.SOLID)
	B(m, o, DOOR_X2, 0, -24.12, DOOR_X2 + 0.4, 11.4, -22.88, Style.Chrome, METAL, Parts.SOLID)
	B(m, o, DOOR_X1, DOOR_TOP, -24.12, DOOR_X2, DOOR_TOP + 0.4, -22.88, Style.Chrome, METAL, Parts.SOLID)

	-- the header over the windows, with an accent band and chrome edges
	B(m, o, -30, 11.4, -24, 30, 19.5, -23, Style.Cream, PLASTER)
	B(m, o, -30.25, 11.4, -24.25, 30.25, 12.6, -23.95, accent, SMOOTH, Parts.SOLID)
	B(m, o, -30.3, 12.6, -24.3, 30.3, 12.8, -23.95, Style.Chrome, METAL, Parts.SOLID)
	B(m, o, -30.3, 19.3, -24.3, 30.3, 19.7, -23.95, Style.Chrome, METAL, Parts.SOLID)

	-- side and back walls (cream), with the accent plinth and band round the outside
	B(m, o, -30, 0, -24, -29, 19.5, 24, Style.Cream, PLASTER)
	B(m, o, 29, 0, -24, 30, 19.5, 24, Style.Cream, PLASTER)
	B(m, o, -29, 0, 23, 29, 19.5, 24, Style.Cream, PLASTER)
	B(m, o, -30.2, 0, -23, -30, 1.6, 24.2, accent, SMOOTH, Parts.SOLID)
	B(m, o, 30, 0, -23, 30.2, 1.6, 24.2, accent, SMOOTH, Parts.SOLID)
	B(m, o, -30, 0, 24, 30, 1.6, 24.2, accent, SMOOTH, Parts.SOLID)
	B(m, o, -30.25, 11.4, -23, -29.95, 12.6, 24.25, accent, SMOOTH, Parts.SOLID)
	B(m, o, 29.95, 11.4, -23, 30.25, 12.6, 24.25, accent, SMOOTH, Parts.SOLID)
	B(m, o, -30.25, 11.4, 23.95, 30.25, 12.6, 24.25, accent, SMOOTH, Parts.SOLID)
	-- rounded chrome corners at the front
	for _, x in { -30, 30 } do
		Parts.post(m, P(o, x, 0, -24), 19.9, 2.3, Style.Chrome, METAL, { Reflectance = 0.15 })
		Parts.post(m, P(o, x, 11.4, -24), 1.2, 2.45, accent, SMOOTH, Parts.SOLID)
		Parts.post(m, P(o, x, 0, -24), 1.6, 2.45, accent, SMOOTH, Parts.SOLID)
	end
	-- the back door and a dumpster in the alley
	B(m, o, 23.6, 0, 24, 27.4, 8.2, 24.25, Style.SteelDark, METAL, Parts.SOLID)
	B(m, o, 23.3, 8.2, 24, 27.7, 8.6, 24.6, accent, SMOOTH, Parts.SOLID)
	B(m, o, 6, 0, 26, 12, 3.6, 29.5, Color3.fromRGB(70, 120, 90), METAL)
	B(m, o, 5.9, 3.6, 25.9, 12.1, 3.9, 29.6, Color3.fromRGB(50, 90, 66), METAL, Parts.SOLID)

	-- ceiling and roof, a rooftop unit and the neon-style sign board
	B(m, o, -29, 18, -23, 29, 19, 23, Style.Ivory, PLASTER, named("Ceiling"))
	B(m, o, -29, 19, -23, 29, 19.05, 23, Color3.fromRGB(150, 150, 156), Enum.Material.Concrete, DECO)
	B(m, o, 6, 19, 8, 13, 21.6, 14, Style.Steel, METAL, Parts.SOLID)
	Parts.post(m, P(o, -8, 19, 14), 2.4, 1.2, Style.SteelDark, METAL, Parts.SOLID)
	local sx1, sx2, sy1, sy2, sz = -17.0, 9.0, 21.0, 26.0, -22.0
	for _, x in { sx1 + 3, sx2 - 3 } do
		B(m, o, x - 0.3, 19, sz - 0.3, x + 0.3, sy1, sz + 0.3, Style.SteelDark, METAL, Parts.SOLID)
	end
	local board = B(m, o, sx1, sy1, sz - 0.4, sx2, sy2, sz + 0.4, accent, SMOOTH, named("RoofSign", Parts.SOLID))
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RoofSignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.MaxDistance = 600
	local function line(text: string, y: number, h: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.04, y)
		label.Size = UDim2.fromScale(0.92, h)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = color
		label.TextStrokeColor3 = Style.Ink
		label.TextStrokeTransparency = 0.5
		label.Text = text
		label.Parent = gui
	end
	line("DINER", 0.06, 0.6, Style.White)
	line("🍔 BURGERS · FRIES · SODAS 🥤", 0.68, 0.26, Color3.fromRGB(255, 236, 170))
	gui.Parent = board
	local tubes = {
		B(m, o, sx1 - 0.15, sy2, sz - 0.55, sx2 + 0.15, sy2 + 0.2, sz - 0.35, Style.White, Enum.Material.Neon, DECO),
		B(m, o, sx1 - 0.15, sy1 - 0.2, sz - 0.55, sx2 + 0.15, sy1, sz - 0.35, Style.White, Enum.Material.Neon, DECO),
		B(m, o, sx1 - 0.15, sy1, sz - 0.55, sx1 + 0.05, sy2, sz - 0.35, Style.White, Enum.Material.Neon, DECO),
		B(m, o, sx2 - 0.05, sy1, sz - 0.55, sx2 + 0.15, sy2, sz - 0.35, Style.White, Enum.Material.Neon, DECO),
	}
	for _, tube in tubes do
		tube:AddTag("FlipNeon")
	end
	local star = Parts.ball(m, P(o, sx2 + 1.4, sy2 - 0.2, sz), 1.6, Style.Mustard, Enum.Material.Neon, DECO)
	star:AddTag("FlipNeon")
	Parts.rod(m, P(o, sx2, sy2 - 0.4, sz), P(o, sx2 + 1.0, sy2 - 0.25, sz), 0.12, Style.Chrome, METAL, DECO)

	-- the nameplate above the door (Plots writes the diner's name on NameGui.Text)
	local plate = B(m, o, 10.6, 13.15, -24.62, 28.0, 16.75, -24.3, Style.Cream, SMOOTH, named("Nameplate", Parts.SOLID))
	Parts.text(plate, Enum.NormalId.Front, string.format("Diner No. %d", index), {
		Name = "NameGui",
		LabelName = "Text",
		Color = accent,
		Stroke = Style.Ink,
		StrokeTransparency = 0.55,
		PixelsPerStud = 40,
		Light = 0.15,
		Padding = 0.07,
		MaxDistance = 400,
	})
	B(m, o, 10.4, 12.95, -24.7, 28.2, 13.15, -24.3, Style.Chrome, METAL, DECO)
	B(m, o, 10.4, 16.75, -24.7, 28.2, 16.95, -24.3, Style.Chrome, METAL, DECO)
	B(m, o, 10.4, 13.15, -24.7, 10.6, 16.75, -24.3, Style.Chrome, METAL, DECO)
	B(m, o, 28.0, 13.15, -24.7, 28.2, 16.75, -24.3, Style.Chrome, METAL, DECO)

	-- the OPEN / CLOSED sign on the pier east of the door (Service paints SignGui and puts its prompt here)
	local sign = B(m, o, 23.25, 4.5, -24.42, 26.55, 6.9, -24.12, Style.White, SMOOTH, named("Sign", Parts.SOLID))
	Parts.text(sign, Enum.NormalId.Front, "CLOSED", {
		Name = "SignGui",
		Color = Style.White,
		Background = Style.Cherry,
		Border = Style.Cream,
		PixelsPerStud = 50,
		Light = 0.15,
		Round = 0.14,
	})
	B(m, o, 23.15, 4.4, -24.2, 26.65, 7.0, -24.0, Style.Chrome, METAL, DECO)

	-- a canopy over the door and a mat in front of it
	B(m, o, 15.6, 9.7, -26.6, 23.4, 10.05, -24.0, accent, SMOOTH, Parts.SOFT)
	B(m, o, 15.6, 9.62, -26.7, 23.4, 9.72, -26.5, Style.Chrome, METAL, DECO)
	for _, x in { 16.0, 23.0 } do
		Parts.rod(m, P(o, x, 9.75, -26.4), P(o, x, 12.4, -24.1), 0.1, Style.Chrome, METAL, DECO)
	end
	B(m, o, 17.0, 0, -27.4, 22.0, 0.04, -24.2, Style.Rubber, Enum.Material.Fabric, DECO)

	-- the door leaves stand open against the jambs (the west one is the Door handle)
	local door: BasePart? = nil
	for side, hinge in { DOOR_X1, DOOR_X2 } do
		local inward = if side == 1 then 1 else -1
		local x1, x2 = hinge, hinge + inward * 0.22
		local lo, hi = math.min(x1, x2), math.max(x1, x2)
		local glass = B(m, o, lo + 0.02, 0.5, -22.85, hi - 0.02, 8.6, -20.15, Style.Glass, Enum.Material.Glass, named(if side == 1 then "Door" else "DoorEast", { Transparency = 0.5, Shadow = false }))
		B(m, o, lo, 0.1, -22.95, hi, 0.5, -20.05, Style.Chrome, METAL, DECO)
		B(m, o, lo, 8.6, -22.95, hi, 8.95, -20.05, Style.Chrome, METAL, DECO)
		B(m, o, lo, 0.5, -20.25, hi, 8.6, -20.05, Style.Chrome, METAL, DECO)
		B(m, o, lo - 0.08, 3.8, -21.6, hi + 0.08, 4.2, -20.6, Style.Chrome, METAL, DECO)
		if side == 1 then
			door = glass
		end
	end

	return { Door = door :: BasePart, Sign = sign, Nameplate = plate }
end

-------------------------------------------------------------------------------------------------
-- The lobby: walls, lights, the counter and header, the window bar, line and pick-up marks

local function pendant(parent: Instance, o: CFrame, x: number, z: number, low: number)
	Parts.rod(parent, P(o, x, 18, z), P(o, x, low + 0.75, z), 0.07, Style.Black, SMOOTH, DECO)
	Parts.post(parent, P(o, x, low + 0.15, z), 0.65, 1.5, Style.Cherry, SMOOTH, DECO)
	Parts.post(parent, P(o, x, low + 0.8, z), 0.2, 0.7, Style.Chrome, METAL, DECO)
	local bulb = Parts.ball(parent, P(o, x, low + 0.12, z), 0.6, Color3.fromRGB(255, 240, 214), Enum.Material.Neon, DECO)
	Parts.pointLight(bulb, 13, 0.85, Style.Warm)
end

type Counter = { Pass: { CFrame }, TicketRail: { CFrame } }

local function lobby(model: Model, o: CFrame, accent: Color3): Counter
	local m = Parts.model(model, "Lobby")
	-- teal tiles low on the side walls, a chrome rail, a teal stripe high up
	for _, side in { -1, 1 } do
		local xa, xb = side * 29, side * 28.88
		B(m, o, math.min(xa, xb), 0, -23, math.max(xa, xb), 3.2, -3.5, Style.Teal, Enum.Material.CeramicTiles, DECO)
		B(m, o, math.min(xa, xb) - 0.04, 3.2, -23, math.max(xa, xb) + 0.04, 3.42, -3.5, Style.Chrome, METAL, DECO)
		B(m, o, math.min(xa, xb), 9.6, -23, math.max(xa, xb), 10.1, -3.5, Style.Teal, SMOOTH, DECO)
	end
	-- the counter
	B(m, o, COUNTER_X1, 0, -3.5, COUNTER_X2, 0.3, -0.5, Style.Rubber, SMOOTH, Parts.SOLID)
	B(m, o, COUNTER_X1, 0.3, -3.42, COUNTER_X2, 3.1, -0.5, Style.Cherry, SMOOTH, named("Counter", Parts.SOLID))
	B(m, o, COUNTER_X1, 0.3, -0.62, COUNTER_X2, 3.1, -0.5, Style.Steel, METAL, DECO)
	B(m, o, COUNTER_X1, 3.1, -3.75, COUNTER_X2 + 0.2, 3.4, -0.4, Style.Ivory, Enum.Material.Marble, named("CounterTop"))
	B(m, o, COUNTER_X1, 3.04, -3.88, COUNTER_X2 + 0.2, 3.42, -3.72, Style.Chrome, METAL, DECO)
	B(m, o, COUNTER_X2, 0, -3.6, COUNTER_X2 + 0.2, 3.1, -0.5, Style.Chrome, METAL, Parts.SOLID)
	-- the header over the counter, its menu board and signs
	B(m, o, -29, 12, -3.6, 29, 18, -0.4, Style.Cream, PLASTER, named("Header"))
	B(m, o, -29, 12, -3.72, 29, 12.55, -3.6, Style.Teal, SMOOTH, DECO)
	local menu = B(m, o, -17.6, 12.95, -3.82, -0.4, 17.45, -3.62, Style.Chalk, SMOOTH, named("MenuBoard", DECO))
	Parts.text(menu, Enum.NormalId.Front, "MENU\n🍔 Burgers just how you like them\n🍟 Fries, golden and hot  ·  🥤 Fountain sodas", {
		Font = Enum.Font.PatrickHand,
		Color = Color3.fromRGB(246, 244, 232),
		PixelsPerStud = 36,
		Padding = 0.06,
		Light = 0.3,
	})
	for _, edge in { { -17.8, 12.75, -0.2, 12.95 }, { -17.8, 17.45, -0.2, 17.65 }, { -17.8, 12.95, -17.6, 17.45 }, { -0.4, 12.95, -0.2, 17.45 } } do
		B(m, o, edge[1], edge[2], -3.86, edge[3], edge[4], -3.6, Style.Wood, Enum.Material.Wood, DECO)
	end
	local order = B(m, o, 15.0, 12.85, -3.84, 21.6, 14.75, -3.62, Style.Cherry, SMOOTH, named("OrderSign", DECO))
	Parts.text(order, Enum.NormalId.Front, "🧾 ORDER HERE", { Color = Style.White, PixelsPerStud = 40, Light = 0.2 })
	local pickup = B(m, o, 3.4, 12.85, -3.84, 11.6, 14.75, -3.62, Style.Teal, SMOOTH, named("PickupSign", DECO))
	Parts.text(pickup, Enum.NormalId.Front, "🛎️ PICK UP", { Color = Style.White, PixelsPerStud = 40, Light = 0.2 })
	-- a wall clock on the header
	local face = Parts.cylinder(m, o * CFrame.new(-23.5, 15.2, -3.72) * CFrame.Angles(0, math.pi / 2, 0), 0.16, 3.2, Style.Ivory, SMOOTH, DECO)
	face.Name = "Clock"
	Parts.cylinder(m, o * CFrame.new(-23.5, 15.2, -3.66) * CFrame.Angles(0, math.pi / 2, 0), 0.12, 3.5, accent, SMOOTH, DECO)
	Parts.block(m, o * CFrame.new(-23.5, 15.65, -3.84), Vector3.new(0.14, 1.0, 0.04), Style.Ink, SMOOTH, DECO)
	Parts.block(m, o * CFrame.new(-23.2, 15.2, -3.84) * CFrame.Angles(0, 0, math.rad(-60)), Vector3.new(0.12, 0.75, 0.04), Style.Cherry, SMOOTH, DECO)

	-- the pass: four tray spots on the counter, a heat strip over them and the ticket rail behind
	local pass: { CFrame } = {}
	for _, x in PASS_X do
		table.insert(pass, o * CFrame.new(x, 3.4, -2.0))
		B(m, o, x - 1.85, 3.4, -3.25, x + 1.85, 3.42, -0.75, Style.Rubber, SMOOTH, DECO)
	end
	local strip = B(m, o, -0.3, 11.62, -3.1, 15.3, 11.95, -2.5, Style.CherryDeep, SMOOTH, DECO)
	B(m, o, 0.0, 11.56, -3.0, 15.0, 11.62, -2.6, Color3.fromRGB(255, 140, 90), Enum.Material.Neon, DECO)
	Parts.surfaceLight(strip, Enum.NormalId.Bottom, 9, 1.1, Color3.fromRGB(255, 160, 110), 120)
	local railLength = (RAIL_SPOTS - 1) * math.abs(RAIL_STEP) + 1.6
	local railMid = RAIL_FIRST + (RAIL_SPOTS - 1) * RAIL_STEP / 2
	Parts.cylinder(m, o * CFrame.new(railMid, RAIL_Y + 0.13, RAIL_Z), railLength, 0.22, Style.Chrome, METAL, named("TicketRail", DECO))
	for _, x in { railMid - railLength / 2 + 0.3, railMid + railLength / 2 - 0.3 } do
		B(m, o, x - 0.06, RAIL_Y + 0.13, RAIL_Z - 0.06, x + 0.06, 12, RAIL_Z + 0.06, Style.Chrome, METAL, DECO)
	end
	local rail: { CFrame } = {}
	for spot = 1, RAIL_SPOTS do
		table.insert(rail, o * CFrame.new(RAIL_FIRST + (spot - 1) * RAIL_STEP, RAIL_Y, RAIL_Z) * TURN)
	end

	-- the window bar along the glass, west of the door
	B(m, o, -18, 3.15, -23, 11.5, 3.4, -21.4, Style.Ivory, Enum.Material.Marble, named("WindowBar"))
	B(m, o, -18, 3.08, -21.5, 11.5, 3.42, -21.36, Style.Chrome, METAL, DECO)
	for _, x in { -16.5, -6.5, 3.5, 10.5 } do
		B(m, o, x - 0.1, 2.3, -23, x + 0.1, 3.15, -22.2, Style.Chrome, METAL, DECO)
	end

	-- marks on the floor: the line's spots and the pick-up spot
	for spot = 1, QUEUE_SPOTS do
		Parts.disc(m, P(o, LINE_X, 0.03, QUEUE_FRONT - (spot - 1) * QUEUE_STEP), 0.03, 1.7, Style.Teal, SMOOTH, DECO)
	end
	B(m, o, PICKUP_X - 1.4, 0, -6.8, PICKUP_X + 1.4, 0.035, -4.0, Style.Mustard, SMOOTH, DECO)

	-- lights: pendants over the window bar and the booths, panels in the ceiling
	for _, x in { -12.45, -3.25, 5.95 } do
		pendant(m, o, x, -21.2, 10.6)
	end
	pendant(m, o, -25.6, -20.6, 10.4)
	pendant(m, o, -26.7, -7.3, 10.4)
	for _, x in { -12, 12 } do
		local panel = B(m, o, x - 8, 17.82, -14.6, x + 8, 18, -11.6, Color3.fromRGB(255, 248, 232), Enum.Material.Neon, DECO)
		Parts.surfaceLight(panel, Enum.NormalId.Bottom, 20, 1.0, Style.Warm, 120)
	end
	return { Pass = pass, TicketRail = rail }
end

-------------------------------------------------------------------------------------------------
-- Waiting seats: stools 1-6 along the window bar (1-4 from the start, 5-6 with More Stools), the corner
-- booth 7-8 and the window booth 9-10. Each seat is its own Model so Plots can hide it.

local SIT_ABOVE = 0.85 -- a seated customer's root above the cushion

local function stool(folder: Instance, o: CFrame, index: number, x: number): Handles.SeatSlot
	local z = -20.2
	local m = Parts.model(folder, "Seat" .. index)
	Parts.disc(m, P(o, x, 0.14, z), 0.14, 1.4, Style.Chrome, METAL, Parts.SOLID)
	Parts.post(m, P(o, x, 0.14, z), 2.0, 0.32, Style.Chrome, METAL, Parts.SOLID)
	Parts.disc(m, P(o, x, 0.95, z), 0.08, 1.25, Style.Chrome, METAL, DECO)
	Parts.disc(m, P(o, x, 2.2, z), 0.1, 1.72, Style.Chrome, METAL, DECO)
	local seat = Parts.disc(m, P(o, x, 2.5, z), 0.34, 1.6, Style.Cherry, Enum.Material.Leather, named("Seat"))
	return {
		Index = index,
		Model = m,
		Seat = seat,
		SitCFrame = F(o, x, 2.5 + SIT_ABOVE, z, Vector3.new(0, 0, -1)),
		Stand = P(o, x, 0, -17.9),
	}
end

-- A booth bench: its base, cushion (the Seat) and backrest, given the cushion's box and the backrest's box.
local function bench(m: Model, o: CFrame, cushion: { number }, back: { number }): BasePart
	B(m, o, cushion[1], 0, cushion[2], cushion[3], 1.5, cushion[4], Style.CherryDeep, SMOOTH, Parts.SOLID)
	local seat = B(m, o, cushion[1], 1.5, cushion[2], cushion[3], 1.9, cushion[4], Style.Cherry, Enum.Material.Leather, named("Seat"))
	B(m, o, back[1], 1.5, back[2], back[3], 4.3, back[4], Style.Cherry, Enum.Material.Leather, Parts.SOLID)
	B(m, o, back[1] - 0.03, 4.3, back[2] - 0.03, back[3] + 0.03, 4.45, back[4] + 0.03, Style.Cream, SMOOTH, DECO)
	return seat
end

local function booth(folder: Instance, o: CFrame, index: number): Handles.SeatSlot
	local m = Parts.model(folder, "Seat" .. index)
	local seat: BasePart
	local sit: CFrame
	local stand: Vector3
	local top = 1.9 + SIT_ABOVE
	if index == 7 or index == 8 then
		-- the corner booth: benches facing each other across a table that runs out from the west wall
		if index == 7 then
			seat = bench(m, o, { -29, -10.2, -24.2, -8.7 }, { -29, -10.7, -24.2, -10.2 })
			sit = F(o, -25.6, top, -9.45, Vector3.new(0, 0, 1))
			stand = P(o, -22.6, 0, -9.45)
			B(m, o, -29, 2.5, -8.6, -24.4, 2.7, -6.0, Style.Ivory, Enum.Material.Marble, Parts.SOLID)
			B(m, o, -24.5, 2.45, -8.65, -24.3, 2.72, -5.95, Style.Chrome, METAL, DECO)
			Parts.post(m, P(o, -26.7, 0, -7.3), 2.5, 0.45, Style.Chrome, METAL, Parts.SOLID)
			Parts.disc(m, P(o, -26.7, 0.12, -7.3), 0.12, 1.6, Style.Chrome, METAL, DECO)
		else
			seat = bench(m, o, { -29, -5.9, -24.2, -4.4 }, { -29, -4.4, -24.2, -3.9 })
			sit = F(o, -25.6, top, -5.15, Vector3.new(0, 0, -1))
			stand = P(o, -22.6, 0, -5.15)
		end
	else
		-- the window booth: a table out from the glass, benches along it facing each other
		if index == 9 then
			seat = bench(m, o, { -28.5, -22.9, -27.0, -18.3 }, { -29, -22.9, -28.5, -18.3 })
			sit = F(o, -27.75, top, -19.6, Vector3.new(1, 0, 0))
			stand = P(o, -27.75, 0, -16.9)
			B(m, o, -26.9, 2.5, -22.9, -24.3, 2.7, -18.6, Style.Ivory, Enum.Material.Marble, Parts.SOLID)
			B(m, o, -26.95, 2.45, -18.7, -24.25, 2.72, -18.5, Style.Chrome, METAL, DECO)
			Parts.post(m, P(o, -25.6, 0, -20.75), 2.5, 0.45, Style.Chrome, METAL, Parts.SOLID)
			Parts.disc(m, P(o, -25.6, 0.12, -20.75), 0.12, 1.6, Style.Chrome, METAL, DECO)
		else
			seat = bench(m, o, { -24.2, -22.9, -22.7, -18.3 }, { -22.7, -22.9, -22.2, -18.3 })
			sit = F(o, -23.45, top, -19.6, Vector3.new(-1, 0, 0))
			stand = P(o, -23.45, 0, -16.9)
		end
	end
	return { Index = index, Model = m, Seat = seat, SitCFrame = sit, Stand = stand }
end

local STOOLS_X = { -10.15, -5.55, -0.95, 3.65, -14.75, 8.25 } -- seats 1-6

local function seats(model: Model, o: CFrame): { Handles.SeatSlot }
	local folder = Parts.folder(model, "Seats")
	local out: { Handles.SeatSlot } = {}
	for index, x in STOOLS_X do
		table.insert(out, stool(folder, o, index, x))
	end
	for index = 7, 10 do
		table.insert(out, booth(folder, o, index))
	end
	return out
end

-------------------------------------------------------------------------------------------------

-- Builds diner `index` at `origin` (in a Model parented to `parent` once it's finished) and returns its handles.
function Diner.build(parent: Instance, index: number, origin: CFrame, accent: Color3): Handles.DinerHandles
	local o = origin
	local model = Parts.model(nil, "Diner" .. index)
	model:SetAttribute("Index", index)
	model.WorldPivot = o

	local built = shell(model, o, index, accent)
	local counter = lobby(model, o, accent)
	local seatList = seats(model, o)
	local kitchen = Kitchen.build(model, o)
	local decor = Decor.build(model, o, accent)
	Parts.folder(model, "Live")

	local queue: { CFrame } = {}
	for spot = 1, QUEUE_SPOTS do
		table.insert(queue, F(o, LINE_X, 0, QUEUE_FRONT - (spot - 1) * QUEUE_STEP, Vector3.new(0, 0, 1)))
	end
	-- the register's ordering spot is the front of the line
	queue[1] = kitchen.Stations.Register.Customer

	local handles: Handles.DinerHandles = {
		Index = index,
		Model = model,
		Origin = o,
		Stations = kitchen.Stations,
		Kitchen = { CFrame = o * CFrame.new(0, 4, 11.25), Size = Vector3.new(58, 8, 23.5) },
		Pass = counter.Pass,
		TicketRail = counter.TicketRail,
		Queue = queue,
		Seats = seatList,
		Pickup = F(o, PICKUP_X, 0, QUEUE_FRONT, Vector3.new(0, 0, 1)),
		Door = built.Door,
		Approach = { P(o, LINE_X, 0, -30), P(o, LINE_X, 0, -25.6), P(o, LINE_X, 0, -20.9) },
		Exit = { P(o, EXIT_X, 0, EXIT_IN), P(o, EXIT_X, 0, -25.6), P(o, EXIT_X, 0, -30) },
		Decor = decor,
		Sign = built.Sign,
		Nameplate = built.Nameplate,
		Home = F(o, 21.5, 0, 6.5, Vector3.new(-1, 0, 0)),
	}
	model.Parent = parent
	return handles
end

return Diner
