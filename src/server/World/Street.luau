--!strict
-- Maple Street (called by World/World): the ground, the road with its markings, the sidewalks with lamp
-- posts, trees and benches, parked cars, the shop fronts across the road with the Supply Co. in the middle
-- (its walk-up counter opens the upgrade shop), the back alley behind the diners and the town beyond.
-- Built once when the server starts; nothing here moves. Positions: see World/Layout.
--
-- Customers walk along the north sidewalk's walking line (Z = Layout.Walk) between the street ends and the
-- diners' doors, so nothing stands on it: street furniture keeps to the strip by the curb.
local Parts = require(script.Parent.Parts)
local Style = require(script.Parent.Style)
local Layout = require(script.Parent.Layout)

local Street = {}

local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local DECO = Parts.DECO

local function B(parent: Instance, x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.box(parent, Vector3.new(x1, y1, z1), Vector3.new(x2, y2, z2), color, material, opts)
end

local function V(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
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

local E = Layout.End
local C = Layout.Cross

-------------------------------------------------------------------------------------------------
-- The ground and the spawn (built first, so players can spawn while the rest goes up)

export type Ground = { Spawn: CFrame, SpawnPart: SpawnLocation }

function Street.ground(root: Instance): Ground
	local m = Parts.model(root, "Ground")
	B(m, -460, -3, -260, 460, -0.6, 300, Style.Grass, Enum.Material.Grass, named("Grass", Parts.SOLID))
	-- the main road and the two cross streets at its ends
	B(m, -E, -1.5, Layout.SouthCurb, E, Layout.RoadTop, Layout.Curb, Style.Asphalt, Enum.Material.Asphalt, named("Road", Parts.SOLID))
	for _, side in { -1, 1 } do
		local x1, x2 = side * E, side * (E + C)
		B(m, math.min(x1, x2), -1.5, -200, math.max(x1, x2), Layout.RoadTop, 220, Style.Asphalt, Enum.Material.Asphalt, named("CrossStreet", Parts.SOLID))
	end
	-- sidewalks with granite curbs, and the lots behind them
	B(m, -E, -1.5, Layout.Curb + 0.6, E, 0, 16, Style.Pavement, Enum.Material.Pavement, named("Sidewalk", Parts.SOLID))
	B(m, -E, -1.5, Layout.Curb, E, 0.02, Layout.Curb + 0.6, Style.Curb, Enum.Material.Concrete, named("Curb", Parts.SOLID))
	B(m, -E, -1.5, Layout.Shops, E, 0, Layout.SouthCurb - 0.6, Style.Pavement, Enum.Material.Pavement, named("Sidewalk", Parts.SOLID))
	B(m, -E, -1.5, Layout.SouthCurb - 0.6, E, 0.02, Layout.SouthCurb, Style.Curb, Enum.Material.Concrete, named("Curb", Parts.SOLID))
	B(m, -E, -1.5, 16, E, 0, 64, Style.Pavement, Enum.Material.Concrete, named("Lots", Parts.SOLID))
	B(m, -E, -1.5, 64, E, -0.2, 78, Style.Asphalt, Enum.Material.Asphalt, named("Alley", Parts.SOLID))
	B(m, -E, -1.5, -90, E, 0, Layout.Shops, Style.Pavement, Enum.Material.Concrete, named("Lots", Parts.SOLID))
	-- the corners at the street ends
	for _, side in { -1, 1 } do
		local x1, x2 = side * (E + C), side * (E + C + 40)
		B(m, math.min(x1, x2), -1.5, -60, math.max(x1, x2), 0, 80, Style.Pavement, Enum.Material.Pavement, named("Corner", Parts.SOLID))
	end
	-- the spawn: a paving square in front of the Supply Co., facing the diners across the road
	local spawnAt = Vector3.new(0, 0, -31.6)
	local spawnPart = Instance.new("SpawnLocation")
	spawnPart.Name = "SpawnLocation"
	spawnPart.Anchored = true
	spawnPart.Neutral = true
	spawnPart.Enabled = true
	spawnPart.Duration = 0
	spawnPart.Size = Vector3.new(6, 1, 6)
	spawnPart.CFrame = CFrame.new(spawnAt + Vector3.new(0, -0.48, 0))
	spawnPart.Color = Color3.fromRGB(196, 120, 96)
	spawnPart.Material = Enum.Material.Brick
	spawnPart.TopSurface = Enum.SurfaceType.Smooth
	spawnPart.BottomSurface = Enum.SurfaceType.Smooth
	spawnPart.CanTouch = true
	spawnPart.Parent = root
	Parts.disc(m, spawnAt + Vector3.new(0, 0.04, 0), 0.02, 3.4, Style.Mustard, SMOOTH, DECO)
	return { Spawn = CFrame.lookAt(spawnAt, spawnAt + Vector3.new(0, 0, 1)), SpawnPart = spawnPart }
end

-------------------------------------------------------------------------------------------------
-- Street furniture

local function lampPost(parent: Instance, x: number, z: number)
	local m = Parts.model(parent, "LampPost")
	Parts.post(m, V(x, 0, z), 1.0, 1.1, Style.LampGreen, METAL, Parts.SOLID)
	Parts.post(m, V(x, 1.0, z), 10.6, 0.42, Style.LampGreen, METAL)
	Parts.post(m, V(x, 11.4, z), 0.3, 0.8, Style.LampGreen, METAL, DECO)
	Parts.ball(m, V(x, 12.25, z), 1.5, Color3.fromRGB(255, 246, 222), Enum.Material.Glass, { Collide = false, Query = false, Shadow = false, Transparency = 0.15 })
	Parts.post(m, V(x, 12.9, z), 0.35, 0.9, Style.LampGreen, METAL, DECO)
	Parts.ball(m, V(x, 13.35, z), 0.36, Style.LampGreen, METAL, DECO)
end

local function tree(parent: Instance, x: number, z: number, rng: Random)
	local m = Parts.model(parent, "Tree")
	B(m, x - 1.6, 0, z - 1.6, x + 1.6, 0.05, z + 1.6, Color3.fromRGB(90, 70, 52), Enum.Material.Ground, DECO)
	B(m, x - 1.65, 0.05, z - 1.65, x + 1.65, 0.1, z + 1.65, Style.SteelDark, Enum.Material.DiamondPlate, DECO)
	local height = 7 + rng:NextNumber() * 1.5
	Parts.post(m, V(x, 0, z), height, 0.9, Style.Bark, Enum.Material.Wood)
	local leaves = Style.Leaves
	for k = 1, 3 do
		local angle = k * 2.1 + rng:NextNumber()
		local r = 1.4
		local size = 5.2 + rng:NextNumber() * 1.4
		local centre = V(x + math.cos(angle) * r, height + 1.6 + k * 0.6, z + math.sin(angle) * r * 0.6)
		Parts.ellipsoid(m, CFrame.new(centre), Vector3.new(size, size * 0.8, size), Parts.vary(leaves[k], rng, 0.08), Enum.Material.Grass, Parts.SOFT)
	end
end

-- A bench facing `facing` (+1: towards +Z, -1: towards -Z).
local function bench(parent: Instance, x: number, z: number, facing: number)
	local m = Parts.model(parent, "Bench")
	local frame = CFrame.lookAt(V(x, 0, z), V(x, 0, z + facing))
	local function b(cx: number, cy: number, cz: number, sx: number, sy: number, sz: number, color: Color3, material: Enum.Material, opts: Parts.Opts?)
		Parts.block(m, frame * CFrame.new(cx, cy, cz), V(sx, sy, sz), color, material, opts)
	end
	for _, side in { -2.3, 2.3 } do
		b(side, 0.9, 0.1, 0.25, 1.8, 1.6, Style.Black, METAL)
	end
	b(0, 1.55, 0, 5.4, 0.18, 1.5, Style.Wood, Enum.Material.WoodPlanks)
	b(0, 2.45, 0.78, 5.4, 1.1, 0.16, Style.Wood, Enum.Material.WoodPlanks)
end

local function hydrant(parent: Instance, x: number, z: number)
	local m = Parts.model(parent, "Hydrant")
	Parts.post(m, V(x, 0, z), 1.8, 0.7, Style.Cherry, METAL, Parts.SOLID)
	Parts.ball(m, V(x, 1.8, z), 0.72, Style.Cherry, METAL, DECO)
	Parts.cylinder(m, CFrame.new(x, 1.2, z), 1.1, 0.3, Style.Chrome, METAL, DECO)
end

local function mailbox(parent: Instance, x: number, z: number)
	local m = Parts.model(parent, "Mailbox")
	B(m, x - 0.8, 0, z - 0.8, x + 0.8, 0.6, z + 0.8, Style.Black, METAL, Parts.SOLID)
	B(m, x - 0.75, 0.6, z - 0.7, x + 0.75, 2.6, z + 0.7, Color3.fromRGB(46, 84, 160), METAL, Parts.SOLID)
	Parts.cylinder(m, CFrame.new(x, 2.6, z) * CFrame.Angles(0, math.pi / 2, 0), 1.5, 1.4, Color3.fromRGB(46, 84, 160), METAL, DECO)
end

-- A rounded 1950s car, nose towards `facing` (+1: +X, -1: -X).
local function car(parent: Instance, x: number, z: number, facing: number, color: Color3)
	local m = Parts.model(parent, "Car")
	local frame = CFrame.lookAt(V(x, Layout.RoadTop, z), V(x + facing, Layout.RoadTop, z))
	local function b(cx: number, cy: number, cz: number, sx: number, sy: number, sz: number, c: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
		return Parts.block(m, frame * CFrame.new(cx, cy, cz), V(sx, sy, sz), c, material, opts)
	end
	-- body (the car's length runs along -Z of the frame, its nose at -Z)
	b(0, 1.55, 0, 5.4, 1.5, 11.6, color, SMOOTH, { Reflectance = 0.05 })
	b(0, 2.35, 0.2, 5.5, 0.2, 11.4, Style.Chrome, METAL, DECO)
	local cabin = b(0, 3.25, 0.9, 4.8, 1.5, 5.0, Style.White, SMOOTH)
	cabin.Name = "Cabin"
	b(0, 3.3, -1.68, 4.5, 1.2, 0.12, Style.Glass, Enum.Material.Glass, { Transparency = 0.3, Collide = false, Query = false })
	b(0, 3.3, 3.42, 4.5, 1.2, 0.12, Style.Glass, Enum.Material.Glass, { Transparency = 0.3, Collide = false, Query = false })
	for _, side in { -1, 1 } do
		b(side * 2.42, 3.3, 0.9, 0.06, 1.1, 4.4, Style.Glass, Enum.Material.Glass, { Transparency = 0.3, Collide = false, Query = false })
	end
	-- bumpers, lights, grille, fins
	b(0, 1.0, -5.95, 5.6, 0.5, 0.4, Style.Chrome, METAL, DECO)
	b(0, 1.0, 5.95, 5.6, 0.5, 0.4, Style.Chrome, METAL, DECO)
	b(0, 1.6, -5.83, 3.0, 0.6, 0.1, Style.Chrome, Enum.Material.DiamondPlate, DECO)
	for _, side in { -1, 1 } do
		Parts.ball(m, (frame * CFrame.new(side * 2.0, 1.85, -5.75)).Position, 0.7, Color3.fromRGB(255, 250, 230), Enum.Material.Neon, DECO)
		Parts.wedge(m, frame * CFrame.new(side * 2.35, 2.75, 4.6), V(0.5, 0.9, 2.6), color, SMOOTH, DECO)
		b(side * 2.35, 2.0, 5.82, 0.5, 0.5, 0.1, Style.Cherry, Enum.Material.Neon, DECO)
		for _, along in { -3.7, 3.7 } do
			local wheel = frame * CFrame.new(side * 2.45, 0.95, along)
			Parts.cylinder(m, wheel, 0.9, 1.9, Style.Black, Enum.Material.Rubber, DECO)
			Parts.cylinder(m, wheel * CFrame.new(side * 0.47, 0, 0), 0.06, 1.0, Style.Chrome, METAL, DECO)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Shop fronts across the road

type ShopSpec = { Name: string, X1: number, X2: number, Height: number, Wall: Color3, Awning: Color3, Sign: string }

local SHOPS: { ShopSpec } = {
	{ Name = "Bakery", X1 = -214, X2 = -184, Height = 16, Wall = Color3.fromRGB(240, 206, 196), Awning = Color3.fromRGB(214, 80, 96), Sign = "🥐 Maple Bakery" },
	{ Name = "Hardware", X1 = -182, X2 = -148, Height = 18, Wall = Style.Brick, Awning = Color3.fromRGB(40, 130, 120), Sign = "🔨 Hardware" },
	{ Name = "Cinema", X1 = -146, X2 = -104, Height = 24, Wall = Color3.fromRGB(110, 70, 130), Awning = Color3.fromRGB(246, 182, 46), Sign = "🎬 Bijou Cinema" },
	{ Name = "Books", X1 = -102, X2 = -74, Height = 17, Wall = Color3.fromRGB(196, 226, 210), Awning = Color3.fromRGB(70, 120, 180), Sign = "📚 Books & Co." },
	{ Name = "Barber", X1 = -72, X2 = -48, Height = 15, Wall = Color3.fromRGB(240, 240, 232), Awning = Color3.fromRGB(204, 38, 54), Sign = "💈 Barber" },
	{ Name = "PostOffice", X1 = -46, X2 = -20, Height = 19, Wall = Color3.fromRGB(206, 190, 160), Awning = Color3.fromRGB(46, 84, 160), Sign = "✉️ Post Office" },
	{ Name = "Records", X1 = 20, X2 = 46, Height = 16, Wall = Color3.fromRGB(250, 220, 150), Awning = Color3.fromRGB(30, 30, 40), Sign = "🎵 Records" },
	{ Name = "FiveAndDime", X1 = 48, X2 = 84, Height = 18, Wall = Color3.fromRGB(200, 120, 100), Awning = Color3.fromRGB(240, 200, 60), Sign = "🛍️ Five & Dime" },
	{ Name = "Laundromat", X1 = 86, X2 = 116, Height = 16, Wall = Color3.fromRGB(180, 220, 240), Awning = Color3.fromRGB(80, 160, 210), Sign = "👕 Laundromat" },
	{ Name = "Florist", X1 = 118, X2 = 142, Height = 15, Wall = Color3.fromRGB(250, 210, 226), Awning = Color3.fromRGB(110, 180, 110), Sign = "🌷 Florist" },
	{ Name = "Bank", X1 = 144, X2 = 182, Height = 22, Wall = Color3.fromRGB(226, 222, 210), Awning = Color3.fromRGB(120, 110, 90), Sign = "🏦 Maple Savings" },
	{ Name = "Toys", X1 = 184, X2 = 214, Height = 17, Wall = Color3.fromRGB(170, 210, 250), Awning = Color3.fromRGB(240, 120, 60), Sign = "🧸 Toy Shop" },
}

-- A striped awning along a facade (Z = face), from x1 to x2, its top edge at `top`, `depth` deep.
local function awning(parent: Instance, x1: number, x2: number, face: number, top: number, depth: number, a: Color3, b: Color3)
	local count = math.max(2, math.floor((x2 - x1) / 1.6))
	local step = (x2 - x1) / count
	local drop = 1.6
	local length = math.sqrt(depth * depth + drop * drop)
	local tilt = math.atan2(drop, depth)
	for k = 0, count - 1 do
		local cx = x1 + (k + 0.5) * step
		local cf = CFrame.new(cx, top - drop / 2, face + depth / 2) * CFrame.Angles(tilt, 0, 0)
		Parts.block(parent, cf, V(step, 0.15, length), if k % 2 == 0 then a else b, Enum.Material.Fabric, Parts.SOFT)
	end
	B(parent, x1, top - drop - 0.8, face + depth - 0.1, x2, top - drop, face + depth + 0.05, a, Enum.Material.Fabric, Parts.SOFT)
end

local function shopFront(parent: Instance, spec: ShopSpec, rng: Random)
	local m = Parts.model(parent, spec.Name)
	local face = Layout.Shops
	local x1, x2 = spec.X1, spec.X2
	local back = face - 1.3 -- the shop's wall behind a shallow window display
	local doorX = x1 + 3.5
	local wx1, wx2 = doorX + 2.4, x2 - 1.6 -- the display window
	B(m, x1, 0, face - 22, x2, spec.Height, back, spec.Wall, Enum.Material.Plaster)
	B(m, x1, 9.6, back, x2, spec.Height, face, spec.Wall, Enum.Material.Plaster)
	B(m, x1, 0, back, wx1, 9.6, face, spec.Wall, Enum.Material.Plaster)
	B(m, wx2, 0, back, x2, 9.6, face, spec.Wall, Enum.Material.Plaster)
	B(m, wx1, 0, back, wx2, 1.6, face, Parts.mix(spec.Wall, Style.Black, 0.25), SMOOTH, Parts.SOLID)
	B(m, x1 - 0.3, spec.Height - 1.0, face - 0.4, x2 + 0.3, spec.Height + 0.3, face + 0.4, Parts.mix(spec.Wall, Style.White, 0.5), SMOOTH, Parts.SOLID)
	-- the door and the display window
	B(m, doorX - 1.8, 0, face, doorX + 1.8, 8, face + 0.3, Parts.mix(spec.Awning, Style.Black, 0.3), SMOOTH)
	B(m, doorX - 1.3, 3.5, face + 0.3, doorX + 1.3, 7.2, face + 0.34, Style.Glass, Enum.Material.Glass, { Transparency = 0.3, Collide = false, Query = false, Shadow = false })
	B(m, wx1, 1.6, face - 0.15, wx2, 9.6, face, Style.Glass, Enum.Material.Glass, { Transparency = 0.45, Shadow = false })
	B(m, wx1, 9.4, face - 0.1, wx2, 9.6, face + 0.15, Style.Chrome, METAL, DECO)
	-- goods in the window
	local goods = math.floor((wx2 - wx1 - 1) / 3)
	for k = 0, goods - 1 do
		local gx = wx1 + 2 + k * 3
		local h = 1.2 + rng:NextNumber() * 2.2
		B(m, gx - 0.9, 1.6, back + 0.1, gx + 0.9, 1.6 + h, face - 0.3, Parts.vary(spec.Awning, rng, 0.35), SMOOTH, DECO)
	end
	awning(m, x1 + 0.5, x2 - 0.5, face, 10.6, 3.2, spec.Awning, Style.White)
	-- the sign board above the awning, and upstairs windows
	local sign = B(m, x1 + 2, 11.2, face, x2 - 2, 13.8, face + 0.4, Style.Cream, SMOOTH, DECO)
	Parts.text(sign, Enum.NormalId.Back, spec.Sign, { Color = Parts.mix(spec.Awning, Style.Black, 0.2), PixelsPerStud = 24, MaxDistance = 400, Light = 0.4 })
	if spec.Height >= 17 then
		local windows = math.max(1, math.floor((x2 - x1) / 9))
		local step = (x2 - x1) / windows
		for k = 0, windows - 1 do
			local wx = x1 + (k + 0.5) * step
			B(m, wx - 1.7, 14.6, face, wx + 1.7, math.min(spec.Height - 1.6, 18.6), face + 0.15, Color3.fromRGB(160, 196, 214), Enum.Material.Glass, DECO)
		end
	end
	if spec.Name == "Cinema" then
		-- a marquee with bulbs
		local marquee = B(m, x1 + 4, 15.0, face, x2 - 4, 18.5, face + 2.5, Style.Mustard, SMOOTH, DECO)
		Parts.text(marquee, Enum.NormalId.Back, "NOW SHOWING · ATTACK OF THE 50 FT SUNDAE", { Color = Style.Cherry, PixelsPerStud = 24, MaxDistance = 400 })
		B(m, x1 + 4, 18.5, face, x2 - 4, 18.8, face + 2.6, Color3.fromRGB(255, 240, 200), Enum.Material.Neon, DECO)
	elseif spec.Name == "Barber" then
		local pole = Parts.post(m, V(x2 - 1.2, 3.0, face + 0.6), 3.0, 0.5, Style.White, SMOOTH, DECO)
		pole.Name = "BarberPole"
		for k = 0, 2 do
			Parts.block(m, CFrame.new(x2 - 1.2, 3.5 + k * 0.9, face + 0.6) * CFrame.Angles(0, 0, math.rad(35)), V(0.12, 0.6, 0.52), Style.Cherry, SMOOTH, DECO)
		end
	end
end

-- The Supply Co.: the upgrade shop's counter faces the street (returned: the counter top).
local function supplyCo(parent: Instance): BasePart
	local m = Parts.model(parent, "SupplyCo")
	local face = Layout.Shops
	local x1, x2 = -18.0, 18.0
	local teal = Style.TealDeep
	local back = face - 3 -- the shop's wall behind its display windows
	B(m, x1, 0, face - 24, x2, 20, back, Style.Cream, Enum.Material.Plaster)
	B(m, x1, 10.1, back, x2, 20, face, Style.Cream, Enum.Material.Plaster)
	B(m, x1, 0, back, x1 + 1.2, 10.1, face, Style.Cream, Enum.Material.Plaster)
	B(m, x2 - 1.5, 0, back, x2, 10.1, face, Style.Cream, Enum.Material.Plaster)
	B(m, -6, 0, back, 6, 10.1, face - 0.4, Style.Cream, Enum.Material.Plaster)
	B(m, x1 - 0.3, 0, face - 0.5, x2 + 0.3, 1.8, face + 0.3, teal, SMOOTH, Parts.SOLID)
	B(m, x1 - 0.3, 18.6, face - 0.5, x2 + 0.3, 20.4, face + 0.4, teal, SMOOTH, Parts.SOLID)
	B(m, x1 + 1.2, 0, back, x2 - 1.5, 1.8, face - 0.5, Parts.mix(Style.Cream, Style.Black, 0.2), SMOOTH, Parts.SOLID)
	-- big display windows either side of the counter, and the door at the west end
	for _, span in { { x1 + 5, -6 }, { 6, x2 - 1.5 } } do
		B(m, span[1], 1.8, face - 0.2, span[2], 9.8, face, Style.Glass, Enum.Material.Glass, { Transparency = 0.4, Shadow = false })
		B(m, span[1] - 0.2, 9.8, face - 0.2, span[2] + 0.2, 10.1, face + 0.2, Style.Chrome, METAL, DECO)
	end
	B(m, x1 + 1.2, 0, face - 0.3, x1 + 5, 10.1, face, Style.Cream, Enum.Material.Plaster)
	B(m, x1 + 1.4, 0, face, x1 + 4.6, 8.6, face + 0.3, Style.Cherry, SMOOTH)
	B(m, x1 + 1.8, 4.4, face + 0.3, x1 + 4.2, 8.0, face + 0.34, Style.Glass, Enum.Material.Glass, { Transparency = 0.3, Collide = false, Query = false, Shadow = false })
	-- things for sale in the windows: a stool, a little grill, boxes, a neon tube
	Parts.post(m, V(-10, 1.8, face - 1.6), 2.0, 0.3, Style.Chrome, METAL, DECO)
	Parts.disc(m, V(-10, 4.1, face - 1.6), 0.35, 1.5, Style.Cherry, Enum.Material.Leather, DECO)
	B(m, 8.5, 1.8, face - 2.4, 12.5, 3.6, face - 0.8, Style.Steel, METAL, DECO)
	B(m, 8.7, 3.6, face - 2.2, 12.3, 3.75, face - 1.0, Style.Griddle, METAL, DECO)
	B(m, 13.5, 1.8, face - 2.2, 15.5, 3.4, face - 0.9, Style.WoodPale, Enum.Material.Cardboard, DECO)
	B(m, -15.5, 1.8, face - 2.2, -13.5, 3.2, face - 0.9, Style.WoodPale, Enum.Material.Cardboard, DECO)
	B(m, 9.0, 7.2, face - 2.9, 15.0, 7.5, face - 2.7, Style.Neon, Enum.Material.Neon, DECO)
	-- the walk-up counter under the awning
	B(m, -6, 0, face - 0.4, 6, 3.1, face + 1.2, Style.Wood, Enum.Material.WoodPlanks, Parts.SOLID)
	local counter = B(m, -6.3, 3.1, face - 0.4, 6.3, 3.4, face + 1.5, Style.Ivory, Enum.Material.Marble, named("ShopCounter"))
	B(m, -6.3, 3.0, face + 1.45, 6.3, 3.42, face + 1.6, Style.Chrome, METAL, DECO)
	Parts.ball(m, V(3.8, 3.55, face + 0.7), 0.6, Style.Chrome, METAL, DECO)
	Parts.disc(m, V(3.8, 3.46, face + 0.7), 0.06, 0.8, Style.SteelDark, METAL, DECO)
	B(m, -4.8, 3.4, face - 0.2, -2.4, 4.4, face + 1.0, Style.Teal, SMOOTH, DECO)
	B(m, -6, 3.4, face - 0.4, 6, 9.9, face - 0.3, Parts.mix(Style.Cream, Style.Black, 0.1), SMOOTH)
	-- awning, sign
	awning(m, x1 + 0.5, x2 - 0.5, face, 11.0, 4.0, teal, Style.White)
	local sign = B(m, x1 + 2, 12.0, face, x2 - 2, 17.6, face + 0.5, teal, SMOOTH, DECO)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SupplySign"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0.2
	gui.MaxDistance = 500
	local function line(text: string, y: number, h: number, color: Color3, font: Enum.Font)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, y)
		label.Size = UDim2.fromScale(0.9, h)
		label.Font = font
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = text
		label.Parent = gui
	end
	line("SUPPLY CO.", 0.08, 0.55, Style.Cream, Enum.Font.FredokaOne)
	line("🛠️ Equipment · Seats · Decor for your diner", 0.66, 0.24, Style.Mustard, Enum.Font.FredokaOne)
	gui.Parent = sign
	local tag = B(m, -2.6, 9.95, face - 0.3, 2.6, 10.9, face - 0.25, Style.Cherry, SMOOTH, DECO)
	Parts.text(tag, Enum.NormalId.Back, "🛎️ Upgrades here!", { Color = Style.White, PixelsPerStud = 40 })
	Parts.attrs(counter, { Shop = "Upgrades" })
	return counter
end

-------------------------------------------------------------------------------------------------
-- The town beyond: the back alley's fence and trees, houses further north, trees at the street ends

local function townBeyond(parent: Instance, rng: Random)
	local m = Parts.model(parent, "Town")
	-- a fence along the back of the alley, with trees behind it
	B(m, -E, 0, 78, E, 4.5, 78.4, Color3.fromRGB(240, 234, 220), Enum.Material.WoodPlanks, Parts.SOLID)
	for x = -E + 8, E - 8, 24 do
		tree(m, x + rng:NextNumber() * 6, 84 + rng:NextNumber() * 6, rng)
	end
	-- houses beyond
	local roofs = { Color3.fromRGB(160, 70, 60), Color3.fromRGB(70, 90, 120), Color3.fromRGB(110, 120, 90), Color3.fromRGB(150, 110, 80) }
	for k = 0, 11 do
		local hx = -200 + k * 36 + rng:NextNumber() * 6
		local hz = 108 + rng:NextNumber() * 10
		local wall = Parts.vary(Color3.fromRGB(236, 226, 206), rng, 0.15)
		B(m, hx - 10, 0, hz - 8, hx + 10, 12, hz + 8, wall, Enum.Material.Plaster, Parts.SOLID)
		local roof = roofs[k % #roofs + 1]
		for side = -1, 1, 2 do
			local slope = CFrame.new(hx, 15, hz + side * 4.4) * CFrame.Angles(side * math.rad(38), 0, 0)
			Parts.block(m, slope, V(21, 0.6, 11.6), roof, Enum.Material.RoofShingles, Parts.SOLID)
		end
		B(m, hx - 1.5, 0, hz - 8.2, hx + 1.5, 6, hz - 8, Color3.fromRGB(120, 80, 60), Enum.Material.Wood, DECO)
	end
	-- trees past the cross streets at both ends
	for _, side in { -1, 1 } do
		for k = 0, 5 do
			tree(m, side * (E + C + 10 + (k % 2) * 14), -50 + k * 24, rng)
		end
	end
	-- trees and the houses' gardens behind the shops
	for x = -E + 12, E - 12, 30 do
		tree(m, x + rng:NextNumber() * 8, -70 - rng:NextNumber() * 8, rng)
	end
end

-------------------------------------------------------------------------------------------------

export type Built = { GuestSpawns: { Vector3 }, ShopCounter: BasePart }

-- Builds everything on the street except the ground and the diners.
function Street.build(root: Instance, dinerXs: { number }): Built
	local rng = Random.new(1957)
	local m = Parts.model(nil, "Street")

	-- road markings: a double yellow centre line, parking lanes, crosswalks at both ends
	local mid = (Layout.Curb + Layout.SouthCurb) / 2
	local paint = Layout.RoadTop + 0.02
	for _, dz in { -0.3, 0.3 } do
		B(m, -E + 12, Layout.RoadTop, mid + dz - 0.12, E - 12, paint, mid + dz + 0.12, Style.LineYellow, SMOOTH, DECO)
	end
	for _, z in { Layout.Curb - 7, Layout.SouthCurb + 7 } do
		B(m, -E + 12, Layout.RoadTop, z - 0.12, E - 12, paint, z + 0.12, Style.LineWhite, SMOOTH, DECO)
	end
	for _, side in { -1, 1 } do
		local cx = side * (E - 6)
		for z = Layout.SouthCurb + 1.5, Layout.Curb - 1.5, 3 do
			B(m, cx - 4, Layout.RoadTop, z - 0.75, cx + 4, paint, z + 0.75, Style.LineWhite, SMOOTH, DECO)
		end
	end

	-- the north sidewalk: lamp posts in the gaps between diners, a tree and a bench in front of each diner
	local north = (Layout.Furniture[1] + Layout.Furniture[2]) / 2
	local half = Layout.Pitch / 2
	for index, x in dinerXs do
		if index == 1 then
			lampPost(m, x - half, north - 1)
		end
		lampPost(m, x + half, north - 1)
		tree(m, x - 23, north, rng)
		bench(m, x - 8, north + 0.4, -1)
	end
	hydrant(m, dinerXs[2] + 30, Layout.Curb + 1.2)
	hydrant(m, dinerXs[5] + 30, Layout.Curb + 1.2)
	mailbox(m, dinerXs[3] + 6, north)
	mailbox(m, dinerXs[6] + 6, north)

	-- the south sidewalk: lamp posts and trees by the curb, benches facing the diners
	local south = (Layout.SouthFurniture[1] + Layout.SouthFurniture[2]) / 2
	for x = -165, 165, 66 do
		lampPost(m, x, south + 1)
	end
	for _, x in { -186, -128, -76, 76, 128, 186 } do
		tree(m, x, south, rng)
	end
	for _, x in { -52, -24, 24, 52, -150, 150 } do
		bench(m, x, south - 0.4, 1)
	end

	-- parked cars along both curbs
	local colors = Style.CarColors
	local northCars = { dinerXs[1] + 12, dinerXs[3] - 14, dinerXs[4] + 20, dinerXs[6] - 10 }
	for k, x in northCars do
		car(m, x, Layout.Curb - 3.5, -1, colors[(k - 1) % #colors + 1])
	end
	for k, x in { -170, -92, -12, 64, 140, 196 } do
		car(m, x, Layout.SouthCurb + 3.5, 1, colors[(k + 3) % #colors + 1])
	end

	-- the shops across the road, the Supply Co. in the middle
	for _, spec in SHOPS do
		shopFront(m, spec, rng)
	end
	local counter = supplyCo(m)
	townBeyond(m, rng)

	m.Parent = root
	local walk = Layout.Walk
	return {
		GuestSpawns = { Vector3.new(-E + 6, 0, walk), Vector3.new(E - 6, 0, walk) },
		ShopCounter = counter,
	}
end

return Street
