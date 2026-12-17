-- Smoke test for the lobby place on a real Roblox server:
--   python3 tools/run_luau.py --universe-id <u> --place-id <lobby place> --timeout 120 tests/smoke_lobby.luau
-- Luau Execution servers don't run the place's scripts, so this builds the lobby the way Main does and
-- checks the map, the squad pads and replicated squad state, and the hero statues with their weapons.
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
	for _, squad in squads:GetChildren() do
		check(squad:GetAttribute("Stage") == "Random", squad.Name .. " should start on the Random stage")
		check(squad:GetAttribute("Difficulty") == "Normal", squad.Name .. " should start on Normal difficulty")
	end
end
for _, pad in map.Pads do
	check(pad.Info ~= nil and pad.Info.Text ~= "", "pad " .. pad.Name .. " has no stage/difficulty line")
end

-- The stage and difficulty the host picks travel in the launch data and are checked on the way in.
local MatchLaunch = require(ReplicatedStorage.Shared.MatchLaunch)
local launch = MatchLaunch.decode(MatchLaunch.encode({
	SquadId = "test",
	HostUserId = 1,
	Members = { 1 },
	Heroes = {},
	FillBots = true,
	Stage = "Dockyard",
	Difficulty = "Hard",
}))
check(launch ~= nil and launch.Stage == "Dockyard" and launch.Difficulty == "Hard", "launch data lost the stage or difficulty")
local forged = MatchLaunch.decode({ Kind = MatchLaunch.KIND, Version = MatchLaunch.VERSION, Members = { 1 }, Stage = "../Bootstrap", Difficulty = "Impossible" })
check(forged ~= nil and forged.Stage == nil and forged.Difficulty == nil, "launch data accepted an unknown stage or difficulty")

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
local Heroes = require(ReplicatedStorage.Shared.Config.Heroes)
local expectedWeapons = 0
for _, heroName in Heroes.Order do
	expectedWeapons += #Heroes[heroName].Weapons
end
check(weaponCount == expectedWeapons, string.format("hero statues hold %d weapons, expected %d", weaponCount, expectedWeapons))

local armored = 0
for _, inst in workspace:GetDescendants() do
	if inst:IsA("Model") and inst:GetAttribute("Armor") then
		armored += 1
	end
end
report.statuesWithArmor = armored
check(armored == #Heroes.Order, "expected " .. #Heroes.Order .. " armoured hero statues (one per class), found " .. armored)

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
