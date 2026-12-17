-- Every weapon (docs/DESIGN.md "Gunplay" and "Heroes"). Damage is per bullet (per pellet for shotguns, per
-- arrow, bolt or ball) to the torso; the head takes ×2.5 and limbs ×0.75 unless a weapon says otherwise.
-- Spread and recoil are in degrees. Model names are the Blender models of docs/ASSETS.md.
--
-- Kinds (docs/CODE_CONTRACT.md "Weapon kinds"):
--   Gun    magazine and reserve: the flintlocks (Type "Pistol", "Twin": one pistol per hand, fired hand over
--          hand and reloaded by the pair), the hand crossbow ("Crossbow") and the old guns.
--   Melee  light combo (LMB), heavy (RMB), block (V). A Shield blocks most harm from the front and its heavy
--          is a bash; Targets caps how many one swing hits (the cleave).
--   Bow    hold to draw (Draw.Time to full), release to loose: damage and arrow speed scale with the draw,
--          arrows drop and pierce; a quiver (Quiver arrows) instead of magazines. The server times the draw.
--   Staff  bolts from a mana pool the server keeps and refills (no ammo); holding RMB charges a heavy bolt
--          that bursts (Charge).
-- The old guns stay here for anything that still names them; no hero carries them and the shop sells none.

export type Recoil = {
	Up: number, -- vertical kick per shot
	UpRandom: number, -- ± random part of it
	Side: number, -- ± random horizontal kick
	Drift: number, -- steady horizontal pull per shot (sign = direction)
	Kick: number, -- view model pushed back (studs)
	Roll: number, -- view model roll (degrees)
	Recover: number, -- share of the climb that returns when you stop firing
	AdsScale: number,
	CrouchScale: number,
}

export type Weapon = {
	Id: string,
	Name: string,
	Model: string,
	Kind: "Gun" | "Melee" | "Bow" | "Staff",
	Type: "Pistol" | "SMG" | "Rifle" | "Shotgun" | "Bolt" | "DMR" | "LMG" | "Knife" | "Blade" | "Axe" | "Greatsword" | "Sword" | "Mace" | "Bow" | "Staff" | "Crossbow" | "Twin",
	Slot: number,
	Hand: string?, -- the hand that holds Model (default "RightHand"; the bow is held in the left)
	OffHand: string?, -- a second model in the left hand: the Knight's kite shield, the Gunslinger's second pistol
	Arrow: string?, -- bows: the arrow model nocked and drawn
	Projectile: string?, -- what flies, for everyone's effects: "Arrow", "Bolt" (crossbow), "Arcane", "Ball" (lead shot)
	AutoReload: boolean?, -- single-shot weapons reload by themselves after the shot
	Quiver: number?, -- bows: arrows carried
	-- Bows: full draw in Time; a release before Min (share of the draw) is no shot; damage and speed scale
	-- from MinDamage and MinSpeed at the lightest draw to 1 at full; held past Overhold seconds the aim shakes;
	-- Nock: seconds to nock the next arrow.
	Draw: { Time: number, Min: number, MinDamage: number, MinSpeed: number, Overhold: number, Nock: number }?,
	-- Staffs: the mana pool, its cost per bolt and how fast it refills (Regen while casting, IdleRegen after
	-- Delay seconds without casting), per second.
	Mana: { Max: number, Cost: number, Regen: number, IdleRegen: number, Delay: number }?,
	-- Staffs: the charged bolt (RMB held Time seconds): its cost, direct damage, burst radius and damage.
	Charge: { Time: number, Cost: number, Damage: number, Radius: number, Blast: number, Speed: number, Stagger: number }?,
	-- Shields: what a raised shield lets through from the front (Resist), the front's width (Arc, degrees) and
	-- the parry window (Parry, seconds after raising it).
	Shield: { Resist: number, Arc: number, Parry: number }?,
	-- Guns
	Damage: number?,
	HeadMultiplier: number?,
	LimbMultiplier: number?,
	RPM: number?,
	Modes: { string }?, -- "Auto", "Semi", "Burst"
	Mag: number?,
	Reserve: number?,
	Velocity: number?,
	Drop: number?, -- bullet gravity, studs/s²
	Pellets: number?,
	PelletSpread: number?,
	Pierce: number?, -- how many infected a bullet can pass through
	PierceFalloff: number?, -- damage kept after each one
	FalloffStart: number?, -- full damage up to here
	FalloffEnd: number?, -- MinDamage from here
	MinDamage: number?, -- share of damage at FalloffEnd
	HipSpread: number?,
	AdsSpread: number?,
	MoveSpread: number?,
	Recoil: Recoil?,
	AdsTime: number?,
	AdsFov: number?, -- multiplier of the field of view while aiming
	Scope: boolean?, -- scope overlay when aiming
	AdsWalk: number?,
	ReloadWalk: number?,
	Reload: { Tactical: number, Empty: number, Style: "Mag" | "Tube" | "Bolt" | "Box", PerRound: number? }?,
	Cycle: number?, -- bolt/pump time after each shot
	Stagger: number?, -- seconds each hit staggers an infected
	Sound: string?,
	HealAllies: number?, -- healing rounds: HP restored to a teammate you hit
	-- Melee
	-- Melee. Targets: most infected one swing hits (default 2 light, 3 heavy); Cleave: the heavy goes through
	-- everything in its arc; Knockback: studs/s the hit throws them back (the shield bash).
	Light: { Damage: number, Range: number, Time: number, Impact: number, Arc: number, Targets: number? }?,
	Heavy: { Damage: number, Range: number, Time: number, Impact: number, Arc: number, Stagger: number, Cleave: boolean?, Targets: number?, Knockback: number? }?,
	-- Both
	Equip: number,
	Anims: {
		Hold: string,
		Ads: string?,
		Fire: string?,
		FireLeft: string?, -- the left pistol of a pair
		Reload: string?,
		Sprint: string?,
		Light: { string }?,
		Heavy: string?,
		Block: string?,
		Draw: string?,
	},
	View: { Hip: Vector3?, EyeRelief: number?, SprintTilt: number? }?,
}

local RIFLE_ANIMS = {
	Hold = "Commando_Hold",
	Ads = "Commando_ADS",
	Fire = "Commando_Fire",
	Reload = "Commando_Reload",
	Sprint = "Commando_Sprint",
}
local PISTOL_ANIMS = {
	Hold = "Pistol_Hold",
	Ads = "Pistol_Hold",
	Fire = "Pistol_Fire",
	Reload = "Pistol_Reload",
	Sprint = "Pistol_Sprint",
}
local BLADE_ANIMS = {
	Hold = "Melee1H_Hold",
	Light = { "Melee1H_Swing1", "Melee1H_Swing2" },
	Heavy = "Melee1H_Heavy",
}

-- Hero weapons. New clips fall back to existing ones until uploaded (Shared/AnimFallbacks).
local GREATSWORD_ANIMS = {
	Hold = "Greatsword_Hold",
	Light = { "Greatsword_Swing1", "Greatsword_Swing2" },
	Heavy = "Greatsword_Heavy",
}
local SWORD_ANIMS = {
	Hold = "SwordShield_Hold",
	Light = { "Sword_Swing1", "Sword_Swing2" },
	Heavy = "Shield_Bash",
	Block = "Shield_Block",
}
local MACE_ANIMS = {
	Hold = "Melee1H_Hold",
	Light = { "Melee1H_Swing1", "Melee1H_Swing2" },
	Heavy = "Melee1H_Heavy",
}
local BOW_ANIMS = {
	Hold = "Bow_Hold",
	Ads = "Bow_Draw",
	Draw = "Bow_Draw",
	Fire = "Bow_Release",
}
local STAFF_ANIMS = {
	Hold = "Staff_Hold",
	Fire = "Staff_Cast",
	Heavy = "Staff_Heavy",
}
local CROSSBOW_ANIMS = {
	Hold = "Crossbow_Hold",
	Ads = "Crossbow_Hold",
	Fire = "Crossbow_Fire",
	Reload = "Crossbow_Reload",
	Sprint = "Pistol_Sprint",
}
local TWIN_ANIMS = {
	Hold = "Flintlock_Hold",
	Fire = "Flintlock_Fire",
	FireLeft = "Gunslinger_FireL",
	Reload = "Flintlock_Reload",
}

local function recoil(up: number, side: number, drift: number, kick: number, recover: number?): Recoil
	return {
		Up = up,
		UpRandom = up * 0.22,
		Side = side,
		Drift = drift,
		Kick = kick,
		Roll = side * 4,
		Recover = recover or 0.6,
		AdsScale = 0.72,
		CrouchScale = 0.85,
	}
end

local Weapons: { [string]: Weapon } = {
	P9 = {
		Id = "P9",
		Name = "P9 Service Pistol",
		Model = "P9",
		Kind = "Gun",
		Type = "Pistol",
		Slot = 2,
		Damage = 22,
		RPM = 420,
		Modes = { "Semi" },
		Mag = 15,
		Reserve = 75,
		Velocity = 1500,
		Drop = 30,
		Pierce = 0,
		FalloffStart = 60,
		FalloffEnd = 180,
		MinDamage = 0.6,
		HipSpread = 1.6,
		AdsSpread = 0.25,
		MoveSpread = 1.0,
		Recoil = recoil(1.5, 0.45, 0.05, 0.1, 0.75),
		AdsTime = 0.17,
		AdsFov = 0.88,
		AdsWalk = 0.85,
		ReloadWalk = 0.85,
		Reload = { Tactical = 1.45, Empty = 1.85, Style = "Mag" },
		Sound = "Shot_Pistol",
		Equip = 0.35,
		Anims = PISTOL_ANIMS,
		View = { Hip = Vector3.new(0.38, -0.55, -1.55), EyeRelief = 1.55 },
	},
	Vesper = {
		Id = "Vesper",
		Name = "Vesper SMG",
		Model = "Vesper",
		Kind = "Gun",
		Type = "SMG",
		Slot = 1,
		Damage = 17,
		RPM = 850,
		Modes = { "Auto", "Semi" },
		Mag = 30,
		Reserve = 180,
		Velocity = 1600,
		Drop = 30,
		Pierce = 0,
		FalloffStart = 50,
		FalloffEnd = 160,
		MinDamage = 0.55,
		HipSpread = 1.9,
		AdsSpread = 0.35,
		MoveSpread = 0.8,
		Recoil = recoil(0.62, 0.32, 0.06, 0.07),
		AdsTime = 0.2,
		AdsFov = 0.85,
		AdsWalk = 0.8,
		ReloadWalk = 0.8,
		Reload = { Tactical = 1.9, Empty = 2.4, Style = "Mag" },
		Sound = "Shot_SMG",
		Equip = 0.45,
		Anims = RIFLE_ANIMS,
		View = { Hip = Vector3.new(0.45, -0.62, -1.5), EyeRelief = 1.25 },
	},
	R7 = {
		Id = "R7",
		Name = "R7 Rifle",
		Model = "R7",
		Kind = "Gun",
		Type = "Rifle",
		Slot = 1,
		Damage = 30,
		RPM = 600,
		Modes = { "Auto", "Semi" },
		Mag = 30,
		Reserve = 150,
		Velocity = 2200,
		Drop = 30,
		Pierce = 1,
		PierceFalloff = 0.6,
		FalloffStart = 120,
		FalloffEnd = 380,
		MinDamage = 0.7,
		HipSpread = 2.4,
		AdsSpread = 0.12,
		MoveSpread = 1.4,
		Recoil = recoil(1.1, 0.36, 0.1, 0.12),
		AdsTime = 0.28,
		AdsFov = 0.8,
		AdsWalk = 0.65,
		ReloadWalk = 0.7,
		Reload = { Tactical = 2.2, Empty = 2.8, Style = "Mag" },
		Sound = "Shot_Rifle",
		Equip = 0.55,
		Anims = RIFLE_ANIMS,
	},
	C5 = {
		Id = "C5",
		Name = "C5 Carbine",
		Model = "C5",
		Kind = "Gun",
		Type = "Rifle",
		Slot = 1,
		Damage = 25,
		RPM = 720,
		Modes = { "Auto", "Burst", "Semi" },
		Mag = 30,
		Reserve = 180,
		Velocity = 2400,
		Drop = 30,
		Pierce = 1,
		PierceFalloff = 0.55,
		FalloffStart = 110,
		FalloffEnd = 360,
		MinDamage = 0.7,
		HipSpread = 2.2,
		AdsSpread = 0.08,
		MoveSpread = 1.2,
		Recoil = recoil(0.78, 0.26, -0.06, 0.09),
		AdsTime = 0.24,
		AdsFov = 0.75,
		AdsWalk = 0.7,
		ReloadWalk = 0.72,
		Reload = { Tactical = 2.0, Empty = 2.6, Style = "Mag" },
		Sound = "Shot_Carbine",
		Equip = 0.5,
		Anims = RIFLE_ANIMS,
	},
	Warden12 = {
		Id = "Warden12",
		Name = "Warden 12",
		Model = "Warden12",
		Kind = "Gun",
		Type = "Shotgun",
		Slot = 1,
		Damage = 14,
		Pellets = 9,
		PelletSpread = 4.2,
		RPM = 72,
		Modes = { "Semi" },
		Mag = 6,
		Reserve = 36,
		Velocity = 1200,
		Drop = 30,
		Pierce = 0,
		FalloffStart = 18,
		FalloffEnd = 60,
		MinDamage = 0.3,
		HipSpread = 1.0,
		AdsSpread = 0.4,
		MoveSpread = 0.6,
		Recoil = recoil(4.2, 0.9, 0, 0.32, 0.75),
		AdsTime = 0.25,
		AdsFov = 0.88,
		AdsWalk = 0.75,
		ReloadWalk = 0.75,
		Reload = { Tactical = 0.35, Empty = 0.75, Style = "Tube", PerRound = 0.55 },
		Cycle = 0.62,
		Stagger = 0.18,
		Sound = "Shot_Shotgun",
		Equip = 0.6,
		Anims = RIFLE_ANIMS,
	},
	WardenSlug = {
		Id = "WardenSlug",
		Name = "Warden 12 (slugs)",
		Model = "Warden12",
		Kind = "Gun",
		Type = "Shotgun",
		Slot = 1,
		Damage = 115,
		Pellets = 1,
		RPM = 72,
		Modes = { "Semi" },
		Mag = 6,
		Reserve = 36,
		Velocity = 1600,
		Drop = 40,
		Pierce = 2,
		PierceFalloff = 0.7,
		FalloffStart = 60,
		FalloffEnd = 200,
		MinDamage = 0.6,
		HipSpread = 1.2,
		AdsSpread = 0.15,
		MoveSpread = 0.8,
		Recoil = recoil(4.6, 0.9, 0, 0.34, 0.75),
		AdsTime = 0.25,
		AdsFov = 0.85,
		AdsWalk = 0.75,
		ReloadWalk = 0.75,
		Reload = { Tactical = 0.35, Empty = 0.75, Style = "Tube", PerRound = 0.55 },
		Cycle = 0.62,
		Stagger = 0.4,
		Sound = "Shot_Shotgun",
		Equip = 0.6,
		Anims = RIFLE_ANIMS,
	},
	L308 = {
		Id = "L308",
		Name = "L308 Bolt Rifle",
		Model = "L308",
		Kind = "Gun",
		Type = "Bolt",
		Slot = 1,
		Damage = 120,
		HeadMultiplier = 3,
		RPM = 50,
		Modes = { "Semi" },
		Mag = 5,
		Reserve = 30,
		Velocity = 2600,
		Drop = 30,
		Pierce = 3,
		PierceFalloff = 0.85,
		FalloffStart = 400,
		FalloffEnd = 800,
		MinDamage = 0.9,
		HipSpread = 3.5,
		AdsSpread = 0,
		MoveSpread = 2.5,
		Recoil = recoil(5.5, 0.8, 0, 0.3, 0.85),
		AdsTime = 0.36,
		AdsFov = 0.32,
		Scope = true,
		AdsWalk = 0.5,
		ReloadWalk = 0.6,
		Reload = { Tactical = 2.6, Empty = 3.2, Style = "Bolt" },
		Cycle = 1.05,
		Stagger = 0.3,
		Sound = "Shot_Bolt",
		Equip = 0.7,
		Anims = RIFLE_ANIMS,
	},
	D10 = {
		Id = "D10",
		Name = "D10 Marksman Rifle",
		Model = "D10",
		Kind = "Gun",
		Type = "DMR",
		Slot = 1,
		Damage = 58,
		HeadMultiplier = 2.8,
		RPM = 300,
		Modes = { "Semi" },
		Mag = 20,
		Reserve = 100,
		Velocity = 2500,
		Drop = 30,
		Pierce = 2,
		PierceFalloff = 0.75,
		FalloffStart = 300,
		FalloffEnd = 700,
		MinDamage = 0.85,
		HipSpread = 3.0,
		AdsSpread = 0.03,
		MoveSpread = 2.0,
		Recoil = recoil(2.6, 0.5, 0.05, 0.18, 0.8),
		AdsTime = 0.32,
		AdsFov = 0.4,
		Scope = true,
		AdsWalk = 0.55,
		ReloadWalk = 0.65,
		Reload = { Tactical = 2.5, Empty = 3.1, Style = "Mag" },
		Stagger = 0.15,
		Sound = "Shot_DMR",
		Equip = 0.65,
		Anims = RIFLE_ANIMS,
	},
	Anvil = {
		Id = "Anvil",
		Name = "Anvil LMG",
		Model = "Anvil",
		Kind = "Gun",
		Type = "LMG",
		Slot = 1,
		Damage = 26,
		RPM = 700,
		Modes = { "Auto" },
		Mag = 100,
		Reserve = 300,
		Velocity = 2200,
		Drop = 30,
		Pierce = 1,
		PierceFalloff = 0.6,
		FalloffStart = 120,
		FalloffEnd = 380,
		MinDamage = 0.7,
		HipSpread = 3.0,
		AdsSpread = 0.3,
		MoveSpread = 1.6,
		Recoil = recoil(0.8, 0.46, 0.08, 0.1, 0.55),
		AdsTime = 0.42,
		AdsFov = 0.85,
		AdsWalk = 0.5,
		ReloadWalk = 0.55,
		Reload = { Tactical = 5.0, Empty = 5.8, Style = "Box" },
		Sound = "Shot_LMG",
		Equip = 0.9,
		Anims = RIFLE_ANIMS,
	},
	Knife = {
		Id = "Knife",
		Name = "Combat Knife",
		Model = "Knife",
		Kind = "Melee",
		Type = "Knife",
		Slot = 3,
		Light = { Damage = 35, Range = 6, Time = 0.38, Impact = 0.14, Arc = 70 },
		Heavy = { Damage = 75, Range = 6.5, Time = 0.85, Impact = 0.4, Arc = 50, Stagger = 0.6 },
		Equip = 0.3,
		Anims = BLADE_ANIMS,
	},
	Machete = {
		Id = "Machete",
		Name = "Machete",
		Model = "Machete",
		Kind = "Melee",
		Type = "Blade",
		Slot = 3,
		Light = { Damage = 48, Range = 7, Time = 0.46, Impact = 0.18, Arc = 90 },
		Heavy = { Damage = 100, Range = 7.5, Time = 0.95, Impact = 0.45, Arc = 80, Stagger = 0.8 },
		Equip = 0.35,
		Anims = BLADE_ANIMS,
	},
	FireAxe = {
		Id = "FireAxe",
		Name = "Fire Axe",
		Model = "FireAxe",
		Kind = "Melee",
		Type = "Axe",
		Slot = 1,
		Light = { Damage = 65, Range = 8, Time = 0.62, Impact = 0.22, Arc = 100 },
		Heavy = { Damage = 150, Range = 8.5, Time = 1.1, Impact = 0.55, Arc = 90, Stagger = 1.2 },
		Equip = 0.5,
		Anims = {
			Hold = "Vanguard_Hold",
			Light = { "Vanguard_Swing1", "Vanguard_Swing2" },
			Heavy = "Vanguard_Swing3",
		},
	},

	-----------------------------------------------------------------------------------------------
	-- The heroes' weapons (docs/FANTASY.md)

	-- Every hero who can't fight while downed with their own weapon carries one.
	Flintlock = {
		Id = "Flintlock",
		Name = "Flintlock Pistol",
		Model = "Hero_Flintlock",
		Kind = "Gun",
		Type = "Pistol",
		Slot = 2,
		Projectile = "Ball",
		Damage = 72,
		RPM = 300,
		Modes = { "Semi" },
		Mag = 1,
		Reserve = 20,
		Velocity = 900,
		Drop = 45,
		Pierce = 1,
		PierceFalloff = 0.6,
		FalloffStart = 50,
		FalloffEnd = 150,
		MinDamage = 0.55,
		HipSpread = 1.8,
		AdsSpread = 0.35,
		MoveSpread = 1.0,
		Recoil = recoil(3.2, 0.8, 0, 0.18, 0.75),
		AdsTime = 0.18,
		AdsFov = 0.88,
		AdsWalk = 0.85,
		ReloadWalk = 0.8,
		Reload = { Tactical = 1.35, Empty = 1.35, Style = "Powder" },
		AutoReload = true,
		Stagger = 0.15,
		Sound = "Flintlock_Shot",
		Equip = 0.35,
		Anims = PISTOL_ANIMS,
		View = { Hip = Vector3.new(0.38, -0.55, -1.55), EyeRelief = 1.6 },
	},
	-- The Gunslinger: a pistol in each hand, fired hand over hand (right first), reloaded by the pair.
	TwinFlintlocks = {
		Id = "TwinFlintlocks",
		Name = "Twin Flintlocks",
		Model = "Hero_Flintlock",
		OffHand = "Hero_Flintlock",
		Kind = "Gun",
		Type = "Twin",
		Slot = 1,
		Projectile = "Ball",
		Damage = 58,
		RPM = 450,
		Modes = { "Semi" },
		Mag = 2,
		Reserve = 72,
		Velocity = 1000,
		Drop = 40,
		Pierce = 1,
		PierceFalloff = 0.65,
		FalloffStart = 60,
		FalloffEnd = 170,
		MinDamage = 0.6,
		HipSpread = 1.5,
		AdsSpread = 0.3,
		MoveSpread = 0.9,
		Recoil = recoil(2.6, 0.7, 0, 0.16, 0.8),
		AdsTime = 0.2,
		AdsFov = 0.9,
		AdsWalk = 0.85,
		ReloadWalk = 0.75,
		Reload = { Tactical = 1.2, Empty = 1.2, Style = "Pair" },
		AutoReload = true,
		Stagger = 0.12,
		Sound = "Flintlock_Shot",
		Equip = 0.45,
		Anims = TWIN_ANIMS,
		View = { Hip = Vector3.new(0.42, -0.58, -1.5), EyeRelief = 1.6 },
	},
	-- The Cleric: one bolt, a slow reload; bolts that strike a squadmate heal them.
	HandCrossbow = {
		Id = "HandCrossbow",
		Name = "Hand Crossbow",
		Model = "Hero_HandCrossbow",
		Kind = "Gun",
		Type = "Crossbow",
		Slot = 1,
		Projectile = "Bolt",
		Damage = 110,
		RPM = 200,
		Modes = { "Semi" },
		Mag = 1,
		Reserve = 36,
		Velocity = 650,
		Drop = 45,
		Pierce = 1,
		PierceFalloff = 0.7,
		FalloffStart = 80,
		FalloffEnd = 200,
		MinDamage = 0.7,
		HipSpread = 1.3,
		AdsSpread = 0.12,
		MoveSpread = 0.9,
		Recoil = recoil(1.6, 0.35, 0, 0.1, 0.85),
		AdsTime = 0.22,
		AdsFov = 0.82,
		AdsWalk = 0.8,
		ReloadWalk = 0.75,
		Reload = { Tactical = 0.95, Empty = 0.95, Style = "Crossbow" },
		AutoReload = true,
		HealAllies = 16,
		Stagger = 0.25,
		Sound = "Crossbow_Shot",
		Equip = 0.4,
		Anims = CROSSBOW_ANIMS,
		View = { Hip = Vector3.new(0.4, -0.56, -1.5), EyeRelief = 1.45 },
	},
	-- The Ranger: hold to draw, release to loose. Full draw in 0.6 s.
	Longbow = {
		Id = "Longbow",
		Name = "Longbow",
		Model = "Hero_Longbow",
		Hand = "LeftHand",
		Arrow = "Hero_Arrow",
		Kind = "Bow",
		Type = "Bow",
		Slot = 1,
		Projectile = "Arrow",
		Damage = 135,
		Quiver = 40,
		Velocity = 480,
		Drop = 60,
		Pierce = 1,
		PierceFalloff = 0.75,
		HipSpread = 1.6,
		AdsSpread = 0.12,
		MoveSpread = 1.2,
		Recoil = recoil(0.8, 0.2, 0, 0.05, 0.9),
		AdsTime = 0.25,
		AdsFov = 0.82,
		AdsWalk = 0.7,
		Draw = { Time = 0.6, Min = 0.2, MinDamage = 0.25, MinSpeed = 0.4, Overhold = 2.5, Nock = 0.3 },
		Stagger = 0.2,
		Sound = "Bow_Release",
		Equip = 0.5,
		Anims = BOW_ANIMS,
	},
	-- The Arcanist: rapid arcane bolts from a mana pool; hold RMB to charge a bolt that bursts.
	RuneStaff = {
		Id = "RuneStaff",
		Name = "Rune Staff",
		Model = "Hero_RuneStaff",
		Kind = "Staff",
		Type = "Staff",
		Slot = 1,
		Projectile = "Arcane",
		Damage = 26,
		HeadMultiplier = 2,
		RPM = 420,
		Modes = { "Auto" },
		Velocity = 700,
		Drop = 0,
		Pierce = 0,
		FalloffStart = 80,
		FalloffEnd = 220,
		MinDamage = 0.6,
		HipSpread = 1.4,
		AdsSpread = 0.4,
		MoveSpread = 0.6,
		Recoil = recoil(0.35, 0.15, 0, 0.04, 0.7),
		AdsTime = 0.3,
		AdsFov = 0.9,
		AdsWalk = 0.75,
		Mana = { Max = 100, Cost = 5, Regen = 20, IdleRegen = 34, Delay = 0.6 },
		Charge = { Time = 0.8, Cost = 30, Damage = 110, Radius = 9, Blast = 80, Speed = 360, Stagger = 0.8 },
		Sound = "Staff_Bolt",
		Equip = 0.5,
		Anims = STAFF_ANIMS,
	},
	-- The Breaker: a two-handed buster sword. Wide light swings that cleave several, an overhead heavy that
	-- staggers.
	BusterSword = {
		Id = "BusterSword",
		Name = "Buster Sword",
		Model = "Hero_BusterSword",
		Kind = "Melee",
		Type = "Greatsword",
		Slot = 1,
		Light = { Damage = 66, Range = 9, Time = 0.7, Impact = 0.3, Arc = 150, Targets = 4 },
		Heavy = { Damage = 165, Range = 9.5, Time = 1.15, Impact = 0.58, Arc = 70, Stagger = 1.5, Targets = 3 },
		Equip = 0.6,
		Anims = GREATSWORD_ANIMS,
	},
	-- The Knight: an arming sword with a kite shield on the left arm. The heavy is a shield bash.
	ArmingSword = {
		Id = "ArmingSword",
		Name = "Arming Sword and Shield",
		Model = "Hero_ArmingSword",
		OffHand = "Hero_KiteShield",
		Kind = "Melee",
		Type = "Sword",
		Slot = 1,
		Light = { Damage = 48, Range = 7.5, Time = 0.42, Impact = 0.17, Arc = 100, Targets = 2 },
		Heavy = { Damage = 38, Range = 6.5, Time = 0.8, Impact = 0.24, Arc = 110, Stagger = 1.2, Knockback = 40, Targets = 4 },
		Shield = { Resist = 0.12, Arc = 140, Parry = 0.3 },
		Equip = 0.5,
		Anims = SWORD_ANIMS,
	},
	Mace = {
		Id = "Mace",
		Name = "Flanged Mace",
		Model = "Hero_Mace",
		Kind = "Melee",
		Type = "Mace",
		Slot = 3,
		Light = { Damage = 55, Range = 7, Time = 0.55, Impact = 0.22, Arc = 80, Targets = 2 },
		Heavy = { Damage = 120, Range = 7.5, Time = 1.0, Impact = 0.48, Arc = 70, Stagger = 1.0, Targets = 2 },
		Equip = 0.4,
		Anims = MACE_ANIMS,
	},
	HuntingKnife = {
		Id = "HuntingKnife",
		Name = "Hunting Knife",
		Model = "Hero_HuntingKnife",
		Kind = "Melee",
		Type = "Knife",
		Slot = 3,
		Light = { Damage = 38, Range = 6, Time = 0.36, Impact = 0.14, Arc = 70, Targets = 1 },
		Heavy = { Damage = 80, Range = 6.5, Time = 0.8, Impact = 0.38, Arc = 50, Stagger = 0.6, Targets = 1 },
		Equip = 0.3,
		Anims = BLADE_ANIMS,
	},
}

-- Signature weapons (act III): stronger versions of each class's primary.
local function variant(base: string, id: string, name: string, changes: { [string]: any }): Weapon
	local copy = table.clone(Weapons[base]) :: any
	copy.Id = id
	copy.Name = name
	for key, value in changes do
		copy[key] = value
	end
	return copy
end

Weapons.R7Custom = variant("R7", "R7Custom", "R7 Custom", { Mag = 45, Reserve = 225, AdsFov = 0.75, AdsSpread = 0.06, Damage = 33 })
Weapons.VesperLifeline = variant("Vesper", "VesperLifeline", "Vesper Lifeline", { HealAllies = 6, Damage = 19, Mag = 40, Reserve = 240 })
Weapons.AnvilBelt = variant("Anvil", "AnvilBelt", "Anvil Long Belt", { Mag = 150, Reserve = 450, Damage = 28 })
Weapons.FireAxeCleaver = variant("FireAxe", "FireAxeCleaver", "Cleaver Axe", {
	Heavy = { Damage = 175, Range = 9, Time = 1.05, Impact = 0.5, Arc = 160, Stagger = 1.4, Cleave = true },
})

-- The heroes' level-3 alternatives (the same model, another balance) and act-III signatures.
Weapons.Ironbreaker = variant("BusterSword", "Ironbreaker", "Ironbreaker", {
	Light = { Damage = 80, Range = 9, Time = 0.85, Impact = 0.36, Arc = 130, Targets = 3 },
	Heavy = { Damage = 205, Range = 9.5, Time = 1.3, Impact = 0.65, Arc = 70, Stagger = 2, Targets = 4 },
})
Weapons.CleaverOfTheFallen = variant("BusterSword", "CleaverOfTheFallen", "Cleaver of the Fallen", {
	Light = { Damage = 80, Range = 9.5, Time = 0.66, Impact = 0.28, Arc = 160, Targets = 5 },
	Heavy = { Damage = 210, Range = 10, Time = 1.1, Impact = 0.55, Arc = 80, Stagger = 1.8, Targets = 4, Cleave = true },
})
Weapons.Warbow = variant("Longbow", "Warbow", "Warbow", {
	Damage = 170,
	Velocity = 520,
	Pierce = 2,
	Draw = { Time = 0.8, Min = 0.2, MinDamage = 0.25, MinSpeed = 0.4, Overhold = 2, Nock = 0.35 },
})
Weapons.Heartseeker = variant("Longbow", "Heartseeker", "Heartseeker", {
	Damage = 160,
	Velocity = 540,
	Pierce = 2,
	Quiver = 50,
	Draw = { Time = 0.5, Min = 0.2, MinDamage = 0.3, MinSpeed = 0.45, Overhold = 3, Nock = 0.25 },
})
Weapons.Oathblade = variant("ArmingSword", "Oathblade", "Oathblade and Shield", {
	Light = { Damage = 60, Range = 8, Time = 0.52, Impact = 0.2, Arc = 100, Targets = 2 },
})
Weapons.Dawnguard = variant("ArmingSword", "Dawnguard", "Dawnguard Sword and Shield", {
	Light = { Damage = 58, Range = 8, Time = 0.4, Impact = 0.16, Arc = 110, Targets = 3 },
	Heavy = { Damage = 60, Range = 7, Time = 0.75, Impact = 0.22, Arc = 120, Stagger = 1.5, Knockback = 50, Targets = 5 },
	Shield = { Resist = 0.05, Arc = 160, Parry = 0.4 },
})
Weapons.ThornwoodStaff = variant("RuneStaff", "ThornwoodStaff", "Thornwood Staff", {
	Damage = 35,
	RPM = 300,
	Velocity = 600,
	Mana = { Max = 100, Cost = 6, Regen = 20, IdleRegen = 34, Delay = 0.6 },
})
Weapons.StarwroughtStaff = variant("RuneStaff", "StarwroughtStaff", "Starwrought Staff", {
	Damage = 30,
	RPM = 460,
	Pierce = 1,
	PierceFalloff = 0.7,
	Mana = { Max = 130, Cost = 5, Regen = 24, IdleRegen = 40, Delay = 0.5 },
	Charge = { Time = 0.7, Cost = 30, Damage = 140, Radius = 11, Blast = 100, Speed = 380, Stagger = 1 },
})
Weapons.RepeatingCrossbow = variant("HandCrossbow", "RepeatingCrossbow", "Repeating Crossbow", {
	Damage = 64,
	RPM = 260,
	Mag = 4,
	Reserve = 48,
	HealAllies = 10,
	Reload = { Tactical = 1.8, Empty = 1.8, Style = "Crossbow" },
})
Weapons.Dawnbringer = variant("HandCrossbow", "Dawnbringer", "Dawnbringer", {
	Damage = 130,
	Pierce = 2,
	HealAllies = 26,
	Reload = { Tactical = 0.85, Empty = 0.85, Style = "Crossbow" },
})
Weapons.Duellers = variant("TwinFlintlocks", "Duellers", "Duelling Pair", {
	Damage = 70,
	RPM = 380,
	Pierce = 2,
	Reload = { Tactical = 1.35, Empty = 1.35, Style = "Pair" },
})
Weapons.Thunderers = variant("TwinFlintlocks", "Thunderers", "Thunderers", {
	Damage = 66,
	Reserve = 96,
	Pierce = 2,
	Reload = { Tactical = 1.0, Empty = 1.0, Style = "Pair" },
})

-- The weapons the supply drop sells to anyone as a new primary: none any more. Heroes keep their kit (the
-- cache still sells arrows and shot, medicine, armour and throwables).
Weapons.ShopPrimaries = {}

function Weapons.get(id: any): Weapon?
	if typeof(id) ~= "string" then
		return nil
	end
	local weapon = (Weapons :: any)[id]
	return if typeof(weapon) == "table" and weapon.Id == id then weapon else nil
end

-- Whether a weapon shoots (guns, bows, staffs) rather than swings.
function Weapons.isRanged(weapon: any): boolean
	return weapon ~= nil and (weapon.Kind == "Gun" or weapon.Kind == "Bow" or weapon.Kind == "Staff")
end

-- The slot a downed squad member fights from: the sidearm, or a primary gun that works lying down (the
-- Cleric's crossbow, the Gunslinger's pistols). `slots` holds the weapon id in each slot.
function Weapons.downedSlot(slots: { [number]: string? }): number?
	for _, slot in { 2, 1 } do
		local weapon = Weapons.get(slots[slot])
		if weapon and weapon.Kind == "Gun" then
			return slot
		end
	end
	return nil
end

-- Bows: the share of damage and of arrow speed for a draw of `draw` (0-1).
function Weapons.drawScale(weapon: any, draw: number): (number, number)
	local d = weapon and weapon.Draw
	if not d then
		return 1, 1
	end
	local a = math.clamp((draw - d.Min) / math.max(0.01, 1 - d.Min), 0, 1)
	return d.MinDamage + (1 - d.MinDamage) * a, d.MinSpeed + (1 - d.MinSpeed) * a
end

return Weapons
