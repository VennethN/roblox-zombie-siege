-- How every station is scored, 0 to 100 (docs/DESIGN.md, "Scoring"), and how scores become a customer's
-- total, tip and rank XP. Pure: the server scores with it; the client uses it for previews and hints.
local Stations = require(script.Parent.Config.Stations)
local Menu = require(script.Parent.Config.Menu)
local Customers = require(script.Parent.Config.Customers)
local Economy = require(script.Parent.Config.Economy)
local Orders = require(script.Parent.Orders)

local Scoring = {}

-- 100 at the target, 60 at `band` away, 0 at `zero` away; 0 at or past `ruined` (if given).
function Scoring.near(value: number, target: number, band: number, zero: number, ruined: number?): number
	if ruined and value >= ruined then
		return 0
	end
	local d = math.abs(value - target)
	if d <= band then
		return 100 - 40 * (d / band)
	elseif d <= zero then
		return 60 * (1 - (d - band) / (zero - band))
	end
	return 0
end

-------------------------------------------------------------------------------------------------
-- Grill

-- A cooked patty: its two sides' doneness, whether it was seasoned in time, and seconds it waited on the
-- warming tray (0 with the Heat Lamp).
export type PattyResult = { Kind: string, A: number, B: number, Seasoned: boolean, TrayWait: number }

function Scoring.patty(result: PattyResult, doneness: string): number
	local G = Stations.Grill
	local info = Menu.Patties[result.Kind]
	local band = if info and info.Band then info.Band else G.Band
	local target = G.Targets[doneness] or G.Targets.Medium
	local score = (Scoring.near(result.A, target, band, G.Zero, G.Burnt) + Scoring.near(result.B, target, band, G.Zero, G.Burnt)) / 2
	if result.Seasoned then
		score += G.SeasonBonus
	end
	score -= math.max(0, result.TrayWait - G.TrayGrace) * G.TrayCooling
	return math.clamp(score, 0, 100)
end

-- The grill score for a burger: the mean of its patties (a wrong kind of patty scores a third).
function Scoring.grill(burger: Orders.Burger, patties: { PattyResult }): number
	if burger.Count <= 0 then
		return 100
	end
	local total = 0
	for index = 1, burger.Count do
		local result = patties[index]
		if result then
			local score = Scoring.patty(result, burger.Doneness)
			total += if result.Kind == burger.Patty then score else score / 3
		end
	end
	return total / burger.Count
end

-------------------------------------------------------------------------------------------------
-- Fryer

export type FriesResult = { Kind: string, Cook: number, Salt: number, Size: string, Fill: number }

function Scoring.fries(spec: Orders.Fries, result: FriesResult): number
	local F = Stations.Fryer
	local info = Menu.Fries[result.Kind]
	local cook = Scoring.near(result.Cook, 1, if info and info.Band then info.Band else F.Band, F.Zero, F.Burnt)
	local saltTarget = F.SaltTargets[spec.Salt] or 1
	local salt = Scoring.near(result.Salt, saltTarget, F.SaltBand, F.SaltBand + 1)
	local fill = Scoring.near(result.Fill, 1, F.FillBand, F.FillZero)
	if result.Fill > F.Spill then
		fill = math.min(fill, 40)
	end
	local score = F.Weights.Cook * cook + F.Weights.Salt * salt + F.Weights.Fill * fill
	if result.Kind ~= spec.Kind then
		score /= 3
	end
	if result.Size ~= spec.Size then
		score -= F.WrongSize
	end
	return math.clamp(score, 0, 100)
end

-------------------------------------------------------------------------------------------------
-- Build

-- A built burger: the pieces from the bottom bun up (with how far off centre each landed), and the amount
-- of each sauce squeezed (in the same list: sauces have Amount instead of an offset).
export type Piece = { Item: string, Offset: number?, Amount: number? }

-- The length of the longest common subsequence of two lists.
local function lcs(a: { string }, b: { string }): number
	local previous = table.create(#b + 1, 0)
	for i = 1, #a do
		local current = table.create(#b + 1, 0)
		for j = 1, #b do
			if a[i] == b[j] then
				current[j + 1] = previous[j] + 1
			else
				current[j + 1] = math.max(previous[j + 1], current[j])
			end
		end
		previous = current
	end
	return previous[#b + 1]
end

function Scoring.build(burger: Orders.Burger, pieces: { Piece }): number
	local B = Stations.Build
	local want = Orders.buildSequence(burger)
	local got = {}
	for _, piece in pieces do
		table.insert(got, piece.Item)
	end
	local order = 100 * lcs(want, got) / math.max(#want, #got, 1)
	local placed, placedCount = 0, 0
	local sauce, sauceCount = 0, 0
	for _, piece in pieces do
		if piece.Amount ~= nil then
			sauce += Scoring.near(piece.Amount, 1, B.SauceBand, B.SauceZero)
			sauceCount += 1
		else
			local off = math.abs(piece.Offset or 0)
			placed += if off <= B.Bullseye then 100 else math.clamp(100 * (1 - (off - B.Bullseye) / (B.Miss - B.Bullseye)), 0, 100)
			placedCount += 1
		end
	end
	local placement = if placedCount > 0 then placed / placedCount else 0
	local sauces = if sauceCount > 0 then sauce / sauceCount else 100
	return math.clamp(B.Weights.Order * order + B.Weights.Placement * placement + B.Weights.Sauce * sauces, 0, 100)
end

-------------------------------------------------------------------------------------------------
-- Drinks

export type DrinkResult = { Flavor: string, Size: string, Level: number, Ice: boolean }

function Scoring.drink(spec: Orders.Drink, result: DrinkResult): number
	local D = Stations.Drinks
	local cup = (if result.Flavor == spec.Flavor then 60 else 0) + (if result.Size == spec.Size then 40 else 0)
	local fill = if result.Level > 1 then 20 else Scoring.near(result.Level, D.Line, D.FillBand, D.FillZero)
	local ice = if result.Ice == spec.Ice then 100 else 0
	return math.clamp(D.Weights.Cup * cup + D.Weights.Fill * fill + D.Weights.Ice * ice, 0, 100)
end

-------------------------------------------------------------------------------------------------
-- Waiting, the total, tips and XP

-- Seconds in the queue (arrival to order taken) and waiting (order taken to served), for an order of
-- `items` things, at `patience` (the kind's, stretched by comfort).
function Scoring.waiting(lineSeconds: number, waitSeconds: number, items: number, patience: number): number
	local W = Stations.Waiting
	local line = math.max(0, lineSeconds - W.LineGrace * patience) * W.LinePenalty
	local wait = math.max(0, waitSeconds - (W.WaitBase + W.WaitPerItem * items) * patience) * W.WaitPenalty
	return math.clamp(100 - line - wait, 0, 100)
end

-- The customer's total from the station scores they had (Waiting, Grill, Fryer, Build, Drinks), judged by
-- their kind (Strict weights, Harsh below 80).
function Scoring.total(scores: { [string]: number }, kindId: string): number
	local kind = Customers.get(kindId)
	local sum, weights = 0, 0
	for station, base in Stations.TotalWeights do
		local score = scores[station]
		if score then
			local weight = base * (if kind and kind.Strict and kind.Strict[station] then kind.Strict[station] else 1)
			if kind and kind.Harsh and score < 80 then
				score = math.max(0, 80 - (80 - score) * kind.Harsh)
			end
			sum += score * weight
			weights += weight
		end
	end
	return if weights > 0 then math.floor(sum / weights + 0.5) else 0
end

-- Patience multiplier and tip bonus from comfort points.
function Scoring.comfortPatience(comfort: number): number
	return 1 + math.min(Customers.ComfortPatienceMax, comfort * Customers.ComfortPatience)
end

function Scoring.comfortTip(comfort: number): number
	return math.min(Customers.ComfortTipMax, comfort * Customers.ComfortTip)
end

-- The tip for an order at a total score.
function Scoring.tip(order: Orders.Order, total: number, kindId: string, comfort: number, loyaltyBonus: number?): number
	local T = Economy.TipBase
	local kind = Customers.get(kindId)
	local toppings = #order.Burger.Stack - order.Burger.Count
	local base = T.Order + T.PerTopping * toppings + T.PerPatty * order.Burger.Count + (if order.Fries then T.Fries else 0) + (if order.Drink then T.Drink else 0)
	local quality = (math.clamp(total, 0, 100) / 100) ^ 2
	local amount = base * quality * (if kind then kind.Tip else 1) * (1 + Scoring.comfortTip(comfort)) * (1 + (loyaltyBonus or 0))
	return math.floor(amount + 0.5)
end

function Scoring.xp(total: number, kindId: string): number
	local kind = Customers.get(kindId)
	return math.floor(math.clamp(total, 0, 100) * (if kind then kind.XP else 1) + 0.5)
end

return Scoring
