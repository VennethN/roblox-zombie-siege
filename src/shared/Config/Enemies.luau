-- The infected roster (docs/DESIGN.md "The infected"). Read by InfectedService and BossService on the
-- server and by InfectedFx on clients.
--
-- Health is the value in the act where the kind FIRST appears (FirstAct); later acts scale it by the
-- ratio of the act multipliers (Enemies.healthFor). Damage is per hit before the wave's DamageScale.
-- Speeds are studs/s (players walk 14 and sprint 21). Times are seconds. Ranges are studs from the
-- infected's root to the target's root, flat.
--
-- Animations are lists of candidates: the first one that exists (uploaded or in AnimationData) plays,
-- so an infected still animates before the Blender agent delivers its own clips. Impact times of the
-- clips are in Enemies.AnimImpact; the server plays a wind-up clip at the speed that lands its impact
-- frame on the moment the hit is checked. Sounds are cue names from docs/AUDIO.md.

local Enemies = {}

-- Health multiplier per act (docs/DESIGN.md "Acts").
Enemies.ActHealth = { 1, 1.3, 1.7, 2.2, 2.8, 3.4 }

-- When the impact (or release) happens in each clip, in seconds at speed 1.
Enemies.AnimImpact = {
	Zombie_Attack = 0.35,
	Zombie_Spit = 0.3,
	Infected_Scream = 0.45,
	Infected_Lunge = 0.3,
	Brute_Windup = 0.85,
	Boss_Slam = 0.8,
	Boss_Spew = 0.5,
	Boss_Stomp = 0.7,
	Boss_Roar = 0.6,
	Juggernaut_Stomp = 0.5,
	Ravager_Rage = 0.4,
}

-- Kinds in the order they appear in the campaign (codex order too).
Enemies.Order = { "Shambler", "Runner", "Bloater", "Howler", "Spitter", "Binder", "Ripper", "Brute", "Leech", "Stalker" }
Enemies.BossOrder = { "Matriarch", "Warden", "Bloom" }
Enemies.BossByCampaign = { LowTide = "Matriarch", ColdIron = "Warden", GreenSilence = "Bloom" }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Shared animation sets.
local BASE_ANIMS = {
	Walk = { "Zombie_Walk" },
	Idle = { "Zombie_Idle" },
	Attack = { "Zombie_Attack" },
	Stagger = { "Infected_Stagger", "Hit_Flinch" },
}

local function anims(extra: { [string]: { string } }?): { [string]: { string } }
	local result = table.clone(BASE_ANIMS)
	for key, value in extra or {} do
		result[key] = value
	end
	return result
end

local function sounds(extra: { [string]: string }?): { [string]: string }
	local result = {
		Groan = "Shambler_Groan",
		Attack = "Shambler_Attack",
		Hit = "Infected_Hit",
		Death = "Infected_Death",
	}
	for key, value in extra or {} do
		result[key] = value
	end
	return result
end

---------------------------------------------------------------------------------------------------
-- Regular infected. Common fields:
--   Health, FirstAct, Scrip (kill reward; assists earn half, paid by the core)
--   WalkSpeed = { min, max } (rolled per infected), Scale, ScaleJitter
--   Attack = { Damage, Range, Windup, Cooldown, Kind, Limb?, Bleed?, Knockback? }
--   StaggerResist: multiplier on stun and stagger times (0 = immune)
--   MaxAlive: at most this many of the kind alive at once (wave spawner)
--   Colors (body colours), Eyes (glowing eyes in the dark), Accessory (Blender model, optional)

Enemies.Shambler = {
	Name = "Shambler",
	FirstAct = 1,
	Health = 40,
	Scrip = 15,
	WalkSpeed = { 6.5, 11.5 }, -- walking to jogging
	Scale = 1,
	ScaleJitter = 0.06,
	Attack = { Damage = 8, Range = 3.8, Windup = 0.55, Cooldown = 1.5, Kind = "Claw" },
	StaggerResist = 1,
	Colors = { Skin = rgb(118, 128, 104), Shirt = rgb(96, 88, 78), Pants = rgb(58, 62, 70) },
	Eyes = rgb(230, 220, 150),
	Anims = anims(),
	Sounds = sounds(),
	Pitch = 1,
}

Enemies.Runner = {
	Name = "Runner",
	FirstAct = 2,
	Health = 30,
	Scrip = 20,
	WalkSpeed = { 18, 19.5 }, -- a walking player is caught; a sprinting one pulls away slowly
	Scale = 0.96,
	ScaleJitter = 0.05,
	Attack = { Damage = 6, Range = 3.6, Windup = 0.3, Cooldown = 0.95, Kind = "Claw" },
	StaggerResist = 1.2,
	MaxAlive = 14,
	Colors = { Skin = rgb(150, 150, 138), Shirt = rgb(92, 52, 48), Pants = rgb(44, 44, 50) },
	Eyes = rgb(255, 170, 90),
	Anims = anims({ Walk = { "Infected_Run", "Zombie_Walk" } }),
	WalkAnimSpeed = 13, -- studs/s the walk clip matches at speed 1
	Sounds = sounds({ Alert = "Runner_Shriek" }),
	Pitch = 1.2,
}

Enemies.Bloater = {
	Name = "Bloater",
	FirstAct = 2,
	Health = 140,
	Scrip = 40,
	WalkSpeed = { 6.5, 7.5 },
	Scale = 1.18,
	ScaleJitter = 0.03,
	Attack = { Damage = 12, Range = 4.2, Windup = 0.8, Cooldown = 2, Kind = "Claw", Knockback = 22 },
	StaggerResist = 0.8,
	MaxAlive = 3,
	-- Bursts on death into an acid pool. Downed players in it lose their bleed-out fast: every tick on
	-- them is an infected hit (the core drains bleed-out per hit).
	Burst = { Damage = 10, Radius = 7 },
	Pool = { Radius = 7.5, Duration = 6, Tick = 0.5, Damage = 3.5, DownedDamage = 12 },
	Colors = { Skin = rgb(160, 160, 100), Shirt = rgb(120, 110, 80), Pants = rgb(70, 64, 56) },
	Eyes = rgb(210, 255, 120),
	Accessory = "Inf_Bloater",
	Anims = anims(),
	Sounds = sounds({ Groan = "Bloater_Gurgle", Burst = "Bloater_Burst", Pool = "Acid_Loop" }),
	Pitch = 0.85,
}

Enemies.Howler = {
	Name = "Howler",
	FirstAct = 2,
	Health = 160,
	Scrip = 40,
	WalkSpeed = { 9, 10 },
	Scale = 1.05,
	ScaleJitter = 0.03,
	Attack = { Damage = 7, Range = 3.8, Windup = 0.6, Cooldown = 1.6, Kind = "Claw" },
	StaggerResist = 1,
	MaxAlive = 2,
	-- Stops and screams: everyone within Radius takes Damage and has their vision blurred; it calls
	-- Calls more infected from the nearest spawn points out of sight.
	Scream = {
		Trigger = 24, -- screams when a target is this close (with line of sight)
		Windup = 1,
		Radius = 22,
		Damage = 10,
		Blur = 4, -- seconds of blur on the people it hits
		Cooldown = 16,
		FirstDelay = { 2, 4 },
		Calls = 3, -- extra infected per scream (+1 from act IV)
		CallPool = { Shambler = 3, Runner = 2 },
	},
	Colors = { Skin = rgb(128, 108, 124), Shirt = rgb(70, 62, 70), Pants = rgb(50, 46, 56) },
	Eyes = rgb(255, 120, 120),
	Accessory = "Inf_Howler",
	Anims = anims({ Scream = { "Infected_Scream", "Zombie_Spit" } }),
	Sounds = sounds({ Scream = "Howler_Scream" }),
	Pitch = 1.05,
}

Enemies.Spitter = {
	Name = "Spitter",
	FirstAct = 3,
	Health = 120,
	Scrip = 40,
	WalkSpeed = { 10, 11 },
	Scale = 1,
	ScaleJitter = 0.04,
	Attack = { Damage = 6, Range = 3.8, Windup = 0.6, Cooldown = 1.6, Kind = "Claw" },
	StaggerResist = 1,
	MaxAlive = 3,
	-- Keeps its distance, crouches and lobs gas. The cloud feeds ctx.Health.addGas (seconds of gas;
	-- the core turns it into damage and the gas mask absorbs it).
	Spit = {
		MinRange = 12, -- closer than this it fights or backs off
		PreferRange = { 22, 36 },
		MaxRange = 46,
		Windup = 0.8,
		Cooldown = 6.5,
		Speed = 55, -- horizontal speed of the glob
		Gravity = 70,
		HitDamage = 6, -- a glob that hits someone directly
		Cloud = { Radius = 8, Height = 7, Duration = 7, Tick = 0.5, Gas = 0.5 },
	},
	Colors = { Skin = rgb(150, 140, 96), Shirt = rgb(82, 92, 60), Pants = rgb(56, 58, 48) },
	Eyes = rgb(190, 255, 90),
	Accessory = "Inf_Spitter",
	Anims = anims({ Spit = { "Zombie_Spit" }, Crouch = { "Crouch_Idle" } }),
	Sounds = sounds({ Spit = "Spitter_Spit", Gas = "Gas_Loop" }),
	Pitch = 1.1,
}

Enemies.Binder = {
	Name = "Binder",
	FirstAct = 3,
	Health = 200,
	Scrip = 40,
	WalkSpeed = { 9.5, 10.5 },
	Scale = 1.08,
	ScaleJitter = 0.03,
	Attack = { Damage = 9, Range = 3.9, Windup = 0.6, Cooldown = 1.6, Kind = "Claw", Bleed = 1 },
	StaggerResist = 0.9,
	MaxAlive = 2,
	-- Roots itself and tethers a player (ctx.Health.setRooted). Damage on the Binder during the tether
	-- snaps it (SnapDamage, a share of its max health, at least SnapMin). If not freed in Duration:
	-- a FlingDamage fling.
	Tether = {
		MinRange = 7,
		Range = 32,
		BreakRange = 44,
		Windup = 0.6,
		Duration = 4,
		SnapShare = 0.1,
		SnapMin = 15,
		FlingDamage = 40,
		FlingBleed = 1,
		Fling = 55, -- knockback speed of the fling
		Cooldown = 9,
		FirstDelay = { 2, 4 },
	},
	Colors = { Skin = rgb(100, 90, 104), Shirt = rgb(60, 54, 64), Pants = rgb(44, 40, 48) },
	Eyes = rgb(200, 140, 255),
	Accessory = "Inf_Binder",
	Anims = anims({ Tether = { "Binder_Tether" } }),
	Sounds = sounds({ Tether = "Binder_Tether", Snap = "Binder_Snap" }),
	Pitch = 0.95,
}

Enemies.Ripper = {
	Name = "Ripper",
	FirstAct = 4,
	Health = 450,
	Scrip = 90,
	WalkSpeed = { 14, 15 },
	Scale = 1.05,
	ScaleJitter = 0.03,
	Attack = { Damage = 14, Range = 3.9, Windup = 0.45, Cooldown = 1.2, Kind = "Claw", Bleed = 1 },
	StaggerResist = 0.8,
	MaxAlive = 2,
	-- Red flash, then a lunge at the head. Damage of CancelShare × max health during the wind-up (or a
	-- stun / stagger) cancels it.
	Lunge = {
		MinRange = 5.5,
		Range = 15,
		Windup = 0.9,
		Dash = 0.3, -- time from leaving the ground to the hit
		DashSpeed = 46,
		HitRange = 5,
		Damage = 40,
		Bleed = 1,
		CancelShare = 0.15,
		Cooldown = 7,
		FirstDelay = { 1.5, 3 },
	},
	Colors = { Skin = rgb(130, 124, 120), Shirt = rgb(40, 38, 40), Pants = rgb(36, 34, 36) },
	Eyes = rgb(255, 60, 60),
	Accessory = "Inf_Ripper",
	Anims = anims({ Walk = { "Infected_Run", "Zombie_Walk" }, Lunge = { "Infected_Lunge", "Zombie_Attack" } }),
	WalkAnimSpeed = 13,
	Sounds = sounds({ Screech = "Ripper_Screech", Lunge = "Ripper_Lunge" }),
	Pitch = 1.15,
}

Enemies.Brute = {
	Name = "Brute",
	FirstAct = 4,
	Health = 700,
	Scrip = 120,
	WalkSpeed = { 8, 8.5 },
	Scale = 1.5,
	ScaleJitter = 0,
	Attack = { Damage = 22, Range = 5.6, Windup = 0.85, Cooldown = 2.2, Kind = "Claw", Knockback = 38 },
	StaggerResist = 0.5,
	MaxAlive = 2,
	-- 3.5 s glowing wind-up, then an area slam. Cover between the Brute and a target blocks it. A stun
	-- or a stagger of at least CancelStagger seconds during the wind-up cancels it.
	Slam = {
		Trigger = 9,
		Windup = 3.5,
		Radius = 14,
		Damage = 35,
		Concuss = 3,
		Knockback = 45,
		Cooldown = 10,
		CancelStagger = 0.4,
		FirstDelay = { 1, 2 },
	},
	Colors = { Skin = rgb(110, 112, 104), Shirt = rgb(74, 70, 66), Pants = rgb(62, 54, 46) },
	Eyes = rgb(255, 110, 60),
	Accessory = "Inf_Brute",
	Anims = anims({ Windup = { "Brute_Windup", "Boss_Slam" } }),
	WalkAnimSpeed = 9,
	Sounds = sounds({ Groan = "Brute_Roar", Attack = "Brute_Roar", Windup = "Brute_Windup", Slam = "Brute_Slam" }),
	Pitch = 0.8,
}

Enemies.Leech = {
	Name = "Leech",
	FirstAct = 5,
	HardOnly = true, -- Veteran and Nightmare only (the run director filters wave pools by it)
	Health = 300,
	Scrip = 80,
	WalkSpeed = { 9, 9.5 },
	Scale = 1,
	ScaleJitter = 0.03,
	Attack = { Damage = 8, Range = 3.8, Windup = 0.6, Cooldown = 1.6, Kind = "Claw" },
	StaggerResist = 0.9,
	MaxAlive = 1,
	-- Links nearby infected (80 % damage resistance) and hangs back behind them. Its grab can be
	-- parried; a landed grab holds the victim and drains them.
	Link = { Radius = 18, Max = 6, Resist = 0.8, Refresh = 0.5, HangBack = 16 },
	Grab = { Range = 5, Windup = 0.7, Damage = 12, Hold = 1.6, DrainTicks = 4, DrainDamage = 4, Cooldown = 6 },
	Colors = { Skin = rgb(176, 180, 170), Shirt = rgb(84, 96, 100), Pants = rgb(60, 66, 70) },
	Eyes = rgb(120, 255, 230),
	Accessory = "Inf_Leech",
	Anims = anims({ Link = { "Leech_Link" } }),
	Sounds = sounds({ Loop = "Leech_Loop" }),
	Pitch = 0.9,
}

-- Spawned by the core when the dark rises; removed when the beacon is powered. Never dies: damage only
-- staggers it (one stagger per StaggerEvery damage, at most one per StaggerGap seconds).
Enemies.Stalker = {
	Name = "Stalker",
	FirstAct = 1,
	Health = 1e6,
	Scrip = 0,
	Unkillable = true,
	WalkSpeed = { 15.5, 15.5 },
	Scale = 1.3,
	ScaleJitter = 0,
	Attack = { Damage = 28, Range = 4.4, Windup = 0.55, Cooldown = 1.5, Kind = "Claw", Bleed = 1, Knockback = 20 },
	StaggerResist = 0.5,
	StaggerEvery = 90,
	StaggerTime = 0.8,
	StaggerGap = 2.5,
	BlinkRange = 110, -- further than this from its prey it reappears out of sight nearby
	BlinkDistance = { 45, 65 },
	Colors = { Skin = rgb(52, 52, 58), Shirt = rgb(34, 34, 38), Pants = rgb(30, 30, 34) },
	Eyes = rgb(230, 230, 255),
	Accessory = "Inf_Stalker",
	Anims = anims({ Walk = { "Stalker_Walk", "Zombie_Walk" } }),
	WalkAnimSpeed = 10,
	Sounds = sounds({ Groan = "Stalker_Loop", Loop = "Stalker_Loop", Sting = "Stalker_Sting" }),
	Pitch = 0.75,
}

---------------------------------------------------------------------------------------------------
-- Bosses (BossService). Health is for a solo squad on Survivor; each extra squad member (players and
-- bots) adds SquadHealth of it, and the act VI wave's HealthScale (difficulty) multiplies it.
-- Attack weights pick the next attack; each attack has its own cooldown. Shroud: invulnerable at
-- 80/60/40/20 % until its three pustules are destroyed. Pustule health scales like the boss's.

local BOSS_ATTACKS = {
	-- A cone in front of it (spew). Direction locked when the telegraph starts.
	Cone = { Windup = 1.2, Active = 0.9, Tick = 0.15, Angle = 55, Range = 32, Damage = 7, HitGap = 0.45, Cooldown = 7 },
	-- Slow homing orbs; they break on walls and expire. Count grows with the squad.
	Homing = { Windup = 0.9, Count = 3, PerExtra = 1, Max = 6, Speed = 24, Turn = 85, Life = 6, Radius = 4, Damage = 14, Cooldown = 9 },
	-- A ring from its feet: anyone on the ground when it passes is hit; jump over it.
	Stomp = { Windup = 1, Speed = 34, MaxRadius = 48, Band = 3.5, Damage = 22, Knockback = 55, Cooldown = 8, Airborne = 1.3 },
	-- Markers under people; then they erupt and launch whoever stands on them.
	Geyser = { Windup = 1.6, Radius = 5, Damage = 12, Launch = 95, Count = 3, Cooldown = 9 },
	-- Rings near people: arm, root whoever steps in, then burst.
	Traps = { Arm = 0.8, Life = 7, Count = 5, TriggerRadius = 3.5, Root = 1.6, BurstDelay = 1.2, BurstRadius = 5.5, Damage = 18, Cooldown = 11 },
	-- Up close it swipes.
	Swipe = { Range = 10, Windup = 0.8, Damage = 26, Knockback = 50, Cooldown = 2.4 },
}

local function bossAttacks(overrides: { [string]: { [string]: any } }?): { [string]: { [string]: any } }
	local result = {}
	for name, attack in BOSS_ATTACKS do
		result[name] = table.clone(attack)
	end
	for name, values in overrides or {} do
		for key, value in values do
			result[name][key] = value
		end
	end
	return result
end

local BOSS_ANIMS = anims({
	Roar = { "Boss_Roar", "Ravager_Rage" },
	Spew = { "Boss_Spew", "Zombie_Spit" },
	Stomp = { "Boss_Stomp", "Juggernaut_Stomp", "Boss_Slam" },
	Slam = { "Boss_Slam", "Zombie_Attack" },
	Cast = { "Boss_Roar", "Zombie_Spit" },
})

local function bossSounds(roar: string): { [string]: string }
	return sounds({
		Groan = roar,
		Attack = roar,
		Roar = roar,
		Spew = "Boss_Spew",
		Stomp = "Boss_Stomp",
		Geyser = "Geyser",
		TrapArm = "Trap_Arm",
		TrapBurst = "Trap_Burst",
		Homing = "Homing",
		ShroudUp = "Shroud_Up",
		ShroudBreak = "Shroud_Break",
	})
end

Enemies.Matriarch = {
	Name = "The Matriarch",
	Boss = true,
	Campaign = "LowTide",
	FirstAct = 6,
	Health = 12000,
	SquadHealth = 0.7,
	Scrip = 1000,
	WalkSpeed = { 9, 9 },
	Scale = 2.8,
	ScaleJitter = 0,
	StaggerResist = 0,
	AttackGap = { 2.6, 3.6 }, -- breather between attacks
	Weights = { Cone = 3, Geyser = 3, Homing = 2, Stomp = 2, Traps = 1 },
	Attacks = bossAttacks({ Cone = { Kind = "Acid" }, Geyser = { Count = 4 } }),
	Flavour = { Cone = "Bile", Homing = "Brine", Stomp = "Belly", Geyser = "Spout", Traps = "Kelp" },
	ShroudAt = { 0.8, 0.6, 0.4, 0.2 },
	Pustule = { Health = 400, SquadHealth = 0.5, GuardEvery = 9, Guards = 2 },
	Guards = { Shambler = 3, Runner = 2, Bloater = 1 },
	Colors = { Skin = rgb(96, 110, 112), Shirt = rgb(58, 78, 54), Pants = rgb(50, 58, 60) },
	Eyes = rgb(140, 255, 200),
	Glow = rgb(150, 255, 190),
	Accessory = "Boss_Matriarch",
	Anims = BOSS_ANIMS,
	Sounds = bossSounds("Matriarch_Roar"),
	Pitch = 0.7,
}

Enemies.Warden = {
	Name = "The Warden",
	Boss = true,
	Campaign = "ColdIron",
	FirstAct = 6,
	Health = 12000,
	SquadHealth = 0.7,
	Scrip = 1000,
	WalkSpeed = { 10, 10 },
	Scale = 2.8,
	ScaleJitter = 0,
	StaggerResist = 0,
	AttackGap = { 2.4, 3.4 },
	Weights = { Stomp = 3, Homing = 3, Cone = 2, Traps = 2, Geyser = 1 },
	Attacks = bossAttacks({ Stomp = { Speed = 38, Damage = 24 }, Homing = { Speed = 27, Count = 4 } }),
	Flavour = { Cone = "Frost", Homing = "Shard", Stomp = "Quake", Geyser = "Steam", Traps = "Clamp" },
	ShroudAt = { 0.8, 0.6, 0.4, 0.2 },
	Pustule = { Health = 400, SquadHealth = 0.5, GuardEvery = 9, Guards = 2 },
	Guards = { Shambler = 2, Runner = 3, Brute = 1 },
	Colors = { Skin = rgb(150, 170, 186), Shirt = rgb(110, 80, 62), Pants = rgb(70, 74, 82) },
	Eyes = rgb(255, 150, 60),
	Glow = rgb(255, 150, 70),
	Accessory = "Boss_Warden",
	Anims = BOSS_ANIMS,
	Sounds = bossSounds("Warden_Roar"),
	Pitch = 0.7,
}

Enemies.Bloom = {
	Name = "The Bloom",
	Boss = true,
	Campaign = "GreenSilence",
	FirstAct = 6,
	Health = 12000,
	SquadHealth = 0.7,
	Scrip = 1000,
	WalkSpeed = { 8.5, 8.5 },
	Scale = 2.8,
	ScaleJitter = 0,
	StaggerResist = 0,
	AttackGap = { 2.6, 3.6 },
	Weights = { Traps = 3, Cone = 3, Geyser = 2, Homing = 1, Stomp = 1 },
	-- Spores: the cone feeds gas instead of hitting.
	Attacks = bossAttacks({ Cone = { Kind = "Gas", Gas = 0.6, Damage = 3 }, Traps = { Count = 6 } }),
	Flavour = { Cone = "Spores", Homing = "Seed", Stomp = "Roots", Geyser = "Spore", Traps = "Roots" },
	ShroudAt = { 0.8, 0.6, 0.4, 0.2 },
	Pustule = { Health = 400, SquadHealth = 0.5, GuardEvery = 9, Guards = 2 },
	Guards = { Shambler = 2, Spitter = 1, Binder = 1 },
	Colors = { Skin = rgb(98, 120, 72), Shirt = rgb(176, 168, 130), Pants = rgb(70, 62, 44) },
	Eyes = rgb(230, 255, 120),
	Glow = rgb(220, 255, 120),
	Accessory = "Boss_Bloom",
	Anims = BOSS_ANIMS,
	Sounds = bossSounds("Bloom_Roar"),
	Pitch = 0.7,
}

---------------------------------------------------------------------------------------------------
-- Helpers

-- Health of a kind in an act, before the difficulty/modifier multiplier.
function Enemies.healthFor(kind: string, act: number): number
	local cfg = Enemies[kind]
	if typeof(cfg) ~= "table" or typeof(cfg.Health) ~= "number" then
		return 100
	end
	local scale = Enemies.ActHealth
	local a = math.clamp(math.floor(act or 1), 1, #scale)
	local first = math.clamp(cfg.FirstAct or 1, 1, #scale)
	return cfg.Health * scale[a] / scale[first]
end

function Enemies.isKind(kind: any): boolean
	return typeof(kind) == "string" and typeof(Enemies[kind]) == "table" and Enemies[kind].Health ~= nil
end

return Enemies
