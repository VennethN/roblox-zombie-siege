-- Everything that can go on an order: buns, patties, cheeses, toppings, sauces, fries and drinks. Each
-- unlocks at a rank (Rank 1 = from the start); customers only order unlocked items (Shared.Orders).
--
-- Look fields tell the stations how to draw an item from parts (no uploaded assets): Shape, Color, Height
-- (thickness on the burger, studs) and Width (diameter or width, studs). The bun is 2.4 studs across.
local Menu = {}

export type Category = "Bun" | "Patty" | "Cheese" | "Topping" | "Sauce" | "Fries" | "Drink"
export type Shape = "Bun" | "Disc" | "Slice" | "Leaf" | "Rings" | "Strips" | "Square" | "Egg" | "Drizzle"

export type Item = {
	Id: string,
	Name: string,
	Emoji: string,
	Category: Category,
	Rank: number,
	Color: Color3,
	Shape: Shape,
	Height: number,
	Width: number,
	Accent: Color3?, -- a second colour (sesame seeds, pickle bumps, bacon fat, cheese holes)
}

-- Patties: how fast they cook (multiplier on Stations.Grill.Rate), which doneness a ticket may ask for and
-- how narrow the scoring band is (Stations.Grill.Band is the default).
export type PattyInfo = { Rate: number, Doneness: { string }, Band: number?, Raw: Color3, Cooked: Color3 }
-- Fries: seconds in the oil to golden, and the band.
export type FriesInfo = { Time: number, Band: number?, Raw: Color3, Golden: Color3 }

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LIST: { Item } = {
	-- Buns
	{ Id = "bun_classic", Name = "Classic Bun", Emoji = "🍔", Category = "Bun", Rank = 1, Color = c(222, 160, 82), Shape = "Bun", Height = 0.55, Width = 2.4 },
	{ Id = "bun_sesame", Name = "Sesame Bun", Emoji = "🍔", Category = "Bun", Rank = 1, Color = c(214, 150, 72), Shape = "Bun", Height = 0.55, Width = 2.4, Accent = c(250, 238, 200) },
	{ Id = "bun_brioche", Name = "Brioche Bun", Emoji = "🍔", Category = "Bun", Rank = 4, Color = c(196, 112, 44), Shape = "Bun", Height = 0.6, Width = 2.35 },
	{ Id = "bun_pretzel", Name = "Pretzel Bun", Emoji = "🥨", Category = "Bun", Rank = 9, Color = c(122, 70, 34), Shape = "Bun", Height = 0.6, Width = 2.35, Accent = c(245, 245, 240) },
	-- Patties
	{ Id = "beef", Name = "Beef Patty", Emoji = "🥩", Category = "Patty", Rank = 1, Color = c(110, 62, 40), Shape = "Disc", Height = 0.35, Width = 2.2 },
	{ Id = "veggie", Name = "Veggie Patty", Emoji = "🥦", Category = "Patty", Rank = 3, Color = c(120, 120, 60), Shape = "Disc", Height = 0.35, Width = 2.1 },
	{ Id = "chicken", Name = "Chicken Fillet", Emoji = "🍗", Category = "Patty", Rank = 6, Color = c(214, 160, 90), Shape = "Disc", Height = 0.38, Width = 2.2 },
	{ Id = "wagyu", Name = "Wagyu Patty", Emoji = "🥩", Category = "Patty", Rank = 12, Color = c(96, 50, 36), Shape = "Disc", Height = 0.4, Width = 2.25, Accent = c(236, 210, 200) },
	-- Cheese
	{ Id = "cheddar", Name = "Cheddar", Emoji = "🧀", Category = "Cheese", Rank = 1, Color = c(242, 160, 40), Shape = "Slice", Height = 0.08, Width = 2.2 },
	{ Id = "swiss", Name = "Swiss", Emoji = "🧀", Category = "Cheese", Rank = 5, Color = c(248, 236, 180), Shape = "Slice", Height = 0.08, Width = 2.2, Accent = c(230, 214, 150) },
	{ Id = "pepper_jack", Name = "Pepper Jack", Emoji = "🧀", Category = "Cheese", Rank = 8, Color = c(250, 240, 210), Shape = "Slice", Height = 0.08, Width = 2.2, Accent = c(200, 60, 40) },
	{ Id = "blue_cheese", Name = "Blue Cheese", Emoji = "🧀", Category = "Cheese", Rank = 13, Color = c(232, 236, 230), Shape = "Square", Height = 0.12, Width = 1.9, Accent = c(90, 110, 150) },
	-- Toppings
	{ Id = "lettuce", Name = "Lettuce", Emoji = "🥬", Category = "Topping", Rank = 1, Color = c(120, 196, 80), Shape = "Leaf", Height = 0.14, Width = 2.5 },
	{ Id = "tomato", Name = "Tomato", Emoji = "🍅", Category = "Topping", Rank = 1, Color = c(220, 60, 50), Shape = "Disc", Height = 0.16, Width = 1.9 },
	{ Id = "onion", Name = "Onion", Emoji = "🧅", Category = "Topping", Rank = 1, Color = c(236, 224, 240), Shape = "Rings", Height = 0.12, Width = 2.0, Accent = c(170, 110, 180) },
	{ Id = "pickles", Name = "Pickles", Emoji = "🥒", Category = "Topping", Rank = 2, Color = c(110, 150, 60), Shape = "Disc", Height = 0.08, Width = 1.6, Accent = c(150, 190, 90) },
	{ Id = "bacon", Name = "Bacon", Emoji = "🥓", Category = "Topping", Rank = 4, Color = c(176, 60, 50), Shape = "Strips", Height = 0.1, Width = 2.6, Accent = c(240, 200, 180) },
	{ Id = "jalapenos", Name = "Jalapeños", Emoji = "🌶️", Category = "Topping", Rank = 7, Color = c(70, 150, 50), Shape = "Rings", Height = 0.08, Width = 1.7, Accent = c(230, 230, 160) },
	{ Id = "mushrooms", Name = "Mushrooms", Emoji = "🍄", Category = "Topping", Rank = 10, Color = c(150, 116, 86), Shape = "Slice", Height = 0.12, Width = 1.9 },
	{ Id = "avocado", Name = "Avocado", Emoji = "🥑", Category = "Topping", Rank = 11, Color = c(150, 190, 80), Shape = "Slice", Height = 0.14, Width = 2.0, Accent = c(90, 120, 40) },
	{ Id = "fried_egg", Name = "Fried Egg", Emoji = "🍳", Category = "Topping", Rank = 14, Color = c(250, 250, 245), Shape = "Egg", Height = 0.14, Width = 2.3, Accent = c(250, 190, 40) },
	-- Sauces
	{ Id = "ketchup", Name = "Ketchup", Emoji = "🍅", Category = "Sauce", Rank = 1, Color = c(200, 30, 30), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	{ Id = "mustard", Name = "Mustard", Emoji = "🌭", Category = "Sauce", Rank = 1, Color = c(240, 200, 40), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	{ Id = "mayo", Name = "Mayo", Emoji = "🥚", Category = "Sauce", Rank = 2, Color = c(250, 246, 230), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	{ Id = "bbq", Name = "BBQ Sauce", Emoji = "🔥", Category = "Sauce", Rank = 5, Color = c(110, 40, 24), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	{ Id = "special", Name = "Special Sauce", Emoji = "⭐", Category = "Sauce", Rank = 9, Color = c(240, 140, 110), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	{ Id = "spicy_mayo", Name = "Spicy Mayo", Emoji = "🌶️", Category = "Sauce", Rank = 12, Color = c(246, 120, 60), Shape = "Drizzle", Height = 0.05, Width = 1.8 },
	-- Fries
	{ Id = "fries", Name = "Fries", Emoji = "🍟", Category = "Fries", Rank = 1, Color = c(240, 200, 90), Shape = "Strips", Height = 0, Width = 0 },
	{ Id = "curly_fries", Name = "Curly Fries", Emoji = "🍟", Category = "Fries", Rank = 5, Color = c(226, 160, 70), Shape = "Rings", Height = 0, Width = 0 },
	{ Id = "sweet_potato_fries", Name = "Sweet Potato Fries", Emoji = "🍠", Category = "Fries", Rank = 10, Color = c(230, 120, 50), Shape = "Strips", Height = 0, Width = 0 },
	{ Id = "onion_rings", Name = "Onion Rings", Emoji = "🧅", Category = "Fries", Rank = 15, Color = c(210, 150, 70), Shape = "Rings", Height = 0, Width = 0 },
	-- Drinks
	{ Id = "cola", Name = "Cola", Emoji = "🥤", Category = "Drink", Rank = 1, Color = c(70, 30, 20), Shape = "Disc", Height = 0, Width = 0 },
	{ Id = "lemon_lime", Name = "Lemon-Lime", Emoji = "🥤", Category = "Drink", Rank = 1, Color = c(220, 240, 190), Shape = "Disc", Height = 0, Width = 0 },
	{ Id = "orange_soda", Name = "Orange Soda", Emoji = "🥤", Category = "Drink", Rank = 3, Color = c(250, 140, 30), Shape = "Disc", Height = 0, Width = 0 },
	{ Id = "root_beer", Name = "Root Beer", Emoji = "🥤", Category = "Drink", Rank = 6, Color = c(90, 40, 20), Shape = "Disc", Height = 0, Width = 0 },
	{ Id = "iced_tea", Name = "Iced Tea", Emoji = "🧋", Category = "Drink", Rank = 9, Color = c(170, 90, 30), Shape = "Disc", Height = 0, Width = 0 },
	{ Id = "cherry_cola", Name = "Cherry Cola", Emoji = "🍒", Category = "Drink", Rank = 13, Color = c(120, 20, 40), Shape = "Disc", Height = 0, Width = 0 },
}

Menu.List = LIST
local byId: { [string]: Item } = {}
for _, item in LIST do
	byId[item.Id] = item
end
Menu.ById = byId

Menu.Patties = {
	beef = { Rate = 1.0, Doneness = { "Rare", "Medium", "Well" }, Raw = c(196, 80, 90), Cooked = c(92, 54, 36) },
	veggie = { Rate = 1.25, Doneness = { "Medium" }, Raw = c(150, 160, 90), Cooked = c(100, 90, 50) },
	chicken = { Rate = 0.85, Doneness = { "Well" }, Raw = c(240, 200, 190), Cooked = c(200, 140, 70) },
	wagyu = { Rate = 1.0, Doneness = { "Rare", "Medium" }, Band = 0.05, Raw = c(190, 70, 80), Cooked = c(84, 46, 32) },
} :: { [string]: PattyInfo }

Menu.Fries = {
	fries = { Time = 9, Raw = c(250, 236, 190), Golden = c(240, 190, 70) },
	curly_fries = { Time = 11, Raw = c(246, 226, 180), Golden = c(220, 150, 60) },
	sweet_potato_fries = { Time = 10, Band = 0.06, Raw = c(250, 170, 110), Golden = c(220, 110, 40) },
	onion_rings = { Time = 8, Raw = c(246, 236, 210), Golden = c(214, 150, 60) },
} :: { [string]: FriesInfo }

Menu.Sizes = { "S", "M", "L" }
Menu.SizeNames = { S = "Small", M = "Medium", L = "Large" }
Menu.Salt = { "None", "Normal", "Extra" }
Menu.Doneness = { "Rare", "Medium", "Well" }

function Menu.get(id: string?): Item?
	return if id then byId[id] else nil
end

function Menu.inCategory(category: Category): { Item }
	local out = {}
	for _, item in LIST do
		if item.Category == category then
			table.insert(out, item)
		end
	end
	return out
end

-- Items unlocked at `rank`, as a set.
function Menu.unlocked(rank: number): { [string]: boolean }
	local out = {}
	for _, item in LIST do
		if item.Rank <= rank then
			out[item.Id] = true
		end
	end
	return out
end

-- Items that unlock exactly at `rank` (for the rank-up screen).
function Menu.newAt(rank: number): { Item }
	local out = {}
	for _, item in LIST do
		if item.Rank == rank then
			table.insert(out, item)
		end
	end
	return out
end

return Menu
