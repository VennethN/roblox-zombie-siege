--!strict
-- The build board (docs/DESIGN.md, "Build"). The cook stacks a ticket's burger: the bottom bun goes straight
-- on the board, then every other piece rides the drop arm, which swings back and forth over the bun
-- (Shared.Cooking.armOffset). A click drops the piece, and it lands as far off centre as the arm was when
-- the click happened, so a sloppy stack looks sloppy. Sauces are squeezed by holding a bottle
-- (Shared.Cooking.sauce, target 1). Wrapping the finished burger scores it (Shared.Scoring.build), scores the
-- ticket's grill part from the patties inside it (Shared.Scoring.grill) and hands it to Tickets, which puts
-- it on the ticket's serve tray.
--
-- Everything here is made of parts on the server (the arm, the pieces, the sauce drizzles, the wrapper), so
-- every player sees the same burger. The swing itself is drawn by each client (Controllers/BuildController)
-- from the attributes below, all with Shared.Cooking, so the arm on screen and the score always agree.
--
-- Actions on the "Build" remote (every one checks types, Stations.diner, the rate and unlocked items):
--   "Bun"        { Bun: string, Ticket: number }  the bottom bun onto the board: starts that ticket's burger
--   "Pick"       { Item: string }                 a cheese or topping (or, on a started burger, the top bun)
--                                                 onto the arm, which starts swinging (PickedAt)
--   "PickPatty"  { Slot: number }                 a patty from the warming tray (Grill.takeFromTray) onto the arm
--   "Drop"       { At: number }                   drops what the arm holds, where the arm was at At
--   "SauceStart" { Sauce: string, At: number }    starts squeezing a bottle; the same sauce again right after
--                                                 tops up the same drizzle
--   "SauceStop"  { At: number }                   stops squeezing
--   "Wrap"       { Ticket: number? }              wraps the burger (top bun on) for its ticket, or for Ticket if
--                                                 its own ticket no longer needs one
--   "Trash"      {}                               throws away what the arm holds, or else the whole burger
--
-- What clients read (Controllers/BuildController):
--   The drop arm, a Model tagged "Build_DropArm" in the Build station's model: attributes Diner, Board (CFrame),
--   Height, CarriageRest (CFrame of its "Carriage" model at the centre), TrashAt (Vector3), Holding (item id
--   or ""), PickedAt, Steady, and Tray (the warming tray, "slot|kind|A|B|seasoned|since|x|y|z;..."). The held
--   piece is its child "Held" (attributes Item, Height, Rest: its pivot with the arm at the centre).
--   The burger in progress, a Model "BuildBurger" tagged "Build_Burger" in the diner's Live folder:
--   attributes Owner, Diner, Ticket, Board, Items (comma list, bottom up), Top (stack height), TopOffset, Closed (top
--   bun on), and the sauce that can still be topped up: Sauce, SauceAmount, SauceTop, SauceCenter, SauceAt
--   (start of the squeeze in progress, 0 when not squeezing). Each landed piece is a child Model with Item,
--   Offset or Amount, Final (its CFrame), LandedAt and FallFrom (the height it fell from), for the fall.
-- Every piece model's pivot (its PrimaryPart "Root") is the middle of its underside. The board's bins, sauce
-- bottles, trash and wrap paper are tagged "Build_Role" with attributes BuildRole ("Bun", "Bin", "Sauce",
-- "Trash", "Wrap"), BuildItem (the Menu id) and BuildDiner (the diner's index).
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

local Build = {}

-- The Grill system's warming tray (docs/CONTRACT.md, "Grill -> Build"). Taken from ctx.Systems so the board
-- still works (without patties) if the grill failed to load.
type TrayEntry = { Result: Scoring.PattyResult, Model: Model?, Since: number }
type GrillApi = {
	tray: (player: Player) -> { [number]: TrayEntry },
	takeFromTray: (player: Player, slot: number) -> (Scoring.PattyResult?, Model?),
}

type Held = {
	Item: Menu.Item,
	Crown: boolean, -- the top bun
	PickedAt: number,
	Steady: boolean,
	Patty: Scoring.PattyResult?,
	Model: Model,
	Height: number,
	Bottom: number, -- height of its underside above the board while held
}

type Squeeze = {
	Sauce: Menu.Item,
	Presses: { Cooking.Press },
	Index: number, -- its piece in Burger.Pieces
	Open: boolean, -- being squeezed right now
	Layer: number, -- the stack height it lies on
	Center: number, -- its centre's offset along the swing
	Model: Model?, -- the drizzle as last squeezed
}

type Burger = {
	Ticket: number,
	Model: Model,
	Board: CFrame,
	Pieces: { Scoring.Piece },
	Patties: { Scoring.PattyResult },
	Top: number,
	TopOffset: number,
	Closed: boolean,
}

type Session = {
	Diner: Handles.DinerHandles,
	Burger: Burger?,
	Held: Held?,
	Squeeze: Squeeze?,
	Tokens: number,
	Refilled: number,
}

local B = StationsConfig.Build
local TRAY_SLOTS = StationsConfig.Grill.TraySlots

local TAG_ARM = "Build_DropArm"
local TAG_BURGER = "Build_Burger"
local TAG_ROLE = "Build_Role" -- the board's bins, bottles, trash and wrap
local MIN_ARM_HEIGHT = 2.6 -- studs above the board, whatever the world says, so tall burgers fit under the arm
local SUCTION = 0.3 -- the arm's suction cup, above the arm height: held pieces hang from it
local MAX_SQUEEZE = 3 -- seconds a squeeze can last before it stops by itself (a lost "SauceStop")
local BUCKET = 14 -- rate limit: a burst of this many actions ...
local REFILL = 8 -- ... then this many a second
local MAX_TILT = math.rad(9) -- how far a piece that lands off centre leans
local BUN_DROP = 0.9 -- the bottom bun drops onto the board from this high (just for show)
local TICK = 0.25 -- seconds between looks at squeezes and the warming tray

local CHROME = Color3.fromRGB(206, 212, 222)
local CHERRY = Color3.fromRGB(214, 58, 64)
local DEEP_RED = Color3.fromRGB(150, 32, 40)
local PAPER = Color3.fromRGB(250, 244, 228)
local WOOD = Color3.fromRGB(226, 196, 150)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- A cylinder part's axis is its X; this turns it to stand upright.
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local GOLDEN = 2.39996 -- the golden angle, for spreading seeds and crumbs evenly

-- The sauce drizzle: a zig-zag drawn on top of the stack. Amount 1 (the target) is one pass along the bun,
-- amount 2 a second pass across it, and past that the sauce piles up in a blob. Controllers/BuildController
-- draws the same path while you squeeze.
local DRIZZLE_HALF = 0.72
local DRIZZLE_LEGS = 6
local DRIZZLE_THICK = 0.1
local DRIZZLE_CORNERS: { Vector2 } = {}
for k = 0, DRIZZLE_LEGS do
	table.insert(DRIZZLE_CORNERS, Vector2.new(if k % 2 == 0 then -DRIZZLE_HALF else DRIZZLE_HALF, -DRIZZLE_HALF + k * 2 * DRIZZLE_HALF / DRIZZLE_LEGS))
end
for m = 1, DRIZZLE_LEGS do
	table.insert(DRIZZLE_CORNERS, Vector2.new(-DRIZZLE_HALF + m * 2 * DRIZZLE_HALF / DRIZZLE_LEGS, if m % 2 == 0 then DRIZZLE_HALF else -DRIZZLE_HALF))
end

local sessions: { [Player]: Session } = {}
local watching: { [Player]: boolean } = {} -- players at the Build station (their warming tray is mirrored)
local arms: { [number]: Model } = {} -- diner index -> its drop arm
local Grill: GrillApi? = nil
local world: Handles.WorldHandles? = nil

-------------------------------------------------------------------------------------------------
-- Parts

local function lighter(color: Color3, by: number): Color3
	return color:Lerp(WHITE, by)
end

local function darker(color: Color3, by: number): Color3
	return color:Lerp(BLACK, by)
end

local function newPart(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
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
	part.Material = material or Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function box(parent: Instance, name: string, cframe: CFrame, size: Vector3, color: Color3): Part
	return newPart(parent, name, Enum.PartType.Block, size, cframe, color)
end

-- An ellipsoid of `size` (a block with a sphere mesh fitted to it).
local function blob(parent: Instance, name: string, cframe: CFrame, size: Vector3, color: Color3): Part
	local part = newPart(parent, name, Enum.PartType.Block, size, cframe, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- An upright disc `diameter` wide and `height` tall whose underside's middle is at (x, y, z) in `at`.
local function disc(parent: Instance, name: string, at: CFrame, x: number, y: number, z: number, diameter: number, height: number, color: Color3): Part
	return newPart(parent, name, Enum.PartType.Cylinder, Vector3.new(height, diameter, diameter), at * CFrame.new(x, y + height / 2, z) * UPRIGHT, color)
end

-- A rod from `a` to `b` (positions in `at`'s space).
local function rod(parent: Instance, name: string, at: CFrame, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?): Part?
	local delta = b - a
	local length = delta.Magnitude
	if length < 1e-3 then
		return nil
	end
	local direction = delta.Unit
	local up = if math.abs(direction.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local side = direction:Cross(up).Unit
	local frame = CFrame.fromMatrix((a + b) / 2, direction, side:Cross(direction))
	return newPart(parent, name, Enum.PartType.Cylinder, Vector3.new(length, thickness, thickness), at * frame, color, material)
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

-------------------------------------------------------------------------------------------------
-- The pieces (Menu Look fields: Shape, Color, Accent, Height, Width). Each builder lays its parts in `at`,
-- a frame whose origin is the middle of the piece's underside.

-- How much a piece adds to the stack. A bun splits into a heel (the bottom) and a crown (the top).
local function pieceHeight(item: Menu.Item, crown: boolean): number
	if item.Category == "Bun" then
		return if crown then item.Height else item.Height * 0.6
	end
	return item.Height
end

local function crumbOf(item: Menu.Item): Color3
	return item.Color:Lerp(Color3.fromRGB(255, 236, 200), 0.55)
end

local function heelBun(model: Model, at: CFrame, item: Menu.Item)
	local height = pieceHeight(item, false)
	disc(model, "Heel", at, 0, 0, 0, item.Width, height - 0.05, item.Color)
	disc(model, "Crumb", at, 0, height - 0.05, 0, item.Width - 0.1, 0.05, crumbOf(item))
end

local function crownBun(model: Model, at: CFrame, item: Menu.Item)
	local height = item.Height
	local cut = 0.05
	local side = height * 0.4
	local dome = height - cut - side
	local radius = item.Width / 2
	disc(model, "Crumb", at, 0, 0, 0, item.Width - 0.1, cut, crumbOf(item))
	disc(model, "Side", at, 0, cut, 0, item.Width, side, lighter(item.Color, 0.12))
	-- The dome: an ellipsoid whose lower half hides inside the side.
	local top = blob(model, "Dome", at * CFrame.new(0, cut + side, 0), Vector3.new(item.Width, dome * 2, item.Width), item.Color)
	if item.Id == "bun_brioche" then
		top.Reflectance = 0.08
	end
	local accent = item.Accent
	if accent then
		-- Sesame seeds, or coarse salt on a pretzel bun, spread over the dome and lying flat on it.
		local salt = item.Id == "bun_pretzel"
		local count = if salt then 12 else 16
		local rng = Random.new(#item.Id * 31)
		for i = 1, count do
			local angle = i * GOLDEN
			local r = radius * 0.8 * math.sqrt((i - 0.5) / count)
			local x, z = r * math.cos(angle), r * math.sin(angle)
			local y = dome * math.sqrt(math.max(0, 1 - (r / radius) ^ 2))
			local normal = Vector3.new(x / radius ^ 2, y / dome ^ 2, z / radius ^ 2).Unit
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			local spot = CFrame.fromMatrix(Vector3.new(x, cut + side + y, z), tangent, normal) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
			if salt then
				box(model, "Salt", at * spot, Vector3.new(0.07, 0.05, 0.07), accent)
			else
				blob(model, "Seed", at * spot, Vector3.new(0.14, 0.05, 0.08), accent)
			end
		end
	end
end

local function patty(model: Model, at: CFrame, item: Menu.Item, result: Scoring.PattyResult?)
	local a = if result then result.A else StationsConfig.Grill.Targets.Medium
	local b = if result then result.B else StationsConfig.Grill.Targets.Medium
	local height, width = item.Height, item.Width
	local topColor = Cooking.pattyColor(item.Id, b)
	disc(model, "Under", at, 0, 0, 0, width - 0.05, 0.04, Cooking.pattyColor(item.Id, a))
	disc(model, "Patty", at, 0, 0.04, 0, width, height - 0.08, Cooking.pattyColor(item.Id, (a + b) / 2))
	disc(model, "Top", at, 0, height - 0.04, 0, width - 0.05, 0.04, topColor)
	if b > 0.3 then
		-- Grill marks across the top once it has seen some heat.
		local mark = darker(topColor, 0.5)
		for i = -1, 1 do
			local x = i * width * 0.2
			local chord = 2 * math.sqrt(math.max(0, (width / 2 - 0.12) ^ 2 - x * x))
			box(model, "Mark", at * CFrame.new(x, height + 0.004, 0), Vector3.new(0.08, 0.012, chord * 0.85), mark)
		end
	end
	local accent = item.Accent
	if accent then
		-- Marbling (wagyu).
		local rng = Random.new(5)
		for i = 1, 7 do
			local angle = i * GOLDEN
			local r = 0.75 * math.sqrt(i / 7)
			box(model, "Marbling", at * CFrame.new(r * math.cos(angle), height + 0.006, r * math.sin(angle)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0), Vector3.new(0.2, 0.01, 0.05), accent:Lerp(topColor, 0.35))
		end
	end
end

-- A slice of cheese: the middle lies flat and the four corners droop over the edge.
local function cheese(model: Model, at: CFrame, item: Menu.Item)
	local size, height = item.Width, item.Height
	local turned = at * CFrame.Angles(0, math.rad(18), 0)
	local flat = size * 0.7
	box(model, "Slice", turned * CFrame.new(0, height / 2, 0), Vector3.new(flat, height, flat), item.Color)
	local droop = math.rad(48)
	for i = 0, 3 do
		local angle = math.rad(45 + 90 * i)
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local hinge = outward * (flat / math.sqrt(2) - 0.22) + Vector3.new(0, height / 2, 0)
		local along = outward * math.cos(droop) - Vector3.yAxis * math.sin(droop)
		local up = outward * math.sin(droop) + Vector3.yAxis * math.cos(droop)
		box(model, "Corner", turned * CFrame.fromMatrix(hinge + along * 0.31, along, up), Vector3.new(0.62, height, 0.5), item.Color)
	end
	local accent = item.Accent
	if accent then
		local rng = Random.new(#item.Id)
		if item.Id == "pepper_jack" then
			for i = 1, 12 do
				local r = 0.7 * math.sqrt(i / 12)
				local a = i * GOLDEN
				box(model, "Pepper", turned * CFrame.new(r * math.cos(a), height + 0.004, r * math.sin(a)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0), Vector3.new(0.07, 0.01, 0.05), accent)
			end
		else
			-- Holes (Swiss).
			for i = 1, 5 do
				local r = 0.62 * math.sqrt(i / 5)
				local a = i * GOLDEN + 0.4
				disc(model, "Hole", turned, r * math.cos(a), height, r * math.sin(a), 0.16 + rng:NextNumber() * 0.12, 0.01, accent)
			end
		end
	end
end

-- Crumbled cheese (blue cheese) and anything else that comes in little chunks.
local function crumbles(model: Model, at: CFrame, item: Menu.Item)
	local rng = Random.new(11)
	local vein = item.Accent or darker(item.Color, 0.3)
	for i = 1, 10 do
		local angle = i * GOLDEN
		local r = 0.72 * math.sqrt(i / 10)
		local size = 0.2 + rng:NextNumber() * 0.14
		local spot = CFrame.new(r * math.cos(angle), size * 0.3, r * math.sin(angle)) * CFrame.Angles(rng:NextNumber() * 0.5, rng:NextNumber() * math.pi, rng:NextNumber() * 0.5)
		box(model, "Crumble", at * spot, Vector3.new(size, size * 0.7, size * 0.9), if i % 3 == 0 then vein else item.Color)
	end
end

-- Lettuce: a leaf with a ruffled edge that pokes out past the bun.
local function lettuce(model: Model, at: CFrame, item: Menu.Item)
	local width, height = item.Width, item.Height
	disc(model, "Leaf", at, 0, 0, 0, width * 0.8, height * 0.5, item.Color)
	local lobes = 11
	for i = 1, lobes do
		local angle = (i / lobes) * math.pi * 2 + (if i % 2 == 0 then 0.12 else -0.08)
		local r = width * 0.37
		local tilt = if i % 2 == 0 then 0.42 else -0.28
		local color = if i % 3 == 0 then lighter(item.Color, 0.18) elseif i % 3 == 1 then item.Color else darker(item.Color, 0.12)
		local spot = CFrame.new(r * math.cos(angle), height * 0.45, r * math.sin(angle)) * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, tilt)
		blob(model, "Ruffle", at * spot, Vector3.new(0.85, height * 0.9, 0.7), color)
	end
end

local function tomato(model: Model, at: CFrame, item: Menu.Item)
	local width, height = item.Width, item.Height
	disc(model, "Slice", at, 0, 0, 0, width, height, item.Color)
	disc(model, "Flesh", at, 0, height, 0, width * 0.74, 0.012, item.Color:Lerp(Color3.fromRGB(255, 170, 150), 0.45))
	for i = 1, 5 do
		local angle = i * math.pi * 2 / 5
		local r = width * 0.2
		blob(model, "Seeds", at * CFrame.new(r * math.cos(angle), height + 0.012, r * math.sin(angle)) * CFrame.Angles(0, -angle, 0), Vector3.new(0.26, 0.03, 0.14), Color3.fromRGB(250, 214, 160))
	end
end

-- Pickles: three chips, a little apart.
local function pickles(model: Model, at: CFrame, item: Menu.Item)
	local chip = math.min(0.78, item.Width * 0.48)
	for i = 1, 3 do
		local angle = i * math.pi * 2 / 3 + 0.4
		local x, z = 0.42 * math.cos(angle), 0.42 * math.sin(angle)
		local lift = (i - 1) * 0.012
		disc(model, "Chip", at, x, lift, z, chip, item.Height, item.Color)
		disc(model, "Bumps", at, x, item.Height + lift, z, chip * 0.72, 0.012, item.Accent or lighter(item.Color, 0.25))
	end
end

-- Rings: onion slices (rings within rings) or jalapeño slices (a pale middle of seeds).
local function rings(model: Model, at: CFrame, item: Menu.Item)
	local accent = item.Accent or lighter(item.Color, 0.3)
	local height = item.Height
	if item.Id == "jalapenos" then
		for i = 1, 5 do
			local angle = i * math.pi * 2 / 5 + 0.3
			local r = if i == 5 then 0.05 else 0.5
			local x, z = r * math.cos(angle), r * math.sin(angle)
			local lift = (i - 1) * 0.008
			disc(model, "Slice", at, x, lift, z, 0.52, height, item.Color)
			disc(model, "Seeds", at, x, height + lift, z, 0.3, 0.01, accent)
		end
		return
	end
	for index, spot in { Vector3.new(-0.38, 0, 0.12), Vector3.new(0.4, 0.008, -0.18) } do
		local scale = if index == 1 then 1 else 0.9
		for k, diameter in { 1.2, 0.98, 0.74, 0.5, 0.26 } do
			disc(model, "Ring", at, spot.X, spot.Y, spot.Z, diameter * scale, height * 0.8 + (k - 1) * 0.006, if k % 2 == 1 then accent else item.Color)
		end
	end
end

-- Bacon: two wavy strips with streaks of fat.
local function bacon(model: Model, at: CFrame, item: Menu.Item)
	local fat = item.Accent or lighter(item.Color, 0.6)
	local height = item.Height
	for s = 1, 2 do
		local strip = at * CFrame.new(0, 0, if s == 1 then -0.34 else 0.3) * CFrame.Angles(0, if s == 1 then 0.12 else -0.08, 0)
		for k = 1, 5 do
			local x = (k - 3) * 0.52
			local wave = if k % 2 == 0 then 1 else -1
			local piece = strip * CFrame.new(x, height / 2 + 0.025 + wave * 0.025, 0) * CFrame.Angles(0, 0, wave * 0.16)
			box(model, "Bacon", piece, Vector3.new(0.56, height, 0.46), item.Color)
			box(model, "Fat", piece * CFrame.new(0, height / 2 + 0.004, 0.09), Vector3.new(0.56, 0.008, 0.1), fat)
		end
	end
end

local function egg(model: Model, at: CFrame, item: Menu.Item)
	local width, height = item.Width, item.Height
	blob(model, "White", at * CFrame.new(0, height * 0.4, 0), Vector3.new(width * 0.82, height * 0.8, width * 0.7), item.Color)
	blob(model, "White", at * CFrame.new(0.32, height * 0.38, 0.22), Vector3.new(width * 0.5, height * 0.76, width * 0.5), item.Color)
	blob(model, "White", at * CFrame.new(-0.3, height * 0.38, -0.24), Vector3.new(width * 0.48, height * 0.76, width * 0.52), item.Color)
	blob(model, "Yolk", at * CFrame.new(0.08, height * 0.75, 0.04), Vector3.new(0.78, 0.4, 0.78), item.Accent or Color3.fromRGB(250, 190, 40))
end

-- Sliced toppings: a fan of avocado, or mushroom slices scattered over the stack.
local function slices(model: Model, at: CFrame, item: Menu.Item)
	local height = item.Height
	if item.Id == "avocado" then
		for i = 1, 4 do
			local spot = at * CFrame.new(0, height / 2, -0.5 + (i - 1) * 0.33) * CFrame.Angles(0, (i - 2.5) * 0.12, 0)
			blob(model, "Skin", spot * CFrame.new(0, -0.01, 0.04), Vector3.new(1.5, height * 0.9, 0.46), item.Accent or darker(item.Color, 0.3))
			blob(model, "Avocado", spot, Vector3.new(1.42, height, 0.42), item.Color)
		end
		return
	end
	local rng = Random.new(7)
	for i = 1, 7 do
		local angle = i * GOLDEN
		local r = 0.68 * math.sqrt(i / 7)
		local spot = at * CFrame.new(r * math.cos(angle), height / 2, r * math.sin(angle)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
		blob(model, "Slice", spot, Vector3.new(0.55, height, 0.36), if i % 2 == 0 then item.Color else lighter(item.Color, 0.15))
		blob(model, "Stem", spot * CFrame.new(0.2, 0, 0), Vector3.new(0.22, height * 0.9, 0.13), lighter(item.Color, 0.4))
	end
end

-- The drizzle for `amount` of a sauce (see DRIZZLE_CORNERS).
local function drizzle(model: Model, at: CFrame, item: Menu.Item, amount: number)
	local legs = math.clamp(amount, 0, 2) * DRIZZLE_LEGS
	local y = DRIZZLE_THICK / 2 - 0.01
	if legs > 0 then
		local first = DRIZZLE_CORNERS[1]
		newPart(model, "Dot", Enum.PartType.Ball, Vector3.one * DRIZZLE_THICK, at * CFrame.new(first.X, y, first.Y), item.Color)
	end
	for i = 1, math.ceil(legs) do
		local a, b = DRIZZLE_CORNERS[i], DRIZZLE_CORNERS[i + 1]
		if not a or not b then
			break
		end
		local finish = a:Lerp(b, math.min(1, legs - (i - 1)))
		rod(model, "Sauce", at, Vector3.new(a.X, y, a.Y), Vector3.new(finish.X, y, finish.Y), DRIZZLE_THICK, item.Color)
		newPart(model, "Dot", Enum.PartType.Ball, Vector3.one * DRIZZLE_THICK, at * CFrame.new(finish.X, y, finish.Y), item.Color)
	end
	if amount > 2 then
		local size = math.min(1, 0.25 + 0.35 * (amount - 2))
		blob(model, "Blob", at * CFrame.new(0, size * 0.18, 0), Vector3.new(size, size * 0.4, size), item.Color)
	end
end

-- Builds a piece standing at `at` (the middle of its underside). The model's pivot is there too.
local function buildPiece(item: Menu.Item, at: CFrame, crown: boolean, result: Scoring.PattyResult?, amount: number?): Model
	local model = Instance.new("Model")
	model.Name = "Piece"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local root = box(model, "Root", at, Vector3.new(0.2, 0.2, 0.2), item.Color)
	root.Transparency = 1
	model.PrimaryPart = root
	local shape = item.Shape
	if item.Category == "Bun" then
		if crown then
			crownBun(model, at, item)
		else
			heelBun(model, at, item)
		end
	elseif item.Category == "Patty" then
		patty(model, at, item, result)
	elseif item.Category == "Sauce" then
		drizzle(model, at, item, amount or 0)
	elseif item.Category == "Cheese" then
		if shape == "Square" then
			crumbles(model, at, item)
		else
			cheese(model, at, item)
		end
	elseif shape == "Leaf" then
		lettuce(model, at, item)
	elseif shape == "Rings" then
		rings(model, at, item)
	elseif shape == "Strips" then
		bacon(model, at, item)
	elseif shape == "Egg" then
		egg(model, at, item)
	elseif shape == "Slice" then
		slices(model, at, item)
	elseif shape == "Square" then
		crumbles(model, at, item)
	elseif item.Id == "pickles" then
		pickles(model, at, item)
	elseif item.Id == "tomato" then
		tomato(model, at, item)
	else
		disc(model, "Body", at, 0, 0, 0, item.Width, item.Height, item.Color)
	end
	model:SetAttribute("Item", item.Id)
	return model
end

-- Where a piece dropped at `offset` comes to rest on a stack `top` high: off centre along the swing, leaning
-- the way it overhangs. Controllers/BuildController predicts the same.
local function landing(board: CFrame, top: number, offset: number): CFrame
	local lean = math.clamp(offset / B.Miss, -1, 1) * MAX_TILT
	return board * CFrame.new(offset, top, 0) * CFrame.Angles(0, 0, -lean)
end

-------------------------------------------------------------------------------------------------
-- The drop arm: a chrome rail over the board, a red carriage that slides along it and a suction cup that
-- holds the piece. The server builds it once; clients slide the carriage (and the held piece).

local function armHeightOf(handles: Handles.BuildHandles): number
	return math.max(handles.ArmHeight, MIN_ARM_HEIGHT)
end

local function buildArm(diner: Handles.DinerHandles): Model
	local handles = diner.Stations.Build
	local board = handles.Board
	local height = armHeightOf(handles)
	local span = B.Swing + 1
	local railY = height + 1.15
	local model = Instance.new("Model")
	model.Name = "DropArm"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local rail = newPart(model, "Rail", Enum.PartType.Cylinder, Vector3.new(span * 2, 0.16, 0.16), board * CFrame.new(0, railY, 0), CHROME, Enum.Material.Metal)
	rail.CastShadow = true
	for _, side in { -1, 1 } do
		newPart(model, "Cap", Enum.PartType.Ball, Vector3.one * 0.34, board * CFrame.new(side * span, railY, 0), CHERRY)
		-- Hangers up to mounting plates (as if bolted to the hood above).
		newPart(model, "Hanger", Enum.PartType.Cylinder, Vector3.new(3, 0.1, 0.1), board * CFrame.new(side * span, railY + 1.5, 0) * UPRIGHT, CHROME, Enum.Material.Metal)
		disc(model, "Mount", board, side * span, railY + 3, 0, 0.5, 0.08, CHROME)
	end
	local carriage = Instance.new("Model")
	carriage.Name = "Carriage"
	local block = box(carriage, "Block", board * CFrame.new(0, railY, 0), Vector3.new(0.56, 0.4, 0.42), CHERRY)
	block.CastShadow = true
	box(carriage, "Trim", board * CFrame.new(0, railY - 0.1, 0), Vector3.new(0.58, 0.07, 0.44), CHROME)
	local pistonTop = railY - 0.2
	local pistonBottom = height + SUCTION + 0.12
	newPart(carriage, "Piston", Enum.PartType.Cylinder, Vector3.new(pistonTop - pistonBottom, 0.11, 0.11), board * CFrame.new(0, (pistonTop + pistonBottom) / 2, 0) * UPRIGHT, CHROME, Enum.Material.Metal)
	disc(carriage, "Suction", board, 0, height + SUCTION, 0, 0.42, 0.12, DEEP_RED)
	carriage.PrimaryPart = block
	carriage.Parent = model
	model.WorldPivot = board * CFrame.new(0, railY, 0)
	model:SetAttribute("Diner", diner.Index)
	model:SetAttribute("Board", board)
	model:SetAttribute("Height", height)
	model:SetAttribute("CarriageRest", block.CFrame)
	model:SetAttribute("TrashAt", handles.Trash.Position)
	model:SetAttribute("Holding", "")
	model:SetAttribute("PickedAt", 0)
	model:SetAttribute("Steady", false)
	model:SetAttribute("Tray", "")
	model.Parent = handles.Model or liveOf(diner)
	CollectionService:AddTag(model, TAG_ARM)
	return model
end

local function armOf(diner: Handles.DinerHandles): Model
	local arm = arms[diner.Index]
	if arm and arm.Parent then
		return arm
	end
	arm = buildArm(diner)
	arms[diner.Index] = arm
	return arm
end

-- Marks the board's bins, bottles, trash and wrap so clients can tell what was clicked.
local function prepare(diner: Handles.DinerHandles)
	local handles = diner.Stations.Build
	local function mark(part: BasePart?, role: string, item: string?)
		if part then
			part:SetAttribute("BuildRole", role)
			part:SetAttribute("BuildItem", item)
			part:SetAttribute("BuildDiner", diner.Index)
			CollectionService:AddTag(part, TAG_ROLE)
		end
	end
	for id, part in handles.Buns do
		mark(part, "Bun", id)
	end
	for id, part in handles.Bins do
		mark(part, "Bin", id)
	end
	for id, part in handles.Sauces do
		mark(part, "Sauce", id)
	end
	mark(handles.Trash, "Trash", nil)
	mark(handles.Wrap, "Wrap", nil)
	armOf(diner)
end

-------------------------------------------------------------------------------------------------
-- The warming tray, mirrored for the client (the "Tray" attribute on the arm)

local function mirrorTray(player: Player, diner: Handles.DinerHandles)
	local text = ""
	local grill = Grill
	if grill then
		local ok, tray = pcall(grill.tray, player)
		if ok and typeof(tray) == "table" then
			local slots: { number } = {}
			for slot, entry in tray :: { [any]: any } do
				if typeof(slot) == "number" and typeof(entry) == "table" and typeof(entry.Result) == "table" then
					table.insert(slots, slot)
				end
			end
			table.sort(slots)
			local lines = {}
			for _, slot in slots do
				local entry = (tray :: any)[slot]
				local result = entry.Result
				local model: Instance? = if typeof(entry.Model) == "Instance" then entry.Model else nil
				local position = Vector3.zero
				if model and model:IsA("Model") and model.Parent then
					position = model:GetPivot().Position
				end
				local kind = if typeof(result.Kind) == "string" then result.Kind else "beef"
				table.insert(lines, string.format("%d|%s|%.3f|%.3f|%d|%.2f|%.2f|%.2f|%.2f", slot, kind, tonumber(result.A) or 0, tonumber(result.B) or 0, if result.Seasoned then 1 else 0, tonumber(entry.Since) or 0, position.X, position.Y, position.Z))
			end
			text = table.concat(lines, ";")
		end
	end
	local arm = armOf(diner)
	if arm:GetAttribute("Tray") ~= text then
		arm:SetAttribute("Tray", text)
	end
end

-------------------------------------------------------------------------------------------------
-- Sessions

local function fx(player: Player, event: string, data: { [string]: any })
	Remotes.get("StationFx"):FireClient(player, "Build", event, data)
end

local function clearHeld(session: Session)
	local held = session.Held
	session.Held = nil
	if held then
		held.Model:Destroy()
	end
	local arm = arms[session.Diner.Index]
	if arm then
		arm:SetAttribute("Holding", "")
	end
end

local function clearBurger(session: Session)
	local burger = session.Burger
	session.Burger = nil
	session.Squeeze = nil
	if burger then
		burger.Model:Destroy()
	end
end

local function reset(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	watching[player] = nil
	if session then
		clearHeld(session)
		clearBurger(session)
		local arm = arms[session.Diner.Index]
		if arm then
			arm:SetAttribute("Tray", "")
		end
	end
end

local function sessionOf(player: Player, diner: Handles.DinerHandles): Session
	local session = sessions[player]
	if session and session.Diner.Index ~= diner.Index then
		reset(player)
		session = nil
	end
	if not session then
		local made: Session = { Diner = diner, Burger = nil, Held = nil, Squeeze = nil, Tokens = BUCKET, Refilled = os.clock() }
		sessions[player] = made
		session = made
	end
	local current = session :: Session
	-- Models someone else removed (the Live folder cleared at the end of a day) are forgotten.
	local held = current.Held
	if held and not held.Model.Parent then
		clearHeld(current)
	end
	local burger = current.Burger
	if burger and not burger.Model.Parent then
		current.Burger = nil
		current.Squeeze = nil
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

-- Whether the player may use `id` from the bins of `category` (unlocked, and there is a bin for it).
local function usable(player: Player, diner: Handles.DinerHandles, id: string, categories: { string }): Menu.Item?
	local item = Menu.get(id)
	if not item or not table.find(categories, item.Category) then
		return nil
	end
	local handles = diner.Stations.Build
	local bin = if item.Category == "Bun" then handles.Buns[id] elseif item.Category == "Sauce" then handles.Sauces[id] else handles.Bins[id]
	if not bin then
		return nil
	end
	if not Progression.unlocked(player)[id] then
		Notify.toast(player, string.format("🔒 %s unlocks at rank %d.", item.Name, item.Rank), "info")
		return nil
	end
	return item
end

-- Pushes the burger's state to its model's attributes.
local function publish(session: Session)
	local burger = session.Burger
	if not burger then
		return
	end
	local items = {}
	for _, piece in burger.Pieces do
		table.insert(items, piece.Item)
	end
	local model = burger.Model
	model:SetAttribute("Items", table.concat(items, ","))
	model:SetAttribute("Top", burger.Top)
	model:SetAttribute("TopOffset", burger.TopOffset)
	model:SetAttribute("Closed", burger.Closed)
	local squeeze = session.Squeeze
	if squeeze then
		local open = squeeze.Presses[#squeeze.Presses]
		local amount = Cooking.sauce(squeeze.Presses, if open and not open.Stop then open.Start else math.huge)
		model:SetAttribute("Sauce", squeeze.Sauce.Id)
		model:SetAttribute("SauceAmount", amount)
		model:SetAttribute("SauceTop", squeeze.Layer)
		model:SetAttribute("SauceCenter", squeeze.Center)
		model:SetAttribute("SauceAt", if squeeze.Open and open then open.Start else 0)
	else
		model:SetAttribute("Sauce", "")
		model:SetAttribute("SauceAmount", 0)
		model:SetAttribute("SauceAt", 0)
	end
end

-- Lays `model` (a piece) on the stack at `offset`.
local function land(burger: Burger, model: Model, item: Menu.Item, offset: number, height: number, fallFrom: number, at: number)
	local final = landing(burger.Board, burger.Top, offset)
	model.Name = "Piece" .. (#burger.Pieces + 1)
	model:SetAttribute("Item", item.Id)
	model:SetAttribute("Offset", offset)
	model:SetAttribute("Final", final)
	model:SetAttribute("LandedAt", at)
	model:SetAttribute("FallFrom", fallFrom)
	model.Parent = burger.Model
	model:PivotTo(final)
	burger.Top += height
	burger.TopOffset = offset
end

local function newBurger(player: Player, session: Session, diner: Handles.DinerHandles, ticket: number, bun: Menu.Item)
	local board = diner.Stations.Build.Board
	local model = Instance.new("Model")
	model.Name = "BuildBurger"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local root = box(model, "Root", board, Vector3.new(0.2, 0.2, 0.2), PAPER)
	root.Transparency = 1
	model.PrimaryPart = root
	model:SetAttribute("Owner", player.UserId)
	model:SetAttribute("Diner", diner.Index)
	model:SetAttribute("Ticket", ticket)
	model:SetAttribute("Board", board)
	model:SetAttribute("SauceTop", 0)
	model:SetAttribute("SauceCenter", 0)
	local burger: Burger = { Ticket = ticket, Model = model, Board = board, Pieces = {}, Patties = {}, Top = 0, TopOffset = 0, Closed = false }
	session.Burger = burger
	session.Squeeze = nil
	publish(session)
	model.Parent = liveOf(diner)
	CollectionService:AddTag(model, TAG_BURGER)
	-- The bottom bun goes straight on the board, dead centre.
	local now = Workspace:GetServerTimeNow()
	land(burger, buildPiece(bun, board, false, nil, nil), bun, 0, pieceHeight(bun, false), BUN_DROP, now)
	table.insert(burger.Pieces, { Item = bun.Id, Offset = 0 })
	publish(session)
end

-- Puts `item` on the arm, which starts swinging now.
local function hold(player: Player, session: Session, diner: Handles.DinerHandles, item: Menu.Item, crown: boolean, result: Scoring.PattyResult?)
	local burger = session.Burger :: Burger
	local handles = diner.Stations.Build
	local arm = armOf(diner)
	local height = pieceHeight(item, crown)
	local bottom = math.max(armHeightOf(handles) + SUCTION - height, burger.Top + 0.3)
	local rest = handles.Board * CFrame.new(0, bottom, 0)
	local model = buildPiece(item, rest, crown, result, nil)
	model.Name = "Held"
	model:SetAttribute("Rest", rest)
	model:SetAttribute("Height", height)
	model.Parent = arm
	local now = Workspace:GetServerTimeNow()
	local steady = Progression.owns(player, "steady_arm")
	session.Held = { Item = item, Crown = crown, PickedAt = now, Steady = steady, Patty = result, Model = model, Height = height, Bottom = bottom }
	-- A new piece seals the sauce below it: no more topping that one up.
	session.Squeeze = nil
	publish(session)
	arm:SetAttribute("Steady", steady)
	arm:SetAttribute("PickedAt", now)
	arm:SetAttribute("Holding", item.Id)
end

local function stopSqueeze(session: Session, at: number)
	local squeeze = session.Squeeze
	local burger = session.Burger
	if not squeeze or not squeeze.Open or not burger then
		return
	end
	local last = squeeze.Presses[#squeeze.Presses]
	last.Stop = math.max(at, last.Start)
	squeeze.Open = false
	local amount = Cooking.sauce(squeeze.Presses, math.huge)
	burger.Pieces[squeeze.Index].Amount = amount
	-- Redraw the drizzle with everything squeezed so far.
	local old = squeeze.Model
	if old then
		old:Destroy()
	end
	local model = buildPiece(squeeze.Sauce, burger.Board * CFrame.new(squeeze.Center, squeeze.Layer, 0), false, nil, amount)
	model.Name = "Piece" .. squeeze.Index
	model:SetAttribute("Amount", amount)
	model:SetAttribute("Index", squeeze.Index)
	model.Parent = burger.Model
	squeeze.Model = model
	publish(session)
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

handlers.Bun = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	local ticket = validNumber(data.Ticket)
	if typeof(data.Bun) ~= "string" or not ticket then
		return
	end
	if session.Burger then
		Notify.toast(player, "Finish the burger on the board first (or trash it).", "info")
		return
	end
	local bun = usable(player, diner, data.Bun, { "Bun" })
	if not bun then
		return
	end
	if not Tickets.needs(player, ticket, "Build") then
		Notify.toast(player, "That ticket doesn't need a burger.", "info")
		return
	end
	newBurger(player, session, diner, ticket, bun)
end

handlers.Pick = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	if typeof(data.Item) ~= "string" then
		return
	end
	local burger = session.Burger
	if not burger then
		Notify.toast(player, "Start with the bun: click the bun on the ticket.", "info")
		return
	end
	if session.Held or (session.Squeeze and session.Squeeze.Open) then
		return
	end
	if burger.Closed then
		Notify.toast(player, "The top bun is on: wrap it up!", "info")
		return
	end
	local item = usable(player, diner, data.Item, { "Bun", "Cheese", "Topping" })
	if item then
		hold(player, session, diner, item, item.Category == "Bun", nil)
	end
end

handlers.PickPatty = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	local slot = validNumber(data.Slot)
	if not slot or slot % 1 ~= 0 or slot < 1 or slot > TRAY_SLOTS then
		return
	end
	local burger = session.Burger
	if not burger then
		Notify.toast(player, "Start with the bun: click the bun on the ticket.", "info")
		return
	end
	if session.Held or (session.Squeeze and session.Squeeze.Open) then
		return
	end
	if burger.Closed then
		Notify.toast(player, "The top bun is on: wrap it up!", "info")
		return
	end
	local grill = Grill
	if not grill then
		Notify.toast(player, "The warming tray isn't working right now.", "bad")
		return
	end
	local ok, result, model = pcall(grill.takeFromTray, player, slot)
	if not ok or typeof(result) ~= "table" then
		Notify.toast(player, "No patty there.", "info")
		return
	end
	if typeof(model) == "Instance" and model.Parent then
		-- The tray's patty is ours now; the board draws its own from the grill's result.
		model:Destroy()
	end
	local item = Menu.get(result.Kind)
	if not item or item.Category ~= "Patty" then
		item = Menu.get("beef") :: Menu.Item
	end
	hold(player, session, diner, item :: Menu.Item, false, result)
	mirrorTray(player, diner)
end

handlers.Drop = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	local held = session.Held
	local burger = session.Burger
	if not held or not burger then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local at = math.max(Cooking.actionTime(data.At, now), held.PickedAt)
	local offset = Cooking.armOffset(held.PickedAt, at, held.Steady)
	session.Held = nil
	armOf(diner):SetAttribute("Holding", "")
	land(burger, held.Model, held.Item, offset, held.Height, held.Bottom, at)
	table.insert(burger.Pieces, { Item = held.Item.Id, Offset = offset })
	if held.Patty then
		table.insert(burger.Patties, held.Patty)
	end
	if held.Crown then
		burger.Closed = true
	end
	publish(session)
end

handlers.SauceStart = function(player: Player, session: Session, diner: Handles.DinerHandles, data: { [string]: any })
	if typeof(data.Sauce) ~= "string" then
		return
	end
	local burger = session.Burger
	if not burger then
		Notify.toast(player, "Start with the bun: click the bun on the ticket.", "info")
		return
	end
	if session.Held then
		return
	end
	if burger.Closed then
		Notify.toast(player, "The top bun is on: sauce goes under it.", "info")
		return
	end
	local current = session.Squeeze
	if current and current.Open then
		return
	end
	local sauce = usable(player, diner, data.Sauce, { "Sauce" })
	if not sauce then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local at = Cooking.actionTime(data.At, now)
	if current and current.Sauce == sauce and current.Index == #burger.Pieces then
		-- More of the same sauce on the same drizzle.
		local last = current.Presses[#current.Presses]
		table.insert(current.Presses, { Start = math.max(at, last.Stop or last.Start) })
		current.Open = true
	else
		table.insert(burger.Pieces, { Item = sauce.Id, Amount = 0 })
		local presses: { Cooking.Press } = { { Start = at } }
		local squeeze: Squeeze = {
			Sauce = sauce,
			Presses = presses,
			Index = #burger.Pieces,
			Open = true,
			Layer = burger.Top,
			Center = burger.TopOffset,
			Model = nil,
		}
		session.Squeeze = squeeze
		burger.Top += pieceHeight(sauce, false)
	end
	publish(session)
end

handlers.SauceStop = function(_player: Player, session: Session, _diner: Handles.DinerHandles, data: { [string]: any })
	local squeeze = session.Squeeze
	if not squeeze or not squeeze.Open then
		return
	end
	stopSqueeze(session, Cooking.actionTime(data.At, Workspace:GetServerTimeNow()))
end

-- Adds the paper wrapper (and a flag pick in the top bun) to a finished burger.
local function wrapUp(burger: Burger)
	local model = burger.Model
	local sum, count = 0, 0
	for _, piece in burger.Pieces do
		if piece.Offset then
			sum += piece.Offset
			count += 1
		end
	end
	local centre = if count > 0 then sum / count else 0
	local height = math.max(0.6, burger.Top * 0.55)
	disc(model, "Wrapper", burger.Board, centre, -0.02, 0, 2.66, height, PAPER)
	disc(model, "Stripe", burger.Board, centre, height * 0.55, 0, 2.7, 0.1, CHERRY)
	local x = burger.TopOffset + 0.12
	newPart(model, "Pick", Enum.PartType.Cylinder, Vector3.new(0.8, 0.05, 0.05), burger.Board * CFrame.new(x, burger.Top + 0.15, 0) * UPRIGHT, WOOD)
	box(model, "Flag", burger.Board * CFrame.new(x + 0.17, burger.Top + 0.44, 0), Vector3.new(0.32, 0.2, 0.02), CHERRY)
end

handlers.Wrap = function(player: Player, session: Session, _diner: Handles.DinerHandles, data: { [string]: any })
	local burger = session.Burger
	if not burger then
		return
	end
	if session.Held then
		Notify.toast(player, "Drop what the arm is holding first.", "info")
		return
	end
	if session.Squeeze and session.Squeeze.Open then
		return
	end
	if not burger.Closed then
		Notify.toast(player, "Top bun first: click the bun bin, then drop it on.", "info")
		return
	end
	local ticketId = burger.Ticket
	if not Tickets.needs(player, ticketId, "Build") then
		local other = validNumber(data.Ticket)
		if other and Tickets.needs(player, other, "Build") then
			ticketId = other
		else
			Notify.toast(player, "No ticket needs this burger now: pick one that does, or trash it.", "info")
			return
		end
	end
	local ticket = Tickets.get(player, ticketId)
	if not ticket then
		return
	end
	local spec = ticket.Order.Burger
	local pieces: { Scoring.Piece } = {}
	for _, piece in burger.Pieces do
		table.insert(pieces, { Item = piece.Item, Offset = piece.Offset, Amount = piece.Amount })
	end
	local patties = table.clone(burger.Patties)
	local grillScore = Scoring.grill(spec, patties)
	local buildScore = Scoring.build(spec, pieces)
	local model = burger.Model
	CollectionService:RemoveTag(model, TAG_BURGER)
	wrapUp(burger)
	model.Name = "Burger" .. ticketId
	model:SetAttribute("Ticket", ticketId)
	model:SetAttribute("Part", "Build")
	if Tickets.needs(player, ticketId, "Grill") then
		Tickets.setPart(player, ticketId, "Grill", { Patties = patties }, grillScore)
	end
	if not Tickets.setPart(player, ticketId, "Build", { Pieces = pieces }, buildScore, model) then
		-- Tickets turned it down: keep the burger on the board as it was.
		for _, name in { "Wrapper", "Stripe", "Pick", "Flag" } do
			local part = model:FindFirstChild(name)
			if part then
				part:Destroy()
			end
		end
		model.Name = "BuildBurger"
		CollectionService:AddTag(model, TAG_BURGER)
		Notify.toast(player, "That ticket can't take a burger now.", "bad")
		return
	end
	session.Burger = nil
	session.Squeeze = nil
	Progression.bump(player, "BurgersBuilt")
	fx(player, "Wrapped", { Ticket = ticketId, Build = math.floor(buildScore + 0.5), Grill = math.floor(grillScore + 0.5) })
end

handlers.Trash = function(_player: Player, session: Session, _diner: Handles.DinerHandles, _data: { [string]: any })
	if session.Held then
		clearHeld(session)
		return
	end
	clearBurger(session)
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
	local diner = Stations.diner(player, "Build")
	if not diner then
		return
	end
	local session = sessionOf(player, diner)
	if not allow(session) then
		return
	end
	handler(player, session, diner, data)
end

-- Squeezes that never got their "SauceStop" end by themselves; the warming tray is mirrored for players at
-- the board.
local function tick()
	local now = Workspace:GetServerTimeNow()
	for _, session in sessions do
		local squeeze = session.Squeeze
		if squeeze and squeeze.Open then
			local last = squeeze.Presses[#squeeze.Presses]
			if now - last.Start > MAX_SQUEEZE then
				stopSqueeze(session, last.Start + MAX_SQUEEZE)
			end
		end
	end
	for player in watching do
		local diner = Stations.diner(player, "Build")
		if diner then
			mirrorTray(player, diner)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Start-up

function Build.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	world = ctx.World
	local grill = ctx.Systems.Grill
	if typeof(grill) == "table" and typeof(grill.tray) == "function" and typeof(grill.takeFromTray) == "function" then
		Grill = grill :: any
	else
		warn("[Build] no Grill system: patties can't come off the warming tray")
	end
	local built = world
	if built then
		for _, diner in built.Diners do
			local ok, err = pcall(prepare, diner)
			if not ok then
				warn("[Build] couldn't set up the board of diner " .. diner.Index .. ": " .. tostring(err))
			end
		end
	end
end

function Build.start()
	Remotes.get("Build").OnServerEvent:Connect(onAction)
	Stations.Entered:Connect(function(player: Player, station: string)
		if station ~= "Build" then
			return
		end
		watching[player] = true
		local diner = Stations.diner(player, "Build")
		if diner then
			mirrorTray(player, diner)
		end
	end)
	Stations.Left:Connect(function(player: Player, station: string)
		if station ~= "Build" then
			return
		end
		watching[player] = nil
		-- Walking away lets go of the bottle.
		local session = sessions[player]
		if session then
			stopSqueeze(session, Workspace:GetServerTimeNow())
		end
	end)
	Plots.Released:Connect(function(player: Player, diner: Handles.DinerHandles)
		reset(player)
		local arm = arms[diner.Index]
		if arm then
			arm:SetAttribute("Holding", "")
			arm:SetAttribute("Tray", "")
		end
	end)
	Players.PlayerRemoving:Connect(reset)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(tick)
			if not ok then
				warn("[Build] " .. tostring(err))
			end
		end
	end)
end

return Build
