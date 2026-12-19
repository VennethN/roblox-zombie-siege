-- What the food is doing at any moment, from the times things happened (docs/CONTRACT.md, "Timing").
-- Pure functions: the server computes results with them and every client draws with them, so a patty's
-- colour on screen and its score always agree. Times are workspace:GetServerTimeNow() values.
local Menu = require(script.Parent.Config.Menu)
local Stations = require(script.Parent.Config.Stations)

local Cooking = {}

local G = Stations.Grill
local F = Stations.Fryer
local B = Stations.Build
local D = Stations.Drinks

-------------------------------------------------------------------------------------------------
-- Grill

-- A patty on the grill: placed at PlacedAt with side A down; each time in Flips turns it over; RemovedAt
-- (if set) is when it came off. Heat multiplies the cooking speed (Hot Plate).
export type Patty = { Kind: string, PlacedAt: number, Flips: { number }, RemovedAt: number?, Heat: number? }

-- Doneness per second for a patty kind at a heat.
function Cooking.pattyRate(kind: string, heat: number?): number
	local info = Menu.Patties[kind]
	return G.Rate * (if info then info.Rate else 1) * (heat or 1)
end

-- The doneness of side A and side B at time `now`, and which side is facing down.
function Cooking.pattySides(patty: Patty, now: number): (number, number, string)
	local rate = Cooking.pattyRate(patty.Kind, patty.Heat)
	local stop = if patty.RemovedAt then math.min(patty.RemovedAt, now) else now
	local a, b = 0, 0
	local down = "A"
	local from = patty.PlacedAt
	for _, flipAt in patty.Flips do
		if flipAt >= stop then
			break
		end
		local seconds = math.max(0, flipAt - from)
		if down == "A" then
			a += seconds * rate
		else
			b += seconds * rate
		end
		down = if down == "A" then "B" else "A"
		from = flipAt
	end
	local seconds = math.max(0, stop - from)
	if down == "A" then
		a += seconds * rate
	else
		b += seconds * rate
	end
	return a, b, down
end

-- The doneness a ticket asks for, as a number (Stations.Grill.Targets).
function Cooking.target(doneness: string): number
	return G.Targets[doneness] or G.Targets.Medium
end

-- The colour of a patty side at a doneness: raw to cooked by the well-done target, then darker to black at
-- burnt.
function Cooking.pattyColor(kind: string, doneness: number): Color3
	local info = Menu.Patties[kind] or Menu.Patties.beef
	local well = G.Targets.Well
	if doneness <= well then
		local t = math.clamp(doneness / well, 0, 1)
		return info.Raw:Lerp(info.Cooked, t * t * (3 - 2 * t))
	end
	local t = math.clamp((doneness - well) / (G.Burnt - well), 0, 1)
	return info.Cooked:Lerp(Color3.fromRGB(24, 18, 14), t)
end

-- Seconds a side needs from raw to `doneness` (for hints and the chime).
function Cooking.secondsTo(kind: string, doneness: number, heat: number?): number
	return doneness / Cooking.pattyRate(kind, heat)
end

-------------------------------------------------------------------------------------------------
-- Fryer

-- A basket: fries of Kind dropped into the oil at DroppedAt, lifted at LiftedAt (if lifted).
export type Basket = { Kind: string, DroppedAt: number, LiftedAt: number? }

-- How cooked the fries are (1 = golden) at `now`.
function Cooking.friesCook(basket: Basket, now: number): number
	local info = Menu.Fries[basket.Kind] or Menu.Fries.fries
	local stop = if basket.LiftedAt then math.min(basket.LiftedAt, now) else now
	return math.max(0, stop - basket.DroppedAt) / info.Time
end

function Cooking.friesColor(kind: string, cook: number): Color3
	local info = Menu.Fries[kind] or Menu.Fries.fries
	if cook <= 1 then
		return info.Raw:Lerp(info.Golden, math.clamp(cook, 0, 1))
	end
	return info.Golden:Lerp(Color3.fromRGB(70, 40, 20), math.clamp((cook - 1) / (F.Burnt - 1), 0, 1))
end

-- A held action (shaking salt, scooping fries, squeezing sauce, pouring): the sum of its press lengths.
-- `presses` is a list of { Start, Stop? }; an open press counts up to `now`.
export type Press = { Start: number, Stop: number? }
function Cooking.held(presses: { Press }, now: number): number
	local total = 0
	for _, press in presses do
		local stop = if press.Stop then math.min(press.Stop, now) else now
		total += math.max(0, stop - press.Start)
	end
	return total
end

function Cooking.salt(presses: { Press }, now: number): number
	return Cooking.held(presses, now) * F.SaltRate
end

function Cooking.fill(size: string, presses: { Press }, now: number): number
	return Cooking.held(presses, now) * (F.FillRate[size] or F.FillRate.M)
end

-------------------------------------------------------------------------------------------------
-- Build

-- The drop arm's offset from the bun's centre (studs, along the swing) at `now`, for an arm that started
-- swinging at `startedAt`. `steady`: the Steady Arm upgrade.
function Cooking.armOffset(startedAt: number, now: number, steady: boolean?): number
	local period = if steady then B.SteadyPeriod else B.Period
	return B.Swing * math.sin(2 * math.pi * (now - startedAt) / period)
end

function Cooking.sauce(presses: { Press }, now: number): number
	return Cooking.held(presses, now) * B.SqueezeRate
end

-------------------------------------------------------------------------------------------------
-- Drinks

-- A cup being filled: the drink level (0..1 of the cup) and the foam on top at `now`. `presses` are the
-- pours; Ice adds Stations.Drinks.IceLevel; `foamGuard` halves the foam.
function Cooking.drinkLevel(size: string, presses: { Press }, ice: boolean, now: number): number
	local rate = D.Pour[size] or D.Pour.M
	return Cooking.held(presses, now) * rate + (if ice then D.IceLevel else 0)
end

function Cooking.foam(presses: { Press }, now: number, foamGuard: boolean?): number
	local last = presses[#presses]
	if not last then
		return 0
	end
	local foam = D.Foam * (if foamGuard then 0.5 else 1)
	if not last.Stop or now < last.Stop then
		return foam
	end
	return foam * math.clamp(1 - (now - last.Stop) / D.Settle, 0, 1)
end

-------------------------------------------------------------------------------------------------
-- Timing

-- The time a timing action happened: the client's synchronised clock `claimed` if it is believable,
-- otherwise the server's `now` (docs/CONTRACT.md, "Timing").
function Cooking.actionTime(claimed: any, now: number): number
	if typeof(claimed) == "number" and claimed == claimed and claimed <= now + Stations.ClockLead and claimed >= now - Stations.ClockLag then
		return claimed
	end
	return now
end

return Cooking
