-- PLACEHOLDER (the World part replaces this file): the day and night cycle. Signatures are fixed by
-- docs/CONTRACT.md, "Server systems: World".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)

local DayNight = {}

DayNight.Changed = Signal.new() -- (isNight: boolean)

function DayNight.isNight(): boolean
	return false
end

function DayNight.hour(): number
	return 12
end

return DayNight
