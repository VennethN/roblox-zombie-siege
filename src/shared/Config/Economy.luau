-- The numbers that tie the game together: what a new player starts with, reputation stars, how a dish's
-- quality turns into a rating and coins (Shared.Quality uses these), the market and saving.
local Economy = {}

-- A new restaurant. The pantry staples let the first salad, soup and perch be cooked as soon as the
-- missing wild ingredient is gathered.
Economy.Start = {
	Coins = 150,
	Tools = { Rod = "rod_willow", Bow = "bow_hunting", Snares = 2, Hound = false },
	Pantry = {
		butter = 4,
		lemon = 3,
		olive_oil = 3,
		cream = 2,
		flour = 2,
		sugar = 2,
		onion = 2,
		lettuce = 2,
		tomato = 2,
	} :: { [string]: number }, -- given at quality 2
	Menu = { "garden_salad", "mushroom_soup", "pan_fried_perch" },
}

-- Reputation: XP needed for each star (index 1 = 1 star ... 5 = 5 stars).
Economy.StarXP = { 250, 1000, 3000, 7500, 16000 }
Economy.MaxStars = 5

-- How many dishes the menu can hold at each star level (index = stars + 1).
Economy.MenuSize = { 3, 4, 5, 6, 6, 7 }

-- Dish quality (0..1) to rating (1..5): the lowest quality for ratings 2, 3, 4 and 5.
Economy.Rating = { 0.35, 0.55, 0.72, 0.88 }
-- What a rating does to the price (index = rating).
Economy.RatingPay = { 0.6, 0.8, 1.0, 1.2, 1.5 }
-- Reputation XP from a rating (multiplier, index = rating); low ratings lose XP.
Economy.RatingXP = { -0.5, 0.25, 1.0, 1.5, 2.2 }
-- Base XP for serving a dish of a tier.
Economy.DishXP = { [0] = 10, [1] = 16, [2] = 24, [3] = 34, [4] = 46 }
-- Reputation lost when a guest leaves without being served.
Economy.WalkoutXP = -12
-- Dish quality: share from cooking (the minigames); the rest comes from ingredient quality.
Economy.CookShare = 0.7

-- The market: what it pays for an ingredient by its quality (multiplier on Items.Value, index = quality).
Economy.SellQuality = { 1.0, 1.5, 2.2 }
-- Staples bought at the market are always this quality.
Economy.StapleQuality = 2

Economy.MaxPlots = 6 -- restaurants per server
Economy.AutosaveSeconds = 60
Economy.DataStore = "WildTable_Profiles_v1"
Economy.ProfileVersion = 1

-- Stars for an amount of reputation XP.
function Economy.stars(xp: number): number
	local stars = 0
	for index, need in Economy.StarXP do
		if xp >= need then
			stars = index
		end
	end
	return stars
end

-- The XP at the start of the current star and at the next one (nil next at 5 stars).
function Economy.starRange(xp: number): (number, number?)
	local stars = Economy.stars(xp)
	local from = if stars == 0 then 0 else Economy.StarXP[stars]
	return from, Economy.StarXP[stars + 1]
end

function Economy.menuSize(stars: number): number
	return Economy.MenuSize[math.clamp(stars, 0, #Economy.MenuSize - 1) + 1]
end

return Economy
