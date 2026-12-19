-- Kinds of customer (docs/DESIGN.md, "Customers"). A day's customers are a mix of named regulars
-- (Config.Regulars, each of one of these kinds) and passers-by of these kinds. A kind sets how patient they
-- are, how they order (Shared.Orders), how they judge (Strict weights on station scores) and what they pay.
local Customers = {}

export type Kind = {
	Id: string,
	Name: string,
	Blurb: string,
	Rank: number, -- appears from this rank
	Weight: number, -- how often, among the kinds unlocked
	Patience: number, -- multiplier on the waiting allowances (Stations.Waiting)
	Tip: number, -- multiplier on tips
	XP: number, -- multiplier on rank XP
	Strict: { [string]: number }?, -- extra weight on stations they care about (Scoring.total)
	Harsh: number?, -- scores below 80 count this many times as much below 80
	-- ordering
	Patties: { number }, -- min, max patties
	Toppings: { number }, -- min, max toppings (cheese counts as one)
	Sauces: { number }, -- min, max sauces
	FriesChance: number,
	DrinkChance: number,
	Sizes: { string }, -- the sizes they pick from
	Prefers: { string }?, -- items they pick more often (when unlocked)
	Avoids: { string }?, -- items they never order
	Day: number?, -- at most this many per day (critics, celebrities)
	Look: { Shirt: Color3, Pants: Color3, Hat: string? }, -- a passer-by's clothes (regulars have their own)
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Customers.Kinds = {
	{ Id = "walkin", Name = "Walk-in", Blurb = "Just hungry.", Rank = 1, Weight = 50, Patience = 1.0, Tip = 1.0, XP = 1.0,
		Patties = { 1, 1 }, Toppings = { 1, 3 }, Sauces = { 1, 2 }, FriesChance = 0.7, DrinkChance = 0.7, Sizes = { "S", "M", "L" },
		Look = { Shirt = c(90, 130, 190), Pants = c(60, 60, 80) } },
	{ Id = "kid", Name = "Kid", Blurb = "Keep it simple. Very patient, small tips.", Rank = 1, Weight = 14, Patience = 1.5, Tip = 0.7, XP = 0.9,
		Patties = { 1, 1 }, Toppings = { 0, 1 }, Sauces = { 1, 1 }, FriesChance = 0.9, DrinkChance = 0.9, Sizes = { "S" },
		Prefers = { "ketchup", "cheddar", "orange_soda", "fries" }, Avoids = { "onion", "jalapenos", "blue_cheese", "mustard", "spicy_mayo" },
		Look = { Shirt = c(240, 180, 60), Pants = c(70, 110, 170), Hat = "Cap" } },
	{ Id = "rusher", Name = "Lunch Rusher", Blurb = "On a break. Impatient, but tips well for speed.", Rank = 2, Weight = 20, Patience = 0.65, Tip = 1.4, XP = 1.1,
		Patties = { 1, 1 }, Toppings = { 1, 2 }, Sauces = { 1, 1 }, FriesChance = 0.5, DrinkChance = 0.8, Sizes = { "S", "M" },
		Look = { Shirt = c(240, 240, 240), Pants = c(40, 40, 50), Hat = "None" } },
	{ Id = "picky", Name = "Picky Eater", Blurb = "Notices every crooked tomato.", Rank = 3, Weight = 12, Patience = 1.1, Tip = 1.2, XP = 1.2,
		Strict = { Build = 1.6 }, Harsh = 1.5,
		Patties = { 1, 1 }, Toppings = { 3, 5 }, Sauces = { 1, 2 }, FriesChance = 0.6, DrinkChance = 0.7, Sizes = { "M" },
		Look = { Shirt = c(170, 120, 200), Pants = c(80, 70, 90), Hat = "Beret" } },
	{ Id = "hungry", Name = "Big Appetite", Blurb = "Stacks them high. Large everything.", Rank = 4, Weight = 12, Patience = 1.1, Tip = 1.35, XP = 1.3,
		Patties = { 2, 3 }, Toppings = { 2, 4 }, Sauces = { 1, 2 }, FriesChance = 1.0, DrinkChance = 1.0, Sizes = { "L" },
		Prefers = { "bacon", "cheddar", "bbq" },
		Look = { Shirt = c(200, 60, 50), Pants = c(70, 70, 70), Hat = "Cap" } },
	{ Id = "grill_fan", Name = "Grill Fan", Blurb = "Knows exactly how done they want it.", Rank = 4, Weight = 10, Patience = 1.0, Tip = 1.2, XP = 1.2,
		Strict = { Grill = 1.8 }, Harsh = 1.5,
		Patties = { 1, 2 }, Toppings = { 1, 3 }, Sauces = { 0, 1 }, FriesChance = 0.6, DrinkChance = 0.6, Sizes = { "M", "L" },
		Look = { Shirt = c(60, 120, 80), Pants = c(90, 70, 50), Hat = "Cowboy" } },
	{ Id = "healthy", Name = "Health Nut", Blurb = "Veggie patty, lots of greens, small sides.", Rank = 3, Weight = 9, Patience = 1.1, Tip = 1.1, XP = 1.1,
		Patties = { 1, 1 }, Toppings = { 3, 5 }, Sauces = { 0, 1 }, FriesChance = 0.25, DrinkChance = 0.8, Sizes = { "S" },
		Prefers = { "veggie", "lettuce", "tomato", "avocado", "lemon_lime", "iced_tea", "sweet_potato_fries" }, Avoids = { "bacon", "fried_egg", "mayo" },
		Look = { Shirt = c(120, 200, 120), Pants = c(60, 90, 140), Hat = "Headband" } },
	{ Id = "critic", Name = "Food Critic", Blurb = "Judges everything. Their review moves your rank.", Rank = 5, Weight = 4, Patience = 1.0, Tip = 1.0, XP = 3.0,
		Strict = { Grill = 1.3, Build = 1.3, Fryer = 1.2, Drinks = 1.2 }, Harsh = 2.0, Day = 1,
		Patties = { 1, 2 }, Toppings = { 2, 4 }, Sauces = { 1, 2 }, FriesChance = 0.8, DrinkChance = 0.8, Sizes = { "M" },
		Look = { Shirt = c(40, 40, 50), Pants = c(30, 30, 35), Hat = "Fedora" } },
	{ Id = "celebrity", Name = "Celebrity", Blurb = "Big tips, high standards, rarely seen.", Rank = 9, Weight = 2, Patience = 0.9, Tip = 3.0, XP = 2.0,
		Harsh = 1.5, Day = 1,
		Patties = { 1, 2 }, Toppings = { 3, 5 }, Sauces = { 1, 2 }, FriesChance = 0.7, DrinkChance = 1.0, Sizes = { "M", "L" },
		Look = { Shirt = c(250, 210, 80), Pants = c(250, 250, 250), Hat = "Shades" } },
} :: { Kind }

local byId: { [string]: Kind } = {}
for _, kind in Customers.Kinds do
	byId[kind.Id] = kind
end
Customers.ById = byId

-- First names for passers-by (regulars have their own names).
Customers.Names = {
	"Abe", "Bella", "Cyrus", "Dina", "Elio", "Faye", "Gil", "Hana", "Ira", "Jada", "Kofi", "Lark", "Mabel", "Nico",
	"Odette", "Pell", "Ravi", "Selma", "Toby", "Uma", "Vince", "Willa", "Xavi", "Yasmin", "Zora",
}

-- Comfort (lobby upgrades) stretches patience and raises tips, up to these limits.
Customers.ComfortPatience = 0.003 -- per comfort point
Customers.ComfortPatienceMax = 0.3
Customers.ComfortTip = 0.005
Customers.ComfortTipMax = 0.5

function Customers.get(id: string?): Kind?
	return if id then byId[id] else nil
end

return Customers
