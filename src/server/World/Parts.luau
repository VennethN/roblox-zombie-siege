--!strict
-- Building blocks for Maple Street (World/*): every visible thing in the world is made from these helpers:
-- blocks, wedges, balls, cylinders, discs, rods, ellipsoids, lights and painted labels. Parts made here are
-- anchored, smooth and never fire Touched (CanTouch off). Unless the options say otherwise they collide, can be
-- hit by raycasts (CanQuery) and cast shadows.
local Parts = {}

export type Opts = {
	Collide: boolean?, -- CanCollide (default true)
	Query: boolean?, -- CanQuery (default true); Roblox only honours false when the part doesn't collide
	Shadow: boolean?, -- CastShadow (default true)
	Transparency: number?,
	Reflectance: number?,
	Name: string?,
}

-- Small decorations nobody bumps into, clicks or sees shadows from (labels, food in bins, trims).
Parts.DECO = { Collide = false, Query = false, Shadow = false } :: Opts
-- Things you can't walk through that cast no shadow (keeps the shadow count down).
Parts.SOLID = { Shadow = false } :: Opts
-- Things you can walk through but that still cast a shadow (foliage, awnings high up).
Parts.SOFT = { Collide = false, Query = false } :: Opts
-- Invisible, non-colliding, never hit by a raycast (camera marks, label carriers).
Parts.GHOST = { Collide = false, Query = false, Shadow = false, Transparency = 1 } :: Opts

-- A turn that points a cylinder's axis (its X axis) straight up.
Parts.UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local count = 0

-- How many parts have been made so far (the build prints it).
function Parts.count(): number
	return count
end

local function finish(part: BasePart, parent: Instance?, color: Color3, material: Enum.Material, opts: Opts?)
	count += 1
	part.Anchored = true
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	if opts then
		if opts.Collide == false then
			part.CanCollide = false
			if opts.Query == false then
				part.CanQuery = false
			end
		end
		if opts.Shadow == false then
			part.CastShadow = false
		end
		if opts.Transparency then
			part.Transparency = opts.Transparency
		end
		if opts.Reflectance then
			part.Reflectance = opts.Reflectance
		end
		if opts.Name then
			part.Name = opts.Name
		end
	end
	part.Parent = parent
end

-- A block.
function Parts.block(parent: Instance?, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cf
	finish(part, parent, color, material or Enum.Material.SmoothPlastic, opts)
	return part
end

-- A block given by two opposite corners, axis-aligned in `frame` (or in world space without one).
function Parts.box(parent: Instance?, a: Vector3, b: Vector3, color: Color3, material: Enum.Material?, opts: Opts?, frame: CFrame?): Part
	local low = a:Min(b)
	local high = a:Max(b)
	local size = high - low
	local centre = (low + high) / 2
	local cf = if frame then frame * CFrame.new(centre) else CFrame.new(centre)
	return Parts.block(parent, cf, size, color, material, opts)
end

-- A wedge: full height at its back (+Z), sloping down to nothing at its front (-Z).
function Parts.wedge(parent: Instance?, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?, opts: Opts?): WedgePart
	local part = Instance.new("WedgePart")
	part.Size = size
	part.CFrame = cf
	finish(part, parent, color, material or Enum.Material.SmoothPlastic, opts)
	return part
end

-- A ball of diameter `diameter` centred at `position`.
function Parts.ball(parent: Instance?, position: Vector3, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(diameter, diameter, diameter)
	part.CFrame = CFrame.new(position)
	finish(part, parent, color, material or Enum.Material.SmoothPlastic, opts)
	return part
end

-- A cylinder whose axis is the X axis of `cf`.
function Parts.cylinder(parent: Instance?, cf: CFrame, length: number, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(length, diameter, diameter)
	part.CFrame = cf
	finish(part, parent, color, material or Enum.Material.SmoothPlastic, opts)
	return part
end

-- An upright cylinder standing on `base` (a post, a trunk, a stool leg).
function Parts.post(parent: Instance?, base: Vector3, height: number, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	return Parts.cylinder(parent, CFrame.new(base + Vector3.new(0, height / 2, 0)) * Parts.UPRIGHT, height, diameter, color, material, opts)
end

-- An upright disc whose top is at `top` (cushions, table tops, lids).
function Parts.disc(parent: Instance?, top: Vector3, thickness: number, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	return Parts.post(parent, top - Vector3.new(0, thickness, 0), thickness, diameter, color, material, opts)
end

-- An upright cylinder in a turned frame: `cf` is the middle of its bottom face, the cylinder rises along
-- cf.UpVector.
function Parts.upright(parent: Instance?, cf: CFrame, height: number, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	return Parts.cylinder(parent, cf * CFrame.new(0, height / 2, 0) * Parts.UPRIGHT, height, diameter, color, material, opts)
end

-- Any vector at right angles to `direction` (a unit vector).
local function perpendicular(direction: Vector3): Vector3
	local up = if math.abs(direction.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	return (up - direction * up:Dot(direction)).Unit
end

-- A round rod from `a` to `b` (rails, poles, chains, handles).
function Parts.rod(parent: Instance?, a: Vector3, b: Vector3, diameter: number, color: Color3, material: Enum.Material?, opts: Opts?): Part?
	local offset = b - a
	local length = offset.Magnitude
	if length < 0.01 then
		return nil
	end
	local direction = offset / length
	local cf = CFrame.fromMatrix((a + b) / 2, direction, perpendicular(direction))
	return Parts.cylinder(parent, cf, length, diameter, color, material, opts)
end

-- A flat beam from `a` to `b`: `width` across (kept level when it can be), `thickness` up.
function Parts.beam(parent: Instance?, a: Vector3, b: Vector3, width: number, thickness: number, color: Color3, material: Enum.Material?, opts: Opts?): Part?
	local offset = b - a
	local length = offset.Magnitude
	if length < 0.01 then
		return nil
	end
	local z = offset / length
	local x = Vector3.yAxis:Cross(z)
	if x.Magnitude < 0.01 then
		x = Vector3.xAxis
	else
		x = x.Unit
	end
	local y = z:Cross(x)
	-- columns (x, y, z): the part's length runs along its local Z
	local cf = CFrame.fromMatrix((a + b) / 2, x, y, z)
	return Parts.block(parent, cf, Vector3.new(width, thickness, length), color, material, opts)
end

-- An ellipsoid filling `size` (a block with a sphere mesh): foliage, buns, lettuce, clouds of flowers.
function Parts.ellipsoid(parent: Instance?, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cf
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	finish(part, parent, color, material or Enum.Material.SmoothPlastic, opts)
	return part
end

-- A model (optionally parented).
function Parts.model(parent: Instance?, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

function Parts.folder(parent: Instance?, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- Sets several attributes at once.
function Parts.attrs(instance: Instance, values: { [string]: any })
	for key, value in values do
		instance:SetAttribute(key, value)
	end
end

-------------------------------------------------------------------------------------------------
-- Lights (none of them casts shadows: dozens of lit diners stay cheap)

function Parts.pointLight(part: BasePart, range: number, brightness: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = false
	light.Parent = part
	return light
end

function Parts.surfaceLight(part: BasePart, face: Enum.NormalId, range: number, brightness: number, color: Color3, angle: number?): SurfaceLight
	local light = Instance.new("SurfaceLight")
	light.Face = face
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Angle = angle or 90
	light.Shadows = false
	light.Parent = part
	return light
end

-------------------------------------------------------------------------------------------------
-- Painted text

export type TextOpts = {
	Font: Enum.Font?,
	Color: Color3?, -- text colour
	Stroke: Color3?,
	StrokeTransparency: number?, -- default 1 (no stroke)
	Background: Color3?, -- a rounded panel behind the text (none by default)
	Border: Color3?, -- a thin rim round that panel
	Round: number?, -- corner radius of the panel, as a share of its height (default 0.25)
	PixelsPerStud: number?,
	Name: string?, -- the SurfaceGui's name (default "Label")
	LabelName: string?, -- the TextLabel's name (default "Text")
	Padding: number?, -- share of the face left empty round the text (default 0.08)
	Light: number?, -- LightInfluence (default 0.35)
	Brightness: number?, -- SurfaceGui.Brightness (above 1 glows under bloom; default 1)
	MaxDistance: number?, -- beyond this the label isn't drawn (default 90)
	Wrap: boolean?, -- TextWrapped (default true)
	XAlign: Enum.TextXAlignment?,
}

-- Painted text on one face of a part: a SurfaceGui (scaled by studs) holding one TextLabel, on a rounded
-- panel when `opts.Background` is given.
function Parts.text(part: BasePart, face: Enum.NormalId, text: string, opts: TextOpts?): (SurfaceGui, TextLabel)
	local o: TextOpts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = o.Name or "Label"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.PixelsPerStud or 50
	gui.LightInfluence = o.Light or 0.35
	gui.Brightness = o.Brightness or 1
	gui.MaxDistance = o.MaxDistance or 90
	local holder: GuiObject? = nil
	if o.Background then
		local panel = Instance.new("Frame")
		panel.Name = "Panel"
		panel.BorderSizePixel = 0
		panel.BackgroundColor3 = o.Background
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.5)
		panel.Size = UDim2.fromScale(0.97, 0.94)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(o.Round or 0.25, 0)
		corner.Parent = panel
		if o.Border then
			local stroke = Instance.new("UIStroke")
			stroke.Color = o.Border
			stroke.Thickness = 3
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = panel
		end
		panel.Parent = gui
		holder = panel
	end
	local label = Instance.new("TextLabel")
	label.Name = o.LabelName or "Text"
	label.BackgroundTransparency = 1
	local pad = o.Padding or 0.08
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1 - pad * 2, 1 - pad * 2)
	label.Font = o.Font or Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextWrapped = if o.Wrap == false then false else true
	label.TextXAlignment = o.XAlign or Enum.TextXAlignment.Center
	label.TextColor3 = o.Color or Color3.fromRGB(58, 40, 32)
	label.TextStrokeColor3 = o.Stroke or Color3.fromRGB(58, 40, 32)
	label.TextStrokeTransparency = o.StrokeTransparency or 1
	label.Text = text
	label.Parent = holder or gui
	gui.Parent = part
	return gui, label
end

-------------------------------------------------------------------------------------------------
-- Colours

-- A colour from 0..255 numbers.
function Parts.rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- A slightly varied copy of `color` (hue, saturation and value nudged by up to `amount`).
function Parts.vary(color: Color3, rng: Random, amount: number): Color3
	local h, s, v = color:ToHSV()
	h = (h + (rng:NextNumber() - 0.5) * amount * 0.15) % 1
	s = math.clamp(s + (rng:NextNumber() - 0.5) * amount, 0, 1)
	v = math.clamp(v + (rng:NextNumber() - 0.5) * amount, 0, 1)
	return Color3.fromHSV(h, s, v)
end

-- A blend of two colours (t = 0 is `a`).
function Parts.mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

return Parts
