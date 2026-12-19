-- Types shared by the server and the client: the saved profile and the payloads of the remotes
-- (docs/CONTRACT.md, "Remotes"). Orders themselves are Shared.Orders types.
local Orders = require(script.Parent.Orders)

local Types = {}

export type Order = Orders.Order

export type RegularRecord = { Visits: number, Points: number, Best: number }

export type Profile = {
	Version: number,
	Name: string, -- the diner's name
	Coins: number,
	XP: number, -- rank XP (Economy.rank)
	Day: number, -- the next day to play (1 for a new diner)
	Upgrades: { [string]: boolean }, -- Config.Upgrades ids owned
	Regulars: { [string]: RegularRecord }, -- regulars met (Config.Regulars ids)
	Stats: { [string]: number }, -- Config.Goals.Stats counters
	Goals: { [string]: boolean }, -- goals done (reward paid)
	Best: { DayTips: number, Score: number }, -- records
	Created: number,
}

-- A ticket as the owner's client sees it (the "Tickets" remote sends a list of these).
export type Ticket = {
	Id: number,
	Name: string, -- the customer's name
	Kind: string, -- Config.Customers kind
	Regular: string?, -- Config.Regulars id, for regulars
	Order: Order,
	State: "Waiting" | "Ready" | "Served", -- Ready: everything is on the serve tray
	Done: { Grill: boolean, Fryer: boolean, Build: boolean, Drinks: boolean }, -- parts finished (Grill: all patties off the grill)
	TakenAt: number, -- server time the order was taken
	Patience: number, -- the waiting allowance (seconds) after TakenAt before the score drops
}

-- The diner's day, as the owner's client sees it ("Day" remote).
export type DayState = {
	Day: number,
	Phase: "Closed" | "Open" | "Closing", -- Closing: no more arrivals, serving the last customers
	Expected: number, -- customers coming today
	Arrived: number,
	Served: number,
	Tips: number, -- coins in tips so far today
	Queue: number, -- customers waiting to order
}

-- A customer's result, shown when they're served ("Rated" remote).
export type Rated = {
	Ticket: number,
	Name: string,
	Kind: string,
	Regular: string?,
	Scores: { [string]: number }, -- Waiting, Grill, Fryer?, Build, Drinks?
	Total: number,
	Tip: number,
	XP: number,
	Line: string, -- what they say
	Badge: string?, -- a loyalty badge earned with this visit
}

-- The end of a day ("Summary" remote).
export type Summary = {
	Day: number,
	Served: number,
	Walkouts: number,
	Average: number, -- mean total score
	Tips: number,
	Wage: number,
	XP: number,
	RankBefore: number,
	RankAfter: number,
	Best: { Station: string, Score: number }?, -- the station with the best mean score today
	Unlocked: { string }, -- Menu ids unlocked by a rank-up today
}

return Types
