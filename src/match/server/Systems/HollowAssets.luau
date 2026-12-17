-- Loads the uploaded Blender models of the Hollow that AssetLoader doesn't list (its list predates them):
-- the gear sets Inf_Shambler and Inf_Runner and the dragon Boss_Dragon. Each is loaded the way AssetLoader
-- loads a character piece (InsertService, framed by its Grip/Fwd/Up markers: feet at the origin, facing
-- -Z; coloured from Generated/ModelStyles) and kept in ReplicatedStorage.Assets under its name, so
-- AssetLoader.has / mountKit / clone find it like any other set. A model AssetLoader already has (or
-- one that isn't uploaded yet: no id in Generated/AssetIds) is left alone, and the game keeps its
-- stand-ins. The dragon's J_<Segment> markers become an Attachment named "Joint" on each segment.
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local function optionalRequire(instance: Instance?): any
	if not instance then
		return nil
	end
	local ok, result = pcall(require, instance)
	return if ok then result else nil
end

local AssetIds = optionalRequire(Shared:FindFirstChild("Generated") and Shared.Generated:FindFirstChild("AssetIds")) or {}
local ModelStyles = optionalRequire(Shared:FindFirstChild("Generated") and Shared.Generated:FindFirstChild("ModelStyles")) or {}
local AssetLoader = optionalRequire(script.Parent:FindFirstChild("AssetLoader"))

local HollowAssets = {}

-- The newer sets, in the order they are loaded.
HollowAssets.Names = { "Inf_Shambler", "Inf_Runner", "Boss_Dragon" }

local MATERIALS: { [string]: Enum.Material } = {}
for _, item in Enum.Material:GetEnumItems() do
	MATERIALS[item.Name] = item
end

local loading: { [string]: boolean } = {}
local failed: { [string]: boolean } = {}

local function folder(): Folder
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		assets = Instance.new("Folder")
		assets.Name = "Assets"
		assets.Parent = ReplicatedStorage
	end
	return assets :: Folder
end

local function baseName(name: string): string
	return (string.gsub(name, "[%.]%d+$", ""))
end

local function markerKey(name: string): string
	local key = baseName(name)
	return string.match(key, "__(.+)$") or key
end

-- Colour and material from ModelStyles (by part name); organic leather when it has none.
local function style(part: BasePart, modelName: string)
	local styles = (ModelStyles :: any)[modelName]
	local key = baseName(part.Name)
	local entry = styles and (styles[key] or styles[part.Name])
	if typeof(entry) == "table" and typeof(entry[1]) == "number" then
		part.Color = Color3.fromRGB(entry[1], entry[2], entry[3])
		part.Material = MATERIALS[entry[4] or "Leather"] or Enum.Material.Leather
	else
		part.Color = Color3.fromRGB(92, 84, 80)
		part.Material = Enum.Material.Leather
	end
	if string.find(string.lower(key), "glow", 1, true) then
		part.Material = Enum.Material.Neon
		part.CastShadow = false
	end
	if part.Material == Enum.Material.Glass then
		part.Transparency = 0.45
	end
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
end

-- Feet at the origin facing -Z, one stud per unit (from the Grip, Fwd and Up marker cubes).
local function frame(model: Model): boolean
	local markers: { [string]: BasePart } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			local key = markerKey(inst.Name)
			if key == "Grip" or key == "Fwd" or key == "Up" then
				markers[key] = inst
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
	upVector -= forward * upVector:Dot(forward)
	if upVector.Magnitude < 1e-3 then
		return false
	end
	upVector = upVector.Unit
	grip:Destroy()
	fwd:Destroy()
	up:Destroy()
	model.WorldPivot = CFrame.fromMatrix(origin, forward:Cross(upVector), upVector, -forward)
	if math.abs(length - 1) > 0.02 then
		model:ScaleTo(model:GetScale() / length)
	end
	model:PivotTo(CFrame.identity)
	return true
end

-- J_<Segment> marker cubes -> an Attachment "Joint" on the part named <Segment>.
local function joints(model: Model)
	local parts: { [string]: BasePart } = {}
	local markers: { BasePart } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			local key = markerKey(inst.Name)
			if string.sub(key, 1, 2) == "J_" then
				table.insert(markers, inst)
			else
				parts[key] = inst
			end
		end
	end
	for _, marker in markers do
		local owner = parts[string.sub(markerKey(marker.Name), 3)]
		if owner then
			local attachment = Instance.new("Attachment")
			attachment.Name = "Joint"
			attachment.Parent = owner
			attachment.WorldCFrame = CFrame.new(marker.Position)
		end
		marker:Destroy()
	end
end

local function load(name: string, id: number): Model?
	local ok, result = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not ok or not result then
		warn(string.format("[HollowAssets] Could not load %s (asset %d): %s", name, id, tostring(result)))
		return nil
	end
	local model = Instance.new("Model")
	for _, child in (result :: Instance):GetChildren() do
		child.Parent = model
	end
	result:Destroy()
	if #model:GetDescendants() == 0 or not frame(model) then
		warn(string.format("[HollowAssets] %s has no Grip/Fwd/Up markers; keeping the stand-in", name))
		model:Destroy()
		return nil
	end
	joints(model)
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.Anchored = false
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Massless = true
			inst.CastShadow = true
			-- Uploaded parts keep their names (the joint and segment code reads them).
			inst.Name = markerKey(inst.Name)
			style(inst, name)
		elseif inst:IsA("Script") or inst:IsA("LocalScript") then
			inst:Destroy()
		end
	end
	return model
end

-- Whether the set is ready (from AssetLoader or loaded here).
function HollowAssets.has(name: string): boolean
	return folder():FindFirstChild(name) ~= nil
end

-- Loads one set if it is uploaded and nobody has it yet. Yields; returns whether it is there now.
function HollowAssets.ensure(name: string): boolean
	if HollowAssets.has(name) then
		return true
	end
	local id = (AssetIds.Models or {})[name]
	if typeof(id) ~= "number" or id <= 0 or failed[name] then
		return false
	end
	if loading[name] then
		local deadline = os.clock() + 30
		while loading[name] and os.clock() < deadline do
			task.wait(0.1)
		end
		return HollowAssets.has(name)
	end
	loading[name] = true
	local model = load(name, id)
	loading[name] = false
	if not model then
		failed[name] = true
		return false
	end
	if HollowAssets.has(name) then
		model:Destroy() -- AssetLoader got there first
		return true
	end
	model.Name = name
	model:SetAttribute("Source", "uploaded")
	model.Parent = folder()
	return true
end

-- Loads every newer set in the background, after AssetLoader's own uploads (so a set it does list is
-- never loaded twice).
function HollowAssets.ensureAll()
	task.spawn(function()
		if AssetLoader and AssetLoader.waitForUploads then
			pcall(AssetLoader.waitForUploads, 40)
		end
		for _, name in HollowAssets.Names do
			task.spawn(HollowAssets.ensure, name)
		end
	end)
end

-- A fresh copy of the uploaded dragon (framed, coloured, joints marked), or nil (then the stand-in).
function HollowAssets.dragon(): Model?
	local template = folder():FindFirstChild("Boss_Dragon")
	if template and template:IsA("Model") then
		return template:Clone()
	end
	return nil
end

return HollowAssets
