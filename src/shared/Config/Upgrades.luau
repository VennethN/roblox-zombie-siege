-- Restaurant upgrades, sold at the Builder's Yard (docs/DESIGN.md, "Growing the restaurant").
--   Stations: the oven and the grill (the prep board, stove and plating pass come with every restaurant).
--   Tables: more seats, so more guests at once.
--   Pantry: how many ingredients you can keep.
--   Beds: garden beds behind the restaurant.
--   Decor: ambiance points. Ambiance brings guests sooner, makes them more patient and tip more.
--   Waiter: carries dishes left on the pass to their table.
-- Every restaurant plot has a slot for each of these from the start (the world builds them hidden), so
-- buying one just reveals it.
local Upgrades = {}

export type Decor = { Id: string, Name: string, Price: number, Stars: number, Ambiance: number, Blurb: string }

Upgrades.Stations = {
	Oven = { Price = 500, Stars = 0 },
	Grill = { Price = 900, Stars = 0 },
} :: { [string]: { Price: number, Stars: number } }

-- Tables: Prices[n] is the price of the n-th table.
Upgrades.Tables = { Start = 2, Max = 8, Prices = { [3] = 200, [4] = 400, [5] = 800, [6] = 1500, [7] = 2800, [8] = 5000 } }

-- Pantry levels: capacity counts every ingredient unit you hold.
Upgrades.Pantry = {
	{ Level = 1, Name = "Larder", Capacity = 40, Price = 0, Stars = 0 },
	{ Level = 2, Name = "Cold Cellar", Capacity = 80, Price = 300, Stars = 0 },
	{ Level = 3, Name = "Walk-in Cooler", Capacity = 150, Price = 1200, Stars = 1 },
	{ Level = 4, Name = "Grand Pantry", Capacity = 300, Price = 4000, Stars = 3 },
}

-- Garden beds: Prices[n] is the price of the n-th bed.
Upgrades.Beds = { Start = 2, Max = 8, Prices = { [3] = 150, [4] = 300, [5] = 600, [6] = 1200, [7] = 2400, [8] = 4000 } }

Upgrades.Decor = {
	{ Id = "flowers", Name = "Wildflower Vases", Price = 150, Stars = 0, Ambiance = 5, Blurb = "Fresh meadow flowers on every table." },
	{ Id = "lanterns", Name = "String Lanterns", Price = 300, Stars = 0, Ambiance = 8, Blurb = "Warm light strung across the ceiling." },
	{ Id = "rug", Name = "Woven Rug", Price = 450, Stars = 1, Ambiance = 8, Blurb = "A thick rug in valley colours." },
	{ Id = "paintings", Name = "Valley Paintings", Price = 800, Stars = 1, Ambiance = 12, Blurb = "The lake, the pines and the cove, framed." },
	{ Id = "hearth", Name = "Stone Hearth", Price = 2500, Stars = 2, Ambiance = 20, Blurb = "A crackling fire in a stone fireplace." },
	{ Id = "aquarium", Name = "Lake Aquarium", Price = 6000, Stars = 3, Ambiance = 25, Blurb = "A tank of shimmering Stillwater perch." },
	{ Id = "chandelier", Name = "Iron Chandelier", Price = 9000, Stars = 4, Ambiance = 30, Blurb = "Candlelight from a wrought-iron crown." },
} :: { Decor }

Upgrades.Waiter = { Price = 2500, Stars = 2, Delay = 4 } -- seconds from the pass to the table

function Upgrades.decor(id: string?): Decor?
	for _, decor in Upgrades.Decor do
		if decor.Id == id then
			return decor
		end
	end
	return nil
end

function Upgrades.pantryLevel(level: number?): { Level: number, Name: string, Capacity: number, Price: number, Stars: number }
	local levels = Upgrades.Pantry
	return levels[math.clamp(level or 1, 1, #levels)]
end

return Upgrades
