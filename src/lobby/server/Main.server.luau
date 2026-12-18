-- Lobby server: builds the safehouse, loads player progress, handles hero and weapon choice and squads,
-- and sends squads out to the match place.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared.Config.Classes)
local Remotes = require(Shared.Remotes)

local Systems = script.Parent:WaitForChild("Systems")
local LobbyMap = require(Systems.LobbyMap)
local LobbyMapClassic = require(Systems.LobbyMapClassic)
local Mannequins = require(Systems.Mannequins)
local SquadService = require(Systems.SquadService)
local MatchModules = ServerScriptService:WaitForChild("MatchModules")
local DataService = require(MatchModules:WaitForChild("DataService") :: ModuleScript)

-- Everyone gets a hero straight away, before anything that could fail. The hero travels to the match
-- with the squad; the chosen weapon is saved per hero.
local function onPlayerAdded(player: Player)
	player:SetAttribute("Class", Classes.resolve(player:GetAttribute("Class")) or Classes.Order[1])
end
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

-- A step that fails is reported (output and, through ReplicatedStorage's LobbyNotice attribute, on every
-- player's screen) instead of stopping the lobby.
local function report(step: string, err: any)
	local message = string.format("%s failed: %s", step, tostring(err))
	warn("[Lobby] " .. message)
	ReplicatedStorage:SetAttribute("LobbyNotice", string.sub(message, 1, 300))
end

-- The yard; if it can't be built, the plain yard that ran before, so nobody spawns in the void.
local map
local finished, built, buildError = false, false, nil
task.spawn(function()
	built, buildError = pcall(function()
		map = LobbyMap.build()
	end)
	finished = true
end)
local deadline = os.clock() + 20
while not finished and os.clock() < deadline do
	task.wait(0.1)
end
if not finished then
	built, buildError, map = false, "it did not finish within 20 s", nil
end
if not built or not map then
	report("Building the yard", buildError)
	local partial = workspace:FindFirstChild("Lobby")
	if partial then
		partial:Destroy()
	end
	pcall(function()
		workspace.Terrain:Clear()
	end)
	map = LobbyMapClassic.build()
end
local squadsOk, squadsError = pcall(SquadService.init, map)
if not squadsOk then
	report("Squads", squadsError)
end
local dataOk, dataError = pcall(DataService.init)
if not dataOk then
	report("Saved progress", dataError)
end
Remotes.get("SelectClass").OnServerEvent:Connect(function(player, classId, primary)
	local class = Classes.get(classId)
	if not class then
		return
	end
	player:SetAttribute("Class", class.Id)
	if DataService.setLoadout(player, class.Id, primary) then
		player:SetAttribute("Primary_" .. class.Id, primary)
	end
end)
Remotes.get("Settings").OnServerEvent:Connect(function(player, settings)
	DataService.setSettings(player, settings)
end)

-- Hero trees (Config.Talents): spend a point or take them all back; the reason a spend is refused goes
-- back to the player.
local lastTalent: { [Player]: number } = {}
Remotes.get("Talent").OnServerEvent:Connect(function(player, action, heroId, nodeId)
	local t = os.clock()
	if t - (lastTalent[player] or 0) < 0.1 then
		return
	end
	lastTalent[player] = t
	if action == "Spend" then
		local ok, why = DataService.spendTalent(player, heroId, nodeId)
		if not ok and why then
			Remotes.get("Notify"):FireClient(player, why, Color3.fromRGB(255, 170, 120), 2.5)
		end
	elseif action == "Reset" then
		DataService.resetTalents(player, heroId)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastTalent[player] = nil
end)

-- Progress (tree points just spent, settings) is saved before a squad leaves, so the match server, which
-- loads it fresh, sees it.
SquadService.setBeforeTeleport(function(members: { Player })
	local pending = #members
	for _, member in members do
		task.spawn(function()
			pcall(DataService.save, member)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 4
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)
DataService.Loaded.Event:Connect(function(player)
	for _, classId in Classes.Order do
		local choice = DataService.chosenPrimary(player, classId)
		if choice then
			player:SetAttribute("Primary_" .. classId, choice)
		end
	end
end)

task.spawn(function()
	local ok, err = pcall(Mannequins.build, map)
	if not ok then
		warn("[Lobby] Hero statues failed: " .. tostring(err))
	end
end)
