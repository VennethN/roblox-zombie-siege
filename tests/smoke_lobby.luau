-- Smoke test for the lobby place on a real Roblox server:
--   python3 tools/run_luau.py --universe-id <u> --place-id <lobby place> --timeout 120 tests/smoke_lobby.luau
-- Luau Execution servers don't run the place's scripts, so this builds the lobby the way Main does and
-- checks the map, the squad pads and replicated squad state, the launch data, and the class statues
-- with their weapons and kits.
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
check(ok, "class statues failed: " .. tostring(err))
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
	Classes = { ["1"] = "Medic" },
	FillBots = true,
	Campaign = "ColdIron",
	Difficulty = "Veteran",
	Modifiers = { "Horde" },
}))
check(launch ~= nil and launch.Campaign == "ColdIron" and launch.Difficulty == "Veteran", "launch data lost the campaign or difficulty")
check(launch ~= nil and launch.Classes["1"] == "Medic", "launch data lost the class choice")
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
for _, inst in workspace:GetDescendants() do
	if inst:IsA("Model") and inst:GetAttribute("Weapon") then
		local holder = inst.Parent and inst.Parent.Name or "?"
		statues[holder] = (statues[holder] or 0) + 1
	end
end
report.statueWeapons = statues
local weaponCount = 0
for _, count in statues do
	weaponCount += count
end
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
check(weaponCount == #Classes.Order, string.format("class statues hold %d weapons, expected one each (%d)", weaponCount, #Classes.Order))

local kitted = 0
for _, inst in workspace:GetDescendants() do
	if inst:IsA("Model") and inst:GetAttribute("Kit") then
		kitted += 1
	end
end
report.statuesWithKit = kitted
check(kitted == #Classes.Order, "expected " .. #Classes.Order .. " class statues wearing their kit, found " .. kitted)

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
