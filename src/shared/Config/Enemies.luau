-- The roster of the Hollow (docs/DESIGN.md "The Hollow", docs/FANTASY.md). Read by InfectedService and
-- BossService on the server and by InfectedFx on clients. The code keeps the old internal kind ids
-- (Shambler, Runner, ... Stalker; Matriarch, Warden) so runs, waves, saves and tests keep working;
-- players only ever see a kind's DisplayName (Enemies.displayName / Enemies.titleName).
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
-- The Dragon (Cindermaw) replaced the Bloom as the Green Silence boss. It is not an R15 rig: BossService
-- builds it from rigid parts (DragonBoss, DragonRig) instead of an InfectedService template.
Enemies.BossOrder = { "Matriarch", "Warden", "Dragon" }
Enemies.BossByCampaign = { LowTide = "Matriarch", ColdIron = "Warden", GreenSilence = "Dragon" }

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
-- The Hollow (regular kinds). Common fields:
--   Name (internal), DisplayName (what players see; "the Pale Knight" style names take a capital at
--   the start of a line: Enemies.titleName)
--   Health, FirstAct, Scrip (kill reward; assists earn half, paid by the core)
--   WalkSpeed = { min, max } (rolled per infected), Scale, ScaleJitter
--   Attack = { Damage, Range, Windup, Cooldown, Kind, Limb?, Bleed?, Knockback? }
--   StaggerResist: multiplier on stun and stagger times (0 = immune)
--   MaxAlive: at most this many of the kind alive at once (wave spawner)
--   Look (weathered dark fantasy, docs/FANTASY.md "Look"; no gore, no neon):
--     Colors (body colours: Skin = head and arms, Shirt = torso, Pants = legs),
--     Materials (Enum.Material names for the same three; skin is never SmoothPlastic),
--     Eyes (the glowing eyes in the dark), EyeGlow (their brightness), Face ("Sockets": sunken
--     sockets with an ember in each, "Wide", "Small", "Slits": narrow slits for a visor),
--     Accessory (the Blender gear set Inf_<Kind> / Boss_<Kind>, mounted when uploaded)

Enemies.Shambler = {
	Name = "Shambler",
	DisplayName = "Husk", -- a hollowed villager or soldier: torn cloth, a rusted scrap of armour, dull eyes
	FirstAct = 1,
	Health = 40,
	Scrip = 15,
	WalkSpeed = { 6.5, 11.5 }, -- walking to jogging
	Scale = 1,
	ScaleJitter = 0.06,
	Attack = { Damage = 8, Range = 3.8, Windup = 0.55, Cooldown = 1.5, Kind = "Claw" },
	StaggerResist = 1,
	Colors = { Skin = rgb(122, 114, 102), Shirt = rgb(92, 78, 62), Pants = rgb(60, 56, 50) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(214, 170, 104),
	EyeGlow = 1.3,
	Face = "Sockets",
	Accessory = "Inf_Shambler",
	Anims = anims(),
	Sounds = sounds(),
	Pitch = 1,
}

Enemies.Runner = {
	Name = "Runner",
	DisplayName = "Ghoul", -- lean, crouched, fast: wrapped rags, a ragged mane, bone spurs
	FirstAct = 2,
	Health = 30,
	Scrip = 20,
	WalkSpeed = { 18, 19.5 }, -- a walking player is caught; a sprinting one pulls away slowly
	Scale = 0.96,
	ScaleJitter = 0.05,
	Attack = { Damage = 6, Range = 3.6, Windup = 0.3, Cooldown = 0.95, Kind = "Claw" },
	StaggerResist = 1.2,
	MaxAlive = 14,
	Colors = { Skin = rgb(146, 138, 122), Shirt = rgb(72, 58, 48), Pants = rgb(50, 46, 44) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(236, 146, 70),
	EyeGlow = 2,
	Face = "Sockets",
	Accessory = "Inf_Runner",
	Anims = anims({ Walk = { "Infected_Run", "Zombie_Walk" } }),
	WalkAnimSpeed = 13, -- studs/s the walk clip matches at speed 1
	Sounds = sounds({ Alert = "Runner_Shriek" }),
	Pitch = 1.2,
}

Enemies.Bloater = {
	Name = "Bloater",
	DisplayName = "Rotbelly", -- swollen with bile that bursts into acid; strapped and bound to hold it in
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
	Colors = { Skin = rgb(142, 136, 92), Shirt = rgb(104, 92, 70), Pants = rgb(70, 62, 52) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(200, 226, 112),
	EyeGlow = 1.6,
	Face = "Small",
	Accessory = "Inf_Bloater",
	Anims = anims(),
	Sounds = sounds({ Groan = "Bloater_Gurgle", Burst = "Bloater_Burst", Pool = "Acid_Loop" }),
	Pitch = 0.85,
}

Enemies.Howler = {
	Name = "Howler",
	DisplayName = "Banshee", -- gaunt, long-jawed, veiled in grave cloth; its shriek calls the others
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
	Colors = { Skin = rgb(170, 166, 164), Shirt = rgb(74, 70, 82), Pants = rgb(56, 52, 62) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(196, 220, 255),
	EyeGlow = 2.2,
	Face = "Wide",
	Accessory = "Inf_Howler",
	Anims = anims({ Scream = { "Infected_Scream", "Zombie_Spit" } }),
	Sounds = sounds({ Scream = "Howler_Scream" }),
	Pitch = 1.05,
}

Enemies.Spitter = {
	Name = "Spitter",
	DisplayName = "Wretch", -- hunched under a sackcloth cowl, bile sacs at the throat; spits from range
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
	Colors = { Skin = rgb(128, 122, 90), Shirt = rgb(80, 82, 60), Pants = rgb(60, 58, 48) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(196, 224, 96),
	EyeGlow = 1.8,
	Face = "Small",
	Accessory = "Inf_Spitter",
	Anims = anims({ Spit = { "Zombie_Spit" }, Crouch = { "Crouch_Idle" } }),
	Sounds = sounds({ Spit = "Spitter_Spit", Gas = "Gas_Loop" }),
	Pitch = 1.1,
}

Enemies.Binder = {
	Name = "Binder",
	DisplayName = "Wight", -- half-spectral under a torn cloak, wrapped in the chains it tethers with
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
	Colors = { Skin = rgb(150, 170, 190), Shirt = rgb(46, 48, 56), Pants = rgb(38, 40, 46) },
	-- ForceField skin: the head and hands shimmer, half there.
	Materials = { Skin = "ForceField", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(168, 212, 255),
	EyeGlow = 2.4,
	Face = "Sockets",
	Accessory = "Inf_Binder",
	Anims = anims({ Tether = { "Binder_Tether" } }),
	Sounds = sounds({ Tether = "Binder_Tether", Snap = "Binder_Snap" }),
	Pitch = 0.95,
}

Enemies.Ripper = {
	Name = "Ripper",
	DisplayName = "Ravager", -- bone claws, a spined back, a hide mantle; lunges for the head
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
	Colors = { Skin = rgb(112, 104, 98), Shirt = rgb(58, 48, 44), Pants = rgb(46, 42, 40) },
	Materials = { Skin = "Leather", Shirt = "Leather", Pants = "Fabric" },
	Eyes = rgb(246, 92, 56),
	EyeGlow = 2.2,
	Face = "Sockets",
	Accessory = "Inf_Ripper",
	Anims = anims({ Walk = { "Infected_Run", "Zombie_Walk" }, Lunge = { "Infected_Lunge", "Zombie_Attack" } }),
	WalkAnimSpeed = 13,
	Sounds = sounds({ Screech = "Ripper_Screech", Lunge = "Ripper_Lunge" }),
	Pitch = 1.15,
}

Enemies.Brute = {
	Name = "Brute",
	DisplayName = "Troll", -- huge and stone-skinned: rock plates, horns, moss; it slams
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
	Colors = { Skin = rgb(112, 116, 104), Shirt = rgb(98, 100, 90), Pants = rgb(74, 62, 50) },
	-- Stone skin: the torso is bare stone too, the legs a hide wrap.
	Materials = { Skin = "Slate", Shirt = "Slate", Pants = "Leather" },
	Eyes = rgb(250, 150, 70),
	EyeGlow = 1.8,
	Face = "Small",
	Accessory = "Inf_Brute",
	Anims = anims({ Windup = { "Brute_Windup", "Boss_Slam" } }),
	WalkAnimSpeed = 9,
	Sounds = sounds({ Groan = "Brute_Roar", Attack = "Brute_Roar", Windup = "Brute_Windup", Slam = "Brute_Slam" }),
	Pitch = 0.8,
}

Enemies.Leech = {
	Name = "Leech",
	DisplayName = "Soulleech", -- pale, robed; glowing tendrils from its back link and shield the others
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
	Colors = { Skin = rgb(184, 186, 176), Shirt = rgb(62, 74, 80), Pants = rgb(50, 56, 60) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(126, 236, 220),
	EyeGlow = 2.2,
	Face = "Sockets",
	Accessory = "Inf_Leech",
	Anims = anims({ Link = { "Leech_Link" } }),
	Sounds = sounds({ Loop = "Leech_Loop" }),
	Pitch = 0.9,
}

-- Spawned by the core when the dark rises; removed when the beacon is powered. Never dies: damage only
-- staggers it (one stagger per StaggerEvery damage, at most one per StaggerGap seconds).
Enemies.Stalker = {
	Name = "Stalker",
	DisplayName = "the Pale Knight", -- an unkillable armoured rider-shape that hunts the slow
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
	-- Pale tarnished steel over a dark shape; the eyes burn cold in the visor slit (the gear's Glow_Head).
	Colors = { Skin = rgb(40, 40, 46), Shirt = rgb(170, 170, 162), Pants = rgb(146, 146, 140) },
	Materials = { Skin = "Fabric", Shirt = "Metal", Pants = "Metal" },
	Eyes = rgb(214, 228, 255),
	EyeGlow = 2.6,
	Face = "Slits",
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
	DisplayName = "the Drowned Queen", -- barnacle-crusted, kelp-haired, crowned in coral; an anchor chain
	Epithet = "Queen of the drowned tide",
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
	Colors = { Skin = rgb(92, 114, 112), Shirt = rgb(52, 70, 64), Pants = rgb(44, 54, 54) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Fabric" },
	Eyes = rgb(140, 244, 204),
	EyeGlow = 2.4,
	Face = "Wide",
	Glow = rgb(140, 236, 196),
	Accessory = "Boss_Matriarch",
	Anims = BOSS_ANIMS,
	Sounds = bossSounds("Matriarch_Roar"),
	Pitch = 0.7,
}

Enemies.Warden = {
	Name = "The Warden",
	DisplayName = "the Frost Giant", -- rime-crusted iron plates over furs, a horned helm, an icicle beard
	Epithet = "Giant of the high pass",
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
	Colors = { Skin = rgb(146, 170, 190), Shirt = rgb(98, 84, 70), Pants = rgb(72, 70, 76) },
	Materials = { Skin = "Leather", Shirt = "Fabric", Pants = "Leather" },
	Eyes = rgb(176, 226, 255),
	EyeGlow = 2.4,
	Face = "Small",
	Glow = rgb(150, 214, 255), -- the rune-cut frost cores in its chest
	Accessory = "Boss_Warden",
	Anims = BOSS_ANIMS,
	Sounds = bossSounds("Warden_Roar"),
	Pitch = 0.7,
}

-- Cindermaw, the Green Silence boss (it replaced the Bloom). A wyvern-shaped dragon of rigid parts
-- (DragonRig: body, neck, head and jaw, wings in three segments, tail, hind legs) that BossService
-- builds through DragonBoss and animates procedurally (the server moves it, each client poses it).
-- It circles the last wardfire in the air, sweeps a fire-breath cone from a hover, rains fireballs,
-- dives and lands with a shockwave, bites, tail-sweeps and roars on the ground, then takes off again.
-- Its shroud phases: it climbs out of reach while its egg sacs (the pustules) grow in the arena; when
-- they burst it crashes down and reels. Hits on the head count double-and-a-half (the weak point),
-- the wings take WingDamage on top of the limb multiplier.
Enemies.Dragon = {
	Name = "Cindermaw",
	DisplayName = "Cindermaw",
	Epithet = "The dragon of the deep mine",
	Boss = true,
	Dragon = true, -- not an InfectedService template: DragonBoss builds it
	Campaign = "GreenSilence",
	FirstAct = 6,
	Health = 12000,
	SquadHealth = 0.7,
	Scrip = 1000,
	WalkSpeed = { 9, 9 }, -- on the ground
	Scale = 1, -- built at full size (about 46 studs long, 52 across the wings)
	ScaleJitter = 0,
	StaggerResist = 0,
	AttackGap = { 2, 3 },
	-- Flight: altitudes in studs above the arena's centre ground (raised over high ground on the way
	-- round), orbit radii as a share of the site's radius.
	Flight = {
		Speed = 34,
		Altitude = 30,
		Orbit = 0.92,
		Clearance = 14, -- at least this far above the ground under its path
		HoverHeight = 18, -- where it hangs to breathe fire
		ClimbAltitude = 74, -- out of reach while its egg sacs grow
		ClimbOrbit = 1.15,
		ClimbSpeed = 30,
	},
	AirTime = { 9, 16 }, -- seconds in the air before it must come down
	GroundTime = { 9, 15 }, -- seconds on the ground before it takes off again (or after GroundAttacks)
	GroundAttacks = 4,
	Weights = {
		Air = { Breath = 3, Fireballs = 3, Dive = 2 },
		Ground = { Bite = 3, Tail = 3, Flame = 2, Roar = 1 },
	},
	Attacks = {
		-- It swoops to a hover Standoff studs from its victim (Approach: at most this long getting there)
		-- and the breath sweeps an arc of the ground (Angle) with a cone Width wide. The ground it
		-- touches burns.
		Breath = { Approach = 2.4, Standoff = 30, Windup = 1.1, Sweep = 1.8, Angle = 70, Width = 26, Range = 52, Tick = 0.12, Damage = 7, HitGap = 0.4, Cooldown = 9 },
		-- On the ground: a shorter, narrower sweep in front of it.
		Flame = { Windup = 0.9, Sweep = 1.3, Angle = 24, Width = 30, Range = 36, Tick = 0.12, Damage = 7, HitGap = 0.4, Cooldown = 8 },
		-- Fireballs from the mouth while it flies round: slow and homing; they burst and leave a burn.
		Fireballs = { Windup = 0.6, Count = 3, PerExtra = 1, Max = 6, Gap = 0.22, Speed = 26, Turn = 70, Life = 6.5, Radius = 5.5, Damage = 14, Cooldown = 8 },
		-- Pulls up, then dives onto a spot near someone (marked on the ground) and lands with a crush
		-- and a shockwave that is jumped like the bosses' stomp ring.
		Dive = { Windup = 0.6, Time = 1.5, CrushRadius = 8, CrushDamage = 30, Cooldown = 12 },
		Shockwave = { Speed = 40, MaxRadius = 44, Band = 3.5, Damage = 20, Knockback = 50, Airborne = 1.3 },
		-- On the ground: a lunging bite along a line in front of it (blockable), and a tail sweep all
		-- round it (step out of the ring).
		Bite = { Windup = 0.65, Range = 18, Width = 4.5, Damage = 30, Knockback = 40, Cooldown = 3 },
		Tail = { Windup = 0.9, Spin = 0.65, Radius = 22, Damage = 24, Knockback = 58, Cooldown = 6 },
		-- A roar that rattles everyone near it and calls Hollow from the dark.
		Roar = { Windup = 1, Radius = 30, Damage = 6, Blur = 2.5, Calls = 2, Cooldown = 18 },
		TakeOff = { Time = 1.4, Height = 16 },
		-- Shroud broken: it falls out of the sky near the wardfire.
		Crash = { Time = 1.6, Damage = 12, Radius = 9 },
	},
	Burn = { Radius = 4.5, Duration = 4, Tick = 0.5, Damage = 3 },
	WingDamage = 0.5,
	ReelTime = 4.5,
	ShroudAt = { 0.8, 0.6, 0.4, 0.2 },
	Pustule = { Health = 400, SquadHealth = 0.5, GuardEvery = 9, Guards = 2 },
	Guards = { Shambler = 2, Runner = 2, Ripper = 1 },
	-- Dark basalt scales, a warm bone belly, smoke-dark membranes, ember light in its throat and chest.
	Colors = { Scales = rgb(54, 46, 42), Belly = rgb(112, 86, 64), Membrane = rgb(78, 40, 32), Horn = rgb(186, 172, 150), Claw = rgb(40, 36, 34) },
	Eyes = rgb(255, 200, 96),
	Glow = rgb(255, 128, 44),
	Accessory = "Boss_Dragon",
	Anims = {},
	Sounds = sounds({
		Groan = "Dragon_Roar",
		Attack = "Dragon_Roar",
		Roar = "Dragon_Roar",
		Death = "Dragon_Roar",
		Breath = "Fireball",
		Burn = "Fire_Loop",
		Fireball = "Homing",
		Explode = "Explosion",
		Land = "Boss_Stomp",
		Quake = "Tremor",
		Wings = "Dragon_Wing",
		Bite = "Melee_Hit_Hard",
		Tail = "Swing_Heavy",
		ShroudUp = "Shroud_Up",
		ShroudBreak = "Shroud_Break",
	}),
	Pitch = 0.6,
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

-- What players call a kind ("Husk", "the Pale Knight", "Cindermaw"); unknown kinds keep their id.
function Enemies.displayName(kind: any): string
	local cfg = if typeof(kind) == "string" then Enemies[kind] else nil
	if typeof(cfg) == "table" then
		return cfg.DisplayName or cfg.Name or kind
	end
	return tostring(kind)
end

-- The display name with a capital first letter, for the start of a line or a title ("The Pale Knight").
function Enemies.titleName(kind: any): string
	local name = Enemies.displayName(kind)
	return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
end

return Enemies
