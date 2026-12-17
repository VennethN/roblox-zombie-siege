-- A player's stat table: the class's innate stats, every field upgrade taken and timed buffs, combined.
-- Multiplier stats start at 1 and multiply; the additive ones (Config.Perks.Additive) start at 0 and add.
local Perks = require(script.Parent.Parent.Config.Perks)

local Stats = {}

export type StatTable = { [string]: number }

function Stats.isAdditive(name: string): boolean
	return Perks.Additive[name] == true
end

function Stats.combine(sources: { StatTable }): StatTable
	local out: StatTable = {}
	for _, source in sources do
		for name, value in source do
			if Stats.isAdditive(name) then
				out[name] = (out[name] or 0) + value
			else
				out[name] = (out[name] or 1) * value
			end
		end
	end
	return out
end

function Stats.get(stats: StatTable?, name: string): number
	local value = stats and stats[name]
	if value ~= nil then
		return value
	end
	return if Stats.isAdditive(name) then 0 else 1
end

return Stats
