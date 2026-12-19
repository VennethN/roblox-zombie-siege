-- Offline checks of the quality and pantry rules (Shared.Quality, Shared.PantryMath). Run from the
-- repository root:
--   lune run tests/check_quality.luau
local process = require("@lune/process")
local load = require("./lib/load")

local Quality = load("src/shared/Quality")
local PantryMath = load("src/shared/PantryMath")
local Economy = load("src/shared/Config/Economy")

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

-- Ratings
check(Quality.rating(0) == 1, "quality 0 should rate 1")
check(Quality.rating(1) == 5, "quality 1 should rate 5")
check(Quality.rating(Economy.Rating[4]) == 5 and Quality.rating(Economy.Rating[4] - 0.001) == 4, "rating 5 threshold off")
-- Perfect cooking with 1-star ingredients rates 4, with 3-star ingredients 5.
check(Quality.rating(Quality.dish({ 1, 1, 1 }, { 1, 1 })) == 4, "perfect cooking with 1-star ingredients should rate 4")
check(Quality.rating(Quality.dish({ 1, 1 }, { 3, 3 })) == 5, "perfect cooking with 3-star ingredients should rate 5")
check(Quality.rating(Quality.dish({ 0, 0 }, { 3 })) <= 2, "burnt cooking should rate 2 or less")
-- Pay, tips, XP
check(Quality.pay(100, 3, 1) == 100 and Quality.pay(100, 5, 1) == 150, "pay by rating off")
check(Quality.tip(100, 2, 0.2, 1) == 0, "no tip below a rating of 3")
check(Quality.tip(100, 5, 0.2, 1) == 20, "full tip should be price * share")
check(Quality.xp(0, 1, 1) < 0 and Quality.xp(4, 5, 1) > Quality.xp(0, 5, 1), "XP by tier and rating off")
-- Fish sizes and quality
local small = Quality.fishSize("trout", 0, 0)
local big = Quality.fishSize("trout", 1, 0)
check(small == 25 and big == 60, "fish size range off: " .. small .. " .. " .. big)
check(Quality.fish("trout", 60) == 3 and Quality.fish("trout", 25) == 1, "fish quality by size off")
check(Quality.fishSize("trout", 0.5, 0.25) > Quality.fishSize("trout", 0.5, 0), "the rod's size bonus should help")
check(Quality.garden(0) == 1 and Quality.garden(2) == 3, "garden quality by watering off")
check(Quality.sellValue("pike", 3, 2) == math.floor(30 * Economy.SellQuality[3] * 2 + 0.5), "sell value off")

-- Pantry
local pantry = {}
check(PantryMath.add(pantry, "perch", 2, 5, 4) == 4, "capacity should cap an add")
check(PantryMath.total(pantry) == 4 and PantryMath.count(pantry, "perch") == 4, "count after add off")
check(PantryMath.add(pantry, "perch", 3, 1, 10) == 1, "add a 3-star perch")
local taken = PantryMath.take(pantry, "perch", 2)
check(taken and taken[1] == 3 and taken[2] == 2, "take should give the best first")
check(PantryMath.take(pantry, "perch", 9) == nil and PantryMath.count(pantry, "perch") == 3, "a short take should take nothing")
PantryMath.restore(pantry, "perch", { 3 })
check(PantryMath.count(pantry, "perch", 3) == 1, "restore should give back the stars taken")
PantryMath.add(pantry, "butter", 2, 1, 100)
PantryMath.add(pantry, "lemon", 2, 1, 100)
check(PantryMath.canMake(pantry, "pan_fried_perch"), "should be able to make pan-fried perch")
check(not PantryMath.canMake(pantry, "garden_salad"), "should not be able to make a salad")
local missing = PantryMath.missing(pantry, "garden_salad")
check(#missing == 3, "a salad should be missing 3 ingredients, not " .. #missing)
local all = PantryMath.take(pantry, "butter", 1)
check(all and pantry.butter == nil, "an empty stack should be removed")

if #failures > 0 then
	print(string.format("%d problem(s):", #failures))
	for _, message in failures do
		print("  - " .. message)
	end
	process.exit(1)
end
print("Quality and pantry checks passed")
