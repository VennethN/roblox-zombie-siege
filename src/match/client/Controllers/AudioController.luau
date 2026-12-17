-- Music, ambience and ambient world sounds that follow the run: the campaign's ambience, the dark's
-- overlay outside the light, music that changes with the phase and the act (calm while travelling,
-- harder each act, the boss, the evac, the Stalker), stingers on act start/clear and the result, a
-- heartbeat at low health, the infected groaning around you, the evac's rotor or engine.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Sounds = require(Shared.Sounds)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local AudioController = {}

local FADE = 2.5
local rng = Random.new()

local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "Music"
musicGroup.Parent = SoundService
local ambienceGroup = Instance.new("SoundGroup")
ambienceGroup.Name = "Ambience"
ambienceGroup.Parent = SoundService

type Track = { Sound: Sound, Volume: number }

local function makeLoop(cue: string, group: SoundGroup): Track?
	local sound = Instance.new("Sound")
	sound.Name = cue
	if not Sounds.apply(sound, cue) then
		sound:Destroy()
		return nil
	end
	local volume = sound.Volume
	sound.Volume = 0
	sound.Looped = true
	sound.SoundGroup = group
	sound.Parent = group
	return { Sound = sound, Volume = volume }
end

local music: { [string]: Track } = {}
local current: string? = nil
local ambience: { [string]: Track } = {}
local currentAmbience: string? = nil
local darkTrack: Track? = nil
local heartbeat: Track? = nil
local evacLoop: Sound? = nil

local function fadeTo(track: Track, on: boolean)
	local target = if on then track.Volume else 0
	if on and not track.Sound.IsPlaying then
		track.Sound:Play()
	end
	local tween = TweenService:Create(track.Sound, TweenInfo.new(FADE), { Volume = target })
	tween:Play()
	if not on then
		tween.Completed:Connect(function()
			if track.Sound.Volume <= 0.001 then
				track.Sound:Pause()
			end
		end)
	end
end

local function setMusic(name: string?)
	if name == current then
		return
	end
	current = name
	for trackName, track in music do
		if trackName ~= name and (track.Sound.IsPlaying or track.Sound.Volume > 0) then
			fadeTo(track, false)
		end
	end
	if name then
		if not music[name] then
			local track = makeLoop(name, musicGroup)
			if track then
				music[name] = track
			end
		end
		local track = music[name]
		if track then
			fadeTo(track, true)
		end
	end
end

local function setAmbience(name: string?)
	if name == currentAmbience then
		return
	end
	currentAmbience = name
	for trackName, track in ambience do
		if trackName ~= name then
			fadeTo(track, false)
		end
	end
	if name then
		if not ambience[name] then
			local track = makeLoop(name, ambienceGroup)
			if track then
				ambience[name] = track
			end
		end
		local track = ambience[name]
		if track then
			fadeTo(track, true)
		end
	end
end

local AMBIENCE: { [string]: string } = { LowTide = "Amb_Harbor", ColdIron = "Amb_Mountain", GreenSilence = "Amb_Jungle" }

local function musicFor(phase: string?, act: number): string?
	if GameState:GetAttribute("Stalker") then
		return "Stalker"
	end
	if phase == "Wave" or phase == "Break" then
		return if act >= 5 then "Combat3" elseif act >= 3 then "Combat2" else "Combat1"
	elseif phase == "Boss" then
		return "Boss"
	elseif phase == "Surge" or phase == "Boarding" then
		return "Evac"
	elseif phase == "Supply" then
		return "Supply"
	elseif phase == "Travel" or phase == "EvacCall" then
		return "Calm"
	elseif phase == "Waiting" or phase == "Loading" then
		return "Lobby"
	end
	return nil
end

local function refresh()
	local phase = GameState:GetAttribute("Phase")
	local act = GameState:GetAttribute("Act") or 0
	setMusic(musicFor(phase, act))
	setAmbience(AMBIENCE[GameState:GetAttribute("Campaign") or ""] or "Amb_Harbor")
end

local function stinger(cue: string)
	EffectsController.playSound(cue, nil, 1)
end

local nextGroan = 0
local GROANS: { [string]: string } = {
	Shambler = "Shambler_Groan",
	Runner = "Runner_Shriek",
	Bloater = "Bloater_Gurgle",
	Brute = "Brute_Roar",
	Leech = "Shambler_Groan",
}

local function ambientGroans()
	local t = os.clock()
	if t < nextGroan then
		return
	end
	nextGroan = t + rng:NextNumber(1.2, 2.8)
	local folder = workspace:FindFirstChild("Infected")
	local camera = workspace.CurrentCamera
	if not folder or not camera then
		return
	end
	local candidates = {}
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			local root = model:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - camera.CFrame.Position).Magnitude < 70 then
				table.insert(candidates, model)
			end
		end
	end
	if #candidates == 0 then
		return
	end
	local model = candidates[rng:NextInteger(1, #candidates)]
	local kind = model:GetAttribute("Kind")
	local cue = GROANS[if typeof(kind) == "string" then kind else "Shambler"] or "Shambler_Groan"
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectsController.playSound(cue, root, 0.9)
	end
end

local function step(dt: number)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- The dark's overlay
	local inDark = (character and character:GetAttribute("InDark")) or GameState:GetAttribute("Stalker") == true
	if not darkTrack then
		darkTrack = makeLoop("Amb_Dark", ambienceGroup)
	end
	if darkTrack then
		local want = if inDark then darkTrack.Volume else 0
		darkTrack.Sound.Volume += (want - darkTrack.Sound.Volume) * math.clamp(dt * 2, 0, 1)
		if want > 0 and not darkTrack.Sound.IsPlaying then
			darkTrack.Sound:Play()
		end
	end
	-- Heartbeat at low health
	if not heartbeat then
		heartbeat = makeLoop("Heartbeat", ambienceGroup)
	end
	if heartbeat and humanoid then
		local ratio = humanoid.Health / math.max(1, humanoid.MaxHealth)
		local low = character and (character:GetAttribute("Downed") or ratio < 0.3)
		local want = if low then heartbeat.Volume else 0
		heartbeat.Sound.Volume += (want - heartbeat.Sound.Volume) * math.clamp(dt * 3, 0, 1)
		if want > 0 and not heartbeat.Sound.IsPlaying then
			heartbeat.Sound:Play()
		end
	end
	ambientGroans()
	-- Volume setting
	local volume = LocalPlayer:GetAttribute("Settings_Volume")
	local v = if typeof(volume) == "number" then volume else 1
	musicGroup.Volume = v
	ambienceGroup.Volume = v
end

function AudioController.init()
	GameState:GetAttributeChangedSignal("Phase"):Connect(refresh)
	GameState:GetAttributeChangedSignal("Act"):Connect(refresh)
	GameState:GetAttributeChangedSignal("Stalker"):Connect(function()
		refresh()
		if GameState:GetAttribute("Stalker") then
			stinger("Stalker_Sting")
		end
	end)
	GameState:GetAttributeChangedSignal("Campaign"):Connect(refresh)
	GameState:GetAttributeChangedSignal("EvacState"):Connect(function()
		local state = GameState:GetAttribute("EvacState")
		if state == "Arriving" and not evacLoop then
			-- The engine sounds from the vehicle itself, so the squad hears it come in.
			local campaign = GameState:GetAttribute("Campaign")
			local folder = workspace:FindFirstChild("Evac")
			local vehicle = folder and folder:FindFirstChildWhichIsA("Model")
			local body = vehicle and (vehicle.PrimaryPart or vehicle:FindFirstChildWhichIsA("BasePart", true))
			evacLoop = EffectsController.playSound(if campaign == "LowTide" then "Evac_Engine" else "Evac_Rotor", body, 1)
			if evacLoop then
				evacLoop.Looped = true
				if body then
					evacLoop.RollOffMinDistance = 40
					evacLoop.RollOffMaxDistance = 900
				end
			end
		elseif state == "Boarding" and GameState:GetAttribute("Campaign") == "LowTide" then
			-- The boat sounds its horn when it ties up at the pier.
			local folder = workspace:FindFirstChild("Evac")
			local vehicle = folder and folder:FindFirstChildWhichIsA("Model")
			local body = vehicle and (vehicle.PrimaryPart or vehicle:FindFirstChildWhichIsA("BasePart", true))
			local horn = EffectsController.playSound("Evac_Horn", body, 1)
			if horn and body then
				horn.RollOffMinDistance = 60
				horn.RollOffMaxDistance = 1200
			end
		elseif (state == "Gone" or state == nil) and evacLoop then
			local sound = evacLoop
			evacLoop = nil
			TweenService:Create(sound, TweenInfo.new(4), { Volume = 0 }):Play()
			task.delay(4.2, function()
				sound:Destroy()
			end)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind)
		if kind == "ActStart" then
			stinger("ActStart")
		elseif kind == "ActClear" then
			stinger("ActClear")
		elseif kind == "Victory" then
			setMusic(nil)
			stinger("Victory")
		elseif kind == "Defeat" then
			setMusic(nil)
			stinger("Defeat")
		end
	end)
	refresh()
	RunService.Heartbeat:Connect(step)
end

return AudioController
