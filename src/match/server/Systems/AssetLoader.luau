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
local Classes = require(Shared.Config.Classes)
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
	-- The fantasy props (docs/FANTASY.md): the code places these and falls back to the old ones above.
	Wardfire = 11,
	WayfarerCache = 4,
	SpeakingStone = 2.6,
	Airship = 30,
	Frag = 0.45,
	PipeBomb = 0.7,
	Flashbang = 0.5,
	Molotov = 0.8,
	-- The fantasy throwables (Config.Items `Model`, blender/scripts/throwables_fantasy.py) that replace those four.
	Throw_FireFlask = 0.45,
	Throw_BlastPowder = 0.7,
	Throw_FlashPowder = 0.5,
	Throw_OilFlask = 0.8,
	-- The heroes' skill props (docs/FANTASY.md; part-built here until made in Blender).
	Snare = 1.4,
	RallyBanner = 7.2,
	SanctuaryWard = 4,
	MendingLight = 0.8,
	Fireball = 1.2,
}
local TALL = { Beacon = true, Pustule = true, TraumaStation = true, Wardfire = true, SpeakingStone = true, RallyBanner = true, SanctuaryWard = true }
local CENTRED = {
	MedPack = true,
	Flare = true,
	Frag = true,
	PipeBomb = true,
	Flashbang = true,
	Molotov = true,
	Throw_FireFlask = true,
	Throw_BlastPowder = true,
	Throw_FlashPowder = true,
	Throw_OilFlask = true,
	MendingLight = true,
	Fireball = true,
}

local GLOW: { [string]: Color3 } = {
	Beacon = Color3.fromRGB(255, 236, 200),
	SupplyCache = Color3.fromRGB(255, 200, 140),
	RadioSet = Color3.fromRGB(255, 170, 60),
	Pustule = Color3.fromRGB(205, 230, 110),
	TraumaStation = Color3.fromRGB(110, 230, 150),
	Tripwire = Color3.fromRGB(255, 60, 50),
	Flare = Color3.fromRGB(255, 80, 60),
	C5 = Color3.fromRGB(255, 40, 40),
	Hero_RuneStaff = Color3.fromRGB(120, 214, 255),
	RallyBanner = Color3.fromRGB(255, 214, 140),
	SanctuaryWard = Color3.fromRGB(255, 226, 150),
	MendingLight = Color3.fromRGB(255, 238, 176),
	Fireball = Color3.fromRGB(255, 140, 60),
	EvacBoat = Color3.fromRGB(255, 230, 190),
	Chopper = Color3.fromRGB(255, 80, 60),
	Wardfire = Color3.fromRGB(255, 190, 110),
	WayfarerCache = Color3.fromRGB(255, 196, 128),
	SpeakingStone = Color3.fromRGB(120, 214, 255),
	Airship = Color3.fromRGB(255, 160, 80),
}
local ORGANIC_GLOW = Color3.fromRGB(200, 225, 110)

-- Colours and materials of the fantasy props' stand-in parts (as ModelStyles gives them for uploads):
-- weathered stone, wood and iron, canvas; the Glow parts take GLOW above.
local STANDIN_STYLES: { [string]: { [string]: { any } } } = {
	Wardfire = {
		Plinth = { 104, 98, 88, "Cobblestone" },
		Stone = { 84, 87, 92, "Slate" },
		StoneTop = { 78, 81, 86, "Slate" },
		BrazierStem = { 50, 45, 41, "CorrodedMetal" },
		Brazier = { 56, 49, 43, "CorrodedMetal" },
	},
	WayfarerCache = {
		Chest = { 104, 74, 46, "WoodPlanks" },
		ChestBand = { 58, 52, 46, "CorrodedMetal" },
		Lid = { 96, 68, 42, "WoodPlanks" },
		Goods = { 128, 108, 80, "Fabric" },
		LanternPost = { 78, 58, 40, "Wood" },
		LanternArm = { 52, 46, 42, "Metal" },
		LanternCap = { 46, 42, 38, "Metal" },
	},
	SpeakingStone = {
		Base = { 100, 96, 88, "Cobblestone" },
		Stone = { 78, 82, 90, "Slate" },
	},
	Airship = {
		Envelope = { 168, 152, 124, "Fabric" },
		EnvelopeCap = { 160, 144, 116, "Fabric" },
		Gondola = { 92, 66, 44, "WoodPlanks" },
		GondolaRail = { 70, 52, 36, "Wood" },
		Rope = { 120, 104, 78, "Fabric" },
		Fin = { 122, 64, 48, "WoodPlanks" },
		Propeller = { 70, 52, 36, "Wood" },
	},
	-- The fantasy throwables, as their Blender export colours them (these also colour the uploads until
	-- ModelStyles lists them): glass and brass, wood and iron, linen and leather.
	Throw_FireFlask = {
		Flask = { 189, 204, 194, "Glass" },
		Glow = { 255, 107, 28, "Neon" },
		Cage = { 158, 120, 61, "Metal" },
		Stopper = { 148, 112, 74, "Wood" },
		Fuse = { 54, 43, 31, "Fabric" },
	},
	Throw_BlastPowder = {
		Keg = { 110, 71, 38, "Wood" },
		Heads = { 82, 54, 31, "Wood" },
		Hoops = { 54, 51, 48, "CorrodedMetal" },
		Bung = { 158, 120, 61, "Metal" },
		Fuse = { 54, 43, 31, "Fabric" },
	},
	Throw_FlashPowder = {
		Pouch = { 181, 166, 133, "Fabric" },
		Cord = { 66, 41, 23, "Leather" },
		Seal = { 117, 23, 18, "Plastic" },
		Fuse = { 54, 43, 31, "Fabric" },
	},
	Throw_OilFlask = {
		Bottle = { 163, 184, 148, "Glass" },
		Oil = { 204, 133, 33, "Glass" },
		Stopper = { 148, 112, 74, "Wood" },
		Rag = { 143, 120, 87, "Fabric" },
	},
}

-- The heroes' weapons and skill props as part-built stand-ins (until the Blender models are uploaded):
-- worn steel, dark wood and leather, a little gold.
local HERO_STANDIN_STYLES: { [string]: { [string]: { any } } } = {
	Hero_BusterSword = { Blade = { 150, 152, 156, "Metal" }, Guard = { 58, 54, 50, "Metal" }, Handle = { 70, 46, 30, "Leather" }, Pommel = { 58, 54, 50, "Metal" } },
	Hero_ArmingSword = { Blade = { 170, 172, 176, "Metal" }, Guard = { 150, 120, 60, "Metal" }, Handle = { 80, 52, 32, "Leather" }, Pommel = { 150, 120, 60, "Metal" } },
	Hero_KiteShield = { Face = { 36, 54, 94, "Wood" }, Rim = { 54, 54, 56, "Metal" }, Emblem = { 204, 158, 72, "Metal" }, Straps = { 70, 46, 30, "Leather" } },
	Hero_Longbow = { Riser = { 54, 34, 22, "Wood" }, Limbs = { 158, 100, 54, "Wood" }, Handle = { 56, 64, 38, "Leather" }, String = { 214, 204, 174, "Fabric" }, Nocks = { 34, 26, 20, "Leather" } },
	Hero_Arrow = { Shaft = { 184, 150, 102, "Wood" }, Head = { 120, 122, 126, "Metal" }, Fletching = { 84, 118, 70, "Fabric" }, Nock = { 34, 26, 20, "Leather" } },
	Hero_RuneStaff = { Shaft = { 54, 34, 22, "Wood" }, Handle = { 70, 46, 30, "Leather" }, Bands = { 44, 44, 46, "Metal" }, Prongs = { 54, 34, 22, "Wood" }, Fittings = { 204, 158, 72, "Metal" } },
	Hero_Mace = { Shaft = { 54, 34, 22, "Wood" }, Handle = { 70, 46, 30, "Leather" }, Head = { 120, 122, 126, "Metal" }, Fittings = { 204, 158, 72, "Metal" } },
	Hero_HandCrossbow = { Stock = { 96, 56, 30, "Wood" }, Prod = { 110, 112, 116, "Metal" }, String = { 214, 204, 174, "Fabric" }, Bolt = { 184, 150, 102, "Wood" }, Fittings = { 204, 158, 72, "Metal" }, Sights = { 44, 44, 46, "Metal" } },
	Hero_Flintlock = { Stock = { 96, 56, 30, "Wood" }, Barrel = { 40, 42, 48, "Metal" }, Lock = { 76, 78, 82, "Metal" }, Hammer = { 76, 78, 82, "Metal" }, Furniture = { 178, 136, 66, "Metal" }, Sights = { 44, 44, 46, "Metal" } },
	Hero_HuntingKnife = { Blade = { 160, 162, 166, "Metal" }, Guard = { 44, 44, 46, "Metal" }, Handle = { 120, 98, 70, "Wood" } },
	Snare = { Jaws = { 60, 58, 56, "CorrodedMetal" }, Teeth = { 84, 82, 80, "CorrodedMetal" }, Stake = { 70, 52, 36, "Wood" } },
	RallyBanner = { Pole = { 70, 52, 36, "Wood" }, Crossbar = { 70, 52, 36, "Wood" }, Cloth = { 120, 36, 32, "Fabric" }, Emblem = { 204, 158, 72, "Metal" }, Spike = { 60, 58, 56, "Metal" } },
	SanctuaryWard = { Plinth = { 100, 96, 88, "Cobblestone" }, Stone = { 150, 146, 136, "Limestone" } },
}
for name, styles in HERO_STANDIN_STYLES do
	STANDIN_STYLES[name] = styles
end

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
	-- Second models the heroes hold (the kite shield, the second pistol) and the arrow drawn on a bow.
	for _, weapon in Weapons do
		if typeof(weapon) == "table" then
			if weapon.OffHand then
				set[weapon.OffHand] = true
			end
			if weapon.Arrow then
				set[weapon.Arrow] = true
			end
		end
	end
	-- The heroes' kits. Until a hero's own kit is uploaded, the kit of the class it replaced still loads (only
	-- tools and tests use it: tests/check_viewarms.luau dresses arms in one); no hero wears another's kit.
	for old, heroId in Classes.Legacy do
		local hero = Classes.get(heroId)
		if hero then
			set[hero.Kit] = true
			local uploaded = AssetIds.Models and (AssetIds.Models :: any)[hero.Kit]
			if not (typeof(uploaded) == "number" and uploaded > 0) then
				set["Kit_" .. old] = true
			end
		end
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
	if style == nil and STANDIN_STYLES[modelName] then
		style = STANDIN_STYLES[modelName][partKey]
	end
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
local MOVING = { Magazine = true, Slide = true, Bolt = true, Pump = true, Cover = true, String = true, Hammer = true }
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
	-- Keep the grip frame as the pivot. Setting PrimaryPart moves the pivot onto the main part and Roblox
	-- keeps only its position, so every weapon used to mount turned by the importer's rotation of its
	-- main part (a quarter turn about X and a half turn about Y: blades out sideways, barrels at the floor).
	local pivot = model:GetPivot()
	model.PrimaryPart = main
	main.PivotOffset = main.CFrame:ToObjectSpace(pivot)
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

-- A box between two points of the weapon frame (s, f, u), `thickness` across.
local function gseg(model: Model, name: string, a: Vector3, b: Vector3, thickness: number): Part
	local pa = Vector3.new(a.X, -a.Y, -a.Z)
	local pb = Vector3.new(b.X, -b.Y, -b.Z)
	local direction = pb - pa
	local up = if math.abs(direction.Unit.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	return piece(model, name, Vector3.new(thickness, thickness, direction.Magnitude), CFrame.lookAt((pa + pb) / 2, pb, up))
end

-- The heroes' weapons (docs/FANTASY.md) with the markers and moving parts of the Blender models
-- (blender/scripts/heroes_fantasy.py): Grip at the origin of the hand that holds them, forward f, up u.
local HERO_WEAPONS: { [string]: (Model) -> () } = {
	-- Two-handed: Grip is the upper (right) hand under the guard, Support the lower hand on the long grip.
	["Hero_BusterSword"] = function(m)
		local handle = gbox(m, "Handle", 0, -0.35, 0, 0.16, 1.1, 0.19)
		gbox(m, "Pommel", 0, -0.95, 0, 0.26, 0.2, 0.26)
		gbox(m, "Guard", 0, 0.32, 0, 0.2, 0.2, 1.3)
		gbox(m, "Blade", 0, 2.95, -0.02, 0.12, 5.1, 0.95)
		gpoint(handle, "Support", 0, -0.62, 0)
	end,
	["Hero_ArmingSword"] = function(m)
		gbox(m, "Handle", 0, -0.08, 0, 0.12, 0.6, 0.14)
		gbox(m, "Pommel", 0, -0.44, 0, 0.17, 0.14, 0.17)
		gbox(m, "Guard", 0, 0.27, 0, 0.12, 0.1, 0.78)
		gbox(m, "Blade", 0, 1.75, 0, 0.06, 2.85, 0.22)
	end,
	-- On the left forearm: Grip at the handle, f along the forearm, u to the shield's top; the face looks
	-- towards -s, out from the arm.
	["Hero_KiteShield"] = function(m)
		gbox(m, "Face", -0.62, -0.42, -0.05, 0.09, 2.0, 2.3)
		gbox(m, "Face", -0.62, -0.42, -1.45, 0.09, 1.35, 0.55)
		gbox(m, "Face", -0.62, -0.42, -1.95, 0.09, 0.6, 0.45)
		gbox(m, "Rim", -0.63, -0.42, 1.12, 0.12, 1.4, 0.1)
		gbox(m, "Emblem", -0.68, -0.42, 0.05, 0.03, 0.55, 0.55)
		gbox(m, "Straps", -0.45, -0.5, 0, 0.12, 0.95, 0.14)
		gbox(m, "Straps", -0.3, 0, 0, 0.08, 0.12, 0.34)
	end,
	-- Held in the left hand: Grip in the middle of the handle, f the arrow's way, u the upper limb. The
	-- String (straight at brace) is the moving part the view model hides while drawing.
	["Hero_Longbow"] = function(m)
		local riser = gbox(m, "Riser", 0, 0, 0, 0.16, 0.2, 1.4)
		gbox(m, "Handle", 0, 0, -0.05, 0.2, 0.24, 0.55)
		for _, sign in { 1, -1 } do
			gseg(m, "Limbs", Vector3.new(0, 0, 0.62 * sign), Vector3.new(0, -0.12, 1.4 * sign), 0.11)
			gseg(m, "Limbs", Vector3.new(0, -0.12, 1.4 * sign), Vector3.new(0, -0.42, 2.16 * sign), 0.09)
			gseg(m, "Nocks", Vector3.new(0, -0.42, 2.16 * sign), Vector3.new(0, -0.45, 2.32 * sign), 0.07)
		end
		gbox(m, "String", 0, -0.5, 0, 0.03, 0.03, 4.5)
		gpoint(riser, "Muzzle", 0, 0.1, 0.33)
		gpoint(riser, "Sight", 0, -2.1, 0.33)
		gpoint(riser, "Support", 0, -0.5, 0.33)
	end,
	-- One arrow, 2.4 long: Grip at the nock, Muzzle at the head's tip.
	["Hero_Arrow"] = function(m)
		local shaft = gbox(m, "Shaft", 0, 1.15, 0, 0.05, 2.3, 0.05)
		gbox(m, "Head", 0, 2.3, 0, 0.03, 0.22, 0.13)
		gbox(m, "Fletching", 0, 0.28, 0, 0.02, 0.42, 0.16)
		gbox(m, "Nock", 0, 0.02, 0, 0.06, 0.06, 0.06)
		gpoint(shaft, "Muzzle", 0, 2.4, 0)
	end,
	-- 5.7 long: the right hand at Grip, the left above it at Support, the crystal (Glow) at the head.
	["Hero_RuneStaff"] = function(m)
		local shaft = gbox(m, "Shaft", 0, 0.68, 0, 0.16, 5.25, 0.16)
		gbox(m, "Handle", 0, 0, 0, 0.19, 0.72, 0.19)
		gbox(m, "Handle", 0, 1.0, 0, 0.19, 0.44, 0.19)
		gbox(m, "Bands", 0, 3.05, 0, 0.26, 0.2, 0.26)
		for _, sign in { 1, -1 } do
			gseg(m, "Prongs", Vector3.new(0.1 * sign, 3.12, 0), Vector3.new(0.24 * sign, 3.55, 0), 0.06)
			gseg(m, "Prongs", Vector3.new(0.24 * sign, 3.55, 0), Vector3.new(0.08 * sign, 3.95, 0), 0.05)
		end
		gbox(m, "Glow", 0, 3.62, 0, 0.22, 0.62, 0.22)
		gpoint(shaft, "Muzzle", 0, 3.62, 0)
		gpoint(shaft, "Support", 0, 1.0, 0)
	end,
	["Hero_Mace"] = function(m)
		gbox(m, "Shaft", 0, 0.56, 0, 0.13, 2.1, 0.13)
		gbox(m, "Handle", 0, -0.07, 0, 0.17, 0.74, 0.17)
		gbox(m, "Head", 0, 1.95, 0, 0.52, 0.7, 0.52)
		gbox(m, "Fittings", 0, 2.34, 0, 0.2, 0.1, 0.2)
	end,
	-- Cocked and loaded: the String drawn back, the Bolt in the groove.
	["Hero_HandCrossbow"] = function(m)
		local stock = gbox(m, "Stock", 0, 0.44, 0.32, 0.15, 1.48, 0.2)
		gbox(m, "Stock", 0, -0.02, -0.04, 0.13, 0.26, 0.52)
		gbox(m, "Prod", 0, 1.04, 0.38, 1.5, 0.08, 0.08)
		gbox(m, "String", 0, 0.55, 0.43, 1.05, 0.03, 0.03)
		gbox(m, "Bolt", 0, 0.78, 0.46, 0.04, 1.1, 0.04)
		gbox(m, "Fittings", 0, 1.1, 0.3, 0.18, 0.12, 0.22)
		gbox(m, "Sights", 0, -0.02, 0.55, 0.06, 0.04, 0.07)
		gpoint(stock, "Muzzle", 0, 1.33, 0.45)
		gpoint(stock, "Sight", 0, -0.02, 0.585)
		gpoint(stock, "Support", 0, 0.66, 0.1)
	end,
	-- The Hammer (cock) is the moving part; Eject is the priming pan's flash.
	["Hero_Flintlock"] = function(m)
		local barrel = gbox(m, "Barrel", 0, 0.76, 0.34, 0.1, 1.08, 0.1)
		gbox(m, "Stock", 0, 0.42, 0.22, 0.13, 1.0, 0.15)
		gbox(m, "Stock", 0, -0.12, -0.12, 0.12, 0.22, 0.52)
		gbox(m, "Lock", 0.08, 0.3, 0.3, 0.03, 0.36, 0.1)
		gbox(m, "Hammer", 0.1, 0.13, 0.44, 0.04, 0.1, 0.16)
		gbox(m, "Furniture", 0, -0.22, -0.4, 0.14, 0.12, 0.08)
		gbox(m, "Sights", 0, 0.06, 0.42, 0.04, 0.04, 0.04)
		gpoint(barrel, "Muzzle", 0, 1.3, 0.34)
		gpoint(barrel, "Sight", 0, 0.06, 0.44)
		gpoint(barrel, "Support", -0.13, -0.02, -0.06)
		gpoint(barrel, "Eject", 0.1, 0.33, 0.37)
	end,
	["Hero_HuntingKnife"] = function(m)
		gbox(m, "Handle", 0, 0, 0, 0.1, 0.4, 0.13)
		gbox(m, "Guard", 0, 0.22, 0, 0.08, 0.04, 0.25)
		gbox(m, "Blade", 0, 0.6, 0.02, 0.03, 0.72, 0.14)
	end,
}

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
		-- The fantasy props (docs/FANTASY.md), stand-ins for the Blender models of the same names.
		-- A wardfire: a rune-cut standing stone with an open iron brazier on top. The runes and the coals are
		-- the Glow parts BeaconService kindles. The brazier is a ring of bars round the coals, so nothing
		-- solid sits right under the beacon's light (at 10.5) to shadow it.
		Wardfire = function(m)
			box(m, "Plinth", Vector3.new(3.6, 0.8, 3.6), Vector3.new(0, 0.4, 0))
			piece(m, "Stone", Vector3.new(1.9, 5.4, 1.5), CFrame.new(0, 3.5, 0) * CFrame.Angles(0, math.rad(4), 0))
			piece(m, "StoneTop", Vector3.new(1.6, 2.6, 1.3), CFrame.new(0.04, 7.5, 0) * CFrame.Angles(0, math.rad(-3), math.rad(2)))
			box(m, "RuneGlow", Vector3.new(0.3, 4.2, 0.06), Vector3.new(0, 4.3, -0.79))
			box(m, "RuneGlowMark", Vector3.new(1, 0.16, 0.06), Vector3.new(0, 5.4, -0.79))
			box(m, "RuneGlowBack", Vector3.new(0.3, 3.4, 0.06), Vector3.new(0, 4.1, 0.79))
			box(m, "BrazierStem", Vector3.new(0.4, 1.3, 0.4), Vector3.new(0, 9.45, 0))
			for _, s in { -1, 1 } do
				box(m, "Brazier", Vector3.new(2.2, 0.25, 0.25), Vector3.new(0, 10.15, s * 1))
				box(m, "Brazier", Vector3.new(0.25, 0.25, 2.2), Vector3.new(s * 1, 10.15, 0))
			end
			box(m, "FireGlow", Vector3.new(1.7, 0.5, 1.7), Vector3.new(0, 10.35, 0))
		end,
		-- A wayfarer's cache: an iron-bound chest, lid open, under a lantern on a post.
		WayfarerCache = function(m)
			box(m, "Chest", Vector3.new(3.6, 1.6, 2.4), Vector3.new(0, 0.8, 0))
			for _, x in { -1.2, 1.2 } do
				box(m, "ChestBand", Vector3.new(0.25, 1.7, 2.5), Vector3.new(x, 0.85, 0))
			end
			local lid = box(m, "Lid", Vector3.new(3.6, 0.22, 2.4), Vector3.new(0, 2.1, 1.3))
			lid.CFrame = CFrame.new(0, 2.1, 1.3) * CFrame.Angles(math.rad(70), 0, 0)
			box(m, "Goods", Vector3.new(3, 0.4, 1.8), Vector3.new(0, 1.65, 0))
			box(m, "LanternPost", Vector3.new(0.35, 4.2, 0.35), Vector3.new(1.95, 2.1, 1))
			box(m, "LanternArm", Vector3.new(0.2, 0.2, 1), Vector3.new(1.95, 4.05, 0.55))
			box(m, "LanternCap", Vector3.new(0.6, 0.22, 0.6), Vector3.new(1.95, 3.85, 0.1))
			box(m, "LanternGlow", Vector3.new(0.45, 0.6, 0.45), Vector3.new(1.95, 3.45, 0.1))
		end,
		-- A speaking stone: a squat rune stone on a base, its face and a crystal on top glowing.
		SpeakingStone = function(m)
			box(m, "Base", Vector3.new(1.8, 0.4, 1.4), Vector3.new(0, 0.2, 0))
			piece(m, "Stone", Vector3.new(1.2, 2, 0.8), CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0, math.rad(3)))
			box(m, "RuneGlow", Vector3.new(0.7, 0.9, 0.05), Vector3.new(0, 1.5, -0.42))
			piece(m, "CrystalGlow", Vector3.new(0.32, 0.5, 0.32), CFrame.new(0, 2.6, 0) * CFrame.Angles(0, math.rad(45), 0))
		end,
		-- An airship: a canvas envelope over a wooden gondola, a burner between them, fins at the tail.
		-- The pivot is the gondola's keel; the bow points along -Z.
		Airship = function(m)
			piece(m, "Envelope", Vector3.new(20, 9, 9), CFrame.new(0, 11, 0) * CFrame.Angles(0, math.rad(90), 0), Enum.PartType.Cylinder)
			for _, z in { -10, 10 } do
				piece(m, "EnvelopeCap", Vector3.new(9, 9, 9), CFrame.new(0, 11, z), Enum.PartType.Ball)
			end
			box(m, "Gondola", Vector3.new(3.6, 2.4, 12), Vector3.new(0, 1.2, 0))
			box(m, "GondolaRail", Vector3.new(3.8, 0.3, 12.2), Vector3.new(0, 2.55, 0))
			for _, x in { -1.7, 1.7 } do
				for _, z in { -5, 5 } do
					local from, to = Vector3.new(x, 2.6, z), Vector3.new(x * 1.6, 7, z * 1.3)
					piece(m, "Rope", Vector3.new(0.12, 0.12, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to))
				end
			end
			box(m, "Fin", Vector3.new(0.3, 5, 4), Vector3.new(0, 14.5, 13))
			box(m, "Fin", Vector3.new(8, 0.3, 3.5), Vector3.new(0, 11, 13.5))
			box(m, "Propeller", Vector3.new(0.2, 3.2, 0.5), Vector3.new(0, 1.6, 6.3))
			box(m, "BurnerGlow", Vector3.new(0.8, 0.8, 0.8), Vector3.new(0, 4.6, 0))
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
		-- The fantasy throwables, centred like the grenades. A round glass flask of alchemist's fire, corked, with
		-- a fuse.
		Throw_FireFlask = function(m)
			piece(m, "Flask", Vector3.new(0.29, 0.29, 0.29), CFrame.new(0, -0.08, 0), Enum.PartType.Ball)
			piece(m, "Glow", Vector3.new(0.22, 0.22, 0.22), CFrame.new(0, -0.1, 0), Enum.PartType.Ball)
			box(m, "Stopper", Vector3.new(0.09, 0.1, 0.09), Vector3.new(0, 0.12, 0))
			box(m, "Fuse", Vector3.new(0.02, 0.06, 0.02), Vector3.new(0.01, 0.2, 0))
		end,
		-- A small banded powder keg lying along Z, the fuse out of its front (-Z) head.
		Throw_BlastPowder = function(m)
			piece(m, "Keg", Vector3.new(0.57, 0.29, 0.29), CFrame.new(0, 0, 0.06) * CFrame.Angles(0, math.pi / 2, 0), Enum.PartType.Cylinder)
			for _, z in { 0.28, -0.16 } do
				piece(m, "Hoops", Vector3.new(0.08, 0.31, 0.31), CFrame.new(0, 0, z) * CFrame.Angles(0, math.pi / 2, 0), Enum.PartType.Cylinder)
			end
			box(m, "Bung", Vector3.new(0.06, 0.06, 0.04), Vector3.new(0, 0, -0.23))
			box(m, "Fuse", Vector3.new(0.02, 0.02, 0.1), Vector3.new(0, 0.01, -0.29))
		end,
		-- A linen pouch of flash powder tied at the neck, a wax seal on its front.
		Throw_FlashPowder = function(m)
			piece(m, "Pouch", Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, -0.1, 0), Enum.PartType.Ball)
			box(m, "Pouch", Vector3.new(0.1, 0.12, 0.1), Vector3.new(0, 0.11, 0))
			box(m, "Cord", Vector3.new(0.12, 0.03, 0.12), Vector3.new(0, 0.09, 0))
			piece(m, "Seal", Vector3.new(0.014, 0.07, 0.07), CFrame.new(0.04, -0.1, 0.15) * CFrame.Angles(0, math.pi / 2, 0), Enum.PartType.Cylinder)
			box(m, "Fuse", Vector3.new(0.02, 0.07, 0.02), Vector3.new(0.01, 0.2, 0))
		end,
		-- A tall green-glass flask of lamp oil, corked, a rag knotted round its neck.
		Throw_OilFlask = function(m)
			piece(m, "Bottle", Vector3.new(0.5, 0.27, 0.27), CFrame.new(0, -0.15, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
			piece(m, "Bottle", Vector3.new(0.26, 0.08, 0.08), CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
			piece(m, "Oil", Vector3.new(0.32, 0.23, 0.23), CFrame.new(0, -0.22, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
			box(m, "Stopper", Vector3.new(0.07, 0.1, 0.07), Vector3.new(0, 0.34, 0))
			box(m, "Rag", Vector3.new(0.13, 0.09, 0.13), Vector3.new(0, 0.17, 0))
		end,
	}
end
local PROPS = propBuilders()

-- The heroes' skill props, part-built (pivot at the bottom centre; thrown ones at their centre).
local function heroPropBuilders(): { [string]: (Model) -> () }
	local function box(m: Model, name: string, size: Vector3, pos: Vector3): Part
		return piece(m, name, size, CFrame.new(pos))
	end
	return {
		-- The Ranger's snare: iron jaws open on the ground round a stake.
		Snare = function(m)
			box(m, "Jaws", Vector3.new(1.4, 0.12, 1.4), Vector3.new(0, 0.06, 0))
			for _, z in { -0.55, 0.55 } do
				box(m, "Teeth", Vector3.new(1.2, 0.28, 0.08), Vector3.new(0, 0.26, z))
			end
			box(m, "Stake", Vector3.new(0.12, 0.45, 0.12), Vector3.new(0, 0.22, 0))
		end,
		-- The Knight's rally banner: a pole driven into the ground, a red banner on a crossbar, a gold star.
		RallyBanner = function(m)
			box(m, "Spike", Vector3.new(0.3, 0.6, 0.3), Vector3.new(0, 0.3, 0))
			box(m, "Pole", Vector3.new(0.22, 6.6, 0.22), Vector3.new(0, 3.6, 0))
			box(m, "Crossbar", Vector3.new(2.3, 0.16, 0.16), Vector3.new(0, 6.5, -0.12))
			box(m, "Cloth", Vector3.new(2.1, 3.1, 0.08), Vector3.new(0, 4.9, -0.18))
			box(m, "Emblem", Vector3.new(0.8, 0.8, 0.05), Vector3.new(0, 5.2, -0.24))
			piece(m, "Glow", Vector3.new(0.34, 0.34, 0.34), CFrame.new(0, 7.05, 0), Enum.PartType.Ball)
		end,
		-- The Cleric's sanctuary: a pale ward stone with glowing runes and a crystal.
		SanctuaryWard = function(m)
			box(m, "Plinth", Vector3.new(2.2, 0.4, 2.2), Vector3.new(0, 0.2, 0))
			piece(m, "Stone", Vector3.new(1.0, 2.9, 0.8), CFrame.new(0, 1.85, 0) * CFrame.Angles(0, math.rad(8), 0))
			box(m, "RuneGlow", Vector3.new(0.4, 1.7, 0.05), Vector3.new(0, 1.9, -0.43))
			piece(m, "CrystalGlow", Vector3.new(0.4, 0.7, 0.4), CFrame.new(0, 3.65, 0) * CFrame.Angles(0, math.rad(45), 0))
		end,
		-- A mote of mending light (thrown).
		MendingLight = function(m)
			piece(m, "Glow", Vector3.new(0.7, 0.7, 0.7), CFrame.identity, Enum.PartType.Ball)
		end,
		-- A fireball (thrown spell).
		Fireball = function(m)
			piece(m, "Glow", Vector3.new(1.1, 1.1, 1.1), CFrame.identity, Enum.PartType.Ball)
		end,
	}
end
for name, build in heroPropBuilders() do
	PROPS[name] = build
end

local function buildFallback(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	if GUNS[name] then
		buildGun(model, GUNS[name])
	elseif HERO_WEAPONS[name] then
		HERO_WEAPONS[name](model)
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

-- Mounts what a weapon (a Config.Weapons entry) puts in the hands: its model in its hand (the bow in the
-- left), and its OffHand model in the left hand (the kite shield, the second pistol, marked OffHand).
function AssetLoader.mountWeaponSet(character: Model, weapon: any): Model?
	local main = AssetLoader.mountWeapon(character, weapon.Model, weapon.Hand or "RightHand")
	if weapon.OffHand then
		local off = AssetLoader.mountWeapon(character, weapon.OffHand, "LeftHand")
		if off then
			off:SetAttribute("OffHand", true)
		end
	end
	return main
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
