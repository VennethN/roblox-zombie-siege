-- Lobby server: builds the lobby, handles hero choice and squads, and sends squads to the match place.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)

local Systems = script.Parent:WaitForChild("Systems")
local LobbyMap = require(Systems.LobbyMap)
local Mannequins = require(Systems.Mannequins)
local SquadService = require(Systems.SquadService)

local map = LobbyMap.build()
SquadService.init(map)

-- Hero choice travels to the match with the squad.
local function onPlayerAdded(player: Player)
	if typeof(player:GetAttribute("Hero")) ~= "string" then
		player:SetAttribute("Hero", Heroes.Order[1])
	end
end
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
Remotes.get("SelectHero").OnServerEvent:Connect(function(player, heroName)
	if typeof(heroName) == "string" and Heroes[heroName] and table.find(Heroes.Order, heroName) then
		player:SetAttribute("Hero", heroName)
	end
end)

task.spawn(function()
	local ok, err = pcall(Mannequins.build, map)
	if not ok then
		warn("[Lobby] Hero statues failed: " .. tostring(err))
	end
end)
