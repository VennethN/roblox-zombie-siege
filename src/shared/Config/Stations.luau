-- The kitchen stations of every restaurant and the minigame each step on them plays (docs/DESIGN.md,
-- "Cooking"). A recipe step names a station and a minigame ("Stove:Sear"); the kitchen sends the cook to
-- that station and the client plays the minigame there with the parameters below.
--
-- Minigames (src/client/Controllers/Minigames.luau):
--   Chop   rhythm taps: press when each marker crosses the line (Beats markers, Speed bars per second)
--   Sear   timing: stop a sweeping needle inside the zone (Zone = width of the zone, Speed = sweeps/s)
--   Simmer hold in range: keep the heat needle inside the band by holding and releasing (Time seconds)
--   Bake   like Simmer, slower and longer, with a narrower band
--   Flip   timing twice: flip when the char meter reaches the mark, then again for the other side
--   Plate  sequence: click the garnish spots in the order shown (Spots, Time)
-- Each returns a score from 0 to 1; the dish's quality comes from these and its ingredients (Shared.Quality).
local Stations = {}

export type MinigameId = "Chop" | "Sear" | "Simmer" | "Bake" | "Flip" | "Plate"

export type Station = {
	Id: string,
	Name: string,
	Emoji: string,
	Owned: boolean, -- true: every restaurant has it from the start; false: bought (Config.Upgrades.Stations)
	Verb: string, -- prompt text
}

Stations.List = {
	{ Id = "Prep", Name = "Prep Board", Emoji = "🔪", Owned = true, Verb = "Prep" },
	{ Id = "Stove", Name = "Stove", Emoji = "🍳", Owned = true, Verb = "Cook" },
	{ Id = "Oven", Name = "Oven", Emoji = "🔥", Owned = false, Verb = "Bake" },
	{ Id = "Grill", Name = "Grill", Emoji = "♨️", Owned = false, Verb = "Grill" },
	{ Id = "Plate", Name = "Plating Pass", Emoji = "🍽️", Owned = true, Verb = "Plate" },
} :: { Station }

local byId: { [string]: Station } = {}
for _, station in Stations.List do
	byId[station.Id] = station
end
Stations.ById = byId

-- Default parameters per minigame (a recipe step can override them; harder dishes use tighter ones).
Stations.Minigames = {
	Chop = { Beats = 6, Speed = 0.9, Window = 0.12 },
	Sear = { Zone = 0.16, Speed = 0.8 },
	Simmer = { Time = 6, Band = 0.22, Drift = 0.35 },
	Bake = { Time = 8, Band = 0.18, Drift = 0.25 },
	Flip = { Flips = 2, Mark = 0.8, Speed = 0.35 },
	Plate = { Spots = 4, Time = 6 },
} :: { [string]: { [string]: number } }

-- Which minigames a station can host.
Stations.Allowed = {
	Prep = { Chop = true },
	Stove = { Sear = true, Simmer = true },
	Oven = { Bake = true },
	Grill = { Flip = true },
	Plate = { Plate = true },
} :: { [string]: { [string]: boolean } }

-- The shortest time (seconds) a minigame can honestly take: the server rejects step reports faster than
-- this (Shared.Stations.minTime).
local MIN_TIME = { Chop = 3, Sear = 0.4, Simmer = 4, Bake = 5, Flip = 2, Plate = 1.5 }

function Stations.get(id: string?): Station?
	return if id then byId[id] else nil
end

-- The parameters a step plays with: the minigame's defaults, overridden by the step's own.
function Stations.params(game: string, overrides: { [string]: number }?): { [string]: number }
	local out = table.clone(Stations.Minigames[game] or {})
	for key, value in overrides or {} do
		out[key] = value
	end
	return out
end

function Stations.minTime(game: string): number
	return MIN_TIME[game] or 0.5
end

return Stations
