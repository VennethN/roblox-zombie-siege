-- PLACEHOLDER (the Core part replaces this file): the ingredients a player holds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Shared.Types)

local Pantry = {}

function Pantry.give(player: Player, payload: Types.CatchPayload): number
	return 0
end

function Pantry.add(player: Player, item: string, stars: number, count: number): number
	return 0
end

function Pantry.take(player: Player, item: string, count: number, bestFirst: boolean?): { number }?
	return nil
end

function Pantry.restore(player: Player, item: string, starsList: { number }) end

function Pantry.count(player: Player, item: string): number
	return 0
end

function Pantry.free(player: Player): number
	return 0
end

function Pantry.capacity(player: Player): number
	return 0
end

function Pantry.canMake(player: Player, recipeId: string): boolean
	return false
end

return Pantry
