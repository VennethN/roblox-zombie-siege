-- Difficulty levels and run modifiers the squad host picks in the lobby (docs/DESIGN.md).
local Difficulties = {}

Difficulties.Order = { "Recruit", "Survivor", "Veteran", "Nightmare" }
Difficulties.Default = "Survivor"

Difficulties.Recruit = {
	DisplayName = "Recruit",
	Description = "Weaker infected and fewer of them. For learning a class.",
	Color = Color3.fromRGB(120, 200, 140),
	Health = 0.75,
	Damage = 0.7,
	AliveCap = 16,
	AliveCapPerPlayer = 4,
	XP = 0.75,
	Respawns = true,
	HardOnly = false,
}
Difficulties.Survivor = {
	DisplayName = "Survivor",
	Description = "The night as intended.",
	Color = Color3.fromRGB(200, 190, 140),
	Health = 1.0,
	Damage = 1.0,
	AliveCap = 20,
	AliveCapPerPlayer = 5,
	XP = 1,
	Respawns = true,
	HardOnly = false,
}
Difficulties.Veteran = {
	DisplayName = "Veteran",
	Description = "Tougher infected, more of them, and the Leech joins the night.",
	Color = Color3.fromRGB(230, 150, 70),
	Health = 1.35,
	Damage = 1.3,
	AliveCap = 24,
	AliveCapPerPlayer = 5,
	XP = 1.5,
	Respawns = true,
	HardOnly = true,
}
Difficulties.Nightmare = {
	DisplayName = "Nightmare",
	Description = "No respawns. For squads who have beaten Veteran.",
	Color = Color3.fromRGB(220, 70, 60),
	Health = 1.8,
	Damage = 1.6,
	AliveCap = 28,
	AliveCapPerPlayer = 6,
	XP = 2,
	Respawns = false,
	HardOnly = true,
}

-- Optional run modifiers (+XP each).
Difficulties.Modifiers = {
	Order = { "DarkHours", "Horde", "Titans", "SuddenDeath", "Bloodlust" },
	DarkHours = { Name = "Dark Hours", Description = "No lamps all night: flashlights only.", XP = 0.1 },
	Horde = { Name = "Horde", Description = "Half again as many infected at once.", XP = 0.1 },
	Titans = { Name = "Titans", Description = "Half the infected, twice the health.", XP = 0.1 },
	SuddenDeath = { Name = "Sudden Death", Description = "No downed state: 0 health is death.", XP = 0.25 },
	Bloodlust = { Name = "Bloodlust", Description = "Every infected hit makes you bleed.", XP = 0.15 },
}

function Difficulties.get(name: string?): any
	local key = if name and Difficulties[name] and table.find(Difficulties.Order, name) then name else Difficulties.Default
	return Difficulties[key], key
end

-- Keeps only known modifier ids, without duplicates.
function Difficulties.cleanModifiers(value: any): { string }
	local out = {}
	if typeof(value) ~= "table" then
		return out
	end
	for _, id in value do
		if typeof(id) == "string" and Difficulties.Modifiers[id] and table.find(Difficulties.Modifiers.Order, id) and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

return Difficulties
