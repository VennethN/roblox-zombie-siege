-- Music, ambience and world sounds that follow the match: night ambience all the time,
-- music that changes with the phase (calm in prep, driving in waves, heavier for bosses
-- and extraction), zombie groans around you, thunder in fog and blackout waves, the
-- boss's roar, the extraction chopper's rotor and the card reveal.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Sounds = require(Shared.Sounds)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer

local AudioController = {}

local MUSIC_FADE = 2.5
local GROAN_RANGE = 90
local rng = Random.new()

local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "Music"
musicGroup.Volume = 1
musicGroup.Parent = SoundService

local ambienceGroup = Instance.new("SoundGroup")
ambienceGroup.Name = "Ambience"
ambienceGroup.Volume = 1
ambienceGroup.Parent = SoundService

local function loopSound(cue: string, group: SoundGroup): (Sound?, number)
	local sound = Instance.new("Sound")
	sound.Name = cue
	if not Sounds.apply(sound, cue) then
		sound:Destroy()
		return nil, 0
	end
	local fullVolume = sound.Volume
	sound.Volume = 0
	sound.SoundGroup = group
	sound.Parent = group
	return sound, fullVolume
end

-- Music: one Sound per track, crossfaded so only the current track is audible.
local tracks: { [string]: { Sound: Sound, Volume: number } } = {}
local currentTrack: string? = nil

local function setTrack(name: string?)
	if name == currentTrack then
		return
	end
	currentTrack = name
	for trackName, track in tracks do
		local on = trackName == name
		if on and not track.Sound.IsPlaying then
			track.Sound.TimePosition = track.Sound.PlaybackRegion.Min
			track.Sound:Play()
		end
		local tween = TweenService:Create(track.Sound, TweenInfo.new(MUSIC_FADE), { Volume = if on then track.Volume else 0 })
		tween:Play()
		if not on then
			tween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed and currentTrack ~= trackName then
					track.Sound:Pause()
				end
			end)
		end
	end
end

local function trackForPhase(gameState: Instance): string?
	local phase = gameState:GetAttribute("Phase")
	if phase == "Wave" then
		return if gameState:GetAttribute("BossWave") then "MusicBoss" else "MusicWave"
	elseif phase == "Extraction" then
		return "MusicBoss"
	elseif phase == "Prep" or phase == "Waiting" or phase == "Victory" or phase == "Defeat" then
		return "MusicPrep"
	end
	return nil
end

-- A lightning flash: a quick white-out from a client-only colour correction, so it never
-- fights the server's own lighting changes.
local flash = Instance.new("ColorCorrectionEffect")
flash.Name = "LightningFlash"
flash.Brightness = 0
flash.Parent = Lighting

local function lightning()
	flash.Brightness = 0.45
	TweenService:Create(flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	task.delay(rng:NextNumber(0.4, 1.6), function()
		EffectsController.playSound("Thunder", nil, 1, 0.1)
	end)
end

local function cameraPosition(): Vector3
	return workspace.CurrentCamera.CFrame.Position
end

-- Picks a random zombie near the camera to groan, so a horde sounds like a horde.
local function groan()
	local zombies = workspace:FindFirstChild("Zombies")
	if not zombies then
		return
	end
	local near: { BasePart } = {}
	local from = cameraPosition()
	for _, model in zombies:GetChildren() do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - from).Magnitude < GROAN_RANGE then
			table.insert(near, root)
		end
	end
	if #near == 0 then
		return
	end
	local root = near[rng:NextInteger(1, #near)]
	EffectsController.playSound("ZombieGroan", root, 1, 0.12)
end

local function watchZombies()
	local zombies = workspace:WaitForChild("Zombies")
	zombies.ChildAdded:Connect(function(model)
		if model:GetAttribute("Boss") then
			-- Every boss announces itself, wherever you are.
			EffectsController.playSound("BossRoar", nil, 1, 0)
			EffectsController.addShake(0.5)
		end
	end)
end

local function watchChopper()
	local function attach(model: Instance)
		if not model:IsA("Model") or model.Name ~= "Chopper" then
			return
		end
		local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		if not body then
			return
		end
		local sound = Instance.new("Sound")
		if not Sounds.apply(sound, "ChopperLoop") then
			sound:Destroy()
			return
		end
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 30
		sound.RollOffMaxDistance = 700
		sound.Parent = body
		sound:Play()
	end
	workspace.ChildAdded:Connect(attach)
	for _, child in workspace:GetChildren() do
		attach(child)
	end
end

function AudioController.init()
	local gameState = ReplicatedStorage:WaitForChild("GameState")

	-- Ambience runs the whole match.
	local ambience, ambienceVolume = loopSound("Ambience", ambienceGroup)
	if ambience then
		ambience:Play()
		TweenService:Create(ambience, TweenInfo.new(4), { Volume = ambienceVolume }):Play()
	end

	for _, name in { "MusicPrep", "MusicWave", "MusicBoss" } do
		local sound, volume = loopSound(name, musicGroup)
		if sound then
			tracks[name] = { Sound = sound, Volume = volume }
		end
	end
	local function updateMusic()
		setTrack(trackForPhase(gameState))
	end
	gameState:GetAttributeChangedSignal("Phase"):Connect(updateMusic)
	gameState:GetAttributeChangedSignal("BossWave"):Connect(updateMusic)
	updateMusic()

	-- Fog and blackout waves bring a storm; blackouts also cut the music down so the
	-- groans carry.
	gameState:GetAttributeChangedSignal("WaveModifier"):Connect(function()
		local modifier = gameState:GetAttribute("WaveModifier")
		local stormy = modifier == "Fog" or modifier == "Blackout"
		TweenService:Create(musicGroup, TweenInfo.new(2), { Volume = if modifier == "Blackout" then 0.45 else 1 }):Play()
		if stormy then
			lightning()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(14, 32))
			local modifier = gameState:GetAttribute("WaveModifier")
			if modifier == "Fog" or modifier == "Blackout" then
				lightning()
			end
		end
	end)

	-- Zombie voices: a groan every second or so while any are nearby, and a snarl on attacks.
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(0.8, 2.2))
			groan()
		end
	end)
	Remotes.get("PlayAnim").OnClientEvent:Connect(function(model, name)
		if typeof(model) ~= "Instance" or not model:IsA("Model") or typeof(name) ~= "string" then
			return
		end
		if not model:GetAttribute("Zombie") then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") or (root.Position - cameraPosition()).Magnitude > 120 then
			return
		end
		if model:GetAttribute("Boss") and string.find(name, "Slam") then
			EffectsController.playSound("BossRoar", root, 0.8, 0.05)
		elseif string.find(name, "Attack") or string.find(name, "Spit") then
			EffectsController.playSound("ZombieAttack", root, 1, 0.1)
		end
	end)
	task.spawn(watchZombies)
	watchChopper()

	-- Cards: a reveal sting when an offer opens.
	Remotes.get("CardOffer").OnClientEvent:Connect(function(offer)
		if typeof(offer) == "table" then
			EffectsController.playSound("CardReveal", nil, 1, 0)
		end
	end)

	-- Your shield breaking.
	local lastShield = LocalPlayer:GetAttribute("Shield") or 0
	LocalPlayer:GetAttributeChangedSignal("Shield"):Connect(function()
		local shield = LocalPlayer:GetAttribute("Shield") or 0
		if shield <= 0 and lastShield > 0 and LocalPlayer:GetAttribute("Deployed") then
			EffectsController.playSound("ShieldBreak", nil, 1, 0.03)
		end
		lastShield = shield
	end)
end

return AudioController
