-- Relay Station: a snowbound mountain comms station at dusk. The core stands on a walled plateau above
-- the snowfield, with three ways up:
--   North: a winding canyon between high rock walls, then a steep ramp up to the north gate.
--   East:  across a high shelf and over a long bridge spanning the frozen gorge.
--   West:  a switchback road climbing the plateau's flank in three legs.
-- The extraction chopper lands on the ridge to the south, up the ramp behind the south gate.
local Kit = require(script.Parent.Kit)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local COLORS = Kit.COLORS
local part, deco = Kit.part, Kit.deco

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local RelayStation = {
	Id = "RelayStation",
	DisplayName = "Relay Station",
	Description = "A snowy mountain relay on a plateau. A canyon, a bridge and a switchback climb.",
	Lighting = {
		Start = {
			ClockTime = 17.9,
			Brightness = 2.1,
			ExposureCompensation = -0.05,
			Ambient = rgb(70, 76, 96),
			OutdoorAmbient = rgb(126, 136, 166),
			EnvironmentDiffuseScale = 0.65,
			EnvironmentSpecularScale = 0.6,
			ShadowSoftness = 0.3,
			Atmosphere = { Density = 0.34, Offset = 0.1, Color = rgb(190, 200, 226), Decay = rgb(110, 120, 160), Glare = 0.4, Haze = 1.6 },
			ColorCorrection = { TintColor = rgb(232, 238, 255), Contrast = 0.1, Saturation = -0.06, Brightness = 0 },
			Bloom = { Intensity = 0.7, Size = 24, Threshold = 1.25 },
			SunRays = { Intensity = 0.08, Spread = 0.6 },
			Clouds = { Cover = 0.6, Density = 0.45, Color = rgb(200, 206, 232) },
		} :: StageLighting.Preset,
		End = {
			ClockTime = 21.6,
			Brightness = 1.7,
			ExposureCompensation = 0.2,
			Ambient = rgb(40, 50, 72),
			OutdoorAmbient = rgb(80, 98, 136),
			EnvironmentDiffuseScale = 0.55,
			EnvironmentSpecularScale = 0.6,
			ShadowSoftness = 0.35,
			Atmosphere = { Density = 0.4, Offset = 0.14, Color = rgb(100, 126, 166), Decay = rgb(40, 56, 90), Glare = 0.1, Haze = 2 },
			ColorCorrection = { TintColor = rgb(206, 224, 255), Contrast = 0.14, Saturation = -0.08, Brightness = 0.02 },
			Bloom = { Intensity = 1, Size = 28, Threshold = 1 },
			SunRays = { Intensity = 0.02, Spread = 0.4 },
			Clouds = { Cover = 0.75, Density = 0.55, Color = rgb(80, 92, 120) },
		} :: StageLighting.Preset,
	},
}

local LOW = -20 -- the snowfield; the plateau top is at 0
local RIDGE = 12 -- the extraction ridge
local PLATEAU_R = 80
local WALL_R = 76

local SNOW = rgb(226, 232, 242)
local ROCK = rgb(88, 94, 106)
local ROCK_DARK = rgb(64, 70, 82)
local CONCRETE = rgb(164, 170, 178)
local COLD = rgb(185, 220, 255)
local WARM = rgb(255, 206, 150)
local PATH = rgb(196, 204, 218)

---------------------------------------------------------------------------------------------------
-- Terrain pieces

-- A solid block of mountain from `bottom` up to `top` over the rectangle x0..x1, z0..z1, snow on top.
local function mass(parent: Instance, x0: number, x1: number, z0: number, z1: number, bottom: number, top: number, name: string?): Part
	local block = part(parent, {
		Name = name or "Rock",
		Size = Vector3.new(x1 - x0, top - bottom, z1 - z0),
		CFrame = CFrame.new((x0 + x1) / 2, (bottom + top) / 2, (z0 + z1) / 2),
		Color = ROCK,
		Material = Enum.Material.Slate,
	})
	deco(parent, {
		Name = "SnowCap",
		Size = Vector3.new(x1 - x0 + 0.2, 0.3, z1 - z0 + 0.2),
		CFrame = CFrame.new((x0 + x1) / 2, top + 0.05, (z0 + z1) / 2),
		Color = SNOW,
		Material = Enum.Material.Snow,
	})
	return block
end

-- A rough rock wall along a→b (ground points), `thickness` thick, from `bottom` to `top`, snow on top.
local function rockWall(parent: Instance, a: Vector3, b: Vector3, thickness: number, bottom: number, top: number, rng: Random)
	local mid = (a + b) / 2
	local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	local cf = CFrame.lookAt(Vector3.new(mid.X, (bottom + top) / 2, mid.Z), Vector3.new(b.X, (bottom + top) / 2, b.Z))
	local height = top - bottom
	part(parent, { Name = "CanyonWall", Size = Vector3.new(thickness, height, length), CFrame = cf, Color = ROCK, Material = Enum.Material.Slate })
	deco(parent, { Name = "SnowCap", Size = Vector3.new(thickness + 0.4, 0.6, length), CFrame = cf * CFrame.new(0, height / 2 + 0.2, 0), Color = SNOW, Material = Enum.Material.Snow })
	-- Slabs leaning out of both faces (at most ~3 studs) so the walls read as broken rock. They stay
	-- clear of the wall's ends, where it meets the next wall at a bend.
	for _, face in { -1, 1 } do
		local along = -length / 2 + 14
		while along < length / 2 - 20 do
			local slab = math.min(rng:NextNumber(10, 22), length / 2 - 14 - along)
			local slabHeight = height * rng:NextNumber(0.45, 0.95)
			part(parent, {
				Name = "RockFace",
				Size = Vector3.new(3, slabHeight, slab),
				CFrame = cf
					* CFrame.new(face * (thickness / 2 - 0.2), -height / 2 + slabHeight / 2, along + slab / 2)
					* CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), math.rad(rng:NextNumber(-5, 5)), math.rad(face * rng:NextNumber(0, 7))),
				Color = if rng:NextNumber() < 0.5 then ROCK_DARK else rgb(78, 84, 96),
				Material = Enum.Material.Slate,
			})
			along += slab * rng:NextNumber(0.8, 1.1)
		end
	end
	-- Lumps on top for a broken skyline.
	for _ = 1, math.max(1, math.floor(length / 24)) do
		local along = rng:NextNumber(-length / 2 + 4, length / 2 - 4)
		local size = rng:NextNumber(8, 14)
		local lump = cf * CFrame.new(rng:NextNumber(-2, 2), (top - bottom) / 2 + size * 0.2, along) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.3, 0.3))
		deco(parent, { Name = "RockLump", Size = Vector3.new(size, size * 0.7, size * 1.2), CFrame = lump, Color = ROCK_DARK, Material = Enum.Material.Slate })
		deco(parent, { Name = "SnowLump", Shape = Enum.PartType.Ball, Size = Vector3.new(size * 0.9, size * 0.3, size * 1.1), CFrame = lump * CFrame.new(0, size * 0.32, 0), Color = SNOW, Material = Enum.Material.Snow })
	end
end

-- A walkable slope from `from` to `to` (`width` wide), on a block of rock down to the snowfield.
local function slope(parent: Instance, from: Vector3, to: Vector3, width: number)
	local low = if from.Y < to.Y then from else to
	Kit.ramp(parent, from, to, width, { Color = SNOW, Material = Enum.Material.Snow })
	if low.Y > LOW + 0.05 then
		local a, b = Vector3.new(from.X, 0, from.Z), Vector3.new(to.X, 0, to.Z)
		local y = (low.Y + LOW) / 2
		part(parent, {
			Name = "SlopeBase",
			Size = Vector3.new(width, low.Y - LOW, (b - a).Magnitude),
			CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0)),
			Color = ROCK,
			Material = Enum.Material.Slate,
		})
	end
end

local function pine(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Pine"
	local scale = rng:NextNumber(0.8, 1.5)
	local green = Color3.fromHSV(rng:NextNumber(0.36, 0.44), 0.45, rng:NextNumber(0.16, 0.24))
	Kit.cylinder(model, position + Vector3.new(0, 3 * scale, 0), 1.3 * scale, 6 * scale, { Name = "Trunk", Color = rgb(60, 46, 38), Material = Enum.Material.Wood })
	for tier = 0, 3 do
		local diameter = (10 - tier * 2.4) * scale
		local y = (4.5 + tier * 3) * scale
		Kit.cylinder(model, position + Vector3.new(0, y, 0), diameter, 3.6 * scale, {
			Name = "Needles",
			Color = green:Lerp(SNOW, tier * 0.06),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CanQuery = false,
		})
	end
	Kit.cylinder(model, position + Vector3.new(0, 6.5 * scale, 0), 8.2 * scale, 0.4 * scale, { Name = "Snow", Color = SNOW, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false })
	deco(model, { Name = "Tip", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6 * scale, CFrame = CFrame.new(position + Vector3.new(0, 15 * scale, 0)), Color = SNOW, Material = Enum.Material.Snow })
	model.Parent = parent
end

local function snowRock(parent: Instance, position: Vector3, rng: Random)
	local rock = Kit.rock(parent, position, rng, ROCK_DARK, rng:NextNumber(1, 1.8))
	deco(parent, {
		Name = "SnowDrift",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(rock.Size.X * 0.9, rock.Size.Y * 0.35, rock.Size.Z * 0.9),
		CFrame = CFrame.new(rock.Position + Vector3.new(0, rock.Size.Y * 0.4, 0)),
		Color = SNOW,
		Material = Enum.Material.Snow,
	})
end

local function coldLamp(parent: Instance, position: Vector3)
	Kit.lightPost(parent, position, COLD)
end

---------------------------------------------------------------------------------------------------
-- Station pieces

-- Plateau wall segment along the chord between angles a and b (radians) on the wall circle.
local function wallChord(parent: Instance, a: number, b: number)
	local p = Vector3.new(math.cos(a) * WALL_R, 0, math.sin(a) * WALL_R)
	local q = Vector3.new(math.cos(b) * WALL_R, 0, math.sin(b) * WALL_R)
	local mid = (p + q) / 2
	local length = (q - p).Magnitude + 1.5
	local cf = CFrame.lookAt(mid + Vector3.new(0, 5, 0), q + Vector3.new(0, 5, 0))
	part(parent, { Name = "Wall", Size = Vector3.new(3, 10, length), CFrame = cf, Color = CONCRETE, Material = Enum.Material.Concrete })
	deco(parent, { Name = "WallSnow", Size = Vector3.new(3.4, 0.5, length), CFrame = cf * CFrame.new(0, 5.2, 0), Color = SNOW, Material = Enum.Material.Snow })
	for _, side in { -1, 1 } do
		deco(parent, { Name = "WallStrip", Size = Vector3.new(0.15, 0.3, length - 2), CFrame = cf * CFrame.new(side * 1.56, -1.5, 0), Color = COLORS.Teal, Material = Enum.Material.Neon })
	end
end

-- Gate frame in the gap of the wall circle at `angle`: two pillars and a lintel with lamps.
local function wallGate(parent: Instance, angle: number, height: number)
	local half = math.sin(math.rad(11.25)) * WALL_R
	local radius = WALL_R * math.cos(math.rad(11.25))
	local center = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
	local cf = CFrame.lookAt(center, center * 2) -- facing out
	for _, side in { -1, 1 } do
		local pillar = cf * CFrame.new(side * (half + 1.4), height / 2, 0)
		part(parent, { Name = "GatePillar", Size = Vector3.new(3.2, height, 4), CFrame = pillar, Color = rgb(60, 66, 78), Material = Enum.Material.Metal })
		for i = 0, 2 do
			deco(parent, {
				Name = "HazardStripe",
				Size = Vector3.new(3.3, 0.8, 4.1),
				CFrame = pillar * CFrame.new(0, -height / 2 + 1 + i * 1.6, 0),
				Color = if i % 2 == 0 then COLORS.Hazard else rgb(40, 44, 52),
			})
		end
		local lamp = deco(parent, { Name = "GateLamp", Size = Vector3.new(0.9, 0.9, 0.9), CFrame = pillar * CFrame.new(0, height / 2 + 0.6, 0), Color = COLD, Material = Enum.Material.Neon })
		Kit.light(lamp, COLD, 20, 1.1)
	end
	deco(parent, { Name = "Lintel", Size = Vector3.new(half * 2 + 6, 2.4, 4), CFrame = cf * CFrame.new(0, height + 1.2, 0), Color = rgb(60, 66, 78), Material = Enum.Material.Metal })
	deco(parent, { Name = "LintelStrip", Size = Vector3.new(half * 2 + 5, 0.3, 4.1), CFrame = cf * CFrame.new(0, height + 0.1, 0), Color = COLORS.Teal, Material = Enum.Material.Neon })
end

local function satelliteDish(parent: Instance, position: Vector3, facing: number, size: number)
	local model = Instance.new("Model")
	model.Name = "SatelliteDish"
	part(model, { Name = "DishBase", Size = Vector3.new(size * 0.35, size * 0.5, size * 0.35), CFrame = CFrame.new(position + Vector3.new(0, size * 0.25, 0)), Color = CONCRETE, Material = Enum.Material.Concrete })
	local hub = CFrame.new(position + Vector3.new(0, size * 0.62, 0)) * CFrame.Angles(0, math.rad(facing), 0) * CFrame.Angles(math.rad(35), 0, 0)
	deco(model, { Name = "DishMount", Size = Vector3.new(size * 0.18, size * 0.18, size * 0.3), CFrame = hub, Color = rgb(90, 96, 108), Material = Enum.Material.Metal })
	-- The dish is a thin disc (a cylinder lies along its X axis, turned to face the hub's front).
	deco(model, { Name = "Dish", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size * 0.06, size, size), CFrame = hub * CFrame.new(0, 0, -size * 0.12) * CFrame.Angles(0, math.rad(90), 0), Color = rgb(222, 226, 232), Material = Enum.Material.SmoothPlastic })
	deco(model, { Name = "DishRim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size * 0.03, size * 1.03, size * 1.03), CFrame = hub * CFrame.new(0, 0, -size * 0.1) * CFrame.Angles(0, math.rad(90), 0), Color = rgb(120, 126, 136), Material = Enum.Material.Metal })
	local tip = (hub * CFrame.new(0, 0, -size * 0.55)).Position
	Kit.beam(model, (hub * CFrame.new(0, size * 0.4, -size * 0.12)).Position, tip, 0.3, rgb(120, 126, 136))
	Kit.beam(model, (hub * CFrame.new(0, -size * 0.4, -size * 0.12)).Position, tip, 0.3, rgb(120, 126, 136))
	local feed = deco(model, { Name = "Feed", Shape = Enum.PartType.Ball, Size = Vector3.one * size * 0.08, CFrame = CFrame.new(tip), Color = COLORS.Teal, Material = Enum.Material.Neon })
	Kit.light(feed, COLORS.Teal, 12, 0.8)
	model.Parent = parent
end

-- A lattice radio mast with red aircraft-warning lights and guy wires.
local function radioMast(parent: Instance, position: Vector3, height: number, guyAngle: number?)
	local model = Instance.new("Model")
	model.Name = "RadioMast"
	local w = 2.6
	local steel = rgb(170, 176, 186)
	local corners = { Vector3.new(-w, 0, -w), Vector3.new(w, 0, -w), Vector3.new(w, 0, w), Vector3.new(-w, 0, w) }
	for _, corner in corners do
		local leg = Kit.beam(model, position + corner, position + corner * 0.35 + Vector3.new(0, height, 0), 0.45, steel)
		leg.CanCollide = true
		leg.CanQuery = true
	end
	for level = 1, math.floor(height / 10) do
		local y = level * 10
		local shrink = 1 - 0.65 * (y / height)
		local ring = {}
		for _, corner in corners do
			table.insert(ring, position + corner * shrink + Vector3.new(0, y, 0))
		end
		for i = 1, 4 do
			Kit.beam(model, ring[i], ring[i % 4 + 1], 0.25, steel)
		end
		if level % 2 == 0 then
			local warning = deco(model, { Name = "WarningLight", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.8, CFrame = CFrame.new(position + Vector3.new(w * shrink + 0.4, y, 0)), Color = COLORS.Warning, Material = Enum.Material.Neon })
			if level % 4 == 0 then
				Kit.light(warning, COLORS.Warning, 10, 0.9)
			end
		end
	end
	local beacon = deco(model, { Name = "Beacon", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.4, CFrame = CFrame.new(position + Vector3.new(0, height + 0.8, 0)), Color = COLORS.Warning, Material = Enum.Material.Neon })
	Kit.light(beacon, COLORS.Warning, 16, 1.2)
	local base = guyAngle or 0
	for _, angle in { base, base + 120, base + 240 } do
		local rad = math.rad(angle)
		local reach = math.min(height * 0.45, 24)
		Kit.beam(model, position + Vector3.new(0, height * 0.7, 0), position + Vector3.new(math.cos(rad) * reach, 0.2, math.sin(rad) * reach), 0.12, rgb(60, 64, 70))
	end
	model.Parent = parent
end

-- A prefab station building with lit windows and a lamp over its door (the door on its -Z face).
local function hut(parent: Instance, center: Vector3, size: Vector3, yaw: number)
	local model = Instance.new("Model")
	model.Name = "StationHut"
	local cf = CFrame.new(center) * CFrame.Angles(0, math.rad(yaw), 0)
	part(model, { Name = "Hut", Size = size, CFrame = cf * CFrame.new(0, size.Y / 2, 0), Color = rgb(196, 200, 206), Material = Enum.Material.Metal })
	deco(model, { Name = "HutRoof", Size = Vector3.new(size.X + 1.2, 0.8, size.Z + 1.2), CFrame = cf * CFrame.new(0, size.Y + 0.4, 0), Color = SNOW, Material = Enum.Material.Snow })
	deco(model, { Name = "HutBand", Size = Vector3.new(size.X + 0.1, 0.8, size.Z + 0.1), CFrame = cf * CFrame.new(0, 1.2, 0), Color = rgb(200, 80, 50), Material = Enum.Material.Metal })
	deco(model, { Name = "Windows", Size = Vector3.new(size.X - 4, 1.8, size.Z + 0.12), CFrame = cf * CFrame.new(0, size.Y * 0.6, 0), Color = WARM, Material = Enum.Material.Neon, Transparency = 0.2 })
	deco(model, { Name = "Door", Size = Vector3.new(3.4, 6.5, 0.2), CFrame = cf * CFrame.new(-size.X / 4, 3.25, -size.Z / 2 - 0.1), Color = rgb(70, 76, 88), Material = Enum.Material.Metal })
	local lamp = deco(model, { Name = "DoorLamp", Size = Vector3.new(1.6, 0.4, 0.8), CFrame = cf * CFrame.new(-size.X / 4, 7.2, -size.Z / 2 - 0.4), Color = WARM, Material = Enum.Material.Neon })
	Kit.light(lamp, WARM, 20, 1.1)
	for i, x in { -size.X / 3, size.X / 3 } do
		deco(model, { Name = "Aerial", Size = Vector3.new(0.25, 5 + i * 2, 0.25), CFrame = cf * CFrame.new(x, size.Y + 2.5 + i, size.Z / 4), Color = rgb(150, 156, 166), Material = Enum.Material.Metal })
	end
	model.Parent = parent
end

local function fuelTank(parent: Instance, position: Vector3, yaw: number)
	local cf = CFrame.new(position + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, math.rad(yaw), 0)
	part(parent, { Name = "FuelTank", Shape = Enum.PartType.Cylinder, Size = Vector3.new(14, 5.6, 5.6), CFrame = cf, Color = rgb(206, 208, 212), Material = Enum.Material.Metal })
	for _, x in { -4, 4 } do
		deco(parent, { Name = "TankBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 5.8, 5.8), CFrame = cf * CFrame.new(x, 0, 0), Color = rgb(200, 80, 50), Material = Enum.Material.Metal })
		deco(parent, { Name = "TankSaddle", Size = Vector3.new(1, 1.4, 5), CFrame = cf * CFrame.new(x * 1.1, -2.6, 0), Color = rgb(70, 74, 82), Material = Enum.Material.Metal })
	end
end

---------------------------------------------------------------------------------------------------

function RelayStation.build(): Kit.Map
	local rng = Random.new(4471)
	local root = Kit.folder("Map", workspace)
	local land = Kit.folder("Terrain", root)
	local station = Kit.folder("Station", root)
	local wild = Kit.folder("Wilds", root)
	Kit.worldFolders()

	-- The snowfield and the boundary.
	Kit.ground(land, Vector3.new(0, LOW, 0), Vector2.new(820, 820), SNOW, Enum.Material.Snow)
	Kit.boundary(land, 410, LOW - 10, 150)

	local h1, h2 = LOW + 20 / 3, LOW + 40 / 3
	local lanes: { Kit.Lane } = {
		{
			Name = "North",
			Points = {
				Vector3.new(0, LOW, -340),
				Vector3.new(-22, LOW, -268),
				Vector3.new(18, LOW, -205),
				Vector3.new(0, LOW, -160),
				Vector3.new(0, 0, -104),
				Vector3.new(0, 0, -58),
				Vector3.new(0, 0, -28),
			},
		},
		{
			Name = "East",
			Points = { Vector3.new(340, 0, -24), Vector3.new(262, 0, 16), Vector3.new(196, 0, 0), Vector3.new(116, 0, 0), Vector3.new(62, 0, 0), Vector3.new(30, 0, 0) },
		},
		{
			Name = "West",
			Points = {
				Vector3.new(-262, LOW, 50),
				Vector3.new(-198, LOW, 78),
				Vector3.new(-160, LOW, 74),
				Vector3.new(-160, h1, 0),
				Vector3.new(-128, h1, 0),
				Vector3.new(-128, h2, 60),
				Vector3.new(-96, h2, 60),
				Vector3.new(-96, 0, 0),
				Vector3.new(-60, 0, 0),
				Vector3.new(-30, 0, 0),
			},
		},
	}

	-- The plateau: a rock drum with the station deck on top, walled, with four gates.
	Kit.cylinder(land, Vector3.new(0, LOW / 2, 0), PLATEAU_R * 2, -LOW, { Name = "Plateau", Color = ROCK, Material = Enum.Material.Slate })
	Kit.cylinder(land, Vector3.new(0, 0.05, 0), PLATEAU_R * 2 - 0.4, 0.2, { Name = "PlateauSnow", Color = SNOW, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false })
	Kit.cylinder(station, Vector3.new(0, 0.12, 0), 122, 0.2, { Name = "Deck", Color = rgb(70, 76, 88), Material = Enum.Material.DiamondPlate, CanCollide = false, CanQuery = false })
	for i = -2, 2 do
		deco(station, { Name = "Seam", Size = Vector3.new(0.3, 0.05, 118), CFrame = CFrame.new(i * 22, 0.24, 0), Color = rgb(44, 48, 56) })
		deco(station, { Name = "Seam", Size = Vector3.new(118, 0.05, 0.3), CFrame = CFrame.new(0, 0.24, i * 22), Color = rgb(44, 48, 56) })
	end
	for k = 0, 15 do
		if k % 4 ~= 0 then
			local angle = math.rad(k * 22.5)
			wallChord(station, angle - math.rad(11.25), angle + math.rad(11.25))
		end
	end
	for _, angle in { 0, 90, 180, 270 } do
		wallGate(station, math.rad(angle), if angle == 90 then 17 else 12)
	end
	-- A rocky skirt round the drum's rim.
	for k = 0, 23 do
		local angle = math.rad(k * 15 + rng:NextNumber(-4, 4))
		local position = Vector3.new(math.cos(angle) * (PLATEAU_R + 2), LOW + 5, math.sin(angle) * (PLATEAU_R + 2))
		local size = rng:NextNumber(14, 22)
		deco(land, {
			Name = "Cliff",
			Size = Vector3.new(size, -LOW * rng:NextNumber(0.55, 0.85), size * 0.6),
			CFrame = CFrame.lookAt(position, Vector3.new(0, LOW + 5, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, math.rad(rng:NextNumber(-6, 6))),
			Color = if k % 2 == 0 then ROCK else ROCK_DARK,
			Material = Enum.Material.Slate,
		})
	end
	local gapWidth = 2 * math.sin(math.rad(11.25)) * WALL_R
	local gateZ = WALL_R * math.cos(math.rad(11.25))
	local southGate, openSouthGate, closeSouthGate = Kit.extractionGate(station, CFrame.new(0, 8, gateZ), gapWidth + 0.5, 16)

	-- North: the canyon floor on the snowfield between high walls, then the ramp up to the north gate.
	local canyon = lanes[1].Points
	local floorPath = { canyon[1] + Vector3.new(0, 0, -30), canyon[2], canyon[3], canyon[4], Vector3.new(0, LOW, -74) }
	for i = 1, #floorPath - 1 do
		local a, b = floorPath[i], floorPath[i + 1]
		local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		-- The walls along the ramp stand only a little above the plateau, so they don't wall in the base.
		local lastLeg = i == #floorPath - 1
		for _, s in { -1, 1 } do
			rockWall(wild, a + side * s * 28, b + side * s * 28, 20, LOW, if lastLeg then rng:NextNumber(5, 9) else 24 + rng:NextNumber(-6, 8), rng)
		end
		if i < #floorPath - 1 then
			-- A pillar on each side of the bend fills the gap between the two walls.
			local c = floorPath[i + 2]
			local nextDir = Vector3.new(c.X - b.X, 0, c.Z - b.Z).Unit
			local average = dir + nextDir
			local normal = Vector3.new(-average.Z, 0, average.X).Unit
			for _, s in { -1, 1 } do
				local center = b + normal * s * 31
				part(wild, {
					Name = "CanyonPillar",
					Size = Vector3.new(22, 46, 22),
					CFrame = CFrame.lookAt(Vector3.new(center.X, LOW + 23, center.Z), Vector3.new(b.X, LOW + 23, b.Z)),
					Color = ROCK_DARK,
					Material = Enum.Material.Slate,
				})
			end
		end
	end
	slope(wild, Vector3.new(0, LOW, -160), Vector3.new(0, 0, -104), 32)
	mass(wild, -16, 16, -106, -74, LOW, 0, "NorthLanding")
	for i = 1, 3 do
		Kit.trail(land, canyon[i], canyon[i + 1], 16, PATH, Enum.Material.Snow, LOW)
	end
	-- Lamps against the canyon walls, alternating sides.
	for i = 1, 3 do
		local a, b = canyon[i], canyon[i + 1]
		local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		coldLamp(wild, Vector3.new((a.X + b.X) / 2, LOW, (a.Z + b.Z) / 2) + side * (if i % 2 == 0 then 16 else -16))
	end
	coldLamp(wild, Vector3.new(-13, 0, -92))
	coldLamp(wild, Vector3.new(13, 0, -92))

	-- East: the high shelf, the bridge over the frozen gorge and the causeway to the east gate.
	mass(wild, 194, 410, -84, 84, LOW, 0, "EastShelf")
	mass(wild, 70, 122, -18, 18, LOW, 0, "Causeway")
	deco(land, { Name = "FrozenRiver", Size = Vector3.new(34, 0.2, 534), CFrame = CFrame.new(158, LOW + 0.1, -133), Color = rgb(170, 210, 230), Material = Enum.Material.Ice, Reflectance = 0.2 })
	do
		local x0, x1 = 118, 198
		local length = x1 - x0
		local mid = (x0 + x1) / 2
		local steel = rgb(150, 70, 50)
		part(wild, { Name = "BridgeDeck", Size = Vector3.new(length, 1.6, 26), CFrame = CFrame.new(mid, -0.8, 0), Color = rgb(72, 76, 86), Material = Enum.Material.DiamondPlate })
		for _, z in { -12.8, 12.8 } do
			part(wild, { Name = "BridgeRail", Size = Vector3.new(length, 0.4, 0.4), CFrame = CFrame.new(mid, 3.4, z), Color = rgb(160, 168, 180), Material = Enum.Material.Metal })
			part(wild, { Name = "BridgeRailing", Size = Vector3.new(length, 3.6, 0.2), CFrame = CFrame.new(mid, 1.8, z), Color = rgb(120, 126, 136), Material = Enum.Material.DiamondPlate, Transparency = 0.6 })
			deco(wild, { Name = "BridgeGirder", Size = Vector3.new(length, 3, 1.4), CFrame = CFrame.new(mid, -3, z * 0.9), Color = steel, Material = Enum.Material.Metal })
			deco(wild, { Name = "BridgeStrip", Size = Vector3.new(length, 0.25, 0.3), CFrame = CFrame.new(mid, 0.1, z * 0.97), Color = COLORS.Teal, Material = Enum.Material.Neon })
			-- An arch under each side, from the gorge walls up to the deck.
			local previous: Vector3? = nil
			for i = 0, 8 do
				local t = i / 8
				local x = x0 + t * length
				local point = Vector3.new(x, -4.5 - (1 - math.sin(t * math.pi)) * 15, z * 0.9)
				if previous then
					Kit.beam(wild, previous, point, 1.6, steel)
					Kit.beam(wild, point, Vector3.new(x, -4.5, z * 0.9), 0.6, steel)
				end
				previous = point
			end
		end
		for _, x in { x0 + 10, mid, x1 - 10 } do
			for _, z in { -11.6, 11.6 } do
				local lamp = deco(wild, { Name = "BridgeLamp", Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(x, 4, z), Color = COLD, Material = Enum.Material.Neon })
				if z > 0 then
					Kit.light(lamp, COLD, 24, 1.1)
				end
			end
		end
	end
	for _, z in { -14, 14 } do
		coldLamp(wild, Vector3.new(96, 0, z))
		coldLamp(wild, Vector3.new(214, 0, z * 1.6))
	end
	Kit.trail(wild, lanes[2].Points[1], lanes[2].Points[2], 16, PATH, Enum.Material.Snow, 0)
	Kit.trail(wild, lanes[2].Points[2], lanes[2].Points[3], 16, PATH, Enum.Material.Snow, 0)

	-- West: the switchback. Three sloped legs joined by flat hairpins, retaining walls between them.
	slope(wild, Vector3.new(-160, LOW, 60), Vector3.new(-160, h1, 12), 24)
	mass(wild, -172, -116, -12, 12, LOW, h1, "Hairpin")
	slope(wild, Vector3.new(-128, h1, 12), Vector3.new(-128, h2, 48), 24)
	mass(wild, -140, -84, 48, 72, LOW, h2, "Hairpin")
	slope(wild, Vector3.new(-96, h2, 48), Vector3.new(-96, 0, 12), 24)
	mass(wild, -108, -70, -12, 12, LOW, 0, "WestLanding")
	mass(wild, -148, -140, 12, 72, LOW, h2 + 3, "RetainingWall")
	mass(wild, -116, -108, -12, 48, LOW, 3, "RetainingWall")
	mass(wild, -84, -66, 12, 76, LOW, 0, "Hillside")
	-- Parapets along the drops.
	mass(wild, -172, -116, -14, -12, h1, h1 + 3, "Parapet")
	mass(wild, -174, -172, -14, 12, h1, h1 + 3, "Parapet")
	mass(wild, -174, -172, 12, 36, LOW, h1 + 3, "Parapet")
	mass(wild, -140, -84, 72, 74, h2, h2 + 3, "Parapet")
	mass(wild, -108, -76, -14, -12, 0, 3, "Parapet")
	for _, position in { Vector3.new(-170, h1, 10), Vector3.new(-118, h1, -10), Vector3.new(-138, h2, 70), Vector3.new(-86, h2, 50), Vector3.new(-106, 0, -10) } do
		coldLamp(wild, position)
	end
	Kit.trail(land, lanes[3].Points[1], lanes[3].Points[2], 16, PATH, Enum.Material.Snow, LOW)
	Kit.trail(land, lanes[3].Points[2], lanes[3].Points[3], 16, PATH, Enum.Material.Snow, LOW)

	-- South: the ramp up to the ridge and the landing zone on top.
	local landingZone = Vector3.new(0, RIDGE, 182)
	mass(wild, -14, 14, 70, 86, LOW, 0, "GateApron")
	slope(wild, Vector3.new(0, 0, 86), Vector3.new(0, RIDGE, 142), 28)
	mass(wild, -170, 170, 140, 226, LOW, RIDGE, "Ridge")
	for _, x in { -14.2, 14.2 } do
		Kit.barrier(wild, Vector3.new(x, -2, 76), Vector3.new(x, -2, 142), 34)
		deco(wild, { Name = "RampRail", Size = Vector3.new(0.4, 0.4, 57), CFrame = CFrame.lookAt(Vector3.new(x, 3.5 + RIDGE / 2, 114), Vector3.new(x, 3.5 + RIDGE, 142)), Color = rgb(160, 168, 180), Material = Enum.Material.Metal })
	end
	for _, spec in {
		{ Vector3.new(-170, RIDGE - 2, 140), Vector3.new(-14, RIDGE - 2, 140) },
		{ Vector3.new(14, RIDGE - 2, 140), Vector3.new(170, RIDGE - 2, 140) },
		{ Vector3.new(-170, RIDGE - 2, 226), Vector3.new(170, RIDGE - 2, 226) },
		{ Vector3.new(-170, RIDGE - 2, 140), Vector3.new(-170, RIDGE - 2, 226) },
		{ Vector3.new(170, RIDGE - 2, 140), Vector3.new(170, RIDGE - 2, 226) },
	} do
		Kit.barrier(wild, spec[1], spec[2], 30)
	end
	Kit.helipad(wild, landingZone)
	local ridgeProps = { Vector3.new(-64, RIDGE, 196), Vector3.new(84, RIDGE, 170), Vector3.new(-118, RIDGE, 176), Vector3.new(124, RIDGE, 204), Vector3.new(52, RIDGE, 206) }
	radioMast(station, ridgeProps[1], 58, 30)
	radioMast(station, ridgeProps[2], 44, 60)
	satelliteDish(station, ridgeProps[3], 200, 24)
	satelliteDish(station, ridgeProps[4], 150, 18)
	hut(station, ridgeProps[5], Vector3.new(18, 9, 12), 180)
	for _, x in { -30, 30 } do
		coldLamp(station, Vector3.new(x, RIDGE, 152))
	end

	-- Inside the walls: the core, pads, spawn and the station's buildings.
	local corePosition = Vector3.zero
	local coreHitbox = Kit.corePlatform(station, corePosition, COLORS.Teal)
	local pads = Kit.pads(root, {
		{ Vector3.new(-20, 0, -56), Vector3.new(0, 0, -1) },
		{ Vector3.new(20, 0, -56), Vector3.new(0, 0, -1) },
		{ Vector3.new(56, 0, -20), Vector3.new(1, 0, 0) },
		{ Vector3.new(56, 0, 20), Vector3.new(1, 0, 0) },
		{ Vector3.new(-56, 0, -20), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-56, 0, 20), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-16, 0, 18), Vector3.new(-1, 0, 1).Unit },
		{ Vector3.new(16, 0, 18), Vector3.new(1, 0, 1).Unit },
	})
	local playerSpawn = Kit.playerSpawn(station, Vector3.new(0, 0, 44), Vector3.new(0, 0, -1))
	hut(station, Vector3.new(40, 0, -36), Vector3.new(22, 11, 14), 0)
	satelliteDish(station, Vector3.new(-40, 0, -38), 225, 20)
	radioMast(station, Vector3.new(34, 0, 54), 70, -20)
	fuelTank(station, Vector3.new(-34, 0, 54), 90)
	fuelTank(station, Vector3.new(-26, 0, 54), 90)
	for _, position in { Vector3.new(-50, 0, -50), Vector3.new(50, 0, -50), Vector3.new(-50, 0, 50), Vector3.new(50, 0, 50) } do
		Kit.floodMast(station, position, Vector3.zero, 26, COLD, 3)
	end
	for _, spec in { { Vector3.new(0, 0, -44), 0 }, { Vector3.new(44, 0, 0), 90 }, { Vector3.new(-44, 0, 0), 90 } } do
		for _, side in { -1, 1 } do
			Kit.sandbags(station, CFrame.new(spec[1]) * CFrame.Angles(0, math.rad(spec[2]), 0) * CFrame.new(side * 22, 0, 0), 8)
		end
	end
	for _, position in { Vector3.new(-24, 0, -30), Vector3.new(24, 0, 34), Vector3.new(-42, 0, 30) } do
		Kit.crates(station, position, rng)
	end

	-- Where the horde comes in.
	local fog = rgb(110, 230, 170)
	Kit.breachPoint(wild, canyon[1], Vector3.new(0, 0, 1), { RockColor = ROCK_DARK, FogColor = fog })
	Kit.breachPoint(wild, lanes[2].Points[1], (lanes[2].Points[2] - lanes[2].Points[1]).Unit, { RockColor = ROCK_DARK, FogColor = fog })
	local westStart, westNext = lanes[3].Points[1], lanes[3].Points[2]
	Kit.breachPoint(wild, westStart, Vector3.new(westNext.X - westStart.X, 0, westNext.Z - westStart.Z).Unit, { RockColor = ROCK_DARK, FogColor = fog })

	-- Pines and snowy rocks on the snowfield, the shelf and the ridge, clear of the lanes.
	local canyonLine = { canyon[1] + Vector3.new(0, 0, -60), canyon[2], canyon[3], canyon[4], Vector3.new(0, LOW, -80) }
	local function surface(position: Vector3): number?
		local x, z = position.X, position.Z
		if x > 190 and math.abs(z) < 88 then
			return if x > 200 and math.abs(z) < 78 then 0 else nil
		end
		if z > 136 and z < 230 and math.abs(x) < 174 then
			if z < 146 or z > 220 or math.abs(x) > 160 or math.abs(x) < 44 then
				return nil
			end
			for _, prop in ridgeProps do
				if (Vector3.new(x, prop.Y, z) - prop).Magnitude < 20 then
					return nil
				end
			end
			return RIDGE
		end
		if Vector3.new(x, 0, z).Magnitude < PLATEAU_R + 22 then
			return nil
		elseif x > 60 and x < 200 and math.abs(z) < 26 then
			return nil
		elseif x > -190 and x < -52 and z > -24 and z < 86 then
			return nil
		elseif math.abs(x) < 24 and z > 60 and z < 150 then
			return nil
		end
		for i = 1, #canyonLine - 1 do
			if Kit.segmentDistance(position, canyonLine[i], canyonLine[i + 1]) < 56 then
				return nil
			end
		end
		return LOW
	end
	local scatter = Kit.scatter(rng, Vector3.zero, 390, function(position: Vector3, clearance: number): boolean
		return surface(position) ~= nil and Kit.laneDistance(position, lanes) >= 20 + clearance
	end)
	scatter(80, 5, function(position)
		pine(wild, position + Vector3.new(0, surface(position) or LOW, 0), rng)
	end)
	scatter(40, 6, function(position)
		snowRock(wild, position + Vector3.new(0, surface(position) or LOW, 0), rng)
	end)

	Kit.weather(root, "Snow", Vector3.new(0, 0, -20), 240, 60)

	return {
		Lighting = RelayStation.Lighting,
		Folder = root,
		CorePosition = corePosition,
		CoreHitbox = coreHitbox,
		CoreAnchor = CFrame.new(corePosition + Vector3.new(0, 1.2, 0)),
		Pads = pads,
		Lanes = lanes,
		PlayerSpawn = playerSpawn,
		LandingZone = landingZone,
		SouthGate = southGate,
		ChopperRestPosition = landingZone + Vector3.new(0, 0.3, 0),
		openSouthGate = openSouthGate,
		closeSouthGate = closeSouthGate,
		BotPosts = { Vector3.new(0, 0, -60), Vector3.new(60, 0, 0), Vector3.new(-60, 0, 0) },
		ResupplyPositions = { Vector3.new(-14, 0, 32), Vector3.new(14, 0, 32) },
		ExtractionRoute = { Vector3.new(0, 0, 56), Vector3.new(0, 0, 88), Vector3.new(0, RIDGE, 146), landingZone },
	}
end

return RelayStation
