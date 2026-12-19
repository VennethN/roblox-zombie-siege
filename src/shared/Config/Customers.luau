-- Restaurant guests (docs/DESIGN.md, "Service"). While a restaurant is open, guests arrive one at a time
-- (Customers.interval), take a free table, order one dish from the menu that the kitchen can make right now,
-- and wait. Serve it before their patience runs out and they pay the dish's price, adjusted by its rating and
-- their purse, plus a tip; let them wait too long and they leave, costing reputation.
local Customers = {}

export type Kind = {
	Id: string,
	Name: string,
	Weight: number, -- how often this kind arrives
	Stars: number, -- reputation from which they come
	Patience: number, -- seconds they wait for their dish after ordering
	Pay: number, -- multiplier on the dish price
	Tip: number, -- share of the price tipped for a fast, top-rated dish
	Rep: number, -- multiplier on reputation XP from serving them
	PrefersTier: number?, -- leans towards dishes of at least this tier
	Strict: boolean?, -- judges harder: a rating of 3 or less costs reputation
	Outfit: Color3, -- shirt colour, so kinds can be told apart
}

Customers.Kinds = {
	{ Id = "local", Name = "Villager", Weight = 60, Stars = 0, Patience = 120, Pay = 1.0, Tip = 0.10, Rep = 1.0, Outfit = Color3.fromRGB(110, 140, 170) },
	{ Id = "tourist", Name = "Traveller", Weight = 25, Stars = 0, Patience = 85, Pay = 1.25, Tip = 0.15, Rep = 1.0, Outfit = Color3.fromRGB(230, 170, 80) },
	{ Id = "foodie", Name = "Food Lover", Weight = 12, Stars = 1, Patience = 140, Pay = 1.6, Tip = 0.22, Rep = 1.5, PrefersTier = 2, Outfit = Color3.fromRGB(160, 80, 110) },
	{ Id = "critic", Name = "Food Critic", Weight = 3, Stars = 1, Patience = 110, Pay = 1.0, Tip = 0, Rep = 4.0, Strict = true, Outfit = Color3.fromRGB(40, 40, 50) },
} :: { Kind }

local byId: { [string]: Kind } = {}
for _, kind in Customers.Kinds do
	byId[kind.Id] = kind
end
Customers.ById = byId

Customers.CriticCooldown = 600 -- seconds: at most one critic per restaurant in this time
Customers.Names = {
	"Ada", "Bram", "Cora", "Dell", "Edda", "Finn", "Greta", "Hal", "Ines", "Jory", "Kit", "Lena", "Milo", "Nell",
	"Otto", "Pia", "Quinn", "Rosa", "Sol", "Tove", "Una", "Vic", "Wren", "Yara", "Zeke",
}

-- Seconds between arrivals for a restaurant with `stars`, `ambiance` points and `menuSize` dishes on.
function Customers.interval(stars: number, ambiance: number, menuSize: number): number
	local seconds = 32 - 2.5 * stars - 0.15 * ambiance - 1.5 * math.max(0, menuSize - 1)
	return math.clamp(seconds, 8, 45)
end

-- Extra patience (multiplier) from ambiance.
function Customers.patienceBonus(ambiance: number): number
	return 1 + math.min(0.3, ambiance * 0.003)
end

-- Extra tip (multiplier) from ambiance.
function Customers.tipBonus(ambiance: number): number
	return 1 + math.min(0.5, ambiance * 0.005)
end

function Customers.get(id: string?): Kind?
	return if id then byId[id] else nil
end

return Customers
