-- Playable heroes. Animation names match docs/ASSET_CONTRACT.md.
-- Impact / Release times are seconds after the animation starts.

export type Ability = { [string]: any }

local Heroes = {}

Heroes.Order = { "Vanguard", "Commando", "Ravager" }

Heroes.Vanguard = {
	DisplayName = "Vanguard",
	Role = "Frontline tank",
	Description = "Plasma buster sword in heavy armour. Holds a gate alone and shrugs off hits.",
	Color = Color3.fromRGB(255, 150, 60),
	MaxHealth = 260,
	MaxShield = 120,
	WalkSpeed = 15,
	Weapons = {
		{ Model = "PlasmaBuster", Hand = "RightHand" },
	},
	Heavy = { Anim = "Vanguard_Heavy", Impact = 0.55, Damage = 110, Range = 11.5, Arc = 110, Recover = 0.95, Knockback = 65, Stamina = 32 },
	HoldAnim = "Vanguard_Hold",
	Primary = {
		Type = "Melee",
		Label = "Sword combo",
		SwingSound = "Slash",
		ComboReset = 1.0,
		Combo = {
			{ Anim = "Vanguard_Swing1", Impact = 0.2, Damage = 32, Range = 10, Arc = 150, Recover = 0.5, Stamina = 14 },
			{ Anim = "Vanguard_Swing2", Impact = 0.2, Damage = 32, Range = 10, Arc = 150, Recover = 0.5, Stamina = 14 },
			{ Anim = "Vanguard_Swing3", Impact = 0.35, Damage = 58, Range = 11, Arc = 90, Recover = 0.7, Knockback = 35, Stamina = 20 },
		},
	},
	Abilities = {
		Q = {
			Name = "Ground Slam",
			Kind = "Slam",
			Description = "Smash the ground, damaging and knocking back zombies around you.",
			Cooldown = 9,
			Anim = "Vanguard_Slam",
			Impact = 0.5,
			Damage = 85,
			Radius = 15,
			Knockback = 70,
			Lock = 0.85,
		},
		E = {
			Name = "Cyclone",
			Kind = "Spin",
			Description = "Spin with the sword held out, hitting everything around you.",
			Cooldown = 12,
			Anim = "Vanguard_Spin",
			Duration = 2.4,
			Tick = 0.3,
			Damage = 20,
			Radius = 10,
			SpeedBonus = 2,
		},
		F = {
			Name = "Iron Guard",
			Kind = "Guard",
			Description = "Raise the sword as a shield: take 70% less damage and draw zombies to you.",
			Cooldown = 16,
			Anim = "Vanguard_Guard",
			Duration = 4,
			DamageReduction = 0.7,
			TauntRadius = 30,
		},
	},
}

Heroes.Commando = {
	DisplayName = "Commando",
	Role = "Rifleman",
	Description = "AR-7 assault rifle: aim down sights for accuracy, control the recoil, watch your reserve ammo.",
	Color = Color3.fromRGB(60, 210, 200),
	MaxHealth = 160,
	MaxShield = 80,
	WalkSpeed = 17,
	Weapons = {
		{ Model = "AssaultRifle", Hand = "RightHand" },
	},
	HoldAnim = "Commando_Hold",
	Primary = {
		Type = "Gun",
		Label = "AR-7 Rifle",
		FireRate = 10, -- rounds per second (600 RPM)
		Damage = 24, -- up to FalloffStart studs
		MinDamage = 15, -- from FalloffEnd studs
		FalloffStart = 60,
		FalloffEnd = 180,
		HeadshotMultiplier = 1.8,
		Range = 400,
		HipSpread = 2.4, -- degrees
		AdsSpread = 0.25,
		MoveSpread = 1.2, -- extra degrees while moving
		MagSize = 30,
		ReserveAmmo = 210,
		ReloadTime = 2.2, -- with a round still chambered (+1 in the magazine)
		EmptyReloadTime = 2.8,
		-- Degrees of kick per shot; the view springs back at Recovery per second.
		Recoil = { Vertical = 0.32, Horizontal = 0.1, AdsMultiplier = 0.6, Recovery = 14 },
		AdsFov = 46,
		AdsSpeedMultiplier = 0.6,
		AdsAnim = "Commando_ADS",
		SprintAnim = "Commando_Sprint",
		ReloadAnim = "Commando_Reload",
		FireAnims = { "Commando_Fire", "Commando_Fire" },
	},
	Abilities = {
		Q = {
			Name = "Frag Grenade",
			Kind = "Grenade",
			Description = "Throw a grenade that explodes on impact.",
			Cooldown = 9,
			Anim = "Gunslinger_Throw",
			Release = 0.3,
			Damage = 100,
			Radius = 13,
			Speed = 75,
			Lock = 0.5,
		},
		E = {
			Name = "Stim Shot",
			Kind = "Stim",
			Description = "Heal 35% of your health and move faster for 4 seconds.",
			Cooldown = 15,
			Anim = "Commando_Stim",
			Heal = 0.35,
			SpeedBonus = 4,
			Duration = 4,
			Impact = 0.3,
			Lock = 0.5,
		},
		F = {
			Name = "Dead Eye",
			Kind = "Overdrive",
			Description = "For 6 seconds: 50% faster fire, no recoil and no reloading.",
			Cooldown = 20,
			Duration = 6,
			FireRateMultiplier = 1.5,
		},
	},
}

Heroes.Ravager = {
	DisplayName = "Ravager",
	Role = "Brawler",
	Description = "Twin arc axes. Fast chops, throws an axe through lines of zombies, heals by fighting.",
	Color = Color3.fromRGB(235, 80, 70),
	MaxHealth = 200,
	MaxShield = 90,
	WalkSpeed = 17,
	Weapons = {
		{ Model = "ArcAxe", Hand = "RightHand" },
		{ Model = "ArcAxe", Hand = "LeftHand" },
	},
	Heavy = { Anim = "Ravager_Heavy", Impact = 0.45, Damage = 80, Range = 9.5, Arc = 120, Recover = 0.85, Knockback = 45, Stamina = 28 },
	HoldAnim = "Ravager_Hold",
	Primary = {
		Type = "Melee",
		Label = "Axe chops",
		SwingSound = "AxeSwing",
		ComboReset = 0.8,
		Combo = {
			{ Anim = "Ravager_Chop1", Impact = 0.15, Damage = 24, Range = 8.5, Arc = 120, Recover = 0.36, Stamina = 11 },
			{ Anim = "Ravager_Chop2", Impact = 0.15, Damage = 24, Range = 8.5, Arc = 120, Recover = 0.36, Stamina = 11 },
		},
	},
	Abilities = {
		Q = {
			Name = "Axe Throw",
			Kind = "AxeThrow",
			Description = "Hurl an axe that cuts through every zombie in a line.",
			Cooldown = 6,
			Anim = "Ravager_Throw",
			Release = 0.2,
			Damage = 65,
			Speed = 110,
			Range = 110,
			Lock = 0.4,
		},
		E = {
			Name = "Whirlwind",
			Kind = "Spin",
			Description = "Spin through the horde with both axes out.",
			Cooldown = 11,
			Anim = "Ravager_Whirlwind",
			Duration = 3,
			Tick = 0.25,
			Damage = 15,
			Radius = 9,
			SpeedBonus = 5,
		},
		F = {
			Name = "Battle Rage",
			Kind = "Rage",
			Description = "For 7 seconds: +50% damage and heal for a quarter of the damage you deal.",
			Cooldown = 20,
			Anim = "Ravager_Rage",
			Duration = 7,
			DamageMultiplier = 1.5,
			Lifesteal = 0.25,
		},
	},
}

-- Animations every hero shares.
Heroes.SharedAnims = {
	Downed = "Downed",
	Revive = "Revive",
	Victory = "Victory",
	Dodge = "Dodge_Roll",
	Flinch = "Hit_Flinch",
}

return Heroes
