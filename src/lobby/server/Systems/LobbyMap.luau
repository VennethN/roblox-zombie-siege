-- Builds the lobby out of parts at server start: a sci-fi hangar and briefing room at night with the
-- ZOMBIE SIEGE holo-screen, a pedestal per class, three squad deploy pads and a holographic briefing
-- table in the middle.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Heroes = require(ReplicatedStorage.Shared.Config.Heroes)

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

-- Hangar bounds.
local MIN_X, MAX_X = -72, 72
local MIN_Z, MAX_Z = -76, 50
local ROOF = 34

local COLORS = {
	Deck = Color3.fromRGB(44, 48, 54),
	Seam = Color3.fromRGB(28, 31, 36),
	Wall = Color3.fromRGB(38, 42, 50),
	WallDark = Color3.fromRGB(24, 27, 32),
	Metal = Color3.fromRGB(64, 70, 80),
	Pad = Color3.fromRGB(34, 38, 46),
	Glow = Color3.fromRGB(60, 225, 235),
	Orange = Color3.fromRGB(255, 140, 40),
	Hazard = Color3.fromRGB(240, 185, 40),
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
	pointLight.Parent = parent
end

local function surfaceText(target: BasePart, face: Enum.NormalId, lines: { { Text: string, Size: number, Color: Color3, Font: Enum.Font? } })
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.LightInfluence = 0
	gui.Brightness = 1.8
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = target
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = gui
	for order, line in lines do
		local label = Instance.new("TextLabel")
		label.LayoutOrder = order
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, -40, 0, line.Size)
		label.Font = line.Font or Enum.Font.Michroma
		label.TextScaled = true
		label.TextColor3 = line.Color
		label.TextStrokeTransparency = 0.6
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
	title.Font = Enum.Font.Michroma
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
	sub.TextColor3 = COLORS.Glow
	sub.TextStrokeTransparency = 0.4
	sub.Text = "Step on to join · 0/4"
	sub.Parent = gui
	-- The squad's stage and difficulty.
	local info = Instance.new("TextLabel")
	info.Name = "Info"
	info.Position = UDim2.fromScale(0, 0.73)
	info.Size = UDim2.new(1, 0, 0.24, 0)
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.GothamBold
	info.TextScaled = true
	info.TextColor3 = Color3.fromRGB(170, 180, 190)
	info.TextStrokeTransparency = 0.4
	info.Text = "Host picks stage and difficulty"
	info.Parent = gui
	return title, sub, info
end

local function setupLighting()
	Lighting.ClockTime = 21.5
	Lighting.Brightness = 1.4
	Lighting.Ambient = Color3.fromRGB(56, 66, 80)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 90, 110)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(80, 130, 150)
	atmosphere.Decay = Color3.fromRGB(30, 50, 70)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.6
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 1
	bloom.Size = 28
	bloom.Threshold = 0.95
	bloom.Parent = Lighting
	local correction = Instance.new("ColorCorrectionEffect")
	correction.TintColor = Color3.fromRGB(215, 235, 255)
	correction.Contrast = 0.12
	correction.Parent = Lighting
end

local function wall(parent: Instance, cf: CFrame, length: number)
	part(parent, { Name = "HangarWall", Size = Vector3.new(length, ROOF, 2), CFrame = cf * CFrame.new(0, ROOF / 2, 0), Color = COLORS.Wall, Material = Enum.Material.DiamondPlate })
	for _, y in { 3, 12 } do
		deco(parent, { Name = "WallStrip", Size = Vector3.new(length - 2, 0.35, 2.2), CFrame = cf * CFrame.new(0, y, 0), Color = COLORS.Glow, Material = Enum.Material.Neon })
	end
	local ribs = math.floor(length / 12)
	for i = 0, ribs do
		deco(parent, {
			Name = "WallRib",
			Size = Vector3.new(1.4, ROOF, 3),
			CFrame = cf * CFrame.new(-length / 2 + 1 + i * ((length - 2) / math.max(1, ribs)), ROOF / 2, 0),
			Color = COLORS.WallDark,
			Material = Enum.Material.Metal,
		})
	end
end

function LobbyMap.build(): Map
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "Lobby"
	root.Parent = workspace

	-- Floor, walls and roof.
	part(root, { Name = "Ground", Size = Vector3.new(400, 2, 400), CFrame = CFrame.new(0, -1, 0), Color = Color3.fromRGB(30, 42, 34), Material = Enum.Material.Grass })
	deco(root, { Name = "Deck", Size = Vector3.new(MAX_X - MIN_X, 0.2, MAX_Z - MIN_Z), CFrame = CFrame.new((MIN_X + MAX_X) / 2, 0.1, (MIN_Z + MAX_Z) / 2), Color = COLORS.Deck, Material = Enum.Material.DiamondPlate })
	for x = MIN_X + 16, MAX_X - 16, 16 do
		deco(root, { Name = "Seam", Size = Vector3.new(0.3, 0.05, MAX_Z - MIN_Z), CFrame = CFrame.new(x, 0.22, (MIN_Z + MAX_Z) / 2), Color = COLORS.Seam })
	end
	local width, depth = MAX_X - MIN_X, MAX_Z - MIN_Z
	wall(root, CFrame.new(0, 0, MIN_Z), width)
	wall(root, CFrame.new(MIN_X, 0, (MIN_Z + MAX_Z) / 2) * CFrame.Angles(0, math.rad(90), 0), depth)
	wall(root, CFrame.new(MAX_X, 0, (MIN_Z + MAX_Z) / 2) * CFrame.Angles(0, math.rad(90), 0), depth)
	-- The open hangar mouth to the south, framed with hazard stripes.
	for _, side in { -1, 1 } do
		part(root, { Name = "DoorFrame", Size = Vector3.new(14, ROOF, 3), CFrame = CFrame.new(side * (MAX_X - 7), ROOF / 2, MAX_Z), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	end
	part(root, { Name = "DoorLintel", Size = Vector3.new(width, 8, 3), CFrame = CFrame.new(0, ROOF - 4, MAX_Z), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	for i = 0, 9 do
		deco(root, {
			Name = "HazardStripe",
			Size = Vector3.new(4, 1.2, 3.1),
			CFrame = CFrame.new(-width / 2 + 16 + i * ((width - 32) / 9), ROOF - 7.6, MAX_Z) * CFrame.Angles(0, 0, math.rad(30)),
			Color = COLORS.Hazard,
		})
	end
	deco(root, { Name = "Roof", Size = Vector3.new(width + 4, 1, depth + 4), CFrame = CFrame.new(0, ROOF + 0.5, (MIN_Z + MAX_Z) / 2), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	-- Roof trusses with hanging light bars.
	for z = MIN_Z + 14, MAX_Z - 6, 18 do
		deco(root, { Name = "Truss", Size = Vector3.new(width, 2, 1.2), CFrame = CFrame.new(0, ROOF - 1.5, z), Color = COLORS.Metal, Material = Enum.Material.Metal })
		for _, x in { -36, 0, 36 } do
			local bar = deco(root, { Name = "CeilingLight", Size = Vector3.new(10, 0.4, 1.2), CFrame = CFrame.new(x, ROOF - 3, z), Color = Color3.fromRGB(220, 245, 255), Material = Enum.Material.Neon })
			light(bar, Color3.fromRGB(200, 235, 255), 40, 1.2)
		end
	end
	for _, spec in { { 0, MIN_Z - 6, 400, 10 }, { 0, MAX_Z + 70, 400, 10 }, { MIN_X - 6, 0, 10, 400 }, { MAX_X + 6, 0, 10, 400 } } do
		part(root, { Name = "Boundary", Size = Vector3.new(spec[3], 60, spec[4]), CFrame = CFrame.new(spec[1], 30, spec[2]), Transparency = 1 })
	end

	-- The holo-screen on the back wall.
	local screen = part(root, {
		Name = "HoloScreen",
		Size = Vector3.new(64, 18, 1),
		CFrame = CFrame.new(0, 20, MIN_Z + 1.6),
		Color = Color3.fromRGB(10, 26, 32),
		Material = Enum.Material.Glass,
		Transparency = 0.1,
	})
	deco(root, { Name = "ScreenFrame", Size = Vector3.new(66, 19.6, 0.8), CFrame = CFrame.new(0, 20, MIN_Z + 1.2), Color = COLORS.Glow, Material = Enum.Material.Neon })
	surfaceText(screen, Enum.NormalId.Back, {
		{ Text = "ZOMBIE SIEGE", Size = 260, Color = Color3.fromRGB(120, 245, 255) },
		{ Text = "HOLD THE REACTOR FOR 10 WAVES · THEN REACH THE EXTRACTION CHOPPER", Size = 70, Color = Color3.fromRGB(235, 245, 250), Font = Enum.Font.GothamBold },
	})

	-- Hero pedestals on a raised stage in front of the screen.
	-- One pedestal per class, 13 studs apart.
	local classCount = #Heroes.Order
	local stageWidth = classCount * 13 + 6
	part(root, { Name = "Stage", Size = Vector3.new(stageWidth, 1.2, 16), CFrame = CFrame.new(0, 0.6, -50), Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
	deco(root, { Name = "StageEdge", Size = Vector3.new(stageWidth + 0.2, 0.3, 0.4), CFrame = CFrame.new(0, 1.1, -42), Color = COLORS.Orange, Material = Enum.Material.Neon })
	local pedestals: { CFrame } = {}
	local xs = {}
	for i = 1, classCount do
		table.insert(xs, (i - (classCount + 1) / 2) * 13)
	end
	for index, x in xs do
		local base = Vector3.new(x, 0, -48)
		cylinder(root, base + Vector3.new(0, 1, 0), 7, 2, { Name = "Pedestal" .. index, Color = COLORS.WallDark, Material = Enum.Material.Metal })
		cylinder(root, base + Vector3.new(0, 2.05, 0), 7.4, 0.1, { Name = "PedestalGlow", Color = COLORS.Glow, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
		local holo = deco(root, {
			Name = "HoloBeam",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(10, 6.6, 6.6),
			CFrame = CFrame.new(base + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = COLORS.Glow,
			Material = Enum.Material.ForceField,
			Transparency = 0.6,
		})
		light(holo, COLORS.Glow, 16, 0.8)
		table.insert(pedestals, CFrame.lookAt(base + Vector3.new(0, 2, 0), base + Vector3.new(0, 2, 10)))
	end

	-- Holographic briefing table in the middle.
	local tableCentre = Vector3.new(0, 0, 8)
	cylinder(root, tableCentre + Vector3.new(0, 1.6, 0), 12, 3.2, { Name = "BriefingTable", Color = COLORS.WallDark, Material = Enum.Material.Metal })
	cylinder(root, tableCentre + Vector3.new(0, 3.25, 0), 11, 0.1, { Name = "TableGlow", Color = COLORS.Glow, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false })
	local hologram = deco(root, {
		Name = "Hologram",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(7, 7, 7),
		CFrame = CFrame.new(tableCentre + Vector3.new(0, 7, 0)),
		Color = COLORS.Glow,
		Material = Enum.Material.ForceField,
		Transparency = 0.2,
	})
	light(hologram, COLORS.Glow, 20, 1)
	deco(root, {
		Name = "HoloCore",
		Size = Vector3.new(1.6, 3, 1.6),
		CFrame = CFrame.new(tableCentre + Vector3.new(0, 7, 0)) * CFrame.Angles(0, math.rad(45), 0),
		Color = Color3.fromRGB(150, 255, 255),
		Material = Enum.Material.Neon,
	})

	-- Squad deploy pads.
	local pads: { Pad } = {}
	for index, x in { -34, 0, 34 } do
		local position = Vector3.new(x, 0, -18)
		local name = "SQUAD " .. index
		local ring = cylinder(root, position + Vector3.new(0, 0.12, 0), PAD_RADIUS * 2 + 1.4, 0.3, {
			Name = "PadRing" .. index,
			Color = COLORS.Glow,
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		local pad = cylinder(root, position + Vector3.new(0, 0.3, 0), PAD_RADIUS * 2, 0.5, { Name = "Pad" .. index, Color = COLORS.Pad, Material = Enum.Material.DiamondPlate })
		pad:SetAttribute("SquadId", index)
		for k = 0, 7 do
			local angle = math.rad(k * 45)
			deco(root, {
				Name = "PadLight",
				Size = Vector3.new(0.8, 0.3, 0.8),
				CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * (PAD_RADIUS - 1), 0.62, math.sin(angle) * (PAD_RADIUS - 1))),
				Color = COLORS.Orange,
				Material = Enum.Material.Neon,
			})
		end
		-- Deploy frame: two posts and a header bar carrying the squad board.
		for _, side in { -1, 1 } do
			part(root, {
				Name = "PadPost",
				Size = Vector3.new(1.4, 11, 1.4),
				CFrame = CFrame.new(position + Vector3.new(side * (PAD_RADIUS + 0.8), 5.5, -PAD_RADIUS * 0.6)),
				Color = COLORS.WallDark,
				Material = Enum.Material.Metal,
			})
			deco(root, {
				Name = "PostStrip",
				Size = Vector3.new(0.3, 9, 1.5),
				CFrame = CFrame.new(position + Vector3.new(side * (PAD_RADIUS + 0.8) - side * 0.6, 5.5, -PAD_RADIUS * 0.6)),
				Color = COLORS.Glow,
				Material = Enum.Material.Neon,
			})
		end
		local beamPart = part(root, {
			Name = "PadBeam",
			Size = Vector3.new(PAD_RADIUS * 2 + 3, 1.4, 1.4),
			CFrame = CFrame.new(position + Vector3.new(0, 11.4, -PAD_RADIUS * 0.6)),
			Color = COLORS.WallDark,
			Material = Enum.Material.Metal,
		})
		deco(root, {
			Name = "BeamStrip",
			Size = Vector3.new(PAD_RADIUS * 2 + 3, 0.3, 1.5),
			CFrame = CFrame.new(position + Vector3.new(0, 10.6, -PAD_RADIUS * 0.6)),
			Color = COLORS.Orange,
			Material = Enum.Material.Neon,
		})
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

	-- Dressing: supply crates, fuel drums and weapon racks along the walls.
	local rng = Random.new(7)
	for _, position in { Vector3.new(-60, 0, -20), Vector3.new(60, 0, -20), Vector3.new(-60, 0, 20), Vector3.new(60, 0, 20), Vector3.new(-56, 0, -62), Vector3.new(56, 0, -62) } do
		for i = 1, 3 do
			local size = rng:NextNumber(2.6, 3.4)
			local crate = part(root, {
				Name = "SupplyCrate",
				Size = Vector3.new(size, size, size),
				CFrame = CFrame.new(position + Vector3.new((i - 2) * 3.4, size / 2 + (if i == 2 then size else 0), rng:NextNumber(-1, 1)))
					* CFrame.Angles(0, math.rad(rng:NextNumber(0, 30)), 0),
				Color = Color3.fromRGB(58, 66, 60),
				Material = Enum.Material.Metal,
			})
			deco(root, { Name = "CrateStrip", Size = Vector3.new(size + 0.05, 0.25, size + 0.05), CFrame = crate.CFrame, Color = COLORS.Orange, Material = Enum.Material.Neon })
		end
	end
	for _, position in { Vector3.new(-64, 0, 0), Vector3.new(64, 0, 0), Vector3.new(-64, 0, 36), Vector3.new(64, 0, 36) } do
		for i = 0, 1 do
			cylinder(root, position + Vector3.new(0, 2, (i - 0.5) * 3.2), 2.6, 4, { Name = "FuelDrum", Color = Color3.fromRGB(120, 60, 40), Material = Enum.Material.Metal })
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(14, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.5, 34)
	spawn.Color = Color3.fromRGB(30, 80, 90)
	spawn.Material = Enum.Material.DiamondPlate
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = root
	deco(root, { Name = "SpawnRing", Size = Vector3.new(14.6, 0.2, 10.6), CFrame = CFrame.new(0, 0.95, 34), Color = COLORS.Glow, Material = Enum.Material.Neon, Transparency = 0.5 })

	return { Folder = root, Pads = pads, Pedestals = pedestals, Spawn = spawn }
end

return LobbyMap
