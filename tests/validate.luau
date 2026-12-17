-- Consistency checks that need no Roblox engine. Run from the repository root:
--   lune run tests/validate.luau
--
-- * every animation the configs name exists in Generated/AnimationData
-- * every weapon the configs name has an FBX export and a stand-in in AssetLoader
-- * waves only use zombie types that exist
-- * the built place (if present) contains the scripts and remotes the game expects
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local failures = 0
local function check(condition: boolean, message: string)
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
}

local function loadModule(path: string): any
	local source = fs.readFile(path)
	local chunk = luau.load(source, { debugName = path, environment = environment })
	return chunk()
end

local Heroes = loadModule("src/shared/Config/Heroes.luau")
local Zombies = loadModule("src/shared/Config/Zombies.luau")
local Waves = loadModule("src/shared/Config/Waves.luau")
local Defenders = loadModule("src/shared/Config/Defenders.luau")
local Cards = loadModule("src/shared/Config/Cards.luau")
local AnimationData = if fs.isFile("src/shared/Generated/AnimationData.luau") then loadModule("src/shared/Generated/AnimationData.luau") else {}

-- Animations named in the configs.
local wanted: { [string]: string } = {}
for _, heroName in Heroes.Order do
	local hero = Heroes[heroName]
	wanted[hero.HoldAnim] = heroName .. ".HoldAnim"
	for _, step in hero.Primary.Combo or {} do
		wanted[step.Anim] = heroName .. " combo"
	end
	for _, anim in hero.Primary.FireAnims or {} do
		wanted[anim] = heroName .. " fire"
	end
	for _, field in { "ReloadAnim", "AdsAnim", "SprintAnim" } do
		if hero.Primary[field] then
			wanted[hero.Primary[field]] = heroName .. " " .. field
		end
	end
	if hero.Heavy then
		wanted[hero.Heavy.Anim] = heroName .. " heavy"
	end
	for slot, ability in hero.Abilities do
		if ability.Anim then
			wanted[ability.Anim] = heroName .. " " .. slot
		end
	end
end
for _, name in Heroes.SharedAnims do
	wanted[name] = "shared"
end
for _, typeName in Defenders.Order do
	local cfg = Defenders[typeName]
	if cfg.HoldAnim then
		wanted[cfg.HoldAnim] = typeName
	end
	if cfg.AttackAnim then
		wanted[cfg.AttackAnim] = typeName
	end
end
for typeName, cfg in Zombies do
	if cfg.Slam then
		wanted[cfg.Slam.Anim] = typeName
	end
end
for _, name in { "Zombie_Walk", "Zombie_Idle", "Zombie_Attack", "Zombie_Spit" } do
	wanted[name] = "ZombieService"
end
for name, source in wanted do
	check(AnimationData[name] ~= nil, string.format("animation %s (used by %s) is missing from AnimationData", name, source))
end
for name, data in AnimationData do
	check(type(data.Length) == "number" and data.Length > 0, name .. " has no length")
	check(#data.Keyframes >= 2, name .. " has fewer than 2 keyframes")
	for _, keyframe in data.Keyframes do
		for joint, pose in keyframe.Poses do
			check(#pose == 7, string.format("%s pose %s at %s is not 7 numbers", name, joint, tostring(keyframe.Time)))
		end
	end
end

-- Weapons named in the configs.
local loader = fs.readFile("src/match/server/Systems/AssetLoader.luau")
local function checkWeapon(model: string, user: string)
	check(fs.isFile("assets/models/" .. model .. ".fbx"), string.format("%s (used by %s) has no assets/models/%s.fbx", model, user, model))
	check(string.find(loader, "\t" .. model .. " = function", 1, true) ~= nil, model .. " has no stand-in builder in AssetLoader")
end
for _, heroName in Heroes.Order do
	for _, weapon in Heroes[heroName].Weapons do
		checkWeapon(weapon.Model, heroName)
	end
end
for _, typeName in Defenders.Order do
	for _, weapon in Defenders[typeName].Weapons or {} do
		checkWeapon(weapon.Model, typeName)
	end
end
for _, prop in { "Grenade", "PowerCore", "Chopper" } do
	checkWeapon(prop, "game")
end

-- Waves.
for index, wave in Waves do
	if type(index) == "number" then
		for _, group in wave.Groups do
			check(Zombies[group.Type] ~= nil, string.format("wave %d uses unknown zombie %s", index, group.Type))
		end
	end
end
for _, typeName in Waves.Extraction do
	check(Zombies[typeName] ~= nil, "extraction uses unknown zombie " .. typeName)
end

-- Cards.
local instants = { Coins = true, CoreMaxHealth = true, CoreRepair = true }
for _, card in Cards.List do
	check(Cards.Rarities[card.Rarity] ~= nil, card.Id .. " has an unknown rarity")
	for _, effect in card.Effects do
		if effect.Stat then
			check(Cards.Stats[effect.Stat] ~= nil, string.format("%s changes unknown stat %s", card.Id, tostring(effect.Stat)))
		else
			check(instants[effect.Instant] == true, string.format("%s has unknown instant effect %s", card.Id, tostring(effect.Instant)))
		end
	end
	for _, heroName in card.Heroes or {} do
		check(Heroes[heroName] ~= nil, card.Id .. " names unknown hero " .. heroName)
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
	check(find({ "ReplicatedStorage", "Shared", "Generated", "AnimationData" }) ~= nil, "place has no AnimationData module")
	check(find({ "ReplicatedStorage", "Shared", "Generated", "AssetIds" }) ~= nil, "place has no AssetIds module")
	local starterPlayer = game:GetService("StarterPlayer")
	check(starterPlayer.GameSettingsAvatar == roblox.Enum.GameAvatarType.R15, "place is not set to R15 avatars")
	print("checked place " .. placePath)
end

-- Audio: the generated region table matches regions.json, and every cue in Sounds.luau
-- names a file and regions that exist.
do
	local serde = require("@lune/serde")
	local AudioRegions = loadModule("src/shared/Generated/AudioRegions.luau")
	local json = serde.decode("json", fs.readFile("assets/audio/regions.json"))
	for fileName, info in json.Files do
		local generated = AudioRegions[fileName]
		check(generated ~= nil, "AudioRegions is missing " .. fileName .. " (run tools/gen_audio_regions.py)")
		if generated then
			for region, range in info.Regions do
				local mine = generated.Regions[region]
				check(
					mine ~= nil and math.abs(mine[1] - range[1]) < 1e-6 and math.abs(mine[2] - range[2]) < 1e-6,
					"AudioRegions " .. fileName .. "." .. region .. " is out of date (run tools/gen_audio_regions.py)"
				)
			end
		end
	end
	local source = fs.readFile("src/shared/Sounds.luau")
	local cues: { [string]: boolean } = {}
	for line in string.gmatch(source, "[^\n]+") do
		local cue = string.match(line, "^\t(%w+) = {")
		if cue then
			cues[cue] = true
		end
		local file = string.match(line, 'File = "(%w+)"')
		local variants = string.match(line, "Variants = {([^}]*)}")
		if file then
			check(AudioRegions[file] ~= nil, "Sounds cue uses unknown audio file " .. file)
			for variant in string.gmatch(variants or "", '"(%w+)"') do
				check(AudioRegions[file] ~= nil and AudioRegions[file].Regions[variant] ~= nil, "Sounds cue uses unknown region " .. file .. "." .. variant)
			end
		end
	end
	for _, heroName in Heroes.Order do
		for _, field in { "SwingSound", "FireSound" } do
			local cue = Heroes[heroName].Primary[field]
			check(cue == nil or cues[cue] == true, heroName .. ".Primary." .. field .. " names an unknown sound cue " .. tostring(cue))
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
