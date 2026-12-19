-- Every ingredient in Wild Table: what it is called, how it is shown (an emoji on a coloured tile), where
-- it comes from and what the market pays for it. Ingredients carry a quality of 1 to 3 stars in the pantry
-- (docs/DESIGN.md, "Quality"); `Value` is the market's price for one at quality 1.
--
-- Categories: Fish and Seafood (rods, rock pools, the beach), Game (the bow and snares), Forage (picked in
-- the wild), Garden (grown in your beds) and Staple (bought at the market, always quality 2).
local Items = {}

export type Category = "Fish" | "Seafood" | "Game" | "Forage" | "Garden" | "Staple"
export type Rarity = "Common" | "Uncommon" | "Rare" | "Legendary"

export type Item = {
	Id: string,
	Name: string,
	Emoji: string,
	Category: Category,
	Value: number, -- market sell price for one at quality 1
	Color: Color3, -- icon tile colour
	Rarity: Rarity?, -- fish: how often it bites (Config.Zones.Fishing)
	Size: { number }?, -- fish: smallest and largest length in cm
	Night: boolean?, -- fish that only bite at night
	Price: number?, -- staples: what the market charges for one
	Blurb: string,
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LIST: { Item } = {
	-- Fish: Stillwater Lake
	{ Id = "perch", Name = "Perch", Emoji = "🐟", Category = "Fish", Value = 8, Color = c(120, 150, 110), Rarity = "Common", Size = { 15, 35 }, Blurb = "A striped lake fish with sweet, flaky flesh." },
	{ Id = "trout", Name = "Rainbow Trout", Emoji = "🐟", Category = "Fish", Value = 14, Color = c(196, 130, 150), Rarity = "Common", Size = { 25, 60 }, Blurb = "Pink-fleshed and delicate; loves cold, clear water." },
	{ Id = "carp", Name = "Mirror Carp", Emoji = "🐟", Category = "Fish", Value = 18, Color = c(176, 150, 90), Rarity = "Uncommon", Size = { 35, 80 }, Blurb = "A heavy bottom-feeder with big, mirror-like scales." },
	{ Id = "pike", Name = "Pike", Emoji = "🐟", Category = "Fish", Value = 30, Color = c(110, 140, 90), Rarity = "Uncommon", Size = { 50, 110 }, Blurb = "The lake's ambush hunter. Firm, white and bony." },
	{ Id = "golden_eel", Name = "Golden Eel", Emoji = "🐟", Category = "Fish", Value = 70, Color = c(224, 180, 70), Rarity = "Rare", Size = { 60, 120 }, Night = true, Blurb = "Only bites after dark. Rich, glossy and prized." },
	-- Fish: Highland river
	{ Id = "brook_trout", Name = "Brook Trout", Emoji = "🐟", Category = "Fish", Value = 20, Color = c(170, 120, 90), Rarity = "Common", Size = { 20, 45 }, Blurb = "A speckled trout from the cold highland stream." },
	{ Id = "char", Name = "Arctic Char", Emoji = "🐟", Category = "Fish", Value = 40, Color = c(214, 110, 80), Rarity = "Uncommon", Size = { 30, 70 }, Blurb = "A cousin of the trout with a red belly and buttery flesh." },
	{ Id = "salmon", Name = "Wild Salmon", Emoji = "🐟", Category = "Fish", Value = 75, Color = c(236, 128, 100), Rarity = "Rare", Size = { 55, 110 }, Blurb = "Runs up the highland river. Deep orange and rich." },
	-- Fish: Saltspray Cove (the sea pier)
	{ Id = "mackerel", Name = "Mackerel", Emoji = "🐟", Category = "Fish", Value = 12, Color = c(90, 130, 170), Rarity = "Common", Size = { 25, 45 }, Blurb = "Oily, bold and best straight off the grill." },
	{ Id = "sea_bass", Name = "Sea Bass", Emoji = "🐟", Category = "Fish", Value = 35, Color = c(140, 160, 180), Rarity = "Uncommon", Size = { 35, 80 }, Blurb = "Clean, white and elegant." },
	{ Id = "snapper", Name = "Red Snapper", Emoji = "🐠", Category = "Fish", Value = 38, Color = c(214, 90, 80), Rarity = "Uncommon", Size = { 30, 75 }, Blurb = "Bright red skin, sweet and nutty flesh." },
	{ Id = "octopus", Name = "Octopus", Emoji = "🐙", Category = "Seafood", Value = 80, Color = c(176, 100, 150), Rarity = "Rare", Size = { 50, 140 }, Blurb = "Clever and hard to land. Tender when cooked right." },
	{ Id = "tuna", Name = "Bluefin Tuna", Emoji = "🐟", Category = "Fish", Value = 220, Color = c(60, 90, 140), Rarity = "Legendary", Size = { 120, 260 }, Blurb = "A giant of the open sea. Needs a Master rod or better." },
	-- Seafood picked on the shore
	{ Id = "clams", Name = "Clams", Emoji = "🦪", Category = "Seafood", Value = 6, Color = c(200, 190, 170), Blurb = "Dug from the wet sand at Saltspray Cove." },
	{ Id = "mussels", Name = "Mussels", Emoji = "🦪", Category = "Seafood", Value = 6, Color = c(80, 90, 120), Blurb = "Blue-black shells clinging to the cove rocks." },
	{ Id = "seaweed", Name = "Sea Lettuce", Emoji = "🌿", Category = "Seafood", Value = 4, Color = c(90, 160, 110), Blurb = "Bright green seaweed; salty and fresh." },
	{ Id = "sea_salt", Name = "Flaky Sea Salt", Emoji = "🧂", Category = "Seafood", Value = 10, Color = c(220, 225, 230), Blurb = "Raked from the salt pans by the cove." },
	{ Id = "lobster", Name = "Lobster", Emoji = "🦞", Category = "Seafood", Value = 90, Color = c(200, 70, 60), Blurb = "Hides in the cove's deeper rock pools." },
	-- Game
	{ Id = "rabbit", Name = "Wild Rabbit", Emoji = "🐇", Category = "Game", Value = 16, Color = c(170, 140, 110), Blurb = "Quick and skittish; lives at the edge of the pines." },
	{ Id = "pheasant", Name = "Pheasant", Emoji = "🐦", Category = "Game", Value = 22, Color = c(180, 110, 70), Blurb = "A copper-feathered game bird." },
	{ Id = "duck", Name = "Wild Duck", Emoji = "🦆", Category = "Game", Value = 28, Color = c(100, 140, 100), Blurb = "Paddles in the reeds of Stillwater Lake." },
	{ Id = "boar", Name = "Wild Boar", Emoji = "🐗", Category = "Game", Value = 45, Color = c(120, 90, 70), Blurb = "Stocky and stubborn; roots for acorns in the pines." },
	{ Id = "venison", Name = "Venison", Emoji = "🦌", Category = "Game", Value = 60, Color = c(150, 100, 70), Blurb = "From the red deer of the valley. Lean and deep-flavoured." },
	{ Id = "elk", Name = "Elk", Emoji = "🦌", Category = "Game", Value = 140, Color = c(130, 90, 60), Blurb = "A rare highland giant. Needs a sharp eye and a strong bow." },
	-- Forage
	{ Id = "chanterelle", Name = "Chanterelle", Emoji = "🍄", Category = "Forage", Value = 7, Color = c(232, 170, 70), Blurb = "Golden trumpets under the pines; smells of apricot." },
	{ Id = "porcini", Name = "Porcini", Emoji = "🍄", Category = "Forage", Value = 14, Color = c(150, 100, 60), Blurb = "The king of mushrooms. Fat stems, nutty caps." },
	{ Id = "wild_garlic", Name = "Wild Garlic", Emoji = "🧄", Category = "Forage", Value = 4, Color = c(140, 190, 110), Blurb = "Broad leaves that smell of garlic." },
	{ Id = "blackberries", Name = "Blackberries", Emoji = "🍇", Category = "Forage", Value = 5, Color = c(90, 60, 110), Blurb = "From the bramble thickets at the forest edge." },
	{ Id = "pine_nuts", Name = "Pine Nuts", Emoji = "🌰", Category = "Forage", Value = 8, Color = c(190, 160, 110), Blurb = "Shaken from the cones of the old stone pines." },
	{ Id = "wild_thyme", Name = "Wild Thyme", Emoji = "🌿", Category = "Forage", Value = 4, Color = c(130, 150, 110), Blurb = "A low, purple-flowered herb from the sunny clearings." },
	{ Id = "honeycomb", Name = "Wild Honeycomb", Emoji = "🍯", Category = "Forage", Value = 18, Color = c(232, 180, 60), Blurb = "Taken gently from a hollow tree. Mind the bees." },
	{ Id = "truffle", Name = "Black Truffle", Emoji = "🍄", Category = "Forage", Value = 120, Color = c(60, 50, 45), Blurb = "Buried at the roots of old oaks. Only a truffle hound can find it." },
	{ Id = "wild_strawberries", Name = "Wild Strawberries", Emoji = "🍓", Category = "Forage", Value = 10, Color = c(220, 80, 90), Blurb = "Tiny and intensely sweet, from the highland meadow." },
	{ Id = "fennel", Name = "Wild Fennel", Emoji = "🌿", Category = "Forage", Value = 6, Color = c(160, 200, 120), Blurb = "Feathery fronds with a soft aniseed taste." },
	-- Garden
	{ Id = "tomato", Name = "Tomato", Emoji = "🍅", Category = "Garden", Value = 4, Color = c(220, 80, 60), Blurb = "Sun-ripened in your own garden." },
	{ Id = "potato", Name = "Potato", Emoji = "🥔", Category = "Garden", Value = 3, Color = c(190, 160, 110), Blurb = "Waxy, earthy and endlessly useful." },
	{ Id = "carrot", Name = "Carrot", Emoji = "🥕", Category = "Garden", Value = 3, Color = c(232, 130, 50), Blurb = "Sweet and crunchy." },
	{ Id = "lettuce", Name = "Butter Lettuce", Emoji = "🥬", Category = "Garden", Value = 3, Color = c(130, 190, 90), Blurb = "Soft leaves for a fresh salad." },
	{ Id = "basil", Name = "Basil", Emoji = "🌿", Category = "Garden", Value = 4, Color = c(80, 160, 80), Blurb = "Fragrant and green; loves the sun." },
	{ Id = "onion", Name = "Onion", Emoji = "🧅", Category = "Garden", Value = 2, Color = c(200, 160, 120), Blurb = "The quiet base of a good sauce." },
	{ Id = "pumpkin", Name = "Pumpkin", Emoji = "🎃", Category = "Garden", Value = 9, Color = c(232, 140, 50), Blurb = "Slow to grow, sweet when roasted." },
	-- Staples: bought at the market
	{ Id = "flour", Name = "Flour", Emoji = "🌾", Category = "Staple", Value = 1, Price = 2, Color = c(230, 220, 200), Blurb = "Stone-ground at the valley mill." },
	{ Id = "butter", Name = "Butter", Emoji = "🧈", Category = "Staple", Value = 1, Price = 3, Color = c(240, 220, 140), Blurb = "Churned at the dairy over the hill." },
	{ Id = "eggs", Name = "Eggs", Emoji = "🥚", Category = "Staple", Value = 1, Price = 3, Color = c(240, 230, 210), Blurb = "Free-range, from the farm by the mill." },
	{ Id = "cream", Name = "Cream", Emoji = "🥛", Category = "Staple", Value = 1, Price = 3, Color = c(245, 240, 230), Blurb = "Thick and fresh." },
	{ Id = "olive_oil", Name = "Olive Oil", Emoji = "🫒", Category = "Staple", Value = 1, Price = 4, Color = c(170, 170, 70), Blurb = "Green and peppery." },
	{ Id = "rice", Name = "Rice", Emoji = "🍚", Category = "Staple", Value = 1, Price = 2, Color = c(235, 235, 225), Blurb = "Short-grain, for risotto and glazes." },
	{ Id = "pasta", Name = "Fresh Pasta", Emoji = "🍝", Category = "Staple", Value = 1, Price = 2, Color = c(236, 210, 140), Blurb = "Egg pasta, rolled this morning." },
	{ Id = "sugar", Name = "Sugar", Emoji = "🍬", Category = "Staple", Value = 1, Price = 2, Color = c(245, 245, 245), Blurb = "For tarts, glazes and cures." },
	{ Id = "lemon", Name = "Lemon", Emoji = "🍋", Category = "Staple", Value = 1, Price = 2, Color = c(245, 220, 80), Blurb = "Bright and sharp; wakes up any fish." },
	{ Id = "cheese", Name = "Aged Cheese", Emoji = "🧀", Category = "Staple", Value = 2, Price = 5, Color = c(240, 200, 100), Blurb = "A hard, nutty cheese from the dairy." },
}

Items.List = LIST
local byId: { [string]: Item } = {}
for _, item in LIST do
	byId[item.Id] = item
end
Items.ById = byId

Items.Categories = { "Fish", "Seafood", "Game", "Forage", "Garden", "Staple" } :: { Category }
Items.CategoryNames = {
	Fish = "Fish",
	Seafood = "Seafood",
	Game = "Game",
	Forage = "Foraged",
	Garden = "Garden",
	Staple = "Staples",
}

function Items.get(id: string?): Item?
	return if id then byId[id] else nil
end

function Items.inCategory(category: Category): { Item }
	local out = {}
	for _, item in LIST do
		if item.Category == category then
			table.insert(out, item)
		end
	end
	return out
end

-- Market staples, in the order the market shows them.
function Items.staples(): { Item }
	return Items.inCategory("Staple")
end

return Items
