-- Offline checks that the game's data fits together: every recipe uses known ingredients and stations,
-- every ingredient comes from somewhere and goes into some dish, zones name real fish, animals and forage
-- kinds, prices make cooking worth more than selling raw, unlocks climb with reputation, goals count known
-- stats. Run from the repository root:
--   lune run tests/check_config.luau
local process = require("@lune/process")
local load = require("./lib/load")

local Items = load("src/shared/Config/Items")
local Recipes = load("src/shared/Config/Recipes")
local Stations = load("src/shared/Config/Stations")
local Zones = load("src/shared/Config/Zones")
local Animals = load("src/shared/Config/Animals")
local Crops = load("src/shared/Config/Crops")
local Tools = load("src/shared/Config/Tools")
local Upgrades = load("src/shared/Config/Upgrades")
local Customers = load("src/shared/Config/Customers")
local Economy = load("src/shared/Config/Economy")
local Goals = load("src/shared/Config/Goals")
local Shops = load("src/shared/Config/Shops")

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

-- Items
local seen = {}
for _, item in Items.List do
	check(not seen[item.Id], "duplicate item " .. item.Id)
	seen[item.Id] = true
	check(typeof(item.Emoji) == "string" and #item.Emoji > 0, item.Id .. " has no emoji")
	check(item.Value > 0, item.Id .. " has no value")
	check(table.find(Items.Categories, item.Category) ~= nil, item.Id .. " has an unknown category")
	if item.Category == "Staple" then
		check(typeof(item.Price) == "number" and item.Price > 0, item.Id .. " is a staple without a price")
	end
	if item.Size then
		check(item.Size[1] < item.Size[2], item.Id .. " size range is backwards")
		check(item.Rarity ~= nil, item.Id .. " has a size but no rarity")
	end
end

-- Where each ingredient comes from
local source: { [string]: string } = {}
for _, water in Zones.Fishing do
	for _, fish in water.Fish do
		check(Items.get(fish) ~= nil, "fishing " .. water.Id .. " names unknown fish " .. fish)
		check(Items.get(fish) and Items.get(fish).Size ~= nil, fish .. " is fished but has no size range")
		source[fish] = "fishing"
	end
end
for _, ground in Zones.Hunting do
	for animalId, count in ground.Animals do
		local animal = Animals.get(animalId)
		check(animal ~= nil, "hunting " .. ground.Id .. " names unknown animal " .. animalId)
		check(count > 0, "hunting " .. ground.Id .. " has no " .. animalId)
		if animal then
			check(Items.get(animal.Item) ~= nil, animalId .. " gives unknown item " .. animal.Item)
			source[animal.Item] = "hunting"
		end
	end
end
for _, ground in Zones.Forage do
	for kind, count in ground.Nodes do
		local node = Zones.ForageNodes[kind]
		check(node ~= nil, "forage " .. ground.Id .. " names unknown node kind " .. kind)
		check(count > 0, "forage " .. ground.Id .. " grows no " .. kind)
		if node then
			check(Items.get(node.Item) ~= nil, "node " .. kind .. " gives unknown item " .. node.Item)
			source[node.Item] = "forage"
		end
	end
end
for _, crop in Crops.List do
	check(Items.get(crop.Item) ~= nil, "crop " .. crop.Id .. " grows unknown item " .. crop.Item)
	source[crop.Item] = "garden"
end
for _, item in Items.List do
	if item.Category == "Staple" then
		source[item.Id] = "market"
	end
	check(source[item.Id] ~= nil, item.Id .. " can't be got anywhere")
end

-- Recipes
local used: { [string]: boolean } = {}
local recipeIds = {}
for _, recipe in Recipes.List do
	check(not recipeIds[recipe.Id], "duplicate recipe " .. recipe.Id)
	recipeIds[recipe.Id] = true
	check(recipe.Tier >= 0 and recipe.Tier <= 4, recipe.Id .. " has a tier outside 0..4")
	check((recipe.Tier == 0) == (recipe.Cost == 0), recipe.Id .. ": tier 0 recipes are free, others cost")
	check(#recipe.Steps >= 1, recipe.Id .. " has no steps")
	check(recipe.Steps[#recipe.Steps].Station == "Plate" or #recipe.Steps == 1, recipe.Id .. " should end at the plating pass")
	local rawValue = 0
	for _, need in recipe.Ingredients do
		local item = Items.get(need.Item)
		check(item ~= nil, recipe.Id .. " uses unknown item " .. tostring(need.Item))
		check(need.N >= 1, recipe.Id .. " uses none of " .. tostring(need.Item))
		used[need.Item] = true
		if item then
			rawValue += item.Value * Economy.SellQuality[2] * need.N
		end
	end
	for _, step in recipe.Steps do
		check(Stations.get(step.Station) ~= nil, recipe.Id .. " uses unknown station " .. tostring(step.Station))
		local allowed = Stations.Allowed[step.Station]
		check(allowed and allowed[step.Game], recipe.Id .. ": " .. tostring(step.Game) .. " can't be played at " .. tostring(step.Station))
		check(Stations.Minigames[step.Game] ~= nil, recipe.Id .. " uses unknown minigame " .. tostring(step.Game))
	end
	-- A 3-rated plate should earn clearly more than selling its ingredients raw at 2 stars.
	check(recipe.Price >= rawValue * 1.5, string.format("%s: price %d is not worth cooking (raw %d)", recipe.Id, recipe.Price, rawValue))
end
for _, item in Items.List do
	check(used[item.Id], item.Id .. " is in no recipe")
end
for _, id in Economy.Start.Menu do
	local recipe = Recipes.get(id)
	check(recipe and recipe.Tier == 0, "the starting menu has " .. id .. ", which isn't a starting recipe")
end
check(#Economy.Start.Menu <= Economy.menuSize(0), "the starting menu is longer than a 0-star menu")
for item in Economy.Start.Pantry do
	check(Items.get(item) ~= nil, "the starting pantry has unknown item " .. item)
end

-- Tools and upgrades: prices climb with tiers
for list, name in { [Tools.Rods] = "rods", [Tools.Bows] = "bows" } do
	for index, tool in list do
		check(tool.Tier == index, name .. " tiers out of order at " .. tool.Id)
		if index > 1 then
			check(tool.Price > list[index - 1].Price, name .. " price doesn't climb at " .. tool.Id)
		end
	end
end
check(Tools.rod(Economy.Start.Tools.Rod).Id == Economy.Start.Tools.Rod, "starting rod unknown")
check(Tools.bow(Economy.Start.Tools.Bow).Id == Economy.Start.Tools.Bow, "starting bow unknown")
for n = Upgrades.Tables.Start + 1, Upgrades.Tables.Max do
	check(Upgrades.Tables.Prices[n] ~= nil, "no price for table " .. n)
end
for n = Upgrades.Beds.Start + 1, Upgrades.Beds.Max do
	check(Upgrades.Beds.Prices[n] ~= nil, "no price for bed " .. n)
end
for _, decor in Upgrades.Decor do
	check(decor.Ambiance > 0 and decor.Price > 0, "decor " .. decor.Id .. " has no ambiance or price")
end
for id in Upgrades.Stations do
	local station = Stations.get(id)
	check(station and not station.Owned, "upgrade station " .. id .. " should be an unowned station")
end

-- Customers
local weight = 0
for _, kind in Customers.Kinds do
	weight += kind.Weight
	check(kind.Patience > 20, kind.Id .. " patience too short")
end
check(weight > 0, "no customer weights")
check(Customers.interval(0, 0, 3) >= 8 and Customers.interval(5, 200, 7) >= 8, "arrival interval below the floor")

-- Economy and goals
for index = 2, #Economy.StarXP do
	check(Economy.StarXP[index] > Economy.StarXP[index - 1], "star XP doesn't climb at " .. index)
end
check(Economy.stars(0) == 0 and Economy.stars(Economy.StarXP[1]) == 1 and Economy.stars(1e9) == 5, "Economy.stars is off")
for _, goal in Goals.List do
	check(table.find(Goals.Stats, goal.Stat) ~= nil, "goal " .. goal.Id .. " counts unknown stat " .. goal.Stat)
	check(goal.Need >= 1 and goal.Reward > 0, "goal " .. goal.Id .. " needs a target and a reward")
end
for _, shop in Shops.List do
	check(Shops.get(shop.Id) == shop, "shop lookup broken for " .. shop.Id)
end

if #failures > 0 then
	print(string.format("%d problem(s):", #failures))
	for _, message in failures do
		print("  - " .. message)
	end
	process.exit(1)
end
print(string.format("Config checks passed: %d items, %d recipes, %d animals, %d crops, %d goals", #Items.List, #Recipes.List, #Animals.List, #Crops.List, #Goals.List))
