-- Garden Warfare-style deploying: players don't spawn on their own. They pick a class on the deploy
-- screen and press Deploy; when they die, the screen comes back with a respawn countdown and they can
-- switch class. Player attributes: "Deployed" (alive in the match) and "RespawnAt" (server time).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)

local DeployService = {}

local ctx: any
local spawning: { [Player]: boolean } = {}

local function now(): number
	return GameState.now()
end

local function canDeploy(player: Player): boolean
	local phase = GameState.get("Phase")
	if phase == "Loading" or phase == "Victory" or phase == "Defeat" then
		return false
	end
	if spawning[player] or Util.isAlive(player.Character) then
		return false
	end
	return now() >= (player:GetAttribute("RespawnAt") or 0)
end

function DeployService.deploy(player: Player, heroName: string?)
	-- Only players on the deploy screen can deploy, so this can't be used to swap class or
	-- refill mid-fight.
	if not canDeploy(player) then
		return
	end
	if heroName and Heroes[heroName] and table.find(Heroes.Order, heroName) then
		ctx.Players.selectHero(player, heroName)
	end
	if not ctx.Players.heroOf(player) then
		ctx.Players.selectHero(player, Heroes.Order[1])
	end
	spawning[player] = true
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		spawning[player] = nil
		if not ok then
			warn("[DeployService] " .. tostring(err))
		end
	end)
end

-- Sends everyone back to the deploy screen (between matches).
function DeployService.undeployAll()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RespawnAt", 0)
		player:SetAttribute("Deployed", false)
		local character = player.Character
		ctx.Players.clearDowned(player, character)
		if character then
			player.Character = nil
			character:Destroy()
		end
	end
end

-- Respawns everyone who is currently deployed, fresh (match start).
function DeployService.refreshDeployed()
	for _, player in Players:GetPlayers() do
		if Util.isAlive(player.Character) then
			task.spawn(function()
				pcall(function()
					player:LoadCharacterAsync()
				end)
			end)
		end
	end
end

function DeployService.init(context)
	ctx = context
	Players.CharacterAutoLoads = false
	local function onPlayerAdded(player: Player)
		player:SetAttribute("RespawnAt", 0)
		player:SetAttribute("Deployed", false)
		player.CharacterAdded:Connect(function(character)
			player:SetAttribute("Deployed", true)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if not humanoid then
				return
			end
			humanoid.Died:Connect(function()
				player:SetAttribute("Deployed", false)
				player:SetAttribute("RespawnAt", now() + (Config.RespawnTime or 8))
				task.delay(5, function()
					if player.Character == character then
						player.Character = nil
						character:Destroy()
					end
				end)
			end)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		spawning[player] = nil
	end)
	Remotes.get("Deploy").OnServerEvent:Connect(function(player, heroName)
		DeployService.deploy(player, if typeof(heroName) == "string" then heroName else nil)
	end)
end

return DeployService
