-- Builds the battlefield out of parts at server start: a walled base around the power core, three
-- zombie lanes through a ruined town, eight defence pads and a landing zone for the extraction chopper.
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
	Grass = Color3.fromRGB(86, 104, 62),
	Dirt = Color3.fromRGB(110, 92, 70),
	Road = Color3.fromRGB(58, 58, 62),
	Concrete = Color3.fromRGB(150, 148, 140),
	Wall = Color3.fromRGB(122, 118, 110),
	WallDark = Color3.fromRGB(92, 88, 82),
	Metal = Color3.fromRGB(70, 74, 80),
	Pad = Color3.fromRGB(50, 54, 60),
	PadGlow = Color3.fromRGB(80, 200, 255),
	Hazard = Color3.fromRGB(245, 190, 40),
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

local function cylinder(parent: Instance, position: Vector3, diameter: number, height: number, props: { [string]: any }): Part
	local p = part(parent, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Distance from point p to segment ab on the ground plane.
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

local function road(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3?)
	local mid = (a + b) / 2
	local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	part(parent, {
		Name = "Road",
		Size = Vector3.new(width, 0.2, length + width * 0.5),
		CFrame = CFrame.lookAt(Vector3.new(mid.X, 0.05, mid.Z), Vector3.new(b.X, 0.05, b.Z)),
		Color = color or COLORS.Road,
		Material = Enum.Material.Asphalt,
		CanCollide = false,
	})
end

local function wallSegment(parent: Instance, from: Vector3, to: Vector3)
	local mid = (from + to) / 2
	local length = (to - from).Magnitude
	local cf = CFrame.lookAt(Vector3.new(mid.X, WALL_H / 2, mid.Z), Vector3.new(to.X, WALL_H / 2, to.Z))
	part(parent, {
		Name = "Wall",
		Size = Vector3.new(WALL_T, WALL_H, length),
		CFrame = cf,
		Color = COLORS.Wall,
		Material = Enum.Material.Concrete,
	})
	-- Battlements along the top.
	local count = math.floor(length / 6)
	for i = 0, count - 1 do
		local offset = -length / 2 + 3 + i * 6
		part(parent, {
			Name = "Battlement",
			Size = Vector3.new(WALL_T + 0.4, 2, 3),
			CFrame = cf * CFrame.new(0, WALL_H / 2 + 1, offset),
			Color = COLORS.WallDark,
			Material = Enum.Material.Concrete,
		})
	end
end

local function tower(parent: Instance, position: Vector3)
	part(parent, {
		Name = "Tower",
		Size = Vector3.new(12, 24, 12),
		CFrame = CFrame.new(position + Vector3.new(0, 12, 0)),
		Color = COLORS.WallDark,
		Material = Enum.Material.Concrete,
	})
	part(parent, {
		Name = "TowerTop",
		Size = Vector3.new(14, 1.5, 14),
		CFrame = CFrame.new(position + Vector3.new(0, 24.75, 0)),
		Color = COLORS.Metal,
		Material = Enum.Material.DiamondPlate,
	})
	local light = part(parent, {
		Name = "TowerLight",
		Size = Vector3.new(1.5, 1.5, 1.5),
		CFrame = CFrame.new(position + Vector3.new(0, 26.5, 0)),
		Color = Color3.fromRGB(255, 220, 150),
		Material = Enum.Material.Neon,
	})
	local pointLight = Instance.new("PointLight")
	pointLight.Range = 40
	pointLight.Brightness = 1.5
	pointLight.Color = Color3.fromRGB(255, 210, 150)
	pointLight.Parent = light
end

local function house(parent: Instance, cf: CFrame, w: number, d: number, h: number, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Ruin"
	local wallColor = Color3.fromHSV(rng:NextNumber(0.05, 0.12), rng:NextNumber(0.15, 0.35), rng:NextNumber(0.45, 0.7))
	local t = 1
	local brokenH = h * rng:NextNumber(0.55, 0.9)
	local function wall(size: Vector3, offset: CFrame)
		part(model, { Name = "Wall", Size = size, CFrame = cf * offset, Color = wallColor, Material = Enum.Material.Brick })
	end
	wall(Vector3.new(w, h, t), CFrame.new(0, h / 2, -d / 2))
	wall(Vector3.new(t, brokenH, d), CFrame.new(-w / 2, brokenH / 2, 0))
	wall(Vector3.new(t, h, d), CFrame.new(w / 2, h / 2, 0))
	-- Front wall with a doorway.
	local side = (w - 4) / 2
	wall(Vector3.new(side, h, t), CFrame.new(-w / 2 + side / 2, h / 2, d / 2))
	wall(Vector3.new(side, h, t), CFrame.new(w / 2 - side / 2, h / 2, d / 2))
	wall(Vector3.new(4, h - 7, t), CFrame.new(0, 7 + (h - 7) / 2, d / 2))
	part(model, {
		Name = "Floor",
		Size = Vector3.new(w, 0.4, d),
		CFrame = cf * CFrame.new(0, 0.2, 0),
		Color = Color3.fromRGB(90, 80, 70),
		Material = Enum.Material.WoodPlanks,
	})
	-- Half-collapsed roof.
	part(model, {
		Name = "Roof",
		Size = Vector3.new(w + 1, 0.8, d * 0.6),
		CFrame = cf * CFrame.new(0, h - 0.5, -d * 0.2) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), 0, math.rad(rng:NextNumber(-6, 6))),
		Color = Color3.fromRGB(110, 60, 50),
		Material = Enum.Material.Slate,
	})
	model.Parent = parent
end

local function car(parent: Instance, cf: CFrame, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Wreck"
	local color = Color3.fromHSV(rng:NextNumber(), rng:NextNumber(0.2, 0.6), rng:NextNumber(0.35, 0.6))
	part(model, { Name = "Body", Size = Vector3.new(6, 2, 12), CFrame = cf * CFrame.new(0, 1.8, 0), Color = color, Material = Enum.Material.Metal })
	part(model, { Name = "Cabin", Size = Vector3.new(5.6, 1.8, 6), CFrame = cf * CFrame.new(0, 3.7, 0.8), Color = color:Lerp(Color3.new(0, 0, 0), 0.25), Material = Enum.Material.Metal })
	part(model, { Name = "Glass", Size = Vector3.new(5.7, 1.2, 0.3), CFrame = cf * CFrame.new(0, 3.8, -2.3), Color = Color3.fromRGB(40, 50, 60), Material = Enum.Material.Glass, Transparency = 0.3 })
	for _, x in { -2.9, 2.9 } do
		for _, z in { -3.8, 3.8 } do
			local wheel = part(model, {
				Name = "Wheel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.9, 2.2, 2.2),
				CFrame = cf * CFrame.new(x, 1.1, z),
				Color = Color3.fromRGB(25, 25, 28),
			})
			wheel.Material = Enum.Material.Rubber
		end
	end
	model.Parent = parent
end

local function tree(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local height = rng:NextNumber(7, 12)
	cylinder(model, position + Vector3.new(0, height / 2, 0), 1.6, height, {
		Name = "Trunk",
		Color = Color3.fromRGB(85, 62, 45),
		Material = Enum.Material.Wood,
	})
	local leafColor = Color3.fromHSV(rng:NextNumber(0.2, 0.3), 0.45, rng:NextNumber(0.3, 0.45))
	for i = 1, 2 do
		local size = rng:NextNumber(6, 9) - i
		part(model, {
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-1, 1), height + i * 1.8 - 1, rng:NextNumber(-1, 1))),
			Color = leafColor,
			Material = Enum.Material.Grass,
		})
	end
	model.Parent = parent
end

local function lamp(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "Lamp"
	cylinder(model, position + Vector3.new(0, 6, 0), 0.6, 12, { Name = "Pole", Color = COLORS.Metal, Material = Enum.Material.Metal })
	local bulb = part(model, {
		Name = "Bulb",
		Size = Vector3.new(1.4, 0.8, 1.4),
		CFrame = CFrame.new(position + Vector3.new(0, 12.2, 0)),
		Color = Color3.fromRGB(255, 200, 120),
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 26
	light.Brightness = 1.2
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Parent = bulb
	model.Parent = parent
end

local function sandbags(parent: Instance, cf: CFrame, length: number)
	local count = math.max(1, math.floor(length / 2.2))
	for row = 0, 1 do
		for i = 0, count - 1 - row do
			part(parent, {
				Name = "Sandbag",
				Size = Vector3.new(2.1, 1, 1.4),
				CFrame = cf * CFrame.new(-length / 2 + 1.1 + i * 2.2 + row * 1.1, 0.5 + row, 0),
				Color = Color3.fromRGB(160, 140, 100),
				Material = Enum.Material.Fabric,
			})
		end
	end
end

local function crates(parent: Instance, position: Vector3, rng: Random)
	for i = 1, rng:NextInteger(2, 4) do
		local size = rng:NextNumber(2.5, 3.5)
		part(parent, {
			Name = "Crate",
			Size = Vector3.new(size, size, size),
			CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-3, 3), size / 2 + (if i > 2 then size else 0), rng:NextNumber(-3, 3)))
				* CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0),
			Color = Color3.fromRGB(140, 105, 65),
			Material = Enum.Material.WoodPlanks,
		})
	end
end

local function spawnRuin(parent: Instance, position: Vector3, facing: Vector3)
	local cf = CFrame.lookAt(position, position + facing)
	for i = -1, 1, 2 do
		part(parent, {
			Name = "SpawnGatePillar",
			Size = Vector3.new(3, 14, 3),
			CFrame = cf * CFrame.new(i * 10, 7, 4) * CFrame.Angles(0, 0, math.rad(i * 4)),
			Color = Color3.fromRGB(70, 75, 70),
			Material = Enum.Material.Slate,
		})
	end
	local fog = part(parent, {
		Name = "ZombieSpawn",
		Size = Vector3.new(22, 1, 10),
		CFrame = cf * CFrame.new(0, 0.5, 4),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(110, 200, 90))
	emitter.LightEmission = 0.4
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(2, 4)
	emitter.Rate = 12
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Parent = fog
end

local function setupLighting()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.36
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(200, 160, 140)
	atmosphere.Decay = Color3.fromRGB(110, 80, 90)
	atmosphere.Glare = 0.4
	atmosphere.Haze = 1.8
	atmosphere.Parent = Lighting

	local correction = Instance.new("ColorCorrectionEffect")
	correction.TintColor = Color3.fromRGB(255, 236, 220)
	correction.Contrast = 0.08
	correction.Saturation = -0.05
	correction.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 20
	bloom.Threshold = 1.6
	bloom.Parent = Lighting

	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.06
	rays.Parent = Lighting
end

function MapBuilder.build(): Map
	local rng = Random.new(1337)
	local root = folder("Map", workspace)
	local terrainFolder = folder("Ground", root)
	local baseFolder = folder("Base", root)
	local decor = folder("Town", root)
	for _, name in { "Zombies", "Defenders", "Projectiles" } do
		folder(name, workspace)
	end

	setupLighting()

	-- Ground and the boundary.
	part(terrainFolder, {
		Name = "Ground",
		Size = Vector3.new(840, 2, 840),
		CFrame = CFrame.new(0, -1, 0),
		Color = COLORS.Grass,
		Material = Enum.Material.Grass,
	})
	for _, spec in { { 0, -410, 840, 20 }, { 0, 410, 840, 20 }, { -410, 0, 20, 840 }, { 410, 0, 20, 840 } } do
		part(terrainFolder, {
			Name = "Boundary",
			Size = Vector3.new(spec[3], 80, spec[4]),
			CFrame = CFrame.new(spec[1], 40, spec[2]),
			Transparency = 1,
		})
	end
	part(baseFolder, {
		Name = "Courtyard",
		Size = Vector3.new(HALF * 2, 0.2, HALF * 2),
		CFrame = CFrame.new(0, 0.1, 0),
		Color = COLORS.Concrete,
		Material = Enum.Material.Concrete,
		CanCollide = false,
	})

	-- Walls with gates on the north, east and west sides, and a closed south gate used for extraction.
	local h, g = HALF, GATE
	local corners = { Vector3.new(-h, 0, -h), Vector3.new(h, 0, -h), Vector3.new(h, 0, h), Vector3.new(-h, 0, h) }
	wallSegment(baseFolder, Vector3.new(-h - 2, 0, -h), Vector3.new(-g, 0, -h))
	wallSegment(baseFolder, Vector3.new(g, 0, -h), Vector3.new(h + 2, 0, -h))
	wallSegment(baseFolder, Vector3.new(-h - 2, 0, h), Vector3.new(-g, 0, h))
	wallSegment(baseFolder, Vector3.new(g, 0, h), Vector3.new(h + 2, 0, h))
	wallSegment(baseFolder, Vector3.new(h, 0, -h), Vector3.new(h, 0, -g))
	wallSegment(baseFolder, Vector3.new(h, 0, g), Vector3.new(h, 0, h))
	wallSegment(baseFolder, Vector3.new(-h, 0, -h), Vector3.new(-h, 0, -g))
	wallSegment(baseFolder, Vector3.new(-h, 0, g), Vector3.new(-h, 0, h))
	for _, corner in corners do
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
		for i = 1, #lane.Points - 1 do
			road(terrainFolder, lane.Points[i], lane.Points[i + 1], 20)
		end
		local first, second = lane.Points[1], lane.Points[2]
		spawnRuin(decor, first, (second - first).Unit)
		-- Lamps along the lane.
		for i = 2, #lane.Points - 2 do
			local a, b = lane.Points[i], lane.Points[i + 1]
			local dir = (b - a).Unit
			local side = Vector3.new(-dir.Z, 0, dir.X)
			lamp(decor, (a + b) / 2 + side * 13)
		end
	end

	-- Landing zone south of the base.
	local landingZone = Vector3.new(0, 0, 165)
	road(terrainFolder, Vector3.new(0, 0, h), landingZone, 18, COLORS.Dirt)
	cylinder(terrainFolder, landingZone + Vector3.new(0, 0.15, 0), Config.LandingZoneRadius * 2, 0.3, {
		Name = "Helipad",
		Color = Color3.fromRGB(45, 48, 52),
		Material = Enum.Material.Concrete,
		CanCollide = false,
	})
	cylinder(terrainFolder, landingZone + Vector3.new(0, 0.1, 0), Config.LandingZoneRadius * 2 + 2, 0.2, {
		Name = "HelipadRing",
		Color = COLORS.Hazard,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	for _, spec in { { -4, 0, 1.6, 12 }, { 4, 0, 1.6, 12 }, { 0, 0, 8, 1.6 } } do
		part(terrainFolder, {
			Name = "HelipadMark",
			Size = Vector3.new(spec[3], 0.1, spec[4]),
			CFrame = CFrame.new(landingZone + Vector3.new(spec[1], 0.35, spec[2])),
			Color = Color3.new(1, 1, 1),
			CanCollide = false,
		})
	end

	-- The core platform. The PowerCore model is placed on it by AssetLoader.
	local corePosition = Vector3.new(0, 0, 0)
	cylinder(baseFolder, corePosition + Vector3.new(0, 0.6, 0), 18, 1.2, {
		Name = "CorePlatform",
		Color = COLORS.Metal,
		Material = Enum.Material.DiamondPlate,
	})
	local coreHitbox = cylinder(baseFolder, corePosition + Vector3.new(0, 6, 0), 9, 11, {
		Name = "CoreHitbox",
		Transparency = 1,
	})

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
		cylinder(padFolder, position + Vector3.new(0, 0.15, 0), 7.8, 0.3, {
			Name = "PadGlow",
			Color = COLORS.PadGlow,
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		local pad = cylinder(padFolder, position + Vector3.new(0, 0.25, 0), 7, 0.5, {
			Name = "Pad" .. id,
			Color = COLORS.Pad,
			Material = Enum.Material.DiamondPlate,
		})
		pad:SetAttribute("PadId", id)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "HirePrompt"
		prompt.ActionText = "Hire defender"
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

	-- Cover inside the base.
	for _, gate in { { Vector3.new(0, 0, -h + 10), 0 }, { Vector3.new(h - 10, 0, 0), 90 }, { Vector3.new(-h + 10, 0, 0), 90 } } do
		for i = -1, 1, 2 do
			sandbags(baseFolder, CFrame.new(gate[1]) * CFrame.Angles(0, math.rad(gate[2]), 0) * CFrame.new(i * 22, 0, 0), 8)
		end
	end
	for _, position in { Vector3.new(-48, 0, -48), Vector3.new(48, 0, -48), Vector3.new(-48, 0, 48), Vector3.new(48, 0, 48), Vector3.new(-30, 0, 40), Vector3.new(30, 0, 40) } do
		crates(baseFolder, position, rng)
	end
	for _, position in { Vector3.new(-24, 0, -24), Vector3.new(24, 0, -24), Vector3.new(-24, 0, 24), Vector3.new(24, 0, 24) } do
		lamp(baseFolder, position)
	end

	-- The ruined town around the base, kept clear of the lanes and the landing zone path.
	local placed: { Vector3 } = {}
	local function free(position: Vector3, clearance: number): boolean
		if math.abs(position.X) < HALF + 22 and math.abs(position.Z) < HALF + 22 then
			return false
		end
		if math.abs(position.X) < 36 and position.Z > HALF - 4 and position.Z < 215 then
			return false
		end
		for _, lane in lanes do
			for i = 1, #lane.Points - 1 do
				if segmentDistance(position, lane.Points[i], lane.Points[i + 1]) < 16 + clearance then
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
			local position = Vector3.new(rng:NextNumber(-360, 360), 0, rng:NextNumber(-360, 360))
			if free(position, clearance) then
				table.insert(placed, position)
				made += 1
				build(position, rng:NextNumber(0, 360))
			end
		end
	end
	scatter(24, 16, function(position, yaw)
		house(decor, CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0), rng:NextNumber(14, 22), rng:NextNumber(12, 18), rng:NextNumber(10, 16), rng)
	end)
	scatter(16, 8, function(position, yaw)
		car(decor, CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), math.rad(rng:NextNumber(-4, 4))), rng)
	end)
	scatter(60, 5, function(position)
		tree(decor, position, rng)
	end)

	local playerSpawn = Instance.new("SpawnLocation")
	playerSpawn.Name = "PlayerSpawn"
	playerSpawn.Anchored = true
	playerSpawn.Neutral = true
	playerSpawn.Duration = 2
	playerSpawn.Size = Vector3.new(14, 1, 10)
	playerSpawn.CFrame = CFrame.new(0, 0.5, 42) * CFrame.Angles(0, math.rad(180), 0)
	playerSpawn.Color = Color3.fromRGB(45, 90, 160)
	playerSpawn.Material = Enum.Material.SmoothPlastic
	playerSpawn.TopSurface = Enum.SurfaceType.Smooth
	playerSpawn.Parent = baseFolder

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
