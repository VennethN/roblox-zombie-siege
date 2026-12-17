-- The six heroes (docs/FANTASY.md "Heroes", docs/DESIGN.md "Heroes"). Each hero has a fixed weapon set and
-- fixed skills (Q and F); power cards (Config.Perks) add to them. Weapons are ids in Config.Weapons,
-- throwables and medical items ids in Config.Items. Stats multiply the hero's base stats (see Config.Perks
-- for the stat names).
--
-- Internal ids are the heroes' names. The old class ids (Vanguard, Scout, Breacher, Gunner, Medic,
-- Rifleman) still resolve through Classes.Legacy, so old saves, teleport data and tests keep working:
-- Classes.get("Vanguard") is the Breaker. Store Classes.resolve(id) (or the hero's .Id), never the raw id.
--
-- Ability kinds (AbilityService): Throw (a thrown item), SelfBuff (timed stats on yourself, optional heal
-- and taunt), ThrowHeal (a thrown glow that heals an area), Deploy (a prop that works while it stands:
-- RallyBanner, SanctuaryWard, the old TraumaStation, AmmoCrate and SandbagWall), Mine (a trap: the Snare
-- roots, the old Tripwire explodes), ThrowMark, Cone (a shove in an arc, or with Params.Width a shockwave
-- line), Aura, and the new Dash (a short rush that knocks back), Barrage (arrows raining on a spot), Nova (a
-- ring round you) and Bolt (a fast spell projectile that bursts).

export type Ability = {
	Id: string,
	Name: string,
	Description: string,
	Cooldown: number,
	Icon: string,
	Kind: "Throw" | "SelfBuff" | "ThrowHeal" | "Deploy" | "Mine" | "ThrowMark" | "Cone" | "Aura" | "Dash" | "Barrage" | "Nova" | "Bolt",
	Item: string?, -- thrown item (Config.Items)
	Prop: string?, -- deployed or thrown model (docs/ASSETS.md; part-built stand-ins in AssetLoader)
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
	AltPrimary: string, -- unlocked at hero level 3 (a variant of the same weapon)
	Signature: string, -- act III
	Sidearm: string?, -- slot 2; heroes whose primary fires while downed (crossbow, twin pistols) have none
	Melee: string?, -- slot 3
	Abilities: { Q: Ability, F: Ability },
	Innate: { Name: string, Description: string, Stats: { [string]: number } },
	SignaturePerk: string, -- act V (Config.Perks id)
	StartItems: { [string]: number },
}

local Classes: { [string]: any } = {}

Classes.Order = { "Breaker", "Ranger", "Knight", "Arcanist", "Cleric", "Gunslinger" }

-- Old class id → hero id.
Classes.Legacy = {
	Vanguard = "Breaker",
	Scout = "Ranger",
	Breacher = "Knight",
	Gunner = "Arcanist",
	Medic = "Cleric",
	Rifleman = "Gunslinger",
}

Classes.Breaker = {
	Id = "Breaker",
	Name = "Breaker",
	Role = "Front line",
	Description = "A buster sword as tall as a man: cleaves the horde, splits the earth and will not be moved.",
	Color = Color3.fromRGB(196, 136, 78),
	Kit = "Kit_Breaker",
	Portrait = "Portrait_Breaker",
	Primary = "BusterSword",
	AltPrimary = "Ironbreaker",
	Signature = "CleaverOfTheFallen",
	Sidearm = "Flintlock",
	Melee = nil,
	Abilities = {
		Q = {
			Id = "Earthsplitter",
			Name = "Earthsplitter",
			Description = "Slam the blade down: a shockwave runs 26 studs ahead, wounding and staggering what it crosses.",
			Cooldown = 14,
			Icon = "Ability_Earthsplitter",
			Kind = "Cone",
			Anim = "Earth_Slam",
			Params = { Range = 26, Width = 6, Damage = 90, Stun = 1.4, Knockback = 20, Impact = 0.45 },
		},
		F = {
			Id = "Unbreakable",
			Name = "Unbreakable",
			Description = "For 6 s: half damage, nothing knocks you about, and the Hollow nearby turn on you.",
			Cooldown = 40,
			Icon = "Ability_Unbreakable",
			Kind = "SelfBuff",
			Anim = "Rally_Shout",
			Params = { Duration = 6, Buff = { DamageTaken = 0.5, Unstoppable = 1 }, Taunt = 24 },
		},
	},
	Innate = {
		Name = "Brawn",
		Description = "+40 max health; heavy swings cleave through everything in their arc.",
		Stats = { MaxHealth = 40, HeavyCleave = 1 },
	},
	SignaturePerk = "Sig_Breaker",
	StartItems = { Bandage = 3, TraumaPad = 1 },
}

Classes.Ranger = {
	Id = "Ranger",
	Name = "Ranger",
	Role = "Marksman",
	Description = "A longbow drawn to the cheek: arrows that drop and pierce, a volley from the sky and snares underfoot.",
	Color = Color3.fromRGB(118, 152, 96),
	Kit = "Kit_Ranger",
	Portrait = "Portrait_Ranger",
	Primary = "Longbow",
	AltPrimary = "Warbow",
	Signature = "Heartseeker",
	Sidearm = "Flintlock",
	Melee = "HuntingKnife",
	Abilities = {
		Q = {
			Id = "Volley",
			Name = "Volley",
			Description = "Loose a volley skywards: arrows rain on the marked spot for 3 s.",
			Cooldown = 20,
			Icon = "Ability_Volley",
			Kind = "Barrage",
			Anim = "Bow_Release",
			Params = { Radius = 10, Duration = 3, Dps = 55, Range = 90, Delay = 0.6 },
		},
		F = {
			Id = "Snare",
			Name = "Snare",
			Description = "Set a snare: the first Hollow to step in are held fast for 4 s and bleed. Up to 3 at once.",
			Cooldown = 12,
			Icon = "Ability_Snare",
			Kind = "Mine",
			Prop = "Snare",
			Anim = "Deploy_Crouch",
			Params = { Max = 3, Damage = 60, Radius = 6, Trigger = 5, Root = 4, Bleed = 18, Targets = 3 },
		},
	},
	Innate = {
		Name = "Keen Eye",
		Description = "Headshots deal 30% more; you hold a full draw twice as long before it shakes.",
		Stats = { HeadshotDamage = 1.3, DrawSteady = 2 },
	},
	SignaturePerk = "Sig_Ranger",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Knight = {
	Id = "Knight",
	Name = "Knight",
	Role = "Guardian",
	Description = "Sword and kite shield: holds the line, bashes the Hollow back, charges through them and plants a banner.",
	Color = Color3.fromRGB(146, 166, 198),
	Kit = "Kit_Knight",
	Portrait = "Portrait_Knight",
	Primary = "ArmingSword",
	AltPrimary = "Oathblade",
	Signature = "Dawnguard",
	Sidearm = "Flintlock",
	Melee = nil,
	Abilities = {
		Q = {
			Id = "ShieldCharge",
			Name = "Shield Charge",
			Description = "Rush 18 studs behind the shield, knocking the Hollow aside and staggering them.",
			Cooldown = 10,
			Icon = "Ability_ShieldCharge",
			Kind = "Dash",
			Anim = "Shield_Bash",
			Params = { Distance = 18, Time = 0.35, Width = 5, Damage = 45, Knockback = 55, Stun = 1.2 },
		},
		F = {
			Id = "RallyBanner",
			Name = "Rally Banner",
			Description = "Plant a banner for 20 s: allies near it take 25% less harm and get their stamina back.",
			Cooldown = 45,
			Icon = "Ability_RallyBanner",
			Kind = "Deploy",
			Prop = "RallyBanner",
			Anim = "Banner_Plant",
			Params = { Duration = 20, Radius = 18, Resist = 0.75, Stamina = 14 },
		},
	},
	Innate = {
		Name = "Bulwark",
		Description = "Holding the shield up costs half the stamina; claws and bites hurt 20% less.",
		Stats = { BlockCost = 0.5, MeleeResist = 0.8 },
	},
	SignaturePerk = "Sig_Knight",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Arcanist = {
	Id = "Arcanist",
	Name = "Arcanist",
	Role = "Spellcaster",
	Description = "A rune staff that never runs dry: rapid arcane bolts from a refilling well of mana, fireballs and frost.",
	Color = Color3.fromRGB(110, 190, 228),
	Kit = "Kit_Arcanist",
	Portrait = "Portrait_Arcanist",
	Primary = "RuneStaff",
	AltPrimary = "ThornwoodStaff",
	Signature = "StarwroughtStaff",
	Sidearm = "Flintlock",
	Melee = nil,
	Abilities = {
		Q = {
			Id = "Fireball",
			Name = "Fireball",
			Description = "Hurl a fireball that bursts where it lands and leaves the ground burning for 6 s.",
			Cooldown = 16,
			Icon = "Ability_Fireball",
			Kind = "Bolt",
			Prop = "Fireball",
			Anim = "Spell_Throw",
			Params = { Speed = 170, Gravity = 14, Damage = 170, Radius = 14, BurnTime = 6, BurnDps = 22, BurnRadius = 9 },
		},
		F = {
			Id = "FrostNova",
			Name = "Frost Nova",
			Description = "A ring of frost bursts round you: the Hollow within 16 studs are chilled, slowed and stopped.",
			Cooldown = 24,
			Icon = "Ability_FrostNova",
			Kind = "Nova",
			Anim = "Staff_Heavy",
			Params = { Radius = 16, Damage = 35, Slow = 0.4, SlowTime = 5, Stun = 0.8 },
		},
	},
	Innate = {
		Name = "Arcane Well",
		Description = "Mana refills 30% faster; spells come back 15% sooner.",
		Stats = { ManaRegen = 1.3, CooldownRate = 0.85 },
	},
	SignaturePerk = "Sig_Arcanist",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

Classes.Cleric = {
	Id = "Cleric",
	Name = "Cleric",
	Role = "Healer",
	Description = "Keeps the squad standing: crossbow bolts that heal friends, a mace, mending light and a sanctuary.",
	Color = Color3.fromRGB(230, 204, 128),
	Kit = "Kit_Cleric",
	Portrait = "Portrait_Cleric",
	Primary = "HandCrossbow",
	AltPrimary = "RepeatingCrossbow",
	Signature = "Dawnbringer",
	Sidearm = nil,
	Melee = "Mace",
	Abilities = {
		Q = {
			Id = "MendingLight",
			Name = "Mending Light",
			Description = "Throw a mote of light: everyone near it heals 40 over 5 s and stops bleeding.",
			Cooldown = 20,
			Icon = "Ability_MendingLight",
			Kind = "ThrowHeal",
			Prop = "MendingLight",
			Anim = "Spell_Throw",
			Params = { Heal = 40, Time = 5, Radius = 12 },
		},
		F = {
			Id = "Sanctuary",
			Name = "Sanctuary",
			Description = "Raise a ward for 20 s: 4 health a second to everyone near it, mended bones, revives twice as fast.",
			Cooldown = 45,
			Icon = "Ability_Sanctuary",
			Kind = "Deploy",
			Prop = "SanctuaryWard",
			Anim = "Banner_Plant",
			Params = { Duration = 20, HealPerSecond = 4, Radius = 14, ReviveSpeed = 2 },
		},
	},
	Innate = {
		Name = "Devotion",
		Description = "Revives twice as fast; revived allies get up with 25 more health.",
		Stats = { ReviveSpeed = 2, ReviveBonus = 25 },
	},
	SignaturePerk = "Sig_Cleric",
	StartItems = { Bandage = 3, TraumaPad = 2, Splint = 1 },
}

Classes.Gunslinger = {
	Id = "Gunslinger",
	Name = "Gunslinger",
	Role = "Gunfighter",
	Description = "Twin flintlocks fired hand over hand and reloaded by the pair; a powder bomb and a quickdraw.",
	Color = Color3.fromRGB(176, 112, 88),
	Kit = "Kit_Gunslinger",
	Portrait = "Portrait_Gunslinger",
	Primary = "TwinFlintlocks",
	AltPrimary = "Duellers",
	Signature = "Thunderers",
	Sidearm = nil,
	Melee = nil,
	Abilities = {
		Q = {
			Id = "PowderBomb",
			Name = "Powder Bomb",
			Description = "Light and throw a powder bomb that sticks where it lands and bursts after 2 s.",
			Cooldown = 18,
			Icon = "Ability_PowderBomb",
			Kind = "Throw",
			Item = "PipeBomb",
			Anim = "Gunslinger_Throw",
			Params = {},
		},
		F = {
			Id = "Quickdraw",
			Name = "Quickdraw",
			Description = "For 6 s: fire 60% faster, reload more than twice as fast, 30% less kick.",
			Cooldown = 30,
			Icon = "Ability_Quickdraw",
			Kind = "SelfBuff",
			Params = { Duration = 6, Buff = { FireRate = 1.6, ReloadSpeed = 2.2, Recoil = 0.7 } },
		},
	},
	Innate = {
		Name = "Steady Hands",
		Description = "Reloads 25% faster, 25% less recoil.",
		Stats = { ReloadSpeed = 1.25, Recoil = 0.75 },
	},
	SignaturePerk = "Sig_Gunslinger",
	StartItems = { Bandage = 2, TraumaPad = 1 },
}

-- The hero id for `id` (a hero id or an old class id), or nil.
function Classes.resolve(id: any): string?
	if typeof(id) ~= "string" then
		return nil
	end
	if table.find(Classes.Order, id) then
		return id
	end
	local hero = Classes.Legacy[id]
	return if typeof(hero) == "string" then hero else nil
end

-- The hero for `id` (a hero id or an old class id), or nil.
function Classes.get(id: any): Class?
	local hero = Classes.resolve(id)
	return if hero then Classes[hero] else nil
end

return Classes
