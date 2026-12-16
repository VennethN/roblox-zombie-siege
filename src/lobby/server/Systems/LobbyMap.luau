-- Builds the lobby out of parts at server start: a plaza at dusk, the ZOMBIE SIEGE sign, three squad
-- pads and three hero pedestals.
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
	Ring: BasePart,
	Exit: Vector3,
}
export type Map = { Folder: Folder, Pads: { Pad }, Pedestals: { CFrame }, Spawn: SpawnLocation }

local PAD_RADIUS = 8

local COLORS = {
	Grass = Color3.fromRGB(80, 98, 60),
	Plaza = Color3.fromRGB(140, 138, 130),
	PlazaDark = Color3.fromRGB(105, 103, 98),
	Metal = Color3.fromRGB(70, 74, 80),
	Pad = Color3.fromRGB(46, 50, 58),
	Glow = Color3.fromRGB(80, 200, 255),
	Hazard = Color3.fromRGB(245, 190, 40),
	Wall = Color3.fromRGB(122, 118, 110),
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

local function lamp(parent: Instance, position: Vector3)
	cylinder(parent, position + Vector3.new(0, 6, 0), 0.6, 12, { Name = "LampPole", Color = COLORS.Metal, Material = Enum.Material.Metal })
	local bulb = part(parent, {
		Name = "LampBulb",
		Size = Vector3.new(1.4, 0.8, 1.4),
		CFrame = CFrame.new(position + Vector3.new(0, 12.2, 0)),
		Color = Color3.fromRGB(255, 200, 120),
		Material = Enum.Material.Neon,
	})
	local light = Instance.new("PointLight")
	light.Range = 28
	light.Brightness = 1.3
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Parent = bulb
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

local function surfaceText(target: BasePart, face: Enum.NormalId, lines: { { Text: string, Size: number, Color: Color3 } })
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.LightInfluence = 0
	gui.Brightness = 1.6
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
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = line.Color
		label.TextStrokeTransparency = 0.5
		label.Text = line.Text
		label.Parent = gui
	end
end

local function padBillboard(parent: BasePart, name: string): (TextLabel, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SquadBoard"
	gui.Size = UDim2.fromOffset(260, 90)
	gui.StudsOffset = Vector3.new(0, 9, 0)
	gui.MaxDistance = 140
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Parent = parent
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.3
	title.Text = name
	title.Parent = gui
	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromScale(0, 0.52)
	sub.Size = UDim2.new(1, 0, 0.42, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = COLORS.Glow
	sub.TextStrokeTransparency = 0.4
	sub.Text = "Step on to join · 0/4"
	sub.Parent = gui
	return title, sub
end

local function setupLighting()
	Lighting.ClockTime = 17.6
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(200, 160, 140)
	atmosphere.Decay = Color3.fromRGB(110, 80, 90)
	atmosphere.Glare = 0.4
	atmosphere.Haze = 1.6
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 20
	bloom.Threshold = 1.6
	bloom.Parent = Lighting
end

function LobbyMap.build(): Map
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "Lobby"
	root.Parent = workspace

	part(root, { Name = "Ground", Size = Vector3.new(400, 2, 400), CFrame = CFrame.new(0, -1, 0), Color = COLORS.Grass, Material = Enum.Material.Grass })
	cylinder(root, Vector3.new(0, 0.1, -5), 130, 0.2, { Name = "Plaza", Color = COLORS.Plaza, Material = Enum.Material.Concrete })
	cylinder(root, Vector3.new(0, 0.15, -5), 40, 0.2, { Name = "PlazaCentre", Color = COLORS.PlazaDark, Material = Enum.Material.Concrete })
	for _, spec in { { 0, -205, 400, 10 }, { 0, 205, 400, 10 }, { -205, 0, 10, 400 }, { 205, 0, 10, 400 } } do
		part(root, { Name = "Boundary", Size = Vector3.new(spec[3], 60, spec[4]), CFrame = CFrame.new(spec[1], 30, spec[2]), Transparency = 1 })
	end

	-- Perimeter wall around the plaza, open towards the spawn.
	for i = 0, 23 do
		local angle = math.rad(i * 15)
		if math.abs(math.deg(angle) - 90) > 25 then
			local position = Vector3.new(math.cos(angle) * 68, 4, -5 + math.sin(angle) * 68)
			part(root, {
				Name = "Wall",
				Size = Vector3.new(4, 8, 17.5),
				CFrame = CFrame.lookAt(position, Vector3.new(0, 4, -5)) * CFrame.Angles(0, math.rad(90), 0),
				Color = COLORS.Wall,
				Material = Enum.Material.Concrete,
			})
		end
	end

	-- The sign.
	local signBoard = part(root, {
		Name = "Sign",
		Size = Vector3.new(64, 18, 2),
		CFrame = CFrame.new(0, 20, -62),
		Color = Color3.fromRGB(28, 30, 36),
		Material = Enum.Material.Metal,
	})
	for _, x in { -26, 26 } do
		part(root, { Name = "SignPost", Size = Vector3.new(2, 12, 2), CFrame = CFrame.new(x, 5.5, -62), Color = COLORS.Metal, Material = Enum.Material.Metal })
	end
	part(root, {
		Name = "SignTrim",
		Size = Vector3.new(65, 0.6, 2.2),
		CFrame = CFrame.new(0, 11.2, -62),
		Color = COLORS.Hazard,
		Material = Enum.Material.Neon,
	})
	surfaceText(signBoard, Enum.NormalId.Back, {
		{ Text = "ZOMBIE SIEGE", Size = 300, Color = Color3.fromRGB(150, 255, 110) },
		{ Text = "Hold the core for 10 waves · then get to the chopper", Size = 90, Color = Color3.fromRGB(240, 240, 240) },
	})

	-- Hero pedestals in front of the sign.
	local pedestals: { CFrame } = {}
	for index, x in { -18, 0, 18 } do
		local base = Vector3.new(x, 0, -48)
		cylinder(root, base + Vector3.new(0, 1, 0), 7, 2, { Name = "Pedestal" .. index, Color = COLORS.Metal, Material = Enum.Material.DiamondPlate })
		cylinder(root, base + Vector3.new(0, 0.15, 0), 8, 0.3, { Name = "PedestalGlow", Color = COLORS.Hazard, Material = Enum.Material.Neon })
		table.insert(pedestals, CFrame.lookAt(base + Vector3.new(0, 2, 0), base + Vector3.new(0, 2, 10)))
	end

	-- Squad pads.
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
		for _, side in { -1, 1 } do
			part(root, {
				Name = "PadPost",
				Size = Vector3.new(1.2, 10, 1.2),
				CFrame = CFrame.new(position + Vector3.new(side * (PAD_RADIUS + 0.8), 5, -PAD_RADIUS * 0.6)),
				Color = COLORS.Metal,
				Material = Enum.Material.Metal,
			})
		end
		local beam = part(root, {
			Name = "PadBeam",
			Size = Vector3.new(PAD_RADIUS * 2 + 2.8, 1.2, 1.2),
			CFrame = CFrame.new(position + Vector3.new(0, 10.4, -PAD_RADIUS * 0.6)),
			Color = COLORS.Hazard,
			Material = Enum.Material.Metal,
		})
		local title, sub = padBillboard(beam, name)
		table.insert(pads, {
			Id = index,
			Name = name,
			Position = position,
			Radius = PAD_RADIUS,
			Part = pad,
			Label = title,
			Sub = sub,
			Ring = ring,
			Exit = position + Vector3.new(0, 3, PAD_RADIUS + 6),
		})
	end

	-- Dressing.
	for _, position in { Vector3.new(-50, 0, 10), Vector3.new(50, 0, 10), Vector3.new(-50, 0, -40), Vector3.new(50, 0, -40), Vector3.new(-20, 0, 25), Vector3.new(20, 0, 25) } do
		lamp(root, position)
	end
	sandbags(root, CFrame.new(-42, 0, -52) * CFrame.Angles(0, math.rad(25), 0), 14)
	sandbags(root, CFrame.new(42, 0, -52) * CFrame.Angles(0, math.rad(-25), 0), 14)
	for _, position in { Vector3.new(-56, 0, -20), Vector3.new(56, 0, -20), Vector3.new(-30, 0, 40), Vector3.new(30, 0, 40) } do
		for i = 1, 3 do
			local size = 3
			part(root, {
				Name = "Crate",
				Size = Vector3.new(size, size, size),
				CFrame = CFrame.new(position + Vector3.new((i - 2) * 3.2, size / 2 + (if i == 2 then size else 0), 0)) * CFrame.Angles(0, math.rad(i * 17), 0),
				Color = Color3.fromRGB(140, 105, 65),
				Material = Enum.Material.WoodPlanks,
			})
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(14, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.5, 34)
	spawn.Color = Color3.fromRGB(45, 90, 160)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = root

	return { Folder = root, Pads = pads, Pedestals = pedestals, Spawn = spawn }
end

return LobbyMap
