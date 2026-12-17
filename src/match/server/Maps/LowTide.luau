-- Low Tide: Harrowmouth, a fishing town on a tidal harbour, on a rainy night. The sea is to the south;
-- the old town sits on a low rise to the north-west. The six sites run round the harbour:
--   I    Customs House  (-300, -190)  cobbled square in the old town, the Customs House with its clock
--   II   Salthouse      (-380,   40)  the salthouse yard on the west wharf, loading docks, a cold cellar
--   III  Fish Market    (-170,  132)  an open market hall on the quay, fishing boats alongside
--   IV   Crane Yard     (  50,  108)  cargo stacks and two great timber cranes, a merchant carrack moored
--   V    Sea Wall Sluice( 245,   40)  the flood apron behind the sea wall, the sluice gatehouse on the canal
--   VI   Ferry Slip     ( 410,  178)  the ferry house forecourt; a pier runs south to the Patience's berth
-- The squad inserts on the coast road at the north-west (-470, -330). The harbour water is one part that
-- the rising tide (Act II) lifts from LowY to HighY.
local Kit = require(script.Parent.Kit)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local COLORS = Kit.COLORS
local part, deco = Kit.part, Kit.deco
local rgb = Kit.rgb
local smooth = Kit.smooth

local LowTide = {
	Id = "LowTide",
	DisplayName = "Low Tide",
	Description = "A harbour town drowning under the Blight's tide: wardfires from the customs house down to the ferry slip.",
	Lighting = { Start = StageLighting.Presets.LowTideDusk, End = StageLighting.Presets.LowTideNight },
}

local function V(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

local WATER_LOW = -3
local WATER_HIGH = 1.2
local CANAL_X0, CANAL_X1 = 316, 332
local CANAL_END = 136
local BOUNDS = { Min = Vector3.new(-540, -20, -470), Max = Vector3.new(540, 120, 440) }

local SITES = {
	{ Id = "Customs", Name = "Customs House", X = -300, Z = -190, Radius = 55 },
	{ Id = "Cannery", Name = "Salthouse", X = -380, Z = 40, Radius = 55 },
	{ Id = "Market", Name = "Fish Market", X = -170, Z = 132, Radius = 55 },
	{ Id = "Cranes", Name = "Crane Yard", X = 50, Z = 108, Radius = 56 },
	{ Id = "Sluice", Name = "Sea Wall Sluice", X = 245, Z = 40, Radius = 54 },
	{ Id = "Ferry", Name = "Ferry Slip", X = 410, Z = 178, Radius = 56 },
}
local INSERTION = V(-470, -330)
local LANDING_ZONE = V(438, 375)

local STREETS = {
	{ Width = 22, Points = { V(-620, -480), V(-470, -330), V(-400, -262), V(-345, -215) } },
	{ Width = 20, Points = { V(-470, -330), V(600, -330) } },
	{ Width = 22, Points = { V(-600, -70), V(600, -70) } },
	{ Width = 20, Points = { V(-300, -140), V(-318, -75), V(-352, -15) } },
	{ Width = 18, Points = { V(-250, -190), V(-170, -190) } },
	{ Width = 18, Points = { V(-362, -232), V(-376, -330) } },
	{ Width = 16, Points = { V(-470, -196), V(-352, -196) } },
	{ Width = 22, Points = { V(-330, 62), V(-262, 86), V(-222, 112) } },
	{ Width = 22, Points = { V(-118, 118), V(-50, 108), V(-4, 106) } },
	{ Width = 22, Points = { V(104, 98), V(150, 74), V(194, 50) } },
	{ Width = 22, Points = { V(296, 66), V(350, 66), V(368, 124) } },
	{ Width = 20, Points = { V(-170, -330), V(-170, -70), V(-170, 80) } },
	{ Width = 20, Points = { V(50, -330), V(50, -70), V(50, 54) } },
	{ Width = 18, Points = { V(298, -330), V(298, -70), V(286, -12) } },
	{ Width = 20, Points = { V(410, -330), V(410, -70), V(410, 124) } },
	{ Width = 18, Points = { V(-170, -190), V(-60, -200), V(50, -200) } },
	{ Width = 16, Points = { V(160, -330), V(160, -70) } },
	{ Width = 16, Points = { V(-60, -200), V(-60, -70) } },
}

---------------------------------------------------------------------------------------------------
-- Ground

local function coastZ(x: number): number
	if x < -252 then
		return 128
	elseif x < 180 then
		return 212
	elseif x < CANAL_X1 then
		return 136
	end
	return 264
end

local function landHeight(x: number, z: number): number
	local old = 6 * smooth((-z - 70) / 90) * smooth((-x - 110) / 110)
	local hill = math.max(46 * smooth((-z - 395) / 90), 40 * smooth((-x - 530) / 70), 40 * smooth((x - 548) / 70))
	if hill > 0 then
		hill *= 1 + 0.3 * math.noise(x / 70, z / 70, 4.2)
	end
	return old + hill
end

local function isCanal(x: number, z: number): boolean
	return x >= CANAL_X0 and x < CANAL_X1 and z < CANAL_END
end

local function isSea(x: number, z: number): boolean
	return z >= coastZ(x)
end

local function height(x: number, z: number): number
	if isCanal(x, z) then
		return -9
	end
	local cz = coastZ(x)
	if z >= cz then
		return -14 - math.min(12, (z - cz) * 0.1) + 1.5 * math.noise(x / 40, z / 40, 1.3)
	end
	-- Just inside the canal mouth the coast is the sea wall; keep the land flat up to it.
	return landHeight(x, z)
end

local function siteAt(x: number, z: number, margin: number): any
	for _, site in SITES do
		local dx, dz = x - site.X, z - site.Z
		if dx * dx + dz * dz < (site.Radius + margin) ^ 2 then
			return site
		end
	end
	return nil
end

local M = Enum.Material
local function material(x: number, z: number, h: number, slope: number): Enum.Material
	if h < -4 then
		return if isCanal(x, z) then M.Slate else M.Mud
	end
	if slope > 0.85 then
		return M.Rock
	end
	if h > 9 then
		return if math.noise(x / 30, z / 30, 7.7) > 0.15 then M.Rock elseif slope > 0.5 then M.Ground else M.Grass
	end
	local site = siteAt(x, z, 6)
	if site then
		if site.Id == "Customs" then
			return M.Cobblestone
		elseif site.Id == "Cranes" or site.Id == "Ferry" then
			return M.Pavement
		elseif site.Id == "Market" then
			return M.Pavement
		end
		return M.Pavement
	end
	local road = Kit.roadDistance(x, z)
	if road < 0 then
		return M.Cobblestone
	end
	if coastZ(x) - z < 30 then
		return M.Pavement
	end
	if road < 3 then
		return M.Pavement
	end
	return if math.noise(x / 26, z / 26, 2.2) > 0.42 then M.Ground else M.Pavement
end

---------------------------------------------------------------------------------------------------
-- Port pieces

-- Cargo stacks: great iron-strapped timber crates, weathered, a few with their merchants' faded paint.
local CONTAINER_COLORS = {
	rgb(104, 76, 52),
	rgb(88, 66, 48),
	rgb(116, 88, 60),
	rgb(110, 62, 46),
	rgb(82, 76, 66),
	rgb(108, 96, 70),
	rgb(122, 104, 78),
	rgb(66, 72, 80),
}
local CH, CW = 7.6, 7.2

local function container(parent: Instance, cf: CFrame, length: number, paint: Color3)
	local color = Kit.weather(paint, cf.Position, 0.14)
	part(parent, { Name = "Container", Size = Vector3.new(CW, CH, length), CFrame = cf, Color = color, Material = M.WoodPlanks })
	deco(parent, { Name = "Doors", Size = Vector3.new(CW + 0.1, CH + 0.1, 0.3), CFrame = cf * CFrame.new(0, 0, length / 2 - 0.1), Color = color:Lerp(rgb(0, 0, 0), 0.35), Material = M.Wood })
end

-- A stack of `tiers` containers at `base` (ground point), lying along `yaw`.
local function stack(parent: Instance, base: Vector3, yaw: number, length: number, tiers: number, rng: Random)
	for tier = 1, tiers do
		local nudge = if tier > 1 then rng:NextNumber(-0.5, 0.5) else 0
		local turn = yaw + (if rng:NextNumber() < 0.5 then 0 else math.pi) + (if tier > 1 then math.rad(rng:NextNumber(-1, 1)) else 0)
		local cf = CFrame.new(base + Vector3.new(0, (tier - 0.5) * CH + (tier - 1) * 0.03, 0)) * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, nudge)
		container(parent, cf, length, CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)])
	end
end

-- A great timber harbour crane at `x`: landward legs at `landZ`, seaward legs at `seaZ`, its jib out over
-- the sea, lanterns under the portal beam.
local function quayCrane(parent: Instance, x: number, landZ: number, seaZ: number, siteId: string)
	local model = Kit.model("QuayCrane", parent)
	local paint = Kit.weather(rgb(104, 78, 54), Vector3.new(x, 0, landZ), 0.08)
	local dark = rgb(62, 48, 36)
	local rope = rgb(120, 102, 74)
	local legTop = 44
	for _, z in { landZ, seaZ } do
		for _, dx in { -10, 10 } do
			part(model, { Name = "Leg", Size = Vector3.new(2.2, legTop, 2.2), CFrame = CFrame.new(x + dx, legTop / 2, z), Color = paint, Material = M.Wood })
			part(model, { Name = "Bogie", Size = Vector3.new(4.6, 2, 3), CFrame = CFrame.new(x + dx, 1, z), Color = Kit.weather(COLORS.Stone, Vector3.new(x + dx, 0, z), 0.1), Material = M.Cobblestone })
		end
		deco(model, { Name = "Portal", Size = Vector3.new(24, 3, 2.4), CFrame = CFrame.new(x, legTop - 1.5, z), Color = paint, Material = M.WoodPlanks })
		deco(model, { Name = "Sill", Size = Vector3.new(22, 1.6, 2), CFrame = CFrame.new(x, 22, z), Color = paint, Material = M.Wood })
	end
	local span = seaZ - landZ
	for _, dx in { -10, 10 } do
		deco(model, { Name = "Girder", Size = Vector3.new(2, 2.4, span + 4), CFrame = CFrame.new(x + dx, legTop, (landZ + seaZ) / 2), Color = paint, Material = M.Wood })
		Kit.beam(model, Vector3.new(x + dx, 22, landZ), Vector3.new(x + dx, legTop - 2, seaZ), 0.9, paint, M.Wood)
	end
	local boomY = legTop + 6
	local boomFrom, boomTo = landZ - 28, seaZ + 96
	deco(model, { Name = "Boom", Size = Vector3.new(5.4, 3, boomTo - boomFrom), CFrame = CFrame.new(x, boomY, (boomFrom + boomTo) / 2), Color = paint, Material = M.WoodPlanks })
	deco(model, { Name = "MachineHouse", Size = Vector3.new(12, 6.4, 14), CFrame = CFrame.new(x, boomY + 4.7, landZ - 14), Color = Kit.weather(rgb(110, 86, 60), Vector3.new(x, boomY, landZ), 0.08), Material = M.WoodPlanks })
	deco(model, { Name = "Apex", Size = Vector3.new(1.8, 20, 1.8), CFrame = CFrame.new(x, boomY + 11, landZ + 6), Color = paint, Material = M.Wood })
	Kit.beam(model, Vector3.new(x, boomY + 21, landZ + 6), Vector3.new(x, boomY + 1, boomTo - 6), 0.45, rope, M.Fabric)
	Kit.beam(model, Vector3.new(x, boomY + 21, landZ + 6), Vector3.new(x, boomY + 1, boomFrom + 4), 0.45, rope, M.Fabric)
	deco(model, { Name = "Trolley", Size = Vector3.new(6.4, 2.8, 7), CFrame = CFrame.new(x, boomY - 3, seaZ + 30), Color = dark, Material = M.WoodPlanks })
	deco(model, { Name = "Cab", Size = Vector3.new(3.6, 3.2, 4.6), CFrame = CFrame.new(x, boomY - 6, seaZ + 30), Color = dark, Material = M.WoodPlanks })
	Kit.beam(model, Vector3.new(x, boomY - 4.5, seaZ + 30), Vector3.new(x, 20, seaZ + 30), 0.2, rope, M.Fabric)
	deco(model, { Name = "Spreader", Size = Vector3.new(36, 1.2, 8), CFrame = CFrame.new(x, 19.4, seaZ + 30), Color = paint, Material = M.WoodPlanks })
	-- Lanterns under the portal beam light the quay apron.
	for _, dx in { -6, 6 } do
		local lamp = deco(model, {
			Name = "Lens",
			Size = Vector3.new(1.1, 1.4, 1.1),
			CFrame = CFrame.new(x + dx, legTop - 3.8, landZ - 2),
			Color = COLORS.Warm,
			Material = M.Neon,
			CastShadow = false,
		})
		if dx < 0 then
			Kit.spot(lamp, COLORS.WarmLight, 70, 2.4, 100, false, Enum.NormalId.Bottom)
			Kit.tagLamp(lamp, siteId)
		end
	end
	for _, z in { boomFrom + 1, boomTo - 1 } do
		local lantern = deco(model, { Name = "WarningLight", Size = Vector3.new(0.8, 1, 0.8), CFrame = CFrame.new(x, boomY + 2.2, z), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
		Kit.light(lantern, COLORS.SodiumLight, 10, 0.8)
	end
end

-- The merchant carrack moored along the terminal quay (decoration on the water): a tarred hull, a
-- sterncastle with lit windows, a tall mast and cargo lashed on deck.
local function ship(parent: Instance, x0: number, x1: number, z: number, rng: Random)
	local model = Kit.model("CargoShip", parent)
	local hull = Kit.weather(rgb(58, 46, 36), Vector3.new(x0, 0, z), 0.06)
	deco(model, { Name = "Hull", Size = Vector3.new(x1 - x0, 20, 36), CFrame = CFrame.new((x0 + x1) / 2, 1, z), Color = hull, Material = M.WoodPlanks })
	deco(model, { Name = "Bow", Size = Vector3.new(25.5, 20, 25.5), CFrame = CFrame.new(x1 + 2, 1, z) * CFrame.Angles(0, math.rad(45), 0), Color = hull, Material = M.WoodPlanks })
	deco(model, { Name = "Boot", Size = Vector3.new(x1 - x0 + 2, 3, 36.4), CFrame = CFrame.new((x0 + x1) / 2, -7.5, z), Color = rgb(34, 30, 28), Material = M.WoodPlanks })
	deco(model, { Name = "Rail", Size = Vector3.new(x1 - x0, 0.5, 36.6), CFrame = CFrame.new((x0 + x1) / 2, 11.3, z), Color = rgb(96, 74, 52), Material = M.Wood })
	local sx = x0 + 17
	deco(model, { Name = "Bridge", Size = Vector3.new(18, 24, 32), CFrame = CFrame.new(sx, 23, z), Color = Kit.weather(rgb(92, 70, 50), Vector3.new(sx, 23, z), 0.06), Material = M.WoodPlanks })
	for level = 0, 3 do
		local lit = level == 3 or rng:NextNumber() < 0.3
		deco(model, {
			Name = "BridgeWindows",
			Size = Vector3.new(18.2, 1.1, 32.2),
			CFrame = CFrame.new(sx, 15 + level * 5, z),
			Color = if lit then COLORS.Window else COLORS.Glass,
			Material = if lit then M.Neon else M.Glass,
			Transparency = if lit then 0.35 else 0,
			Reflectance = if lit then 0 else 0.12,
		})
	end
	deco(model, { Name = "Funnel", Size = Vector3.new(1.8, 48, 1.8), CFrame = CFrame.new(sx + 33.5, 35, z), Color = rgb(78, 60, 44), Material = M.Wood })
	local mast = deco(model, { Name = "MastLight", Size = Vector3.new(1, 1.2, 1), CFrame = CFrame.new(sx + 33.5, 60, z), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
	Kit.light(mast, COLORS.SodiumLight, 12, 1)
	for bay = 0, 8 do
		local bx = sx + 24 + bay * 19
		if bx > x1 - 10 then
			break
		end
		for row = -1, 1 do
			for tier = 1, rng:NextInteger(1, 3) do
				deco(model, {
					Name = "DeckContainer",
					Size = Vector3.new(17.5, CH, CW + 1.4),
					CFrame = CFrame.new(bx, 11.5 + (tier - 0.5) * CH, z + row * (CW + 2)),
					Color = Kit.weather(CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)], Vector3.new(bx, tier, z + row), 0.14),
					Material = if (bay + row + tier) % 3 == 0 then M.Fabric else M.WoodPlanks,
				})
			end
		end
	end
end

-- A quay wall along the coast from a to b (the sea on the `seaSide` of the line), with a stone coping,
-- bollards and an invisible wall at the edge of the play area.
local function quayWall(parent: Instance, a: Vector3, b: Vector3, seaSide: Vector3, bollards: boolean)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local length = flat.Magnitude
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	-- Local +X of cf points to the side; move the wall so its sea face is on the line.
	local outward = seaSide.Unit
	part(parent, {
		Name = "QuayWall",
		Size = Vector3.new(4, 15.5, length + 4),
		CFrame = cf + outward * -1.6 + Vector3.new(0, -7.5, 0),
		Color = Kit.weather(rgb(78, 80, 78), mid, 0.06),
		Material = M.Limestone,
	})
	Kit.floor(part(parent, {
		Name = "Coping",
		Size = Vector3.new(3, 0.6, length + 3),
		CFrame = cf + outward * -1.4 + Vector3.new(0, 0.05, 0),
		Color = Kit.weather(rgb(112, 110, 106), mid, 0.06),
		Material = M.Granite,
	}), true)
	if bollards then
		local count = math.floor(length / 26)
		for i = 0, count do
			local p = a:Lerp(b, (i + 0.5) / (count + 1)) - outward * 2
			Kit.cylinder(parent, Vector3.new(p.X, 1.05, p.Z), 1.4, 1.6, { Name = "Bollard", Color = rgb(36, 38, 42), Material = M.Metal })
		end
	end
	Kit.boundary(parent, a + outward * 0.4, b + outward * 0.4, 40)
end

---------------------------------------------------------------------------------------------------
-- Landmarks

local STONE = rgb(146, 138, 120)
local STONE_LIGHT = rgb(170, 162, 144)

local function customsHouse(parent: Instance, rng: Random)
	local base = Vector3.new(-300, 6, -271)
	local cf = CFrame.lookAt(base, base + Vector3.new(0, 0, 1))
	local model = Kit.building(parent, cf, Vector2.new(92, 40), {
		Name = "CustomsHouse",
		Color = STONE,
		Material = M.Plaster,
		Roof = "Flat",
		RoofColor = rgb(60, 60, 62),
		Floors = 3,
		FloorHeight = 10,
		Faces = { "Front", "Left", "Right" },
		LitChance = 0.12,
		Door = false,
		Rng = rng,
		Trim = STONE_LIGHT,
	})
	-- Clock tower over the middle.
	local towerBase = base + Vector3.new(0, 32, 0)
	part(model, { Name = "Tower", Size = Vector3.new(14, 20, 14), CFrame = CFrame.new(towerBase + Vector3.new(0, 10, 0)), Color = Kit.weather(STONE, towerBase, 0.05), Material = M.Plaster })
	deco(model, { Name = "TowerCap", Size = Vector3.new(16, 1.2, 16), CFrame = CFrame.new(towerBase + Vector3.new(0, 20.6, 0)), Color = STONE_LIGHT, Material = M.Limestone })
	for _, s in { -1, 1 } do
		Kit.wedge(model, { Name = "Spire", Size = Vector3.new(15, 9, 7.5), CFrame = CFrame.new(towerBase + Vector3.new(0, 25.7, s * 3.75)) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0), Color = rgb(60, 76, 72), Material = M.Slate, CanCollide = false })
	end
	-- A back-lit clock dial: a dim glow, not a lamp.
	local face = deco(model, { Name = "ClockFace", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 9, 9), CFrame = CFrame.new(towerBase + Vector3.new(0, 11, 7.2)) * CFrame.Angles(0, math.rad(90), 0), Color = rgb(178, 164, 128), Material = M.Neon, Transparency = 0.15 })
	Kit.light(face, rgb(255, 222, 170), 16, 0.6)
	Kit.tagLamp(face, nil)
	deco(model, { Name = "HourHand", Size = Vector3.new(0.4, 2.6, 0.2), CFrame = CFrame.new(towerBase + Vector3.new(0.6, 12, 7.5)) * CFrame.Angles(0, 0, math.rad(-40)), Color = rgb(20, 20, 20), Material = M.Metal })
	deco(model, { Name = "MinuteHand", Size = Vector3.new(0.3, 3.8, 0.2), CFrame = CFrame.new(towerBase + Vector3.new(-1.2, 11.6, 7.5)) * CFrame.Angles(0, 0, math.rad(60)), Color = rgb(20, 20, 20), Material = M.Metal })
	-- Portico: four columns, an entablature and a pediment, over three shallow steps.
	for i = -1.5, 1.5 do
		Kit.cylinder(model, base + Vector3.new(i * 7, 8, 24), 2.4, 16, { Name = "Column", Color = STONE_LIGHT, Material = M.Limestone })
	end
	deco(model, { Name = "Entablature", Size = Vector3.new(32, 2.4, 8), CFrame = CFrame.new(base + Vector3.new(0, 17.2, 22)), Color = STONE_LIGHT, Material = M.Limestone })
	for _, s in { -1, 1 } do
		Kit.wedge(model, { Name = "Pediment", Size = Vector3.new(16, 6, 8), CFrame = CFrame.new(base + Vector3.new(s * 8, 21.4, 22)) * CFrame.Angles(0, math.rad(s * 90), 0), Color = STONE_LIGHT, Material = M.Limestone, CanCollide = false })
	end
	for step = 0, 2 do
		Kit.floor(part(model, { Name = "Step", Size = Vector3.new(34 - step * 2, 0.5, 10 - step * 2), CFrame = CFrame.new(base + Vector3.new(0, 0.25 + step * 0.5, 23 - step)), Color = STONE_LIGHT:Lerp(rgb(96, 96, 96), 0.3), Material = M.Granite }), true)
	end
	deco(model, { Name = "Doors", Size = Vector3.new(8, 10, 0.4), CFrame = CFrame.new(base + Vector3.new(0, 5, 20.1)), Color = COLORS.TimberDark, Material = M.Wood })
	for _, x in { -30, 30 } do
		Kit.wallLamp(model, CFrame.lookAt(base + Vector3.new(x, 12, 20.2), base + Vector3.new(x, 12, 40)), "Customs", COLORS.Warm, 28)
	end
end

local function cannery(parent: Instance, rng: Random)
	-- The main building west of the yard, loading docks facing east.
	local base = Vector3.new(-486, 0, 40)
	local cf = CFrame.lookAt(base, base + Vector3.new(1, 0, 0))
	local model = Kit.building(parent, cf, Vector2.new(146, 66), {
		Name = "Cannery",
		Color = COLORS.Brick,
		Material = M.Brick,
		Roof = "Shed",
		RoofColor = rgb(64, 66, 66),
		Floors = 2,
		FloorHeight = 12,
		Faces = { "Front" },
		LitChance = 0.1,
		Door = false,
		Rng = rng,
		Trim = COLORS.BrickDark,
	})
	-- Painted name board (blank: no text) and big timber doors on the dock face.
	deco(model, { Name = "Board", Size = Vector3.new(0.4, 4, 60), CFrame = CFrame.new(-452.6, 22, 40), Color = rgb(200, 194, 176), Material = M.Wood })
	for i = 0, 4 do
		local z = -6 + i * 24
		deco(model, { Name = "RollerDoor", Size = Vector3.new(0.3, 11, 13), CFrame = CFrame.new(-452.7, 8.5, z), Color = Kit.weather(rgb(92, 70, 50), Vector3.new(-452, 0, z), 0.12), Material = M.WoodPlanks })
	end
	-- The loading dock: a raised stone deck with ramps at both ends.
	local dock = part(model, { Name = "Dock", Size = Vector3.new(10, 3, 112), CFrame = CFrame.new(-448, 1.5, 40), Color = COLORS.Concrete, Material = M.Limestone })
	Kit.floor(dock, true)
	for _, z in { -16, 96 } do
		local dir = if z < 0 then -1 else 1
		Kit.floor(Kit.ramp(model, Vector3.new(-448, 3, z), Vector3.new(-448, 0, z + dir * 12), 10, { Color = COLORS.Concrete }), true)
	end
	-- Dock canopy with two great lanterns lighting the yard.
	deco(model, { Name = "Canopy", Size = Vector3.new(12, 0.6, 114), CFrame = CFrame.new(-446, 15, 40) * CFrame.Angles(0, 0, math.rad(-6)), Color = rgb(78, 60, 44), Material = M.WoodPlanks })
	for _, z in { 12, 68 } do
		local lens = deco(model, { Name = "Lens", Size = Vector3.new(1.1, 1.4, 1.1), CFrame = CFrame.lookAt(Vector3.new(-451.5, 18, z), Vector3.new(-380, 0, z)), Color = COLORS.Warm, Material = M.Neon, CastShadow = false })
		Kit.spot(lens, COLORS.WarmLight, 90, 2.6, 70, z == 12)
		Kit.tagLamp(lens, "Cannery")
	end
	Kit.claim(CFrame.new(-440, 0, 40), 26, 150)
	-- Chimney.
	Kit.cylinder(model, Vector3.new(-506, 40, -8), 9, 80, { Name = "Chimney", Color = COLORS.BrickDark, Material = M.Brick })
	Kit.cylinder(model, Vector3.new(-506, 80.5, -8), 10, 1.5, { Name = "ChimneyCap", Color = rgb(50, 40, 36), Material = M.Slate, CanCollide = false, CanQuery = false })
	-- The smokehouse fire still glows at the top of the chimney.
	local warning = deco(model, { Name = "WarningLight", Size = Vector3.new(6, 0.4, 6), CFrame = CFrame.new(-506, 81.4, -8), Color = COLORS.Fire, Material = M.Neon, CastShadow = false })
	Kit.light(warning, COLORS.Fire, 14, 0.9)
	-- The cold cellar house on the north side of the yard.
	Kit.building(parent, CFrame.lookAt(Vector3.new(-406, 0, -41), Vector3.new(-406, 0, 0)), Vector2.new(66, 24), {
		Name = "ColdStore",
		Color = rgb(128, 124, 116),
		Material = M.Cobblestone,
		Roof = "Flat",
		RoofColor = rgb(80, 82, 84),
		Floors = 1,
		FloorHeight = 14,
		Faces = { "Front" },
		LitChance = 0,
		Door = false,
		Rng = rng,
	})
	for _, x in { -426, -388 } do
		deco(parent, { Name = "RollerDoor", Size = Vector3.new(12, 10, 0.3), CFrame = CFrame.new(x, 5, -28.9), Color = Kit.weather(rgb(86, 66, 48), Vector3.new(x, 0, -29), 0.12), Material = M.WoodPlanks })
	end
	Kit.wallLamp(parent, CFrame.lookAt(Vector3.new(-406, 11, -28.8), Vector3.new(-406, 11, 0)), "Cannery", COLORS.Cold, 30)
	-- Fishing trawler at the wharf, and a derrick.
	Kit.boat(parent, CFrame.lookAt(Vector3.new(-410, WATER_LOW, 142), Vector3.new(-380, WATER_LOW, 142)), 34, rgb(46, 62, 70), rng)
	Kit.boat(parent, CFrame.lookAt(Vector3.new(-330, WATER_LOW, 140), Vector3.new(-300, WATER_LOW, 144)), 26, rgb(96, 40, 34), rng)
	local derrick = Kit.model("Derrick", parent)
	part(derrick, { Name = "Base", Size = Vector3.new(4, 3, 4), CFrame = CFrame.new(-440, 1.5, 118), Color = COLORS.Stone, Material = M.Cobblestone })
	Kit.strut(derrick, Vector3.new(-440, 3, 118), Vector3.new(-440, 22, 118), 1, rgb(100, 76, 52), M.Wood)
	Kit.beam(derrick, Vector3.new(-440, 4, 118), Vector3.new(-418, 18, 132), 0.7, rgb(100, 76, 52), M.Wood)
	Kit.beam(derrick, Vector3.new(-418, 18, 132), Vector3.new(-418, 6, 132), 0.15, rgb(120, 102, 74), M.Fabric)
end

local function fishMarket(parent: Instance, rng: Random)
	local model = Kit.model("FishMarket", parent)
	local x0, x1, z0, z1 = -206, -134, 142, 186
	local eave, ridge = 13, 19
	local steel = rgb(84, 64, 46)
	for x = x0, x1, 12 do
		for _, z in { z0, z1 } do
			part(model, { Name = "Column", Size = Vector3.new(1.2, eave, 1.2), CFrame = CFrame.new(x, eave / 2, z), Color = steel, Material = M.Wood })
		end
	end
	local midZ = (z0 + z1) / 2
	local half = (z1 - z0) / 2 + 3
	for _, s in { -1, 1 } do
		deco(model, {
			Name = "Roof",
			Size = Vector3.new(x1 - x0 + 6, 0.6, math.sqrt(half * half + (ridge - eave) ^ 2)),
			CFrame = CFrame.new((x0 + x1) / 2, (eave + ridge) / 2, midZ + s * half / 2) * CFrame.Angles(s * math.atan2(ridge - eave, half), 0, 0),
			Color = rgb(96, 54, 42),
			Material = M.ClayRoofTiles,
		})
	end
	deco(model, { Name = "Ridge", Size = Vector3.new(x1 - x0 + 6, 1, 1.6), CFrame = CFrame.new((x0 + x1) / 2, ridge + 0.3, midZ), Color = steel, Material = M.Wood })
	for x = x0, x1, 12 do
		Kit.beam(model, Vector3.new(x, eave, z0), Vector3.new(x, eave, z1), 0.6, steel, M.Wood)
	end
	-- Stall counters in two rows, with gaps to walk through.
	for row, z in { 154, 174 } do
		for i = 0, 3 do
			local x = x0 + 10 + i * 17 + (row - 1) * 5
			part(model, { Name = "Counter", Size = Vector3.new(11, 3, 3.4), CFrame = CFrame.new(x, 1.5, z), Color = rgb(150, 150, 146), Material = M.Limestone })
			deco(model, { Name = "CounterTop", Size = Vector3.new(11.2, 0.3, 3.6), CFrame = CFrame.new(x, 3.1, z), Color = rgb(112, 88, 62), Material = M.WoodPlanks })
			if rng:NextNumber() < 0.6 then
				deco(model, { Name = "FishBoxes", Size = Vector3.new(3, 0.8, 2.4), CFrame = CFrame.new(x + rng:NextNumber(-3, 3), 3.65, z), Color = rgb(120, 98, 66), Material = M.WoodPlanks })
			end
		end
	end
	-- Lamps hanging under the roof.
	for i, x in { x0 + 12, x0 + 36, x0 + 60 } do
		local lamp = deco(model, { Name = "Lamp", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.new(x, eave - 1.9, midZ), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
		Kit.spot(lamp, COLORS.SodiumLight, 44, 2.4, 120, i == 2, Enum.NormalId.Bottom)
		Kit.tagLamp(lamp, "Market")
		Kit.beam(model, Vector3.new(x, eave - 1.3, midZ), Vector3.new(x, ridge - 0.2, midZ), 0.15, rgb(30, 30, 30))
	end
	Kit.claim(CFrame.new((x0 + x1) / 2, 0, midZ), 4, 4)
	-- Boats moored along the quay.
	for i, x in { -220, -176, -128, -86 } do
		local colors = { rgb(46, 62, 70), rgb(96, 40, 34), rgb(52, 80, 58), rgb(170, 160, 140) }
		Kit.boat(parent, CFrame.lookAt(Vector3.new(x, WATER_LOW, 226), Vector3.new(x + 30, WATER_LOW, 226 + (i % 2) * 4)), rng:NextNumber(22, 30), colors[i], rng)
	end
end

local function craneYard(parent: Instance, rng: Random)
	quayCrane(parent, 12, 180, 206, "Cranes")
	quayCrane(parent, 98, 180, 206, "Cranes")
	ship(parent, -110, 150, 238, rng)
	-- Container field north of the yard, with aisles.
	for row, z in { -48, -12, 22 } do
		for col = 0, 4 do
			local x = -20 + col * 40
			if math.abs(x - 50) < 12 then
				continue -- Dock Street runs through here
			end
			local tiers = if row == 3 then rng:NextInteger(1, 2) else rng:NextInteger(2, 3)
			stack(parent, Vector3.new(x - 9, 0, z), 0, 17.5, tiers, rng)
			stack(parent, Vector3.new(x + 9, 0, z), 0, 17.5, rng:NextInteger(1, tiers), rng)
			Kit.claim(CFrame.new(x, 0, z), 26, 20)
		end
	end
	-- East end of the terminal: long stacks in pairs with aisles between.
	for i, z in { 118, 134, 160, 176, 198 } do
		stack(parent, Vector3.new(148, 0, z), math.pi / 2, 35, if i == 1 then 1 else rng:NextInteger(2, 3), rng)
		Kit.claim(CFrame.new(148, 0, z), 37, 8)
	end
	-- In the yard: a timber cargo gantry, a single stack and a guard hut for cover.
	local carrier = Kit.model("StraddleCarrier", parent)
	local paint = rgb(98, 74, 52)
	for _, dx in { -5, 5 } do
		for _, dz in { -7, 7 } do
			part(carrier, { Name = "Leg", Size = Vector3.new(1.4, 18, 1.4), CFrame = CFrame.new(18 + dx, 9, 70 + dz), Color = paint, Material = M.Wood })
		end
		deco(carrier, { Name = "Sill", Size = Vector3.new(1.6, 1.6, 17), CFrame = CFrame.new(18 + dx, 1.4, 70), Color = paint, Material = M.Wood })
	end
	deco(carrier, { Name = "Top", Size = Vector3.new(12, 2.4, 16), CFrame = CFrame.new(18, 19, 70), Color = paint, Material = M.WoodPlanks })
	deco(carrier, { Name = "Cab", Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(23, 21.5, 63), Color = rgb(72, 56, 42), Material = M.WoodPlanks })
	stack(parent, Vector3.new(84, 0, 74), math.pi / 2, 17.5, 1, rng)
	stack(parent, Vector3.new(8, 0, 140), 0, 17.5, 2, rng)
	Kit.building(parent, CFrame.lookAt(Vector3.new(92, 0, 146), Vector3.new(60, 0, 120)), Vector2.new(10, 8), {
		Name = "GuardHut",
		Color = rgb(120, 92, 64),
		Material = M.WoodPlanks,
		Roof = "Flat",
		RoofColor = rgb(80, 80, 80),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front", "Left" },
		LitChance = 1,
		Rng = rng,
	})
	Kit.floodlight(parent, Vector3.new(-4, 0, 58), Vector3.new(50, 0, 110), "Cranes", { Height = 30, Count = 3, Shadows = true })
	Kit.floodlight(parent, Vector3.new(110, 0, 64), Vector3.new(50, 0, 110), "Cranes", { Height = 30, Count = 3 })
end

local function seaWall(parent: Instance, rng: Random)
	local model = Kit.model("SeaWall", parent)
	-- Promenade on a berm along the coast, a parapet on the sea side, ramps up from the land.
	local x0, x1 = 182, 304
	local walk = part(model, { Name = "Promenade", Size = Vector3.new(x1 - x0, 4, 20), CFrame = CFrame.new((x0 + x1) / 2, 2, 124), Color = rgb(112, 110, 104), Material = M.Pavement })
	Kit.floor(walk, true)
	part(model, { Name = "Parapet", Size = Vector3.new(x1 - x0, 3.6, 2.4), CFrame = CFrame.new((x0 + x1) / 2, 5.8, 134.6), Color = rgb(104, 102, 98), Material = M.Limestone })
	part(model, { Name = "SeaFace", Size = Vector3.new(x1 - x0 + 2, 22, 3), CFrame = CFrame.new((x0 + x1) / 2, -6, 136.5), Color = rgb(84, 84, 82), Material = M.Limestone })
	for _, x in { 204, 282 } do
		Kit.floor(Kit.ramp(model, Vector3.new(x, 0, 102), Vector3.new(x, 4, 114), 12, { Color = rgb(120, 118, 112) }), true)
	end
	for _, x in { 214, 272 } do
		Kit.streetLamp(model, Vector3.new(x, 4, 131), Vector3.new(x, 0, 100), "Sluice")
	end
	Kit.boundary(model, Vector3.new(x0, 0, 137), Vector3.new(x1, 0, 137), 40)
	-- The sluice gatehouse straddling the canal mouth.
	local gate = Kit.model("SluiceGatehouse", parent)
	local concrete = rgb(118, 116, 110)
	part(gate, { Name = "WestPier", Size = Vector3.new(14, 30, 30), CFrame = CFrame.new(309, 5, 121), Color = concrete, Material = M.Limestone })
	part(gate, { Name = "EastPier", Size = Vector3.new(14, 30, 30), CFrame = CFrame.new(339, 5, 121), Color = concrete, Material = M.Limestone })
	part(gate, { Name = "Span", Size = Vector3.new(44, 14, 30), CFrame = CFrame.new(324, 13, 121), Color = concrete, Material = M.Limestone })
	part(gate, { Name = "WinchHouse", Size = Vector3.new(30, 8, 18), CFrame = CFrame.new(324, 24, 121), Color = rgb(150, 146, 136), Material = M.Limestone })
	deco(gate, { Name = "WinchRoof", Size = Vector3.new(32, 0.8, 20), CFrame = CFrame.new(324, 28.4, 121), Color = rgb(64, 66, 70), Material = M.Slate })
	for _, z in { 112, 130 } do
		deco(gate, { Name = "GateLeaf", Size = Vector3.new(16, 14, 1), CFrame = CFrame.new(324, -2, z), Color = rgb(70, 56, 42), Material = M.WoodPlanks })
	end
	for i = 0, 3 do
		deco(gate, { Name = "Window", Size = Vector3.new(4, 3, 0.3), CFrame = CFrame.new(306 + i * 12, 15, 105.9), Color = if i == 1 then COLORS.Window else COLORS.Glass, Material = if i == 1 then M.Neon else M.Glass })
	end
	Kit.wallLamp(gate, CFrame.lookAt(Vector3.new(316, 10, 105.8), Vector3.new(316, 10, 60)), "Sluice", COLORS.Sodium, 34)
	Kit.wallLamp(gate, CFrame.lookAt(Vector3.new(332, 10, 105.8), Vector3.new(332, 10, 60)), "Sluice", COLORS.Sodium, 34)
	Kit.claim(CFrame.new(324, 0, 121), 46, 32)
	-- The pump house north of the apron.
	Kit.building(parent, CFrame.lookAt(Vector3.new(222, 0, -40), Vector3.new(222, 0, 0)), Vector2.new(40, 26), {
		Name = "PumpHouse",
		Color = COLORS.Brick,
		Material = M.Brick,
		Roof = "Gable",
		RoofColor = rgb(60, 60, 62),
		Floors = 2,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 0.4,
		Rng = rng,
	})
	Kit.wallLamp(parent, CFrame.lookAt(Vector3.new(210, 9, -26.8), Vector3.new(210, 9, 10)), "Sluice", COLORS.Warm, 30)
end

-- Canal walls with railings, and road bridges at `bridges` (centre Z of each).
local function canal(parent: Instance, bridges: { number })
	local model = Kit.model("Canal", parent)
	for _, x in { CANAL_X0 - 1.5, CANAL_X1 + 1.5 } do
		part(model, { Name = "CanalWall", Size = Vector3.new(3, 10, 106 + 470), CFrame = CFrame.new(x, -4.6, (-470 + 106) / 2), Color = rgb(92, 92, 90), Material = M.Limestone })
	end
	-- Railings between the bridges.
	local stops = { -470 }
	for _, z in bridges do
		table.insert(stops, z - 13)
		table.insert(stops, z + 13)
	end
	table.insert(stops, 104)
	for i = 1, #stops, 2 do
		local a, b = stops[i], stops[i + 1]
		if b - a > 4 then
			for _, x in { CANAL_X0 - 1, CANAL_X1 + 1 } do
				Kit.fence(model, Vector3.new(x, 0, a), Vector3.new(x, 0, b), 4.4, rgb(60, 66, 64))
			end
		end
	end
	for _, z in bridges do
		local deck = part(model, { Name = "Bridge", Size = Vector3.new(CANAL_X1 - CANAL_X0 + 8, 2, 26), CFrame = CFrame.new((CANAL_X0 + CANAL_X1) / 2, -1, z), Color = rgb(96, 96, 94), Material = M.Limestone })
		Kit.floor(deck)
		for _, s in { -1, 1 } do
			part(model, { Name = "Parapet", Size = Vector3.new(CANAL_X1 - CANAL_X0 + 6, 3.2, 1), CFrame = CFrame.new((CANAL_X0 + CANAL_X1) / 2, 1.6, z + s * 12.5), Color = rgb(110, 110, 106), Material = M.Limestone })
		end
	end
end

local function ferryTerminal(parent: Instance, rng: Random)
	for _, spec in { { 377, 42 }, { 446, 48 } } do
		Kit.building(parent, CFrame.lookAt(Vector3.new(spec[1], 0, 103), Vector3.new(spec[1], 0, 150)), Vector2.new(spec[2], 26), {
			Name = "Terminal",
			Color = rgb(150, 144, 132),
			Material = M.Cobblestone,
			Roof = "Flat",
			RoofColor = rgb(70, 72, 74),
			Floors = 2,
			FloorHeight = 10,
			Faces = { "Front" },
			LitChance = 0.25,
			Rng = rng,
		})
	end
	Kit.wallLamp(parent, CFrame.lookAt(Vector3.new(377, 12, 116.2), Vector3.new(377, 12, 160)), "Ferry", COLORS.Cold, 34)
	Kit.wallLamp(parent, CFrame.lookAt(Vector3.new(446, 12, 116.2), Vector3.new(446, 12, 160)), "Ferry", COLORS.Cold, 34)
	-- Kerbs between the queues for the ferry, and the tollbooths.
	for i = 0, 4 do
		deco(parent, { Name = "LaneLine", Size = Vector3.new(0.6, 0.12, 70), CFrame = CFrame.new(372 + i * 18, 0.06, 196), Color = rgb(70, 68, 64), Material = M.Slate })
	end
	for _, x in { 381, 417 } do
		Kit.building(parent, CFrame.lookAt(Vector3.new(x, 0, 150), Vector3.new(x, 0, 120)), Vector2.new(6, 6), {
			Name = "TicketBooth",
			Color = rgb(116, 88, 60),
			Material = M.WoodPlanks,
			Roof = "Flat",
			RoofColor = rgb(80, 80, 80),
			Floors = 1,
			FloorHeight = 8,
			Faces = { "Front" },
			LitChance = 1,
			Door = false,
			Rng = rng,
		})
	end
	-- The linkspan ramp down to the water and its lifting frame.
	local link = Kit.model("Linkspan", parent)
	deco(link, { Name = "Ramp", Size = Vector3.new(24, 1.4, 34), CFrame = CFrame.new(376, -3.4, 278) * CFrame.Angles(math.rad(-9), 0, 0), Color = rgb(76, 62, 48), Material = M.WoodPlanks })
	for _, x in { 362, 390 } do
		deco(link, { Name = "Tower", Size = Vector3.new(2.4, 26, 2.4), CFrame = CFrame.new(x, 11, 262), Color = rgb(96, 72, 50), Material = M.Wood })
	end
	deco(link, { Name = "Header", Size = Vector3.new(32, 2.4, 2.4), CFrame = CFrame.new(376, 24, 262), Color = rgb(96, 72, 50), Material = M.Wood })
	-- The pier south to the evac and its head.
	local pier = Kit.model("Pier", parent)
	local deck = part(pier, { Name = "PierDeck", Size = Vector3.new(16, 1.6, 92), CFrame = CFrame.new(436, -0.8, 306), Color = rgb(78, 68, 56), Material = M.WoodPlanks })
	Kit.floor(deck, true)
	local head = part(pier, { Name = "PierHead", Size = Vector3.new(58, 1.6, 50), CFrame = CFrame.new(438, -0.8, 375), Color = rgb(88, 76, 60), Material = M.WoodPlanks })
	Kit.floor(head, true)
	for z = 268, 344, 12 do
		for _, x in { 429, 443 } do
			Kit.cylinder(pier, Vector3.new(x, -8, z), 1.6, 14, { Name = "Piling", Color = rgb(56, 50, 44), Material = M.Wood, CanCollide = false, CanQuery = false })
		end
	end
	for _, x in { 411, 438, 465 } do
		for _, z in { 352, 375, 398 } do
			Kit.cylinder(pier, Vector3.new(x, -8, z), 1.8, 14, { Name = "Piling", Color = rgb(56, 50, 44), Material = M.Wood, CanCollide = false, CanQuery = false })
		end
	end
	-- Railings (visible) with invisible walls behind them at the edge of the play area.
	local edges = {
		{ V(428, 262), V(428, 350) },
		{ V(444, 262), V(444, 350) },
		{ V(428, 350), V(409, 350) },
		{ V(444, 350), V(467, 350) },
		{ V(409, 350), V(409, 400) },
		{ V(409, 400), V(467, 400) },
		{ V(467, 350), V(467, 400) },
	}
	for _, edge in edges do
		local a, b = edge[1], edge[2]
		local flat = b - a
		if a.X == 467 and b.X == 467 then
			Kit.boundary(pier, a, b, 40)
			continue
		end
		deco(pier, { Name = "Rail", Size = Vector3.new(0.4, 0.4, flat.Magnitude), CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, 3, 0), b + Vector3.new(0, 3, 0)), Color = rgb(92, 72, 52), Material = M.Wood })
		local posts = math.floor(flat.Magnitude / 8)
		for i = 0, posts do
			local p = a:Lerp(b, i / math.max(1, posts))
			deco(pier, { Name = "RailPost", Size = Vector3.new(0.3, 3, 0.3), CFrame = CFrame.new(p + Vector3.new(0, 1.5, 0)), Color = rgb(78, 60, 44), Material = M.Wood })
		end
		Kit.boundary(pier, a, b, 40)
	end
	-- The landing berth on the east side of the head stays open to the water: a fender line.
	deco(pier, { Name = "Fender", Size = Vector3.new(1.2, 2, 46), CFrame = CFrame.new(468, -1.6, 375), Color = rgb(60, 48, 36), Material = M.Wood })
	for _, spec in { { 416, 356 }, { 460, 356 }, { 416, 394 }, { 460, 394 } } do
		Kit.streetLamp(pier, Vector3.new(spec[1], 0, spec[2]), LANDING_ZONE, nil, { Height = 12 })
	end
	for _, z in { 290, 330 } do
		Kit.streetLamp(pier, Vector3.new(443, 0, z), Vector3.new(436, 0, z), nil, { Height = 12, Off = z == 290 })
	end
	-- Bollards along the head, crates and a life-ring post in the corners, a harbour office hut.
	for _, spec in { { 412, 360 }, { 412, 390 }, { 464, 356 }, { 464, 394 }, { 425, 398 }, { 451, 398 } } do
		Kit.cylinder(pier, Vector3.new(spec[1], 0.8, spec[2]), 1.4, 1.6, { Name = "Bollard", Color = rgb(36, 38, 42), Material = M.Metal })
	end
	Kit.crates(pier, Vector3.new(458, 0, 394), Random.new(31), 3)
	Kit.crates(pier, Vector3.new(416, 0, 394), Random.new(32), 2, rgb(70, 110, 140))
	local ring = Kit.model("LifeRing", pier)
	part(ring, { Name = "Post", Size = Vector3.new(0.4, 4, 0.4), CFrame = CFrame.new(411.5, 2, 374), Color = COLORS.White, Material = M.Wood })
	deco(ring, { Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 2.4, 2.4), CFrame = CFrame.new(411.9, 2.6, 374) * CFrame.Angles(0, 0, 0), Color = rgb(170, 92, 52), Material = M.Fabric })
	Kit.building(pier, CFrame.lookAt(Vector3.new(459, 0, 359), Vector3.new(438, 0, 375)), Vector2.new(7, 6), {
		Name = "HarbourHut",
		Color = rgb(180, 180, 172),
		Material = M.WoodPlanks,
		Roof = "Shed",
		RoofColor = rgb(70, 70, 70),
		Floors = 1,
		FloorHeight = 8,
		Faces = { "Front" },
		LitChance = 1,
		Rng = Random.new(33),
	})
	-- The berth marked out in pale chalk-painted boards.
	for _, spec in { { 0, -15, 30, 1 }, { 0, 15, 30, 1 }, { -15, 0, 1, 30 }, { 15, 0, 1, 30 } } do
		deco(pier, { Name = "Marking", Size = Vector3.new(spec[3], 0.06, spec[4]), CFrame = CFrame.new(LANDING_ZONE + Vector3.new(spec[1], 0.03, spec[2])), Color = rgb(170, 160, 136), Material = M.WoodPlanks })
	end
end

local function insertionPoint(parent: Instance, rng: Random)
	local model = Kit.model("Roadblock", parent)
	local y = landHeight(INSERTION.X, INSERTION.Z)
	Kit.truck(model, CFrame.lookAt(Vector3.new(-490, y, -352), Vector3.new(-470, y, -330)) * CFrame.Angles(0, math.rad(20), 0), COLORS.Olive, true)
	for i, spec in { { -452, -352, 40 }, { -444, -344, 40 }, { -500, -312, 40 } } do
		local yy = landHeight(spec[1], spec[2])
		Kit.jersey(model, CFrame.new(spec[1], yy, spec[2]) * CFrame.Angles(0, math.rad(spec[3] + i * 8), 0))
	end
	Kit.sandbags(model, CFrame.new(-486, y, -300) * CFrame.Angles(0, math.rad(45), 0), 10)
	Kit.car(model, CFrame.new(-430, landHeight(-430, -300), -300) * CFrame.Angles(0, math.rad(70), 0), rgb(90, 30, 30), true)
	Kit.crates(model, Vector3.new(-476, y, -316), rng, 3, COLORS.Olive)
	Kit.streetLamp(model, Vector3.new(-458, y, -346), Vector3.new(-470, y, -330), nil)
end

---------------------------------------------------------------------------------------------------
-- Site dressing: cover and props inside each circle (the centre stays clear for the beacon).

local function dressSites(parent: Instance, rng: Random)
	local folder = Kit.folder("Sites", parent)
	-- Customs square: a statue, a burnt cart, barricades, lantern posts on the corners.
	local cu = Vector3.new(-300, 6, -190)
	part(folder, { Name = "Plinth", Size = Vector3.new(8, 5, 8), CFrame = CFrame.new(cu + Vector3.new(0, 2.5, 34)), Color = rgb(118, 116, 112), Material = M.Granite })
	part(folder, { Name = "Statue", Size = Vector3.new(2.6, 7, 2.2), CFrame = CFrame.new(cu + Vector3.new(0, 8.5, 34)), Color = rgb(70, 82, 70), Material = M.Metal })
	Kit.car(folder, CFrame.new(cu + Vector3.new(-30, 0, -14)) * CFrame.Angles(0, math.rad(64), 0), rgb(60, 60, 64), true)
	Kit.car(folder, CFrame.new(cu + Vector3.new(26, 0, 22)) * CFrame.Angles(0, math.rad(-20), 0), rgb(130, 120, 96))
	Kit.sandbags(folder, CFrame.new(cu + Vector3.new(-18, 0, 22)) * CFrame.Angles(0, math.rad(15), 0), 10)
	Kit.sandbags(folder, CFrame.new(cu + Vector3.new(22, 0, -22)) * CFrame.Angles(0, math.rad(-35), 0), 8)
	Kit.jersey(folder, CFrame.new(cu + Vector3.new(36, 0, -6)) * CFrame.Angles(0, math.rad(80), 0))
	Kit.jersey(folder, CFrame.new(cu + Vector3.new(-40, 0, 10)) * CFrame.Angles(0, math.rad(100), 0))
	Kit.crates(folder, cu + Vector3.new(14, 0, -36), rng, 3)
	for _, offset in { V(-46, -30), V(46, -30), V(-46, 34), V(46, 34) } do
		Kit.streetLamp(folder, cu + offset, cu, "Customs")
	end
	-- Salthouse yard: pallets, fish crates, a handcart, a wagon.
	local ca = Vector3.new(-380, 0, 40)
	for i, offset in { V(-34, -20), V(-30, 4), V(28, 30), V(36, -16), V(-12, 36), V(10, -40) } do
		Kit.pallet(folder, CFrame.new(ca + offset) * CFrame.Angles(0, math.rad(i * 23), 0), if i % 2 == 0 then "Boxes" else "Sacks")
	end
	Kit.crates(folder, ca + Vector3.new(-22, 0, 28), rng, 4)
	Kit.crates(folder, ca + Vector3.new(30, 0, 8), rng, 3)
	Kit.truck(folder, CFrame.new(ca + Vector3.new(-6, 0, -30)) * CFrame.Angles(0, math.rad(95), 0), rgb(150, 150, 146))
	Kit.drums(folder, ca + Vector3.new(42, 0, -34), rng, 4)
	Kit.sandbags(folder, CFrame.new(ca + Vector3.new(16, 0, 44)) * CFrame.Angles(0, math.rad(5), 0), 10)
	Kit.forklift(folder, CFrame.new(ca + Vector3.new(-24, 0, -6)) * CFrame.Angles(0, math.rad(200), 0), true)
	stack(folder, ca + Vector3.new(24, 0, -30), math.rad(80), 17.5, 1, rng)
	for i, offset in { V(8, 26), V(-40, -36), V(40, 18) } do
		local cf = CFrame.new(ca + offset) * CFrame.Angles(0, math.rad(i * 31), 0)
		Kit.pallet(folder, cf, "Boxes")
		Kit.pallet(folder, cf * CFrame.new(0, 4.1, 0) * CFrame.Angles(0, 0.2, 0), "Boxes")
	end
	Kit.lightTower(folder, ca + Vector3.new(44, 0, 44), ca, "Cannery", COLORS.Cold)
	Kit.streetLamp(folder, ca + Vector3.new(50, 0, -10), ca, "Cannery")
	-- Market: fish boxes and ice crates round the hall, a covered wagon.
	local ma = Vector3.new(-170, 0, 132)
	Kit.truck(folder, CFrame.new(ma + Vector3.new(-34, 0, -26)) * CFrame.Angles(0, math.rad(30), 0), rgb(180, 180, 176))
	Kit.crates(folder, ma + Vector3.new(30, 0, -30), rng, 4, rgb(70, 110, 140))
	Kit.crates(folder, ma + Vector3.new(-40, 0, 6), rng, 3, rgb(70, 110, 140))
	Kit.pallet(folder, CFrame.new(ma + Vector3.new(16, 0, -40)), "Boxes")
	Kit.jersey(folder, CFrame.new(ma + Vector3.new(44, 0, 0)) * CFrame.Angles(0, math.rad(90), 0))
	for _, offset in { V(-50, -20), V(44, -34) } do
		Kit.streetLamp(folder, ma + offset, ma, "Market")
	end
	-- Crane yard: casks and barricades.
	local cr = Vector3.new(50, 0, 108)
	Kit.drums(folder, cr + Vector3.new(-30, 0, 14), rng, 5)
	Kit.jersey(folder, CFrame.new(cr + Vector3.new(14, 0, -34)) * CFrame.Angles(0, math.rad(10), 0))
	Kit.jersey(folder, CFrame.new(cr + Vector3.new(-12, 0, 40)) * CFrame.Angles(0, math.rad(-15), 0))
	Kit.sandbags(folder, CFrame.new(cr + Vector3.new(34, 0, 20)) * CFrame.Angles(0, math.rad(80), 0), 10)
	Kit.car(folder, CFrame.new(cr + Vector3.new(-36, 0, -24)) * CFrame.Angles(0, math.rad(20), 0), rgb(40, 60, 90))
	-- Sluice apron: flood defences.
	local sl = Vector3.new(245, 0, 40)
	for i, offset in { V(-30, 28), V(-8, 36), V(24, 30), V(34, -18), V(-36, -22) } do
		Kit.sandbags(folder, CFrame.new(sl + offset) * CFrame.Angles(0, math.rad(i * 37), 0), 10)
	end
	Kit.pallet(folder, CFrame.new(sl + Vector3.new(10, 0, -36)), "Sacks")
	Kit.pallet(folder, CFrame.new(sl + Vector3.new(16, 0, -32)) * CFrame.Angles(0, 0.3, 0), "Sacks")
	Kit.truck(folder, CFrame.new(sl + Vector3.new(-28, 0, 4)) * CFrame.Angles(0, math.rad(-70), 0), rgb(160, 120, 40))
	local pump = Kit.model("PumpTrailer", folder)
	part(pump, { Name = "Pump", Size = Vector3.new(5, 4, 8), CFrame = CFrame.new(sl + Vector3.new(30, 2.4, 6)), Color = rgb(92, 70, 48), Material = M.WoodPlanks })
	Kit.beam(pump, sl + Vector3.new(30, 2, 10), sl + Vector3.new(64, 0.5, 30), 1.1, rgb(70, 54, 40), M.Leather)
	Kit.lightTower(folder, sl + Vector3.new(-42, 0, 36), sl, "Sluice", COLORS.Cold)
	Kit.streetLamp(folder, sl + Vector3.new(40, 0, -40), sl, "Sluice")
	-- Ferry forecourt: abandoned carts in the queues, a shelter, barricades.
	local fe = Vector3.new(410, 0, 178)
	for i, spec in { { -38, 14, 0 }, { -20, 34, 4 }, { 20, 20, -6 }, { 38, -6, 8 }, { -2, -34, 90 } } do
		Kit.car(folder, CFrame.new(fe + Vector3.new(spec[1], 0, spec[2])) * CFrame.Angles(0, math.rad(spec[3]), 0), ({ rgb(120, 30, 30), rgb(40, 50, 70), rgb(160, 160, 150), rgb(60, 70, 50), rgb(90, 80, 70) })[i], i == 3)
	end
	local shelter = Kit.model("Shelter", folder)
	part(shelter, { Name = "Back", Size = Vector3.new(16, 8, 0.6), CFrame = CFrame.new(fe + Vector3.new(30, 4, 46)), Color = rgb(104, 80, 56), Material = M.WoodPlanks })
	deco(shelter, { Name = "Roof", Size = Vector3.new(17, 0.5, 5), CFrame = CFrame.new(fe + Vector3.new(30, 8.2, 44)), Color = rgb(70, 56, 44), Material = M.RoofShingles })
	Kit.jersey(folder, CFrame.new(fe + Vector3.new(-44, 0, -30)) * CFrame.Angles(0, math.rad(40), 0))
	Kit.sandbags(folder, CFrame.new(fe + Vector3.new(0, 0, 44)), 12)
	for _, offset in { V(-48, -26), V(48, -26), V(-48, 40), V(48, 40) } do
		Kit.streetLamp(folder, fe + offset, fe, "Ferry")
	end
end

-- Lantern posts along the routes between sites, a few of them dark.
local function routeLamps(parent: Instance, rng: Random)
	local folder = Kit.folder("RouteLamps", parent)
	for _, street in STREETS do
		local points = street.Points
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local length = flat.Magnitude
			local dir = flat.Unit
			local side = Vector3.new(-dir.Z, 0, dir.X)
			local along = 30
			local n = 0
			while along < length - 10 do
				local p = a + dir * along + side * (street.Width / 2 + 1.5) * (if n % 2 == 0 then 1 else -1)
				n += 1
				along += rng:NextNumber(70, 100)
				if siteAt(p.X, p.Z, 10) or p.X < BOUNDS.Min.X + 10 or p.X > BOUNDS.Max.X - 10 or p.Z < BOUNDS.Min.Z + 10 then
					continue
				end
				local y = Kit.heightAt(p.X, p.Z)
				local base = Vector3.new(p.X, y, p.Z)
				if Kit.isClear(CFrame.new(base + Vector3.new(0, 8, 0)), Vector3.new(1.6, 14, 1.6)) then
					Kit.streetLamp(folder, base, base - side * (if n % 2 == 1 then 1 else -1) * 6, nil, { Off = rng:NextNumber() < 0.45 })
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------

function LowTide.build(): Kit.Map
	local rng = Random.new(5150)
	local root = Kit.folder("Map", workspace)
	Kit.begin(root, height)
	local port = Kit.folder("Port", root)
	local town = Kit.folder("Town", root)
	local edges = Kit.folder("Edges", root)

	-- Streets and open areas first, so the terrain and the town fill know where they are.
	for _, street in STREETS do
		Kit.road(street.Points, street.Width)
	end
	for _, site in SITES do
		Kit.keepClear(V(site.X, site.Z), site.Radius + 6)
	end
	Kit.keepClear(INSERTION, 40)
	Kit.keepClear(V(-472, -240), 26) -- the west lane's end
	Kit.setBlocked(function(x: number, z: number): boolean
		if isSea(x, z) or coastZ(x) - z < 26 then
			return true
		end
		if x > CANAL_X0 - 14 and x < CANAL_X1 + 14 then
			return true
		end
		return x < BOUNDS.Min.X - 40 or x > BOUNDS.Max.X + 40 or z < BOUNDS.Min.Z - 60
	end)

	-- Rain-darkened ground: wet cobbles and stone flags; wiry grass on the hills.
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(M.Asphalt, rgb(36, 38, 42))
	terrain:SetMaterialColor(M.Pavement, rgb(86, 82, 76))
	terrain:SetMaterialColor(M.Concrete, rgb(88, 88, 85))
	terrain:SetMaterialColor(M.Cobblestone, rgb(84, 78, 72))
	terrain:SetMaterialColor(M.Ground, rgb(58, 52, 44))
	terrain:SetMaterialColor(M.Grass, rgb(56, 66, 46))
	terrain:SetMaterialColor(M.Mud, rgb(42, 38, 32))
	terrain:SetMaterialColor(M.Rock, rgb(72, 72, 70))
	-- No grass blades: Terrain.Decoration and GrassLength can only be set by plugins and Open Cloud, not by
	-- game scripts (a live server refuses the write and the whole build stops).
	-- No terrain water here (the harbour is the tide plane below), but keep any the same murky green-grey.
	terrain.WaterColor = rgb(26, 40, 42)
	terrain.WaterTransparency = 0.15
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.12
	terrain.WaterWaveSpeed = 8
	Kit.terrain({
		MinX = -768,
		MinZ = -640,
		MaxX = 768,
		MaxZ = 640,
		Bottom = -36,
		height = height,
		material = material,
		Deep = M.Rock,
	})

	-- The harbour water: one plane the tide lifts. Murky green-grey sea water: nearly opaque, with the
	-- glass's reflections of the sky and the lamps.
	local water = part(root, {
		Name = "Water",
		Size = Vector3.new(1536, 1, 1280),
		CFrame = CFrame.new(0, WATER_LOW - 0.5, 0),
		Color = rgb(18, 30, 32),
		Material = M.Glass,
		Transparency = 0.08,
		Reflectance = 0.3,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	water:SetAttribute("LowY", WATER_LOW)
	water:SetAttribute("HighY", WATER_HIGH)

	-- Coast: quay walls, the step at the market corner, the canal mouth and the headland.
	quayWall(edges, V(-620, 128), V(-252, 128), V(0, 1), true)
	quayWall(edges, V(-252, 128), V(-252, 212), V(-1, 0), true)
	quayWall(edges, V(-252, 212), V(180, 212), V(0, 1), true)
	quayWall(edges, V(180, 212), V(180, 137), V(1, 0), false)
	quayWall(edges, V(CANAL_X1, 140), V(CANAL_X1, 264), V(-1, 0), false)
	quayWall(edges, V(CANAL_X1, 264), V(428, 264), V(0, 1), true)
	quayWall(edges, V(444, 264), V(620, 264), V(0, 1), true)
	-- The outer edge of the play area.
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), 140)
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Min.X, 0, 130), 140)
	Kit.boundary(edges, Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, 266), 140)

	local probes = { INSERTION, LANDING_ZONE }
	for _, site in SITES do
		table.insert(probes, V(site.X, site.Z))
	end
	Kit.waitForTerrain(probes)

	customsHouse(town, rng)
	cannery(port, rng)
	fishMarket(port, rng)
	craneYard(port, rng)
	seaWall(port, rng)
	canal(port, { -70, 66, -330 })
	ferryTerminal(port, rng)
	insertionPoint(town, rng)

	-- The town: terraced rows along the streets, then back lots.
	local oldTown = { COLORS.Plaster, rgb(150, 136, 116), rgb(118, 104, 92), rgb(132, 128, 120), COLORS.Brick }
	local harbour = { COLORS.Brick, rgb(96, 100, 104), rgb(120, 112, 100), COLORS.Plaster, rgb(84, 76, 70) }
	for index, street in STREETS do
		local first = street.Points[1]
		local isOld = landHeight(first.X, first.Z) > 3
		Kit.rowsAlong(town, street.Points, rng, {
			Setback = street.Width / 2 + 3,
			Colors = if isOld then oldTown else harbour,
			Floors = if isOld then { 2, 3 } else { 2, 4 },
			LitChance = 0.07,
			LaneEvery = 3 + index % 3,
			Faces = { "Front" },
		})
	end
	Kit.fillLots(town, Vector2.new(-540, -470), Vector2.new(540, 120), rng, {
		Step = 36,
		Size = { 18, 30 },
		Floors = { 1, 3 },
		Gap = 6,
		Chance = 0.8,
		Colors = harbour,
	})

	dressSites(root, rng)
	routeLamps(root, rng)

	-- Puddles on the paving.
	for _ = 1, 70 do
		local x, z = rng:NextNumber(-520, 520), rng:NextNumber(-440, 250)
		if isSea(x, z) or isCanal(x, z) then
			continue
		end
		local y = Kit.groundAt(x, z, 40)
		if y and math.abs(y - height(x, z)) < 0.6 then
			local w = rng:NextNumber(4, 11)
			deco(root, {
				Name = "Puddle",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.05, w, w * rng:NextNumber(0.5, 0.9)),
				CFrame = CFrame.new(x, y + 0.04, z) * CFrame.Angles(0, rng:NextNumber(0, 3), math.rad(90)),
				Color = rgb(16, 20, 24),
				Material = M.Glass,
				Reflectance = 0.4,
				Transparency = 0.25,
				CastShadow = false,
			})
		end
	end

	-- Weather: rain over the whole map, heavier over the sites.
	local areas: { StageLighting.WeatherArea } = {}
	for gx = -1.5, 1.5 do
		for gz = -1, 1 do
			table.insert(areas, { Center = Vector3.new(gx * 280, 0, gz * 300 - 20), Half = 140, Density = 0.2 })
		end
	end
	for _, site in SITES do
		table.insert(areas, { Center = Vector3.new(site.X, 0, site.Z), Half = 80, Density = 1.3 })
	end
	table.insert(areas, { Center = LANDING_ZONE, Half = 50, Density = 1.3 })
	StageLighting.weather(root, "Rain", areas, 60)

	-- Sites, spawns and everything else the run needs.
	local sites: { Kit.Site } = {}
	local avoid = {}
	for _, site in SITES do
		table.insert(avoid, { Center = V(site.X, site.Z), Radius = site.Radius + 14 })
	end
	table.insert(avoid, { Center = INSERTION, Radius = 30 })
	for act, spec in SITES do
		local y = Kit.groundAt(spec.X, spec.Z) or height(spec.X, spec.Z)
		local beacon = Vector3.new(spec.X, y, spec.Z)
		local others = {}
		for _, zone in avoid do
			if (zone.Center - V(spec.X, spec.Z)).Magnitude > 1 then
				table.insert(others, zone)
			end
		end
		local site: Kit.Site = {
			Id = spec.Id,
			Name = spec.Name,
			Act = act,
			Beacon = CFrame.new(beacon),
			Radius = spec.Radius,
			Spawns = Kit.siteSpawns(beacon, spec.Radius, {
				Avoid = others,
				Bounds = BOUNDS,
				accept = function(p: Vector3): boolean
					return not isSea(p.X, p.Z) and p.Y > -1
				end,
			}),
		}
		if act == 6 then
			site.Pustules = Kit.pustules(beacon, spec.Radius)
		end
		table.insert(sites, site)
	end

	local insertionY = Kit.groundAt(INSERTION.X, INSERTION.Z) or landHeight(INSERTION.X, INSERTION.Z)
	local insertion = Vector3.new(INSERTION.X, insertionY, INSERTION.Z)
	local towardFirst = (sites[1].Beacon.Position - insertion) * Vector3.new(1, 0, 1)
	local playerSpawns = {}
	local side = Vector3.new(-towardFirst.Unit.Z, 0, towardFirst.Unit.X)
	for i = 0, 5 do
		local p = insertion + side * ((i % 3) - 1) * 6 + towardFirst.Unit * (math.floor(i / 3) * 6 - 3)
		local y = Kit.groundAt(p.X, p.Z) or insertionY
		local at = Vector3.new(p.X, y, p.Z)
		table.insert(playerSpawns, CFrame.lookAt(at, at + towardFirst))
	end

	local supply = {}
	for _, spot in { V(-236, 150), V(18, 150), V(368, 34), V(-104, 70) } do
		local cf = Kit.supplySpot(spot.X, spot.Z)
		if cf then
			table.insert(supply, cf)
		end
	end

	local notes = {}
	local noteSpecs = {
		{ "LT01", "Customs", Vector3.new(-322, 6, -236), 0.3, "Table" },
		{ "LT02", "Customs", Vector3.new(-262, 6, -156), 1.2, "Crate" },
		{ "LT03", "Cannery", Vector3.new(-402, 0, -8), 0.1, "Table" },
		{ "LT04", "Cannery", Vector3.new(-350, 0, 104), 2.0, "Crate" },
		{ "LT05", "Market", Vector3.new(-148, 0, 164), 0.0, "Table" },
		{ "LT06", "Cranes", Vector3.new(26, 0, 94), 1.0, "Crate" },
		{ "LT07", "Cranes", Vector3.new(80, 0, 138), 0.6, "Table" },
		{ "LT08", "Sluice", Vector3.new(266, 0, 72), 2.4, "Drum" },
		{ "LT09", "Sluice", Vector3.new(236, 0, -16), 0.2, "Table" },
		{ "LT10", "Ferry", Vector3.new(396, 0, 140), 1.4, "Table" },
	}
	local noteFolder = Kit.folder("NoteSpots", root)
	for _, spec in noteSpecs do
		table.insert(notes, { Id = spec[1], Site = spec[2], CFrame = Kit.noteSpot(noteFolder, spec[3], spec[4], spec[5]) })
	end

	local radioAt = Vector3.new(418, 0, 358)
	local radio = CFrame.lookAt(radioAt, LANDING_ZONE)
	Kit.sandbags(root, CFrame.lookAt(radioAt + Vector3.new(-3, 0, -4), LANDING_ZONE), 6, 2)
	local boatY = WATER_LOW
	local evac: Kit.Evac = {
		Radio = radio,
		LandingZone = LANDING_ZONE,
		Radius = 18,
		Vehicle = "Boat",
		Approach = {
			CFrame.lookAt(Vector3.new(700, boatY, 640), Vector3.new(600, boatY, 540)),
			CFrame.lookAt(Vector3.new(600, boatY, 540), Vector3.new(520, boatY, 450)),
			CFrame.lookAt(Vector3.new(520, boatY, 450), Vector3.new(480, boatY, 410)),
			CFrame.lookAt(Vector3.new(480, boatY, 410), Vector3.new(476, boatY, 370)),
			CFrame.lookAt(Vector3.new(476, boatY, 380), Vector3.new(476, boatY, 340)),
		},
	}

	local siteZones = {}
	for _, site in SITES do
		table.insert(siteZones, { Center = V(site.X, site.Z), Radius = site.Radius })
	end
	local roam = Kit.roamSpawns(BOUNDS, siteZones, 100, function(p: Vector3): boolean
		return not isSea(p.X, p.Z) and p.Y > -1 and p.Y < 20
	end)

	local routes = {
		{ insertion, Vector3.new(-400, 6, -262), Vector3.new(-345, 6, -215), sites[1].Beacon.Position },
		{ sites[1].Beacon.Position, Vector3.new(-300, 6, -140), Vector3.new(-318, 2, -75), Vector3.new(-352, 0, -15), sites[2].Beacon.Position },
		{ sites[2].Beacon.Position, Vector3.new(-330, 0, 62), Vector3.new(-262, 0, 86), Vector3.new(-222, 0, 112), sites[3].Beacon.Position },
		{ sites[3].Beacon.Position, Vector3.new(-118, 0, 118), Vector3.new(-50, 0, 108), sites[4].Beacon.Position },
		{ sites[4].Beacon.Position, Vector3.new(104, 0, 98), Vector3.new(150, 0, 74), sites[5].Beacon.Position },
		{ sites[5].Beacon.Position, Vector3.new(296, 0, 66), Vector3.new(350, 0, 66), Vector3.new(368, 0, 124), sites[6].Beacon.Position },
		{ sites[6].Beacon.Position, Vector3.new(436, 0, 250), Vector3.new(436, 0, 340), LANDING_ZONE },
	}

	-- Rune stones and banners round every wardfire (docs/FANTASY.md), clear of what the samplers placed.
	Kit.dressSites(root, sites, supply, playerSpawns, notes, evac)

	Kit.cleanup()
	return {
		Folder = root,
		CampaignId = LowTide.Id,
		DisplayName = LowTide.DisplayName,
		PlayerSpawns = playerSpawns,
		Sites = sites,
		SupplySites = supply,
		Evac = evac,
		Notes = notes,
		RoamSpawns = roam,
		Bounds = BOUNDS,
		Water = { Part = water, LowY = WATER_LOW, HighY = WATER_HIGH },
		Lighting = LowTide.Lighting,
		Insertion = insertion,
		Routes = routes,
	}
end

return LowTide
