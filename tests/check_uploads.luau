-- Real-server check that the uploaded fantasy assets load in the match place, not their part-built
-- stand-ins: hero weapons (with their markers and moving parts), hero kits, the world props, the thrown items, the Hollow's
-- newer sets and the dragon (HollowAssets), and every hero animation (a keyframe sequence per id).
-- Run after tools/upload_assets.py and a saved place version:
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id 72664042853100 --timeout 300 tests/check_uploads.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")

local AssetLoader = require(ServerScriptService.Server.Systems.AssetLoader) :: any
local HollowAssets = require(ServerScriptService.Server.Systems.HollowAssets) :: any
local AssetIds = require(ReplicatedStorage.Shared.Generated.AssetIds) :: any

local report: { [string]: any } = {}
local failures: { string } = {}

AssetLoader.init()
AssetLoader.waitForUploads(200)

local models = {}
for _, name in {
	"Hero_BusterSword", "Hero_Longbow", "Hero_Arrow", "Hero_RuneStaff", "Hero_ArmingSword", "Hero_KiteShield", "Hero_Mace",
	"Hero_HandCrossbow", "Hero_Flintlock", "Hero_HuntingKnife", "Kit_Breaker", "Kit_Ranger", "Kit_Knight", "Kit_Arcanist",
	"Kit_Cleric", "Kit_Gunslinger", "Wardfire", "WayfarerCache", "SpeakingStone", "Airship", "Throw_FireFlask",
	"Throw_BlastPowder", "Throw_FlashPowder", "Throw_OilFlask",
} do
	local source = AssetLoader.source(name)
	local line = tostring(source)
	if AssetLoader.has(name) and not string.find(name, "^Kit_") then
		local model = AssetLoader.clone(name)
		local size = model:GetExtentsSize()
		local markers, moving = {}, {}
		for _, d in model:GetDescendants() do
			if d:IsA("Attachment") then
				table.insert(markers, d.Name)
			elseif d:IsA("Motor6D") then
				table.insert(moving, d.Name)
			end
		end
		table.sort(markers)
		table.sort(moving)
		line ..= string.format(" size %.1f x %.1f x %.1f; markers %s; moving %s", size.X, size.Y, size.Z, table.concat(markers, ","), table.concat(moving, ","))
		model:Destroy()
	end
	models[name] = line
	if source ~= "uploaded" then
		table.insert(failures, name .. " is " .. tostring(source))
	end
end
report.models = models

-- The Hollow sets and the dragon go through HollowAssets.
local hollow = {}
for _, name in { "Inf_Shambler", "Inf_Runner", "Boss_Dragon" } do
	local ok = HollowAssets.ensure(name)
	hollow[name] = ok
	if not ok then
		table.insert(failures, name .. " did not load")
	end
end
local dragon = HollowAssets.dragon()
hollow.dragonParts = if dragon then #dragon:GetDescendants() else 0
if dragon then
	dragon:Destroy()
end
report.hollow = hollow

-- Hero animations: each uploaded id must give a keyframe sequence.
local anims = {}
local ids = AssetIds.Animations or {}
for _, name in {
	"Greatsword_Hold", "Greatsword_Swing1", "Greatsword_Swing2", "Greatsword_Heavy", "Bow_Hold", "Bow_Draw", "Bow_Release",
	"Staff_Hold", "Staff_Cast", "Staff_Heavy", "SwordShield_Hold", "Sword_Swing1", "Sword_Swing2", "Shield_Block", "Shield_Bash",
	"Crossbow_Hold", "Crossbow_Fire", "Crossbow_Reload", "Flintlock_Hold", "Flintlock_Fire", "Flintlock_Reload", "Spell_Throw",
	"Banner_Plant", "Earth_Slam",
} do
	local id = ids[name]
	if typeof(id) ~= "number" then
		anims[name] = "no id"
		table.insert(failures, name .. " has no id")
		continue
	end
	local ok, sequence = pcall(function()
		return KeyframeSequenceProvider:GetKeyframeSequenceAsync("rbxassetid://" .. id)
	end)
	if ok and sequence then
		local keyframes = sequence:GetKeyframes()
		anims[name] = string.format("%d keyframes, %.2f s", #keyframes, if #keyframes > 0 then keyframes[#keyframes].Time else 0)
	else
		anims[name] = "failed: " .. tostring(sequence)
		table.insert(failures, name .. " did not load")
	end
end
report.animations = anims
report.failures = failures
report.passed = #failures == 0
return report
