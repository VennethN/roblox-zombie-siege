-- Cold Iron: Stellhorn Pass, a snowbound mountain road at night. The road climbs from the valley in
-- the south-west, over a frozen gorge and up to the ridge in the east. The six sites along it:
--   I    Plough Barns      (-320,  0,  240)  the road barns: plough barn, salt barn, the oil cisterns
--   II   Hillside Chapel   (-370, 22,   20)  a stone chapel and its churchyard on a terrace
--   III  Gorge Bridge      (-180, 34, -110)  the west bridgehead: an abandoned toll house; the timber
--                                            truss bridge crosses the frozen gorge to the east
--   IV   Signal Tower      (  90, 48, -170)  the plateau under the timber signal tower and Falk's hut
--   V    The Hospice       ( 265, 58,  -30)  the forecourt of the old pass hospice, a frozen fountain
--   VI   Avalanche Gallery ( 235, 74,  195)  the yard at the north portal of the snow shed on the ridge
-- The squad inserts on the valley road at (-440, 0, 400); the Kiln's airship lands on the landing field on
-- the ridge at (352, 80, 268).
local Kit = require(script.Parent.Kit)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local COLORS = Kit.COLORS
local part, deco = Kit.part, Kit.deco
local rgb = Kit.rgb
local smooth = Kit.smooth
local M = Enum.Material

local ColdIron = {
	Id = "ColdIron",
	DisplayName = "Cold Iron",
	Description = "A frozen pass of iron mines and a mountain chapel: over the gorge and up to the ridge.",
	Lighting = { Start = StageLighting.Presets.ColdIronDusk, End = StageLighting.Presets.ColdIronNight },
}

local BOUNDS = { Min = Vector3.new(-560, -40, -420), Max = Vector3.new(470, 260, 500) }
local SITES = {
	{ Id = "Depot", Name = "Plough Barns", X = -320, Y = 0, Z = 240, Radius = 55 },
	{ Id = "Chapel", Name = "Hillside Chapel", X = -370, Y = 22, Z = 20, Radius = 52 },
	{ Id = "Bridge", Name = "Gorge Bridge", X = -180, Y = 34, Z = -110, Radius = 52 },
	{ Id = "Mast", Name = "Signal Tower", X = 90, Y = 48, Z = -170, Radius = 54 },
	{ Id = "Sanatorium", Name = "The Hospice", X = 265, Y = 58, Z = -30, Radius = 55 },
	{ Id = "Gallery", Name = "Avalanche Gallery", X = 235, Y = 74, Z = 195, Radius = 55 },
}
local INSERTION = Vector3.new(-440, 0, 400)
local LANDING_ZONE = Vector3.new(352, 80, 268)

-- The road through the pass, with its height at each point.
local ROAD = {
	Vector3.new(-490, 0, 520),
	Vector3.new(-440, 0, 400),
	Vector3.new(-400, 0, 320),
	Vector3.new(-320, 0, 240),
	Vector3.new(-305, 2, 170),
	Vector3.new(-340, 14, 92),
	Vector3.new(-370, 22, 20),
	Vector3.new(-325, 27, -45),
	Vector3.new(-250, 32, -92),
	Vector3.new(-180, 34, -110),
	Vector3.new(-150, 34, -110),
	Vector3.new(-8, 34, -110),
	Vector3.new(30, 39, -132),
	Vector3.new(62, 44, -156),
	Vector3.new(90, 48, -170),
	Vector3.new(160, 52, -130),
	Vector3.new(222, 56, -80),
	Vector3.new(265, 58, -30),
	Vector3.new(276, 62, 36),
	Vector3.new(262, 68, 100),
	Vector3.new(244, 72, 150),
	Vector3.new(235, 74, 195),
	Vector3.new(300, 78, 232),
	Vector3.new(352, 80, 268),
}
-- Side tracks off each site: forest trails the infected come down.
local TRAILS = {
	{ Vector3.new(-320, 0, 240), Vector3.new(-430, 3, 206), Vector3.new(-480, 6, 170) },
	{ Vector3.new(-320, 0, 240), Vector3.new(-222, 3, 262), Vector3.new(-176, 8, 306) },
	{ Vector3.new(-370, 22, 20), Vector3.new(-466, 25, 40), Vector3.new(-510, 28, 70) },
	{ Vector3.new(-370, 22, 20), Vector3.new(-392, 26, -88), Vector3.new(-424, 30, -150) },
	{ Vector3.new(-180, 34, -110), Vector3.new(-202, 36, -200), Vector3.new(-184, 40, -262) },
	{ Vector3.new(-180, 34, -110), Vector3.new(-246, 34, -20), Vector3.new(-260, 34, 30) },
	{ Vector3.new(90, 48, -170), Vector3.new(112, 52, -272), Vector3.new(140, 54, -330) },
	{ Vector3.new(90, 48, -170), Vector3.new(190, 54, -212), Vector3.new(240, 56, -250) },
	{ Vector3.new(90, 48, -170), Vector3.new(70, 46, -70), Vector3.new(80, 46, -20) },
	{ Vector3.new(265, 58, -30), Vector3.new(352, 60, -54), Vector3.new(392, 62, -120) },
	{ Vector3.new(265, 58, -30), Vector3.new(178, 56, 6), Vector3.new(130, 54, 40) },
	{ Vector3.new(235, 74, 195), Vector3.new(150, 74, 222), Vector3.new(108, 76, 262) },
	{ Vector3.new(235, 74, 195), Vector3.new(326, 76, 158), Vector3.new(372, 78, 120) },
}
-- A trail down the gorge's west wall to the frozen river.
local GORGE_TRAIL = { Vector3.new(-170, 34, -160), Vector3.new(-136, 26, -196), Vector3.new(-112, 10, -236), Vector3.new(-96, -6, -268), Vector3.new(-84, -20, -300) }
local GORGE_FLOOR = -20

local function gorgeX(z: number): number
	return -66 + 14 * math.sin(z / 90)
end

---------------------------------------------------------------------------------------------------
-- Ground

local trendPoints = {}
for _, p in ROAD do
	table.insert(trendPoints, p)
end
for _, site in SITES do
	table.insert(trendPoints, Vector3.new(site.X, site.Y, site.Z))
end
for _, trail in TRAILS do
	table.insert(trendPoints, trail[#trail])
end
local trend = Kit.trend(trendPoints, 40)

local flatFeatures: { Kit.Feature } = {}
local nearFeatures: { Kit.Feature } = {}
for _, site in SITES do
	table.insert(flatFeatures, { Kind = "Disc", Center = Vector3.new(site.X, site.Y, site.Z), Radius = site.Radius + 16, Shoulder = 28 })
	table.insert(nearFeatures, { Kind = "Disc", Center = Vector3.new(site.X, site.Y, site.Z), Radius = site.Radius + 16, Shoulder = 170 })
end
table.insert(flatFeatures, { Kind = "Path", Points = ROAD, Width = 22, Shoulder = 22 })
table.insert(nearFeatures, { Kind = "Path", Points = ROAD, Width = 22, Shoulder = 120 })
for _, trail in TRAILS do
	table.insert(flatFeatures, { Kind = "Path", Points = trail, Width = 12, Shoulder = 16 })
	table.insert(nearFeatures, { Kind = "Path", Points = trail, Width = 12, Shoulder = 70 })
end
table.insert(flatFeatures, { Kind = "Disc", Center = INSERTION, Radius = 30, Shoulder = 24 })
-- Level ground under the landmarks that stand outside the sites' discs.
for _, pad in {
	{ Min = Vector2.new(-418, 182), Max = Vector2.new(-378, 296), Height = 0 }, -- plough garage
	{ Min = Vector2.new(-256, 288), Max = Vector2.new(-208, 336), Height = 0 }, -- salt barn
	{ Min = Vector2.new(-446, -62), Max = Vector2.new(-402, -2), Height = 22 }, -- chapel
	{ Min = Vector2.new(36, -272), Max = Vector2.new(152, -198), Height = 48 }, -- mast compound
	{ Min = Vector2.new(186, -132), Max = Vector2.new(344, -64), Height = 58 }, -- sanatorium
} do
	table.insert(flatFeatures, { Kind = "Box", Min = pad.Min, Max = pad.Max, Height = pad.Height, Shoulder = 18 })
end
table.insert(flatFeatures, { Kind = "Disc", Center = LANDING_ZONE, Radius = 34, Shoulder = 24 })
local flatShaper = Kit.shaper(flatFeatures)
local nearShaper = Kit.shaper(nearFeatures)
local gorgeTrail = Kit.shaper({ { Kind = "Path", Points = GORGE_TRAIL, Width = 12, Shoulder = 10 } })

local function height(x: number, z: number): number
	local base = trend(x, z)
	local _, near = nearShaper(x, z)
	local amplitude = 8 + 170 * (1 - near) ^ 1.4
	local hills = base + amplitude * Kit.ridged(x, z, 280, 3.1) + 3 * math.noise(x / 37, z / 37, 9.2)
	local target, weight = flatShaper(x, z)
	local h = hills + (target - hills) * weight
	-- The gorge: a flat frozen floor and steep walls, cut through everything.
	local d = math.abs(x - gorgeX(z))
	if d < 60 then
		local g = GORGE_FLOOR + 74 * smooth((d - 14) / 46) ^ 0.9
		if g < h then
			h = g
		end
	end
	local tt, tw = gorgeTrail(x, z)
	if tw > 0 then
		h += (tt - h) * tw
	end
	return h
end

local function onRoad(x: number, z: number, margin: number): boolean
	for i = 1, #ROAD - 1 do
		if Kit.segmentDistance(x, z, ROAD[i], ROAD[i + 1]) < 11 + margin then
			return true
		end
	end
	return false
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

local function material(x: number, z: number, h: number, slope: number): Enum.Material
	if h < GORGE_FLOOR + 2 then
		return M.Ice
	end
	if slope > 1.05 then
		return if math.noise(x / 40, z / 40, 1.1) > 0 then M.Slate else M.Rock
	end
	if slope > 0.8 and math.noise(x / 46, z / 46, 6.6) > -0.15 then
		return M.Rock
	end
	if h > 170 then
		return M.Glacier
	end
	local site = siteAt(x, z, 4)
	if site then
		if site.Id == "Depot" or site.Id == "Gallery" or site.Id == "Bridge" then
			return if onRoad(x, z, 2) or math.noise(x / 40, z / 40, 3.3) > 0.3 then M.Cobblestone else M.Snow
		elseif site.Id == "Sanatorium" then
			return if math.noise(x / 36, z / 36, 5.1) > 0.25 then M.Pavement else M.Snow
		end
		return M.Snow
	end
	if onRoad(x, z, 0) then
		return if math.noise(x / 30, z / 30, 2.7) > -0.35 then M.Cobblestone else M.Snow
	end
	return M.Snow
end

---------------------------------------------------------------------------------------------------
-- Landmarks

local STONE = rgb(120, 116, 110)

local function plough(parent: Instance, cf: CFrame, rng: Random)
	local truck = Kit.truck(parent, cf, rgb(196, 120, 34), false)
	Kit.wedge(truck, { Name = "Blade", Size = Vector3.new(11, 4, 3), CFrame = cf * CFrame.new(0, 2.2, -13.2) * CFrame.Angles(0, math.rad(180), 0), Color = rgb(92, 70, 48), Material = M.WoodPlanks })
	return truck
end

local function depot(parent: Instance, rng: Random)
	local site = SITES[1]
	local y = site.Y
	-- The plough barn on the west side, its bays facing the yard.
	local garage = Kit.building(parent, CFrame.lookAt(Vector3.new(-398, y, 238), Vector3.new(-300, y, 238)), Vector2.new(104, 30), {
		Name = "PloughGarage",
		Color = rgb(110, 84, 60),
		Material = M.WoodPlanks,
		Roof = "Gable",
		RoofColor = rgb(70, 62, 56),
		RoofMaterial = M.RoofShingles,
		Floors = 1,
		FloorHeight = 16,
		Faces = {},
		Rng = rng,
	})
	for i = 0, 3 do
		local z = 200 + i * 26
		local open = i == 1 or i == 2
		deco(garage, { Name = if open then "OpenBay" else "BayDoor", Size = Vector3.new(0.3, 12, 18), CFrame = CFrame.new(-382.8, y + 6, z), Color = if open then rgb(14, 16, 18) else rgb(96, 72, 50), Material = M.WoodPlanks })
		if open then
			plough(parent, CFrame.lookAt(Vector3.new(-370, y, z), Vector3.new(-300, y, z)), rng)
		end
	end
	for _, z in { 214, 262 } do
		local lens = deco(garage, { Name = "Lens", Size = Vector3.new(1.1, 1.4, 1.1), CFrame = CFrame.lookAt(Vector3.new(-381.8, y + 16, z), Vector3.new(-320, y, z)), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
		Kit.spot(lens, COLORS.SodiumLight, 90, 2.8, 75, z == 214)
		Kit.tagLamp(lens, site.Id)
	end
	-- The salt barn: an A-frame over a grey pile.
	Kit.tent(parent, CFrame.lookAt(Vector3.new(-232, y, 312), Vector3.new(-290, y, 270)), Vector3.new(34, 18, 40), rgb(110, 96, 74))
	part(parent, { Name = "SaltPile", Size = Vector3.new(20, 8, 22), CFrame = CFrame.new(-232, y + 1, 312) * CFrame.Angles(0, 0.4, 0), Color = rgb(178, 176, 170), Material = M.Salt })
	-- The oil cisterns under a timber roof, a rune lamp hanging from it.
	local fuel = Kit.model("FuelIsland", parent)
	part(fuel, { Name = "Island", Size = Vector3.new(4, 0.8, 16), CFrame = CFrame.new(-296, y + 0.4, 270), Color = COLORS.Stone, Material = M.Cobblestone })
	for _, z in { 265, 275 } do
		part(fuel, { Name = "Pump", Size = Vector3.new(2, 5, 3), CFrame = CFrame.new(-296, y + 3.3, z), Color = rgb(96, 70, 46), Material = M.WoodPlanks })
	end
	for _, z in { 258, 282 } do
		part(fuel, { Name = "Post", Size = Vector3.new(1, 13, 1), CFrame = CFrame.new(-296, y + 6.5, z), Color = COLORS.TimberDark, Material = M.Wood })
	end
	deco(fuel, { Name = "Canopy", Size = Vector3.new(20, 1.2, 30), CFrame = CFrame.new(-296, y + 13.6, 270), Color = rgb(78, 64, 52), Material = M.RoofShingles })
	local canopyLamp = deco(fuel, { Name = "Lens", Size = Vector3.new(1, 1.6, 1), CFrame = CFrame.new(-296, y + 11.8, 270) * CFrame.Angles(0, math.rad(45), 0), Color = COLORS.Cold, Material = M.Neon, CastShadow = false })
	Kit.spot(canopyLamp, COLORS.ColdLight, 40, 2.4, 120, false, Enum.NormalId.Bottom)
	Kit.tagLamp(canopyLamp, site.Id)
	-- Yard clutter: grit piles, a gritter, drums, barriers.
	plough(parent, CFrame.new(-284, y, 214) * CFrame.Angles(0, math.rad(-120), 0), rng)
	for _, spec in { { -340, 196, 0.3 }, { -268, 236, 1.1 } } do
		part(parent, { Name = "GritPile", Size = Vector3.new(10, 4, 12), CFrame = CFrame.new(spec[1], y + 0.8, spec[2]) * CFrame.Angles(0, spec[3], 0), Color = rgb(112, 98, 86), Material = M.Pebble })
	end
	Kit.drums(parent, Vector3.new(-350, y, 270), rng, 4)
	Kit.jersey(parent, CFrame.new(-334, y, 214) * CFrame.Angles(0, math.rad(30), 0))
	Kit.sandbags(parent, CFrame.new(-300, y, 222) * CFrame.Angles(0, math.rad(-60), 0), 10)
	Kit.crates(parent, Vector3.new(-346, y, 250), rng, 3)
	Kit.streetLamp(parent, Vector3.new(-276, y, 196), Vector3.new(-320, y, 240), site.Id, { Color = COLORS.Sodium })
	Kit.lightTower(parent, Vector3.new(-276, y, 284), Vector3.new(-320, y, 240), site.Id, COLORS.Cold)
end

local function chapel(parent: Instance, rng: Random)
	local site = SITES[2]
	local y = site.Y
	local base = Vector3.new(-424, y, -32)
	local facing = Vector3.new(site.X, y, site.Z)
	local cf = CFrame.lookAt(base, facing)
	Kit.building(parent, cf, Vector2.new(18, 36), {
		Name = "Chapel",
		Color = STONE,
		Material = M.Slate,
		Roof = "Gable",
		RoofColor = rgb(44, 46, 52),
		RoofMaterial = M.Slate,
		Floors = 1,
		FloorHeight = 15,
		Faces = { "Left", "Right" },
		LitChance = 0.5,
		WindowColor = rgb(255, 200, 130),
		Door = false,
		Rng = rng,
	})
	-- Bell tower at the front, a spire, a door and a lamp over it.
	local tower = cf * CFrame.new(0, 0, -21)
	part(parent, { Name = "Tower", Size = Vector3.new(10, 34, 10), CFrame = tower * CFrame.new(0, 15, 0), Color = STONE:Lerp(rgb(90, 90, 90), 0.2), Material = M.Slate })
	for _, s in { -1, 1 } do
		Kit.wedge(parent, { Name = "Spire", Size = Vector3.new(11, 14, 5.5), CFrame = tower * CFrame.new(0, 39, s * 2.75) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0), Color = rgb(44, 46, 52), Material = M.Slate, CanCollide = false })
	end
	deco(parent, { Name = "Belfry", Size = Vector3.new(10.2, 4, 10.2), CFrame = tower * CFrame.new(0, 27, 0), Color = rgb(20, 20, 22), Material = M.Slate })
	deco(parent, { Name = "Door", Size = Vector3.new(4, 7, 0.3), CFrame = tower * CFrame.new(0, 3.5, -5.1), Color = COLORS.TimberDark, Material = M.Wood })
	Kit.wallLamp(parent, tower * CFrame.new(0, 9, -5.1) * CFrame.Angles(0, math.pi, 0), site.Id, COLORS.Warm, 30)
	local flood = deco(parent, { Name = "Lens", Size = Vector3.new(1.6, 1.2, 0.3), CFrame = CFrame.lookAt((tower * CFrame.new(0, 22, -5.4)).Position, Vector3.new(site.X, y, site.Z)), Color = COLORS.Warm, Material = M.Neon })
	Kit.spot(flood, COLORS.WarmLight, 80, 2.6, 70, true)
	Kit.tagLamp(flood, site.Id)
	Kit.claim(tower, 12, 12)
	-- Churchyard: a low stone wall with gaps, headstones and crosses.
	local yard = Kit.model("Churchyard", parent)
	local corners = { Vector3.new(-430, y, 46), Vector3.new(-402, y, 70), Vector3.new(-350, y, 72) }
	for i = 1, #corners - 1 do
		local a, b = corners[i], corners[i + 1]
		local mid = (a + b) / 2
		part(yard, { Name = "Wall", Size = Vector3.new(2, 3, (b - a).Magnitude - 10), CFrame = CFrame.lookAt(mid + Vector3.new(0, 1.5, 0), b + Vector3.new(0, 1.5, 0)), Color = STONE, Material = M.Slate })
	end
	for i = 1, 22 do
		local angle = rng:NextNumber(0.4, 2.6)
		local r = rng:NextNumber(26, 48)
		local x, z = site.X + math.cos(angle) * r - 10, site.Z + math.sin(angle) * r
		local gy = Kit.heightAt(x, z)
		if i % 4 == 0 then
			deco(yard, { Name = "Cross", Size = Vector3.new(0.5, 4, 0.5), CFrame = CFrame.new(x, gy + 2, z), Color = rgb(150, 146, 140), Material = M.Slate })
			deco(yard, { Name = "CrossArm", Size = Vector3.new(2.2, 0.5, 0.5), CFrame = CFrame.new(x, gy + 3, z), Color = rgb(150, 146, 140), Material = M.Slate })
		else
			part(yard, { Name = "Headstone", Size = Vector3.new(2.2, rng:NextNumber(2.4, 3.6), 0.7), CFrame = CFrame.new(x, gy + 1.2, z) * CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), rng:NextNumber(-0.3, 0.3), 0), Color = rgb(130, 128, 124):Lerp(rgb(90, 92, 96), rng:NextNumber()), Material = M.Slate })
		end
	end
	-- The lychgate on the road side and lanterns.
	local gate = Kit.model("Lychgate", parent)
	for _, dx in { -4, 4 } do
		part(gate, { Name = "Post", Size = Vector3.new(1, 9, 1), CFrame = CFrame.new(-330 + dx, y + 4.5, 36), Color = COLORS.Timber, Material = M.Wood })
	end
	for _, s in { -1, 1 } do
		Kit.wedge(gate, { Name = "Roof", Size = Vector3.new(11, 2.4, 3), CFrame = CFrame.new(-330, y + 10.2, 36 + s * 1.5) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0), Color = rgb(44, 46, 52), Material = M.Slate, CanCollide = false })
	end
	Kit.lantern(parent, Vector3.new(-322, y, 30), site.Id)
	Kit.lantern(parent, Vector3.new(-404, y, 54), site.Id)
	Kit.streetLamp(parent, Vector3.new(-324, y, -10), Vector3.new(site.X, y, site.Z), site.Id)
	Kit.sandbags(parent, CFrame.new(-356, y, -12) * CFrame.Angles(0, math.rad(20), 0), 10)
	Kit.crates(parent, Vector3.new(-340, y, 2), rng, 3, COLORS.Olive)
end

local function bridge(parent: Instance, rng: Random)
	local site = SITES[3]
	local y = site.Y
	local x0, x1, zc, width = -152, -6, -110, 22
	local model = Kit.model("GorgeBridge", parent)
	local deck = part(model, { Name = "Deck", Size = Vector3.new(x1 - x0, 2, width), CFrame = CFrame.new((x0 + x1) / 2, y - 1, zc), Color = rgb(84, 66, 50), Material = M.WoodPlanks })
	Kit.floor(deck)
	local steel = rgb(88, 66, 46)
	for _, s in { -1, 1 } do
		local z = zc + s * (width / 2 + 0.6)
		part(model, { Name = "Railing", Size = Vector3.new(x1 - x0, 4.2, 0.6), CFrame = CFrame.new((x0 + x1) / 2, y + 2.1, zc + s * (width / 2 - 0.3)), Color = rgb(96, 74, 52), Material = M.WoodPlanks })
		deco(model, { Name = "TopChord", Size = Vector3.new(x1 - x0 - 16, 1.6, 1.6), CFrame = CFrame.new((x0 + x1) / 2, y + 16, z), Color = steel, Material = M.Wood })
		deco(model, { Name = "BottomChord", Size = Vector3.new(x1 - x0, 2.4, 1.6), CFrame = CFrame.new((x0 + x1) / 2, y - 1.6, z), Color = steel, Material = M.Wood })
		local bays = 9
		local step = (x1 - x0) / bays
		for i = 0, bays do
			local x = x0 + i * step
			local topY = if i == 0 or i == bays then y else y + 16
			if i > 0 and i < bays then
				Kit.beam(model, Vector3.new(x, y, z), Vector3.new(x, y + 16, z), 0.9, steel, M.Wood)
			end
			if i < bays then
				local nextTop = if i + 1 == bays then y else y + 16
				if i % 2 == 0 then
					Kit.beam(model, Vector3.new(x, topY, z), Vector3.new(x + step, if i + 1 == bays then y else y, z):Lerp(Vector3.new(x + step, nextTop, z), 0), 0.8, steel, M.Wood)
					Kit.beam(model, Vector3.new(x, y, z), Vector3.new(x + step, nextTop, z), 0.8, steel, M.Wood)
				else
					Kit.beam(model, Vector3.new(x, topY, z), Vector3.new(x + step, y, z), 0.8, steel, M.Wood)
				end
			end
			if s > 0 and i > 0 and i < bays and i % 2 == 1 then
				deco(model, { Name = "Brace", Size = Vector3.new(1, 1, width + 2.4), CFrame = CFrame.new(x, y + 16, zc), Color = steel, Material = M.Wood })
			end
		end
	end
	-- Piers down to the gorge floor.
	for _, x in { -110, -50 } do
		part(model, { Name = "Pier", Size = Vector3.new(8, y - GORGE_FLOOR + 6, 14), CFrame = CFrame.new(x, (y + GORGE_FLOOR) / 2 - 4, zc), Color = Kit.weather(STONE, Vector3.new(x, 0, zc), 0.06), Material = M.Limestone })
	end
	-- Lanterns along the bridge (a few dark) and abandoned carts.
	for i, x in { -120, -80, -40 } do
		Kit.streetLamp(model, Vector3.new(x, y, zc - width / 2 + 1.2), Vector3.new(x, y, zc), if i == 1 then site.Id else nil, { Off = i == 2, Height = 12 })
	end
	Kit.car(model, CFrame.new(-96, y, -104) * CFrame.Angles(0, math.rad(70), 0), rgb(120, 30, 30))
	Kit.car(model, CFrame.new(-60, y, -116) * CFrame.Angles(0, math.rad(100), 0), rgb(50, 60, 70), true)
	Kit.truck(model, CFrame.new(-24, y, -106) * CFrame.Angles(0, math.rad(64), 0), rgb(90, 90, 92), false)
	-- The toll house on the west bridgehead.
	Kit.building(parent, CFrame.lookAt(Vector3.new(-206, y, -146), Vector3.new(-180, y, -110)), Vector2.new(10, 8), {
		Name = "Checkpoint",
		Color = rgb(130, 124, 114),
		Material = M.Cobblestone,
		Roof = "Flat",
		RoofColor = rgb(70, 70, 70),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front", "Left", "Right" },
		LitChance = 1,
		Rng = rng,
	})
	for _, spec in { { -150, -94, 10 }, { -158, -126, -12 }, { -214, -84, 60 }, { -136, -132, 90 } } do
		Kit.jersey(parent, CFrame.new(spec[1], y, spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0))
	end
	Kit.sandbagNest(parent, Vector3.new(-160, y, -110), 9, math.rad(110), math.rad(250))
	Kit.truck(parent, CFrame.new(-208, y, -78) * CFrame.Angles(0, math.rad(150), 0), COLORS.Olive, true)
	Kit.car(parent, CFrame.new(-150, y, -144) * CFrame.Angles(0, math.rad(-30), 0), rgb(70, 76, 60), true)
	Kit.crates(parent, Vector3.new(-196, y, -64), rng, 4, COLORS.Olive)
	Kit.lightTower(parent, Vector3.new(-226, y, -134), Vector3.new(-180, y, -110), site.Id, COLORS.Cold)
	Kit.streetLamp(parent, Vector3.new(-204, y, -64), Vector3.new(-180, y, -110), site.Id)
	Kit.streetLamp(parent, Vector3.new(-140, y, -150), Vector3.new(-180, y, -110), site.Id)
end

local function mastSite(parent: Instance, rng: Random)
	local site = SITES[4]
	local y = site.Y
	Kit.latticeMast(parent, Vector3.new(96, y, -238), 96, 40)
	Kit.building(parent, CFrame.lookAt(Vector3.new(140, y, -224), Vector3.new(90, y, -170)), Vector2.new(16, 11), {
		Name = "EquipmentHut",
		Color = rgb(112, 86, 62),
		Material = M.WoodPlanks,
		Roof = "Flat",
		RoofColor = rgb(214, 222, 232),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 1,
		WindowColor = COLORS.Window,
		Rng = rng,
	})
	Kit.building(parent, CFrame.lookAt(Vector3.new(44, y, -220), Vector3.new(90, y, -170)), Vector2.new(12, 10), {
		Name = "GeneratorShed",
		Color = rgb(96, 76, 58),
		Material = M.WoodPlanks,
		Roof = "Shed",
		RoofColor = rgb(214, 222, 232),
		Floors = 1,
		FloorHeight = 8,
		Faces = {},
		Rng = rng,
	})
	for i, x in { 62, 72 } do
		part(parent, { Name = "FuelTank", Shape = Enum.PartType.Cylinder, Size = Vector3.new(14, 5.4, 5.4), CFrame = CFrame.new(x, y + 2.9, -236) * CFrame.Angles(0, math.rad(90), 0), Color = if i == 1 then rgb(104, 78, 54) else rgb(88, 64, 44), Material = M.WoodPlanks })
	end
	-- The mast compound fence (open towards the plateau).
	Kit.fence(parent, Vector3.new(60, y, -262), Vector3.new(130, y, -262), 8, nil, true)
	Kit.fence(parent, Vector3.new(60, y, -262), Vector3.new(60, y, -246), 8, nil, true)
	Kit.fence(parent, Vector3.new(130, y, -262), Vector3.new(130, y, -244), 8, nil, true)
	-- A great bronze signal mirror on a stone stand.
	local dish = Kit.model("Dish", parent)
	part(dish, { Name = "Stand", Size = Vector3.new(4, 7, 4), CFrame = CFrame.new(148, y + 3.5, -190), Color = COLORS.Stone, Material = M.Cobblestone })
	deco(dish, { Name = "Dish", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 14, 14), CFrame = CFrame.new(148, y + 12, -190) * CFrame.Angles(0, math.rad(200), math.rad(35)), Color = rgb(150, 112, 62), Material = M.Metal })
	-- A covered sledge, crates and sandbags in the circle.
	local cat = Kit.model("SnowCat", parent)
	local catCf = CFrame.new(70, y, -150) * CFrame.Angles(0, math.rad(35), 0)
	for _, s in { -1, 1 } do
		part(cat, { Name = "Track", Size = Vector3.new(2.4, 3, 16), CFrame = catCf * CFrame.new(s * 4, 1.5, 0), Color = rgb(70, 54, 40), Material = M.Wood })
	end
	part(cat, { Name = "Body", Size = Vector3.new(7, 3, 14), CFrame = catCf * CFrame.new(0, 4, 0), Color = rgb(104, 78, 54), Material = M.WoodPlanks })
	part(cat, { Name = "Cab", Size = Vector3.new(6.6, 4, 7), CFrame = catCf * CFrame.new(0, 7.5, -2), Color = rgb(150, 136, 112), Material = M.Fabric })
	deco(cat, { Name = "Glass", Size = Vector3.new(6.7, 2, 7.1), CFrame = catCf * CFrame.new(0, 8, -2), Color = rgb(134, 120, 98), Material = M.Fabric })
	Kit.crates(parent, Vector3.new(110, y, -140), rng, 4, COLORS.Olive)
	Kit.sandbags(parent, CFrame.new(74, y, -196) * CFrame.Angles(0, math.rad(-10), 0), 10)
	Kit.sandbags(parent, CFrame.new(122, y, -176) * CFrame.Angles(0, math.rad(80), 0), 8)
	for i = 1, 4 do
		local a = i * 1.7
		Kit.rock(parent, Vector3.new(site.X + math.cos(a) * 40, y, site.Z + math.sin(a) * 40), rng, rgb(90, 94, 102), 0.8)
	end
	local lens = deco(parent, { Name = "Lens", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.lookAt(Vector3.new(131, y + 9, -219), Vector3.new(90, y, -170)), Color = COLORS.Warm, Material = M.Neon, CastShadow = false })
	Kit.spot(lens, COLORS.WarmLight, 80, 2.8, 70, true)
	Kit.tagLamp(lens, site.Id)
	Kit.lightTower(parent, Vector3.new(40, y, -150), Vector3.new(90, y, -170), site.Id, COLORS.Cold)
	Kit.streetLamp(parent, Vector3.new(130, y, -136), Vector3.new(90, y, -170), site.Id)
end

local function sanatorium(parent: Instance, rng: Random)
	local site = SITES[5]
	local y = site.Y
	local plaster = rgb(160, 156, 146)
	local main = Kit.building(parent, CFrame.lookAt(Vector3.new(265, y, -114), Vector3.new(265, y, 0)), Vector2.new(96, 26), {
		Name = "Hospice",
		Color = plaster,
		Material = M.Plaster,
		Roof = "Gable",
		RoofColor = rgb(52, 56, 64),
		RoofMaterial = M.Slate,
		Floors = 3,
		FloorHeight = 11,
		Faces = { "Front" },
		LitChance = 0.06,
		Door = false,
		Rng = rng,
		Trim = rgb(186, 182, 172),
	})
	for _, x in { 205, 325 } do
		Kit.building(parent, CFrame.lookAt(Vector3.new(x, y, -94), Vector3.new(x, y, 0)), Vector2.new(26, 52), {
			Name = "Wing",
			Color = plaster,
			Material = M.Plaster,
			Roof = "Gable",
			RoofColor = rgb(52, 56, 64),
			RoofMaterial = M.Slate,
			Floors = 3,
			FloorHeight = 11,
			Faces = { "Front", if x < 265 then "Right" else "Left" },
			LitChance = 0.05,
			Rng = rng,
			Trim = rgb(186, 182, 172),
		})
	end
	-- Portico over the entrance.
	for _, dx in { -9, -3, 3, 9 } do
		Kit.cylinder(main, Vector3.new(265 + dx, y + 6, -95), 1.8, 12, { Name = "Column", Color = rgb(186, 182, 172), Material = M.Limestone })
	end
	deco(main, { Name = "PorticoRoof", Size = Vector3.new(24, 1.4, 8), CFrame = CFrame.new(265, y + 12.7, -97), Color = rgb(186, 182, 172), Material = M.Limestone })
	deco(main, { Name = "Doors", Size = Vector3.new(6, 9, 0.3), CFrame = CFrame.new(265, y + 4.5, -100.9), Color = COLORS.TimberDark, Material = M.Wood })
	Kit.wallLamp(main, CFrame.lookAt(Vector3.new(265, y + 11, -100.8), Vector3.new(265, y + 11, 0)), site.Id, COLORS.Warm, 36)
	-- The frozen fountain and garden hedges.
	Kit.cylinder(parent, Vector3.new(265, y + 1.2, -66), 16, 2.4, { Name = "Fountain", Color = rgb(150, 148, 142), Material = M.Limestone })
	Kit.cylinder(parent, Vector3.new(265, y + 2.5, -66), 13.6, 0.4, { Name = "Ice", Color = rgb(170, 200, 220), Material = M.Ice, CanCollide = false, CanQuery = false })
	Kit.cylinder(parent, Vector3.new(265, y + 4, -66), 2.4, 6, { Name = "Pedestal", Color = rgb(150, 148, 142), Material = M.Limestone })
	for _, spec in { { 226, -50, 0 }, { 304, -50, 0 }, { 226, -6, 0 }, { 304, -6, 0 }, { 240, 18, 90 }, { 290, 18, 90 } } do
		local cf = CFrame.new(spec[1], y, spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0)
		part(parent, { Name = "Hedge", Size = Vector3.new(3, 3.2, 16), CFrame = cf * CFrame.new(0, 1.6, 0), Color = rgb(40, 56, 44), Material = M.LeafyGrass })
		deco(parent, { Name = "HedgeSnow", Size = Vector3.new(3.2, 0.5, 16.2), CFrame = cf * CFrame.new(0, 3.3, 0), Color = rgb(222, 230, 240), Material = M.Snow })
	end
	-- Old lanterns round the forecourt and the healers' covered wagon.
	for _, offset in { Vector3.new(-40, 0, -32), Vector3.new(40, 0, -32), Vector3.new(-44, 0, 26), Vector3.new(44, 0, 26) } do
		Kit.lantern(parent, Vector3.new(site.X, y, site.Z) + offset, site.Id, COLORS.Warm)
	end
	local amb = CFrame.new(290, y, 4) * CFrame.Angles(0, math.rad(-30), 0)
	Kit.truck(parent, amb, rgb(200, 200, 196), true)
	Kit.car(parent, CFrame.new(232, y, 10) * CFrame.Angles(0, math.rad(80), 0), rgb(60, 60, 70), true)
	Kit.sandbags(parent, CFrame.new(250, y, 20) * CFrame.Angles(0, math.rad(5), 0), 10)
	Kit.streetLamp(parent, Vector3.new(300, y, 30), Vector3.new(site.X, y, site.Z), site.Id)
end

local function gallery(parent: Instance, rng: Random)
	local site = SITES[6]
	-- The snow shed over the road between (262, 68, 100) and (244, 72, 150): a roof on columns on the
	-- valley (west) side and a retaining wall on the mountain (east) side.
	local a, b = Vector3.new(263, 68, 96), Vector3.new(244, 72, 150)
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b)
	local model = Kit.model("AvalancheGallery", parent)
	local half = 13
	deco(model, { Name = "Roof", Size = Vector3.new(half * 2 + 4, 2, length), CFrame = cf * CFrame.new(0, 12, 0), Color = rgb(116, 116, 112), Material = M.Limestone })
	deco(model, { Name = "RoofSnow", Size = Vector3.new(half * 2 + 4, 1.4, length), CFrame = cf * CFrame.new(0, 13.6, 0), Color = rgb(222, 230, 240), Material = M.Snow })
	part(model, { Name = "MountainWall", Size = Vector3.new(3, 20, length), CFrame = cf * CFrame.new(half + 1.5, 4, 0), Color = rgb(106, 106, 102), Material = M.Limestone })
	local columns = math.floor(length / 9)
	for i = 0, columns do
		local z = -length / 2 + 1 + i * ((length - 2) / columns)
		part(model, { Name = "Column", Size = Vector3.new(2, 20, 2), CFrame = cf * CFrame.new(-half - 1, 4, z), Color = rgb(116, 116, 112), Material = M.Limestone })
	end
	for i = 0, 3 do
		local z = -length / 2 + 6 + i * ((length - 12) / 3)
		local lamp = deco(model, { Name = "Lens", Size = Vector3.new(1, 1.3, 1), CFrame = cf * CFrame.new(0, 10.3, z), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
		if i % 2 == 0 then
			Kit.spot(lamp, COLORS.SodiumLight, 34, 2.4, 120, false, Enum.NormalId.Bottom)
			Kit.tagLamp(lamp, site.Id)
		end
	end
	deco(model, { Name = "Portal", Size = Vector3.new(half * 2 + 6, 5, 2), CFrame = cf * CFrame.new(0, 13.5, length / 2), Color = rgb(96, 96, 94), Material = M.Limestone })
	Kit.claim(cf, half * 2 + 6, length)
	-- The maintenance yard at the north portal.
	local y = site.Y
	local yard = Kit.model("MaintenanceYard", parent)
	Kit.building(yard, CFrame.lookAt(Vector3.new(196, y, 222), Vector3.new(235, y, 195)), Vector2.new(22, 12), {
		Name = "Hut",
		Color = rgb(112, 70, 52),
		Material = M.WoodPlanks,
		Roof = "Flat",
		RoofColor = rgb(214, 222, 232),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 0.6,
		Rng = rng,
	})
	plough(yard, CFrame.new(262, y, 220) * CFrame.Angles(0, math.rad(200), 0), rng)
	part(yard, { Name = "FuelTank", Shape = Enum.PartType.Cylinder, Size = Vector3.new(14, 5.4, 5.4), CFrame = CFrame.new(210, y + 2.9, 180) * CFrame.Angles(0, math.rad(20), 0), Color = rgb(98, 74, 52), Material = M.WoodPlanks })
	for _, spec in { { 226, 214, 20 }, { 252, 180, -40 }, { 214, 194, 100 } } do
		Kit.jersey(yard, CFrame.new(spec[1], y, spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0))
	end
	Kit.sandbags(yard, CFrame.new(246, y, 210) * CFrame.Angles(0, math.rad(60), 0), 10)
	Kit.crates(yard, Vector3.new(268, y, 186), rng, 4, COLORS.Olive)
	Kit.floodlight(yard, Vector3.new(190, y, 196), Vector3.new(235, y, 195), site.Id, { Height = 18, Color = COLORS.Cold })
	Kit.floodlight(yard, Vector3.new(282, y, 214), Vector3.new(235, y, 195), site.Id, { Height = 18, Color = COLORS.Cold })
	Kit.streetLamp(yard, Vector3.new(232, y, 244), Vector3.new(235, y, 195), site.Id)
end

local function insertionPoint(parent: Instance, rng: Random)
	local y = INSERTION.Y
	Kit.truck(parent, CFrame.new(-460, y, 430) * CFrame.Angles(0, math.rad(-20), 0), COLORS.Olive, true)
	Kit.jersey(parent, CFrame.new(-420, y, 420) * CFrame.Angles(0, math.rad(60), 0))
	Kit.sandbags(parent, CFrame.new(-418, y, 380) * CFrame.Angles(0, math.rad(-60), 0), 8)
	Kit.crates(parent, Vector3.new(-462, y, 392), rng, 3, COLORS.Olive)
	Kit.streetLamp(parent, Vector3.new(-426, y, 388), INSERTION, nil, { Color = COLORS.Sodium })
end

---------------------------------------------------------------------------------------------------

function ColdIron.build(): Kit.Map
	local rng = Random.new(4471)
	local root = Kit.folder("Map", workspace)
	Kit.begin(root, height)
	local land = Kit.folder("Landmarks", root)
	local wild = Kit.folder("Wilds", root)
	local edges = Kit.folder("Edges", root)

	Kit.road(ROAD, 22)
	for _, trail in TRAILS do
		Kit.road(trail, 12)
	end
	Kit.road(GORGE_TRAIL, 12)
	for _, site in SITES do
		Kit.keepClear(Vector3.new(site.X, site.Y, site.Z), site.Radius + 4)
	end

	local terrain = workspace.Terrain
	terrain:SetMaterialColor(M.Snow, rgb(214, 222, 234))
	terrain:SetMaterialColor(M.Rock, rgb(84, 88, 98))
	terrain:SetMaterialColor(M.Slate, rgb(70, 74, 84))
	terrain:SetMaterialColor(M.Glacier, rgb(176, 198, 222))
	terrain:SetMaterialColor(M.Ice, rgb(150, 182, 206))
	terrain:SetMaterialColor(M.Cobblestone, rgb(84, 82, 80))
	terrain:SetMaterialColor(M.Pavement, rgb(118, 118, 116))
	-- No grass blades: Terrain.Decoration and GrassLength can only be set by plugins and Open Cloud, not by
	-- game scripts (a live server refuses the write and the whole build stops).
	terrain.WaterColor = rgb(40, 62, 74)
	terrain.WaterTransparency = 0.2
	terrain.WaterReflectance = 0.7
	terrain.WaterWaveSize = 0.05
	terrain.WaterWaveSpeed = 3
	Kit.terrain({
		MinX = -768,
		MinZ = -640,
		MaxX = 704,
		MaxZ = 704,
		Bottom = -40,
		height = height,
		material = material,
		Deep = M.Rock,
	})
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), 600)
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Max.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Max.Z), 600)
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Min.X, 0, BOUNDS.Max.Z), 600)
	Kit.boundary(edges, Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Max.Z), 600)
	local probes = { INSERTION, LANDING_ZONE }
	for _, site in SITES do
		table.insert(probes, Vector3.new(site.X, site.Y, site.Z))
	end
	Kit.waitForTerrain(probes)

	depot(land, rng)
	chapel(land, rng)
	bridge(land, rng)
	mastSite(land, rng)
	sanatorium(land, rng)
	gallery(land, rng)
	insertionPoint(land, rng)

	-- Road lamps between the sites, many dead; reflector posts along the road.
	for i = 1, #ROAD - 1 do
		local a, b = ROAD[i], ROAD[i + 1]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local dir = flat.Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local along = 20
		while along < flat.Magnitude - 10 do
			local p = a + dir * along + side * 12.5 * (if i % 2 == 0 then 1 else -1)
			local x, z = p.X, p.Z
			if not siteAt(x, z, 8) and math.abs(x - gorgeX(z)) > 64 then
				local base = Vector3.new(x, Kit.heightAt(x, z), z)
				if along % 3 < 1.5 or i % 3 == 0 then
					Kit.streetLamp(wild, base, base - side * (if i % 2 == 0 then 6 else -6), nil, { Off = rng:NextNumber() < 0.5, Color = COLORS.Sodium })
				else
					part(wild, { Name = "SnowPole", Size = Vector3.new(0.3, 6, 0.3), CFrame = CFrame.new(base + Vector3.new(0, 3, 0)), Color = rgb(200, 90, 40), Material = M.Wood })
				end
			end
			along += rng:NextNumber(40, 60)
		end
	end

	-- Pines and snowy rocks off the road, denser near the sites.
	local min, max = Vector2.new(-600, -460), Vector2.new(520, 540)
	local function treeSpot(x: number, z: number, h: number): boolean
		if Kit.roadDistance(x, z) < 6 or siteAt(x, z, 10) then
			return false
		end
		if (Vector3.new(x, 0, z) - Vector3.new(LANDING_ZONE.X, 0, LANDING_ZONE.Z)).Magnitude < 40 then
			return false
		end
		if math.abs(x - gorgeX(z)) < 52 or h > 150 then
			return false
		end
		return Kit.slopeAt(x, z) < 0.8
	end
	Kit.scatter(rng, min, max, 300, 11, function(x, z, h)
		if not treeSpot(x, z, h) then
			return false
		end
		-- Mostly near the play area.
		local _, near = nearShaper(x, z)
		return near > 0.25 or rng:NextNumber() < 0.15
	end, function(p)
		Kit.pine(wild, p - Vector3.new(0, 0.6, 0), rng, true)
	end)
	Kit.scatter(rng, min, max, 60, 20, treeSpot, function(p)
		local rock = Kit.rock(wild, p, rng, rgb(84, 88, 98), rng:NextNumber(1, 2))
		deco(wild, { Name = "SnowCap", Size = Vector3.new(rock.Size.X * 0.9, 0.8, rock.Size.Z * 0.9), CFrame = CFrame.new(rock.Position + Vector3.new(0, rock.Size.Y * 0.42, 0)) * (rock.CFrame - rock.Position), Color = rgb(222, 230, 240), Material = M.Snow })
	end)

	-- Weather: snow everywhere, heavier at the sites.
	local areas: { StageLighting.WeatherArea } = {}
	for gx = -1.5, 1.5 do
		for gz = -1, 1 do
			table.insert(areas, { Center = Vector3.new(-45 + gx * 260, 40, 40 + gz * 300), Half = 130, Density = 0.4 })
		end
	end
	for _, site in SITES do
		table.insert(areas, { Center = Vector3.new(site.X, site.Y, site.Z), Half = 80, Density = 1.4 })
	end
	table.insert(areas, { Center = LANDING_ZONE, Half = 50, Density = 1.4 })
	StageLighting.weather(root, "Snow", areas, 50)

	-- Sites and placements.
	local sites: { Kit.Site } = {}
	for act, spec in SITES do
		local center = Vector3.new(spec.X, spec.Y, spec.Z)
		local y = Kit.groundAt(spec.X, spec.Z, spec.Y + 30) or spec.Y
		local beacon = Vector3.new(spec.X, y, spec.Z)
		local others = {}
		for _, other in SITES do
			if other ~= spec then
				table.insert(others, { Center = Vector3.new(other.X, other.Y, other.Z), Radius = other.Radius + 14 })
			end
		end
		table.insert(others, { Center = INSERTION, Radius = 30 })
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
					return p.Y > GORGE_FLOOR + 2 and math.abs(p.Y - center.Y) < 34
				end,
			}),
		}
		if act == 6 then
			site.Pustules = Kit.pustules(beacon, spec.Radius)
		end
		table.insert(sites, site)
	end

	local insertY = Kit.groundAt(INSERTION.X, INSERTION.Z) or 0
	local insertion = Vector3.new(INSERTION.X, insertY, INSERTION.Z)
	local toward = ((sites[1].Beacon.Position - insertion) * Vector3.new(1, 0, 1)).Unit
	local side = Vector3.new(-toward.Z, 0, toward.X)
	local playerSpawns = {}
	for i = 0, 5 do
		local p = insertion + side * ((i % 3) - 1) * 6 + toward * (math.floor(i / 3) * 6 - 3)
		local at = Vector3.new(p.X, Kit.groundAt(p.X, p.Z) or insertY, p.Z)
		table.insert(playerSpawns, CFrame.lookAt(at, at + toward))
	end

	local supply = {}
	for _, spot in { Vector3.new(-262, 32, -88), Vector3.new(118, 48, -138), Vector3.new(272, 62, 40), Vector3.new(-330, 20, -8) } do
		local cf = Kit.supplySpot(spot.X, spot.Z)
		if cf then
			table.insert(supply, cf)
		end
	end

	local noteFolder = Kit.folder("NoteSpots", root)
	local notes = {}
	for _, spec in {
		{ "CI01", "Depot", Vector3.new(-366, 0, 214), 0.4, "Table" },
		{ "CI02", "Depot", Vector3.new(-282, 0, 262), 1.6, "Drum" },
		{ "CI03", "Chapel", Vector3.new(-398, 22, -4), 0.2, "Table" },
		{ "CI04", "Chapel", Vector3.new(-346, 22, 50), 2.2, "Crate" },
		{ "CI05", "Bridge", Vector3.new(-196, 34, -134), 0.8, "Table" },
		{ "CI06", "Mast", Vector3.new(104, 48, -204), 1.9, "Crate" },
		{ "CI07", "Mast", Vector3.new(126, 48, -206), 0.5, "Table" },
		{ "CI08", "Sanatorium", Vector3.new(290, 58, -72), 2.6, "Crate" },
		{ "CI09", "Sanatorium", Vector3.new(252, 58, -84), 0.0, "Table" },
		{ "CI10", "Gallery", Vector3.new(204, 74, 206), 1.2, "Table" },
	} do
		table.insert(notes, { Id = spec[1], Site = spec[2], CFrame = Kit.noteSpot(noteFolder, spec[3], spec[4], spec[5]) })
	end

	-- The airship landing field on the ridge and the speaking stone beside it.
	local lzY = Kit.groundAt(LANDING_ZONE.X, LANDING_ZONE.Z) or LANDING_ZONE.Y
	local lz = Vector3.new(LANDING_ZONE.X, lzY + 0.1, LANDING_ZONE.Z)
	Kit.helipad(land, lz, 18)
	Kit.windsock(land, lz + Vector3.new(30, 0, -16))
	local radioAt = lz + Vector3.new(-26, 0, -14)
	radioAt = Vector3.new(radioAt.X, Kit.groundAt(radioAt.X, radioAt.Z) or radioAt.Y, radioAt.Z)
	Kit.sandbagNest(land, radioAt, 5, math.rad(-30), math.rad(150))
	local radio = CFrame.lookAt(radioAt, lz)
	Kit.lantern(land, radioAt + Vector3.new(-4, 0, 6), nil, COLORS.Warm)
	local hover = lz + Vector3.new(0, 40, 0)
	local evac: Kit.Evac = {
		Radio = radio,
		LandingZone = lz,
		Radius = 18,
		Vehicle = "Chopper",
		Approach = {
			CFrame.lookAt(lz + Vector3.new(600, 220, 400), lz + Vector3.new(300, 140, 200)),
			CFrame.lookAt(lz + Vector3.new(300, 140, 200), lz + Vector3.new(80, 60, 50)),
			CFrame.lookAt(lz + Vector3.new(80, 60, 50), hover),
			CFrame.lookAt(hover, hover + Vector3.new(-1, 0, -0.6)),
			CFrame.lookAt(lz + Vector3.new(0, 0.3, 0), lz + Vector3.new(-1, 0.3, -0.6)),
		},
	}

	local zones = {}
	for _, site in SITES do
		table.insert(zones, { Center = Vector3.new(site.X, site.Y, site.Z), Radius = site.Radius })
	end
	local roam = Kit.roamSpawns(BOUNDS, zones, 90, function(p: Vector3): boolean
		return p.Y > GORGE_FLOOR + 2 and p.Y < 110 and Kit.roadDistance(p.X, p.Z) < 60
	end)

	local routes = {}
	local function route(fromIndex: number, toIndex: number): { Vector3 }
		local list = {}
		for i = fromIndex, toIndex do
			table.insert(list, ROAD[i])
		end
		return list
	end
	routes[1] = route(2, 4)
	routes[2] = route(4, 7)
	routes[3] = route(7, 10)
	routes[4] = route(10, 15)
	routes[5] = route(15, 18)
	routes[6] = route(18, 22)
	routes[7] = route(22, 24)

	-- Rune stones and banners round every wardfire (docs/FANTASY.md), clear of what the samplers placed.
	Kit.dressSites(root, sites, supply, playerSpawns, notes, evac)

	Kit.cleanup()
	return {
		Folder = root,
		CampaignId = ColdIron.Id,
		DisplayName = ColdIron.DisplayName,
		PlayerSpawns = playerSpawns,
		Sites = sites,
		SupplySites = supply,
		Evac = evac,
		Notes = notes,
		RoamSpawns = roam,
		Bounds = BOUNDS,
		Water = nil,
		Lighting = ColdIron.Lighting,
		Insertion = insertion,
		Routes = routes,
	}
end

return ColdIron
