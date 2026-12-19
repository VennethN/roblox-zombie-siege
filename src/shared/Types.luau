-- Types shared by the server and the client: the saved profile (also what the client mirrors) and the
-- payloads of the remotes (docs/CONTRACT.md, "Remotes").
local Types = {}

-- Counts of one ingredient by quality: { [1] = n, [2] = n, [3] = n } (always three entries).
export type Stacks = { number }

export type BedState = { Crop: string, Planted: number, Ready: number, Water: number, LastWater: number }

export type Profile = {
	Version: number,
	Name: string, -- the restaurant's name
	Coins: number,
	XP: number, -- reputation XP (Economy.stars turns it into stars)
	Pantry: { [string]: Stacks }, -- item id -> counts by quality
	Tools: { Rod: string, Bow: string, Snares: number, Hound: boolean },
	Upgrades: {
		Oven: boolean,
		Grill: boolean,
		Tables: number,
		Pantry: number, -- level
		Beds: number,
		Waiter: boolean,
		Decor: { [string]: boolean },
	},
	Recipes: { [string]: boolean }, -- known recipes
	Menu: { string }, -- recipe ids on the menu, in order
	Journal: { [string]: { N: number, Best: number? } }, -- item or recipe id -> times got, best size (cm) or rating
	Stats: { [string]: number }, -- Config.Goals.Stats counters
	Goals: { [string]: boolean }, -- goals done (reward paid)
	Garden: { [string]: BedState }, -- bed index as a string -> the crop growing there
	Created: number,
}

-- An ingredient arriving in the pantry (the "Catch" popup).
export type CatchPayload = {
	Item: string,
	Quality: number,
	Count: number,
	Source: "Fish" | "Hunt" | "Snare" | "Forage" | "Garden" | "Market",
	Size: number?, -- fish: length in cm
	Record: boolean?, -- the biggest of its kind so far
	Lost: number?, -- how many did not fit in the pantry
}

-- A guest's order, as the client shows it (the "Orders" remote sends a list of these).
export type Order = {
	Id: number, -- the guest
	Recipe: string,
	Kind: string, -- Config.Customers kind id
	Name: string, -- the guest's name
	Table: number, -- table slot index
	Ends: number, -- workspace:GetServerTimeNow() when their patience runs out
	Patience: number, -- their full patience (seconds), for the bar
	State: "Walking" | "Waiting" | "Eating" | "Leaving",
}

-- A plated dish waiting to be served (carried, or on the pass).
export type Dish = { Recipe: string, Quality: number, Rating: number }

return Types
