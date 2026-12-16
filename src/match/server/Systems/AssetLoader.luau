-- Loads the weapon and prop models uploaded from Blender (Generated/AssetIds) and normalises them with
-- the Grip/Fwd/Up markers described in docs/ASSET_CONTRACT.md. If a model cannot be loaded (not uploaded
-- yet, or the experience belongs to another account) a part-built stand-in with the same grip is used.
--
-- Template space for weapons: the grip is at the origin, the weapon's forward axis is -Y and its up axis
-- is -Z. Mounted on a hand, template -Y lines up with the hand's -Y and template -Z with the hand's -Z.
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local AssetIds = require(game:GetService("ReplicatedStorage").Shared.Generated.AssetIds)

local AssetLoader = {}

local templates = Instance.new("Folder")
templates.Name = "AssetTemplates"
templates.Parent = ServerStorage

local loaded: { [string]: boolean } = {}
local sources: { [string]: string } = {}
local pending = 0

type PartStyle = { Color: Color3, Material: Enum.Material }
local function style(r: number, g: number, b: number, material: Enum.Material): PartStyle
	return { Color = Color3.fromRGB(r, g, b), Material = material }
end

local STEEL = style(196, 202, 210, Enum.Material.Metal)
local DARK_STEEL = style(90, 94, 102, Enum.Material.Metal)
local BRASS = style(201, 160, 72, Enum.Material.Metal)
local LEATHER = style(84, 56, 40, Enum.Material.Fabric)
local WOOD = style(122, 84, 52, Enum.Material.Wood)

-- Colours and materials by model and part name (applied to uploaded meshes too, so they match).
local PALETTE: { [string]: { [string]: PartStyle } } = {
	BusterSword = { Blade = STEEL, Guard = BRASS, Grip_Wrap = LEATHER, Pommel = BRASS, Tip = STEEL },
	Pistol = {
		Slide = DARK_STEEL,
		Frame = style(40, 42, 46, Enum.Material.SmoothPlastic),
		Handle = style(110, 72, 45, Enum.Material.Wood),
		Accent = style(70, 230, 220, Enum.Material.Neon),
	},
	BattleAxe = { Handle = WOOD, Head = STEEL, Wrap = LEATHER, Spike = DARK_STEEL },
	Rifle = {
		Stock = WOOD,
		Body = style(55, 60, 66, Enum.Material.Metal),
		Barrel = DARK_STEEL,
		Magazine = style(40, 42, 46, Enum.Material.SmoothPlastic),
		Handle = WOOD,
	},
	KnightSword = { Blade = STEEL, Guard = BRASS, Grip_Wrap = LEATHER, Pommel = BRASS },
	KnightShield = { Face = style(40, 80, 170, Enum.Material.SmoothPlastic), Rim = STEEL, Emblem = BRASS },
	Medkit = {
		Box = style(60, 170, 90, Enum.Material.SmoothPlastic),
		Cross = style(245, 245, 245, Enum.Material.SmoothPlastic),
		Handle = style(50, 50, 55, Enum.Material.SmoothPlastic),
	},
	Grenade = { Body = style(85, 100, 60, Enum.Material.Metal), Cap = DARK_STEEL },
	PowerCore = {
		Base = style(60, 64, 72, Enum.Material.DiamondPlate),
		Ring = style(214, 160, 60, Enum.Material.Metal),
		Pillar = style(185, 190, 198, Enum.Material.Metal),
		Crystal = style(90, 220, 255, Enum.Material.Neon),
		Cap = style(110, 115, 125, Enum.Material.Metal),
	},
	Chopper = {
		Body = style(245, 140, 50, Enum.Material.SmoothPlastic),
		Glass = style(140, 200, 235, Enum.Material.Glass),
		Rotor = style(40, 40, 44, Enum.Material.Metal),
		TailRotor = style(40, 40, 44, Enum.Material.Metal),
		Skids = style(50, 50, 54, Enum.Material.Metal),
	},
}

-- Expected size of props (models without grip markers), used to correct the importer's unit scale.
local PROP_SIZE: { [string]: number } = {
	PowerCore = 10, -- height
	Chopper = 18, -- longest side
	Grenade = 0.45,
}

local MODEL_NAMES = { "BusterSword", "Pistol", "BattleAxe", "Rifle", "KnightSword", "KnightShield", "Medkit", "Grenade", "PowerCore", "Chopper" }

local function baseName(name: string): string
	return (string.gsub(name, "[%._]%d+$", ""))
end

local function styleFor(modelName: string, partName: string): PartStyle?
	local palette = PALETTE[modelName]
	if not palette then
		return nil
	end
	local key = baseName(partName)
	if palette[key] then
		return palette[key]
	end
	-- Importers sometimes prefix the file name ("BusterSword_Blade").
	for name, value in palette do
		if string.sub(key, -#name) == name then
			return value
		end
	end
	return nil
end

local function prepareParts(model: Model, modelName: string)
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.Anchored = false
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Massless = true
			inst.CastShadow = true
			local partStyle = styleFor(modelName, inst.Name)
			if partStyle then
				inst.Color = partStyle.Color
				inst.Material = partStyle.Material
				if partStyle.Material == Enum.Material.Glass then
					inst.Transparency = 0.35
				end
				for _, child in inst:GetChildren() do
					if child:IsA("SurfaceAppearance") then
						child:Destroy()
					end
				end
			end
		elseif inst:IsA("Script") or inst:IsA("LocalScript") or inst:IsA("PackageLink") then
			inst:Destroy()
		end
	end
end

-- Builds the weapon frame from the three markers and removes them. Returns false if a marker is missing.
local function normaliseWeapon(model: Model): boolean
	local markers: { [string]: BasePart } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			local key = baseName(inst.Name)
			for _, marker in { "Grip", "Fwd", "Up" } do
				if key == marker or string.sub(key, -(#marker + 1)) == "_" .. marker then
					markers[marker] = inst
				end
			end
		end
	end
	local grip, fwd, up = markers.Grip, markers.Fwd, markers.Up
	if not (grip and fwd and up) then
		return false
	end
	local origin = grip.Position
	local forward = fwd.Position - origin
	local length = forward.Magnitude
	if length < 1e-3 then
		return false
	end
	forward = forward.Unit
	local upVector = up.Position - origin
	upVector = upVector - forward * upVector:Dot(forward)
	if upVector.Magnitude < 1e-3 then
		return false
	end
	upVector = upVector.Unit
	local right = forward:Cross(upVector)
	grip:Destroy()
	fwd:Destroy()
	up:Destroy()
	model.WorldPivot = CFrame.fromMatrix(origin, right, -forward, -upVector)
	-- The markers are 1 stud apart in Blender; undo any unit conversion the importer applied.
	if math.abs(length - 1) > 0.02 then
		model:ScaleTo(model:GetScale() / length)
	end
	model:PivotTo(CFrame.identity)
	return true
end

local function findPart(model: Model, name: string): BasePart?
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and baseName(inst.Name) == name then
			return inst
		end
	end
	return nil
end

local function normaliseProp(model: Model, modelName: string)
	model.WorldPivot = CFrame.identity
	if modelName == "Grenade" then
		-- Thrown, not held: pivot at its centre.
		local centre = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(centre.Position)
		model:PivotTo(CFrame.identity)
		return
	end
	if modelName == "Chopper" then
		-- The game flies the chopper nose-first along its -Z axis; turn the import to match.
		local glass, tail = findPart(model, "Glass"), findPart(model, "TailRotor")
		if glass and tail then
			local nose = glass.Position - tail.Position
			nose = Vector3.new(nose.X, 0, nose.Z)
			if nose.Magnitude > 0.1 then
				model.WorldPivot = CFrame.lookAt(Vector3.zero, nose)
				model:PivotTo(CFrame.identity)
			end
		end
	end
	local _, size = model:GetBoundingBox()
	local expected = PROP_SIZE[modelName]
	if expected then
		local measured = if modelName == "PowerCore" then size.Y else math.max(size.X, size.Y, size.Z)
		if measured > 0 and math.abs(measured / expected - 1) > 0.5 then
			model:ScaleTo(model:GetScale() * expected / measured)
		end
	end
	local cf, newSize = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, newSize.Y / 2, 0))
	model:PivotTo(CFrame.identity)
end

---------------------------------------------------------------------------------------------------
-- Part-built stand-ins, in template space.

local function piece(model: Model, name: string, size: Vector3, cf: CFrame, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local BUILDERS: { [string]: (Model) -> () } = {
	BusterSword = function(m)
		piece(m, "Grip_Wrap", v(0.32, 1.1, 0.32), at(0, 0, 0))
		piece(m, "Pommel", v(0.45, 0.45, 0.45), at(0, 0.7, 0), Enum.PartType.Ball)
		piece(m, "Guard", v(0.42, 0.28, 1.75), at(0, -0.69, 0))
		piece(m, "Blade", v(0.18, 4.4, 1.1), at(0, -3.03, 0.05))
		piece(m, "Tip", v(0.16, 0.6, 0.7), at(0, -5.5, 0.25))
	end,
	Pistol = function(m)
		piece(m, "Slide", v(0.24, 1.15, 0.3), at(0, -0.35, -0.4))
		piece(m, "Frame", v(0.22, 0.9, 0.2), at(0, -0.25, -0.18))
		piece(m, "Handle", v(0.22, 0.32, 0.62), at(0, 0.05, 0.12) * CFrame.Angles(math.rad(-12), 0, 0))
		piece(m, "Accent", v(0.26, 0.5, 0.06), at(0, -0.45, -0.57))
	end,
	BattleAxe = function(m)
		piece(m, "Handle", v(0.2, 2.6, 0.2), at(0, -0.8, 0))
		piece(m, "Wrap", v(0.25, 0.7, 0.25), at(0, 0.1, 0))
		piece(m, "Head", v(0.14, 0.95, 1.0), at(0, -1.85, 0.45))
		piece(m, "Spike", v(0.16, 0.35, 0.35), at(0, -1.85, -0.2))
	end,
	Rifle = function(m)
		piece(m, "Body", v(0.28, 1.8, 0.42), at(0, -0.55, -0.3))
		piece(m, "Barrel", v(0.14, 1.4, 0.14), at(0, -2.1, -0.36))
		piece(m, "Stock", v(0.24, 1.0, 0.45), at(0, 0.75, -0.2))
		piece(m, "Magazine", v(0.18, 0.3, 0.55), at(0, -0.65, 0.1))
		piece(m, "Handle", v(0.2, 0.25, 0.5), at(0, 0.05, 0.05))
	end,
	KnightSword = function(m)
		piece(m, "Grip_Wrap", v(0.24, 0.7, 0.24), at(0, 0, 0))
		piece(m, "Pommel", v(0.32, 0.32, 0.32), at(0, 0.46, 0), Enum.PartType.Ball)
		piece(m, "Guard", v(0.3, 0.22, 1.2), at(0, -0.46, 0))
		piece(m, "Blade", v(0.14, 2.4, 0.45), at(0, -1.77, 0))
	end,
	KnightShield = function(m)
		piece(m, "Rim", v(2.4, 0.15, 3.0), at(0, -0.22, -0.3))
		piece(m, "Face", v(2.2, 0.25, 2.8), at(0, -0.36, -0.3))
		piece(m, "Emblem", v(0.8, 0.1, 0.8), at(0, -0.52, -0.4) * CFrame.Angles(0, math.rad(45), 0))
	end,
	Medkit = function(m)
		piece(m, "Handle", v(0.6, 0.15, 0.15), at(0, 0, 0.08))
		piece(m, "Box", v(1.2, 0.5, 0.8), at(0, 0, 0.55))
		piece(m, "Cross", v(0.5, 0.05, 0.14), at(0, -0.27, 0.55))
		piece(m, "Cross", v(0.14, 0.05, 0.5), at(0, -0.27, 0.55))
	end,
	Grenade = function(m)
		piece(m, "Body", v(0.45, 0.45, 0.45), at(0, 0, 0), Enum.PartType.Ball)
		piece(m, "Cap", v(0.2, 0.14, 0.2), at(0, 0.25, 0))
	end,
	PowerCore = function(m)
		local base = piece(m, "Base", v(1.5, 8, 8), at(0, 0.75, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		base.Name = "Base"
		for _, x in { -2.6, 2.6 } do
			for _, z in { -2.6, 2.6 } do
				piece(m, "Pillar", v(0.8, 7, 0.8), at(x, 4.5, z))
			end
		end
		piece(m, "Crystal", v(2.4, 4.6, 2.4), at(0, 4.8, 0) * CFrame.Angles(0, math.rad(45), 0))
		piece(m, "Ring", v(0.5, 6.4, 6.4), at(0, 4.8, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		piece(m, "Cap", v(0.8, 6.6, 6.6), at(0, 8.4, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	end,
	Chopper = function(m)
		piece(m, "Body", v(6, 6, 12), at(0, 4.5, 0))
		piece(m, "Glass", v(5.4, 3, 3), at(0, 5.5, -6.2))
		piece(m, "Body", v(1.6, 1.6, 10), at(0, 5.5, 11))
		piece(m, "Body", v(0.4, 3, 2), at(0, 7.5, 15.5))
		piece(m, "Rotor", v(24, 0.2, 1.2), at(0, 8.1, 0))
		piece(m, "Rotor", v(1.2, 0.2, 24), at(0, 8.1, 0))
		piece(m, "TailRotor", v(0.2, 3, 0.4), at(1, 7.5, 15.8))
		for _, x in { -2.6, 2.6 } do
			piece(m, "Skids", v(0.5, 0.5, 11), at(x, 0.25, 0))
			piece(m, "Skids", v(0.3, 1.5, 0.3), at(x * 0.8, 1, -2.5))
			piece(m, "Skids", v(0.3, 1.5, 0.3), at(x * 0.8, 1, 2.5))
		end
	end,
}

local function buildFallback(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local builder = BUILDERS[name]
	if builder then
		builder(model)
	end
	model.WorldPivot = CFrame.identity
	prepareParts(model, name)
	return model
end

local function isWeapon(name: string): boolean
	return PROP_SIZE[name] == nil
end

local function store(name: string, model: Model, source: string)
	local old = templates:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	model.Name = name
	model.Parent = templates
	sources[name] = source
	loaded[name] = true
end

local function loadUploaded(name: string, id: number): Model?
	local ok, result = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not ok or not result then
		warn(string.format("[AssetLoader] Could not load %s (asset %d): %s", name, id, tostring(result)))
		return nil
	end
	local container = result :: Model
	local model = Instance.new("Model")
	for _, child in container:GetChildren() do
		child.Parent = model
	end
	container:Destroy()
	prepareParts(model, name)
	if #model:GetDescendants() == 0 then
		model:Destroy()
		return nil
	end
	if isWeapon(name) then
		if not normaliseWeapon(model) then
			warn(string.format("[AssetLoader] %s has no Grip/Fwd/Up markers; using the stand-in", name))
			model:Destroy()
			return nil
		end
	else
		normaliseProp(model, name)
	end
	return model
end

function AssetLoader.init()
	-- Stand-ins first so everything works immediately; uploaded models replace them as they load.
	for _, name in MODEL_NAMES do
		store(name, buildFallback(name), "fallback")
	end
	for name, id in AssetIds.Models or {} do
		if typeof(id) == "number" and id > 0 then
			pending += 1
			task.spawn(function()
				local model = loadUploaded(name, id)
				if model then
					store(name, model, "uploaded")
				end
				pending -= 1
			end)
		end
	end
end

-- Waits until every uploaded model has loaded or failed, or until the timeout.
function AssetLoader.waitForUploads(timeout: number)
	local deadline = os.clock() + timeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

function AssetLoader.source(name: string): string?
	return sources[name]
end

function AssetLoader.clone(name: string): Model
	local template = templates:FindFirstChild(name)
	if not template then
		return buildFallback(name)
	end
	return (template :: Model):Clone()
end

-- Mounts a weapon on a character's hand following the grip convention.
function AssetLoader.mountWeapon(character: Model, modelName: string, handName: string): Model?
	local hand = character:FindFirstChild(handName)
	if not (hand and hand:IsA("BasePart")) then
		return nil
	end
	local weapon = AssetLoader.clone(modelName)
	local attachment = hand:FindFirstChild(if handName == "LeftHand" then "LeftGripAttachment" else "RightGripAttachment")
	local gripOffset = if attachment and attachment:IsA("Attachment") then attachment.Position else Vector3.new(0, -0.15, 0)
	weapon:PivotTo(hand.CFrame * CFrame.new(gripOffset))
	for _, part in weapon:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
	weapon:SetAttribute("Weapon", modelName)
	weapon:SetAttribute("Hand", handName)
	weapon.Parent = character
	return weapon
end

function AssetLoader.removeWeapons(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Weapon") then
			child:Destroy()
		end
	end
end

-- Places a prop model (pivot at its bottom centre) at a world CFrame, anchored.
function AssetLoader.placeProp(name: string, cf: CFrame, parent: Instance): Model
	local model = AssetLoader.clone(name)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = name == "PowerCore"
			part.CanQuery = false
		end
	end
	model:PivotTo(cf)
	model.Parent = parent
	return model
end

return AssetLoader
