-- Green Silence: Tamarind Ridge, the Corvane Company's jungle mine at night. A river runs down the west
-- side; the ground climbs east through the jungle to the Company's fence and up to the ridge where the mine
-- is cut into a cliff, over the hall where the dragon sleeps. The six sites:
--   I    River Landing      (-320,  2,  250)  the concession's river jetty, a warehouse shed, a barge
--   II   Stilt Village      (-330,  2,   30)  houses on stilts along the bank, canoes, a cook fire
--   III  Airship Wreck      (-120, 10,  -90)  the broken Healers' Hall airship in a torn clearing
--   IV   Company Gatehouse  ( 110, 14,  -30)  the guard post and watchtower at the fence gate
--   V    Survey Camp        ( 230, 18,  160)  tents, log cabins, the long survey hut and a water tower
--   VI   Mine Mouth         ( 372, 28,  318)  the portal in the ridge, ore carts, the headframe
-- The squad comes ashore at (-350, 2, 440); the airship lands on the camp's landing field at (262, 26, 372).
local Kit = require(script.Parent.Kit)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local COLORS = Kit.COLORS
local part, deco = Kit.part, Kit.deco
local rgb = Kit.rgb
local smooth = Kit.smooth
local M = Enum.Material

local GreenSilence = {
	Id = "GreenSilence",
	DisplayName = "Green Silence",
	Description = "A jungle mine that broke into a dragon's sleeping place: up the river to the mine mouth.",
	Lighting = { Start = StageLighting.Presets.GreenSilenceDusk, End = StageLighting.Presets.GreenSilenceNight },
}

local BOUNDS = { Min = Vector3.new(-470, -30, -420), Max = Vector3.new(500, 200, 480) }
local SITES = {
	{ Id = "Landing", Name = "River Landing", X = -320, Y = 2, Z = 250, Radius = 54 },
	{ Id = "Village", Name = "Stilt Village", X = -330, Y = 2, Z = 30, Radius = 54 },
	{ Id = "Crash", Name = "Airship Wreck", X = -120, Y = 10, Z = -90, Radius = 52 },
	{ Id = "Gatehouse", Name = "Company Gatehouse", X = 110, Y = 14, Z = -30, Radius = 54 },
	{ Id = "Camp", Name = "Survey Camp", X = 230, Y = 18, Z = 160, Radius = 55 },
	{ Id = "Mine", Name = "Mine Mouth", X = 372, Y = 28, Z = 318, Radius = 55 },
}
local INSERTION = Vector3.new(-350, 2, 440)
local LANDING_ZONE = Vector3.new(262, 26, 372)
local WATER = -2
local FENCE_X = 168
local CLIFF_X = 430

local ROAD = {
	Vector3.new(-360, 2, 520),
	Vector3.new(-350, 2, 440),
	Vector3.new(-330, 2, 340),
	Vector3.new(-320, 2, 250),
	Vector3.new(-310, 2, 170),
	Vector3.new(-324, 2, 100),
	Vector3.new(-330, 2, 30),
	Vector3.new(-280, 4, -40),
	Vector3.new(-200, 7, -80),
	Vector3.new(-120, 10, -90),
	Vector3.new(-40, 12, -76),
	Vector3.new(40, 13, -50),
	Vector3.new(110, 14, -30),
	Vector3.new(176, 15, -30),
	Vector3.new(206, 16, 40),
	Vector3.new(216, 17, 100),
	Vector3.new(230, 18, 160),
	Vector3.new(290, 22, 220),
	Vector3.new(340, 26, 270),
	Vector3.new(372, 28, 318),
	Vector3.new(322, 27, 356),
	Vector3.new(262, 26, 372),
}
local TRAILS = {
	{ Vector3.new(-320, 2, 250), Vector3.new(-232, 5, 280), Vector3.new(-182, 8, 322) },
	{ Vector3.new(-320, 2, 250), Vector3.new(-250, 4, 190), Vector3.new(-204, 6, 150) },
	{ Vector3.new(-330, 2, 30), Vector3.new(-250, 4, 72), Vector3.new(-204, 6, 112) },
	{ Vector3.new(-330, 2, 30), Vector3.new(-344, 3, -62), Vector3.new(-362, 4, -132) },
	{ Vector3.new(-120, 10, -90), Vector3.new(-152, 10, -190), Vector3.new(-132, 12, -262) },
	{ Vector3.new(-120, 10, -90), Vector3.new(-92, 12, 10), Vector3.new(-70, 13, 72) },
	{ Vector3.new(110, 14, -30), Vector3.new(88, 14, -140), Vector3.new(108, 16, -222) },
	{ Vector3.new(110, 14, -30), Vector3.new(42, 14, 60), Vector3.new(20, 14, 122) },
	{ Vector3.new(230, 18, 160), Vector3.new(150, 16, 210), Vector3.new(110, 16, 262) },
	{ Vector3.new(230, 18, 160), Vector3.new(320, 22, 120), Vector3.new(372, 26, 80) },
	{ Vector3.new(372, 28, 318), Vector3.new(330, 28, 420), Vector3.new(280, 28, 452) },
	{ Vector3.new(372, 28, 318), Vector3.new(398, 30, 222), Vector3.new(414, 32, 162) },
}
-- The river's centre line (x at each z), its water and its banks.
local RIVER = { Vector2.new(-470, -560), Vector2.new(-440, -300), Vector2.new(-452, -100), Vector2.new(-420, 100), Vector2.new(-432, 300), Vector2.new(-400, 560) }
local function riverX(z: number): number
	for i = 1, #RIVER - 1 do
		local a, b = RIVER[i], RIVER[i + 1]
		if z <= b.Y or i == #RIVER - 1 then
			local t = math.clamp((z - a.Y) / (b.Y - a.Y), 0, 1)
			return a.X + (b.X - a.X) * smooth(t)
		end
	end
	return RIVER[#RIVER].X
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
table.insert(trendPoints, LANDING_ZONE)
local trend = Kit.trend(trendPoints, 40)

local flatFeatures: { Kit.Feature } = {}
local nearFeatures: { Kit.Feature } = {}
for _, site in SITES do
	local center = Vector3.new(site.X, site.Y, site.Z)
	if site.Id == "Mine" then
		table.insert(flatFeatures, { Kind = "Disc", Center = center, Radius = site.Radius + 2, Shoulder = 10 })
	else
		table.insert(flatFeatures, { Kind = "Disc", Center = center, Radius = site.Radius + 14, Shoulder = 26 })
	end
	table.insert(nearFeatures, { Kind = "Disc", Center = center, Radius = site.Radius + 14, Shoulder = 160 })
end
table.insert(flatFeatures, { Kind = "Path", Points = ROAD, Width = 18, Shoulder = 18 })
table.insert(nearFeatures, { Kind = "Path", Points = ROAD, Width = 18, Shoulder = 110 })
for _, trail in TRAILS do
	table.insert(flatFeatures, { Kind = "Path", Points = trail, Width = 12, Shoulder = 14 })
	table.insert(nearFeatures, { Kind = "Path", Points = trail, Width = 12, Shoulder = 60 })
end
table.insert(flatFeatures, { Kind = "Disc", Center = INSERTION, Radius = 26, Shoulder = 18 })
-- Level ground under the landmarks at the edges of the sites.
for _, pad in {
	{ Center = Vector3.new(-262, 2, 300), Radius = 24 }, -- landing shed
	{ Center = Vector3.new(244, 18, 92), Radius = 18 }, -- lab
	{ Center = Vector3.new(286, 18, 128), Radius = 10 }, -- water tower
	{ Center = Vector3.new(408, 28, 260), Radius = 14 }, -- headframe
	{ Center = Vector3.new(344, 28, 250), Radius = 12 }, -- ore bin
} do
	table.insert(flatFeatures, { Kind = "Disc", Center = pad.Center, Radius = pad.Radius, Shoulder = 14 })
end
table.insert(flatFeatures, { Kind = "Disc", Center = LANDING_ZONE, Radius = 32, Shoulder = 18 })
local flatShaper = Kit.shaper(flatFeatures)
local nearShaper = Kit.shaper(nearFeatures)

local function height(x: number, z: number): number
	local base = trend(x, z)
	local _, near = nearShaper(x, z)
	local amplitude = 6 + 90 * (1 - near) ^ 1.5
	local hills = base + amplitude * Kit.ridged(x, z, 220, 7.3) + 2.5 * math.noise(x / 30, z / 30, 2.9)
	-- The ridge: a cliff east of the mine, high ground along the east and north edges.
	local ridge = 90 * smooth((x - CLIFF_X) / 26) * smooth((z - 170) / 40) + 70 * smooth((x - 470) / 80) + 60 * smooth((-z - 360) / 80)
	hills += ridge
	local target, weight = flatShaper(x, z)
	local h = hills + (target - hills) * weight
	if x > CLIFF_X - 2 and z > 250 and z < 390 then
		-- Keep the cliff behind the mine standing even where the site's disc reaches it.
		h = math.max(h, 28 + 90 * smooth((x - CLIFF_X + 2) / 10))
	end
	-- The river.
	local d = math.abs(x - riverX(z))
	if d < 44 then
		local bed = -12 + 18 * smooth((d - 12) / 30)
		if bed < h then
			h = bed
		end
	end
	-- A shallow gouge where the plane came down.
	local gouge = Kit.segmentDistance(x, z, Vector3.new(-40, 0, -150), Vector3.new(-104, 0, -104))
	if gouge < 8 then
		h -= 1.4 * (1 - smooth(gouge / 8))
	end
	return h
end

local function water(x: number, z: number): number?
	if math.abs(x - riverX(z)) < 44 then
		return WATER
	end
	return nil
end

local function onRoad(x: number, z: number, margin: number): boolean
	for i = 1, #ROAD - 1 do
		if Kit.segmentDistance(x, z, ROAD[i], ROAD[i + 1]) < 9 + margin then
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
	if h < WATER + 1.5 then
		return M.Mud
	end
	if slope > 1.5 then
		return if math.noise(x / 40, z / 40, 4.4) > -0.2 then M.Rock else M.Ground
	end
	if slope > 0.9 then
		return if math.noise(x / 40, z / 40, 4.4) > 0.25 then M.Ground else M.LeafyGrass
	end
	local site = siteAt(x, z, 4)
	if site then
		if site.Id == "Mine" then
			return if math.noise(x / 16, z / 16, 6.1) > -0.2 then M.Ground else M.Slate
		elseif site.Id == "Gatehouse" then
			return if onRoad(x, z, 2) then M.Ground else M.Mud
		elseif site.Id == "Crash" then
			return if math.noise(x / 12, z / 12, 1.9) > 0.1 then M.Mud else M.Ground
		end
		return if math.noise(x / 14, z / 14, 3.7) > 0.25 then M.Mud else M.Ground
	end
	if onRoad(x, z, 0) then
		return M.Ground
	end
	if math.abs(x - riverX(z)) < 52 then
		return M.Mud
	end
	return if math.noise(x / 24, z / 24, 8.8) > 0.3 then M.Grass else M.LeafyGrass
end

---------------------------------------------------------------------------------------------------
-- Landmarks

local TIMBER = rgb(84, 64, 46)
local TIN = rgb(112, 100, 84) -- weathered shingle and thatch
local RUST = rgb(96, 70, 50) -- dark timber

local function jetty(parent: Instance, from: Vector3, to: Vector3, width: number)
	local model = Kit.model("Jetty", parent)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local mid = (from + to) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, from.Y - 0.6, mid.Z), Vector3.new(to.X, from.Y - 0.6, to.Z))
	local deck = part(model, { Name = "Deck", Size = Vector3.new(width, 1.2, flat.Magnitude), CFrame = cf, Color = Kit.weather(TIMBER, mid, 0.12), Material = M.WoodPlanks })
	Kit.floor(deck, true)
	local count = math.floor(flat.Magnitude / 8)
	for i = 0, count do
		local p = from:Lerp(to, i / math.max(1, count))
		for _, s in { -1, 1 } do
			local post = p + (cf.RightVector * s * (width / 2 - 0.4))
			Kit.cylinder(model, Vector3.new(post.X, from.Y - 6, post.Z), 1, 12, { Name = "Pile", Color = rgb(60, 48, 38), Material = M.Wood, CanCollide = false, CanQuery = false })
		end
	end
	return model
end

local function stiltHouse(parent: Instance, cf: CFrame, rng: Random, siteId: string?)
	local model = Kit.model("StiltHouse", parent)
	local w, d = rng:NextNumber(12, 16), rng:NextNumber(10, 13)
	local lift = 6.5
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 0, 1 } do
			local p = cf * CFrame.new(sx * (w / 2 - 0.6), 0, sz * (d / 2 - 0.6))
			part(model, { Name = "Stilt", Size = Vector3.new(0.8, lift + 6, 0.8), CFrame = p * CFrame.new(0, (lift + 6) / 2 - 6, 0), Color = rgb(70, 54, 40), Material = M.Wood })
		end
	end
	part(model, { Name = "Platform", Size = Vector3.new(w + 3, 0.8, d + 3), CFrame = cf * CFrame.new(0, lift + 0.4, 0), Color = Kit.weather(TIMBER, cf.Position, 0.12), Material = M.WoodPlanks })
	local wallColor = Kit.weather(({ rgb(96, 78, 56), rgb(84, 92, 80), rgb(110, 96, 70) })[rng:NextInteger(1, 3)], cf.Position + Vector3.new(0, 8, 0), 0.12)
	part(model, { Name = "Walls", Size = Vector3.new(w, 7, d), CFrame = cf * CFrame.new(0, lift + 4.3, 0), Color = wallColor, Material = M.WoodPlanks })
	for _, s in { -1, 1 } do
		Kit.wedge(model, { Name = "Roof", Size = Vector3.new(w + 2, 4, d / 2 + 1.4), CFrame = cf * CFrame.new(0, lift + 9.8, s * (d / 4 + 0.35)) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0), Color = if rng:NextNumber() < 0.5 then rgb(132, 112, 70) else rgb(120, 100, 60), Material = if rng:NextNumber() < 0.5 then M.Grass else M.Fabric })
	end
	local lit = rng:NextNumber() < 0.5
	deco(model, { Name = if lit then "LitWindow" else "Window", Size = Vector3.new(2.6, 2.4, 0.2), CFrame = cf * CFrame.new(w * 0.2, lift + 4.6, -d / 2 - 0.1), Color = if lit then COLORS.Window else rgb(20, 18, 16), Material = if lit then M.Neon else M.Wood, Transparency = if lit then 0.2 else 0 })
	deco(model, { Name = "Door", Size = Vector3.new(2.6, 5, 0.2), CFrame = cf * CFrame.new(-w * 0.2, lift + 3.3, -d / 2 - 0.1), Color = rgb(50, 40, 30), Material = M.Wood })
	-- A ladder (decoration) down to the ground.
	local ladder = cf * CFrame.new(-w * 0.2, 0, -d / 2 - 2)
	for _, s in { -0.8, 0.8 } do
		deco(model, { Name = "LadderRail", Size = Vector3.new(0.25, lift + 1, 0.25), CFrame = ladder * CFrame.new(s, (lift + 1) / 2, 0) * CFrame.Angles(math.rad(-12), 0, 0), Color = rgb(70, 54, 40), Material = M.Wood })
	end
	if siteId then
		local lamp = deco(model, { Name = "Lantern", Size = Vector3.new(0.7, 0.9, 0.7), CFrame = cf * CFrame.new(w * 0.4, lift + 5.6, -d / 2 - 0.9), Color = COLORS.Warm, Material = M.Neon })
		Kit.light(lamp, COLORS.Warm, 26, 1.6)
		Kit.tagLamp(lamp, siteId)
	end
	Kit.claim(cf, w + 3, d + 3)
	return model
end

local function canoe(parent: Instance, cf: CFrame)
	local model = Kit.model("Canoe", parent)
	deco(model, { Name = "Hull", Size = Vector3.new(2.6, 1.2, 12), CFrame = cf * CFrame.new(0, 0.6, 0), Color = rgb(90, 62, 40), Material = M.Wood })
	for _, s in { -1, 1 } do
		Kit.wedge(model, { Name = "End", Size = Vector3.new(2.6, 1.2, 3), CFrame = cf * CFrame.new(0, 0.6, s * 7.5) * CFrame.Angles(0, if s < 0 then math.pi else 0, 0), Color = rgb(90, 62, 40), Material = M.Wood, CanCollide = false })
	end
end

local function landing(parent: Instance, rng: Random)
	local site = SITES[1]
	local y = site.Y
	jetty(parent, Vector3.new(-372, y, 246), Vector3.new(-430, y, 246), 10)
	jetty(parent, Vector3.new(-430, y, 236), Vector3.new(-430, y, 280), 8)
	-- A barge moored at the jetty, and a riverboat.
	local barge = Kit.model("Barge", parent)
	barge:AddTag("Floating")
	deco(barge, { Name = "Hull", Size = Vector3.new(14, 4, 44), CFrame = CFrame.new(-442, WATER - 0.6, 258), Color = RUST, Material = M.WoodPlanks })
	for i = 0, 2 do
		deco(barge, { Name = "Cargo", Size = Vector3.new(10, 3, 10), CFrame = CFrame.new(-442, WATER + 3, 242 + i * 13), Color = ({ rgb(80, 90, 70), rgb(110, 80, 50), rgb(60, 70, 80) })[i + 1], Material = M.Fabric })
	end
	Kit.boat(parent, CFrame.lookAt(Vector3.new(-418, WATER, 214), Vector3.new(-424, WATER, 180)), 22, rgb(60, 80, 70), rng)
	-- The warehouse shed, office hut, a derrick, casks.
	Kit.shed(parent, CFrame.lookAt(Vector3.new(-262, y, 300), Vector3.new(-320, y, 250)), Vector3.new(34, 12, 18), TIN, RUST)
	Kit.building(parent, CFrame.lookAt(Vector3.new(-356, y, 196), Vector3.new(-320, y, 250)), Vector2.new(12, 9), {
		Name = "Office",
		Color = rgb(170, 160, 130),
		Material = M.WoodPlanks,
		Roof = "Shed",
		RoofColor = TIN,
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 1,
		Rng = rng,
	})
	local derrick = Kit.model("Derrick", parent)
	part(derrick, { Name = "Base", Size = Vector3.new(4, 3, 4), CFrame = CFrame.new(-376, y + 1.5, 262), Color = COLORS.Stone, Material = M.Cobblestone })
	Kit.strut(derrick, Vector3.new(-376, y + 3, 262), Vector3.new(-376, y + 20, 262), 1, rgb(100, 76, 52), M.Wood)
	Kit.beam(derrick, Vector3.new(-376, y + 4, 262), Vector3.new(-404, y + 16, 258), 0.7, rgb(100, 76, 52), M.Wood)
	Kit.drums(parent, Vector3.new(-290, y, 222), rng, 5, rgb(110, 50, 36))
	Kit.drums(parent, Vector3.new(-350, y, 286), rng, 3)
	Kit.crates(parent, Vector3.new(-300, y, 276), rng, 4)
	Kit.pallet(parent, CFrame.new(-340, y, 232) * CFrame.Angles(0, 0.4, 0), "Sacks")
	Kit.sandbags(parent, CFrame.new(-296, y, 250) * CFrame.Angles(0, math.rad(80), 0), 10)
	Kit.lightTower(parent, Vector3.new(-274, y, 226), Vector3.new(-320, y, 250), site.Id, COLORS.Cold)
	Kit.lantern(parent, Vector3.new(-374, y, 238), site.Id)
	local lamp = deco(parent, { Name = "Lens", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.new(-404, y + 14.2, 258), Color = COLORS.Sodium, Material = M.Neon, CastShadow = false })
	Kit.spot(lamp, COLORS.SodiumLight, 50, 2.6, 110, false, Enum.NormalId.Bottom)
	Kit.tagLamp(lamp, site.Id)
	Kit.lantern(parent, Vector3.new(-288, y, 284), site.Id)
end

local function village(parent: Instance, rng: Random)
	local site = SITES[2]
	local y = site.Y
	-- Houses along the bank (west) and round the clearing.
	for i, spec in { { -392, -10, 80 }, { -396, 26, 90 }, { -390, 62, 100 }, { -350, 84, 170 }, { -300, 78, 200 }, { -350, -24, -20 }, { -290, -18, -40 } } do
		local gx, gz = spec[1], spec[2]
		local gy = Kit.heightAt(gx, gz)
		stiltHouse(parent, CFrame.new(gx, math.max(gy, WATER), gz) * CFrame.Angles(0, math.rad(spec[3]), 0), rng, if i % 2 == 1 then site.Id else nil)
	end
	-- A boardwalk along the bank, canoes, a net rack, a cook fire.
	local walk = part(parent, { Name = "Boardwalk", Size = Vector3.new(6, 0.8, 90), CFrame = CFrame.new(-378, y + 0.3, 30), Color = TIMBER, Material = M.WoodPlanks })
	Kit.floor(walk, true)
	for i, z in { -4, 40, 70 } do
		canoe(parent, CFrame.new(-404, Kit.heightAt(-404, z) + 0.1, z) * CFrame.Angles(0, math.rad(8 * i), 0))
	end
	local rack = Kit.model("NetRack", parent)
	for _, x in { -312, -296 } do
		part(rack, { Name = "Post", Size = Vector3.new(0.6, 7, 0.6), CFrame = CFrame.new(x, y + 3.5, 74), Color = rgb(70, 54, 40), Material = M.Wood })
	end
	deco(rack, { Name = "Net", Size = Vector3.new(16, 5, 0.2), CFrame = CFrame.new(-304, y + 4, 74), Color = rgb(90, 96, 80), Material = M.Fabric, Transparency = 0.4 })
	Kit.fireBarrel(parent, Vector3.new(-316, y, 6), site.Id)
	Kit.crates(parent, Vector3.new(-350, y, 52), rng, 3, rgb(96, 80, 56))
	Kit.drums(parent, Vector3.new(-296, y, 40), rng, 3)
	Kit.sandbags(parent, CFrame.new(-352, y, 10) * CFrame.Angles(0, math.rad(70), 0), 8)
	Kit.lantern(parent, Vector3.new(-300, y, 2), site.Id)
	Kit.lantern(parent, Vector3.new(-346, y, 62), site.Id)
	Kit.lightTower(parent, Vector3.new(-282, y, 56), Vector3.new(-330, y, 30), site.Id, COLORS.Warm)
end

local function crashSite(parent: Instance, rng: Random)
	local site = SITES[3]
	local y = site.Y
	local plane = Kit.model("SurveyPlane", parent)
	local white, stripe = Kit.weather(rgb(176, 162, 134), Vector3.new(-120, 0, -90), 0.06), rgb(124, 50, 40)
	local hull = Kit.weather(rgb(96, 70, 48), Vector3.new(-102, 0, -112), 0.06)
	-- The gondola nosed into the ground.
	local front = CFrame.new(-102, y + 3.2, -112) * CFrame.Angles(0, math.rad(40), 0) * CFrame.Angles(math.rad(-8), 0, math.rad(12))
	part(plane, { Name = "Fuselage", Size = Vector3.new(6.4, 6.4, 22), CFrame = front, Color = hull, Material = M.WoodPlanks })
	deco(plane, { Name = "Stripe", Size = Vector3.new(6.5, 0.8, 22.1), CFrame = front * CFrame.new(0, -0.6, 0), Color = stripe, Material = M.Fabric })
	deco(plane, { Name = "Windows", Size = Vector3.new(6.5, 1.2, 14), CFrame = front * CFrame.new(0, 1.6, 2), Color = COLORS.Glass, Material = M.Glass })
	Kit.wedge(plane, { Name = "Nose", Size = Vector3.new(6.4, 6.4, 6), CFrame = front * CFrame.new(0, 0, -14) * CFrame.Angles(0, 0, 0), Color = hull, Material = M.WoodPlanks })
	-- The envelope's tail, torn off, with its fins.
	local rear = CFrame.new(-150, y + 2.8, -66) * CFrame.Angles(0, math.rad(-20), 0) * CFrame.Angles(0, 0, math.rad(-18))
	part(plane, { Name = "RearFuselage", Size = Vector3.new(5.6, 5.6, 18), CFrame = rear, Color = white, Material = M.Fabric })
	deco(plane, { Name = "Fin", Size = Vector3.new(0.6, 9, 6), CFrame = rear * CFrame.new(0, 6.5, 6.5), Color = stripe, Material = M.WoodPlanks })
	deco(plane, { Name = "Tailplane", Size = Vector3.new(16, 0.5, 4), CFrame = rear * CFrame.new(0, 2.4, 7.5), Color = stripe, Material = M.WoodPlanks })
	-- A sheet of torn envelope and the iron burner.
	part(plane, { Name = "Wing", Size = Vector3.new(30, 0.9, 6), CFrame = CFrame.new(-128, y + 1, -122) * CFrame.Angles(math.rad(6), math.rad(70), math.rad(4)), Color = white, Material = M.Fabric })
	part(plane, { Name = "Engine", Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 3.2, 3.2), CFrame = CFrame.new(-84, y + 1.6, -82) * CFrame.Angles(0, math.rad(30), math.rad(10)), Color = rgb(58, 52, 48), Material = M.CorrodedMetal })
	-- Snapped trees and scattered cargo.
	for i = 1, 6 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(30, 50)
		local x, z = site.X + math.cos(a) * r, site.Z + math.sin(a) * r
		part(parent, { Name = "Log", Size = Vector3.new(2, 2, rng:NextNumber(12, 20)), CFrame = CFrame.new(x, Kit.heightAt(x, z) + 1, z) * CFrame.Angles(0, rng:NextNumber(0, 3), math.rad(rng:NextNumber(-6, 6))), Color = rgb(74, 60, 46), Material = M.Wood })
		if i % 2 == 0 then
			Kit.crates(parent, Vector3.new(x + 4, 0, z - 4), rng, 2, rgb(120, 110, 90))
		end
	end
	-- Lights the first party set up, and a burning flare.
	Kit.lightTower(parent, Vector3.new(-160, y, -116), Vector3.new(-120, y, -90), site.Id, COLORS.Cold)
	Kit.lightTower(parent, Vector3.new(-80, y, -60), Vector3.new(-120, y, -90), site.Id, COLORS.Cold)
	local flare = deco(parent, { Name = "Flare", Size = Vector3.new(0.4, 0.4, 1.2), CFrame = CFrame.new(-112, Kit.heightAt(-112, -60) + 0.3, -60), Color = rgb(255, 60, 40), Material = M.Neon })
	Kit.light(flare, rgb(255, 70, 40), 24, 1.8)
	Kit.tagLamp(flare, site.Id)
	Kit.tent(parent, CFrame.lookAt(Vector3.new(-148, y, -138), Vector3.new(-120, y, -90)), Vector3.new(8, 6, 10), COLORS.Olive)
	Kit.sandbags(parent, CFrame.new(-120, y, -54) * CFrame.Angles(0, math.rad(10), 0), 10)
end

local function gatehouse(parent: Instance, rng: Random)
	local site = SITES[4]
	local y = site.Y
	-- The perimeter fence with the gate and three breaches.
	local gaps = { { -44, -16 }, { -280, -264 }, { 190, 206 }, { 320, 336 } }
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local fence = Kit.folder("Fence", parent)
	local from = BOUNDS.Min.Z - 10
	for _, gap in gaps do
		if gap[1] - from > 4 then
			Kit.fence(fence, Vector3.new(FENCE_X, 0, from), Vector3.new(FENCE_X, 0, gap[1]), 9, rgb(90, 96, 92), true)
		end
		from = gap[2]
	end
	Kit.fence(fence, Vector3.new(FENCE_X, 0, from), Vector3.new(FENCE_X, 0, BOUNDS.Max.Z + 10), 9, rgb(90, 96, 92), true)
	-- Torn fence panels lying in the breaches.
	for _, gap in gaps do
		if gap[1] ~= -44 then
			local z = (gap[1] + gap[2]) / 2
			deco(fence, { Name = "TornPanel", Size = Vector3.new(9, 0.2, 10), CFrame = CFrame.new(FENCE_X + 4, Kit.heightAt(FENCE_X + 4, z) + 0.3, z) * CFrame.Angles(0, 0.3, math.rad(8)), Color = rgb(112, 92, 64), Material = M.Fabric, Transparency = 0.5 })
		end
	end
	-- Gate posts and the barrier arm (raised).
	for _, z in { -46, -14 } do
		part(parent, { Name = "GatePost", Size = Vector3.new(2, 11, 2), CFrame = CFrame.new(FENCE_X, Kit.heightAt(FENCE_X, z) + 5, z), Color = rgb(70, 72, 70), Material = M.Limestone })
	end
	deco(parent, { Name = "BarrierArm", Size = Vector3.new(0.6, 18, 0.6), CFrame = CFrame.new(FENCE_X - 3, y + 10, -40) * CFrame.Angles(math.rad(-10), 0, 0), Color = rgb(96, 72, 50), Material = M.Wood })
	-- The guard house and the watchtower.
	Kit.building(parent, CFrame.lookAt(Vector3.new(146, y, -82), Vector3.new(146, y, -30)), Vector2.new(18, 12), {
		Name = "GuardHouse",
		Color = rgb(150, 146, 132),
		Material = M.Plaster,
		Roof = "Flat",
		RoofColor = rgb(80, 80, 76),
		Floors = 2,
		FloorHeight = 9,
		Faces = { "Front", "Left" },
		LitChance = 0.5,
		Rng = rng,
	})
	Kit.wallLamp(parent, CFrame.lookAt(Vector3.new(146, y + 8, -75.8), Vector3.new(146, y + 8, 0)), site.Id, COLORS.Cold, 34)
	local tower = Kit.model("Watchtower", parent)
	local tx, tz = 150, 14
	local ty = Kit.heightAt(tx, tz)
	for _, dx in { -3, 3 } do
		for _, dz in { -3, 3 } do
			part(tower, { Name = "Leg", Size = Vector3.new(1, 18, 1), CFrame = CFrame.new(tx + dx, ty + 9, tz + dz), Color = TIMBER, Material = M.Wood })
		end
	end
	part(tower, { Name = "Floor", Size = Vector3.new(9, 1, 9), CFrame = CFrame.new(tx, ty + 18, tz), Color = TIMBER, Material = M.WoodPlanks })
	deco(tower, { Name = "Rail", Size = Vector3.new(9, 3, 9), CFrame = CFrame.new(tx, ty + 20, tz), Color = TIMBER, Material = M.WoodPlanks, Transparency = 0.2 })
	deco(tower, { Name = "Roof", Size = Vector3.new(10, 0.6, 10), CFrame = CFrame.new(tx, ty + 25, tz), Color = TIN, Material = M.RoofShingles })
	local search = deco(tower, { Name = "Lens", Size = Vector3.new(1, 1.4, 1), CFrame = CFrame.lookAt(Vector3.new(tx - 4, ty + 22, tz - 2), Vector3.new(site.X, y, site.Z)), Color = COLORS.Cold, Material = M.Neon, CastShadow = false })
	Kit.spot(search, COLORS.ColdLight, 90, 3, 45, true)
	Kit.tagLamp(search, site.Id)
	-- A chicane of barricades, sandbag bunkers, a timber storehouse, a cart.
	for _, spec in { { 130, -46, 0 }, { 140, -18, 0 }, { 76, -44, 30 }, { 86, 0, -30 } } do
		Kit.jersey(parent, CFrame.new(spec[1], Kit.heightAt(spec[1], spec[2]), spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0))
	end
	Kit.sandbagNest(parent, Vector3.new(84, y, -60), 8, math.rad(150), math.rad(300))
	Kit.sandbagNest(parent, Vector3.new(96, y, 6), 7, math.rad(-30), math.rad(120))
	part(parent, { Name = "OfficeContainer", Size = Vector3.new(8, 8, 20), CFrame = CFrame.new(70, y + 4, -12) * CFrame.Angles(0, math.rad(15), 0), Color = rgb(96, 74, 52), Material = M.WoodPlanks })
	Kit.car(parent, CFrame.new(120, y, 18) * CFrame.Angles(0, math.rad(-60), 0), rgb(150, 150, 140))
	Kit.floodlight(parent, Vector3.new(60, y, -66), Vector3.new(site.X, y, site.Z), site.Id, { Height = 18, Color = COLORS.Cold })
	Kit.streetLamp(parent, Vector3.new(66, y, 10), Vector3.new(site.X, y, site.Z), site.Id)
end

local function camp(parent: Instance, rng: Random)
	local site = SITES[5]
	local y = site.Y
	local c = Vector3.new(site.X, y, site.Z)
	for i, spec in { { -38, -30, 40 }, { -20, -44, 20 }, { 34, -36, -30 }, { 44, 10, -80 }, { 30, 40, -130 }, { -42, 22, 100 } } do
		local p = c + Vector3.new(spec[1], 0, spec[2])
		Kit.tent(parent, CFrame.new(p.X, Kit.heightAt(p.X, p.Z), p.Z) * CFrame.Angles(0, math.rad(spec[3]), 0), Vector3.new(9, 7, 14), if i % 2 == 0 then COLORS.Olive else COLORS.Canvas)
	end
	-- Log cabins and the long survey hut.
	for _, spec in { { 196, 214 }, { 282, 196 } } do
		Kit.building(parent, CFrame.lookAt(Vector3.new(spec[1], Kit.heightAt(spec[1], spec[2]), spec[2]), c), Vector2.new(20, 10), {
			Name = "Cabin",
			Color = rgb(108, 82, 58),
			Material = M.WoodPlanks,
			Roof = "Flat",
			RoofColor = rgb(150, 150, 140),
			Floors = 1,
			FloorHeight = 9,
			Faces = { "Front" },
			LitChance = 0.5,
			Rng = rng,
		})
	end
	local lab = Kit.building(parent, CFrame.lookAt(Vector3.new(244, Kit.heightAt(244, 92), 92), c), Vector2.new(24, 9), {
		Name = "Lab",
		Color = rgb(118, 92, 66),
		Material = M.WoodPlanks,
		Roof = "Flat",
		RoofColor = rgb(160, 160, 156),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 1,
		WindowColor = COLORS.Cold,
		Rng = rng,
	})
	Kit.wallLamp(lab, CFrame.lookAt(Vector3.new(244, y + 8, 96.6), c + Vector3.new(0, 8, 0)), site.Id, COLORS.Cold, 30)
	-- Water tower, a still, the fire bowl, crates.
	local tower = Kit.model("WaterTower", parent)
	local tx, tz = 286, 128
	local ty = Kit.heightAt(tx, tz)
	for _, dx in { -3, 3 } do
		for _, dz in { -3, 3 } do
			part(tower, { Name = "Leg", Size = Vector3.new(0.8, 16, 0.8), CFrame = CFrame.new(tx + dx, ty + 8, tz + dz), Color = TIMBER, Material = M.Wood })
		end
	end
	Kit.cylinder(tower, Vector3.new(tx, ty + 20, tz), 10, 8, { Name = "Tank", Color = rgb(92, 70, 48), Material = M.WoodPlanks })
	part(parent, { Name = "Generator", Size = Vector3.new(5, 4.4, 9), CFrame = CFrame.new(200, y + 2.2, 130) * CFrame.Angles(0, 0.5, 0), Color = rgb(110, 84, 56), Material = M.WoodPlanks })
	Kit.fireBarrel(parent, c + Vector3.new(14, 0, 30), site.Id)
	Kit.crates(parent, c + Vector3.new(-26, 0, 6), rng, 4, COLORS.Olive)
	Kit.crates(parent, c + Vector3.new(20, 0, -16), rng, 3, rgb(120, 110, 90))
	Kit.sandbags(parent, CFrame.new(c + Vector3.new(-6, 0, -40)) * CFrame.Angles(0, math.rad(10), 0), 10)
	Kit.floodlight(parent, c + Vector3.new(-50, 0, 30), c, site.Id, { Height = 16, Color = COLORS.Warm })
	Kit.lantern(parent, c + Vector3.new(30, 0, -44), site.Id)
	Kit.lantern(parent, c + Vector3.new(-30, 0, 44), site.Id)
end

local function mine(parent: Instance, rng: Random)
	local site = SITES[6]
	local y = site.Y
	-- Cut the tunnel into the cliff and frame its mouth.
	local portalZ = 320
	workspace.Terrain:FillBlock(CFrame.new(CLIFF_X + 18, y + 7, portalZ), Vector3.new(40, 14, 16), M.Air)
	local frame = Kit.model("Portal", parent)
	for _, s in { -1, 1 } do
		part(frame, { Name = "Post", Size = Vector3.new(2, 14, 2), CFrame = CFrame.new(CLIFF_X - 1, y + 7, portalZ + s * 8.5), Color = TIMBER, Material = M.Wood })
	end
	part(frame, { Name = "Lintel", Size = Vector3.new(3, 2.4, 20), CFrame = CFrame.new(CLIFF_X - 1, y + 14.6, portalZ), Color = TIMBER, Material = M.Wood })
	part(frame, { Name = "Headwall", Size = Vector3.new(4, 10, 34), CFrame = CFrame.new(CLIFF_X + 1, y + 20.6, portalZ), Color = rgb(96, 92, 84), Material = M.Limestone })
	for i = 0, 3 do
		part(frame, { Name = "Set", Size = Vector3.new(1.4, 1.4, 17), CFrame = CFrame.new(CLIFF_X + 6 + i * 8, y + 13, portalZ), Color = TIMBER, Material = M.Wood })
	end
	deco(frame, { Name = "Dark", Size = Vector3.new(0.4, 12, 15.4), CFrame = CFrame.new(CLIFF_X + 37, y + 6, portalZ), Color = rgb(8, 8, 8), Material = M.Rock })
	for _, s in { -1, 1 } do
		Kit.wallLamp(frame, CFrame.lookAt(Vector3.new(CLIFF_X - 2.2, y + 11, portalZ + s * 11), Vector3.new(site.X, y + 11, site.Z)), site.Id, COLORS.Sodium, 40)
	end
	-- Rails out of the portal with ore carts.
	for _, s in { -1.6, 1.6 } do
		deco(parent, { Name = "Rail", Size = Vector3.new(80, 0.3, 0.3), CFrame = CFrame.new(CLIFF_X - 36, y + 0.15, portalZ + s), Color = rgb(70, 60, 54), Material = M.Metal })
	end
	for i, x in { CLIFF_X - 18, CLIFF_X - 40, CLIFF_X - 66 } do
		local cart = Kit.model("OreCart", parent)
		part(cart, { Name = "Tub", Size = Vector3.new(6, 3.4, 4.2), CFrame = CFrame.new(x, y + 2.6, portalZ) * CFrame.Angles(0, 0, math.rad(if i == 3 then 12 else 0)), Color = RUST, Material = M.WoodPlanks })
		deco(cart, { Name = "Ore", Size = Vector3.new(5.4, 0.8, 3.6), CFrame = CFrame.new(x, y + 4.4, portalZ), Color = rgb(60, 56, 52), Material = M.Slate })
	end
	-- The headframe and conveyor, an ore bin, spoil heaps.
	local head = Kit.model("Headframe", parent)
	local hx, hz = 410, 262
	for _, dx in { -4, 4 } do
		for _, dz in { -4, 4 } do
			Kit.strut(head, Vector3.new(hx + dx, y, hz + dz), Vector3.new(hx + dx * 0.4, y + 40, hz + dz * 0.4), 1, rgb(96, 70, 48), M.Wood)
		end
	end
	deco(head, { Name = "Sheave", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 8, 8), CFrame = CFrame.new(hx, y + 42, hz) * CFrame.Angles(0, math.rad(90), 0), Color = rgb(70, 70, 70), Material = M.Metal })
	Kit.beam(head, Vector3.new(hx, y + 36, hz), Vector3.new(348, y + 12, 250), 2.4, rgb(80, 66, 50), M.WoodPlanks)
	part(head, { Name = "OreBin", Size = Vector3.new(14, 12, 12), CFrame = CFrame.new(344, y + 6, 250), Color = rgb(96, 76, 56), Material = M.WoodPlanks })
	for _, spec in { { 330, 382, 14 }, { 412, 376, 11 }, { 318, 282, 9 } } do
		Kit.rock(parent, Vector3.new(spec[1], Kit.heightAt(spec[1], spec[2]), spec[2]), rng, rgb(70, 66, 60), spec[3] / 7, M.Slate)
	end
	-- A timber hoist on skids, the factor's office, casks.
	local dig = Kit.model("Excavator", parent)
	local dcf = CFrame.new(342, y, 352) * CFrame.Angles(0, math.rad(-140), 0)
	for _, s in { -1, 1 } do
		part(dig, { Name = "Track", Size = Vector3.new(2.6, 3, 16), CFrame = dcf * CFrame.new(s * 4.4, 1.5, 0), Color = rgb(70, 54, 40), Material = M.Wood })
	end
	part(dig, { Name = "Body", Size = Vector3.new(9, 5, 11), CFrame = dcf * CFrame.new(0, 5.6, 1), Color = rgb(104, 78, 54), Material = M.WoodPlanks })
	deco(dig, { Name = "Boom", Size = Vector3.new(1.6, 1.6, 16), CFrame = dcf * CFrame.new(1, 10, -9) * CFrame.Angles(math.rad(30), 0, 0), Color = rgb(96, 72, 50), Material = M.Wood })
	Kit.building(parent, CFrame.lookAt(Vector3.new(312, Kit.heightAt(312, 296), 296), Vector3.new(site.X, y, site.Z)), Vector2.new(18, 9), {
		Name = "SiteOffice",
		Color = rgb(112, 88, 62),
		Material = M.WoodPlanks,
		Roof = "Flat",
		RoofColor = rgb(150, 150, 140),
		Floors = 1,
		FloorHeight = 9,
		Faces = { "Front" },
		LitChance = 0.5,
		Rng = rng,
	})
	Kit.drums(parent, Vector3.new(392, y, 352), rng, 4, rgb(110, 50, 36))
	Kit.crates(parent, Vector3.new(352, y, 292), rng, 3, COLORS.Olive)
	Kit.sandbags(parent, CFrame.new(388, y, 296) * CFrame.Angles(0, math.rad(80), 0), 8)
	Kit.floodlight(parent, Vector3.new(332, y, 266), Vector3.new(CLIFF_X, y, portalZ), site.Id, { Height = 20, Color = COLORS.Sodium })
	Kit.floodlight(parent, Vector3.new(330, y, 368), Vector3.new(site.X, y, site.Z), site.Id, { Height = 20, Color = COLORS.Sodium })
end

local function insertionPoint(parent: Instance, rng: Random)
	local y = INSERTION.Y
	jetty(parent, Vector3.new(-380, y, 452), Vector3.new(-416, y, 452), 8)
	Kit.boat(parent, CFrame.lookAt(Vector3.new(-424, WATER, 466), Vector3.new(-426, WATER, 430)), 24, rgb(70, 80, 66), rng)
	Kit.crates(parent, Vector3.new(-366, y, 430), rng, 3, COLORS.Olive)
	Kit.lantern(parent, Vector3.new(-374, y, 444), nil)
end

---------------------------------------------------------------------------------------------------

function GreenSilence.build(): Kit.Map
	local rng = Random.new(1337)
	local root = Kit.folder("Map", workspace)
	Kit.begin(root, height)
	local land = Kit.folder("Landmarks", root)
	local jungle = Kit.folder("Jungle", root)
	local edges = Kit.folder("Edges", root)

	Kit.road(ROAD, 18)
	for _, trail in TRAILS do
		Kit.road(trail, 12)
	end
	for _, site in SITES do
		Kit.keepClear(Vector3.new(site.X, site.Y, site.Z), site.Radius + 4)
	end

	local terrain = workspace.Terrain
	terrain:SetMaterialColor(M.LeafyGrass, rgb(46, 66, 38))
	terrain:SetMaterialColor(M.Grass, rgb(52, 74, 42))
	terrain:SetMaterialColor(M.Mud, rgb(62, 50, 38))
	terrain:SetMaterialColor(M.Ground, rgb(78, 64, 48))
	terrain:SetMaterialColor(M.Rock, rgb(84, 80, 72))
	terrain:SetMaterialColor(M.Slate, rgb(66, 64, 60))
	-- A slow brown-green jungle river: murky, a little reflective, small ripples.
	terrain.WaterColor = rgb(44, 52, 34)
	terrain.WaterTransparency = 0.22
	terrain.WaterReflectance = 0.45
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 5
	-- No grass blades: Terrain.Decoration and GrassLength can only be set by plugins and Open Cloud, not by
	-- game scripts (a live server refuses the write and the whole build stops).
	Kit.terrain({
		MinX = -704,
		MinZ = -640,
		MaxX = 704,
		MaxZ = 704,
		Bottom = -32,
		height = height,
		material = material,
		water = water,
		Deep = M.Rock,
	})
	-- The play area's edge: the far side of the river to the west, the bounds elsewhere.
	for i = 1, #RIVER - 1 do
		local a, b = RIVER[i], RIVER[i + 1]
		Kit.boundary(edges, Vector3.new(a.X - 24, 0, a.Y), Vector3.new(b.X - 24, 0, b.Y), 120)
	end
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X - 40, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), 400)
	Kit.boundary(edges, Vector3.new(BOUNDS.Min.X - 40, 0, BOUNDS.Max.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Max.Z), 400)
	Kit.boundary(edges, Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Min.Z), Vector3.new(BOUNDS.Max.X, 0, BOUNDS.Max.Z), 400)
	local probes = { INSERTION, LANDING_ZONE }
	for _, site in SITES do
		table.insert(probes, Vector3.new(site.X, site.Y, site.Z))
	end
	Kit.waitForTerrain(probes)

	landing(land, rng)
	village(land, rng)
	crashSite(land, rng)
	gatehouse(land, rng)
	camp(land, rng)
	mine(land, rng)
	insertionPoint(land, rng)

	-- The jungle: broadleaf trees, palms near the river, ferns; kept off the roads and the sites.
	local min, max = Vector2.new(-460, -460), Vector2.new(560, 520)
	local function free(x: number, z: number, h: number): boolean
		if h < WATER + 1 or Kit.roadDistance(x, z) < 5 or siteAt(x, z, 8) then
			return false
		end
		if (Vector3.new(x, 0, z) - Vector3.new(LANDING_ZONE.X, 0, LANDING_ZONE.Z)).Magnitude < 36 then
			return false
		end
		if math.abs(x - FENCE_X) < 6 then
			return false
		end
		return Kit.slopeAt(x, z) < 1.2 and Kit.footprintFree(CFrame.new(x, h, z), 3, 3, 1)
	end
	Kit.scatter(rng, min, max, 470, 12, function(x, z, h)
		if not free(x, z, h) then
			return false
		end
		local _, near = nearShaper(x, z)
		return near > 0.15 or rng:NextNumber() < 0.35
	end, function(p)
		if math.abs(p.X - riverX(p.Z)) < 90 and rng:NextNumber() < 0.6 then
			Kit.palm(jungle, p - Vector3.new(0, 0.4, 0), rng)
		else
			Kit.jungleTree(jungle, p - Vector3.new(0, 0.6, 0), rng)
		end
	end)
	Kit.scatter(rng, min, max, 240, 7, function(x, z, h)
		if not free(x, z, h) then
			return false
		end
		local _, near = nearShaper(x, z)
		return near > 0.35
	end, function(p)
		Kit.fern(jungle, p, rng)
	end)
	Kit.scatter(rng, min, max, 30, 24, free, function(p)
		Kit.rock(jungle, p, rng, rgb(80, 76, 68), rng:NextNumber(0.8, 1.6))
	end)

	-- Weather: drifting spores, thicker at the sites.
	local areas: { StageLighting.WeatherArea } = {}
	for _, site in SITES do
		table.insert(areas, { Center = Vector3.new(site.X, site.Y, site.Z), Half = 90, Density = 1.2 })
	end
	for i = 1, #ROAD - 1, 3 do
		local p = (ROAD[i] + ROAD[i + 1]) / 2
		table.insert(areas, { Center = p, Half = 70, Density = 0.6 })
	end
	table.insert(areas, { Center = LANDING_ZONE, Half = 50, Density = 1 })
	StageLighting.weather(root, "Spores", areas)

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
					return p.Y > WATER + 1 and math.abs(p.X - riverX(p.Z)) > 30 and math.abs(p.Y - center.Y) < 30 and p.X < CLIFF_X - 4
				end,
			}),
		}
		if act == 6 then
			site.Pustules = Kit.pustules(beacon, spec.Radius)
		end
		table.insert(sites, site)
	end

	local insertY = Kit.groundAt(INSERTION.X, INSERTION.Z) or INSERTION.Y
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
	for _, spot in { Vector3.new(-262, 4, -40), Vector3.new(62, 13, -60), Vector3.new(212, 17, 90), Vector3.new(300, 22, 230) } do
		local cf = Kit.supplySpot(spot.X, spot.Z)
		if cf then
			table.insert(supply, cf)
		end
	end

	local noteFolder = Kit.folder("NoteSpots", root)
	local notes = {}
	for _, spec in {
		{ "GS01", "Landing", Vector3.new(-344, 2, 210), 0.6, "Table" },
		{ "GS02", "Landing", Vector3.new(-292, 2, 272), 1.5, "Drum" },
		{ "GS03", "Village", Vector3.new(-318, 2, -8), 0.2, "Crate" },
		{ "GS04", "Village", Vector3.new(-364, 2, 60), 2.2, "Table" },
		{ "GS05", "Crash", Vector3.new(-96, 10, -70), 0.9, "Crate" },
		{ "GS06", "Gatehouse", Vector3.new(100, 14, 22), 2.0, "Crate" },
		{ "GS07", "Gatehouse", Vector3.new(128, 14, -60), 0.3, "Table" },
		{ "GS08", "Camp", Vector3.new(210, 18, 140), 1.0, "Table" },
		{ "GS09", "Camp", Vector3.new(256, 18, 184), 2.4, "Crate" },
		{ "GS10", "Mine", Vector3.new(360, 28, 290), 0.4, "Table" },
	} do
		table.insert(notes, { Id = spec[1], Site = spec[2], CFrame = Kit.noteSpot(noteFolder, spec[3], spec[4], spec[5]) })
	end

	local lzY = Kit.groundAt(LANDING_ZONE.X, LANDING_ZONE.Z) or LANDING_ZONE.Y
	local lz = Vector3.new(LANDING_ZONE.X, lzY + 0.1, LANDING_ZONE.Z)
	Kit.helipad(land, lz, 18)
	Kit.windsock(land, lz + Vector3.new(-30, 0, 14))
	local radioAt = lz + Vector3.new(26, 0, -16)
	radioAt = Vector3.new(radioAt.X, Kit.groundAt(radioAt.X, radioAt.Z) or radioAt.Y, radioAt.Z)
	Kit.sandbagNest(land, radioAt, 5, math.rad(0), math.rad(180))
	Kit.lantern(land, radioAt + Vector3.new(5, 0, 5), nil)
	local hover = lz + Vector3.new(0, 40, 0)
	local evac: Kit.Evac = {
		Radio = CFrame.lookAt(radioAt, lz),
		LandingZone = lz,
		Radius = 18,
		Vehicle = "Chopper",
		Approach = {
			CFrame.lookAt(lz + Vector3.new(-700, 200, 300), lz + Vector3.new(-350, 140, 160)),
			CFrame.lookAt(lz + Vector3.new(-350, 140, 160), lz + Vector3.new(-90, 60, 40)),
			CFrame.lookAt(lz + Vector3.new(-90, 60, 40), hover),
			CFrame.lookAt(hover, hover + Vector3.new(1, 0, -0.3)),
			CFrame.lookAt(lz + Vector3.new(0, 0.3, 0), lz + Vector3.new(1, 0.3, -0.3)),
		},
	}

	local zones = {}
	for _, site in SITES do
		table.insert(zones, { Center = Vector3.new(site.X, site.Y, site.Z), Radius = site.Radius })
	end
	local roam = Kit.roamSpawns(BOUNDS, zones, 90, function(p: Vector3): boolean
		return p.Y > WATER + 1 and math.abs(p.X - riverX(p.Z)) > 30 and p.Y < 80 and p.X < CLIFF_X - 4 and Kit.roadDistance(p.X, p.Z) < 60
	end)

	local function route(fromIndex: number, toIndex: number): { Vector3 }
		local list = {}
		for i = fromIndex, toIndex do
			table.insert(list, ROAD[i])
		end
		return list
	end
	local routes = { route(2, 4), route(4, 7), route(7, 10), route(10, 13), route(13, 17), route(17, 20), route(20, 22) }

	-- Rune stones and banners round every wardfire (docs/FANTASY.md), clear of what the samplers placed.
	Kit.dressSites(root, sites, supply, playerSpawns, notes, evac)

	Kit.cleanup()
	return {
		Folder = root,
		CampaignId = GreenSilence.Id,
		DisplayName = GreenSilence.DisplayName,
		PlayerSpawns = playerSpawns,
		Sites = sites,
		SupplySites = supply,
		Evac = evac,
		Notes = notes,
		RoamSpawns = roam,
		Bounds = BOUNDS,
		Water = nil,
		Lighting = GreenSilence.Lighting,
		Insertion = insertion,
		Routes = routes,
	}
end

return GreenSilence
