-- Upgrade cards. After every `EveryWaves` waves each player (and bot) picks one of `Choices` cards.
-- Cards stack. Each effect adds `Add` to a stat (see Stats below for what each stat means).
local Cards = {}

Cards.EveryWaves = 2
Cards.Choices = 3
Cards.PickTime = 25 -- seconds; an unpicked offer is picked at random when the prep phase ends
Cards.RerollCost = 40
Cards.RerollCostStep = 20 -- each reroll in the same offer costs this much more

Cards.Rarities = {
	Common = { Weight = 62, Color = Color3.fromRGB(190, 200, 215), Order = 1 },
	Rare = { Weight = 30, Color = Color3.fromRGB(90, 170, 255), Order = 2 },
	Epic = { Weight = 8, Color = Color3.fromRGB(200, 110, 255), Order = 3 },
}
-- Extra Epic and Rare weight per wave, so later picks are better.
Cards.EpicWeightPerWave = 1.6
Cards.RareWeightPerWave = 1.5

-- Stat defaults. Multipliers start at 1, everything else at 0.
Cards.Stats = {
	MaxHealth = 1, -- × hero health
	Damage = 1, -- × all damage you deal
	AttackSpeed = 1, -- × fire rate; melee swings recover this much faster
	MoveSpeed = 0, -- + walk speed
	Cooldown = 1, -- × ability cooldowns (never below 0.4)
	Lifesteal = 0, -- share of damage dealt healed back
	CritChance = 0, -- chance for a hit to deal double damage
	CoinGain = 1, -- × coins from kills
	Regen = 0, -- health per second
	DamageTaken = 1, -- × damage you take (never below 0.4)
	MagSize = 1, -- × magazine size
	ReloadSpeed = 1, -- × reload speed
	MeleeReach = 1, -- × melee range
	Area = 1, -- × ability radius
	Execute = 0, -- + damage share against zombies under 30% health
	KillExplode = 0, -- chance a kill makes the zombie explode
	BossDamage = 1, -- × damage to bosses
	DefenderHealth = 1, -- × health of defenders you hire
	DefenderDamage = 1, -- × damage of defenders you hire
	DefenderCost = 1, -- × defender prices for you (never below 0.4)
	SelfRevive = 0, -- times per wave you get back up on your own
	HealPower = 1, -- × healing from your abilities and stations
	Pierce = 0, -- + zombies each of your shots passes through
}

export type Effect = { Stat: string?, Add: number?, Instant: string?, Amount: number? }
export type Card = {
	Id: string,
	Name: string,
	Rarity: string,
	Text: string,
	Effects: { Effect },
	Heroes: { string }?, -- only offered to these heroes
	PlayersOnly: boolean?, -- not offered to bots (coins and defenders)
}

Cards.List = {
	{ Id = "Toughness", Name = "Toughness", Rarity = "Common", Text = "+20% max health", Effects = { { Stat = "MaxHealth", Add = 0.2 } } },
	{ Id = "Sharpened", Name = "Sharpened Edge", Rarity = "Common", Text = "+12% damage", Effects = { { Stat = "Damage", Add = 0.12 } } },
	{ Id = "Adrenaline", Name = "Adrenaline", Rarity = "Common", Text = "+10% attack speed", Effects = { { Stat = "AttackSpeed", Add = 0.1 } } },
	{ Id = "FleetFoot", Name = "Fleet Foot", Rarity = "Common", Text = "+2 move speed", Effects = { { Stat = "MoveSpeed", Add = 2 } } },
	{ Id = "Regeneration", Name = "Regeneration", Rarity = "Common", Text = "Regenerate 2 health per second", Effects = { { Stat = "Regen", Add = 2 } } },
	{ Id = "Greed", Name = "Greed", Rarity = "Common", Text = "+30% coins from kills", Effects = { { Stat = "CoinGain", Add = 0.3 } }, PlayersOnly = true },
	{ Id = "WarChest", Name = "War Chest", Rarity = "Common", Text = "+150 coins right now", Effects = { { Instant = "Coins", Amount = 150 } }, PlayersOnly = true },
	{
		Id = "ReinforcedCore",
		Name = "Reinforced Core",
		Rarity = "Common",
		Text = "Core gets +15% max health and is repaired by 400",
		Effects = { { Instant = "CoreMaxHealth", Amount = 0.15 }, { Instant = "CoreRepair", Amount = 400 } },
	},
	{ Id = "Discount", Name = "Hiring Discount", Rarity = "Common", Text = "Defenders cost you 20% less", Effects = { { Stat = "DefenderCost", Add = -0.2 } }, PlayersOnly = true },
	{
		Id = "QuickHands",
		Name = "Quick Hands",
		Rarity = "Common",
		Text = "+50% magazine size and 25% faster reloads",
		Effects = { { Stat = "MagSize", Add = 0.5 }, { Stat = "ReloadSpeed", Add = 0.25 } },
		Heroes = { "Commando", "Medic", "Marksman", "Juggernaut" },
	},
	{ Id = "FieldSurgeon", Name = "Field Surgeon", Rarity = "Rare", Text = "+40% healing from your abilities and Med Station", Effects = { { Stat = "HealPower", Add = 0.4 } }, Heroes = { "Medic" } },
	{ Id = "Penetrator", Name = "Penetrator Rounds", Rarity = "Rare", Text = "Your shots pierce 2 more zombies", Effects = { { Stat = "Pierce", Add = 2 } }, Heroes = { "Marksman" } },
	{
		Id = "Reinforced",
		Name = "Reinforced Plating",
		Rarity = "Rare",
		Text = "+60% health for your barrier walls and defenders",
		Effects = { { Stat = "DefenderHealth", Add = 0.6 } },
		Heroes = { "Juggernaut" },
	},
	{ Id = "LongReach", Name = "Long Reach", Rarity = "Common", Text = "+20% melee reach", Effects = { { Stat = "MeleeReach", Add = 0.2 } }, Heroes = { "Vanguard", "Ravager" } },
	{ Id = "QuickRecovery", Name = "Quick Recovery", Rarity = "Rare", Text = "-15% ability cooldowns", Effects = { { Stat = "Cooldown", Add = -0.15 } } },
	{ Id = "Vampiric", Name = "Vampiric", Rarity = "Rare", Text = "Heal for 4% of the damage you deal", Effects = { { Stat = "Lifesteal", Add = 0.04 } } },
	{ Id = "LuckyStrikes", Name = "Lucky Strikes", Rarity = "Rare", Text = "+10% chance to deal double damage", Effects = { { Stat = "CritChance", Add = 0.1 } } },
	{ Id = "IronSkin", Name = "Iron Skin", Rarity = "Rare", Text = "Take 12% less damage", Effects = { { Stat = "DamageTaken", Add = -0.12 } } },
	{ Id = "BlastRadius", Name = "Blast Radius", Rarity = "Rare", Text = "+30% ability area", Effects = { { Stat = "Area", Add = 0.3 } } },
	{ Id = "Executioner", Name = "Executioner", Rarity = "Rare", Text = "+50% damage to zombies under 30% health", Effects = { { Stat = "Execute", Add = 0.5 } } },
	{
		Id = "FieldEngineer",
		Name = "Field Engineer",
		Rarity = "Rare",
		Text = "Defenders you hire get +40% health and damage",
		Effects = { { Stat = "DefenderHealth", Add = 0.4 }, { Stat = "DefenderDamage", Add = 0.4 } },
		PlayersOnly = true,
	},
	{ Id = "BountyHunter", Name = "Bounty Hunter", Rarity = "Rare", Text = "+35% damage to bosses", Effects = { { Stat = "BossDamage", Add = 0.35 } } },
	{ Id = "ChainReaction", Name = "Chain Reaction", Rarity = "Epic", Text = "Kills have a 20% chance to explode and hurt nearby zombies", Effects = { { Stat = "KillExplode", Add = 0.2 } } },
	{ Id = "SecondWind", Name = "Second Wind", Rarity = "Epic", Text = "Once per wave, get back up on your own when downed", Effects = { { Stat = "SelfRevive", Add = 1 } } },
	{
		Id = "Berserker",
		Name = "Berserker",
		Rarity = "Epic",
		Text = "+25% damage and +15% attack speed, but take 10% more damage",
		Effects = { { Stat = "Damage", Add = 0.25 }, { Stat = "AttackSpeed", Add = 0.15 }, { Stat = "DamageTaken", Add = 0.1 } },
	},
	{
		Id = "Juggernaut",
		Name = "Juggernaut",
		Rarity = "Epic",
		Text = "+40% max health and 10% less damage taken, but -1 move speed",
		Effects = { { Stat = "MaxHealth", Add = 0.4 }, { Stat = "DamageTaken", Add = -0.1 }, { Stat = "MoveSpeed", Add = -1 } },
	},
} :: { Card }

Cards.ById = {} :: { [string]: Card }
for _, card in Cards.List do
	Cards.ById[card.Id] = card
end

-- Lower bounds for stats that would break the game if they went too low.
Cards.Floors = { Cooldown = 0.4, DamageTaken = 0.4, DefenderCost = 0.4, AttackSpeed = 0.5 }

return Cards
