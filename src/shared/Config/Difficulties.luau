-- Difficulty levels the squad host picks in the lobby. Multipliers apply on top of the wave scaling.
local Difficulties = {}

Difficulties.Order = { "Easy", "Normal", "Hard", "Nightmare" }
Difficulties.Default = "Normal"

Difficulties.Easy = {
	DisplayName = "Easy",
	Description = "Fewer, weaker zombies. Good for learning a class.",
	Color = Color3.fromRGB(110, 230, 140),
	ZombieHealth = 0.75,
	ZombieDamage = 0.7,
	ZombieCount = 0.8,
	CoinReward = 1.0,
}
Difficulties.Normal = {
	DisplayName = "Normal",
	Description = "The intended siege.",
	Color = Color3.fromRGB(90, 200, 255),
	ZombieHealth = 1.0,
	ZombieDamage = 1.0,
	ZombieCount = 1.0,
	CoinReward = 1.0,
}
Difficulties.Hard = {
	DisplayName = "Hard",
	Description = "Tougher, hungrier hordes. Coordinate or fall.",
	Color = Color3.fromRGB(255, 170, 60),
	ZombieHealth = 1.35,
	ZombieDamage = 1.3,
	ZombieCount = 1.2,
	CoinReward = 1.25,
}
Difficulties.Nightmare = {
	DisplayName = "Nightmare",
	Description = "For full squads who have beaten Hard.",
	Color = Color3.fromRGB(255, 70, 70),
	ZombieHealth = 1.8,
	ZombieDamage = 1.6,
	ZombieCount = 1.45,
	CoinReward = 1.5,
}

function Difficulties.get(name: string?): any
	local key = if name and Difficulties[name] and table.find(Difficulties.Order, name) then name else Difficulties.Default
	return Difficulties[key], key
end

return Difficulties
