-- Sound catalogue (docs/AUDIO.md). Every region of the uploaded sprite files (Generated/AudioRegions) is a
-- cue: in the sound-effect files, numbered regions ("Shot_Rifle1", "Shot_Rifle2", ...) are variants of one
-- cue ("Shot_Rifle") and one is picked at random; in the music and ambience files every region is a cue. Levels and pitches per cue are below; loops come from the regions file.
-- Before the audio is uploaded, a few cues fall back to Roblox's built-in sounds; the rest are silent.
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

type Entry = { File: string, Variants: { string }, Looped: boolean }

-- Volume (and optional pitch) per cue; anything not listed plays at 0.6.
local LEVELS: { [string]: { number } } = {
	-- music and ambience
	Lobby = { 0.32 },
	Calm = { 0.3 },
	Combat1 = { 0.36 },
	Combat2 = { 0.38 },
	Combat3 = { 0.4 },
	Boss = { 0.45 },
	Evac = { 0.45 },
	Supply = { 0.3 },
	Stalker = { 0.5 },
	ActStart = { 0.55 },
	ActClear = { 0.5 },
	Victory = { 0.55 },
	Defeat = { 0.55 },
	Amb_Harbor = { 0.5 },
	Amb_Mountain = { 0.5 },
	Amb_Jungle = { 0.5 },
	Amb_Camp = { 0.45 },
	Amb_Dark = { 0.6 },
	-- weapons
	Shot_Pistol = { 0.7 },
	Shot_SMG = { 0.6 },
	Shot_Rifle = { 0.75 },
	Shot_Carbine = { 0.7 },
	Shot_Shotgun = { 0.85 },
	Shot_Bolt = { 0.95 },
	Shot_DMR = { 0.85 },
	Shot_LMG = { 0.7 },
	Shot_Distant = { 0.5 },
	-- the heroes' weapons and skills (audio/lmms/fantasy.py)
	Bow_Draw = { 0.5 },
	Bow_Release = { 0.7 },
	Crossbow_Shot = { 0.75 },
	Crossbow_Reload = { 0.5 },
	Flintlock_Shot = { 0.85 },
	Flintlock_Reload = { 0.5 },
	Shield_Block = { 0.7 },
	Staff_Bolt = { 0.65 },
	Spell_Impact = { 0.6 },
	Fireball = { 0.8 },
	Frost_Nova = { 0.8 },
	Spell_Heal = { 0.6 },
	Dragon_Roar = { 1 },
	Hit_Tick = { 0.45 },
	Hit_Head = { 0.6 },
	Hit_Kill = { 0.65 },
	Essence_Burst = { 0.5 },
	Dragon_Wing = { 0.8 },
	Casing = { 0.25 },
	Dry_Fire = { 0.5 },
	Fire_Select = { 0.4 },
	ADS_In = { 0.25 },
	Whiz = { 0.55 },
	Impact_Concrete = { 0.4 },
	Impact_Metal = { 0.4 },
	Impact_Dirt = { 0.35 },
	Impact_Wood = { 0.4 },
	Impact_Flesh = { 0.45 },
	Explosion = { 1 },
	Flashbang = { 1 },
	Tinnitus = { 0.5 },
	-- world
	Step_Concrete = { 0.22 },
	Step_Dirt = { 0.2 },
	Step_Metal = { 0.24 },
	Step_Wood = { 0.22 },
	Step_Snow = { 0.2 },
	Step_Water = { 0.24 },
	Heartbeat = { 0.6 },
	UI_Click = { 0.4 },
	UI_Hover = { 0.2 },
	Scrip = { 0.25 },
	Radio_Static = { 0.18 },
	Light_Hum = { 0.3 },
	Beacon_Charge = { 0.5 },
	Shambler_Groan = { 0.55 },
	Infected_Hit = { 0.4 },
	Evac_Rotor = { 1 },
	Evac_Engine = { 0.9 },
	Alarm = { 0.5 },
}

local FALLBACK: { [string]: string } = {
	Shot_Pistol = "rbxasset://sounds/paintball.wav",
	Shot_SMG = "rbxasset://sounds/paintball.wav",
	Shot_Rifle = "rbxasset://sounds/paintball.wav",
	Shot_Carbine = "rbxasset://sounds/paintball.wav",
	Shot_Shotgun = "rbxasset://sounds/paintball.wav",
	Shot_Bolt = "rbxasset://sounds/paintball.wav",
	Shot_DMR = "rbxasset://sounds/paintball.wav",
	Shot_LMG = "rbxasset://sounds/paintball.wav",
	Swing_Light = "rbxasset://sounds/swordslash.wav",
	Swing_Heavy = "rbxasset://sounds/swordlunge.wav",
	Explosion = "rbxasset://sounds/collide.wav",
	UI_Click = "rbxasset://sounds/electronicpingshort.wav",
	Equip_Gun = "rbxasset://sounds/unsheath.wav",
	Hurt = "rbxasset://sounds/uuhhh.mp3",
}

local PITCH_VARIATION = 0.06

local entries: { [string]: Entry } = {}
for file, data in AudioRegions do
	if typeof(data) ~= "table" or typeof(data.Regions) ~= "table" then
		continue
	end
	local loops: { [string]: boolean } = {}
	for _, name in data.Loops or {} do
		loops[name] = true
	end
	-- Music and ambience files hold one cue per region ("Combat1" is its own track, not a variant).
	local onePerRegion = string.match(file, "^Music") ~= nil or string.match(file, "^Ambience") ~= nil
	for region in data.Regions do
		local cue = if onePerRegion then region else (string.match(region, "^(.-)%d+$") or region)
		if cue == "" then
			cue = region
		end
		local entry = entries[cue]
		if not entry then
			entry = { File = file, Variants = {}, Looped = false }
			entries[cue] = entry
		end
		table.insert(entry.Variants, region)
		if loops[region] then
			entry.Looped = true
		end
	end
end
for _, entry in entries do
	table.sort(entry.Variants)
end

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
	return entries[name] ~= nil or FALLBACK[name] ~= nil
end

-- Resolves a cue to what a Sound should play, or nil when nothing can play it yet.
function Sounds.cue(name: string): Cue?
	local level = LEVELS[name]
	local volume = if level then level[1] else 0.6
	local pitch = if level and level[2] then level[2] else 1
	local entry = entries[name]
	if entry then
		local id = uploadedId(entry.File)
		local regions = AudioRegions[entry.File] and AudioRegions[entry.File].Regions
		if id and regions and #entry.Variants > 0 then
			local region = regions[entry.Variants[rng:NextInteger(1, #entry.Variants)]]
			if region then
				local variation = if entry.Looped then 0 else rng:NextNumber(-PITCH_VARIATION, PITCH_VARIATION)
				return {
					Id = id,
					Region = NumberRange.new(region[1], region[2]),
					Volume = volume,
					Looped = entry.Looped,
					Pitch = pitch * (1 + variation),
				}
			end
		end
	end
	local fallback = FALLBACK[name]
	if fallback then
		return { Id = fallback, Region = nil, Volume = volume * 0.8, Looped = false, Pitch = pitch }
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
