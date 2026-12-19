-- The numbers that tie a run together: what a new diner starts with, ranks, days, tips and wages, saving.
local Economy = {}

Economy.Start = {
	Coins = 100,
	Day = 1,
}

-- Rank XP: the XP needed to reach rank r is RankXP(r) (rank 1 at 0). Ranks unlock menu items
-- (Config.Menu), customer kinds (Config.Customers), regulars (Config.Regulars) and upgrades.
Economy.MaxRank = 20
function Economy.rankXP(rank: number): number
	if rank <= 1 then
		return 0
	end
	return math.floor(450 * (rank - 1) ^ 1.55 / 10 + 0.5) * 10
end

function Economy.rank(xp: number): number
	local rank = 1
	while rank < Economy.MaxRank and xp >= Economy.rankXP(rank + 1) do
		rank += 1
	end
	return rank
end

-- XP at the start of the current rank and at the next (nil at the top rank).
function Economy.rankRange(xp: number): (number, number?)
	local rank = Economy.rank(xp)
	return Economy.rankXP(rank), if rank < Economy.MaxRank then Economy.rankXP(rank + 1) else nil
end

-- Customers in a day: grows with the day number, up to a cap.
function Economy.dayCustomers(day: number): number
	return math.clamp(4 + math.floor((day - 1) * 0.6), 4, 14)
end

-- Seconds between arrivals: a calm opening, a rush in the middle of the day, a calm end.
Economy.Arrival = { Calm = { 22, 34 }, Rush = { 9, 15 }, RushFrom = 0.3, RushTo = 0.7, FirstDelay = 4 }

-- A day's wage (paid at closing) on top of tips.
function Economy.wage(day: number, served: number): number
	return 15 + math.min(day, 30) + served * 2
end

-- Tip before the score and the customer's kind: grows with the size of the order.
Economy.TipBase = { Order = 6, PerTopping = 1.5, PerPatty = 3, Fries = 4, Drink = 3 }

-- Saving
Economy.DataStore = "FlipAndStack_Profiles_v1"
Economy.AutosaveSeconds = 60
Economy.ProfileVersion = 1
Economy.MaxPlots = 6 -- diners per server

return Economy
