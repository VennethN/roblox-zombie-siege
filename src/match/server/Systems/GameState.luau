-- Match state, published as attributes on ReplicatedStorage.GameState so every client can read it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local GameState = {}

local folder = Instance.new("Folder")
folder.Name = "GameState"
folder.Parent = ReplicatedStorage

GameState.Folder = folder

function GameState.set(key: string, value: any)
	folder:SetAttribute(key, value)
end

function GameState.get(key: string): any
	return folder:GetAttribute(key)
end

function GameState.now(): number
	return workspace:GetServerTimeNow()
end

-- Sets the phase and when it ends (nil = no timer).
function GameState.setPhase(phase: string, duration: number?)
	folder:SetAttribute("Phase", phase)
	folder:SetAttribute("PhaseEndsAt", if duration then GameState.now() + duration else 0)
end

function GameState.notifyAll(text: string, color: Color3?, duration: number?)
	Remotes.get("Notify"):FireAllClients(text, color, duration)
end

function GameState.notify(player: Player, text: string, color: Color3?, duration: number?)
	Remotes.get("Notify"):FireClient(player, text, color, duration)
end

function GameState.fx(kind: string, data: { [string]: any }, except: Player?)
	local remote = Remotes.get("Fx") :: any
	if except then
		for _, player in game:GetService("Players"):GetPlayers() do
			if player ~= except then
				remote:FireClient(player, kind, data)
			end
		end
	else
		remote:FireAllClients(kind, data)
	end
end

-- One-shot animation on an NPC or character, played by every client.
function GameState.playAnim(model: Model, name: string, speed: number?)
	Remotes.get("PlayAnim"):FireAllClients(model, name, speed or 1)
end

function GameState.stopAnim(model: Model, name: string)
	Remotes.get("PlayAnim"):FireAllClients(model, name, 1, true)
end

return GameState
