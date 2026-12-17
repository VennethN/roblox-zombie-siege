-- Smoke test for the lobby place on a real Roblox server:
--   python3 tools/run_luau.py --universe-id <u> --place-id <lobby place> --timeout 120 tests/smoke_lobby.luau
-- Luau Execution servers don't run the place's scripts, so this builds the lobby the way Main does and
-- checks the map, the squad pads and replicated squad state, the launch data, and the hero statues
-- with their weapons (a second one in the left hand for the Knight and the Gunslinger) and kits.
local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local report: { [string]: any } = {}
local failures: { string } = {}
local function check(ok: boolean, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local LobbyMap = require(Systems.LobbyMap)
local Mannequins = require(Systems.Mannequins)
local SquadService = require(Systems.SquadService)
local Places = require(ReplicatedStorage.Shared.Config.Places)

local map = LobbyMap.build()
SquadService.init(map)
report.places = { Lobby = Places.LobbyPlaceId, Match = Places.MatchPlaceId }
check(Places.MatchPlaceId ~= 0, "the lobby has no match place id")

local ok, err = pcall(Mannequins.build, map)
check(ok, "hero statues failed: " .. tostring(err))
task.wait(3)

local squads = ReplicatedStorage:FindFirstChild("Squads")
report.squads = squads and #squads:GetChildren() or 0
check(report.squads == 3, "expected 3 squads, found " .. tostring(report.squads))
if squads then
	local first = squads:GetChildren()[1]
	report.squadAttributes = first and first:GetAttributes() or {}
	local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
	local Difficulties = require(ReplicatedStorage.Shared.Config.Difficulties)
	for _, squad in squads:GetChildren() do
		check(squad:GetAttribute("Campaign") == Campaigns.Default, squad.Name .. " should start on the default campaign")
		check(squad:GetAttribute("Difficulty") == Difficulties.Default, squad.Name .. " should start on the default difficulty")
	end
end
for _, pad in map.Pads do
	check(pad.Info ~= nil and pad.Info.Text ~= "", "pad " .. pad.Name .. " has no campaign/difficulty line")
end

-- The campaign, difficulty, modifiers and classes the squad picks travel in the launch data and are
-- checked on the way in.
local MatchLaunch = require(ReplicatedStorage.Shared.MatchLaunch)
local launch = MatchLaunch.decode(MatchLaunch.encode({
	SquadId = "test",
	HostUserId = 1,
	Members = { 1 },
	Classes = { ["1"] = "Cleric" },
	FillBots = true,
	Campaign = "ColdIron",
	Difficulty = "Veteran",
	Modifiers = { "Horde" },
}))
check(launch ~= nil and launch.Campaign == "ColdIron" and launch.Difficulty == "Veteran", "launch data lost the campaign or difficulty")
check(launch ~= nil and launch.Classes["1"] == "Cleric", "launch data lost the hero choice")
-- An old lobby's class id arrives as the hero that replaced it.
local legacy = MatchLaunch.decode(MatchLaunch.encode({ SquadId = "old", HostUserId = 1, Members = { 1 }, Classes = { ["1"] = "Vanguard" } }))
check(legacy ~= nil and legacy.Classes["1"] == "Breaker", "an old class id should arrive as its hero")
check(launch ~= nil and table.find(launch.Modifiers, "Horde") ~= nil, "launch data lost the modifiers")
local forged = MatchLaunch.decode({
	Kind = MatchLaunch.KIND,
	Version = MatchLaunch.VERSION,
	Members = { 1 },
	Campaign = "../Bootstrap",
	Difficulty = "Impossible",
	Classes = { ["1"] = "Wizard" },
	Modifiers = { "GodMode" },
})
check(forged ~= nil and forged.Campaign == nil and forged.Difficulty == nil, "launch data accepted an unknown campaign or difficulty")
check(forged ~= nil and forged.Classes["1"] == nil and #forged.Modifiers == 0, "launch data accepted an unknown class or modifier")

local statues = {}
local offHands = {}
for _, inst in workspace:GetDescendants() do
	if inst:IsA("Model") and inst:GetAttribute("Weapon") then
		local holder = inst.Parent and inst.Parent.Name or "?"
		if inst:GetAttribute("OffHand") then
			offHands[holder] = inst:GetAttribute("Weapon")
		else
			statues[holder] = inst:GetAttribute("Weapon")
		end
	end
end
report.statueWeapons = statues
report.statueOffHands = offHands
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Weapons = require(ReplicatedStorage.Shared.Config.Weapons)
for _, id in Classes.Order do
	local hero = Classes.get(id) :: any
	local weapon = Weapons.get(hero.Primary) :: any
	check(statues[id] == weapon.Model, string.format("the %s statue should hold %s, holds %s", id, weapon.Model, tostring(statues[id])))
	check(offHands[id] == weapon.OffHand, string.format("the %s statue's left hand should hold %s, holds %s", id, tostring(weapon.OffHand), tostring(offHands[id])))
end

-- Kits: every hero whose kit is uploaded wears it (until then a hero wears the avatar in its colours).
local AssetLoader = require(ServerScriptService:WaitForChild("MatchModules"):WaitForChild("AssetLoader") :: ModuleScript) :: any
local kitted, uploaded = 0, 0
for _, id in Classes.Order do
	local hero = Classes.get(id) :: any
	if AssetLoader.has(hero.Kit) then
		uploaded += 1
	end
end
for _, inst in workspace:GetDescendants() do
	if inst:IsA("Model") and inst:GetAttribute("Kit") then
		kitted += 1
	end
end
report.statuesWithKit = kitted
report.heroKitsUploaded = uploaded
check(kitted == uploaded, string.format("%d hero kits are uploaded but %d statues wear one", uploaded, kitted))

local partCount = 0
for _, inst in workspace:GetDescendants() do
	if inst:IsA("BasePart") then
		partCount += 1
	end
end
report.parts = partCount

local logged = {}
for _, entry in LogService:GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning then
		table.insert(logged, string.sub(entry.message, 1, 300))
	end
end
report.logged = logged
report.failures = failures
report.passed = #failures == 0
return report
