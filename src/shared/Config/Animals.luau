-- The valley's wildlife (Zones.Hunting says where and how many). Animals wander slowly, bolt away from a
-- hunter who comes within Flee studs, and are caught with the bow (one arrow) or, the small ones, in snares.
-- A caught animal vanishes in a puff of leaves and leaves its ingredient (no blood: docs/DESIGN.md).
--
-- Quality of the catch: a clean shot to the head 3 stars, a body shot 2, a snare 1 or 2 (Quality.game).
local Animals = {}

export type Animal = {
	Id: string,
	Name: string,
	Item: string, -- the ingredient it gives
	Yield: { number }, -- min, max ingredients
	Walk: number, -- wandering speed (studs/s)
	Run: number, -- fleeing speed
	Flee: number, -- how close a player can come before it bolts (crouching halves it)
	Size: Vector3, -- body size (the world draws a simple low-poly animal around it)
	Snare: boolean, -- small enough for a snare
	Flies: boolean?, -- takes off in a short hop when fleeing
	Respawn: number, -- seconds before a replacement appears
	Color: Color3,
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Animals.List = {
	{ Id = "rabbit", Name = "Wild Rabbit", Item = "rabbit", Yield = { 1, 1 }, Walk = 4, Run = 22, Flee = 26, Size = Vector3.new(1.1, 1.1, 1.8), Snare = true, Respawn = 45, Color = c(150, 120, 95) },
	{ Id = "pheasant", Name = "Pheasant", Item = "pheasant", Yield = { 1, 1 }, Walk = 3.5, Run = 18, Flee = 30, Size = Vector3.new(1, 1.3, 2), Snare = true, Flies = true, Respawn = 60, Color = c(170, 95, 55) },
	{ Id = "duck", Name = "Wild Duck", Item = "duck", Yield = { 1, 1 }, Walk = 3, Run = 14, Flee = 24, Size = Vector3.new(1.1, 1.2, 1.8), Snare = true, Flies = true, Respawn = 60, Color = c(90, 120, 80) },
	{ Id = "boar", Name = "Wild Boar", Item = "boar", Yield = { 1, 2 }, Walk = 4, Run = 17, Flee = 22, Size = Vector3.new(2.2, 2.4, 4), Snare = false, Respawn = 90, Color = c(95, 75, 60) },
	{ Id = "deer", Name = "Red Deer", Item = "venison", Yield = { 1, 2 }, Walk = 5, Run = 26, Flee = 40, Size = Vector3.new(2, 4.2, 4.6), Snare = false, Respawn = 120, Color = c(150, 95, 60) },
	{ Id = "elk", Name = "Highland Elk", Item = "elk", Yield = { 1, 2 }, Walk = 5, Run = 24, Flee = 45, Size = Vector3.new(2.8, 5.6, 6), Snare = false, Respawn = 300, Color = c(120, 85, 55) },
} :: { Animal }

local byId: { [string]: Animal } = {}
for _, animal in Animals.List do
	byId[animal.Id] = animal
end
Animals.ById = byId

function Animals.get(id: string?): Animal?
	return if id then byId[id] else nil
end

-- Snares: how often a set snare checks for a small animal nearby, and how near one must be.
Animals.SnareCheck = 20 -- seconds between checks
Animals.SnareRadius = 35 -- studs: a snare-sized animal within this distance may be caught
Animals.SnareChance = 0.35 -- chance per check when one is near
Animals.SnareQuality = { 1, 2 } -- the quality range of a snared catch

return Animals
