-- Power cards: the draft between rounds (docs/DESIGN.md "Power cards"; internally still "perks"). About
-- thirty neutral cards, three or four per hero (Class = the hero id) and each hero's signature card.
--
-- Stats are applied by PlayerStats: names ending in nothing are multipliers (1 = no change), the ones
-- listed in Perks.Additive add to a base. Hooks are effects that need code (PerkService):
--   KillHeal(n), KillAmmo(n), KillSpeed(mult, seconds), KillExplode(chance, damage, radius),
--   Momentum(per stack, seconds, max), SecondWind(seconds), Phoenix, Tourniquet(seconds),
--   LastStand(threshold, damage, resist), ColdBlood(pause, bonus), CloseQuarters(range, bonus),
--   Executioner(threshold, bonus), Guardian(seconds, resist), Lifesteal(share), HeadshotReload(...),
--   ParryHeal(heal, stamina), ParryStun(radius, seconds), VolleyMark(seconds), ReviveCleanse, HealCleanse,
--   StationRevive(seconds), SemiBonus(mult), Suppress(mult, seconds), Crouched(damage, recoil)

export type Perk = {
	Id: string,
	Name: string,
	Stars: number, -- 1-4
	Class: string?, -- only offered to this class
	Description: string,
	Stats: { [string]: number }?,
	Hooks: { [string]: any }?,
	Signature: boolean?, -- given at act V, never drafted
}

local Perks: { [string]: any } = {}

-- Stats that add instead of multiply.
Perks.Additive = {
	MaxHealth = true,
	MaxStamina = true,
	ReviveBonus = true,
	MeleeKillHeal = true,
	Regen = true,
	ThrowableCapacity = true,
	Pellets = true,
	ExtraMines = true,
	FlareTime = true,
	FireWalk = true, -- 1 = aiming and firing don't slow you; 0 for everyone else
	Unstoppable = true, -- > 0: no knockback, no daze (Unbreakable)
	HeavyCleave = true, -- > 0: heavy swings hit everything in their arc (the Breaker)
	ManaMax = true, -- extra mana
}

Perks.Rarity = {
	[1] = { Name = "Common", Color = Color3.fromRGB(150, 175, 140) },
	[2] = { Name = "Uncommon", Color = Color3.fromRGB(110, 160, 215) },
	[3] = { Name = "Rare", Color = Color3.fromRGB(175, 125, 220) },
	[4] = { Name = "Prototype", Color = Color3.fromRGB(235, 190, 80) },
}

-- Highest star cost offered in each act.
Perks.MaxStarsByAct = { 2, 3, 4, 4, 4, 4 }

local list: { Perk } = {
	-- 1 star
	{ Id = "IronWill", Name = "Iron Will", Stars = 1, Description = "+15 max health.", Stats = { MaxHealth = 15 } },
	{ Id = "DeepPockets", Name = "Deep Pockets", Stars = 1, Description = "+25% reserve ammo.", Stats = { ReserveAmmo = 1.25 } },
	{ Id = "LightStep", Name = "Light Step", Stars = 1, Description = "+6% movement speed.", Stats = { MoveSpeed = 1.06 } },
	{ Id = "QuickHands", Name = "Quick Hands", Stars = 1, Description = "Medical items are 30% faster to use.", Stats = { MedSpeed = 1.3 } },
	{ Id = "SecondLung", Name = "Second Lung", Stars = 1, Description = "+25 max stamina.", Stats = { MaxStamina = 25 } },
	{ Id = "Scavenger", Name = "Scavenger", Stars = 1, Description = "+20% scrip from kills.", Stats = { ScripGain = 1.2 } },
	{ Id = "Tourniquet", Name = "Tourniquet", Stars = 1, Description = "Bleeding stops by itself after 5 s.", Hooks = { Tourniquet = 5 } },
	{ Id = "FieldDressing", Name = "Field Dressing", Stars = 1, Description = "Medical items heal 25% more.", Stats = { MedHealing = 1.25 } },
	{ Id = "SureFooting", Name = "Sure Footing", Stars = 1, Description = "Half fall damage; slides cost 40% less stamina.", Stats = { FallDamage = 0.5, SlideCost = 0.6 } },
	{ Id = "Padding", Name = "Padding", Stars = 1, Description = "Take 10% less damage from claws and bites.", Stats = { MeleeResist = 0.9 } },
	-- 2 stars
	{ Id = "SteadyHands", Name = "Steady Hands", Stars = 2, Description = "-20% recoil.", Stats = { Recoil = 0.8 } },
	{ Id = "FastMags", Name = "Fast Mags", Stars = 2, Description = "Reload 20% faster.", Stats = { ReloadSpeed = 1.2 } },
	{ Id = "SnapAim", Name = "Snap Aim", Stars = 2, Description = "Aim down sights 25% faster; swap weapons 25% faster.", Stats = { AdsSpeed = 1.25, EquipSpeed = 1.25 } },
	{ Id = "HollowPoints", Name = "Hollow Points", Stars = 2, Description = "+10% gun damage.", Stats = { GunDamage = 1.1 } },
	{ Id = "Headhunter", Name = "Headhunter", Stars = 2, Description = "+25% headshot damage.", Stats = { HeadshotDamage = 1.25 } },
	{ Id = "Executioner", Name = "Executioner", Stars = 2, Description = "+30% damage to infected under 30% health.", Hooks = { Executioner = { 0.3, 1.3 } } },
	{ Id = "CloseQuarters", Name = "Close Quarters", Stars = 2, Description = "+20% damage within 12 studs.", Hooks = { CloseQuarters = { 12, 1.2 } } },
	{ Id = "Marathon", Name = "Marathon", Stars = 2, Description = "Sprinting costs 35% less stamina.", Stats = { SprintCost = 0.65 } },
	{ Id = "Painkillers", Name = "Painkillers", Stars = 2, Description = "Fractures and bleeding slow you half as much.", Stats = { InjurySlow = 0.5 } },
	{ Id = "NightEyes", Name = "Night Eyes", Stars = 2, Description = "The dark outside the light hurts 40% less.", Stats = { DarkDamage = 0.6 } },
	{ Id = "FilterLungs", Name = "Filter Lungs", Stars = 2, Description = "Half damage from gas; mask filters last twice as long.", Stats = { GasDamage = 0.5 } },
	{ Id = "AmmoSiphon", Name = "Ammo Siphon", Stars = 2, Description = "Kills put a round back in your magazine.", Hooks = { KillAmmo = 1 } },
	{ Id = "Grenadier", Name = "Grenadier", Stars = 2, Description = "+1 throwable capacity and +20% explosion radius.", Stats = { ThrowableCapacity = 1, ExplosiveRadius = 1.2 } },
	{ Id = "ExtendedMags", Name = "Extended Mags", Stars = 2, Description = "+25% magazine size.", Stats = { MagSize = 1.25 } },
	-- 3 stars
	{ Id = "Bloodthirst", Name = "Bloodthirst", Stars = 3, Description = "Kills heal 3 health.", Hooks = { KillHeal = 3 } },
	{ Id = "AdrenalRush", Name = "Adrenal Rush", Stars = 3, Description = "Kills make you 10% faster for 3 s.", Hooks = { KillSpeed = { 1.1, 3 } } },
	{ Id = "SecondWind", Name = "Second Wind", Stars = 3, Description = "Once per act, get back up by yourself 4 s after going down.", Hooks = { SecondWind = 4 } },
	{ Id = "RapidFire", Name = "Rapid Fire", Stars = 3, Description = "+12% fire rate.", Stats = { FireRate = 1.12 } },
	{ Id = "Shrapnel", Name = "Shrapnel", Stars = 3, Description = "12% of your kills burst, dealing 60 damage within 8 studs.", Hooks = { KillExplode = { 0.12, 60, 8 } } },
	{ Id = "Guardian", Name = "Guardian", Stars = 3, Description = "Revive 30% faster; you and the one you revive take 30% less damage for 5 s.", Stats = { ReviveSpeed = 1.3 }, Hooks = { Guardian = { 5, 0.7 } } },
	{ Id = "LastStand", Name = "Last Stand", Stars = 3, Description = "Under 30% health: +20% damage and 20% less damage taken.", Hooks = { LastStand = { 0.3, 1.2, 0.8 } } },
	{ Id = "ColdBlood", Name = "Cold Blood", Stars = 3, Description = "Your first shot after 0.8 s without firing deals +40%.", Hooks = { ColdBlood = { 0.8, 1.4 } } },
	-- 4 stars
	{ Id = "Overpressure", Name = "Overpressure", Stars = 4, Description = "+20% gun damage, +15% recoil.", Stats = { GunDamage = 1.2, Recoil = 1.15 } },
	{ Id = "Bulwark", Name = "Bulwark", Stars = 4, Description = "+40 max health, 10% less damage taken, 6% slower.", Stats = { MaxHealth = 40, DamageTaken = 0.9, MoveSpeed = 0.94 } },
	{ Id = "Phoenix", Name = "Phoenix", Stars = 4, Description = "Once per run, instead of going down you are fully healed.", Hooks = { Phoenix = true } },
	{ Id = "ChainReaction", Name = "Chain Reaction", Stars = 4, Description = "25% of your kills burst, dealing 90 damage within 10 studs.", Hooks = { KillExplode = { 0.25, 90, 10 } } },
	{ Id = "VampireRounds", Name = "Vampire Rounds", Stars = 4, Description = "Heal 2% of the damage you deal.", Hooks = { Lifesteal = 0.02 } },

	-- Hero cards (offered to that hero only)
	-- Breaker
	{ Id = "HungrySteel", Name = "Hungry Steel", Stars = 2, Class = "Breaker", Description = "Melee hits heal 1; melee kills heal 4 more.", Stats = { MeleeKillHeal = 4 }, Hooks = { MeleeHitHeal = 1 } },
	{ Id = "Momentum", Name = "Momentum", Stars = 3, Class = "Breaker", Description = "Each melee kill: +5% damage for 5 s, up to +25%.", Hooks = { Momentum = { 0.05, 5, 5 } } },
	{ Id = "IronWall", Name = "Iron Guard", Stars = 2, Class = "Breaker", Description = "Blocking with the blade stops 90% of the damage and costs half the stamina.", Stats = { BlockResist = 0.1, BlockCost = 0.5 } },
	{ Id = "Aftershock", Name = "Aftershock", Stars = 2, Class = "Breaker", Description = "Earthsplitter comes back 30% sooner and its shockwave runs 30% further.", Stats = { CooldownQ = 0.7, AbilityRange = 1.3 } },
	-- Ranger
	{ Id = "SteadyDraw", Name = "Steady Draw", Stars = 2, Class = "Ranger", Description = "Draw 15% faster; a full draw holds steady 50% longer.", Stats = { DrawSpeed = 1.15, DrawSteady = 1.5 } },
	{ Id = "Fletcher", Name = "Fletcher", Stars = 1, Class = "Ranger", Description = "+40% arrows in your quiver.", Stats = { ReserveAmmo = 1.4 } },
	{ Id = "HuntersMark", Name = "Hunter's Mark", Stars = 2, Class = "Ranger", Description = "Volley comes back 25% sooner; the Hollow under it are marked (+25% damage) for 4 s.", Stats = { CooldownQ = 0.75 }, Hooks = { VolleyMark = 4 } },
	{ Id = "BarbedSnares", Name = "Barbed Snares", Stars = 3, Class = "Ranger", Description = "+2 snares; snares wound 50% more and hold 1 s longer.", Stats = { ExtraMines = 2, TrapDamage = 1.5, RootTime = 1.25 } },
	-- Knight
	{ Id = "ShieldWall", Name = "Shield Wall", Stars = 2, Class = "Knight", Description = "A raised shield lets through only half as much; parry window +50%.", Stats = { ShieldResist = 0.5, ParryWindow = 1.5 } },
	{ Id = "DoorKicker", Name = "Bash and Hack", Stars = 3, Class = "Knight", Description = "Melee hits knock the Hollow back and deal 25% more.", Stats = { MeleeDamage = 1.25 }, Hooks = { MeleeKnockback = 30 } },
	{ Id = "Standard", Name = "Standard Bearer", Stars = 2, Class = "Knight", Description = "The rally banner stands 50% longer and covers 30% more ground.", Stats = { DeployTime = 1.5, AbilityRadius = 1.3 } },
	{ Id = "Juggernaut", Name = "Juggernaut", Stars = 2, Class = "Knight", Description = "Shield charge comes back 35% sooner and carries 30% further.", Stats = { CooldownQ = 0.65, AbilityRange = 1.3 } },
	-- Arcanist
	{ Id = "DeepWell", Name = "Deep Well", Stars = 1, Class = "Arcanist", Description = "+40 mana.", Stats = { ManaMax = 40 } },
	{ Id = "HoldTheLine", Name = "Focused Casting", Stars = 3, Class = "Arcanist", Description = "While crouched: +15% damage and 40% less kick.", Hooks = { Crouched = { 1.15, 0.6 } } },
	{ Id = "Pyromancer", Name = "Pyromancer", Stars = 2, Class = "Arcanist", Description = "Fireball comes back 25% sooner; its fire burns 50% hotter.", Stats = { CooldownQ = 0.75, BurnDamage = 1.5 } },
	{ Id = "Rime", Name = "Rime", Stars = 2, Class = "Arcanist", Description = "Frost nova reaches 25% further and its chill lasts twice as long.", Stats = { AbilityRadius = 1.25, SlowTime = 2 } },
	-- Cleric
	{ Id = "FieldSurgeon", Name = "Blessed Hands", Stars = 2, Class = "Cleric", Description = "Your heals (remedies, mending light, sanctuary, healing bolts) heal 50% more.", Stats = { MedHealing = 1.5, AbilityHealing = 1.5 } },
	{ Id = "QuickTriage", Name = "Swift Rites", Stars = 2, Class = "Cleric", Description = "Revive 25% faster still; the allies you raise stop bleeding.", Stats = { ReviveSpeed = 1.25 }, Hooks = { ReviveCleanse = true } },
	{ Id = "WidePack", Name = "Wide Blessing", Stars = 3, Class = "Cleric", Description = "Mending light reaches 50% further and comes back 25% sooner.", Stats = { AbilityRadius = 1.5, CooldownQ = 0.75 } },
	{ Id = "Consecrated", Name = "Consecrated Bolts", Stars = 2, Class = "Cleric", Description = "Bolts hit the Hollow 20% harder; bolts that strike a friend also stop their bleeding.", Stats = { GunDamage = 1.2 }, Hooks = { HealCleanse = true } },
	-- Gunslinger
	{ Id = "SpeedLoader", Name = "Speed Loader", Stars = 2, Class = "Gunslinger", Description = "Reload 25% faster.", Stats = { ReloadSpeed = 1.25 } },
	{ Id = "HotFrag", Name = "Hot Powder", Stars = 2, Class = "Gunslinger", Description = "Powder bombs: +30% radius, +20% damage.", Stats = { ExplosiveRadius = 1.3, ExplosiveDamage = 1.2 } },
	{ Id = "FanTheHammer", Name = "Fan the Hammer", Stars = 3, Class = "Gunslinger", Description = "Quickdraw lasts 50% longer and comes back 30% sooner.", Stats = { CooldownF = 0.7, BuffTime = 1.5 } },
	{ Id = "Deadeye", Name = "Deadeye", Stars = 2, Class = "Gunslinger", Description = "Your first shot after 0.8 s without firing deals +50%.", Hooks = { ColdBlood = { 0.8, 1.5 } } },

	-- Signature cards (act V)
	{ Id = "Sig_Breaker", Name = "Unbroken", Stars = 0, Class = "Breaker", Signature = true, Description = "Parries heal 10 and restore 15 stamina; Unbreakable lasts twice as long.", Stats = { BuffTime = 2 }, Hooks = { ParryHeal = { 10, 15 } } },
	{ Id = "Sig_Ranger", Name = "Overwatch", Stars = 0, Class = "Ranger", Signature = true, Description = "Headshot kills put an arrow back in the quiver and mark the Hollow within 15 studs for 4 s.", Hooks = { HeadshotKillAmmo = 1, HeadshotMark = { 15, 4 } } },
	{ Id = "Sig_Knight", Name = "Aegis", Stars = 0, Class = "Knight", Signature = true, Description = "A parry staggers every Hollow within 8 studs; the shield costs no stamina.", Stats = { BlockCost = 0 }, Hooks = { ParryStun = { 8, 1.5 } } },
	{ Id = "Sig_Arcanist", Name = "Arcane Torrent", Stars = 0, Class = "Arcanist", Signature = true, Description = "+20% casting speed; the Hollow your bolts hit are 25% slower for 2 s.", Stats = { FireRate = 1.2 }, Hooks = { Suppress = { 0.75, 2 } } },
	{ Id = "Sig_Cleric", Name = "Miracle", Stars = 0, Class = "Cleric", Signature = true, Description = "Your sanctuary raises the fallen inside it after 3 s; mending light heals 50% more.", Stats = { AbilityHealing = 1.5 }, Hooks = { StationRevive = 3 } },
	{ Id = "Sig_Gunslinger", Name = "Last Word", Stars = 0, Class = "Gunslinger", Signature = true, Description = "Single shots deal +25%; -25% recoil.", Stats = { Recoil = 0.75 }, Hooks = { SemiBonus = 1.25 } },
}

Perks.List = list
for _, perk in list do
	Perks[perk.Id] = perk
end

function Perks.get(id: any): Perk?
	if typeof(id) ~= "string" then
		return nil
	end
	local perk = Perks[id]
	return if typeof(perk) == "table" and perk.Id == id then perk else nil
end

-- Star capacity in an act, plus class-level bonus capacity.
function Perks.capacity(act: number, bonus: number?): number
	return 6 * math.clamp(act, 1, 6) + (bonus or 0)
end

return Perks
