-- The dishes of Wild Table. Each has the ingredients one plate uses, the steps it is cooked in (a station and
-- a minigame, Config.Stations), its menu price and the reputation (stars) at which its recipe card can be
-- bought at the Library stall. Tier 0 recipes are known from the start.
--
-- Prices are set so a dish made from gathered ingredients is worth well over what the market pays for
-- them raw: cooking is the way to earn, selling raw is the fallback.
local Recipes = {}

export type Need = { Item: string, N: number }
export type Step = { Station: string, Game: string, Params: { [string]: number }? }
export type Recipe = {
	Id: string,
	Name: string,
	Emoji: string,
	Tier: number, -- 0..4: stars needed to learn it (0 = known from the start)
	Price: number, -- menu price before the rating and the guest's purse
	Cost: number, -- coins for the recipe card (0 for tier 0)
	Ingredients: { Need },
	Steps: { Step },
	Blurb: string,
}

local function need(list: { { any } }): { Need }
	local out = {}
	for _, pair in list do
		table.insert(out, { Item = pair[1], N = pair[2] })
	end
	return out
end

-- "Station:Game" strings, optionally with parameter overrides for that step.
local function steps(list: { any }): { Step }
	local out = {}
	for _, entry in list do
		local text = if typeof(entry) == "table" then entry[1] else entry
		local station, minigame = string.match(text, "^(%w+):(%w+)$")
		table.insert(out, {
			Station = station :: string,
			Game = minigame :: string,
			Params = if typeof(entry) == "table" then entry[2] else nil,
		})
	end
	return out
end

local LIST: { Recipe } = {
	-- Tier 0: the starting menu
	{ Id = "pan_fried_perch", Name = "Pan-Fried Perch", Emoji = "🐟", Tier = 0, Price = 45, Cost = 0,
		Ingredients = need({ { "perch", 1 }, { "butter", 1 }, { "lemon", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Sear", "Plate:Plate" }),
		Blurb = "Crisp-skinned lake perch in brown butter and lemon." },
	{ Id = "garden_salad", Name = "Garden Salad", Emoji = "🥗", Tier = 0, Price = 30, Cost = 0,
		Ingredients = need({ { "lettuce", 1 }, { "tomato", 1 }, { "olive_oil", 1 } }),
		Steps = steps({ "Prep:Chop", "Plate:Plate" }),
		Blurb = "Leaves and tomatoes from your own beds, dressed simply." },
	{ Id = "mushroom_soup", Name = "Wild Mushroom Soup", Emoji = "🍲", Tier = 0, Price = 55, Cost = 0,
		Ingredients = need({ { "chanterelle", 2 }, { "cream", 1 }, { "onion", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Golden chanterelles simmered in cream." },
	{ Id = "steamed_mussels", Name = "Garlic Steamed Mussels", Emoji = "🦪", Tier = 0, Price = 60, Cost = 0,
		Ingredients = need({ { "mussels", 2 }, { "wild_garlic", 1 }, { "butter", 1 } }),
		Steps = steps({ "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Cove mussels opened in garlic butter." },
	{ Id = "rabbit_stew", Name = "Hunter's Rabbit Stew", Emoji = "🍲", Tier = 0, Price = 70, Cost = 0,
		Ingredients = need({ { "rabbit", 1 }, { "potato", 1 }, { "carrot", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "A slow, honest stew from the forest and the garden." },

	-- Tier 1
	{ Id = "trout_pine_butter", Name = "Trout with Pine Nut Butter", Emoji = "🐟", Tier = 1, Price = 85, Cost = 250,
		Ingredients = need({ { "trout", 1 }, { "pine_nuts", 1 }, { "butter", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Sear", "Plate:Plate" }),
		Blurb = "Rainbow trout with toasted pine nuts foaming in butter." },
	{ Id = "berry_tart", Name = "Bramble Berry Tart", Emoji = "🥧", Tier = 1, Price = 75, Cost = 250,
		Ingredients = need({ { "blackberries", 2 }, { "flour", 1 }, { "butter", 1 }, { "sugar", 1 } }),
		Steps = steps({ "Prep:Chop", "Oven:Bake", "Plate:Plate" }),
		Blurb = "Short pastry heaped with warm blackberries." },
	{ Id = "clam_chowder", Name = "Cove Clam Chowder", Emoji = "🍲", Tier = 1, Price = 95, Cost = 300,
		Ingredients = need({ { "clams", 2 }, { "potato", 1 }, { "cream", 1 }, { "onion", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Thick, creamy and full of the sea." },
	{ Id = "tomato_basil_pasta", Name = "Tomato & Basil Pasta", Emoji = "🍝", Tier = 1, Price = 65, Cost = 200,
		Ingredients = need({ { "tomato", 2 }, { "basil", 1 }, { "pasta", 1 }, { "olive_oil", 1 } }),
		Steps = steps({ "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Your tomatoes, your basil, fresh pasta. Nothing else needed." },
	{ Id = "grilled_mackerel", Name = "Grilled Mackerel with Thyme", Emoji = "🐟", Tier = 1, Price = 70, Cost = 250,
		Ingredients = need({ { "mackerel", 1 }, { "lemon", 1 }, { "wild_thyme", 1 } }),
		Steps = steps({ "Grill:Flip", "Plate:Plate" }),
		Blurb = "Blistered over coals with lemon and wild thyme." },
	{ Id = "pheasant_pie", Name = "Pheasant & Carrot Pie", Emoji = "🥧", Tier = 1, Price = 110, Cost = 350,
		Ingredients = need({ { "pheasant", 1 }, { "carrot", 1 }, { "flour", 1 }, { "butter", 1 } }),
		Steps = steps({ "Prep:Chop", "Oven:Bake", "Plate:Plate" }),
		Blurb = "A golden pie with a rich game filling." },
	{ Id = "herb_crusted_carp", Name = "Herb-Crusted Mirror Carp", Emoji = "🐟", Tier = 1, Price = 80, Cost = 250,
		Ingredients = need({ { "carp", 1 }, { "flour", 1 }, { "wild_thyme", 1 }, { "butter", 1 } }),
		Steps = steps({ "Prep:Chop", "Oven:Bake", "Plate:Plate" }),
		Blurb = "Baked under a crisp crust of breadcrumbs and thyme." },

	-- Tier 2
	{ Id = "porcini_risotto", Name = "Porcini Risotto", Emoji = "🍚", Tier = 2, Price = 130, Cost = 600,
		Ingredients = need({ { "porcini", 2 }, { "rice", 1 }, { "butter", 1 }, { "cheese", 1 } }),
		Steps = steps({ { "Stove:Simmer", { Time = 8, Band = 0.18 } }, "Plate:Plate" }),
		Blurb = "Slowly stirred, finished with butter and aged cheese." },
	{ Id = "boar_ragu", Name = "Wild Boar Ragù", Emoji = "🍝", Tier = 2, Price = 160, Cost = 700,
		Ingredients = need({ { "boar", 1 }, { "tomato", 2 }, { "pasta", 1 }, { "onion", 1 } }),
		Steps = steps({ "Prep:Chop", { "Stove:Simmer", { Time = 8 } }, "Plate:Plate" }),
		Blurb = "Boar braised low and slow in tomato, over fresh pasta." },
	{ Id = "sea_bass_parcel", Name = "Sea Bass in Parchment", Emoji = "🐟", Tier = 2, Price = 170, Cost = 750,
		Ingredients = need({ { "sea_bass", 1 }, { "lemon", 1 }, { "fennel", 1 }, { "olive_oil", 1 } }),
		Steps = steps({ "Prep:Chop", "Oven:Bake", "Plate:Plate" }),
		Blurb = "Steamed in its own parcel with fennel and lemon." },
	{ Id = "duck_bramble", Name = "Duck with Bramble & Honey", Emoji = "🦆", Tier = 2, Price = 185, Cost = 800,
		Ingredients = need({ { "duck", 1 }, { "blackberries", 1 }, { "honeycomb", 1 } }),
		Steps = steps({ "Stove:Sear", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Seared duck breast, glazed with blackberries and wild honey." },
	{ Id = "strawberry_pavlova", Name = "Wild Strawberry Pavlova", Emoji = "🍓", Tier = 2, Price = 120, Cost = 500,
		Ingredients = need({ { "wild_strawberries", 2 }, { "eggs", 2 }, { "sugar", 1 }, { "cream", 1 } }),
		Steps = steps({ "Prep:Chop", "Oven:Bake", "Plate:Plate" }),
		Blurb = "Crisp meringue, whipped cream and highland strawberries." },
	{ Id = "charred_snapper", Name = "Charred Snapper with Basil Oil", Emoji = "🐠", Tier = 2, Price = 150, Cost = 650,
		Ingredients = need({ { "snapper", 1 }, { "basil", 1 }, { "olive_oil", 1 }, { "sea_salt", 1 } }),
		Steps = steps({ "Grill:Flip", "Plate:Plate" }),
		Blurb = "Crackling skin, green basil oil and a pinch of cove salt." },
	{ Id = "pike_dumplings", Name = "Pike Dumplings in Cream", Emoji = "🥟", Tier = 2, Price = 140, Cost = 600,
		Ingredients = need({ { "pike", 1 }, { "cream", 1 }, { "eggs", 1 }, { "flour", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Light pike dumplings poached in a cream sauce." },
	{ Id = "brook_trout_garlic", Name = "Brook Trout with Wild Garlic", Emoji = "🐟", Tier = 2, Price = 110, Cost = 500,
		Ingredients = need({ { "brook_trout", 1 }, { "wild_garlic", 1 }, { "butter", 1 } }),
		Steps = steps({ "Stove:Sear", "Plate:Plate" }),
		Blurb = "Speckled highland trout, pan-crisped with wild garlic." },
	{ Id = "grilled_char", Name = "Grilled Arctic Char with Lemon", Emoji = "🐟", Tier = 2, Price = 150, Cost = 650,
		Ingredients = need({ { "char", 1 }, { "lemon", 1 }, { "olive_oil", 1 } }),
		Steps = steps({ "Grill:Flip", "Plate:Plate" }),
		Blurb = "Rosy char off the coals with lemon and good oil." },
	{ Id = "pumpkin_gnocchi", Name = "Pumpkin Gnocchi in Brown Butter", Emoji = "🎃", Tier = 2, Price = 125, Cost = 550,
		Ingredients = need({ { "pumpkin", 1 }, { "flour", 1 }, { "butter", 1 }, { "cheese", 1 } }),
		Steps = steps({ "Prep:Chop", "Stove:Simmer", "Plate:Plate" }),
		Blurb = "Soft pumpkin dumplings in nutty brown butter." },

	-- Tier 3
	{ Id = "venison_wellington", Name = "Venison Wellington", Emoji = "🥩", Tier = 3, Price = 280, Cost = 1500,
		Ingredients = need({ { "venison", 1 }, { "porcini", 1 }, { "flour", 1 }, { "butter", 1 } }),
		Steps = steps({ "Prep:Chop", { "Oven:Bake", { Time = 9, Band = 0.16 } }, "Plate:Plate" }),
		Blurb = "Venison and porcini wrapped in golden pastry." },
	{ Id = "octopus_plancha", Name = "Octopus a la Plancha", Emoji = "🐙", Tier = 3, Price = 300, Cost = 1600,
		Ingredients = need({ { "octopus", 1 }, { "potato", 1 }, { "olive_oil", 1 }, { "sea_salt", 1 } }),
		Steps = steps({ "Stove:Simmer", "Grill:Flip", "Plate:Plate" }),
		Blurb = "Simmered until tender, then charred hard on the grill." },
	{ Id = "lobster_seaweed_butter", Name = "Lobster in Seaweed Butter", Emoji = "🦞", Tier = 3, Price = 340, Cost = 1800,
		Ingredients = need({ { "lobster", 1 }, { "seaweed", 1 }, { "butter", 1 } }),
		Steps = steps({ "Stove:Simmer", "Grill:Flip", "Plate:Plate" }),
		Blurb = "Poached, then grilled, then bathed in salty green butter." },
	{ Id = "glazed_golden_eel", Name = "Honey-Glazed Golden Eel", Emoji = "🍱", Tier = 3, Price = 320, Cost = 1700,
		Ingredients = need({ { "golden_eel", 1 }, { "honeycomb", 1 }, { "rice", 1 } }),
		Steps = steps({ { "Grill:Flip", { Mark = 0.82, Speed = 0.42 } }, "Plate:Plate" }),
		Blurb = "Night-caught eel, lacquered with wild honey over rice." },
	{ Id = "cured_salmon", Name = "Salt-Cured Salmon with Fennel", Emoji = "🐟", Tier = 3, Price = 260, Cost = 1400,
		Ingredients = need({ { "salmon", 1 }, { "sea_salt", 1 }, { "sugar", 1 }, { "fennel", 1 } }),
		Steps = steps({ { "Prep:Chop", { Beats = 8, Speed = 1.05 } }, "Plate:Plate" }),
		Blurb = "Cured overnight in salt and sugar, sliced thin." },

	-- Tier 4
	{ Id = "truffle_tagliatelle", Name = "Truffle Tagliatelle", Emoji = "🍝", Tier = 4, Price = 420, Cost = 3500,
		Ingredients = need({ { "truffle", 1 }, { "pasta", 1 }, { "butter", 1 }, { "cheese", 1 } }),
		Steps = steps({ "Stove:Simmer", { "Plate:Plate", { Spots = 5, Time = 6 } } }),
		Blurb = "Ribbons of pasta in butter under a snowfall of black truffle." },
	{ Id = "elk_tenderloin", Name = "Elk Tenderloin with Thyme Potatoes", Emoji = "🥩", Tier = 4, Price = 480, Cost = 4000,
		Ingredients = need({ { "elk", 1 }, { "wild_thyme", 1 }, { "potato", 2 } }),
		Steps = steps({ "Prep:Chop", { "Grill:Flip", { Mark = 0.82, Speed = 0.45 } }, "Oven:Bake", "Plate:Plate" }),
		Blurb = "The valley's finest cut, rested and sliced, with roast potatoes." },
	{ Id = "bluefin_crudo", Name = "Bluefin Crudo", Emoji = "🍣", Tier = 4, Price = 600, Cost = 4500,
		Ingredients = need({ { "tuna", 1 }, { "lemon", 1 }, { "olive_oil", 1 }, { "sea_salt", 1 } }),
		Steps = steps({ { "Prep:Chop", { Beats = 9, Speed = 1.15, Window = 0.1 } }, { "Plate:Plate", { Spots = 5, Time = 5 } } }),
		Blurb = "Paper-thin slices of bluefin with lemon, oil and salt." },
}

Recipes.List = LIST
local byId: { [string]: Recipe } = {}
for _, recipe in LIST do
	byId[recipe.Id] = recipe
end
Recipes.ById = byId

function Recipes.get(id: string?): Recipe?
	return if id then byId[id] else nil
end

-- The recipes known from the start (tier 0), in menu order.
function Recipes.starting(): { string }
	local out = {}
	for _, recipe in LIST do
		if recipe.Tier == 0 then
			table.insert(out, recipe.Id)
		end
	end
	return out
end

-- The stations a recipe needs (a set).
function Recipes.stations(recipe: Recipe): { [string]: boolean }
	local out = {}
	for _, step in recipe.Steps do
		out[step.Station] = true
	end
	return out
end

return Recipes
