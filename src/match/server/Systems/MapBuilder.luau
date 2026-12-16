-- Builds the battlefield out of parts at server start: a sci-fi outpost at night around the reactor
-- core (dark metal walls with teal light strips, blast-door gates, spotlight towers, a geodesic dome
-- frame over the courtyard), three zombie lanes through an overgrown alien jungle, eight defence pads
-- and a landing zone for the extraction chopper. The reactor model itself is placed by CoreService.
local Lighting = game:GetService("Lighting")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Game)

local MapBuilder = {}

export type Pad = { Id: number, Part: BasePart, Position: Vector3, Facing: Vector3, Defender: any }
export type Lane = { Name: string, Points: { Vector3 } }
export type Map = {
	Folder: Folder,
	CorePosition: Vector3,
	CoreHitbox: BasePart,
	CoreAnchor: CFrame,
	Pads: { Pad },
	Lanes: { Lane },
	PlayerSpawn: SpawnLocation,
	LandingZone: Vector3,
	SouthGate: Model,
	ChopperRestPosition: Vector3,
	openSouthGate: () -> (),
	closeSouthGate: () -> (),
}

local HALF = 64 -- half the width of the walled base
local WALL_T = 4
local WALL_H = 16
local GATE = 11 -- half the gate width

local COLORS = {
	Ground = Color3.fromRGB(34, 48, 36),
	Mud = Color3.fromRGB(58, 50, 42),
	Deck = Color3.fromRGB(46, 50, 56),
	DeckLine = Color3.fromRGB(30, 33, 38),
	Wall = Color3.fromRGB(44, 48, 56),
	WallDark = Color3.fromRGB(28, 31, 37),
	Metal = Color3.fromRGB(64, 70, 80),
	Teal = Color3.fromRGB(60, 225, 235),
	Orange = Color3.fromRGB(255, 140, 40),
	Hazard = Color3.fromRGB(240, 185, 40),
	Pad = Color3.fromRGB(34, 38, 46),
	Sandbag = Color3.fromRGB(120, 112, 88),
	Concrete = Color3.fromRGB(120, 122, 124),
	Wire = Color3.fromRGB(70, 72, 76),
}

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Decoration that nothing should ever hit or stand on.
local function deco(parent: Instance, props: { [string]: any }): Part
	local p = part(parent, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function cylinder(parent: Instance, position: Vector3, diameter: number, height: number, props: { [string]: any }): Part
	local p = part(parent, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local pointLight = Instance.new("PointLight")
	pointLight.Color = color
	pointLight.Range = range
	pointLight.Brightness = brightness
	pointLight.Shadows = false
	pointLight.Parent = parent
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A thin beam between two points (for the dome frame and the barbed wire).
local function beam(parent: Instance, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?)
	local length = (b - a).Magnitude
	return deco(parent, {
		Name = "Beam",
		Size = Vector3.new(thickness, thickness, length),
		CFrame = CFrame.lookAt((a + b) / 2, b),
		Color = color,
		Material = material or Enum.Material.Metal,
	})
end

-- Distance from point p to segment ab on the ground plane.
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

local function trail(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3?, material: Enum.Material?)
	local mid = (a + b) / 2
	local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	deco(parent, {
		Name = "Trail",
		Size = Vector3.new(width, 0.2, length + width * 0.5),
		CFrame = CFrame.lookAt(Vector3.new(mid.X, 0.05, mid.Z), Vector3.new(b.X, 0.05, b.Z)),
		Color = color or COLORS.Mud,
		Material = material or Enum.Material.Mud,
	})
end

---------------------------------------------------------------------------------------------------
-- The outpost

local function wallSegment(parent: Instance, from: Vector3, to: Vector3)
	local mid = (from + to) / 2
	local length = (to - from).Magnitude
	local cf = CFrame.lookAt(Vector3.new(mid.X, WALL_H / 2, mid.Z), Vector3.new(to.X, WALL_H / 2, to.Z))
	part(parent, { Name = "Wall", Size = Vector3.new(WALL_T, WALL_H, length), CFrame = cf, Color = COLORS.Wall, Material = Enum.Material.DiamondPlate })
	-- Top rail and a teal light strip on both faces.
	deco(parent, { Name = "WallCap", Size = Vector3.new(WALL_T + 0.8, 1.2, length + 0.4), CFrame = cf * CFrame.new(0, WALL_H / 2 + 0.6, 0), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	for _, side in { -1, 1 } do
		deco(parent, {
			Name = "LightStrip",
			Size = Vector3.new(0.15, 0.35, length - 1),
			CFrame = cf * CFrame.new(side * (WALL_T / 2 + 0.08), 3.5, 0),
			Color = COLORS.Teal,
			Material = Enum.Material.Neon,
		})
		deco(parent, {
			Name = "PanelLine",
			Size = Vector3.new(0.12, 0.25, length - 1),
			CFrame = cf * CFrame.new(side * (WALL_T / 2 + 0.06), 9, 0),
			Color = COLORS.WallDark,
			Material = Enum.Material.Metal,
		})
	end
	-- Ribs every 8 studs.
	local ribs = math.floor(length / 8)
	for i = 0, ribs do
		local offset = -length / 2 + 0.5 + i * ((length - 1) / math.max(1, ribs))
		deco(parent, {
			Name = "Rib",
			Size = Vector3.new(WALL_T + 0.9, WALL_H, 0.8),
			CFrame = cf * CFrame.new(0, 0, offset),
			Color = COLORS.WallDark,
			Material = Enum.Material.Metal,
		})
	end
end

local function blastGate(parent: Instance, center: Vector3, facing: Vector3)
	-- Gate frame: two armoured pillars and a lintel holding the raised blast door.
	local cf = CFrame.lookAt(center, center + facing)
	for _, side in { -1, 1 } do
		local pillarCf = cf * CFrame.new(side * (GATE + 1.5), WALL_H / 2 + 1, 0)
		part(parent, { Name = "GatePillar", Size = Vector3.new(3, WALL_H + 2, WALL_T + 2), CFrame = pillarCf, Color = COLORS.WallDark, Material = Enum.Material.DiamondPlate })
		for i = 0, 3 do
			deco(parent, {
				Name = "HazardStripe",
				Size = Vector3.new(3.1, 0.8, WALL_T + 2.1),
				CFrame = pillarCf * CFrame.new(0, -WALL_H / 2 + 1 + i * 1.6, 0) * CFrame.Angles(0, 0, math.rad(side * 30)),
				Color = if i % 2 == 0 then COLORS.Hazard else COLORS.WallDark,
			})
		end
		local lamp = deco(parent, {
			Name = "GateLamp",
			Size = Vector3.new(0.8, 0.8, 0.8),
			CFrame = pillarCf * CFrame.new(0, WALL_H / 2 + 1.4, 0),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
		light(lamp, COLORS.Orange, 18, 1.2)
	end
	part(parent, { Name = "Lintel", Size = Vector3.new(GATE * 2 + 6, 3, WALL_T + 2), CFrame = cf * CFrame.new(0, WALL_H + 1.5, 0), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	deco(parent, { Name = "RaisedDoor", Size = Vector3.new(GATE * 2, 2.2, WALL_T + 1), CFrame = cf * CFrame.new(0, WALL_H - 0.6, 0), Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
	deco(parent, {
		Name = "GateStrip",
		Size = Vector3.new(GATE * 2 + 5, 0.3, 0.2),
		CFrame = cf * CFrame.new(0, WALL_H + 0.2, -(WALL_T / 2 + 1.1)),
		Color = COLORS.Teal,
		Material = Enum.Material.Neon,
	})
end

local function tower(parent: Instance, position: Vector3)
	part(parent, { Name = "Tower", Size = Vector3.new(10, 22, 10), CFrame = CFrame.new(position + Vector3.new(0, 11, 0)), Color = COLORS.WallDark, Material = Enum.Material.DiamondPlate })
	for _, y in { 6, 14 } do
		deco(parent, { Name = "TowerStrip", Size = Vector3.new(10.3, 0.35, 10.3), CFrame = CFrame.new(position + Vector3.new(0, y, 0)), Color = COLORS.Teal, Material = Enum.Material.Neon })
	end
	part(parent, { Name = "TowerDeck", Size = Vector3.new(14, 1.2, 14), CFrame = CFrame.new(position + Vector3.new(0, 22.6, 0)), Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
	deco(parent, {
		Name = "TowerCab",
		Size = Vector3.new(9, 5, 9),
		CFrame = CFrame.new(position + Vector3.new(0, 25.7, 0)),
		Color = Color3.fromRGB(70, 170, 190),
		Material = Enum.Material.Glass,
		Transparency = 0.45,
	})
	deco(parent, { Name = "TowerRoof", Size = Vector3.new(11, 0.8, 11), CFrame = CFrame.new(position + Vector3.new(0, 28.6, 0)), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	-- Spotlight sweeping outwards over the jungle.
	local outward = Vector3.new(position.X, 0, position.Z).Unit
	local lampPosition = position + Vector3.new(0, 29.6, 0) + outward * 4
	local lamp = deco(parent, {
		Name = "Spotlight",
		Size = Vector3.new(1.6, 1.6, 2.4),
		CFrame = CFrame.lookAt(lampPosition, lampPosition + outward * 10 - Vector3.new(0, 4, 0)),
		Color = Color3.fromRGB(230, 250, 255),
		Material = Enum.Material.Neon,
	})
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 40
	spot.Range = 60
	spot.Brightness = 3
	spot.Color = Color3.fromRGB(200, 240, 255)
	spot.Parent = lamp
end

local function sandbags(parent: Instance, cf: CFrame, length: number)
	local count = math.max(1, math.floor(length / 2.2))
	for row = 0, 1 do
		for i = 0, count - 1 - row do
			part(parent, {
				Name = "Sandbag",
				Size = Vector3.new(2.1, 1, 1.4),
				CFrame = cf * CFrame.new(-length / 2 + 1.1 + i * 2.2 + row * 1.1, 0.5 + row, 0),
				Color = COLORS.Sandbag,
				Material = Enum.Material.Fabric,
			})
		end
	end
end

-- Concrete jersey barrier with hazard stripes and a coil of barbed wire on top (8 long, along X).
local function barricade(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "Barricade"
	part(model, { Name = "Barrier", Size = Vector3.new(8, 1.4, 2.2), CFrame = cf * CFrame.new(0, 0.7, 0), Color = COLORS.Concrete, Material = Enum.Material.Concrete })
	part(model, { Name = "Barrier", Size = Vector3.new(8, 1.6, 1.2), CFrame = cf * CFrame.new(0, 2.2, 0), Color = COLORS.Concrete, Material = Enum.Material.Concrete })
	for i = -3, 3, 2 do
		deco(model, {
			Name = "Stripe",
			Size = Vector3.new(0.7, 1.2, 2.25),
			CFrame = cf * CFrame.new(i, 0.8, 0) * CFrame.Angles(0, 0, math.rad(30)),
			Color = COLORS.Hazard,
		})
	end
	-- Barbed wire: a zig-zag of thin wires over three posts.
	local top = cf * CFrame.new(0, 3.3, 0)
	for _, x in { -3.6, 0, 3.6 } do
		deco(model, { Name = "WirePost", Size = Vector3.new(0.15, 1.4, 0.15), CFrame = top * CFrame.new(x, 0.5, 0), Color = COLORS.Wire, Material = Enum.Material.Metal })
	end
	local points = {}
	for i = 0, 10 do
		local x = -3.8 + i * 0.76
		local angle = i * math.pi / 2
		table.insert(points, (top * CFrame.new(x, 0.55 + math.sin(angle) * 0.5, math.cos(angle) * 0.5)).Position)
	end
	for i = 1, #points - 1 do
		beam(model, points[i], points[i + 1], 0.08, COLORS.Wire)
	end
	model.Parent = parent
end

local function lightPost(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "LightPost"
	part(model, { Name = "Pole", Size = Vector3.new(0.6, 11, 0.6), CFrame = CFrame.new(position + Vector3.new(0, 5.5, 0)), Color = COLORS.Metal, Material = Enum.Material.Metal })
	local bar = deco(model, {
		Name = "Lamp",
		Size = Vector3.new(0.5, 2.6, 0.5),
		CFrame = CFrame.new(position + Vector3.new(0, 10.4, 0)),
		Color = COLORS.Teal,
		Material = Enum.Material.Neon,
	})
	light(bar, COLORS.Teal, 22, 1.1)
	model.Parent = parent
end

local function crates(parent: Instance, position: Vector3, rng: Random)
	for i = 1, rng:NextInteger(2, 4) do
		local size = rng:NextNumber(2.5, 3.5)
		local crate = part(parent, {
			Name = "SupplyCrate",
			Size = Vector3.new(size, size, size),
			CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-3, 3), size / 2 + (if i > 2 then size else 0), rng:NextNumber(-3, 3)))
				* CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0),
			Color = Color3.fromRGB(58, 66, 60),
			Material = Enum.Material.Metal,
		})
		deco(parent, {
			Name = "CrateStrip",
			Size = Vector3.new(size + 0.05, 0.25, size + 0.05),
			CFrame = crate.CFrame,
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
	end
end

-- Skeletal geodesic dome over the courtyard. Its pillars stand 15° off the lane axes so the gates and
-- lanes stay clear; nothing in it can be hit or stood on.
local function dome(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "DomeFrame"
	local radius, base, height = 60, 18, 30
	local count = 12
	local rings = { 0, 25, 50, 72 }
	local vertices: { { Vector3 } } = {}
	for r, elevation in rings do
		vertices[r] = {}
		local phi = math.rad(elevation)
		for k = 0, count - 1 do
			local theta = math.rad(15 + k * 30 + (if r % 2 == 0 then 15 else 0))
			vertices[r][k + 1] = Vector3.new(math.cos(theta) * radius * math.cos(phi), base + height * math.sin(phi), math.sin(theta) * radius * math.cos(phi))
		end
	end
	local apex = Vector3.new(0, base + height, 0)
	local frame = Color3.fromRGB(52, 58, 66)
	for r = 1, #rings do
		for k = 1, count do
			local here = vertices[r][k]
			beam(model, here, vertices[r][k % count + 1], 0.55, frame)
			if r < #rings then
				beam(model, here, vertices[r + 1][k], 0.45, frame)
				beam(model, here, vertices[r + 1][(if r % 2 == 1 then k else k - 2) % count + 1], 0.45, frame)
			else
				beam(model, here, apex, 0.45, frame)
			end
		end
	end
	-- The pillars carrying it, with a light ring around the base.
	for k = 1, count do
		local top = vertices[1][k]
		local pillar = beam(model, Vector3.new(top.X, 0, top.Z), top, 1.4, COLORS.WallDark)
		pillar.Name = "DomePillar"
		pillar.CanCollide = true
		pillar.CanQuery = true
		deco(model, {
			Name = "PillarLight",
			Size = Vector3.new(1.5, 0.3, 1.5),
			CFrame = CFrame.new(top.X, 6, top.Z),
			Color = COLORS.Teal,
			Material = Enum.Material.Neon,
		})
		beam(model, top, vertices[1][k % count + 1], 0.25, COLORS.Teal, Enum.Material.Neon)
	end
	model.Parent = parent
end

---------------------------------------------------------------------------------------------------
-- The jungle

local function alienTree(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "AlienTree"
	local height = rng:NextNumber(12, 22)
	local trunk = Color3.fromRGB(52, 44, 40)
	part(model, { Name = "Trunk", Size = Vector3.new(1.8, height, 1.8), CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-5, 5))), Color = trunk, Material = Enum.Material.Wood })
	local canopy = Color3.fromHSV(rng:NextNumber(0.3, 0.42), 0.55, rng:NextNumber(0.22, 0.34))
	for i = 1, rng:NextInteger(3, 5) do
		local yaw = math.rad(i * 72 + rng:NextNumber(-20, 20))
		local length = rng:NextNumber(6, 10)
		deco(model, {
			Name = "Frond",
			Size = Vector3.new(3.2, 0.4, length),
			CFrame = CFrame.new(position + Vector3.new(0, height, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(rng:NextNumber(15, 35)), 0, 0) * CFrame.new(0, 0, -length / 2),
			Color = canopy,
			Material = Enum.Material.Grass,
		})
	end
	if rng:NextNumber() < 0.5 then
		local pod = deco(model, {
			Name = "GlowPod",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * rng:NextNumber(1, 1.8),
			CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-1, 1), height - rng:NextNumber(1, 3), rng:NextNumber(-1, 1))),
			Color = if rng:NextNumber() < 0.5 then Color3.fromRGB(80, 255, 200) else Color3.fromRGB(190, 110, 255),
			Material = Enum.Material.Neon,
		})
		if rng:NextNumber() < 0.2 then
			light(pod, pod.Color, 14, 0.8)
		end
	end
	model.Parent = parent
end

local function glowShroom(parent: Instance, position: Vector3, rng: Random, withLight: boolean)
	local model = Instance.new("Model")
	model.Name = "GlowShroom"
	local height = rng:NextNumber(1.5, 4)
	local color = ({ Color3.fromRGB(70, 255, 210), Color3.fromRGB(180, 100, 255), Color3.fromRGB(90, 190, 255) })[rng:NextInteger(1, 3)]
	deco(model, { Name = "Stalk", Size = Vector3.new(0.5, height, 0.5), CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)), Color = Color3.fromRGB(200, 210, 200), Material = Enum.Material.SmoothPlastic })
	local cap = deco(model, {
		Name = "Cap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(height * 0.9, height * 0.45, height * 0.9),
		CFrame = CFrame.new(position + Vector3.new(0, height, 0)),
		Color = color,
		Material = Enum.Material.Neon,
	})
	if withLight then
		light(cap, color, 12, 0.9)
	end
	model.Parent = parent
end

local function fern(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Fern"
	local color = Color3.fromHSV(rng:NextNumber(0.28, 0.4), 0.5, rng:NextNumber(0.25, 0.4))
	for i = 1, 3 do
		deco(model, {
			Name = "Leaf",
			Size = Vector3.new(0.3, rng:NextNumber(3, 5), 1.4),
			CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(i * 120 + rng:NextNumber(-20, 20)), math.rad(rng:NextNumber(20, 40))) * CFrame.new(0, 1.8, 0),
			Color = color,
			Material = Enum.Material.Grass,
		})
	end
	model.Parent = parent
end

local function rock(parent: Instance, position: Vector3, rng: Random)
	local size = rng:NextNumber(3, 8)
	part(parent, {
		Name = "Rock",
		Size = Vector3.new(size, size * rng:NextNumber(0.5, 0.9), size * rng:NextNumber(0.7, 1.2)),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.25, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), math.rad(rng:NextNumber(0, 180)), math.rad(rng:NextNumber(-15, 15))),
		Color = Color3.fromRGB(62, 66, 70),
		Material = Enum.Material.Slate,
	})
end

local function breachPoint(parent: Instance, position: Vector3, facing: Vector3)
	local cf = CFrame.lookAt(position, position + facing)
	-- A broken stone arch where the horde comes out of the jungle.
	for i = -1, 1, 2 do
		part(parent, {
			Name = "BreachRock",
			Size = Vector3.new(4, 16, 4),
			CFrame = cf * CFrame.new(i * 11, 7, 4) * CFrame.Angles(0, 0, math.rad(i * 8)),
			Color = Color3.fromRGB(50, 56, 54),
			Material = Enum.Material.Slate,
		})
	end
	deco(parent, { Name = "BreachRock", Size = Vector3.new(20, 3, 4), CFrame = cf * CFrame.new(0, 15.5, 4) * CFrame.Angles(0, 0, math.rad(6)), Color = Color3.fromRGB(50, 56, 54), Material = Enum.Material.Slate })
	local fog = deco(parent, {
		Name = "ZombieSpawn",
		Size = Vector3.new(22, 1, 10),
		CFrame = cf * CFrame.new(0, 0.5, 4),
		Transparency = 1,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(110, 220, 120))
	emitter.LightEmission = 0.5
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(2, 4)
	emitter.Rate = 14
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Parent = fog
	light(fog, Color3.fromRGB(110, 255, 130), 26, 1.5)
end

local function setupLighting()
	Lighting.ClockTime = 21.5
	Lighting.Brightness = 1.6
	Lighting.Ambient = Color3.fromRGB(34, 44, 56)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 96, 118)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.6
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.42
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(80, 130, 150)
	atmosphere.Decay = Color3.fromRGB(30, 50, 70)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 2.2
	atmosphere.Parent = Lighting

	local correction = Instance.new("ColorCorrectionEffect")
	correction.TintColor = Color3.fromRGB(215, 235, 255)
	correction.Contrast = 0.14
	correction.Saturation = 0.05
	correction.Brightness = 0.02
	correction.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 1.1
	bloom.Size = 30
	bloom.Threshold = 0.95
	bloom.Parent = Lighting
end

---------------------------------------------------------------------------------------------------

function MapBuilder.build(): Map
	local rng = Random.new(1337)
	local root = folder("Map", workspace)
	local groundFolder = folder("Ground", root)
	local baseFolder = folder("Base", root)
	local jungle = folder("Jungle", root)
	for _, name in { "Zombies", "Defenders", "Projectiles" } do
		folder(name, workspace)
	end

	setupLighting()

	-- Ground and the boundary.
	part(groundFolder, { Name = "Ground", Size = Vector3.new(840, 2, 840), CFrame = CFrame.new(0, -1, 0), Color = COLORS.Ground, Material = Enum.Material.Grass })
	for _, spec in { { 0, -410, 840, 20 }, { 0, 410, 840, 20 }, { -410, 0, 20, 840 }, { 410, 0, 20, 840 } } do
		part(groundFolder, { Name = "Boundary", Size = Vector3.new(spec[3], 80, spec[4]), CFrame = CFrame.new(spec[1], 40, spec[2]), Transparency = 1 })
	end
	-- Metal deck inside the walls with a grid of seams.
	deco(baseFolder, { Name = "Deck", Size = Vector3.new(HALF * 2, 0.2, HALF * 2), CFrame = CFrame.new(0, 0.1, 0), Color = COLORS.Deck, Material = Enum.Material.DiamondPlate })
	for i = -HALF + 16, HALF - 16, 16 do
		deco(baseFolder, { Name = "Seam", Size = Vector3.new(0.3, 0.05, HALF * 2), CFrame = CFrame.new(i, 0.22, 0), Color = COLORS.DeckLine })
		deco(baseFolder, { Name = "Seam", Size = Vector3.new(HALF * 2, 0.05, 0.3), CFrame = CFrame.new(0, 0.22, i), Color = COLORS.DeckLine })
	end

	-- Walls with gates on the north, east and west sides, and a closed south gate used for extraction.
	local h, g = HALF, GATE
	wallSegment(baseFolder, Vector3.new(-h - 2, 0, -h), Vector3.new(-g - 3, 0, -h))
	wallSegment(baseFolder, Vector3.new(g + 3, 0, -h), Vector3.new(h + 2, 0, -h))
	wallSegment(baseFolder, Vector3.new(-h - 2, 0, h), Vector3.new(-g - 3, 0, h))
	wallSegment(baseFolder, Vector3.new(g + 3, 0, h), Vector3.new(h + 2, 0, h))
	wallSegment(baseFolder, Vector3.new(h, 0, -h), Vector3.new(h, 0, -g - 3))
	wallSegment(baseFolder, Vector3.new(h, 0, g + 3), Vector3.new(h, 0, h))
	wallSegment(baseFolder, Vector3.new(-h, 0, -h), Vector3.new(-h, 0, -g - 3))
	wallSegment(baseFolder, Vector3.new(-h, 0, g + 3), Vector3.new(-h, 0, h))
	blastGate(baseFolder, Vector3.new(0, 0, -h), Vector3.new(0, 0, -1))
	blastGate(baseFolder, Vector3.new(h, 0, 0), Vector3.new(1, 0, 0))
	blastGate(baseFolder, Vector3.new(-h, 0, 0), Vector3.new(-1, 0, 0))
	blastGate(baseFolder, Vector3.new(0, 0, h), Vector3.new(0, 0, 1))
	for _, corner in { Vector3.new(-h, 0, -h), Vector3.new(h, 0, -h), Vector3.new(h, 0, h), Vector3.new(-h, 0, h) } do
		tower(baseFolder, corner)
	end

	local southGateClosed = CFrame.new(0, WALL_H / 2, h)
	local southGateModel = Instance.new("Model")
	southGateModel.Name = "SouthGate"
	southGateModel.Parent = baseFolder
	local southGate = part(southGateModel, {
		Name = "Door",
		Size = Vector3.new(g * 2 + 0.5, WALL_H, 2.5),
		CFrame = southGateClosed,
		Color = COLORS.Metal,
		Material = Enum.Material.DiamondPlate,
	})
	southGateModel.PrimaryPart = southGate
	for i = -1, 1, 2 do
		part(southGateModel, {
			Name = "HazardStripe",
			Size = Vector3.new(g * 2, 1, 2.7),
			CFrame = southGateClosed * CFrame.new(0, i * 5, 0),
			Color = COLORS.Hazard,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		})
	end
	part(southGateModel, {
		Name = "DoorLight",
		Size = Vector3.new(g * 2 - 2, 0.4, 2.7),
		CFrame = southGateClosed,
		Color = COLORS.Orange,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})

	dome(baseFolder)

	-- Lanes: zombies walk these points from their spawn to the gate, then on to the core.
	local lanes: { Lane } = {
		{
			Name = "North",
			Points = { Vector3.new(0, 0, -300), Vector3.new(-35, 0, -235), Vector3.new(25, 0, -165), Vector3.new(0, 0, -100), Vector3.new(0, 0, -68), Vector3.new(0, 0, -30) },
		},
		{
			Name = "East",
			Points = { Vector3.new(300, 0, 0), Vector3.new(235, 0, 35), Vector3.new(165, 0, -25), Vector3.new(100, 0, 0), Vector3.new(68, 0, 0), Vector3.new(30, 0, 0) },
		},
		{
			Name = "West",
			Points = { Vector3.new(-300, 0, 0), Vector3.new(-235, 0, -35), Vector3.new(-165, 0, 25), Vector3.new(-100, 0, 0), Vector3.new(-68, 0, 0), Vector3.new(-30, 0, 0) },
		},
	}
	for _, lane in lanes do
		for i = 1, #lane.Points - 2 do
			trail(groundFolder, lane.Points[i], lane.Points[i + 1], 20)
		end
		local first, second = lane.Points[1], lane.Points[2]
		breachPoint(jungle, first, (second - first).Unit)
		-- Lane beacons.
		for i = 2, #lane.Points - 3 do
			local a, b = lane.Points[i], lane.Points[i + 1]
			local dir = (b - a).Unit
			local side = Vector3.new(-dir.Z, 0, dir.X)
			lightPost(jungle, (a + b) / 2 + side * 13)
		end
	end

	-- Barricades with barbed wire outside each open gate, either side of the lane.
	for _, gate in { { Vector3.new(0, 0, -h - 12), 0 }, { Vector3.new(h + 12, 0, 0), 90 }, { Vector3.new(-h - 12, 0, 0), 90 } } do
		for _, side in { -1, 1 } do
			local cf = CFrame.new(gate[1]) * CFrame.Angles(0, math.rad(gate[2]), 0) * CFrame.new(side * 18, 0, 0) * CFrame.Angles(0, math.rad(side * 12), 0)
			barricade(baseFolder, cf)
			barricade(baseFolder, cf * CFrame.new(side * 8.2, 0, side * 1.5) * CFrame.Angles(0, math.rad(side * 10), 0))
		end
	end

	-- Landing zone south of the base.
	local landingZone = Vector3.new(0, 0, 165)
	trail(groundFolder, Vector3.new(0, 0, h), landingZone, 18, COLORS.Deck, Enum.Material.Metal)
	cylinder(groundFolder, landingZone + Vector3.new(0, 0.15, 0), Config.LandingZoneRadius * 2, 0.3, {
		Name = "Helipad",
		Color = Color3.fromRGB(38, 42, 48),
		Material = Enum.Material.DiamondPlate,
		CanCollide = false,
	})
	cylinder(groundFolder, landingZone + Vector3.new(0, 0.1, 0), Config.LandingZoneRadius * 2 + 2, 0.2, {
		Name = "HelipadRing",
		Color = COLORS.Teal,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	for _, spec in { { -4, 0, 1.6, 12 }, { 4, 0, 1.6, 12 }, { 0, 0, 8, 1.6 } } do
		deco(groundFolder, {
			Name = "HelipadMark",
			Size = Vector3.new(spec[3], 0.1, spec[4]),
			CFrame = CFrame.new(landingZone + Vector3.new(spec[1], 0.35, spec[2])),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
	end
	for i = 0, 7 do
		local angle = math.rad(i * 45)
		local beacon = deco(groundFolder, {
			Name = "PadBeacon",
			Size = Vector3.new(0.8, 0.8, 0.8),
			CFrame = CFrame.new(landingZone + Vector3.new(math.cos(angle) * (Config.LandingZoneRadius + 2), 0.5, math.sin(angle) * (Config.LandingZoneRadius + 2))),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
		if i % 2 == 0 then
			light(beacon, COLORS.Orange, 14, 1)
		end
	end

	-- The core platform. The ReactorDome model is placed on it by CoreService.
	local corePosition = Vector3.new(0, 0, 0)
	cylinder(baseFolder, corePosition + Vector3.new(0, 0.6, 0), 24, 1.2, { Name = "CorePlatform", Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
	cylinder(baseFolder, corePosition + Vector3.new(0, 0.5, 0), 25.2, 0.8, { Name = "CorePlatformRing", Color = COLORS.Teal, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
	local coreHitbox = cylinder(baseFolder, corePosition + Vector3.new(0, 6.5, 0), 14, 12, { Name = "CoreHitbox", Transparency = 1 })

	-- Defence pads: two inside each gate and two beside the core.
	local padSpecs = {
		{ Vector3.new(-16, 0, -44), Vector3.new(0, 0, -1) },
		{ Vector3.new(16, 0, -44), Vector3.new(0, 0, -1) },
		{ Vector3.new(44, 0, -16), Vector3.new(1, 0, 0) },
		{ Vector3.new(44, 0, 16), Vector3.new(1, 0, 0) },
		{ Vector3.new(-44, 0, -16), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-44, 0, 16), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-15, 0, 15), Vector3.new(-1, 0, 1).Unit },
		{ Vector3.new(15, 0, 15), Vector3.new(1, 0, 1).Unit },
	}
	local pads: { Pad } = {}
	local padFolder = folder("Pads", root)
	for id, spec in padSpecs do
		local position = spec[1]
		cylinder(padFolder, position + Vector3.new(0, 0.15, 0), 8, 0.3, { Name = "PadGlow", Color = COLORS.Teal, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
		local pad = cylinder(padFolder, position + Vector3.new(0, 0.25, 0), 7, 0.5, { Name = "Pad" .. id, Color = COLORS.Pad, Material = Enum.Material.DiamondPlate })
		pad:SetAttribute("PadId", id)
		for k = 0, 3 do
			local angle = math.rad(45 + k * 90)
			deco(padFolder, {
				Name = "PadEmitter",
				Size = Vector3.new(0.6, 0.6, 0.6),
				CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * 3.4, 0.7, math.sin(angle) * 3.4)),
				Color = COLORS.Orange,
				Material = Enum.Material.Neon,
			})
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "HirePrompt"
		prompt.ActionText = "Deploy defender"
		prompt.ObjectText = "Defence pad"
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.Style = Enum.ProximityPromptStyle.Default
		prompt:SetAttribute("PadId", id)
		prompt.Parent = pad
		table.insert(pads, { Id = id, Part = pad, Position = position, Facing = spec[2], Defender = nil })
	end

	-- Cover and supplies inside the base.
	for _, gate in { { Vector3.new(0, 0, -h + 10), 0 }, { Vector3.new(h - 10, 0, 0), 90 }, { Vector3.new(-h + 10, 0, 0), 90 } } do
		for i = -1, 1, 2 do
			sandbags(baseFolder, CFrame.new(gate[1]) * CFrame.Angles(0, math.rad(gate[2]), 0) * CFrame.new(i * 22, 0, 0), 8)
		end
	end
	for _, position in { Vector3.new(-50, 0, -50), Vector3.new(50, 0, -50), Vector3.new(-50, 0, 50), Vector3.new(50, 0, 50), Vector3.new(-30, 0, 40), Vector3.new(30, 0, 40) } do
		crates(baseFolder, position, rng)
	end
	for _, position in { Vector3.new(-28, 0, -28), Vector3.new(28, 0, -28), Vector3.new(-28, 0, 28), Vector3.new(28, 0, 28) } do
		lightPost(baseFolder, position)
	end

	-- The jungle around the base, kept clear of the lanes and the landing zone path.
	local placed: { Vector3 } = {}
	local function free(position: Vector3, clearance: number): boolean
		if math.abs(position.X) < HALF + 24 and math.abs(position.Z) < HALF + 24 then
			return false
		end
		if math.abs(position.X) < 36 and position.Z > HALF - 4 and position.Z < 215 then
			return false
		end
		for _, lane in lanes do
			for i = 1, #lane.Points - 1 do
				if segmentDistance(position, lane.Points[i], lane.Points[i + 1]) < 15 + clearance then
					return false
				end
			end
		end
		for _, other in placed do
			if (other - position).Magnitude < clearance * 2 then
				return false
			end
		end
		return true
	end
	local function scatter(count: number, clearance: number, build: (Vector3, number) -> ())
		local attempts = 0
		local made = 0
		while made < count and attempts < count * 40 do
			attempts += 1
			local position = Vector3.new(rng:NextNumber(-370, 370), 0, rng:NextNumber(-370, 370))
			if free(position, clearance) then
				table.insert(placed, position)
				made += 1
				build(position, made)
			end
		end
	end
	scatter(26, 7, function(position)
		rock(jungle, position, rng)
	end)
	scatter(80, 5, function(position)
		alienTree(jungle, position, rng)
	end)
	scatter(60, 2.5, function(position)
		fern(jungle, position, rng)
	end)
	scatter(46, 2, function(position, index)
		glowShroom(jungle, position, rng, index % 6 == 0)
	end)

	local playerSpawn = Instance.new("SpawnLocation")
	playerSpawn.Name = "PlayerSpawn"
	playerSpawn.Anchored = true
	playerSpawn.Neutral = true
	playerSpawn.Duration = 2
	playerSpawn.Size = Vector3.new(14, 1, 10)
	playerSpawn.CFrame = CFrame.new(0, 0.5, 42)
	playerSpawn.Color = Color3.fromRGB(30, 80, 90)
	playerSpawn.Material = Enum.Material.DiamondPlate
	playerSpawn.TopSurface = Enum.SurfaceType.Smooth
	playerSpawn.Parent = baseFolder
	deco(baseFolder, { Name = "SpawnRing", Size = Vector3.new(14.6, 0.2, 10.6), CFrame = CFrame.new(0, 0.95, 42), Color = COLORS.Teal, Material = Enum.Material.Neon, Transparency = 0.5 })

	local map: Map = {
		Folder = root,
		CorePosition = corePosition,
		CoreHitbox = coreHitbox,
		CoreAnchor = CFrame.new(corePosition + Vector3.new(0, 1.2, 0)),
		Pads = pads,
		Lanes = lanes,
		PlayerSpawn = playerSpawn,
		LandingZone = landingZone,
		SouthGate = southGateModel,
		ChopperRestPosition = landingZone + Vector3.new(0, 0.3, 0),
		openSouthGate = function()
			southGateModel:PivotTo(southGateClosed - Vector3.new(0, WALL_H - 0.5, 0))
			southGate.CanCollide = false
		end,
		closeSouthGate = function()
			southGateModel:PivotTo(southGateClosed)
			southGate.CanCollide = true
		end,
	}
	return map
end

return MapBuilder
