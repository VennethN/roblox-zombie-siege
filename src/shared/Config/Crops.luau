-- Garden crops for the beds behind each restaurant. Planting pays for the seeds there and then; a crop grows
-- in real time (also while you are away: the bed keeps its planting time in your save) and can be harvested
-- once grown. Watering a growing crop takes WaterBoost of its remaining time off and raises the harvest's
-- quality (Quality.garden): not watered 1 star, once 2, twice or more 3.
local Crops = {}

export type Crop = {
	Id: string,
	Item: string,
	Seed: number, -- coins to plant one bed
	Grow: number, -- seconds to grow, unwatered
	Yield: { number }, -- min, max harvested
	Stars: number, -- reputation needed to buy its seeds
}

Crops.List = {
	{ Id = "lettuce", Item = "lettuce", Seed = 4, Grow = 120, Yield = { 2, 3 }, Stars = 0 },
	{ Id = "tomato", Item = "tomato", Seed = 6, Grow = 180, Yield = { 2, 4 }, Stars = 0 },
	{ Id = "onion", Item = "onion", Seed = 4, Grow = 160, Yield = { 2, 3 }, Stars = 0 },
	{ Id = "potato", Item = "potato", Seed = 5, Grow = 150, Yield = { 2, 4 }, Stars = 0 },
	{ Id = "carrot", Item = "carrot", Seed = 5, Grow = 150, Yield = { 2, 4 }, Stars = 0 },
	{ Id = "basil", Item = "basil", Seed = 6, Grow = 140, Yield = { 2, 3 }, Stars = 1 },
	{ Id = "pumpkin", Item = "pumpkin", Seed = 12, Grow = 300, Yield = { 1, 2 }, Stars = 2 },
} :: { Crop }

local byId: { [string]: Crop } = {}
for _, crop in Crops.List do
	byId[crop.Id] = crop
end
Crops.ById = byId

Crops.WaterBoost = 0.25 -- share of the remaining grow time one watering removes
Crops.WaterCooldown = 30 -- seconds between waterings of one bed

function Crops.get(id: string?): Crop?
	return if id then byId[id] else nil
end

return Crops
