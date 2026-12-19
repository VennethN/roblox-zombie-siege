-- The town's regulars: named customers who come back day after day with their favourite order (docs/DESIGN.md,
-- "Customers"). Each is one of the Config.Customers kinds and starts visiting at a rank. Their favourite only
-- uses items unlocked at your rank (Shared.Orders drops the rest). Serving a regular earns loyalty points;
-- badges (Loyalty) raise their tips.
local Regulars = {}

export type Favorite = {
	Bun: string,
	Patty: string,
	Count: number,
	Doneness: string,
	Stack: { string }, -- between the patties and the top bun, bottom to top ("cheese" items go right on a patty)
	Fries: { Kind: string, Size: string, Salt: string }?,
	Drink: { Flavor: string, Size: string, Ice: boolean }?,
}

export type Regular = {
	Id: string,
	Name: string,
	Job: string,
	Kind: string, -- Config.Customers kind
	Rank: number, -- starts visiting at this rank
	Look: { Skin: Color3, Shirt: Color3, Pants: Color3, Hair: Color3, Hat: string? },
	Favorite: Favorite,
	Hello: string,
	Happy: string,
	Unhappy: string,
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Regulars.List = {
	{ Id = "gus", Name = "Gus Pemberton", Job = "Mail carrier", Kind = "walkin", Rank = 1,
		Look = { Skin = c(234, 196, 160), Shirt = c(70, 100, 160), Pants = c(50, 60, 90), Hair = c(120, 90, 60), Hat = "Cap" },
		Favorite = { Bun = "bun_sesame", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "cheddar", "lettuce", "tomato", "ketchup" },
			Fries = { Kind = "fries", Size = "M", Salt = "Normal" }, Drink = { Flavor = "cola", Size = "M", Ice = true } },
		Hello = "Morning! The usual, if you remember it.", Happy = "Best stop on my route.", Unhappy = "Hm. Not like last time." },
	{ Id = "pip", Name = "Pip Moreno", Job = "Skateboarder", Kind = "kid", Rank = 1,
		Look = { Skin = c(200, 150, 110), Shirt = c(240, 120, 60), Pants = c(60, 70, 110), Hair = c(40, 30, 25), Hat = "Cap" },
		Favorite = { Bun = "bun_classic", Patty = "beef", Count = 1, Doneness = "Well", Stack = { "cheddar", "ketchup" },
			Fries = { Kind = "fries", Size = "S", Salt = "Extra" }, Drink = { Flavor = "orange_soda", Size = "S", Ice = false } },
		Hello = "Cheeseburger! Extra salty fries!", Happy = "Sick!", Unhappy = "Aww..." },
	{ Id = "okafor", Name = "Dr. Ada Okafor", Job = "Night-shift doctor", Kind = "rusher", Rank = 2,
		Look = { Skin = c(110, 70, 50), Shirt = c(150, 200, 210), Pants = c(150, 200, 210), Hair = c(25, 20, 20) },
		Favorite = { Bun = "bun_classic", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "lettuce", "pickles", "mustard" },
			Drink = { Flavor = "cola", Size = "S", Ice = true } },
		Hello = "Ten minutes before my shift. Can you do it?", Happy = "Lifesaver.", Unhappy = "I'll be late now." },
	{ Id = "reuben", Name = "Grandpa Reuben", Job = "Retired sailor", Kind = "walkin", Rank = 2,
		Look = { Skin = c(230, 190, 160), Shirt = c(60, 80, 120), Pants = c(90, 80, 60), Hair = c(230, 230, 230), Hat = "Captain" },
		Favorite = { Bun = "bun_classic", Patty = "beef", Count = 1, Doneness = "Well", Stack = { "onion", "pickles", "mustard", "ketchup" },
			Fries = { Kind = "fries", Size = "M", Salt = "None" }, Drink = { Flavor = "lemon_lime", Size = "M", Ice = false } },
		Hello = "No salt on the fries. Doctor's orders.", Happy = "Shipshape, that.", Unhappy = "Hmph. Overboard with it." },
	{ Id = "mae", Name = "Auntie Mae", Job = "Retired baker", Kind = "picky", Rank = 3,
		Look = { Skin = c(150, 100, 70), Shirt = c(230, 120, 150), Pants = c(120, 80, 100), Hair = c(200, 200, 205), Hat = "Sunhat" },
		Favorite = { Bun = "bun_sesame", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "cheddar", "lettuce", "tomato", "onion", "mayo" },
			Fries = { Kind = "fries", Size = "S", Salt = "Normal" }, Drink = { Flavor = "lemon_lime", Size = "S", Ice = true } },
		Hello = "A bun is a promise, dear. Keep it neat.", Happy = "Now that's a tidy burger.", Unhappy = "Crooked as a Sunday hat." },
	{ Id = "priya", Name = "Priya Lal", Job = "Marathon runner", Kind = "healthy", Rank = 3,
		Look = { Skin = c(170, 120, 90), Shirt = c(100, 200, 190), Pants = c(50, 50, 60), Hair = c(30, 25, 25), Hat = "Headband" },
		Favorite = { Bun = "bun_classic", Patty = "veggie", Count = 1, Doneness = "Medium", Stack = { "lettuce", "tomato", "onion", "pickles" },
			Drink = { Flavor = "lemon_lime", Size = "S", Ice = true } },
		Hello = "Just finished twenty kilometres. Veggie, please!", Happy = "Perfect fuel.", Unhappy = "I'll run it off. Somehow." },
	{ Id = "dobbs", Name = "Coach Dobbs", Job = "Gym teacher", Kind = "hungry", Rank = 4,
		Look = { Skin = c(220, 170, 130), Shirt = c(200, 50, 50), Pants = c(40, 40, 40), Hair = c(90, 60, 40), Hat = "Visor" },
		Favorite = { Bun = "bun_sesame", Patty = "beef", Count = 2, Doneness = "Well", Stack = { "cheddar", "bacon", "lettuce", "bbq" },
			Fries = { Kind = "fries", Size = "L", Salt = "Extra" }, Drink = { Flavor = "cola", Size = "L", Ice = true } },
		Hello = "Double stack! Let's go, team!", Happy = "That's a gold medal burger!", Unhappy = "Two laps for that one, chef." },
	{ Id = "theo", Name = "Theo Brandt", Job = "Firefighter", Kind = "grill_fan", Rank = 5,
		Look = { Skin = c(240, 200, 170), Shirt = c(60, 60, 70), Pants = c(200, 160, 60), Hair = c(200, 120, 60) },
		Favorite = { Bun = "bun_brioche", Patty = "beef", Count = 1, Doneness = "Rare", Stack = { "swiss", "onion", "mustard" },
			Fries = { Kind = "curly_fries", Size = "M", Salt = "Normal" }, Drink = { Flavor = "root_beer", Size = "M", Ice = true } },
		Hello = "Rare. I put out fires, I don't eat them.", Happy = "Now that's how you handle heat.", Unhappy = "Overcooked. I'd know." },
	{ Id = "lina", Name = "Lina Sato-Hale", Job = "Architect", Kind = "picky", Rank = 6,
		Look = { Skin = c(240, 210, 180), Shirt = c(30, 30, 35), Pants = c(30, 30, 35), Hair = c(20, 20, 25), Hat = "None" },
		Favorite = { Bun = "bun_brioche", Patty = "chicken", Count = 1, Doneness = "Well", Stack = { "swiss", "lettuce", "tomato", "pickles", "mayo" },
			Drink = { Flavor = "iced_tea", Size = "M", Ice = true } },
		Hello = "Structure matters. Centre everything, please.", Happy = "Beautifully engineered.", Unhappy = "This would not pass inspection." },
	{ Id = "bea", Name = "Bea Fontaine", Job = "Florist", Kind = "healthy", Rank = 7,
		Look = { Skin = c(250, 220, 200), Shirt = c(240, 200, 210), Pants = c(120, 160, 120), Hair = c(230, 190, 90), Hat = "Flower" },
		Favorite = { Bun = "bun_sesame", Patty = "veggie", Count = 1, Doneness = "Medium", Stack = { "lettuce", "tomato", "onion", "pickles", "mustard" },
			Fries = { Kind = "fries", Size = "S", Salt = "None" }, Drink = { Flavor = "lemon_lime", Size = "S", Ice = true } },
		Hello = "Something green and pretty, please!", Happy = "Like a bouquet!", Unhappy = "Wilted, I'm afraid." },
	{ Id = "dario", Name = "Dario Vitale", Job = "Taxi driver", Kind = "rusher", Rank = 8,
		Look = { Skin = c(210, 160, 120), Shirt = c(250, 210, 60), Pants = c(50, 50, 60), Hair = c(30, 25, 20), Hat = "Flatcap" },
		Favorite = { Bun = "bun_classic", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "pepper_jack", "jalapenos", "ketchup" },
			Fries = { Kind = "fries", Size = "S", Salt = "Normal" }, Drink = { Flavor = "cola", Size = "M", Ice = true } },
		Hello = "Meter's running, my friend!", Happy = "Five stars, like my rating!", Unhappy = "I've had faster red lights." },
	{ Id = "fern", Name = "Fern Calloway", Job = "Librarian", Kind = "walkin", Rank = 10,
		Look = { Skin = c(200, 150, 120), Shirt = c(120, 90, 140), Pants = c(80, 70, 60), Hair = c(110, 60, 40), Hat = "None" },
		Favorite = { Bun = "bun_brioche", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "swiss", "mushrooms", "onion", "special" },
			Fries = { Kind = "sweet_potato_fries", Size = "S", Salt = "Normal" }, Drink = { Flavor = "iced_tea", Size = "S", Ice = false } },
		Hello = "Quietly, please. And mushrooms.", Happy = "A well-written burger.", Unhappy = "Hm. Overdue." },
	{ Id = "otis", Name = "Otis Grady", Job = "Long-haul trucker", Kind = "hungry", Rank = 11,
		Look = { Skin = c(160, 110, 80), Shirt = c(150, 60, 50), Pants = c(60, 80, 120), Hair = c(60, 50, 40), Hat = "Trucker" },
		Favorite = { Bun = "bun_pretzel", Patty = "beef", Count = 3, Doneness = "Well", Stack = { "cheddar", "bacon", "onion", "pickles", "bbq" },
			Fries = { Kind = "curly_fries", Size = "L", Salt = "Extra" }, Drink = { Flavor = "root_beer", Size = "L", Ice = true } },
		Hello = "Six hundred miles to go. Fill me up.", Happy = "Now that's road food.", Unhappy = "Coulda stopped at the gas station." },
	{ Id = "juno", Name = "Juno Park", Job = "Streamer", Kind = "walkin", Rank = 12,
		Look = { Skin = c(240, 210, 180), Shirt = c(180, 100, 240), Pants = c(40, 40, 60), Hair = c(240, 120, 200), Hat = "Headphones" },
		Favorite = { Bun = "bun_brioche", Patty = "wagyu", Count = 1, Doneness = "Medium", Stack = { "pepper_jack", "avocado", "spicy_mayo" },
			Fries = { Kind = "sweet_potato_fries", Size = "M", Salt = "Normal" }, Drink = { Flavor = "cherry_cola", Size = "M", Ice = true } },
		Hello = "Chat says get the wagyu. Chat is right.", Happy = "Chat is going wild!", Unhappy = "Chat is... not impressed." },
	{ Id = "ravi", Name = "Ravi Mehta", Job = "Visiting chef", Kind = "grill_fan", Rank = 14,
		Look = { Skin = c(150, 100, 70), Shirt = c(245, 245, 245), Pants = c(40, 40, 45), Hair = c(20, 20, 20), Hat = "ChefHat" },
		Favorite = { Bun = "bun_pretzel", Patty = "wagyu", Count = 1, Doneness = "Rare", Stack = { "blue_cheese", "mushrooms", "fried_egg" },
			Fries = { Kind = "fries", Size = "M", Salt = "Normal" }, Drink = { Flavor = "iced_tea", Size = "M", Ice = true } },
		Hello = "A chef on holiday still notices everything.", Happy = "I would serve this in my own kitchen.", Unhappy = "Ah. The heat got away from you." },
	{ Id = "sunny", Name = "Sunny Delgado", Job = "Surf instructor", Kind = "walkin", Rank = 16,
		Look = { Skin = c(200, 140, 100), Shirt = c(60, 190, 220), Pants = c(240, 220, 160), Hair = c(250, 220, 120), Hat = "None" },
		Favorite = { Bun = "bun_sesame", Patty = "chicken", Count = 1, Doneness = "Well", Stack = { "pepper_jack", "avocado", "lettuce", "tomato", "special" },
			Fries = { Kind = "onion_rings", Size = "M", Salt = "Normal" }, Drink = { Flavor = "orange_soda", Size = "L", Ice = true } },
		Hello = "Totally starving after the morning waves.", Happy = "Gnarly good!", Unhappy = "Wipeout, dude." },
} :: { Regular }

local byId: { [string]: Regular } = {}
for _, regular in Regulars.List do
	byId[regular.Id] = regular
end
Regulars.ById = byId

-- Loyalty badges: total points earned from a regular (sum of their scores) -> tip bonus.
Regulars.Loyalty = {
	{ Name = "Bronze", Points = 300, TipBonus = 0.05 },
	{ Name = "Silver", Points = 1000, TipBonus = 0.1 },
	{ Name = "Gold", Points = 2500, TipBonus = 0.2 },
}
-- Share of a day's customers who are regulars (when enough regulars are unlocked).
Regulars.Share = 0.5

function Regulars.get(id: string?): Regular?
	return if id then byId[id] else nil
end

-- The badge for `points` loyalty (nil below bronze).
function Regulars.badge(points: number): { Name: string, Points: number, TipBonus: number }?
	local best = nil
	for _, badge in Regulars.Loyalty do
		if points >= badge.Points then
			best = badge
		end
	end
	return best
end

return Regulars
