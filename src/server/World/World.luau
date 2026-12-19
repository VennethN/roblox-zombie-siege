-- PLACEHOLDER (the World part replaces this file): the street and its diners. Signatures are fixed by
-- docs/CONTRACT.md, "World".
local Handles = require(script.Parent.Handles)

local World = {}

local built: Handles.WorldHandles? = nil

function World.build(): Handles.WorldHandles
	error("World.build is not written yet")
end

function World.get(): Handles.WorldHandles
	return built :: Handles.WorldHandles
end

function World.inBox(box: Handles.Box, point: Vector3): boolean
	local localPoint = box.CFrame:PointToObjectSpace(point)
	local half = box.Size / 2
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z
end

return World
