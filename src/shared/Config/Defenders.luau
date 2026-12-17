-- Defenders: R15 characters players hire on the defence pads with coins. They hold their pad and fight.

local Defenders = {}

Defenders.Order = { "Turret", "Rifleman", "Knight", "Medic" }

Defenders.Turret = {
	DisplayName = "Auto Turret",
	Description = "Fast-firing sentry gun that tears through crowds. Field Medics can repair it.",
	Cost = 175,
	Health = 320,
	Model = "AutoTurret", -- a prop instead of a character
	Range = 70,
	Damage = 11,
	FireInterval = 0.14,
	TurnRate = 240, -- degrees per second
}

Defenders.Rifleman = {
	DisplayName = "Rifleman",
	Description = "Shoots zombies from range.",
	Cost = 100,
	Health = 160,
	Weapons = { { Model = "Rifle", Hand = "RightHand" } },
	HoldAnim = "Defender_Rifle_Hold",
	AttackAnim = "Defender_Rifle_Fire",
	Range = 60,
	Damage = 15,
	FireInterval = 0.45,
	Colors = { Skin = Color3.fromRGB(234, 184, 146), Shirt = Color3.fromRGB(85, 105, 60), Pants = Color3.fromRGB(60, 65, 50) },
}

Defenders.Knight = {
	DisplayName = "Knight",
	Description = "Tough melee guard. Zombies nearby attack the Knight first.",
	Cost = 150,
	Health = 450,
	Weapons = { { Model = "KnightSword", Hand = "RightHand" }, { Model = "KnightShield", Hand = "LeftHand" } },
	HoldAnim = "Defender_Knight_Hold",
	AttackAnim = "Defender_Knight_Strike",
	AttackImpact = 0.25,
	Range = 9,
	Damage = 32,
	FireInterval = 1.0,
	Arc = 140,
	TauntRadius = 16,
	DamageReduction = 0.3,
	Colors = { Skin = Color3.fromRGB(204, 142, 105), Shirt = Color3.fromRGB(160, 165, 175), Pants = Color3.fromRGB(45, 70, 140) },
}

Defenders.Medic = {
	DisplayName = "Field Medic", -- not "Medic", which is a playable class
	Description = "Heals nearby players and defenders, and slowly repairs the core.",
	Cost = 125,
	Health = 130,
	Weapons = { { Model = "Medkit", Hand = "RightHand" } },
	HoldAnim = "Defender_Medic_Heal",
	HealRadius = 20,
	HealPerSecond = 9,
	CoreRepairPerSecond = 3,
	Colors = { Skin = Color3.fromRGB(160, 110, 80), Shirt = Color3.fromRGB(235, 235, 235), Pants = Color3.fromRGB(60, 140, 90) },
}

return Defenders
