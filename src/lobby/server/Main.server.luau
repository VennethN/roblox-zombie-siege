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
local Mannequins = require(Systems.Mannequins)
local SquadService = require(Systems.SquadService)
local MatchModules = ServerScriptService:WaitForChild("MatchModules")
local DataService = require(MatchModules:WaitForChild("DataService") :: ModuleScript)

local map = LobbyMap.build()
SquadService.init(map)
DataService.init()

-- Class choice travels to the match with the squad; the chosen primary is saved per class.
local function onPlayerAdded(player: Player)
	if not Classes.get(player:GetAttribute("Class")) then
		player:SetAttribute("Class", Classes.Order[1])
	end
end
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
Remotes.get("SelectClass").OnServerEvent:Connect(function(player, classId, primary)
	local class = Classes.get(classId)
	if not class then
		return
	end
	player:SetAttribute("Class", classId)
	if primary == class.Primary or (primary == class.AltPrimary and DataService.classLevel(player, classId) >= 3) then
		DataService.setLoadout(player, classId, primary)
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
