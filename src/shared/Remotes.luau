-- Creates (server) or finds (client) the RemoteEvents the game uses.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RELIABLE = {
	"SelectHero", -- C→S heroName
	"SetReady", -- C→S ready
	"Primary", -- C→S aimPoint, comboIndex
	"Ability", -- C→S slot, aimPoint
	"Reload", -- C→S
	"HireDefender", -- C→S padId, defenderType
	"PlayAnim", -- C→S name, speed (fallback rebroadcast) / S→C model, name, speed, stop
	"Notify", -- S→C text, color, duration
	"Knockback", -- S→C velocity
	"MatchResult", -- S→C result table
	"SquadAction", -- C→S action ("Join", "Leave", "ToggleBots", "Start"), value
	"PickCard", -- C→S choice index (1-3) or "Reroll"
	"Heavy", -- C→S heavy melee attack
	"Dodge", -- C→S dodge roll
	"Sprint", -- C→S sprinting on/off
	"Flinch", -- S→C you took a hit hard enough to stagger
	"Deploy", -- C→S heroName: spawn into the match with this class
	"CardOffer", -- S→C { Cards = { cardId }, Deadline = serverTime, RerollCost = number } or nil to close
}

local UNRELIABLE = {
	"Fx", -- S→C kind, data
}

local Remotes = {}

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing then
		folder = existing :: Folder
	else
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in RELIABLE do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	for _, name in UNRELIABLE do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("UnreliableRemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.get(name: string): RemoteEvent
	local remote = folder:FindFirstChild(name) or folder:WaitForChild(name, 10)
	assert(remote, "Unknown remote " .. name)
	return remote :: any
end

return Remotes
