-- The six classes (docs/DESIGN.md "Classes"). Weapons are ids in Config.Weapons, throwables and
-- medical items ids in Config.Items. Stats multiply the player's base stats (see Config.Perks for the
-- stat names).

export type Ability = {
	Id: string,
	Name: string,
	Description: string,
	Cooldown: number,
	Icon: string,
	Kind: "Throw" | "SelfBuff" | "ThrowHeal" | "Deploy" | "Mine" | "ThrowMark" | "Cone" | "Aura",
	Item: string?, -- thrown item (Config.Items)
	Prop: string?, -- deployed model (docs/ASSETS.md)
	Anim: string?,
	Params: { [string]: any },
}

export type Class = {
	Id: string,
	Name: string,
	Role: string,
	Description: string,
	Color: Color3,
	Kit: string,
	Portrait: string,
	Primary: string,
	AltPrimary: string, -- unlocked at class level 3
	Signature: string, -- act III
	Sidearm: string,
	Melee: string?,
	Abilities: { Q: Ability, F: Ability },
	Innate: { Name: string, Description: string, Stats: { [string]: number } },
	SignaturePerk: string, -- act V (Config.Perks id)
	StartItems: { [string]: number },
}

local Classes: { [string]: any } = {}

Classes.Order = { "Rifleman", "Medic", "Scout", "Breacher", "Gunner", "Vanguard" }

Classes.Rifleman = {
	Id = "Rifleman",
	Name = "Rifleman",
	Role = "All-rounder",
	Description = "A reliable rifle, a frag for the crowd and a shot of adrenaline when it goes wrong.",
	Color = Color3.fromRGB(150, 170, 110),
	Kit = "Kit_Rifleman",
	Portrait = "Portrait_Rifleman",
	Primary = "R7",
	AltPrimary = "C5",
	Signature = "R7Custom",
	Sidearm = "P9",
	Melee = "Knife",
	Abilities = {
		Q = {
			Id = "FragGrenade",
			Name = "Frag Grenade",
			Description = "Cook and throw a grenade that shreds everything near it.",
			Cooldown = 18,
			Icon = "Ability_FragGrenade",
			Kind = "Throw",
			Item = "Frag",
			Anim = "Gunslinger_Throw",
			Params = {},
		},
		F = {
			Id = "AdrenalShot",
			Name = "Adrenal Shot",
			Description = "Jab yourself: +25 health over 5 s, 15% faster for 8 s, shakes off concussion.",
			Cooldown = 35,
			Icon = "Ability_AdrenalShot",
			Kind = "SelfBuff",
			Anim = "Use_Syringe",
			Params = { HealOverTime = 25, HealTime = 5, Speed = 1.15, Duration = 8 },
		},
	},
	Innate = {
		Name = "Combat Load",
		Description = "+20% reserve ammo, reloads 15% faster.",
		Stats = { ReserveAmmo = 1.2, ReloadSpeed = 1.15 },
	},
	SignaturePerk = "Sig_Rifleman",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Medic = {
	Id = "Medic",
	Name = "Field Medic",
	Role = "Support",
	Description = "Keeps the squad standing: throws heals, plants a trauma station and revives twice as fast.",
	Color = Color3.fromRGB(120, 210, 150),
	Kit = "Kit_Medic",
	Portrait = "Portrait_Medic",
	Primary = "Vesper",
	AltPrimary = "C5",
	Signature = "VesperLifeline",
	Sidearm = "P9",
	Melee = "Knife",
	Abilities = {
		Q = {
			Id = "MedPack",
			Name = "Med Pack",
			Description = "Throw a med pack: everyone near it heals 40 over 5 s and stops bleeding.",
			Cooldown = 20,
			Icon = "Ability_MedPack",
			Kind = "ThrowHeal",
			Prop = "MedPack",
			Anim = "Gunslinger_Throw",
			Params = { Heal = 40, Time = 5, Radius = 12 },
		},
		F = {
			Id = "TraumaStation",
			Name = "Trauma Station",
			Description = "Set down a station for 20 s: 4 health a second to everyone near it, mends fractures.",
			Cooldown = 45,
			Icon = "Ability_TraumaStation",
			Kind = "Deploy",
			Prop = "TraumaStation",
			Anim = "Deploy_Crouch",
			Params = { Duration = 20, HealPerSecond = 4, Radius = 14 },
		},
	},
	Innate = {
		Name = "Triage",
		Description = "Revives twice as fast; revived teammates get up with 25 more health.",
		Stats = { ReviveSpeed = 2, ReviveBonus = 25 },
	},
	SignaturePerk = "Sig_Medic",
	StartItems = { Bandage = 3, TraumaPad = 2, Splint = 1 },
}

Classes.Scout = {
	Id = "Scout",
	Name = "Scout",
	Role = "Precision",
	Description = "One shot, one kill: a bolt rifle that punches through lines, tripwires and a marking flare.",
	Color = Color3.fromRGB(120, 140, 100),
	Kit = "Kit_Scout",
	Portrait = "Portrait_Scout",
	Primary = "L308",
	AltPrimary = "D10",
	Signature = "D10",
	Sidearm = "P9",
	Melee = "Machete",
	Abilities = {
		Q = {
			Id = "Tripwire",
			Name = "Tripwire Mine",
			Description = "Plant a mine that blows when the infected walk into it. Up to 3 at once.",
			Cooldown = 12,
			Icon = "Ability_Tripwire",
			Kind = "Mine",
			Prop = "Tripwire",
			Anim = "Deploy_Crouch",
			Params = { Max = 3, Damage = 320, Radius = 12, Trigger = 6 },
		},
		F = {
			Id = "Flare",
			Name = "Marking Flare",
			Description = "Throw a flare: infected near it are outlined and take 25% more damage for 10 s.",
			Cooldown = 30,
			Icon = "Ability_Flare",
			Kind = "ThrowMark",
			Prop = "Flare",
			Anim = "Gunslinger_Throw",
			Params = { Radius = 26, Duration = 10 },
		},
	},
	Innate = {
		Name = "Steady Eye",
		Description = "Headshots deal 30% more. Hold Shift while aiming to hold your breath.",
		Stats = { HeadshotDamage = 1.3 },
	},
	SignaturePerk = "Sig_Scout",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Breacher = {
	Id = "Breacher",
	Name = "Breacher",
	Role = "Close quarters",
	Description = "Holds the doorway: a pump shotgun that staggers, pipe bombs and a flashbang.",
	Color = Color3.fromRGB(120, 120, 130),
	Kit = "Kit_Breacher",
	Portrait = "Portrait_Breacher",
	Primary = "Warden12",
	AltPrimary = "Vesper",
	Signature = "WardenSlug",
	Sidearm = "P9",
	Melee = "Machete",
	Abilities = {
		Q = {
			Id = "PipeBomb",
			Name = "Pipe Bomb",
			Description = "A short-fused pipe bomb that sticks where it lands.",
			Cooldown = 18,
			Icon = "Ability_PipeBomb",
			Kind = "Throw",
			Item = "PipeBomb",
			Anim = "Gunslinger_Throw",
			Params = {},
		},
		F = {
			Id = "Flashbang",
			Name = "Flashbang",
			Description = "Stuns the infected near it for 3 s and cancels their attacks.",
			Cooldown = 22,
			Icon = "Ability_Flashbang",
			Kind = "Throw",
			Item = "Flashbang",
			Anim = "Gunslinger_Throw",
			Params = {},
		},
	},
	Innate = {
		Name = "Doorkeeper",
		Description = "Takes 20% less damage from claws and bites. Shotgun hits stagger.",
		Stats = { MeleeResist = 0.8, StaggerPower = 1.5 },
	},
	SignaturePerk = "Sig_Breacher",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Gunner = {
	Id = "Gunner",
	Name = "Gunner",
	Role = "Suppression",
	Description = "A hundred rounds before reloading, an ammo crate for the squad and a sandbag wall.",
	Color = Color3.fromRGB(170, 145, 100),
	Kit = "Kit_Gunner",
	Portrait = "Portrait_Gunner",
	Primary = "Anvil",
	AltPrimary = "R7",
	Signature = "AnvilBelt",
	Sidearm = "P9",
	Melee = "Knife",
	Abilities = {
		Q = {
			Id = "AmmoCrate",
			Name = "Ammo Crate",
			Description = "Drop a crate that refills each teammate's reserve ammo once.",
			Cooldown = 60,
			Icon = "Ability_AmmoCrate",
			Kind = "Deploy",
			Prop = "AmmoCrate",
			Anim = "Deploy_Crouch",
			Params = { Duration = 40, Radius = 9 },
		},
		F = {
			Id = "SandbagWall",
			Name = "Sandbag Wall",
			Description = "Build a sandbag wall the infected have to tear down before they get through.",
			Cooldown = 40,
			Icon = "Ability_SandbagWall",
			Kind = "Deploy",
			Prop = "SandbagWall",
			Anim = "Deploy_Crouch",
			Params = { Duration = 45, Health = 900 },
		},
	},
	Innate = {
		Name = "Anchor",
		Description = "No slowdown while firing, 40% tighter hip fire, +25 max health.",
		Stats = { HipSpread = 0.6, MaxHealth = 25, FireWalk = 1 },
	},
	SignaturePerk = "Sig_Gunner",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Vanguard = {
	Id = "Vanguard",
	Name = "Vanguard",
	Role = "Melee front line",
	Description = "Wades in with a fire axe: kicks the horde back, parries claws and rallies the squad.",
	Color = Color3.fromRGB(200, 170, 60),
	Kit = "Kit_Vanguard",
	Portrait = "Portrait_Vanguard",
	Primary = "FireAxe",
	AltPrimary = "Warden12",
	Signature = "FireAxeCleaver",
	Sidearm = "P9",
	Melee = nil,
	Abilities = {
		Q = {
			Id = "Shove",
			Name = "Shove Kick",
			Description = "Kick everything in front of you back and stagger it.",
			Cooldown = 6,
			Icon = "Ability_Shove",
			Kind = "Cone",
			Anim = "Shove_Kick",
			Params = { Range = 10, Arc = 100, Knockback = 45, Stun = 1.2, Damage = 20, Impact = 0.25 },
		},
		F = {
			Id = "Rally",
			Name = "Rally",
			Description = "Teammates near you heal 20 and take 20% less damage for 8 s.",
			Cooldown = 40,
			Icon = "Ability_Rally",
			Kind = "Aura",
			Anim = "Rally_Shout",
			Params = { Radius = 25, Heal = 20, Resist = 0.8, Duration = 8 },
		},
	},
	Innate = {
		Name = "Stalwart",
		Description = "+40 max health, melee kills heal 4, a wider parry window.",
		Stats = { MaxHealth = 40, MeleeKillHeal = 4, ParryWindow = 1.5 },
	},
	SignaturePerk = "Sig_Vanguard",
	StartItems = { Bandage = 3, TraumaPad = 1 },
}

function Classes.get(id: any): Class?
	if typeof(id) == "string" and table.find(Classes.Order, id) then
		return Classes[id]
	end
	return nil
end

return Classes
