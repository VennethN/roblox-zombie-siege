-- Pure operations on a profile's pantry ({ [itemId] = { count at 1 star, at 2 stars, at 3 stars } }). The
-- server's Pantry system wraps these with saving and notifications; the client uses them to show what can be
-- cooked. No services here (tests/check_quality.luau runs them offline).
local Recipes = require(script.Parent.Config.Recipes)

local PantryMath = {}

export type Pantry = { [string]: { number } }

local function stacksOf(pantry: Pantry, item: string, create: boolean): { number }?
	local stacks = pantry[item]
	if not stacks and create then
		stacks = { 0, 0, 0 }
		pantry[item] = stacks
	end
	return stacks
end

-- Every unit held, of every ingredient.
function PantryMath.total(pantry: Pantry): number
	local total = 0
	for _, stacks in pantry do
		total += (stacks[1] or 0) + (stacks[2] or 0) + (stacks[3] or 0)
	end
	return total
end

-- How many of `item` are held (at least `minStars`, default any).
function PantryMath.count(pantry: Pantry, item: string, minStars: number?): number
	local stacks = pantry[item]
	if not stacks then
		return 0
	end
	local total = 0
	for stars = math.clamp(minStars or 1, 1, 3), 3 do
		total += stacks[stars] or 0
	end
	return total
end

-- Adds up to `count` of `item` at `stars`, as many as fit under `capacity`; returns how many were added.
function PantryMath.add(pantry: Pantry, item: string, stars: number, count: number, capacity: number): number
	local room = math.max(0, capacity - PantryMath.total(pantry))
	local added = math.clamp(math.floor(count), 0, room)
	if added > 0 then
		local stacks = stacksOf(pantry, item, true) :: { number }
		local q = math.clamp(math.floor(stars), 1, 3)
		stacks[q] = (stacks[q] or 0) + added
	end
	return added
end

-- Takes `count` of `item`, best quality first (or worst first with bestFirst = false). Returns the star
-- of each unit taken, or nil (and takes nothing) if there are not enough.
function PantryMath.take(pantry: Pantry, item: string, count: number, bestFirst: boolean?): { number }?
	if count <= 0 then
		return {}
	end
	if PantryMath.count(pantry, item) < count then
		return nil
	end
	local stacks = stacksOf(pantry, item, false) :: { number }
	local taken = {}
	local order = if bestFirst == false then { 1, 2, 3 } else { 3, 2, 1 }
	for _, stars in order do
		while (stacks[stars] or 0) > 0 and #taken < count do
			stacks[stars] -= 1
			table.insert(taken, stars)
		end
	end
	if stacks[1] == 0 and stacks[2] == 0 and stacks[3] == 0 then
		pantry[item] = nil
	end
	return taken
end

-- Gives back units taken with `take` (used when a cook is cancelled).
function PantryMath.restore(pantry: Pantry, item: string, starsList: { number })
	if #starsList == 0 then
		return
	end
	local stacks = stacksOf(pantry, item, true) :: { number }
	for _, stars in starsList do
		local q = math.clamp(stars, 1, 3)
		stacks[q] = (stacks[q] or 0) + 1
	end
end

-- Whether the pantry holds everything one plate of `recipeId` needs.
function PantryMath.canMake(pantry: Pantry, recipeId: string): boolean
	local recipe = Recipes.get(recipeId)
	if not recipe then
		return false
	end
	for _, need in recipe.Ingredients do
		if PantryMath.count(pantry, need.Item) < need.N then
			return false
		end
	end
	return true
end

-- What is short for one plate of `recipeId`: { Item, Need, Have } for each missing ingredient.
function PantryMath.missing(pantry: Pantry, recipeId: string): { { Item: string, Need: number, Have: number } }
	local out = {}
	local recipe = Recipes.get(recipeId)
	if not recipe then
		return out
	end
	for _, need in recipe.Ingredients do
		local have = PantryMath.count(pantry, need.Item)
		if have < need.N then
			table.insert(out, { Item = need.Item, Need = need.N, Have = have })
		end
	end
	return out
end

return PantryMath
