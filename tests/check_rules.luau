-- Offline checks of the game data and the shared rules: the menu, kinds, regulars and upgrades fit together;
-- cooking, scoring and order generation behave as docs/DESIGN.md says. Run from the repository root:
--   lune run tests/check_rules.luau
local process = require("@lune/process")
local Random = require("./lib/random")
local load = require("./lib/load")

local Menu = load("src/shared/Config/Menu")
local Stations = load("src/shared/Config/Stations")
local Customers = load("src/shared/Config/Customers")
local Regulars = load("src/shared/Config/Regulars")
local Upgrades = load("src/shared/Config/Upgrades")
local Economy = load("src/shared/Config/Economy")
local Goals = load("src/shared/Config/Goals")
local Cooking = load("src/shared/Cooking")
local Scoring = load("src/shared/Scoring")
local Orders = load("src/shared/Orders")

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end
local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

-- Data fits together
local ids = {}
for _, item in Menu.List do
	check(not ids[item.Id], "duplicate menu item " .. item.Id)
	ids[item.Id] = true
	check(item.Rank >= 1 and item.Rank <= Economy.MaxRank, item.Id .. " unlocks outside the ranks")
	if item.Category == "Patty" then
		check(Menu.Patties[item.Id] ~= nil, item.Id .. " has no cooking info")
	elseif item.Category == "Fries" then
		check(Menu.Fries[item.Id] ~= nil, item.Id .. " has no frying info")
	end
end
for _, category in { "Bun", "Patty", "Cheese", "Topping", "Sauce", "Fries", "Drink" } do
	local rankOne = 0
	for _, item in Menu.inCategory(category) do
		if item.Rank == 1 then
			rankOne += 1
		end
	end
	check(category == "Cheese" or category == "Patty" or category == "Fries" or rankOne >= 1, category .. " has nothing at rank 1")
end
for kind, info in Menu.Patties do
	for _, doneness in info.Doneness do
		check(Stations.Grill.Targets[doneness] ~= nil, kind .. " allows unknown doneness " .. doneness)
	end
end
for _, kind in Customers.Kinds do
	for _, id in kind.Prefers or {} do
		check(Menu.get(id) ~= nil, kind.Id .. " prefers unknown item " .. id)
	end
	for _, id in kind.Avoids or {} do
		check(Menu.get(id) ~= nil, kind.Id .. " avoids unknown item " .. id)
	end
	check(kind.Patties[1] >= 1 and kind.Patties[2] <= 3, kind.Id .. " patty range out of 1..3")
end
for _, regular in Regulars.List do
	check(Customers.get(regular.Kind) ~= nil, regular.Id .. " is of unknown kind " .. regular.Kind)
	local fav = regular.Favorite
	for _, id in { fav.Bun, fav.Patty } do
		check(Menu.get(id) ~= nil, regular.Id .. " favourite uses unknown " .. id)
	end
	for _, id in fav.Stack do
		check(Menu.get(id) ~= nil, regular.Id .. " favourite stack uses unknown " .. id)
	end
	check(table.find(Menu.Patties[fav.Patty].Doneness, fav.Doneness) ~= nil, regular.Id .. " wants " .. fav.Patty .. " " .. fav.Doneness .. ", which isn't allowed")
	if fav.Fries then
		check(Menu.Fries[fav.Fries.Kind] ~= nil, regular.Id .. " favourite fries unknown")
	end
	if fav.Drink then
		check(Menu.get(fav.Drink.Flavor) ~= nil, regular.Id .. " favourite drink unknown")
	end
	-- At the rank they arrive, their favourite must still have a patty and a bun.
	local order = Orders.favorite(regular.Id, regular.Rank)
	check(order and #order.Burger.Stack >= 1, regular.Id .. " favourite empty at their rank")
end
for _, upgrade in Upgrades.List do
	check(upgrade.Price > 0, upgrade.Id .. " has no price")
	check(upgrade.Requires == nil or Upgrades.get(upgrade.Requires) ~= nil, upgrade.Id .. " requires unknown " .. tostring(upgrade.Requires))
	check(table.find(Upgrades.Groups, upgrade.Group) ~= nil, upgrade.Id .. " in unknown group")
end
check(Upgrades.seats({}) == 4 and Upgrades.seats({ seats_6 = true, seats_8 = true }) == 8, "seat counting off")
for _, goal in Goals.List do
	check(table.find(Goals.Stats, goal.Stat) ~= nil, "goal " .. goal.Id .. " counts unknown stat " .. goal.Stat)
end
check(Economy.rank(0) == 1 and Economy.rank(Economy.rankXP(2)) == 2 and Economy.rank(1e9) == Economy.MaxRank, "Economy.rank off")
for rank = 2, Economy.MaxRank do
	check(Economy.rankXP(rank) > Economy.rankXP(rank - 1), "rank XP doesn't climb at " .. rank)
end

-- Cooking: a beef patty on side A for 18 s then flipped and 18 s more is medium on both sides.
local G = Stations.Grill
local patty = { Kind = "beef", PlacedAt = 100, Flips = { 118 }, Heat = 1 }
local a, b, down = Cooking.pattySides(patty, 136)
check(near(a, 18 * G.Rate) and near(b, 18 * G.Rate) and down == "B", string.format("patty sides off: %.3f %.3f %s", a, b, down))
check(near(a, G.Targets.Medium), "18 s should be medium for beef")
patty.RemovedAt = 130
a, b = Cooking.pattySides(patty, 200)
check(near(b, 12 * G.Rate), "a removed patty should stop cooking")
check(Cooking.actionTime(99.8, 100) == 99.8 and Cooking.actionTime(98, 100) == 100 and Cooking.actionTime(100.5, 100) == 100, "actionTime bounds off")
check(near(Cooking.armOffset(0, Stations.Build.Period / 4), Stations.Build.Swing), "the arm should be at full swing a quarter period in")
check(near(Cooking.drinkLevel("M", { { Start = 0, Stop = 2 } }, true, 10), 2 * Stations.Drinks.Pour.M + Stations.Drinks.IceLevel), "drink level off")
check(Cooking.foam({ { Start = 0, Stop = 1 } }, 1 + Stations.Drinks.Settle, false) == 0, "foam should settle")

-- Scoring
check(near(Scoring.near(0.6, 0.6, 0.08, 0.3), 100) and near(Scoring.near(0.68, 0.6, 0.08, 0.3), 60) and Scoring.near(0.95, 0.6, 0.08, 0.3) == 0, "Scoring.near shape off")
local perfect = Scoring.patty({ Kind = "beef", A = 0.6, B = 0.6, Seasoned = false, TrayWait = 0 }, "Medium")
check(near(perfect, 100), "a perfect medium patty should score 100")
check(Scoring.patty({ Kind = "beef", A = 1.2, B = 0.6, Seasoned = true, TrayWait = 0 }, "Medium") <= 55, "a burnt side should hurt")
check(Scoring.patty({ Kind = "beef", A = 0.6, B = 0.6, Seasoned = false, TrayWait = G.TrayGrace + 30 }, "Medium") < 100, "a cooled patty should lose points")
local burger = { Bun = "bun_classic", Patty = "beef", Count = 1, Doneness = "Medium", Stack = { "beef", "cheddar", "ketchup" } }
local pieces = {
	{ Item = "bun_classic", Offset = 0 },
	{ Item = "beef", Offset = 0.02 },
	{ Item = "cheddar", Offset = 0 },
	{ Item = "ketchup", Amount = 1 },
	{ Item = "bun_classic", Offset = 0.05 },
}
check(Scoring.build(burger, pieces) >= 99, "a perfect build should score about 100, got " .. Scoring.build(burger, pieces))
local wrong = table.clone(pieces)
table.remove(wrong, 3)
check(Scoring.build(burger, wrong) < 95, "a missing cheese should cost points")
check(Scoring.drink({ Flavor = "cola", Size = "M", Ice = true }, { Flavor = "cola", Size = "M", Level = Stations.Drinks.Line, Ice = true }) >= 99, "a perfect drink should score 100")
check(Scoring.drink({ Flavor = "cola", Size = "M", Ice = true }, { Flavor = "cola", Size = "M", Level = 1.05, Ice = true }) < 50, "a spilled drink should score low")
check(Scoring.fries({ Kind = "fries", Size = "M", Salt = "Normal" }, { Kind = "fries", Cook = 1, Salt = 1, Size = "M", Fill = 1 }) >= 99, "perfect fries should score 100")
check(Scoring.waiting(5, 30, 4, 1) == 100 and Scoring.waiting(60, 30, 4, 1) < 60, "waiting score off")
check(Scoring.total({ Waiting = 100, Grill = 100, Build = 100 }, "walkin") == 100, "total of perfect stations should be 100")
check(Scoring.total({ Waiting = 100, Grill = 50, Build = 100 }, "grill_fan") < Scoring.total({ Waiting = 100, Grill = 50, Build = 100 }, "walkin"), "grill fans should care more about the grill")
local order = { Burger = burger }
check(Scoring.tip(order, 100, "walkin", 0) > Scoring.tip(order, 60, "walkin", 0), "better scores should tip more")

-- Orders: every kind at every rank orders only unlocked items, with a valid doneness and stack.
local rng = Random.new(42)
for _, kind in Customers.Kinds do
	for _, rank in { 1, 3, 6, 10, 20 } do
		local unlocked = Menu.unlocked(rank)
		for _ = 1, 20 do
			local o = Orders.generate(rng, kind.Id, rank)
			local bad = nil
			local function need(id: string)
				if not unlocked[id] then
					bad = id
				end
			end
			need(o.Burger.Bun)
			need(o.Burger.Patty)
			for _, id in o.Burger.Stack do
				need(id)
			end
			if o.Fries then
				need(o.Fries.Kind)
			end
			if o.Drink then
				need(o.Drink.Flavor)
			end
			check(bad == nil, string.format("%s at rank %d ordered locked %s", kind.Id, rank, tostring(bad)))
			local patties = 0
			for _, id in o.Burger.Stack do
				if id == o.Burger.Patty then
					patties += 1
				end
			end
			check(patties == o.Burger.Count, kind.Id .. " stack doesn't hold its patties")
			check(table.find(Menu.Patties[o.Burger.Patty].Doneness, o.Burger.Doneness) ~= nil, kind.Id .. " ordered a doneness its patty doesn't allow")
			for _, avoid in kind.Avoids or {} do
				check(not table.find(o.Burger.Stack, avoid), kind.Id .. " ordered " .. avoid .. ", which it avoids")
			end
		end
	end
end
local double = Orders.compose("beef", 2, { "cheddar", "lettuce" })
check(table.concat(double, ",") == "beef,cheddar,beef,lettuce", "compose should put the second patty after the cheese: " .. table.concat(double, ","))
check(#Orders.describe(Orders.favorite("gus", 1)) >= 3, "describe should give lines")

if #failures > 0 then
	print(string.format("%d problem(s):", #failures))
	for _, message in failures do
		print("  - " .. message)
	end
	process.exit(1)
end
print(string.format("Rule checks passed: %d menu items, %d kinds, %d regulars, %d upgrades, %d goals", #Menu.List, #Customers.Kinds, #Regulars.List, #Upgrades.List, #Goals.List))
