-- How quality works, in one place (docs/DESIGN.md, "Quality"). Pure functions: no services, safe on both
-- sides and in the offline tests (tests/check_quality.luau).
--
--   Ingredients have 1 to 3 stars. A dish's quality (0..1) is mostly its cooking (the minigame scores) and
--   partly its ingredients; it becomes a 1-5 rating, and the rating sets the price, the tip and the
--   reputation the dish earns.
local Economy = require(script.Parent.Config.Economy)
local Items = require(script.Parent.Config.Items)

local Quality = {}

-- One ingredient's share of a dish: 1 star 0.5, 2 stars 0.75, 3 stars 1.
function Quality.ingredientScore(stars: number): number
	return 0.5 + 0.25 * (math.clamp(stars, 1, 3) - 1)
end

-- A dish's quality from its step scores (0..1 each) and the qualities of the ingredients that went in.
function Quality.dish(stepScores: { number }, ingredientStars: { number }): number
	local cook = 0
	for _, score in stepScores do
		cook += math.clamp(score, 0, 1)
	end
	cook = if #stepScores > 0 then cook / #stepScores else 0.5
	local ingredients = 0
	for _, stars in ingredientStars do
		ingredients += Quality.ingredientScore(stars)
	end
	ingredients = if #ingredientStars > 0 then ingredients / #ingredientStars else 0.75
	return math.clamp(Economy.CookShare * cook + (1 - Economy.CookShare) * ingredients, 0, 1)
end

-- A dish's quality (0..1) as a 1-5 rating.
function Quality.rating(quality: number): number
	local rating = 1
	for index, threshold in Economy.Rating do
		if quality >= threshold then
			rating = index + 1
		end
	end
	return rating
end

-- What a guest pays for a dish (before the tip).
function Quality.pay(price: number, rating: number, purse: number): number
	return math.max(1, math.floor(price * Economy.RatingPay[math.clamp(rating, 1, 5)] * purse + 0.5))
end

-- The tip: `share` of the price, scaled by how much patience was left (0..1) and the rating; nothing
-- below a rating of 3.
function Quality.tip(price: number, rating: number, share: number, patienceLeft: number, bonus: number?): number
	if rating < 3 or share <= 0 then
		return 0
	end
	local speed = 0.5 + 0.5 * math.clamp(patienceLeft, 0, 1)
	local amount = price * share * speed * (rating / 5) * (bonus or 1)
	return math.floor(amount + 0.5)
end

-- Reputation XP for serving a dish of `tier` at `rating` to a guest with `repMultiplier`.
function Quality.xp(tier: number, rating: number, repMultiplier: number): number
	local base = Economy.DishXP[math.clamp(tier, 0, 4)] or 10
	return math.floor(base * Economy.RatingXP[math.clamp(rating, 1, 5)] * repMultiplier + 0.5)
end

-- A fish's quality from its size: the top quarter of its range 3 stars, above 40% 2, else 1.
function Quality.fish(itemId: string, size: number): number
	local item = Items.get(itemId)
	local range = item and item.Size
	if not range then
		return 2
	end
	local t = (size - range[1]) / math.max(1, range[2] - range[1])
	return if t >= 0.75 then 3 elseif t >= 0.4 then 2 else 1
end

-- A fish's size (cm) from a 0..1 roll plus the rod's size bonus.
function Quality.fishSize(itemId: string, roll: number, sizeBonus: number): number
	local item = Items.get(itemId)
	local range = item and item.Size or { 20, 40 }
	-- Bigger fish are rarer: square the roll, then lift it by the rod's bonus.
	local t = math.clamp(roll * roll + sizeBonus, 0, 1)
	return math.floor((range[1] + (range[2] - range[1]) * t) * 10 + 0.5) / 10
end

-- A hunted animal's quality: a head shot 3 stars, a body shot 2.
function Quality.game(headShot: boolean): number
	return if headShot then 3 else 2
end

-- A garden harvest's quality from how many times the bed was watered.
function Quality.garden(waterings: number): number
	return if waterings >= 2 then 3 elseif waterings >= 1 then 2 else 1
end

-- What the market pays for `count` of an ingredient at `stars`.
function Quality.sellValue(itemId: string, stars: number, count: number): number
	local item = Items.get(itemId)
	if not item then
		return 0
	end
	return math.floor(item.Value * Economy.SellQuality[math.clamp(stars, 1, 3)] * count + 0.5)
end

return Quality
