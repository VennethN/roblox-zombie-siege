-- Playable heroes. Animation names match docs/ASSET_CONTRACT.md.
-- Impact / Release times are seconds after the animation starts.

export type Ability = { [string]: any }

local Heroes = {}

Heroes.Order = { "Vanguard", "Gunslinger", "Ravager" }

Heroes.Vanguard = {
	DisplayName = "Vanguard",
	Role = "Frontline tank",
	Description = "Swings a huge buster sword. Holds a gate on their own and shrugs off hits.",
	Color = Color3.fromRGB(70, 140, 255),
	MaxHealth = 260,
	WalkSpeed = 15,
	Weapons = {
		{ Model = "BusterSword", Hand = "RightHand" },
	},
	HoldAnim = "Vanguard_Hold",
	Primary = {
		Type = "Melee",
		Label = "Sword combo",
		ComboReset = 1.0,
		Combo = {
			{ Anim = "Vanguard_Swing1", Impact = 0.2, Damage = 32, Range = 10, Arc = 150, Recover = 0.42 },
			{ Anim = "Vanguard_Swing2", Impact = 0.2, Damage = 32, Range = 10, Arc = 150, Recover = 0.42 },
			{ Anim = "Vanguard_Swing3", Impact = 0.35, Damage = 58, Range = 11, Arc = 90, Recover = 0.62, Knockback = 35 },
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

Heroes.Gunslinger = {
	DisplayName = "Gunslinger",
	Role = "Ranged damage",
	Description = "Dual pistols with a fast fire rate. Rolls out of trouble and clears crowds with grenades.",
	Color = Color3.fromRGB(255, 190, 60),
	MaxHealth = 150,
	WalkSpeed = 18,
	Weapons = {
		{ Model = "Pistol", Hand = "RightHand" },
		{ Model = "Pistol", Hand = "LeftHand" },
	},
	HoldAnim = "Gunslinger_Hold",
	Primary = {
		Type = "Gun",
		Label = "Dual pistols",
		FireRate = 7, -- shots per second
		Damage = 13,
		HeadshotMultiplier = 1.5,
		Range = 180,
		Spread = 1.4, -- degrees
		MagSize = 24,
		ReloadTime = 1.2,
		ReloadAnim = "Gunslinger_Reload",
		FireAnims = { "Gunslinger_FireR", "Gunslinger_FireL" },
	},
	Abilities = {
		Q = {
			Name = "Frag Grenade",
			Kind = "Grenade",
			Description = "Throw a grenade that explodes on impact.",
			Cooldown = 8,
			Anim = "Gunslinger_Throw",
			Release = 0.3,
			Damage = 95,
			Radius = 13,
			Speed = 75,
			Lock = 0.5,
		},
		E = {
			Name = "Combat Roll",
			Kind = "Roll",
			Description = "Roll forward, briefly untouchable, and reload both pistols.",
			Cooldown = 5,
			Anim = "Gunslinger_Roll",
			Distance = 24,
			Duration = 0.45,
			Invulnerable = 0.5,
		},
		F = {
			Name = "Dead Eye",
			Kind = "Overdrive",
			Description = "For 5 seconds: double fire rate and no reloading.",
			Cooldown = 18,
			Duration = 5,
			FireRateMultiplier = 2,
		},
	},
}

Heroes.Ravager = {
	DisplayName = "Ravager",
	Role = "Brawler",
	Description = "Twin battle axes. Fast chops, throws an axe through lines of zombies, heals by fighting.",
	Color = Color3.fromRGB(235, 80, 70),
	MaxHealth = 200,
	WalkSpeed = 17,
	Weapons = {
		{ Model = "BattleAxe", Hand = "RightHand" },
		{ Model = "BattleAxe", Hand = "LeftHand" },
	},
	HoldAnim = "Ravager_Hold",
	Primary = {
		Type = "Melee",
		Label = "Axe chops",
		ComboReset = 0.8,
		Combo = {
			{ Anim = "Ravager_Chop1", Impact = 0.15, Damage = 24, Range = 8.5, Arc = 120, Recover = 0.3 },
			{ Anim = "Ravager_Chop2", Impact = 0.15, Damage = 24, Range = 8.5, Arc = 120, Recover = 0.3 },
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
}

return Heroes
