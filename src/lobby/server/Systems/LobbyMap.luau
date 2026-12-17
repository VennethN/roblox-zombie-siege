-- Builds the lobby at server start: the Kiln, an old kiln-works turned waystation for the heroes
-- (docs/FANTASY.md), at night under the moon. Its cobbled yard and the grass field round it are terrain,
-- everything else parts. A timber palisade rings the yard, lantern masts and braziers light it, the
-- Kiln's own wardfire burns in the middle, a fire pit warms the speaking-stone tent, and the stone
-- terrace in front of the brick hall holds a plinth for each of the six heroes under lanterns. Three
-- rune circles (the squad pads) stand in the yard; players arrive by the gate.
local Lighting = game:GetService("Lighting")

local LobbyMap = {}

export type Pad = {
	Id: number,
	Name: string,
	Position: Vector3,
	Radius: number,
	Part: BasePart,
	Label: TextLabel,
	Sub: TextLabel,
	Info: TextLabel,
	Ring: BasePart,
	Exit: Vector3,
}
export type Map = { Folder: Folder, Pads: { Pad }, Pedestals: { CFrame }, Spawn: SpawnLocation }

local PAD_RADIUS = 8
local CLASS_COUNT = 6

-- Yard bounds.
local MIN_X, MAX_X = -84, 84
local MIN_Z, MAX_Z = -66, 64

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local COLORS = {
	Asphalt = rgb(40, 42, 44),
	Concrete = rgb(110, 110, 106),
	Steel = rgb(70, 74, 78),
	SteelDark = rgb(40, 42, 46),
	Brick = rgb(92, 54, 44),
	Corrugated = rgb(96, 100, 100),
	Sandbag = rgb(118, 106, 80),
	Canvas = rgb(88, 86, 62),
	Olive = rgb(66, 72, 50),
	Wood = rgb(110, 84, 58),
	Sodium = rgb(255, 170, 90),
	SodiumLight = rgb(255, 158, 78),
	Warm = rgb(255, 196, 128),
	WarmLight = rgb(255, 184, 116),
	Cold = rgb(232, 238, 255),
	ColdLight = rgb(218, 228, 255),
	Fire = rgb(255, 126, 46),
	Paint = rgb(190, 156, 44),
	Text = rgb(226, 220, 200),
	Window = rgb(214, 152, 96),
	-- The waystation's fantasy dressing: weathered timber, dressed stone, iron, banner cloth and runes.
	Timber = rgb(96, 72, 50),
	TimberDark = rgb(62, 46, 34),
	Stone = rgb(104, 100, 92),
	Iron = rgb(46, 42, 40),
	Rune = rgb(90, 178, 210),
	BannerRed = rgb(118, 36, 32),
	BannerBlue = rgb(44, 52, 92),
	Gold = rgb(176, 140, 64),
}

-- Weathering (as in the match maps' Kit.weather): each repeated surface a slightly different shade, from
-- its position.
local GRIME = rgb(58, 54, 48)
local function hash(x: number, y: number, z: number): number
	local n = math.sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453
	return n - math.floor(n)
end
local function weather(color: Color3, at: Vector3, amount: number?): Color3
	local a = amount or 0.07
	local h, s, v = color:ToHSV()
	local jitter = hash(at.X, at.Y, at.Z) * 2 - 1
	local patch = math.noise(at.X / 37.3 + 0.31, at.Z / 37.3 + 0.17, 2.9)
	v = math.clamp(v * (1 + a * (0.65 * jitter + 1.1 * patch)), 0, 1)
	s = math.clamp(s * (1 + a * 0.8 * (hash(at.Z, at.X, at.Y) * 2 - 1)), 0, 1)
	local dirt = math.clamp(hash(at.Y + 3.7, at.Z, at.X) - 0.55, 0, 1) * a * 2.2
	return Color3.fromHSV(h, s, v):Lerp(GRIME, dirt)
end

-- Parts default to Concrete (the place uses the 2022 materials; SmoothPlastic would read as a toy).
local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Concrete
	if props.Shape then
		p.Shape = props.Shape
	end
	for key, value in props do
		if key ~= "Shape" and key ~= "CFrame" then
			(p :: any)[key] = value
		end
	end
	if props.CFrame then
		p.CFrame = props.CFrame
	end
	p.Parent = parent
	return p
end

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

local function pointLight(parent: BasePart, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = parent
end

local function spotLight(parent: BasePart, color: Color3, range: number, brightness: number, angle: number, shadows: boolean, face: Enum.NormalId?)
	local light = Instance.new("SpotLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Angle = angle
	light.Shadows = shadows
	light.Face = face or Enum.NormalId.Front
	light.Parent = parent
end

local function surfaceText(target: BasePart, face: Enum.NormalId, lines: { { Text: string, Size: number, Color: Color3, Font: Enum.Font? } })
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.LightInfluence = 0.6
	gui.Brightness = 1.2
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = target
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = gui
	for order, line in lines do
		local label = Instance.new("TextLabel")
		label.LayoutOrder = order
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, -40, 0, line.Size)
		label.Font = line.Font or Enum.Font.Oswald
		label.TextScaled = true
		label.TextColor3 = line.Color
		label.TextStrokeTransparency = 0.8
		label.Text = line.Text
		label.Parent = gui
	end
end

local function padBillboard(parent: BasePart, name: string): (TextLabel, TextLabel, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SquadBoard"
	gui.Size = UDim2.fromOffset(270, 116)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 140
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Parent = parent
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0.4, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.Oswald
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.4
	title.Text = name
	title.Parent = gui
	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromScale(0, 0.42)
	sub.Size = UDim2.new(1, 0, 0.28, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = COLORS.Text
	sub.TextStrokeTransparency = 0.4
	sub.Text = "Step on to join · 0/4"
	sub.Parent = gui
	-- The squad's campaign and difficulty.
	local info = Instance.new("TextLabel")
	info.Name = "Info"
	info.Position = UDim2.fromScale(0, 0.73)
	info.Size = UDim2.new(1, 0, 0.24, 0)
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.GothamBold
	info.TextScaled = true
	info.TextColor3 = rgb(170, 176, 180)
	info.TextStrokeTransparency = 0.4
	info.Text = "Host picks campaign and difficulty"
	info.Parent = gui
	return title, sub, info
end

-- A moonlit night over the waystation (Future lighting and the 2022 materials, as in the match): the
-- environment's light and reflections at full strength, a high moon and blue-violet ambient that keep the
-- yard readable, warm lanterns, braziers and the wardfire against it, a clear sky full of stars with a
-- little high cloud, and a bloom that only catches fires, lanterns and runes.
local function setupLighting()
	Lighting.ClockTime = 23.4
	Lighting.Brightness = 1.8
	Lighting.ExposureCompensation = 0.35
	Lighting.Ambient = rgb(28, 28, 44)
	Lighting.OutdoorAmbient = rgb(64, 66, 102)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.ShadowSoftness = 0.35
	Lighting.GlobalShadows = true
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.24
	atmosphere.Color = rgb(70, 72, 108)
	atmosphere.Decay = rgb(28, 26, 50)
	atmosphere.Glare = 0
	atmosphere.Haze = 1.6
	atmosphere.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 26
	bloom.Threshold = 1.15
	bloom.Parent = Lighting
	local correction = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect")
	correction.TintColor = rgb(228, 226, 255)
	correction.Contrast = 0.12
	correction.Saturation = -0.03
	correction.Brightness = 0.01
	correction.Parent = Lighting
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect") or Instance.new("SunRaysEffect")
	rays.Intensity = 0
	rays.Spread = 0.4
	rays.Parent = Lighting
	local depth = Lighting:FindFirstChildOfClass("DepthOfFieldEffect") or Instance.new("DepthOfFieldEffect")
	depth.FarIntensity = 0.05
	depth.FocusDistance = 100
	depth.InFocusRadius = 150
	depth.NearIntensity = 0
	depth.Parent = Lighting
	local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
	sky.StarCount = 4500
	sky.MoonAngularSize = 15
	sky.CelestialBodiesShown = true
	sky.Parent = Lighting
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.42
	clouds.Density = 0.34
	clouds.Color = rgb(64, 68, 100)
	clouds.Parent = workspace.Terrain
end

-- The ground as terrain, its surface at y = 0 (smooth terrain's surface lies 2 studs above a filled
-- block's top): grass outside, a trodden band of earth along the palisade, the yard's cobbles.
local function ground()
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(Enum.Material.Grass, rgb(50, 60, 40))
	terrain:SetMaterialColor(Enum.Material.Ground, rgb(56, 50, 40))
	terrain:SetMaterialColor(Enum.Material.Mud, rgb(44, 38, 30))
	terrain:SetMaterialColor(Enum.Material.Cobblestone, rgb(88, 84, 78))
	-- No grass blades: Terrain.Decoration and GrassLength can only be set by plugins and Open Cloud, not by
	-- game scripts (a live server refuses the write and the whole build stops).
	terrain:FillBlock(CFrame.new(0, -6, 0), Vector3.new(424, 8, 424), Enum.Material.Grass)
	terrain:FillBlock(CFrame.new(0, -6, -1), Vector3.new(MAX_X - MIN_X + 20, 8, MAX_Z - MIN_Z + 20), Enum.Material.Ground)
	local patches = Random.new(11)
	for _ = 1, 10 do
		local x = patches:NextNumber(MIN_X - 40, MAX_X + 40)
		local z = patches:NextNumber(MIN_Z - 30, MAX_Z + 40)
		terrain:FillBlock(CFrame.new(x, -6, z) * CFrame.Angles(0, patches:NextNumber(0, 3), 0), Vector3.new(patches:NextNumber(8, 20), 8, patches:NextNumber(6, 14)), Enum.Material.Mud)
	end
	terrain:FillBlock(CFrame.new((MIN_X + MAX_X) / 2, -6, (MIN_Z + MAX_Z) / 2), Vector3.new(MAX_X - MIN_X, 8, MAX_Z - MIN_Z), Enum.Material.Cobblestone)
end

local function sandbags(parent: Instance, cf: CFrame, length: number, rows: number?)
	for row = 0, (rows or 3) - 1 do
		local bags = math.max(1, math.floor((length - row * 0.8) / 2.6))
		local span = bags * 2.6
		for i = 0, bags - 1 do
			part(parent, {
				Name = "Sandbag",
				Size = Vector3.new(2.5, 0.95, 1.5 - row * 0.12),
				CFrame = cf * CFrame.new(-span / 2 + 1.3 + i * 2.6, 0.48 + row * 0.92, 0) * CFrame.Angles(0, math.rad(((i + row) % 3 - 1) * 3), 0),
				Color = weather(if (i + row) % 2 == 0 then COLORS.Sandbag else COLORS.Sandbag:Lerp(rgb(90, 84, 64), 0.4), (cf * CFrame.new(i * 2.6, row, 0)).Position, 0.1),
				Material = Enum.Material.Fabric,
			})
		end
	end
end

-- A timber palisade from a to b (ground points): stakes every ~10 studs, a wall of split logs between
-- them and a rail along the top.
local function fence(parent: Instance, a: Vector3, b: Vector3, height: number)
	local flat = b - a
	local length = flat.Magnitude
	local posts = math.max(1, math.ceil(length / 10))
	for i = 0, posts do
		local p = a:Lerp(b, i / posts)
		part(parent, { Name = "FencePost", Size = Vector3.new(1, height + 2, 1), CFrame = CFrame.new(p + Vector3.new(0, (height + 2) / 2, 0)), Color = weather(COLORS.TimberDark, p, 0.12), Material = Enum.Material.Wood })
	end
	local mid = (a + b) / 2
	part(parent, {
		Name = "FenceMesh",
		Size = Vector3.new(0.6, height, length),
		CFrame = CFrame.lookAt(mid + Vector3.new(0, height / 2, 0), b + Vector3.new(0, height / 2, 0)),
		Color = weather(COLORS.Timber, mid, 0.1),
		Material = Enum.Material.WoodPlanks,
	})
	deco(parent, { Name = "Wire", Size = Vector3.new(0.5, 0.5, length), CFrame = CFrame.lookAt(mid + Vector3.new(0, height + 0.4, 0), b + Vector3.new(0, height + 0.4, 0)), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	-- Keep players in: an invisible wall a little higher than the palisade.
	part(parent, {
		Name = "Boundary",
		Size = Vector3.new(1, 40, length),
		CFrame = CFrame.lookAt(mid + Vector3.new(0, 20, 0), b + Vector3.new(0, 20, 0)),
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
	})
end

-- A lantern mast: a timber mast on a stone foot with a yard and two great lanterns aimed into the yard.
local function floodMast(parent: Instance, base: Vector3, target: Vector3, height: number)
	local model = Instance.new("Model")
	model.Name = "FloodMast"
	part(model, { Name = "Mast", Size = Vector3.new(1.2, height, 1.2), CFrame = CFrame.new(base + Vector3.new(0, height / 2, 0)), Color = weather(COLORS.TimberDark, base, 0.12), Material = Enum.Material.Wood })
	part(model, { Name = "Foot", Size = Vector3.new(3, 1.6, 3), CFrame = CFrame.new(base + Vector3.new(0, 0.8, 0)), Color = weather(COLORS.Stone, base, 0.1), Material = Enum.Material.Cobblestone })
	local top = base + Vector3.new(0, height + 0.4, 0)
	local dir = Vector3.new(target.X - base.X, 0, target.Z - base.Z).Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	deco(model, { Name = "Yard", Size = Vector3.new(0.5, 0.5, 4), CFrame = CFrame.lookAt(top, top + side), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	for i, offset in { -1.4, 1.4 } do
		local at = top + side * offset + dir * 0.5 - Vector3.new(0, 1.1, 0)
		deco(model, { Name = "Housing", Size = Vector3.new(1.5, 0.4, 1.5), CFrame = CFrame.new(at + Vector3.new(0, 0.95, 0)), Color = COLORS.Iron, Material = Enum.Material.Metal })
		local lens = deco(model, { Name = "Lens", Size = Vector3.new(1.1, 1.4, 1.1), CFrame = CFrame.lookAt(at, target), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
		if i == 1 then
			spotLight(lens, COLORS.WarmLight, 90, 2.6, 62, true)
		end
	end
	model.Parent = parent
end

-- A covered wagon, its shafts towards -Z.
local function truck(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "Truck"
	local wood = weather(COLORS.Timber, cf.Position, 0.1)
	part(model, { Name = "Chassis", Size = Vector3.new(6.6, 1.4, 18), CFrame = cf * CFrame.new(0, 2.6, 1), Color = wood, Material = Enum.Material.WoodPlanks })
	part(model, { Name = "Cab", Size = Vector3.new(6.4, 2.2, 3), CFrame = cf * CFrame.new(0, 4.4, -6.6), Color = wood:Lerp(rgb(40, 32, 24), 0.2), Material = Enum.Material.WoodPlanks })
	part(model, { Name = "Canvas", Size = Vector3.new(7, 6, 13), CFrame = cf * CFrame.new(0, 6.3, 3.4), Color = weather(rgb(176, 162, 132), cf.Position, 0.1), Material = Enum.Material.Fabric })
	for _, x in { -3.6, 3.6 } do
		for _, z in { -4.8, 6.4 } do
			deco(model, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4.4, 4.4), CFrame = cf * CFrame.new(x, 2.2, z), Color = wood:Lerp(rgb(40, 32, 24), 0.3), Material = Enum.Material.Wood })
		end
	end
	deco(model, { Name = "Shafts", Size = Vector3.new(3.8, 0.3, 5), CFrame = cf * CFrame.new(0, 2.6, -10.4) * CFrame.Angles(math.rad(-6), 0, 0), Color = wood, Material = Enum.Material.Wood })
	model.Parent = parent
end

-- A stack of great iron-strapped crates and casks, 35 long along the CFrame's Z axis (it stands where the
-- shipping containers stood).
local function container(parent: Instance, cf: CFrame, color: Color3)
	color = weather(rgb(104, 78, 54):Lerp(color, 0.15), cf.Position, 0.12)
	part(parent, { Name = "Container", Size = Vector3.new(7.2, 7.6, 35), CFrame = cf * CFrame.new(0, 3.8, 0), Color = color, Material = Enum.Material.WoodPlanks })
	deco(parent, { Name = "Doors", Size = Vector3.new(7.3, 0.4, 35.2), CFrame = cf * CFrame.new(0, 5.2, 0), Color = COLORS.Iron, Material = Enum.Material.Metal })
end

local function wedge(parent: Instance, props: { [string]: any }): WedgePart
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.Material = Enum.Material.Concrete
	for key, value in props do
		if key ~= "CFrame" then
			(w :: any)[key] = value
		end
	end
	if props.CFrame then
		w.CFrame = props.CFrame
	end
	w.Parent = parent
	return w
end

-- A cloth banner of `color` hanging flat against a wall at `cf` (facing -Z), with a gold device.
local function wallBanner(parent: Instance, cf: CFrame, color: Color3)
	deco(parent, { Name = "Banner", Size = Vector3.new(4.4, 8, 0.12), CFrame = cf, Color = weather(color, cf.Position, 0.08), Material = Enum.Material.Fabric })
	deco(parent, { Name = "BannerDevice", Size = Vector3.new(1.4, 1.4, 0.06), CFrame = cf * CFrame.new(0, 1.2, -0.1) * CFrame.Angles(0, 0, math.rad(45)), Color = COLORS.Gold, Material = Enum.Material.Fabric })
end

function LobbyMap.build(): Map
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "Lobby"
	root.Parent = workspace
	local rng = Random.new(7)

	-- Ground: terrain (grass outside, earth along the palisade, the yard's cobbles) and puddles.
	ground()
	for _ = 1, 16 do
		local w = rng:NextNumber(4, 10)
		deco(root, {
			Name = "Puddle",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.05, w, w),
			CFrame = CFrame.new(rng:NextNumber(MIN_X + 10, MAX_X - 10), 0.05, rng:NextNumber(MIN_Z + 20, MAX_Z - 10)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = rgb(16, 20, 24),
			Material = Enum.Material.Glass,
			Reflectance = 0.4,
			Transparency = 0.25,
			CastShadow = false,
		})
	end

	-- The Kiln on the north side: a long brick hall under a tiled roof, big timber doors, lit windows,
	-- banners, its old bottle kiln still smouldering at the east end, and the signboard over the terrace.
	local depotZ = MIN_Z - 16
	part(root, { Name = "Depot", Size = Vector3.new(150, 26, 32), CFrame = CFrame.new(0, 13, depotZ), Color = weather(COLORS.Brick, Vector3.new(0, 0, depotZ), 0.05), Material = Enum.Material.Brick })
	deco(root, { Name = "DepotPlinth", Size = Vector3.new(150.4, 2.2, 32.4), CFrame = CFrame.new(0, 0.6, depotZ), Color = COLORS.Stone:Lerp(GRIME, 0.3), Material = Enum.Material.Cobblestone })
	local roofColor = weather(rgb(96, 54, 42), Vector3.new(0, 40, depotZ), 0.12)
	wedge(root, { Name = "DepotRoof", Size = Vector3.new(152, 10, 17), CFrame = CFrame.new(0, 31, depotZ - 8.5), Color = roofColor:Lerp(GRIME, 0.12), Material = Enum.Material.ClayRoofTiles })
	wedge(root, { Name = "DepotRoof", Size = Vector3.new(152, 10, 17), CFrame = CFrame.new(0, 31, depotZ + 8.5) * CFrame.Angles(0, math.pi, 0), Color = roofColor, Material = Enum.Material.ClayRoofTiles })
	cylinder(root, Vector3.new(58, 34, depotZ - 4), 10, 18, { Name = "Kiln", Color = weather(COLORS.Brick:Lerp(GRIME, 0.25), Vector3.new(58, 0, depotZ), 0.08), Material = Enum.Material.Brick })
	cylinder(root, Vector3.new(58, 46, depotZ - 4), 6, 8, { Name = "KilnNeck", Color = weather(rgb(70, 44, 38), Vector3.new(58, 46, depotZ), 0.08), Material = Enum.Material.Brick })
	local kilnGlow = deco(root, { Name = "KilnEmbers", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 5, 5), CFrame = CFrame.new(58, 50.1, depotZ - 4) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.Fire, Material = Enum.Material.Neon, CastShadow = false })
	pointLight(kilnGlow, COLORS.Fire, 18, 1.2)
	for i = 0, 4 do
		local x = -60 + i * 30
		deco(root, { Name = "RollerDoor", Size = Vector3.new(14, 12, 0.3), CFrame = CFrame.new(x, 6.8, depotZ + 16.1), Color = weather(rgb(92, 70, 50), Vector3.new(x, 0, depotZ), 0.12), Material = Enum.Material.WoodPlanks })
		deco(root, { Name = "DoorStrap", Size = Vector3.new(14.2, 0.5, 0.4), CFrame = CFrame.new(x, 9.5, depotZ + 16.2), Color = COLORS.Iron, Material = Enum.Material.Metal })
	end
	for i = 0, 9 do
		local lit = i % 3 == 1
		deco(root, {
			Name = if lit then "LitWindow" else "Window",
			Size = Vector3.new(4, 3, 0.3),
			CFrame = CFrame.new(-67.5 + i * 15, 20, depotZ + 16.1),
			Color = if lit then COLORS.Window else rgb(22, 28, 34),
			Material = if lit then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if lit then 0.2 else 0,
			Reflectance = if lit then 0 else 0.12,
		})
	end
	for i, x in { -67, -45, 45, 67 } do
		wallBanner(root, CFrame.new(x, 13.4, depotZ + 16.4) * CFrame.Angles(0, math.pi, 0), if i % 2 == 1 then COLORS.BannerRed else COLORS.BannerBlue)
	end
	local board = part(root, { Name = "Board", Size = Vector3.new(58, 9, 0.6), CFrame = CFrame.new(0, 19, depotZ + 16.6), Color = rgb(58, 44, 32), Material = Enum.Material.WoodPlanks })
	surfaceText(board, Enum.NormalId.Back, {
		{ Text = "ZOMBIE SIEGE", Size = 170, Color = rgb(232, 206, 150), Font = Enum.Font.Antique },
		{ Text = "KINDLE THE WARDFIRES  ·  HOLD THE LIGHT  ·  REACH THE ESCAPE", Size = 48, Color = rgb(214, 198, 166), Font = Enum.Font.Garamond },
	})
	for _, x in { -32, 32 } do
		deco(root, { Name = "BoardLampArm", Size = Vector3.new(0.3, 0.3, 2.4), CFrame = CFrame.new(x, 25.6, depotZ + 17.4), Color = COLORS.Iron, Material = Enum.Material.Metal })
		local lens = deco(root, { Name = "BoardLamp", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.lookAt(Vector3.new(x, 24.6, depotZ + 18.4), Vector3.new(x * 0.4, 18, depotZ + 16)), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
		spotLight(lens, COLORS.Warm, 30, 2, 70, false)
	end
	-- The stone terrace with steps at both ends.
	local dockZ = MIN_Z + 2
	part(root, { Name = "Dock", Size = Vector3.new(104, 1.2, 14), CFrame = CFrame.new(0, 0.6, dockZ), Color = weather(COLORS.Stone, Vector3.new(0, 0, dockZ), 0.06), Material = Enum.Material.Cobblestone })
	deco(root, { Name = "DockEdge", Size = Vector3.new(104.2, 0.3, 0.6), CFrame = CFrame.new(0, 1.15, dockZ + 7), Color = rgb(74, 72, 70), Material = Enum.Material.Slate })
	for _, x in { -55, 55 } do
		part(root, { Name = "Step", Size = Vector3.new(6, 0.6, 14), CFrame = CFrame.new(x, 0.3, dockZ), Color = COLORS.Stone, Material = Enum.Material.Cobblestone })
	end

	-- Hero plinths on the terrace: a carved stone each, banded in a hero's colour, under a lantern on an
	-- iron bracket from the hall wall, the statue facing the yard.
	local pedestals: { CFrame } = {}
	for index = 1, CLASS_COUNT do
		local x = (index - (CLASS_COUNT + 1) / 2) * 15
		local base = Vector3.new(x, 1.2, dockZ)
		part(root, { Name = "Pedestal" .. index, Size = Vector3.new(6, 1, 6), CFrame = CFrame.new(base + Vector3.new(0, 0.5, 0)), Color = weather(rgb(84, 86, 92), base, 0.08), Material = Enum.Material.Slate })
		deco(root, { Name = "PedestalBand", Size = Vector3.new(6.1, 0.25, 6.1), CFrame = CFrame.new(base + Vector3.new(0, 0.6, 0)), Color = if index % 2 == 0 then COLORS.BannerBlue else COLORS.BannerRed, Material = Enum.Material.Fabric })
		local lampAt = Vector3.new(x, 12.6, depotZ + 18.5)
		deco(root, { Name = "LampBoom", Size = Vector3.new(0.3, 0.3, 3), CFrame = CFrame.new(x, 13.6, depotZ + 17.3), Color = COLORS.Iron, Material = Enum.Material.Metal })
		local lens = deco(root, { Name = "WorkLamp", Size = Vector3.new(0.9, 1.2, 0.9), CFrame = CFrame.lookAt(lampAt, base + Vector3.new(0, 3, 0)), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
		spotLight(lens, COLORS.Warm, 24, 2.2, 55, false)
		table.insert(pedestals, CFrame.lookAt(base + Vector3.new(0, 1, 0), base + Vector3.new(0, 1, 10)))
	end

	-- The squad pads: rune circles cut in dark stone, a glowing ring (it shows the squad's state) and a
	-- timber arch with a lantern over the back of each.
	local pads: { Pad } = {}
	for index, x in { -36, 0, 36 } do
		local position = Vector3.new(x, 0, -14)
		local name = "SQUAD " .. index
		local ring = cylinder(root, position + Vector3.new(0, 0.12, 0), PAD_RADIUS * 2 + 1.2, 0.3, {
			Name = "PadRing" .. index,
			Color = rgb(215, 205, 180),
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		local pad = cylinder(root, position + Vector3.new(0, 0.3, 0), PAD_RADIUS * 2, 0.5, { Name = "Pad" .. index, Color = weather(rgb(74, 76, 84), position, 0.08), Material = Enum.Material.Slate })
		pad:SetAttribute("SquadId", index)
		for k = 0, 11 do
			local angle = math.rad(k * 30)
			deco(root, {
				Name = "PadPaint",
				Size = Vector3.new(1.2, 0.05, 2.6),
				CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * (PAD_RADIUS - 1.6), 0.57, math.sin(angle) * (PAD_RADIUS - 1.6))) * CFrame.Angles(0, -angle, 0),
				Color = if k % 2 == 0 then COLORS.Rune else rgb(40, 40, 46),
				Material = if k % 2 == 0 then Enum.Material.Neon else Enum.Material.Slate,
				CastShadow = false,
			})
		end
		for _, side in { -1, 1 } do
			part(root, {
				Name = "FramePost",
				Size = Vector3.new(1.2, 11, 1.2),
				CFrame = CFrame.new(position + Vector3.new(side * (PAD_RADIUS + 0.8), 5.5, -PAD_RADIUS * 0.6)),
				Color = weather(COLORS.TimberDark, position + Vector3.new(side, 0, 0), 0.12),
				Material = Enum.Material.Wood,
			})
		end
		local beamPart = part(root, {
			Name = "FrameBeam",
			Size = Vector3.new(PAD_RADIUS * 2 + 3, 1.2, 1.2),
			CFrame = CFrame.new(position + Vector3.new(0, 11.4, -PAD_RADIUS * 0.6)),
			Color = weather(COLORS.Timber, position, 0.1),
			Material = Enum.Material.WoodPlanks,
		})
		local lamp = deco(root, { Name = "FrameLamp", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.new(position + Vector3.new(0, 10.1, -PAD_RADIUS * 0.6 + 0.6)), Color = COLORS.Sodium, Material = Enum.Material.Neon, CastShadow = false })
		spotLight(lamp, COLORS.SodiumLight, 26, 1.8, 100, false, Enum.NormalId.Bottom)
		local title, sub, info = padBillboard(beamPart, name)
		table.insert(pads, {
			Id = index,
			Name = name,
			Position = position,
			Radius = PAD_RADIUS,
			Part = pad,
			Label = title,
			Sub = sub,
			Info = info,
			Ring = ring,
			Exit = position + Vector3.new(0, 3, PAD_RADIUS + 6),
		})
	end

	-- The Kiln's own wardfire in the yard: a rune-cut stone with an iron fire basket, burning.
	local fireStone = Vector3.new(0, 0, 12)
	part(root, { Name = "WardfirePlinth", Size = Vector3.new(3.6, 0.8, 3.6), CFrame = CFrame.new(fireStone + Vector3.new(0, 0.4, 0)), Color = weather(COLORS.Stone, fireStone, 0.08), Material = Enum.Material.Cobblestone })
	part(root, { Name = "WardfireStone", Size = Vector3.new(1.9, 6.4, 1.5), CFrame = CFrame.new(fireStone + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.rad(4), 0), Color = weather(rgb(84, 87, 92), fireStone, 0.08), Material = Enum.Material.Slate })
	for _, s in { -1, 1 } do
		deco(root, { Name = "WardfireRune", Size = Vector3.new(0.3, 4.4, 0.06), CFrame = CFrame.new(fireStone + Vector3.new(0, 4, s * 0.79)) * CFrame.Angles(0, math.rad(4), 0), Color = COLORS.Rune, Material = Enum.Material.Neon, CastShadow = false })
	end
	part(root, { Name = "WardfireBasket", Size = Vector3.new(2.4, 0.9, 2.4), CFrame = CFrame.new(fireStone + Vector3.new(0, 7.65, 0)) * CFrame.Angles(0, math.rad(45), 0), Color = COLORS.Iron, Material = Enum.Material.CorrodedMetal })
	local wardEmbers = deco(root, { Name = "WardfireEmbers", Size = Vector3.new(1.8, 0.4, 1.8), CFrame = CFrame.new(fireStone + Vector3.new(0, 8.2, 0)), Color = COLORS.Fire, Material = Enum.Material.Neon, CastShadow = false })
	local wardFire = Instance.new("Fire")
	wardFire.Size = 5
	wardFire.Heat = 9
	wardFire.Color = rgb(255, 150, 60)
	wardFire.SecondaryColor = rgb(255, 80, 24)
	wardFire.Parent = wardEmbers
	pointLight(wardEmbers, COLORS.Fire, 36, 2.2)

	-- Perimeter: palisades on the east, west and south (gate in the south), sacks piled behind them.
	fence(root, Vector3.new(MIN_X, 0, MIN_Z - 2), Vector3.new(MIN_X, 0, MAX_Z), 9)
	fence(root, Vector3.new(MAX_X, 0, MIN_Z - 2), Vector3.new(MAX_X, 0, MAX_Z), 9)
	fence(root, Vector3.new(MIN_X, 0, MAX_Z), Vector3.new(-14, 0, MAX_Z), 9)
	fence(root, Vector3.new(14, 0, MAX_Z), Vector3.new(MAX_X, 0, MAX_Z), 9)
	-- The gate, barred: two timber leaves between stone pillars topped with braziers, barricades before it.
	part(root, { Name = "Gate", Size = Vector3.new(28, 9, 0.8), CFrame = CFrame.new(0, 4.5, MAX_Z + 1), Color = weather(COLORS.Timber, Vector3.new(0, 0, MAX_Z), 0.1), Material = Enum.Material.WoodPlanks })
	deco(root, { Name = "GateBar", Size = Vector3.new(26, 0.8, 0.8), CFrame = CFrame.new(0, 5, MAX_Z + 0.4), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	part(root, { Name = "Boundary", Size = Vector3.new(30, 40, 1), CFrame = CFrame.new(0, 20, MAX_Z + 1.5), Transparency = 1, CanQuery = false })
	for _, x in { -15, 15 } do
		part(root, { Name = "GatePost", Size = Vector3.new(2.4, 12, 2.4), CFrame = CFrame.new(x, 6, MAX_Z), Color = weather(COLORS.Stone, Vector3.new(x, 0, MAX_Z), 0.08), Material = Enum.Material.Cobblestone })
		local lamp = deco(root, { Name = "GateLamp", Size = Vector3.new(1.8, 0.4, 1.8), CFrame = CFrame.new(x, 12.4, MAX_Z), Color = COLORS.Fire, Material = Enum.Material.Neon, CastShadow = false })
		local flame = Instance.new("Fire")
		flame.Size = 3
		flame.Heat = 6
		flame.Color = rgb(255, 140, 50)
		flame.SecondaryColor = rgb(255, 70, 20)
		flame.Parent = lamp
		pointLight(lamp, COLORS.Fire, 26, 1.8)
	end
	for _, spec in { { -10, MAX_Z - 8, 10 }, { 12, MAX_Z - 10, -14 } } do
		local cf = CFrame.new(spec[1], 0, spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0)
		part(root, { Name = "Barrier", Size = Vector3.new(8, 1.3, 2.4), CFrame = cf * CFrame.new(0, 0.65, 0), Color = COLORS.Stone, Material = Enum.Material.Cobblestone })
		part(root, { Name = "Barrier", Size = Vector3.new(8, 1.8, 1.1), CFrame = cf * CFrame.new(0, 2.1, 0), Color = weather(COLORS.Timber, cf.Position, 0.12), Material = Enum.Material.WoodPlanks })
	end
	for _, spec in { { MIN_X + 3, -30, 90 }, { MIN_X + 3, 30, 90 }, { MAX_X - 3, 0, 90 }, { -40, MAX_Z - 3, 0 }, { 44, MAX_Z - 3, 0 } } do
		sandbags(root, CFrame.new(spec[1], 0, spec[2]) * CFrame.Angles(0, math.rad(spec[3]), 0), 14, 3)
	end
	-- Lantern masts on the corners, aimed into the yard.
	for _, corner in { Vector3.new(MIN_X + 6, 0, MIN_Z + 14), Vector3.new(MAX_X - 6, 0, MIN_Z + 14), Vector3.new(MIN_X + 6, 0, MAX_Z - 6), Vector3.new(MAX_X - 6, 0, MAX_Z - 6) } do
		floodMast(root, corner, Vector3.new(corner.X * 0.3, 0, corner.Z * 0.3), 22)
	end
	-- Crate stacks along the east palisade, a covered wagon by the west one.
	for i, z in { -36, 2, 40 } do
		container(root, CFrame.new(MAX_X - 9, 0, z) * CFrame.Angles(0, math.rad(if i == 2 then 180 else 0), 0), ({ rgb(56, 74, 92), rgb(120, 60, 44), rgb(60, 84, 66) })[i])
	end
	truck(root, CFrame.new(MIN_X + 12, 0, -34) * CFrame.Angles(0, math.rad(8), 0))

	-- The speaking-stone tent by the west palisade: a canvas tent over a table with the stone the
	-- contacts speak through, a map and a lantern.
	local tent = Instance.new("Model")
	tent.Name = "RadioTent"
	local tentCf = CFrame.new(-58, 0, 26) * CFrame.Angles(0, math.rad(-90), 0)
	for _, s in { -1, 1 } do
		part(tent, { Name = "Panel", Size = Vector3.new(10.6, 0.3, 16), CFrame = tentCf * CFrame.new(s * 4.2, 5.6, 0) * CFrame.Angles(0, 0, -s * math.rad(50)), Color = COLORS.Canvas, Material = Enum.Material.Fabric })
	end
	part(tent, { Name = "Back", Size = Vector3.new(0.3, 8, 13), CFrame = tentCf * CFrame.new(0, 4, 8) * CFrame.Angles(0, math.rad(90), 0), Color = COLORS.Canvas:Lerp(rgb(0, 0, 0), 0.2), Material = Enum.Material.Fabric })
	part(tent, { Name = "Table", Size = Vector3.new(6, 0.3, 3), CFrame = tentCf * CFrame.new(0, 2.8, 3), Color = COLORS.Wood, Material = Enum.Material.Wood })
	for _, dx in { -2.6, 2.6 } do
		part(tent, { Name = "Leg", Size = Vector3.new(0.3, 2.7, 2.6), CFrame = tentCf * CFrame.new(dx, 1.35, 3), Color = COLORS.Wood, Material = Enum.Material.Wood })
	end
	part(tent, { Name = "Radio", Size = Vector3.new(1.4, 1.8, 1), CFrame = tentCf * CFrame.new(-1.2, 3.85, 3), Color = rgb(78, 82, 90), Material = Enum.Material.Slate })
	local dial = deco(tent, { Name = "Dial", Size = Vector3.new(0.7, 0.9, 0.05), CFrame = tentCf * CFrame.new(-1.2, 3.95, 2.47), Color = COLORS.Rune, Material = Enum.Material.Neon, CastShadow = false })
	pointLight(dial, COLORS.Rune, 8, 0.8)
	deco(tent, { Name = "Antenna", Size = Vector3.new(0.25, 0.6, 0.25), CFrame = tentCf * CFrame.new(1.8, 3.25, 3.4), Color = rgb(226, 214, 186), Material = Enum.Material.Fabric })
	part(tent, { Name = "MapBoard", Size = Vector3.new(6, 4, 0.3), CFrame = tentCf * CFrame.new(0, 5, 7.4), Color = rgb(190, 172, 132), Material = Enum.Material.Fabric })
	local lantern = deco(tent, { Name = "Lantern", Size = Vector3.new(0.7, 0.9, 0.7), CFrame = tentCf * CFrame.new(1.6, 7.6, 2), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
	pointLight(lantern, COLORS.Warm, 20, 1.4)
	tent.Parent = root
	sandbags(root, CFrame.new(-50, 0, 14) * CFrame.Angles(0, math.rad(10), 0), 8, 2)

	-- The fire pit, with crates to sit on.
	local fireAt = Vector3.new(-26, 0, 30)
	cylinder(root, fireAt + Vector3.new(0, 0.5, 0), 4.4, 1, { Name = "FireBarrel", Color = weather(COLORS.Stone, fireAt, 0.1), Material = Enum.Material.Cobblestone })
	local embers = deco(root, { Name = "Embers", Size = Vector3.new(2.6, 0.3, 2.6), CFrame = CFrame.new(fireAt + Vector3.new(0, 1.1, 0)), Color = COLORS.Fire, Material = Enum.Material.Neon, CastShadow = false })
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 7
	fire.Color = rgb(255, 120, 40)
	fire.SecondaryColor = rgb(255, 60, 20)
	fire.Parent = embers
	pointLight(embers, COLORS.Fire, 26, 2.4)
	for i = 0, 2 do
		local a = math.rad(200 + i * 70)
		local at = fireAt + Vector3.new(math.cos(a) * 5, 1.1, math.sin(a) * 5)
		part(root, { Name = "Crate", Size = Vector3.new(2.6, 2.2, 2.6), CFrame = CFrame.new(at) * CFrame.Angles(0, a, 0), Color = weather(rgb(104, 80, 52), at, 0.14), Material = Enum.Material.WoodPlanks })
	end
	-- Casks by the crate stacks.
	for i = 0, 3 do
		local at = Vector3.new(MAX_X - 20 + (i % 2) * 2.6, 1.6, 20 + math.floor(i / 2) * 2.6)
		cylinder(root, at, 2.2, 3.2, { Name = "Drum", Color = weather(rgb(96, 70, 46), at, 0.14), Material = Enum.Material.WoodPlanks })
	end

	-- A watchtower over the south-east corner with a signal lantern.
	local tower = Instance.new("Model")
	tower.Name = "Watchtower"
	local tx, tz = MAX_X - 12, MAX_Z - 14
	for _, dx in { -3, 3 } do
		for _, dz in { -3, 3 } do
			part(tower, { Name = "Leg", Size = Vector3.new(1, 16, 1), CFrame = CFrame.new(tx + dx, 8, tz + dz), Color = COLORS.Wood, Material = Enum.Material.Wood })
		end
	end
	part(tower, { Name = "Floor", Size = Vector3.new(9, 1, 9), CFrame = CFrame.new(tx, 16, tz), Color = COLORS.Wood, Material = Enum.Material.WoodPlanks })
	deco(tower, { Name = "Rail", Size = Vector3.new(9, 3, 9), CFrame = CFrame.new(tx, 18, tz), Color = COLORS.Wood, Material = Enum.Material.WoodPlanks, Transparency = 0.2 })
	deco(tower, { Name = "Roof", Size = Vector3.new(10, 0.6, 10), CFrame = CFrame.new(tx, 23, tz), Color = rgb(78, 62, 50), Material = Enum.Material.RoofShingles })
	local search = deco(tower, { Name = "Searchlight", Size = Vector3.new(1, 1.3, 1), CFrame = CFrame.lookAt(Vector3.new(tx - 3, 20, tz + 3), Vector3.new(30, 0, 120)), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
	spotLight(search, COLORS.WarmLight, 120, 2.4, 30, false)
	tower.Parent = root

	-- Invisible walls behind the hall so nobody climbs out over the roofline.
	part(root, { Name = "Boundary", Size = Vector3.new(MAX_X - MIN_X + 10, 60, 2), CFrame = CFrame.new(0, 30, depotZ - 17), Transparency = 1, CanQuery = false })

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(14, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.5, 34)
	spawn.Color = rgb(88, 84, 78)
	spawn.Material = Enum.Material.Cobblestone
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = root
	deco(root, { Name = "SpawnPaint", Size = Vector3.new(14.4, 0.06, 10.4), CFrame = CFrame.new(0, 1.02, 34), Color = rgb(70, 66, 60), Material = Enum.Material.Slate, Transparency = 0.6 })

	return { Folder = root, Pads = pads, Pedestals = pedestals, Spawn = spawn }
end

return LobbyMap
