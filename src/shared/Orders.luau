-- What customers order (docs/DESIGN.md, "Orders"). An order is a burger (bun, patties at a doneness, and a
-- stack of cheese, toppings and sauces from the bottom bun up), and maybe fries and a drink. Regulars order
-- their favourite; everyone else orders what suits their kind (Config.Customers). Only items unlocked at the
-- diner's rank are ever ordered. Pure: no services.
local Menu = require(script.Parent.Config.Menu)
local Customers = require(script.Parent.Config.Customers)
local Regulars = require(script.Parent.Config.Regulars)

local Orders = {}

export type Burger = {
	Bun: string,
	Patty: string, -- Menu patty id
	Count: number, -- patties
	Doneness: string, -- "Rare", "Medium" or "Well" (Menu.Patties[Patty].Doneness)
	Stack: { string }, -- bottom to top between the buns, patties included (the bun goes under and over it)
}
export type Fries = { Kind: string, Size: string, Salt: string }
export type Drink = { Flavor: string, Size: string, Ice: boolean }
export type Order = { Burger: Burger, Fries: Fries?, Drink: Drink? }

local function pickWeighted(rng: Random, options: { string }, weightOf: (string) -> number): string?
	local total = 0
	for _, id in options do
		total += weightOf(id)
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, id in options do
		roll -= weightOf(id)
		if roll <= 0 then
			return id
		end
	end
	return options[#options]
end

local function unlockedIn(category: Menu.Category, unlocked: { [string]: boolean }, avoid: { string }?): { string }
	local out = {}
	for _, item in Menu.inCategory(category) do
		if unlocked[item.Id] and not (avoid and table.find(avoid, item.Id)) then
			table.insert(out, item.Id)
		end
	end
	return out
end

-- The full stack for `count` patties and the items that go on them: the first patty, then the items in
-- order, each extra patty going right after the first cheese (or right after the first patty).
function Orders.compose(patty: string, count: number, items: { string }): { string }
	local stack = { patty }
	local cheeseAt: number? = nil
	for _, id in items do
		table.insert(stack, id)
		local item = Menu.get(id)
		if not cheeseAt and item and item.Category == "Cheese" then
			cheeseAt = #stack
		end
	end
	for _ = 2, math.clamp(count, 1, 3) do
		table.insert(stack, (cheeseAt or 1) + 1, patty)
	end
	return stack
end

-- A regular's favourite at `rank`: locked items are swapped for basics or left out.
function Orders.favorite(regularId: string, rank: number): Order?
	local regular = Regulars.get(regularId)
	if not regular then
		return nil
	end
	local unlocked = Menu.unlocked(rank)
	local fav = regular.Favorite
	local patty = if unlocked[fav.Patty] then fav.Patty else "beef"
	local doneness = fav.Doneness
	local pattyInfo = Menu.Patties[patty]
	if pattyInfo and not table.find(pattyInfo.Doneness, doneness) then
		doneness = pattyInfo.Doneness[1]
	end
	local items = {}
	for _, id in fav.Stack do
		if unlocked[id] then
			table.insert(items, id)
		end
	end
	local order: Order = {
		Burger = {
			Bun = if unlocked[fav.Bun] then fav.Bun else "bun_classic",
			Patty = patty,
			Count = fav.Count,
			Doneness = doneness,
			Stack = Orders.compose(patty, fav.Count, items),
		},
	}
	if fav.Fries then
		order.Fries = { Kind = if unlocked[fav.Fries.Kind] then fav.Fries.Kind else "fries", Size = fav.Fries.Size, Salt = fav.Fries.Salt }
	end
	if fav.Drink then
		order.Drink = { Flavor = if unlocked[fav.Drink.Flavor] then fav.Drink.Flavor else "cola", Size = fav.Drink.Size, Ice = fav.Drink.Ice }
	end
	return order
end

-- A new order for a customer of `kindId` at a diner of `rank`.
function Orders.generate(rng: Random, kindId: string, rank: number): Order
	local kind = Customers.get(kindId) or Customers.Kinds[1]
	local unlocked = Menu.unlocked(rank)
	local prefers = kind.Prefers or {}
	local function weight(id: string): number
		return if table.find(prefers, id) then 4 else 1
	end

	local buns = unlockedIn("Bun", unlocked, kind.Avoids)
	local bun = pickWeighted(rng, buns, weight) or "bun_classic"

	local patties = unlockedIn("Patty", unlocked, kind.Avoids)
	-- Most people order beef; other patties are picked by those who prefer them, or now and then.
	local patty = pickWeighted(rng, patties, function(id)
		if table.find(prefers, id) then
			return 8
		end
		return if id == "beef" then 6 else 1
	end) or "beef"
	local pattyInfo = Menu.Patties[patty] or Menu.Patties.beef
	local doneness = pattyInfo.Doneness[rng:NextInteger(1, #pattyInfo.Doneness)]
	local count = rng:NextInteger(kind.Patties[1], kind.Patties[2])

	-- Cheese and toppings: at most one cheese, no repeats.
	local wanted = rng:NextInteger(kind.Toppings[1], kind.Toppings[2])
	local choices = unlockedIn("Topping", unlocked, kind.Avoids)
	local cheeses = unlockedIn("Cheese", unlocked, kind.Avoids)
	local items = {}
	if wanted > 0 and #cheeses > 0 and rng:NextNumber() < 0.6 then
		table.insert(items, pickWeighted(rng, cheeses, weight) :: string)
		wanted -= 1
	end
	for _ = 1, wanted do
		local pick = pickWeighted(rng, choices, weight)
		if not pick then
			break
		end
		table.insert(items, pick)
		table.remove(choices, table.find(choices, pick) :: number)
	end
	-- Sauces go among the toppings (never under the cheese).
	local sauces = unlockedIn("Sauce", unlocked, kind.Avoids)
	local sauceCount = rng:NextInteger(kind.Sauces[1], kind.Sauces[2])
	local firstFree = if #items > 0 and Menu.get(items[1]) and (Menu.get(items[1]) :: Menu.Item).Category == "Cheese" then 2 else 1
	for _ = 1, sauceCount do
		local pick = pickWeighted(rng, sauces, weight)
		if not pick then
			break
		end
		table.remove(sauces, table.find(sauces, pick) :: number)
		table.insert(items, rng:NextInteger(firstFree, #items + 1), pick)
	end

	local order: Order = {
		Burger = { Bun = bun, Patty = patty, Count = count, Doneness = doneness, Stack = Orders.compose(patty, count, items) },
	}
	if rng:NextNumber() < kind.FriesChance then
		local fries = pickWeighted(rng, unlockedIn("Fries", unlocked, kind.Avoids), weight) or "fries"
		local saltRoll = rng:NextNumber()
		order.Fries = {
			Kind = fries,
			Size = kind.Sizes[rng:NextInteger(1, #kind.Sizes)],
			Salt = if saltRoll < 0.15 then "None" elseif saltRoll < 0.75 then "Normal" else "Extra",
		}
	end
	if rng:NextNumber() < kind.DrinkChance then
		local flavor = pickWeighted(rng, unlockedIn("Drink", unlocked, kind.Avoids), weight) or "cola"
		order.Drink = { Flavor = flavor, Size = kind.Sizes[rng:NextInteger(1, #kind.Sizes)], Ice = rng:NextNumber() < 0.75 }
	end
	return order
end

-- The burger from the bottom bun to the top bun, as the build station stacks it.
function Orders.buildSequence(burger: Burger): { string }
	local out = { burger.Bun }
	for _, id in burger.Stack do
		table.insert(out, id)
	end
	table.insert(out, burger.Bun)
	return out
end

-- How many things are on the order (for waiting allowances and tips).
function Orders.items(order: Order): number
	return #order.Burger.Stack + (if order.Fries then 1 else 0) + (if order.Drink then 1 else 0)
end

-- Which stations an order needs.
function Orders.stations(order: Order): { [string]: boolean }
	return { Grill = true, Build = true, Fryer = order.Fries ~= nil, Drinks = order.Drink ~= nil }
end

-- Short text lines for a ticket ("2 × Beef, Medium", "Cheddar, Lettuce, Ketchup", "Fries M, extra salt").
function Orders.describe(order: Order): { string }
	local lines = {}
	local burger = order.Burger
	local patty = Menu.get(burger.Patty)
	table.insert(lines, string.format("%s%s · %s", if burger.Count > 1 then burger.Count .. " × " else "", if patty then patty.Name else burger.Patty, burger.Doneness))
	local names = {}
	for _, id in burger.Stack do
		if id ~= burger.Patty then
			local item = Menu.get(id)
			table.insert(names, if item then item.Name else id)
		end
	end
	local bun = Menu.get(burger.Bun)
	table.insert(lines, (if bun then bun.Name else burger.Bun) .. (if #names > 0 then ": " .. table.concat(names, ", ") else ""))
	if order.Fries then
		local fries = Menu.get(order.Fries.Kind)
		local salt = if order.Fries.Salt == "None" then ", no salt" elseif order.Fries.Salt == "Extra" then ", extra salt" else ""
		table.insert(lines, string.format("%s %s%s", if fries then fries.Name else order.Fries.Kind, order.Fries.Size, salt))
	end
	if order.Drink then
		local drink = Menu.get(order.Drink.Flavor)
		table.insert(lines, string.format("%s %s%s", if drink then drink.Name else order.Drink.Flavor, order.Drink.Size, if order.Drink.Ice then "" else ", no ice"))
	end
	return lines
end

return Orders
