--!strict
-- Sound catalogue. Each cue plays a region of one of the uploaded audio files
-- (assets/audio, regions in Generated/AudioRegions), picking a random variant
-- when there are several. Before the audio is uploaded, cues with a built-in
-- Roblox sound (rbxasset://) play that instead; the rest stay silent.
local Generated = script.Parent:WaitForChild("Generated")
local AssetIds = require(Generated:WaitForChild("AssetIds")) :: any
local AudioRegions = require(Generated:WaitForChild("AudioRegions")) :: any

export type Cue = {
	Id: string,
	Region: NumberRange?,
	Volume: number,
	Looped: boolean,
	Pitch: number,
}

type Spec = {
	File: string?,
	Variants: { string }?,
	Volume: number,
	Fallback: string?,
	Looped: boolean?,
	Pitch: number?, -- playback speed: below 1 is deeper and longer
}

local CUES: { [string]: Spec } = {
	-- Weapons
	Shot = { File = "SFX", Variants = { "RifleShot1", "RifleShot2", "RifleShot3" }, Volume = 0.55, Fallback = "rbxasset://sounds/paintball.wav" },
	Reload = { File = "SFX", Variants = { "RifleReload" }, Volume = 1.6 },
	EmptyClick = { File = "SFX", Variants = { "EmptyClick" }, Volume = 0.7 },
	Slash = { File = "SFX", Variants = { "SwordSwing1", "SwordSwing2" }, Volume = 0.65, Fallback = "rbxasset://sounds/swordslash.wav" },
	AxeSwing = { File = "SFX", Variants = { "AxeSwing" }, Volume = 0.7, Fallback = "rbxasset://sounds/swordslash.wav" },
	MeleeHit = { File = "SFX", Variants = { "MeleeHit1", "MeleeHit2" }, Volume = 0.6 },
	BulletImpact = { File = "SFX", Variants = { "BulletImpact" }, Volume = 0.35 },
	HitMarker = { File = "SFX", Variants = { "HitMarker" }, Volume = 0.45 },
	TurretShot = { File = "SFX", Variants = { "TurretShot" }, Volume = 0.45, Fallback = "rbxasset://sounds/paintball.wav" },
	SmgShot = { File = "SFX", Variants = { "RifleShot1", "RifleShot2", "RifleShot3" }, Volume = 0.4, Pitch = 1.25, Fallback = "rbxasset://sounds/paintball.wav" },
	SniperShot = { File = "SFX", Variants = { "RifleShot1", "RifleShot2", "RifleShot3" }, Volume = 1, Pitch = 0.7, Fallback = "rbxasset://sounds/paintball.wav" },
	CannonShot = { File = "SFX", Variants = { "TurretShot" }, Volume = 0.4, Pitch = 0.85, Fallback = "rbxasset://sounds/paintball.wav" },
	Explosion = { File = "SFX", Variants = { "Explosion1", "Explosion2" }, Volume = 1, Fallback = "rbxasset://sounds/collide.wav" },
	Lunge = { Volume = 0.6, Fallback = "rbxasset://sounds/swordlunge.wav" },
	Equip = { Volume = 0.5, Fallback = "rbxasset://sounds/unsheath.wav" },

	-- Player
	Dodge = { File = "SFX", Variants = { "Dodge" }, Volume = 0.55 },
	Footstep = { File = "SFX", Variants = { "Footstep1", "Footstep2" }, Volume = 0.25 },
	ShieldHit = { File = "SFX", Variants = { "ShieldHit" }, Volume = 0.55 },
	ShieldBreak = { File = "SFX", Variants = { "ShieldBreak" }, Volume = 0.8 },
	Hurt = { Volume = 0.5, Fallback = "rbxasset://sounds/uuhhh.mp3" },

	-- Zombies
	ZombieGroan = {
		File = "SFX",
		Variants = { "ZombieGroan1", "ZombieGroan2", "ZombieGroan3", "ZombieGroan4", "ZombieGroan5", "ZombieGroan6" },
		Volume = 0.6,
	},
	ZombieAttack = { File = "SFX", Variants = { "ZombieAttack1", "ZombieAttack2" }, Volume = 0.65 },
	BossRoar = { File = "SFX", Variants = { "BossRoar" }, Volume = 1 },

	-- World and UI
	Thunder = { File = "SFX", Variants = { "Thunder1", "Thunder2" }, Volume = 0.8 },
	Siren = { File = "SFX", Variants = { "Siren" }, Volume = 0.55 },
	CoreAlarm = { File = "SFX", Variants = { "CoreAlarm" }, Volume = 0.6 },
	ChopperLoop = { File = "SFX", Variants = { "ChopperLoop" }, Volume = 1.2, Looped = true },
	Ping = { File = "SFX", Variants = { "UIClick" }, Volume = 0.5, Fallback = "rbxasset://sounds/electronicpingshort.wav" },
	CardReveal = { File = "SFX", Variants = { "CardReveal" }, Volume = 0.7 },

	-- Music and ambience
	Ambience = { File = "Ambience_Night", Variants = { "Loop" }, Volume = 0.5, Looped = true },
	MusicPrep = { File = "Music", Variants = { "Prep" }, Volume = 0.35, Looped = true },
	MusicWave = { File = "Music", Variants = { "Wave" }, Volume = 0.4, Looped = true },
	MusicBoss = { File = "Music", Variants = { "Boss" }, Volume = 0.45, Looped = true },
}

local rng = Random.new()

local Sounds = {}

local function uploadedId(file: string): string?
	local audio = AssetIds.Audio
	local id = audio and audio[file]
	if typeof(id) == "number" and id > 0 then
		return "rbxassetid://" .. tostring(id)
	end
	return nil
end

function Sounds.has(name: string): boolean
	return CUES[name] ~= nil
end

-- Resolves a cue name to what a Sound should play, or nil when nothing can play it yet.
function Sounds.cue(name: string): Cue?
	local spec = CUES[name]
	if not spec then
		return nil
	end
	local file = spec.File
	local variants = spec.Variants
	local id = if file then uploadedId(file) else nil
	local regions = if file then AudioRegions[file] else nil
	if id and regions and variants and #variants > 0 then
		local region = regions.Regions[variants[rng:NextInteger(1, #variants)]]
		if region then
			return {
				Id = id,
				Region = NumberRange.new(region[1], region[2]),
				Volume = spec.Volume,
				Looped = spec.Looped == true,
				Pitch = spec.Pitch or 1,
			}
		end
	end
	if spec.Fallback then
		return { Id = spec.Fallback, Region = nil, Volume = spec.Volume, Looped = spec.Looped == true, Pitch = spec.Pitch or 1 }
	end
	return nil
end

-- Sets up a Sound to play a cue. Returns false when the cue has nothing to play.
function Sounds.apply(sound: Sound, name: string, volumeScale: number?): boolean
	local cue = Sounds.cue(name)
	if not cue then
		return false
	end
	sound.SoundId = cue.Id
	sound.Volume = cue.Volume * (volumeScale or 1)
	sound.Looped = cue.Looped
	sound.PlaybackSpeed = cue.Pitch
	if cue.Region then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = cue.Region
		if cue.Looped then
			sound.LoopRegion = cue.Region
		end
	else
		sound.PlaybackRegionsEnabled = false
	end
	return true
end

-- How long a one-shot cue lasts, for cleaning up its Sound afterwards.
function Sounds.duration(name: string): number
	local cue = Sounds.cue(name)
	if cue and cue.Region then
		return (cue.Region.Max - cue.Region.Min) / cue.Pitch
	end
	return 3
end

return Sounds
