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

-- Night ambience and the calm prep track, quieter than in a match.
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
for _, entry in { { Cue = "Ambience", Scale = 0.7 }, { Cue = "MusicPrep", Scale = 0.6 } } do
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
