-- Lobby client entry point.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Controllers = script.Parent:WaitForChild("Controllers")

local LobbyUI = require(Controllers:WaitForChild("LobbyUI") :: ModuleScript)
local ok, err = pcall(LobbyUI.init)
if not ok then
	warn("[Lobby] UI failed to start: " .. tostring(err))
end

-- The safehouse at night: camp ambience and the lobby theme.
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
for _, entry in { { Cue = "Amb_Camp", Scale = 0.8 }, { Cue = "Lobby", Scale = 0.8 } } do
	local sound = Instance.new("Sound")
	sound.Name = entry.Cue
	if Sounds.apply(sound, entry.Cue, entry.Scale) then
		local volume = sound.Volume
		sound.Volume = 0
		sound.Parent = SoundService
		sound:Play()
		TweenService:Create(sound, TweenInfo.new(4), { Volume = volume }):Play()
	else
		sound:Destroy()
	end
end
