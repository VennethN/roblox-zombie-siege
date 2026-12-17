-- Consistency checks that need no Roblox engine. Run from the repository root:
--   lune run tests/validate.luau [built place file]
--
-- * every animation the weapon and class configs name exists in Generated/AnimationData
-- * every weapon model has an FBX export (or, before the Blender work lands, a stand-in in AssetLoader)
-- * classes, items, upgrades and the run's enemy pools refer to things that exist
-- * the built place (if given) contains the scripts the game expects
-- * the audio regions table matches assets/audio/regions.json
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local failures = 0
local function check(condition: any, message: string)
	if not condition then
		failures += 1
		print("FAIL " .. message)
	end
end

local environment = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Enum = roblox.Enum,
	math = math,
	string = string,
	table = table,
	pairs = pairs,
	ipairs = ipairs,
	typeof = typeof,
	tostring = tostring,
	type = type,
	setmetatable = setmetatable,
}

local modules: { [string]: any } = {}
local function loadModule(path: string): any
	if modules[path] then
		return modules[path]
	end
	local source = fs.readFile(path)
	-- Config modules only require their siblings through script.Parent; resolve those by name.
	local env = table.clone(environment)
	local folder = string.match(path, "^(.*)/[^/]+$") or "."
	env.script = {
		Parent = setmetatable({}, {
			__index = function(_, name)
				return { __path = folder .. "/" .. name .. ".luau" }
			end,
		}),
	}
	env.require = function(target)
		return loadModule(target.__path)
	end
	local chunk = luau.load(source, { debugName = path, environment = env })
	local result = chunk()
	modules[path] = result
	return result
end

local Classes = loadModule("src/shared/Config/Classes.luau")
local Weapons = loadModule("src/shared/Config/Weapons.luau")
local Items = loadModule("src/shared/Config/Items.luau")
local Perks = loadModule("src/shared/Config/Perks.luau")
local Run = loadModule("src/shared/Config/Run.luau")
local okEnemies, Enemies = pcall(loadModule, "src/shared/Config/Enemies.luau")
local AnimationData = if fs.isFile("src/shared/Generated/AnimationData.luau") then loadModule("src/shared/Generated/AnimationData.luau") else {}
-- Hero clips play an existing clip until their own keyframes are exported (Shared/AnimFallbacks).
local Fallbacks = if fs.isFile("src/shared/AnimFallbacks.luau") then loadModule("src/shared/AnimFallbacks.luau") else {}

-- Animations the weapons and classes name (the Blender contract's new ones once exported).
local wanted: { [string]: string } = {}
for id, weapon in Weapons do
	if type(weapon) == "table" and weapon.Anims then
		for key, value in weapon.Anims do
			if type(value) == "string" then
				wanted[value] = id .. "." .. key
			elseif type(value) == "table" then
				for _, name in value do
					wanted[name] = id .. "." .. key
				end
			end
		end
	end
end
for _, classId in Classes.Order do
	for slot, ability in Classes[classId].Abilities do
		if ability.Anim then
			wanted[ability.Anim] = classId .. " " .. slot
		end
	end
end
for _, name in { "Downed", "Revive", "Zombie_Walk", "Zombie_Idle", "Crouch_Idle", "Crouch_Walk", "Use_Bandage", "Use_Syringe", "Use_Medkit" } do
	wanted[name] = "game"
end
local missingAnimations = {}
for name, source in wanted do
	local stand = Fallbacks[name]
	if AnimationData[name] == nil and (stand == nil or AnimationData[stand] == nil) then
		table.insert(missingAnimations, name .. " (" .. source .. ")")
	end
end
for name, stand in Fallbacks do
	check(AnimationData[stand] ~= nil, string.format("%s falls back to %s, which has no keyframes", name, stand))
end
table.sort(missingAnimations)
check(#missingAnimations == 0, "animations missing from AnimationData: " .. table.concat(missingAnimations, ", "))
for name, data in AnimationData do
	check(type(data.Length) == "number" and data.Length > 0, name .. " has no length")
	check(#data.Keyframes >= 2, name .. " has fewer than 2 keyframes")
end

-- Weapon models: an FBX export or at least a stand-in.
local loader = fs.readFile("src/match/server/Systems/AssetLoader.luau")
local seenModels = {}
for id, weapon in Weapons do
	if type(weapon) == "table" and weapon.Model and not seenModels[weapon.Model] then
		seenModels[weapon.Model] = true
		local exported = fs.isFile("assets/models/" .. weapon.Model .. ".fbx")
		local standIn = string.find(loader, weapon.Model .. " = {", 1, true) ~= nil or string.find(loader, '"' .. weapon.Model .. '"', 1, true) ~= nil
		check(exported or standIn, string.format("%s (%s) has neither an FBX export nor a stand-in", weapon.Model, id))
	end
end

-- Classes, items, upgrades, run pools.
for _, classId in Classes.Order do
	local class = Classes[classId]
	for _, key in { "Primary", "AltPrimary", "Signature" } do
		check(Weapons[class[key]] ~= nil, classId .. "." .. key .. " is not a weapon")
	end
	-- A sidearm and a melee weapon are optional (the Cleric's crossbow and the pistols work while downed).
	for _, key in { "Sidearm", "Melee" } do
		check(class[key] == nil or Weapons[class[key]] ~= nil, classId .. "." .. key .. " is not a weapon")
	end
	for item in class.StartItems do
		check(Items[item] ~= nil, classId .. " starts with an unknown item " .. item)
	end
	check(Perks[class.SignaturePerk] ~= nil, classId .. " has no signature upgrade")
end
for _, id in Items.ShopOrder do
	check(Items[id] ~= nil, "shop sells unknown item " .. id)
end
for _, perk in Perks.List do
	check(perk.Stars >= 0 and perk.Stars <= 4, perk.Id .. " has a bad star cost")
end
check(okEnemies, "Config.Enemies doesn't load: " .. tostring(Enemies))
if okEnemies then
	for act, pool in Run.Pools do
		for kind in pool do
			check(Enemies[kind] ~= nil, string.format("act %d uses unknown infected %s", act, kind))
		end
	end
end

-- Built place.
local placePath = process.args[1]
if placePath and fs.isFile(placePath) then
	local game = roblox.deserializePlace(fs.readFile(placePath))
	local function find(path: { string }): any
		local current = game
		for _, name in path do
			current = current and current:FindFirstChild(name)
		end
		return current
	end
	check(find({ "ServerScriptService", "Server", "Main" }) ~= nil, "place has no server Main script")
	check(find({ "StarterPlayer", "StarterPlayerScripts", "Client", "Main" }) ~= nil, "place has no client Main script")
	for _, name in { "RunDirector", "HealthService", "WeaponService", "BeaconService", "InfectedService", "BossService", "MapBuilder", "Bootstrap" } do
		check(find({ "ServerScriptService", "Server", "Systems", name }) ~= nil, "place has no " .. name)
	end
	for _, name in { "FPSCamera", "ViewModel", "WeaponController", "MovementController", "HUD", "Menus", "StoryUI" } do
		check(find({ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", name }) ~= nil, "place has no client " .. name)
	end
	check(find({ "ReplicatedStorage", "Shared", "Generated", "AnimationData" }) ~= nil, "place has no AnimationData module")
	check(find({ "StarterPlayer", "StarterCharacterScripts", "Health" }) ~= nil, "place doesn't replace the default Health script")
	local starterPlayer = game:GetService("StarterPlayer")
	check(starterPlayer.GameSettingsAvatar == roblox.Enum.GameAvatarType.R15, "place is not set to R15 avatars")
	print("checked place " .. placePath)
end

-- Audio regions table matches regions.json.
if fs.isFile("assets/audio/regions.json") then
	local serde = require("@lune/serde")
	local AudioRegions = loadModule("src/shared/Generated/AudioRegions.luau")
	local json = serde.decode("json", fs.readFile("assets/audio/regions.json"))
	for fileName, info in json.Files or {} do
		local generated = AudioRegions[fileName]
		check(generated ~= nil, "AudioRegions is missing " .. fileName .. " (run tools/gen_audio_regions.py)")
		if generated then
			for region, range in info.Regions do
				local mine = generated.Regions[region]
				check(mine ~= nil and math.abs(mine[1] - range[1]) < 1e-6 and math.abs(mine[2] - range[2]) < 1e-6, "AudioRegions " .. fileName .. "." .. region .. " is out of date")
			end
		end
	end
end

local count = 0
for _ in AnimationData do
	count += 1
end
print(string.format("%d animations, %d failures", count, failures))
if failures > 0 then
	process.exit(1)
end
