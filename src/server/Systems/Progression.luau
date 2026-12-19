-- PLACEHOLDER (the Core part replaces this file): reputation, stats, the journal and recipes known.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)

local Progression = {}

Progression.StarsChanged = Signal.new() -- (player: Player, stars: number)
Progression.Bumped = Signal.new() -- (player: Player, stat: string, value: number)

function Progression.stars(player: Player): number
	return 0
end

function Progression.addXP(player: Player, xp: number, reason: string) end

function Progression.bump(player: Player, stat: string, by: number?) end

function Progression.record(player: Player, id: string, info: { Size: number?, Rating: number? }?): boolean
	return false
end

function Progression.knows(player: Player, recipeId: string): boolean
	return false
end

function Progression.learn(player: Player, recipeId: string) end

function Progression.canGather(player: Player, zoneId: string): (boolean, string?)
	return true, nil
end

return Progression
