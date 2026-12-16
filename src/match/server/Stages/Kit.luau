-- Building blocks shared by every stage: part helpers, lights, the core platform, the defence pads,
-- the player spawn, the extraction gate and landing pad, zombie breach points, scatter placement and
-- weather. Each stage module (Outpost, Dockyard, RelayStation) builds its map from these and returns
-- the same Map shape, so the match systems don't care which stage is running.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Game)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local Kit = {}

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
	Lighting: { Start: StageLighting.Preset, End: StageLighting.Preset },
	-- Optional, per stage: where bots stand guard (one per lane entry), where the ammo crates go, and
	-- waypoints from the middle of the base through the extraction gate to the landing zone.
	BotPosts: { Vector3 }?,
	ResupplyPositions: { Vector3 }?,
	ExtractionRoute: { Vector3 }?,
	StageId: string?,
	DisplayName: string?,
}
export type Stage = {
	Id: string,
	DisplayName: string,
	Description: string,
	Lighting: { Start: StageLighting.Preset, End: StageLighting.Preset },
	build: () -> Map,
}

Kit.COLORS = {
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
	Sodium = Color3.fromRGB(255, 190, 120),
	Warning = Color3.fromRGB(255, 60, 50),
}
local COLORS = Kit.COLORS

---------------------------------------------------------------------------------------------------
-- Primitives

function Kit.part(parent: Instance, props: { [string]: any }): Part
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
function Kit.deco(parent: Instance, props: { [string]: any }): Part
	local p = Kit.part(parent, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- A wedge: full height at its back (+Z), sloping down to its front (-Z). `props.CanCollide = false`
-- makes it decoration.
function Kit.wedge(parent: Instance, props: { [string]: any }): WedgePart
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	if props.CanCollide == false then
		p.CanQuery = false
		p.CanTouch = false
	end
	p.Parent = parent
	return p
end

-- A walkable ramp from `from` (low or high) to `to`, `width` wide, its top surface passing through both
-- points. Built as a wedge on the lower end's level.
function Kit.ramp(parent: Instance, from: Vector3, to: Vector3, width: number, props: { [string]: any }?): WedgePart
	local low, high = from, to
	if from.Y > to.Y then
		low, high = to, from
	end
	local flatLow = Vector3.new(low.X, 0, low.Z)
	local flatHigh = Vector3.new(high.X, 0, high.Z)
	local length = (flatHigh - flatLow).Magnitude
	local rise = math.max(0.05, high.Y - low.Y)
	local mid = (flatLow + flatHigh) / 2
	-- A wedge is full height at its back (+Z) and slopes down to its front (-Z), so face it at the low end.
	local cf = CFrame.lookAt(Vector3.new(mid.X, low.Y + rise / 2, mid.Z), Vector3.new(low.X, low.Y + rise / 2, low.Z))
	local base = { Name = "Ramp", Size = Vector3.new(width, rise, length), CFrame = cf, Color = COLORS.Concrete, Material = Enum.Material.Concrete }
	for key, value in props or {} do
		base[key] = value
	end
	return Kit.wedge(parent, base)
end

-- Roblox cylinders run along their X axis; this stands one upright.
function Kit.cylinder(parent: Instance, position: Vector3, diameter: number, height: number, props: { [string]: any }): Part
	local p = Kit.part(parent, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

function Kit.light(parent: BasePart, color: Color3, range: number, brightness: number): PointLight
	local pointLight = Instance.new("PointLight")
	pointLight.Color = color
	pointLight.Range = range
	pointLight.Brightness = brightness
	pointLight.Shadows = false
	pointLight.Parent = parent
	return pointLight
end

-- A spotlight shining out of the part's front face (point the part's -Z where the light goes).
function Kit.spot(parent: BasePart, color: Color3, range: number, brightness: number, angle: number, shadows: boolean?): SpotLight
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = angle
	spot.Range = range
	spot.Brightness = brightness
	spot.Color = color
	spot.Shadows = shadows == true
	spot.Parent = parent
	return spot
end

function Kit.folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A thin beam between two points (frames, cables, wires).
function Kit.beam(parent: Instance, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?): Part
	local length = (b - a).Magnitude
	return Kit.deco(parent, {
		Name = "Beam",
		Size = Vector3.new(thickness, thickness, length),
		CFrame = CFrame.lookAt((a + b) / 2, b),
		Color = color,
		Material = material or Enum.Material.Metal,
	})
end

-- Distance from point p to segment ab on the ground plane.
function Kit.segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

-- Distance from p to the nearest lane on the ground plane.
function Kit.laneDistance(p: Vector3, lanes: { Lane }): number
	local best = math.huge
	for _, lane in lanes do
		for i = 1, #lane.Points - 1 do
			best = math.min(best, Kit.segmentDistance(p, lane.Points[i], lane.Points[i + 1]))
		end
	end
	return best
end

-- A flat strip on the ground between two points (a dirt trail, a road marking). `y` is the ground level.
-- Strips overlap where a trail bends, so each sits a little higher than the last to keep them from
-- flickering through each other.
local trailCount = 0
function Kit.trail(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3?, material: Enum.Material?, y: number?): Part
	trailCount += 1
	local level = (y or 0) + 0.05 + (trailCount % 4) * 0.03
	local mid = (a + b) / 2
	local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	return Kit.deco(parent, {
		Name = "Trail",
		Size = Vector3.new(width, 0.2, length + width * 0.5),
		CFrame = CFrame.lookAt(Vector3.new(mid.X, level, mid.Z), Vector3.new(b.X, level, b.Z)),
		Color = color or COLORS.Mud,
		Material = material or Enum.Material.Mud,
	})
end

---------------------------------------------------------------------------------------------------
-- Props

function Kit.sandbags(parent: Instance, cf: CFrame, length: number)
	local count = math.max(1, math.floor(length / 2.2))
	for row = 0, 1 do
		for i = 0, count - 1 - row do
			Kit.part(parent, {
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
function Kit.barricade(parent: Instance, cf: CFrame, color: Color3?)
	local model = Instance.new("Model")
	model.Name = "Barricade"
	local concrete = color or COLORS.Concrete
	Kit.part(model, { Name = "Barrier", Size = Vector3.new(8, 1.4, 2.2), CFrame = cf * CFrame.new(0, 0.7, 0), Color = concrete, Material = Enum.Material.Concrete })
	Kit.part(model, { Name = "Barrier", Size = Vector3.new(8, 1.6, 1.2), CFrame = cf * CFrame.new(0, 2.2, 0), Color = concrete, Material = Enum.Material.Concrete })
	for i = -3, 3, 2 do
		Kit.deco(model, {
			Name = "Stripe",
			Size = Vector3.new(0.7, 1.2, 2.25),
			CFrame = cf * CFrame.new(i, 0.8, 0) * CFrame.Angles(0, 0, math.rad(30)),
			Color = COLORS.Hazard,
		})
	end
	-- Barbed wire: a zig-zag of thin wires over three posts.
	local top = cf * CFrame.new(0, 3.3, 0)
	for _, x in { -3.6, 0, 3.6 } do
		Kit.deco(model, { Name = "WirePost", Size = Vector3.new(0.15, 1.4, 0.15), CFrame = top * CFrame.new(x, 0.5, 0), Color = COLORS.Wire, Material = Enum.Material.Metal })
	end
	local points = {}
	for i = 0, 10 do
		local x = -3.8 + i * 0.76
		local angle = i * math.pi / 2
		table.insert(points, (top * CFrame.new(x, 0.55 + math.sin(angle) * 0.5, math.cos(angle) * 0.5)).Position)
	end
	for i = 1, #points - 1 do
		Kit.beam(model, points[i], points[i + 1], 0.08, COLORS.Wire)
	end
	model.Parent = parent
end

function Kit.lightPost(parent: Instance, position: Vector3, color: Color3?)
	local glow = color or COLORS.Teal
	local model = Instance.new("Model")
	model.Name = "LightPost"
	Kit.part(model, { Name = "Pole", Size = Vector3.new(0.6, 11, 0.6), CFrame = CFrame.new(position + Vector3.new(0, 5.5, 0)), Color = COLORS.Metal, Material = Enum.Material.Metal })
	local bar = Kit.deco(model, {
		Name = "Lamp",
		Size = Vector3.new(0.5, 2.6, 0.5),
		CFrame = CFrame.new(position + Vector3.new(0, 10.4, 0)),
		Color = glow,
		Material = Enum.Material.Neon,
	})
	Kit.light(bar, glow, 22, 1.1)
	model.Parent = parent
end

function Kit.crates(parent: Instance, position: Vector3, rng: Random)
	for i = 1, rng:NextInteger(2, 4) do
		local size = rng:NextNumber(2.5, 3.5)
		local crate = Kit.part(parent, {
			Name = "SupplyCrate",
			Size = Vector3.new(size, size, size),
			CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-3, 3), size / 2 + (if i > 2 then size else 0), rng:NextNumber(-3, 3)))
				* CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0),
			Color = Color3.fromRGB(58, 66, 60),
			Material = Enum.Material.Metal,
		})
		Kit.deco(parent, {
			Name = "CrateStrip",
			Size = Vector3.new(size + 0.05, 0.25, size + 0.05),
			CFrame = crate.CFrame,
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
	end
end

function Kit.rock(parent: Instance, position: Vector3, rng: Random, color: Color3?, scale: number?): Part
	local size = rng:NextNumber(3, 8) * (scale or 1)
	return Kit.part(parent, {
		Name = "Rock",
		Size = Vector3.new(size, size * rng:NextNumber(0.5, 0.9), size * rng:NextNumber(0.7, 1.2)),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.25, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), math.rad(rng:NextNumber(0, 180)), math.rad(rng:NextNumber(-15, 15))),
		Color = color or Color3.fromRGB(62, 66, 70),
		Material = Enum.Material.Slate,
	})
end

-- The glowing mist where the horde comes in. `frame` builds what stands around it (an arch of rocks by
-- default); pass `false` for none.
function Kit.breachPoint(parent: Instance, position: Vector3, facing: Vector3, options: { RockColor: Color3?, FogColor: Color3?, Arch: boolean? }?)
	local opts = options or {}
	local cf = CFrame.lookAt(position, position + facing)
	local rockColor = opts.RockColor or Color3.fromRGB(50, 56, 54)
	if opts.Arch ~= false then
		-- A broken stone arch.
		for i = -1, 1, 2 do
			Kit.part(parent, {
				Name = "BreachRock",
				Size = Vector3.new(4, 16, 4),
				CFrame = cf * CFrame.new(i * 11, 7, 4) * CFrame.Angles(0, 0, math.rad(i * 8)),
				Color = rockColor,
				Material = Enum.Material.Slate,
			})
		end
		Kit.deco(parent, { Name = "BreachRock", Size = Vector3.new(20, 3, 4), CFrame = cf * CFrame.new(0, 15.5, 4) * CFrame.Angles(0, 0, math.rad(6)), Color = rockColor, Material = Enum.Material.Slate })
	end
	local fogColor = opts.FogColor or Color3.fromRGB(110, 220, 120)
	local fog = Kit.deco(parent, {
		Name = "ZombieSpawn",
		Size = Vector3.new(22, 1, 10),
		CFrame = cf * CFrame.new(0, 0.5, 4),
		Transparency = 1,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(fogColor)
	emitter.LightEmission = 0.5
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(2, 4)
	emitter.Rate = 14
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Parent = fog
	Kit.light(fog, fogColor:Lerp(Color3.new(1, 1, 1), 0.15), 26, 1.5)
end

---------------------------------------------------------------------------------------------------
-- Pieces every stage has

-- Zombies, Defenders and Projectiles folders in the workspace, used by the match systems.
function Kit.worldFolders()
	for _, name in { "Zombies", "Defenders", "Projectiles" } do
		if not workspace:FindFirstChild(name) then
			Kit.folder(name, workspace)
		end
	end
end

-- A ground slab `size` wide centred on `center` (its top at center.Y), plus invisible walls at the edge.
function Kit.ground(parent: Instance, center: Vector3, size: Vector2, color: Color3, material: Enum.Material, props: { [string]: any }?): Part
	local base = {
		Name = "Ground",
		Size = Vector3.new(size.X, 2, size.Y),
		CFrame = CFrame.new(center - Vector3.new(0, 1, 0)),
		Color = color,
		Material = material,
	}
	for key, value in props or {} do
		base[key] = value
	end
	return Kit.part(parent, base)
end

-- Invisible walls around a square play area of half-width `half`, `height` tall from `bottom`.
function Kit.boundary(parent: Instance, half: number, bottom: number, height: number)
	local span = half * 2 + 20
	for _, spec in { { 0, -half, span, 20 }, { 0, half, span, 20 }, { -half, 0, 20, span }, { half, 0, 20, span } } do
		local x, z = spec[1], spec[2]
		local offset = Vector3.new(if x < 0 then -10 elseif x > 0 then 10 else 0, 0, if z < 0 then -10 elseif z > 0 then 10 else 0)
		Kit.part(parent, {
			Name = "Boundary",
			Size = Vector3.new(spec[3], height, spec[4]),
			CFrame = CFrame.new(Vector3.new(x, bottom + height / 2, z) + offset),
			Transparency = 1,
		})
	end
end

-- An invisible wall between two ground points that keeps people out of the water or off a ledge.
function Kit.barrier(parent: Instance, a: Vector3, b: Vector3, height: number?): Part
	local h = height or 14
	local mid = (a + b) / 2
	local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	return Kit.part(parent, {
		Name = "Boundary",
		Size = Vector3.new(1, h, length + 1),
		CFrame = CFrame.lookAt(Vector3.new(mid.X, mid.Y + h / 2, mid.Z), Vector3.new(b.X, mid.Y + h / 2, b.Z)),
		Transparency = 1,
	})
end

-- The platform the reactor stands on, and the invisible hitbox zombies and players hit.
function Kit.corePlatform(parent: Instance, corePosition: Vector3, ringColor: Color3?): BasePart
	Kit.cylinder(parent, corePosition + Vector3.new(0, 0.6, 0), 24, 1.2, { Name = "CorePlatform", Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
	Kit.cylinder(parent, corePosition + Vector3.new(0, 0.5, 0), 25.2, 0.8, { Name = "CorePlatformRing", Color = ringColor or COLORS.Teal, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
	return Kit.cylinder(parent, corePosition + Vector3.new(0, 6.5, 0), 14, 12, { Name = "CoreHitbox", Transparency = 1 })
end

-- Defence pads at { position, facing } pairs. Each gets a "Pad<id>" part with a PadId attribute and the
-- HirePrompt (G / D-pad up) that DefenderService listens to.
function Kit.pads(root: Instance, specs: { { Vector3 } }, glowColor: Color3?): { Pad }
	local pads: { Pad } = {}
	local padFolder = Kit.folder("Pads", root)
	for id, spec in specs do
		local position = spec[1]
		Kit.cylinder(padFolder, position + Vector3.new(0, 0.15, 0), 8, 0.3, { Name = "PadGlow", Color = glowColor or COLORS.Teal, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
		local pad = Kit.cylinder(padFolder, position + Vector3.new(0, 0.25, 0), 7, 0.5, { Name = "Pad" .. id, Color = COLORS.Pad, Material = Enum.Material.DiamondPlate })
		pad:SetAttribute("PadId", id)
		for k = 0, 3 do
			local angle = math.rad(45 + k * 90)
			Kit.deco(padFolder, {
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
	return pads
end

-- Where players appear: a 14×10 SpawnLocation standing on the ground at `position` (its top at Y + 1).
function Kit.playerSpawn(parent: Instance, position: Vector3, facing: Vector3?, ringColor: Color3?): SpawnLocation
	local look = facing or Vector3.new(0, 0, -1)
	local cf = CFrame.lookAt(position + Vector3.new(0, 0.5, 0), position + Vector3.new(look.X, 0.5, look.Z))
	local playerSpawn = Instance.new("SpawnLocation")
	playerSpawn.Name = "PlayerSpawn"
	playerSpawn.Anchored = true
	playerSpawn.Neutral = true
	playerSpawn.Duration = 2
	playerSpawn.Size = Vector3.new(14, 1, 10)
	playerSpawn.CFrame = cf
	playerSpawn.Color = Color3.fromRGB(30, 80, 90)
	playerSpawn.Material = Enum.Material.DiamondPlate
	playerSpawn.TopSurface = Enum.SurfaceType.Smooth
	playerSpawn.Parent = parent
	Kit.deco(parent, { Name = "SpawnRing", Size = Vector3.new(14.6, 0.2, 10.6), CFrame = cf * CFrame.new(0, 0.45, 0), Color = ringColor or COLORS.Teal, Material = Enum.Material.Neon, Transparency = 0.5 })
	return playerSpawn
end

-- The extraction gate: a door that sinks into the ground when the chopper arrives. `closed` is the
-- door's centre when shut; `width` × `height` its size; the door is 2.5 thick along the CFrame's Z.
function Kit.extractionGate(parent: Instance, closed: CFrame, width: number, height: number): (Model, () -> (), () -> ())
	local model = Instance.new("Model")
	model.Name = "SouthGate"
	model.Parent = parent
	local door = Kit.part(model, {
		Name = "Door",
		Size = Vector3.new(width, height, 2.5),
		CFrame = closed,
		Color = COLORS.Metal,
		Material = Enum.Material.DiamondPlate,
	})
	model.PrimaryPart = door
	for i = -1, 1, 2 do
		Kit.part(model, {
			Name = "HazardStripe",
			Size = Vector3.new(width - 0.5, 1, 2.7),
			CFrame = closed * CFrame.new(0, i * height * 0.31, 0),
			Color = COLORS.Hazard,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		})
	end
	Kit.part(model, {
		Name = "DoorLight",
		Size = Vector3.new(width - 2.5, 0.4, 2.7),
		CFrame = closed,
		Color = COLORS.Orange,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	local function open()
		model:PivotTo(closed - Vector3.new(0, height - 0.5, 0))
		door.CanCollide = false
	end
	local function close()
		model:PivotTo(closed)
		door.CanCollide = true
	end
	return model, open, close
end

-- The chopper's landing pad (radius Config.LandingZoneRadius) with markings and beacons, at `center`
-- (its surface at center.Y). `solid` makes the pad itself walkable (for pads that aren't on the ground).
function Kit.helipad(parent: Instance, center: Vector3, solid: boolean?)
	local radius = Config.LandingZoneRadius
	Kit.cylinder(parent, center + Vector3.new(0, 0.15, 0), radius * 2, 0.3, {
		Name = "Helipad",
		Color = Color3.fromRGB(38, 42, 48),
		Material = Enum.Material.DiamondPlate,
		CanCollide = solid == true,
	})
	Kit.cylinder(parent, center + Vector3.new(0, 0.1, 0), radius * 2 + 2, 0.2, {
		Name = "HelipadRing",
		Color = COLORS.Teal,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	for _, spec in { { -4, 0, 1.6, 12 }, { 4, 0, 1.6, 12 }, { 0, 0, 8, 1.6 } } do
		Kit.deco(parent, {
			Name = "HelipadMark",
			Size = Vector3.new(spec[3], 0.1, spec[4]),
			CFrame = CFrame.new(center + Vector3.new(spec[1], 0.35, spec[2])),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
	end
	for i = 0, 7 do
		local angle = math.rad(i * 45)
		local beacon = Kit.deco(parent, {
			Name = "PadBeacon",
			Size = Vector3.new(0.8, 0.8, 0.8),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * (radius + 2), 0.5, math.sin(angle) * (radius + 2))),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
		if i % 2 == 0 then
			Kit.light(beacon, COLORS.Orange, 14, 1)
		end
	end
end

-- A tall mast with a cluster of floodlights aimed at `target`.
function Kit.floodMast(parent: Instance, position: Vector3, target: Vector3, height: number, color: Color3?, lamps: number?)
	local glow = color or COLORS.Sodium
	local model = Instance.new("Model")
	model.Name = "FloodMast"
	Kit.part(model, { Name = "Mast", Size = Vector3.new(1.4, height, 1.4), CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)), Color = COLORS.Metal, Material = Enum.Material.Metal })
	Kit.part(model, { Name = "MastBase", Size = Vector3.new(3, 1.2, 3), CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)), Color = COLORS.Concrete, Material = Enum.Material.Concrete })
	local top = position + Vector3.new(0, height, 0)
	local toward = Vector3.new(target.X - position.X, 0, target.Z - position.Z)
	local dir = if toward.Magnitude > 0.1 then toward.Unit else Vector3.new(0, 0, -1)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	Kit.deco(model, { Name = "LampBar", Size = Vector3.new(7, 0.6, 0.6), CFrame = CFrame.lookAt(top + Vector3.new(0, 0.6, 0), top + Vector3.new(0, 0.6, 0) + side), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	local count = lamps or 3
	for i = 1, count do
		local offset = (i - (count + 1) / 2) * 2.2
		local lampPosition = top + side * offset + dir * 0.8 + Vector3.new(0, 1.2, 0)
		local lamp = Kit.deco(model, {
			Name = "Floodlight",
			Size = Vector3.new(1.8, 1.4, 0.6),
			CFrame = CFrame.lookAt(lampPosition, target),
			Color = glow,
			Material = Enum.Material.Neon,
		})
		if i == math.ceil(count / 2) then
			Kit.spot(lamp, glow, 60, 2.2, 60, true)
		end
	end
	-- Red aircraft-warning light on top.
	local warning = Kit.deco(model, { Name = "WarningLight", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.8, CFrame = CFrame.new(top + Vector3.new(0, 2.4, 0)), Color = COLORS.Warning, Material = Enum.Material.Neon })
	Kit.light(warning, COLORS.Warning, 8, 0.8)
	model.Parent = parent
end

-- Falling weather over the play area: invisible emitter slabs at `height` covering `area` (a square of
-- half-width `half` around `center`). Kind "Rain" or "Snow".
function Kit.weather(parent: Instance, kind: string, center: Vector3, half: number, height: number)
	local folder = Kit.folder("Weather", parent)
	local tiles = 3
	local tile = half * 2 / tiles
	for i = 0, tiles - 1 do
		for j = 0, tiles - 1 do
			local slab = Kit.deco(folder, {
				Name = kind .. "Emitter",
				Size = Vector3.new(tile, 1, tile),
				CFrame = CFrame.new(center + Vector3.new(-half + tile * (i + 0.5), height, -half + tile * (j + 0.5))),
				Transparency = 1,
			})
			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = kind
			emitter.EmissionDirection = Enum.NormalId.Bottom
			emitter.Shape = Enum.ParticleEmitterShape.Box
			emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			emitter.LightInfluence = 1
			if kind == "Rain" then
				emitter.Color = ColorSequence.new(Color3.fromRGB(190, 205, 220))
				emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
				emitter.Size = NumberSequence.new(0.06)
				emitter.Squash = NumberSequence.new(-3.5)
				emitter.Transparency = NumberSequence.new(0.45)
				emitter.Lifetime = NumberRange.new(1.2, 1.5)
				emitter.Speed = NumberRange.new(70, 80)
				emitter.Acceleration = Vector3.new(4, 0, 2)
				emitter.Rate = 220
				emitter.LightEmission = 0.1
			else
				emitter.Color = ColorSequence.new(Color3.fromRGB(240, 246, 255))
				emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.16) })
				emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.85, 0.3), NumberSequenceKeypoint.new(1, 1) })
				emitter.Lifetime = NumberRange.new(7, 9)
				emitter.Speed = NumberRange.new(5, 8)
				emitter.SpreadAngle = Vector2.new(12, 12)
				emitter.RotSpeed = NumberRange.new(-60, 60)
				emitter.Acceleration = Vector3.new(1.5, 0, 0.8)
				emitter.Rate = 30
				emitter.LightEmission = 0.3
			end
			emitter.Parent = slab
		end
	end
end

-- Places things at random spots in a square of half-width `half` around `center`, keeping
-- `clearance` from each other and wherever `free(position, clearance)` says no.
export type Scatter = (count: number, clearance: number, build: (Vector3, number) -> ()) -> ()
function Kit.scatter(rng: Random, center: Vector3, half: number, free: (Vector3, number) -> boolean): Scatter
	local placed: { Vector3 } = {}
	return function(count: number, clearance: number, build: (Vector3, number) -> ())
		local attempts = 0
		local made = 0
		while made < count and attempts < count * 40 do
			attempts += 1
			local position = center + Vector3.new(rng:NextNumber(-half, half), 0, rng:NextNumber(-half, half))
			local ok = free(position, clearance)
			if ok then
				for _, other in placed do
					if (other - position).Magnitude < clearance * 2 then
						ok = false
						break
					end
				end
			end
			if ok then
				table.insert(placed, position)
				made += 1
				build(position, made)
			end
		end
	end
end

return Kit
