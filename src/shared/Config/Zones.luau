-- Where ingredients come from in Fernhollow Valley (docs/DESIGN.md, "The valley"). The world builder makes a
-- region for every zone id here (src/server/World, World handles); the gathering systems read the tables.
--
--   Fishing waters: which fish bite there, by rarity, and the reputation needed to fish there.
--   Hunting grounds: how many of each animal roam there at once (Config.Animals).
--   Forage grounds: how many nodes of each kind grow there (Zones.ForageNodes).
-- "Stars" is the reputation needed to gather in a zone (the Highlands open at 2 stars).
local Zones = {}

export type FishingWater = { Id: string, Name: string, Water: "Lake" | "River" | "Sea", Stars: number, Fish: { string } }
export type HuntingGround = { Id: string, Name: string, Stars: number, Animals: { [string]: number } }
export type ForageGround = { Id: string, Name: string, Stars: number, Nodes: { [string]: number } }
export type ForageNode = {
	Id: string, -- the node kind (also the forage spot kind the world builder places)
	Item: string,
	Yield: { number }, -- min, max items per pick
	Respawn: number, -- seconds until it grows back
	Hold: number, -- seconds the prompt is held
	Look: string, -- how the world builder draws it (Mushrooms, Bush, Herbs, Nuts, Hive, Roots, Shells, Rocks, Weed, SaltPan, Pool, Flowers)
	Requires: string?, -- a tool the forager must own ("Hound" for truffles)
	Tide: boolean?, -- shore nodes that only show at low tide (unused in v1: always shown)
}

Zones.Fishing = {
	{ Id = "Lake", Name = "Stillwater Lake", Water = "Lake", Stars = 0, Fish = { "perch", "trout", "carp", "pike", "golden_eel" } },
	{ Id = "River", Name = "Highland River", Water = "River", Stars = 2, Fish = { "brook_trout", "char", "salmon" } },
	{ Id = "Sea", Name = "Saltspray Pier", Water = "Sea", Stars = 0, Fish = { "mackerel", "sea_bass", "snapper", "octopus", "tuna" } },
} :: { FishingWater }

Zones.Hunting = {
	{ Id = "Pines", Name = "Whispering Pines", Stars = 0, Animals = { rabbit = 6, pheasant = 4, boar = 3, deer = 3 } },
	{ Id = "Reeds", Name = "Stillwater Reeds", Stars = 0, Animals = { duck = 4 } },
	{ Id = "Highlands", Name = "Highland Meadow", Stars = 2, Animals = { deer = 2, pheasant = 2, elk = 1 } },
} :: { HuntingGround }

Zones.Forage = {
	{ Id = "Pines", Name = "Whispering Pines", Stars = 0, Nodes = { chanterelle = 8, porcini = 5, wild_garlic = 6, blackberries = 6, pine_nuts = 4, wild_thyme = 6, honeycomb = 2, truffle = 3 } },
	{ Id = "Cove", Name = "Saltspray Cove", Stars = 0, Nodes = { clams = 6, mussels = 6, seaweed = 6, sea_salt = 3, lobster = 2 } },
	{ Id = "Highlands", Name = "Highland Meadow", Stars = 2, Nodes = { wild_strawberries = 6, fennel = 5, wild_thyme = 4 } },
} :: { ForageGround }

Zones.ForageNodes = {
	chanterelle = { Id = "chanterelle", Item = "chanterelle", Yield = { 1, 3 }, Respawn = 90, Hold = 0.8, Look = "Mushrooms" },
	porcini = { Id = "porcini", Item = "porcini", Yield = { 1, 2 }, Respawn = 140, Hold = 0.8, Look = "Mushrooms" },
	wild_garlic = { Id = "wild_garlic", Item = "wild_garlic", Yield = { 1, 3 }, Respawn = 80, Hold = 0.6, Look = "Herbs" },
	blackberries = { Id = "blackberries", Item = "blackberries", Yield = { 2, 4 }, Respawn = 110, Hold = 1.0, Look = "Bush" },
	pine_nuts = { Id = "pine_nuts", Item = "pine_nuts", Yield = { 1, 3 }, Respawn = 120, Hold = 1.2, Look = "Nuts" },
	wild_thyme = { Id = "wild_thyme", Item = "wild_thyme", Yield = { 1, 3 }, Respawn = 80, Hold = 0.6, Look = "Herbs" },
	honeycomb = { Id = "honeycomb", Item = "honeycomb", Yield = { 1, 1 }, Respawn = 240, Hold = 2.0, Look = "Hive" },
	truffle = { Id = "truffle", Item = "truffle", Yield = { 1, 1 }, Respawn = 300, Hold = 2.5, Look = "Roots", Requires = "Hound" },
	clams = { Id = "clams", Item = "clams", Yield = { 2, 4 }, Respawn = 90, Hold = 1.0, Look = "Shells" },
	mussels = { Id = "mussels", Item = "mussels", Yield = { 2, 4 }, Respawn = 90, Hold = 1.0, Look = "Rocks" },
	seaweed = { Id = "seaweed", Item = "seaweed", Yield = { 1, 3 }, Respawn = 70, Hold = 0.6, Look = "Weed" },
	sea_salt = { Id = "sea_salt", Item = "sea_salt", Yield = { 1, 2 }, Respawn = 150, Hold = 1.5, Look = "SaltPan" },
	lobster = { Id = "lobster", Item = "lobster", Yield = { 1, 1 }, Respawn = 280, Hold = 2.0, Look = "Pool" },
	wild_strawberries = { Id = "wild_strawberries", Item = "wild_strawberries", Yield = { 2, 4 }, Respawn = 100, Hold = 0.8, Look = "Flowers" },
	fennel = { Id = "fennel", Item = "fennel", Yield = { 1, 2 }, Respawn = 90, Hold = 0.6, Look = "Herbs" },
} :: { [string]: ForageNode }

-- Fishing: how likely each rarity is to bite, before the rod tier's limits and bonus (Config.Tools.Rods).
Zones.RarityWeight = { Common = 60, Uncommon = 28, Rare = 10, Legendary = 2 } :: { [string]: number }
-- The best rarity each rod tier can land (1 = willow ... 4 = tidecaller).
Zones.RodMaxRarity = { [1] = "Uncommon", [2] = "Rare", [3] = "Legendary", [4] = "Legendary" } :: { [number]: string }
Zones.RarityOrder = { "Common", "Uncommon", "Rare", "Legendary" }

local function find<T>(list: { T }, id: string): T?
	for _, entry in list do
		if (entry :: any).Id == id then
			return entry
		end
	end
	return nil
end

function Zones.fishing(id: string): FishingWater?
	return find(Zones.Fishing, id)
end

function Zones.hunting(id: string): HuntingGround?
	return find(Zones.Hunting, id)
end

function Zones.forage(id: string): ForageGround?
	return find(Zones.Forage, id)
end

-- The display name of any zone id (fishing, hunting or forage).
function Zones.name(id: string): string
	local zone = Zones.fishing(id) or Zones.hunting(id) or Zones.forage(id)
	return if zone then (zone :: any).Name else id
end

-- Stars needed to gather in a zone id (0 if unknown).
function Zones.stars(id: string): number
	local zone = Zones.fishing(id) or Zones.hunting(id) or Zones.forage(id)
	return if zone then (zone :: any).Stars else 0
end

return Zones
