-- Lobby server: builds the safehouse, loads player progress, handles class and loadout choice and squads,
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

-- Everyone gets a class straight away, before anything that could fail. Class choice travels to the match
-- with the squad; the chosen primary is saved per class.
local function onPlayerAdded(player: Player)
	if not Classes.get(player:GetAttribute("Class")) then
		player:SetAttribute("Class", Classes.Order[1])
	end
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
	player:SetAttribute("Class", classId)
	if DataService.setLoadout(player, classId, primary) then
		player:SetAttribute("Primary_" .. classId, primary)
	end
end)
Remotes.get("Settings").OnServerEvent:Connect(function(player, settings)
	DataService.setSettings(player, settings)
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
		warn("[Lobby] Class statues failed: " .. tostring(err))
	end
end)
