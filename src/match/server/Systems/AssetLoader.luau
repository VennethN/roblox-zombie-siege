-- Loads the models uploaded from Blender (Generated/AssetIds), normalises them with their markers
-- (docs/ASSET_CONTRACT.md, docs/ASSETS.md), colours them from Generated/ModelStyles and keeps the results
-- in ReplicatedStorage.Assets, where clients clone them too (the first-person view model). A model that
-- isn't uploaded yet, or can't load in this experience, gets a part-built stand-in with the same markers,
-- so the game always works.
--
-- Template space for weapons: the grip at the origin, the weapon's forward along -Y, its up along -Z
-- (so right is +X). Point markers (Muzzle, Sight, Support, Eject, Spin) become Attachments. Moving parts
-- (Magazine, Slide, Bolt, Pump, Cover) stay separate parts so the view model can animate them.
-- Character pieces (Kit_*, Armor_*, Inf_*, Boss_*) use the character frame (feet at the origin, facing -Z).
-- Props have their pivot at the bottom centre (thrown ones at their centre).
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Generated.AssetIds)
local Weapons = require(Shared.Config.Weapons)
local NpcFactory = require(script.Parent.NpcFactory)

local okStyles, ModelStyles = pcall(function()
	return require(Shared.Generated:FindFirstChild("ModelStyles") :: any)
end)
if not okStyles or typeof(ModelStyles) ~= "table" then
	ModelStyles = {}
end

local AssetLoader = {}

local templates: Folder
if RunService:IsServer() then
	templates = ReplicatedStorage:FindFirstChild("Assets") :: Folder
	if not templates then
		templates = Instance.new("Folder")
		templates.Name = "Assets"
		templates.Parent = ReplicatedStorage
	end
end

local sources: { [string]: string } = {}
local pending = 0

local POINT_MARKERS = { "Muzzle", "Sight", "Support", "Eject", "Spin", "Pivot" }

-- Expected size of props (longest side, or height for the tall ones) to undo the importer's unit scale.
local PROP_SIZE: { [string]: number } = {
	Beacon = 11,
	SupplyCache = 4,
	RadioSet = 1.8,
	JournalNote = 1.2,
	Pustule = 3,
	TraumaStation = 3.2,
	MedPack = 1,
	Tripwire = 1.2,
	Flare = 0.8,
	AmmoCrate = 2.6,
	SandbagWall = 10,
	EvacBoat = 30,
	Chopper = 18,
	Frag = 0.45,
	PipeBomb = 0.7,
	Flashbang = 0.5,
	Molotov = 0.8,
}
local TALL = { Beacon = true, Pustule = true, TraumaStation = true }
local CENTRED = { MedPack = true, Flare = true, Frag = true, PipeBomb = true, Flashbang = true, Molotov = true }

local GLOW: { [string]: Color3 } = {
	Beacon = Color3.fromRGB(255, 236, 200),
	SupplyCache = Color3.fromRGB(255, 200, 140),
	RadioSet = Color3.fromRGB(255, 170, 60),
	Pustule = Color3.fromRGB(205, 230, 110),
	TraumaStation = Color3.fromRGB(110, 230, 150),
	Tripwire = Color3.fromRGB(255, 60, 50),
	Flare = Color3.fromRGB(255, 80, 60),
	C5 = Color3.fromRGB(255, 40, 40),
	EvacBoat = Color3.fromRGB(255, 230, 190),
	Chopper = Color3.fromRGB(255, 80, 60),
}
local ORGANIC_GLOW = Color3.fromRGB(200, 225, 110)

-- Every model the game uses (the old sci-fi ones stay uploaded but aren't loaded).
local function neededModels(): { string }
	local set: { [string]: boolean } = {}
	for _, weapon in Weapons do
		if typeof(weapon) == "table" and weapon.Model then
			set[weapon.Model] = true
		end
	end
	for name in PROP_SIZE do
		set[name] = true
	end
	for _, class in { "Rifleman", "Medic", "Scout", "Breacher", "Gunner", "Vanguard" } do
		set["Kit_" .. class] = true
	end
	for _, name in { "Bloater", "Howler", "Spitter", "Binder", "Ripper", "Brute", "Leech", "Stalker" } do
		set["Inf_" .. name] = true
	end
	for _, name in { "Matriarch", "Warden", "Bloom" } do
		set["Boss_" .. name] = true
	end
	local list = {}
	for name in set do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end
local MODEL_NAMES = neededModels()

local function isCharacterPiece(name: string): boolean
	local prefix = string.match(name, "^(%a+)_")
	return prefix == "Kit" or prefix == "Armor" or prefix == "Inf" or prefix == "Boss"
end

local function isWeapon(name: string): boolean
	return PROP_SIZE[name] == nil and not isCharacterPiece(name)
end

local function baseName(name: string): string
	return (string.gsub(name, "[%.]%d+$", ""))
end

---------------------------------------------------------------------------------------------------
-- Colours

local MATERIALS: { [string]: Enum.Material } = {}
for _, item in Enum.Material:GetEnumItems() do
	MATERIALS[item.Name] = item
end

local WOOD_GUNS = { R7 = true, Warden12 = true, L308 = true }

-- Colour and material for a part when ModelStyles has nothing for it.
local function guessStyle(modelName: string, part: string): (Color3, Enum.Material)
	local key = string.lower(part)
	local function has(word: string): boolean
		return string.find(key, word, 1, true) ~= nil
	end
	if has("glow") then
		return GLOW[modelName] or ORGANIC_GLOW, Enum.Material.Neon
	elseif has("lens") or has("glass") or has("bottle") then
		return Color3.fromRGB(120, 150, 160), Enum.Material.Glass
	elseif WOOD_GUNS[modelName] and (has("stock") or has("handguard") or has("pump") or has("grip")) then
		return Color3.fromRGB(96, 62, 36), Enum.Material.Wood
	elseif has("stock") or has("grip") or has("handguard") or has("frame") or has("pump") then
		return Color3.fromRGB(32, 33, 35), Enum.Material.Plastic
	elseif has("blade") or has("edge") then
		return Color3.fromRGB(150, 152, 156), Enum.Material.Metal
	elseif has("handle") and modelName == "FireAxe" then
		return Color3.fromRGB(110, 78, 46), Enum.Material.Wood
	elseif modelName == "FireAxe" and has("head") then
		return Color3.fromRGB(150, 36, 30), Enum.Material.Metal
	elseif has("sandbag") or has("bags") or has("canvas") or has("bag") or has("strap") or has("rag") then
		return Color3.fromRGB(120, 108, 80), Enum.Material.Fabric
	elseif has("case") then
		return Color3.fromRGB(70, 82, 54), Enum.Material.Plastic
	elseif has("crate") or has("lid") or has("board") then
		return Color3.fromRGB(84, 89, 56), Enum.Material.Wood
	elseif has("paper") then
		return Color3.fromRGB(220, 214, 196), Enum.Material.Plaster
	elseif has("plus") then
		return Color3.fromRGB(235, 240, 235), Enum.Material.Plastic
	elseif has("rounds") then
		return Color3.fromRGB(178, 138, 66), Enum.Material.Metal
	elseif has("goods") then
		return Color3.fromRGB(133, 115, 82), Enum.Material.Fabric
	elseif has("rotor") or has("skids") then
		return Color3.fromRGB(40, 42, 44), Enum.Material.Metal
	elseif has("stalk") or has("sac") or string.sub(modelName, 1, 4) == "Inf_" or string.sub(modelName, 1, 5) == "Boss_" then
		return Color3.fromRGB(92, 84, 90), Enum.Material.Leather
	end
	return Color3.fromRGB(48, 50, 54), Enum.Material.Metal
end

local function applyStyle(inst: BasePart, modelName: string)
	local styles = (ModelStyles :: any)[modelName]
	local partKey = baseName(inst.Name)
	local style = styles and (styles[partKey] or styles[inst.Name])
	local color: Color3, material: Enum.Material
	if typeof(style) == "table" and typeof(style[1]) == "number" then
		color = Color3.fromRGB(style[1], style[2], style[3])
		material = MATERIALS[style[4] or "Plastic"] or Enum.Material.Plastic
	else
		color, material = guessStyle(modelName, partKey)
	end
	if string.find(string.lower(partKey), "glow", 1, true) then
		color = GLOW[modelName] or (if typeof(style) == "table" then color else ORGANIC_GLOW)
		material = Enum.Material.Neon
		inst.CastShadow = false
	end
	inst.Color = color
	inst.Material = material
	if material == Enum.Material.Glass then
		inst.Transparency = 0.45
	end
	for _, child in inst:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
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
			applyStyle(inst, modelName)
		elseif inst:IsA("Script") or inst:IsA("LocalScript") or inst:IsA("PackageLink") then
			inst:Destroy()
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Markers and frames

local function findMarkers(model: Model, names: { string }): { [string]: BasePart }
	local markers: { [string]: BasePart } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			local key = baseName(inst.Name)
			for _, marker in names do
				if key == marker or string.sub(key, -(#marker + 2)) == "__" .. marker then
					markers[marker] = inst
				end
			end
		end
	end
	return markers
end

-- The biggest part that isn't a marker or a moving part: anchors attachments and welds.
local MOVING = { Magazine = true, Slide = true, Bolt = true, Pump = true, Cover = true }
local function mainPart(model: Model, skip: { [Instance]: boolean }?): BasePart?
	local anchor: BasePart? = nil
	local biggest = -1
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and not (skip and skip[inst]) and not MOVING[baseName(inst.Name)] then
			local volume = inst.Size.X * inst.Size.Y * inst.Size.Z
			if volume > biggest then
				anchor, biggest = inst, volume
			end
		end
	end
	return anchor
end

local function convertPointMarkers(model: Model)
	local markers = findMarkers(model, POINT_MARKERS)
	if next(markers) == nil then
		return
	end
	local skip: { [Instance]: boolean } = {}
	for _, marker in markers do
		skip[marker] = true
	end
	for _, other in findMarkers(model, { "Grip", "Fwd", "Up" }) do
		skip[other] = true
	end
	local anchor = mainPart(model, skip)
	if not anchor then
		return
	end
	for name, marker in markers do
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = anchor
		attachment.WorldPosition = marker.Position
		marker:Destroy()
	end
end

local function normaliseFramed(model: Model, characterFrame: boolean): boolean
	convertPointMarkers(model)
	local markers = findMarkers(model, { "Grip", "Fwd", "Up" })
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
	if characterFrame then
		model.WorldPivot = CFrame.fromMatrix(origin, right, upVector, -forward)
	else
		model.WorldPivot = CFrame.fromMatrix(origin, right, -forward, -upVector)
	end
	if math.abs(length - 1) > 0.02 then
		model:ScaleTo(model:GetScale() / length)
	end
	model:PivotTo(CFrame.identity)
	return true
end

local function normaliseProp(model: Model, modelName: string)
	convertPointMarkers(model)
	-- The importer turns a model without Grip/Fwd/Up markers half a turn about Y (measured on real
	-- servers: the boat's wheelhouse, the radio's dial and the supply cache's lamp all came in facing +Z
	-- while the exports face -Z). Turn it back so the front faces the placement CFrame's LookVector.
	model.WorldPivot = CFrame.identity
	model:PivotTo(CFrame.Angles(0, math.pi, 0))
	model.WorldPivot = CFrame.identity
	local _, size = model:GetBoundingBox()
	local expected = PROP_SIZE[modelName]
	if expected then
		local measured = if TALL[modelName] then size.Y else math.max(size.X, size.Y, size.Z)
		if measured > 0 and math.abs(measured / expected - 1) > 0.35 then
			model:ScaleTo(model:GetScale() * expected / measured)
		end
	end
	local cf, newSize = model:GetBoundingBox()
	-- A Pivot marker (the evac boat's waterline) overrides the usual bottom centre.
	local pivotMarker = model:FindFirstChild("Pivot", true)
	if pivotMarker and pivotMarker:IsA("Attachment") then
		model.WorldPivot = CFrame.new(pivotMarker.WorldPosition)
	elseif CENTRED[modelName] then
		model.WorldPivot = CFrame.new(cf.Position)
	else
		model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, newSize.Y / 2, 0))
	end
	model:PivotTo(CFrame.identity)
end

-- Welds every part to the main part; moving parts get a Motor6D (so the view model can animate them).
local function rig(model: Model)
	local main = mainPart(model)
	if not main then
		return
	end
	model.PrimaryPart = main
	main.Name = baseName(main.Name)
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and inst ~= main then
			for _, old in inst:GetChildren() do
				if old:IsA("JointInstance") or old:IsA("WeldConstraint") then
					old:Destroy()
				end
			end
			local key = baseName(inst.Name)
			if MOVING[key] then
				inst.Name = key
				local motor = Instance.new("Motor6D")
				motor.Name = key
				motor.Part0 = main
				motor.Part1 = inst
				motor.C0 = main.CFrame:ToObjectSpace(inst.CFrame)
				motor.C1 = CFrame.identity
				motor.Parent = main
			else
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = main
				weld.Part1 = inst
				weld.Parent = inst
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Part-built stand-ins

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

-- A box in the weapon's grip frame: s right, f forward, u up (template = (s, -f, -u)).
local function gbox(model: Model, name: string, s: number, f: number, u: number, ws: number, wf: number, wu: number): Part
	return piece(model, name, Vector3.new(ws, wf, wu), CFrame.new(s, -f, -u))
end

local function gpoint(part: BasePart, name: string, s: number, f: number, u: number)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = part
	a.WorldPosition = Vector3.new(s, -f, -u)
end

type GunSpec = {
	Length: number, -- muzzle distance from the grip
	Rear: number, -- stock end behind the grip (negative f)
	Bore: number, -- barrel height above the grip
	Sight: number, -- sight line height above the grip
	SightF: number, -- sight marker forward position
	Mag: { number }?, -- f, length down, thickness
	Support: number?, -- f of the left hand
	Wood: boolean?,
	Optic: boolean?,
	Pump: boolean?,
	Box: boolean?,
}

local function buildGun(model: Model, spec: GunSpec)
	local bore = spec.Bore
	local receiver = gbox(model, "Receiver", 0, 0.45, bore - 0.02, 0.22, 1.5, 0.3)
	gbox(model, "Barrel", 0, (0.9 + spec.Length) / 2 + 0.25, bore, 0.09, spec.Length - 0.9, 0.09)
	gbox(model, "Handguard", 0, 1.15, bore - 0.06, 0.2, 0.9, 0.22)
	gbox(model, "Grip", 0, -0.02, -0.12, 0.16, 0.22, 0.5)
	if spec.Rear < -0.2 then
		gbox(model, "Stock", 0, (spec.Rear - 0.3) / 2, bore - 0.08, 0.16, -spec.Rear - 0.3, 0.32)
	end
	if spec.Mag then
		gbox(model, "Magazine", 0, spec.Mag[1], bore - 0.15 - spec.Mag[2] / 2, spec.Mag[3], 0.25, spec.Mag[2])
	end
	if spec.Optic then
		gbox(model, "Optic", 0, spec.SightF + 0.25, spec.Sight, 0.18, 0.5, 0.18)
	else
		gbox(model, "Sights", 0, spec.SightF, spec.Sight - 0.04, 0.06, 0.08, 0.08)
		gbox(model, "Sights", 0, spec.Length - 0.1, spec.Sight - 0.04, 0.04, 0.05, 0.08)
	end
	if spec.Pump then
		gbox(model, "Pump", 0, 1.3, bore - 0.17, 0.2, 0.6, 0.16)
	end
	gbox(model, "Bolt", 0.12, 0.3, bore + 0.04, 0.06, 0.12, 0.06)
	gpoint(receiver, "Muzzle", 0, spec.Length, bore)
	gpoint(receiver, "Sight", 0, spec.SightF, spec.Sight)
	gpoint(receiver, "Support", 0, spec.Support or 1.15, bore - 0.2)
	gpoint(receiver, "Eject", 0.12, 0.35, bore + 0.05)
end

local GUNS: { [string]: GunSpec } = {
	P9 = { Length = 0.62, Rear = 0, Bore = 0.2, Sight = 0.32, SightF = -0.08, Mag = { -0.02, 0.45, 0.12 }, Support = -0.05 },
	Vesper = { Length = 1.55, Rear = -0.7, Bore = 0.3, Sight = 0.48, SightF = 0.1, Mag = { 0.42, 0.7, 0.12 }, Support = 0.9 },
	R7 = { Length = 2.3, Rear = -1.1, Bore = 0.3, Sight = 0.5, SightF = 0.35, Mag = { 0.45, 0.8, 0.14 }, Wood = true },
	C5 = { Length = 2.0, Rear = -1.0, Bore = 0.3, Sight = 0.62, SightF = 0.3, Mag = { 0.42, 0.75, 0.13 }, Optic = true },
	Warden12 = { Length = 2.6, Rear = -1.1, Bore = 0.32, Sight = 0.42, SightF = 0.1, Pump = true, Wood = true },
	L308 = { Length = 2.9, Rear = -1.1, Bore = 0.3, Sight = 0.7, SightF = 0.1, Mag = { 0.45, 0.25, 0.14 }, Optic = true, Wood = true },
	D10 = { Length = 2.7, Rear = -1.1, Bore = 0.3, Sight = 0.7, SightF = 0.1, Mag = { 0.45, 0.55, 0.14 }, Optic = true },
	Anvil = { Length = 2.8, Rear = -1.1, Bore = 0.32, Sight = 0.56, SightF = 0.25, Mag = { 0.5, 0.55, 0.4 }, Box = true },
}

local function buildMelee(model: Model, name: string)
	if name == "FireAxe" then
		local handle = gbox(model, "Handle", 0, 1.3, 0, 0.14, 2.9, 0.18)
		gbox(model, "Head", 0, 2.6, 0.3, 0.12, 0.35, 0.6)
		gbox(model, "Edge", 0, 2.6, -0.1, 0.06, 0.5, 0.25)
		gpoint(handle, "Support", 0, 1.2, 0)
	elseif name == "Machete" then
		gbox(model, "Handle", 0, 0.05, 0, 0.12, 0.5, 0.16)
		gbox(model, "Blade", 0, 1.0, -0.05, 0.04, 1.45, 0.3)
	else
		gbox(model, "Handle", 0, 0, 0, 0.12, 0.4, 0.14)
		gbox(model, "Guard", 0, 0.22, 0, 0.1, 0.05, 0.3)
		gbox(model, "Blade", 0, 0.5, 0, 0.03, 0.55, 0.16)
	end
end

local function propBuilders(): { [string]: (Model) -> () }
	local function box(m: Model, name: string, size: Vector3, pos: Vector3): Part
		return piece(m, name, size, CFrame.new(pos))
	end
	return {
		Beacon = function(m)
			box(m, "Base", Vector3.new(3, 0.3, 3), Vector3.new(0, 0.15, 0))
			box(m, "Battery", Vector3.new(1.4, 1, 1), Vector3.new(0.6, 0.8, 0.6))
			box(m, "Mast", Vector3.new(0.35, 9.4, 0.35), Vector3.new(0, 5, 0))
			box(m, "Lamp", Vector3.new(1.8, 1.2, 1), Vector3.new(0, 10.2, 0))
			box(m, "Glow", Vector3.new(1.5, 0.9, 0.1), Vector3.new(0, 10.2, -0.52))
			box(m, "Antenna", Vector3.new(0.08, 3, 0.08), Vector3.new(0.5, 11.5, 0.3))
		end,
		SupplyCache = function(m)
			box(m, "Crate", Vector3.new(4, 1.8, 2.6), Vector3.new(0, 0.9, 0))
			local lid = box(m, "Lid", Vector3.new(4, 0.2, 2.6), Vector3.new(0, 2.2, 1.4))
			lid.CFrame = CFrame.new(0, 2.2, 1.4) * CFrame.Angles(math.rad(70), 0, 0)
			box(m, "Goods", Vector3.new(3.4, 0.5, 2), Vector3.new(0, 1.9, 0))
			box(m, "Lamp", Vector3.new(0.4, 0.5, 0.4), Vector3.new(1.7, 2.1, -1))
			box(m, "Glow", Vector3.new(0.3, 0.3, 0.3), Vector3.new(1.7, 2.2, -1))
		end,
		RadioSet = function(m)
			box(m, "Crate", Vector3.new(1.8, 0.7, 1.2), Vector3.new(0, 0.35, 0))
			box(m, "Body", Vector3.new(1.4, 0.7, 0.9), Vector3.new(0, 1.05, 0))
			box(m, "Glow", Vector3.new(0.4, 0.2, 0.05), Vector3.new(0, 1.15, -0.47))
			box(m, "Antenna", Vector3.new(0.05, 2.2, 0.05), Vector3.new(0.55, 2.4, 0.3))
		end,
		JournalNote = function(m)
			box(m, "Board", Vector3.new(0.9, 0.06, 1.2), Vector3.new(0, 0.03, 0))
			box(m, "Paper", Vector3.new(0.8, 0.04, 1.05), Vector3.new(0, 0.08, 0.04))
			box(m, "Clip", Vector3.new(0.3, 0.08, 0.1), Vector3.new(0, 0.1, -0.52))
		end,
		Pustule = function(m)
			box(m, "Stalk", Vector3.new(0.6, 1.6, 0.6), Vector3.new(0, 0.8, 0))
			piece(m, "Sac", Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 2, 0), Enum.PartType.Ball)
			piece(m, "Glow", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 2.1, -0.5), Enum.PartType.Ball)
		end,
		TraumaStation = function(m)
			box(m, "Legs", Vector3.new(2.2, 1.6, 1.2), Vector3.new(0, 0.8, 0))
			box(m, "Case", Vector3.new(2.4, 0.8, 1.4), Vector3.new(0, 2, 0))
			box(m, "Plus", Vector3.new(0.6, 0.15, 0.15), Vector3.new(0, 2, -0.72))
			box(m, "Plus", Vector3.new(0.15, 0.6, 0.15), Vector3.new(0, 2, -0.72))
			box(m, "Lamp", Vector3.new(0.3, 0.6, 0.3), Vector3.new(0.9, 2.7, 0))
			box(m, "Glow", Vector3.new(0.25, 0.25, 0.25), Vector3.new(0.9, 3.05, 0))
		end,
		MedPack = function(m)
			box(m, "Bag", Vector3.new(1, 0.5, 0.6), Vector3.zero)
			box(m, "Plus", Vector3.new(0.3, 0.05, 0.1), Vector3.new(0, 0.27, 0))
		end,
		Tripwire = function(m)
			box(m, "Body", Vector3.new(1.2, 0.6, 0.3), Vector3.new(0, 0.7, 0))
			box(m, "Legs", Vector3.new(0.8, 0.4, 0.1), Vector3.new(0, 0.2, 0))
			box(m, "Glow", Vector3.new(0.08, 0.08, 0.05), Vector3.new(0.45, 0.85, -0.16))
		end,
		Flare = function(m)
			piece(m, "Stick", Vector3.new(0.7, 0.14, 0.14), CFrame.identity, Enum.PartType.Cylinder)
			piece(m, "Glow", Vector3.new(0.16, 0.16, 0.16), CFrame.new(0.38, 0, 0), Enum.PartType.Ball)
		end,
		AmmoCrate = function(m)
			box(m, "Crate", Vector3.new(2.6, 1.2, 1.4), Vector3.new(0, 0.6, 0))
			box(m, "Rounds", Vector3.new(2.2, 0.3, 1.1), Vector3.new(0, 1.3, 0))
		end,
		SandbagWall = function(m)
			for row = 0, 2 do
				for i = 0, 4 do
					box(m, "Bags", Vector3.new(2, 1.2, 1.6 - row * 0.2), Vector3.new(-4 + i * 2 + (row % 2) * 0.5, 0.6 + row * 1.15, 0))
				end
			end
		end,
		-- The pivot is the waterline (the map's approach path is at water level); the bow points along -Z.
		EvacBoat = function(m)
			box(m, "Hull", Vector3.new(9, 4, 30), Vector3.new(0, 0.4, 0))
			box(m, "Cabin", Vector3.new(6, 4.5, 8), Vector3.new(0, 4.6, 3))
			box(m, "Glass", Vector3.new(5, 1.5, 0.2), Vector3.new(0, 5.4, -1))
			box(m, "Mast", Vector3.new(0.4, 8, 0.4), Vector3.new(0, 8.4, 6))
			box(m, "Glow", Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 12.4, 6))
		end,
		Chopper = function(m)
			box(m, "Body", Vector3.new(6, 6, 12), Vector3.new(0, 4.5, 0))
			box(m, "Glass", Vector3.new(5.4, 3, 3), Vector3.new(0, 5.5, -6.2))
			box(m, "Body", Vector3.new(1.6, 1.6, 10), Vector3.new(0, 5.5, 11))
			box(m, "Rotor", Vector3.new(24, 0.2, 1.2), Vector3.new(0, 8.1, 0))
			box(m, "Rotor", Vector3.new(1.2, 0.2, 24), Vector3.new(0, 8.1, 0))
			box(m, "Skids", Vector3.new(0.5, 0.5, 11), Vector3.new(-2.6, 0.25, 0))
			box(m, "Skids", Vector3.new(0.5, 0.5, 11), Vector3.new(2.6, 0.25, 0))
		end,
		Frag = function(m)
			piece(m, "Body", Vector3.new(0.4, 0.4, 0.4), CFrame.identity, Enum.PartType.Ball)
			box(m, "Lever", Vector3.new(0.06, 0.3, 0.1), Vector3.new(0.18, 0.1, 0))
		end,
		PipeBomb = function(m)
			piece(m, "Pipe", Vector3.new(0.7, 0.2, 0.2), CFrame.identity, Enum.PartType.Cylinder)
			box(m, "Tape", Vector3.new(0.2, 0.22, 0.22), Vector3.zero)
		end,
		Flashbang = function(m)
			piece(m, "Body", Vector3.new(0.5, 0.22, 0.22), CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
		end,
		Molotov = function(m)
			piece(m, "Bottle", Vector3.new(0.6, 0.3, 0.3), CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
			box(m, "Rag", Vector3.new(0.12, 0.25, 0.12), Vector3.new(0, 0.42, 0))
		end,
	}
end
local PROPS = propBuilders()

local function buildFallback(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	if GUNS[name] then
		buildGun(model, GUNS[name])
	elseif name == "FireAxe" or name == "Machete" or name == "Knife" then
		buildMelee(model, name)
	elseif PROPS[name] then
		PROPS[name](model)
	end
	model.WorldPivot = CFrame.identity
	prepareParts(model, name)
	if isWeapon(name) then
		rig(model)
	end
	return model
end

local function store(name: string, model: Model, source: string)
	local old = templates:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	model.Name = name
	model:SetAttribute("Source", source)
	model.Parent = templates
	sources[name] = source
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
	if #model:GetDescendants() == 0 then
		model:Destroy()
		return nil
	end
	if isWeapon(name) or isCharacterPiece(name) then
		if not normaliseFramed(model, isCharacterPiece(name)) then
			warn(string.format("[AssetLoader] %s has no Grip/Fwd/Up markers; using the stand-in", name))
			model:Destroy()
			return nil
		end
	else
		normaliseProp(model, name)
	end
	prepareParts(model, name)
	if isWeapon(name) then
		rig(model)
	end
	return model
end

---------------------------------------------------------------------------------------------------

local initialised = false

-- Builds the stand-ins and starts loading the uploads. Safe to call more than once (the match, the lobby
-- statues and the tests all call it); only the first call does anything.
function AssetLoader.init()
	if initialised then
		return
	end
	initialised = true
	for _, name in MODEL_NAMES do
		if not isCharacterPiece(name) then
			store(name, buildFallback(name), "fallback")
		end
	end
	for _, name in MODEL_NAMES do
		local id = (AssetIds.Models or {})[name]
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

function AssetLoader.waitForUploads(timeout: number)
	local deadline = os.clock() + timeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

function AssetLoader.source(name: string): string?
	return sources[name]
end

function AssetLoader.has(name: string): boolean
	return templates ~= nil and templates:FindFirstChild(name) ~= nil
end

function AssetLoader.clone(name: string): Model
	local template = templates and templates:FindFirstChild(name)
	if not template then
		return buildFallback(name)
	end
	return (template :: Model):Clone()
end

function AssetLoader.removeKit(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Kit") then
			child:Destroy()
		end
	end
end

-- Fits a character piece set (Kit_*, Inf_*, Boss_*) over an R15 character: each piece is named after
-- the body part it covers (or `<BodyPart>_<Name>`), placed relative to that part as in the blocky rest
-- pose and stretched to the part's actual size. With a Head piece, the face and hats are hidden.
function AssetLoader.mountKit(character: Model, name: string): Model?
	local template = templates and templates:FindFirstChild(name)
	if not template then
		return nil
	end
	local kit = (template :: Model):Clone()
	kit.Name = "Kit"
	kit:SetAttribute("Kit", name)
	local coversHead = false
	for _, piece in kit:GetDescendants() do
		if piece:IsA("BasePart") then
			local key = baseName(piece.Name)
			local partName = string.match(key, "^Glow_(.+)$") or string.match(key, "^(%a+)_") or key
			local bodyPart = character:FindFirstChild(partName)
			local rest = NpcFactory.RestParts[partName]
			if bodyPart and bodyPart:IsA("BasePart") and rest then
				local offset = CFrame.new(rest.Center):ToObjectSpace(piece.CFrame)
				local scale = bodyPart.Size / rest.Size
				piece.Size = piece.Size * scale
				piece.CFrame = bodyPart.CFrame * CFrame.new(offset.Position * scale) * offset.Rotation
				piece.Anchored = false
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = bodyPart
				weld.Part1 = piece
				weld.Parent = piece
				if key == "Head" then
					coversHead = true
				end
			else
				piece:Destroy()
			end
		end
	end
	kit.Parent = character
	if coversHead then
		local head = character:FindFirstChild("Head")
		for _, child in character:GetChildren() do
			if child:IsA("Accessory") then
				local handle = child:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") then
					local weld = handle:FindFirstChildOfClass("Weld")
					if weld and weld.Part1 == head then
						handle.Transparency = 1
					end
				end
			end
		end
		if head then
			for _, decal in head:GetChildren() do
				if decal:IsA("Decal") then
					decal.Transparency = 1
				end
			end
		end
	end
	return kit
end

-- Old name kept for code written against it.
function AssetLoader.mountArmor(character: Model, name: string): Model?
	local full = if isCharacterPiece(name) then name else "Kit_" .. name
	return AssetLoader.mountKit(character, full)
end
AssetLoader.removeArmor = AssetLoader.removeKit

-- Mounts a weapon on a character's hand following the grip convention.
function AssetLoader.mountWeapon(character: Model, modelName: string, handName: string?): Model?
	local hand = character:FindFirstChild(handName or "RightHand")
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
			part.CanQuery = false
		end
	end
	local main = weapon.PrimaryPart
	if main then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = main
		weld.Parent = main
	else
		for _, part in weapon:GetDescendants() do
			if part:IsA("BasePart") then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = hand
				weld.Part1 = part
				weld.Parent = part
			end
		end
	end
	weapon:SetAttribute("Weapon", modelName)
	weapon:SetAttribute("Hand", handName or "RightHand")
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

-- Places a prop (pivot at its bottom centre) at a world CFrame, anchored.
function AssetLoader.placeProp(name: string, cf: CFrame, parent: Instance, collide: boolean?): Model
	local model = AssetLoader.clone(name)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = collide == true and part.Material ~= Enum.Material.Neon
			part.CanQuery = collide == true
		elseif part:IsA("JointInstance") or part:IsA("WeldConstraint") then
			part:Destroy()
		end
	end
	model:PivotTo(cf)
	model.Parent = parent
	return model
end

return AssetLoader
