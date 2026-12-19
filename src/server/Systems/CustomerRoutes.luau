--!strict
-- Where customers go in a diner (used by Systems/Service; not a system of its own). From the world's
-- DinerHandles it works out:
--   * the line: the queue spots from the register (Queue[1]) to the back of the queue, then on back out
--     along the way in (the Approach points, just inside the door first), so a long line runs out of the
--     door and along the sidewalk;
--   * where someone without a free seat stands to wait (a few spots inside the door, facing the counter);
--   * where a seated customer's root goes (over the seat, facing the way the seat faces);
--   * where a customer waits their turn while someone else collects at the pickup spot;
--   * the street points near the diner where customers appear and fade away;
--   * a walking path between two points in the lobby: around tables and booths with PathfindingService, or
--     straight across when no sensible path is found.
-- Nothing here moves anyone.
local PathfindingService = game:GetService("PathfindingService")

local Handles = require(script.Parent.Parent.World.Handles)

local CustomerRoutes = {}

export type Routes = {
	Diner: Handles.DinerHandles,
	Line: { CFrame }, -- feet CFrames from the front of the line (at the register) to the street
	QueueSpots: number, -- how many of Line are the queue's own spots (the rest are on the way in)
	Inside: Vector3, -- just inside the door (the last Approach point)
	Standing: { CFrame }, -- where customers without a seat wait (feet, facing the counter)
	PickupWait: CFrame, -- behind the pickup spot (feet, facing the counter)
	Ends: { Vector3 }, -- street points near the diner where customers appear and leave
}

local STREET_REACH = 45 -- the farthest from the diner's way in that customers appear (studs)
local STAND_IN = 3.5 -- standing spots: studs into the room from just inside the door
local STAND_STEP = 2.6 -- and apart from each other, along the front wall
local DETOUR = 2.5 -- a found path longer than this many times the straight line (plus a bit) isn't taken

local AGENT = {
	AgentRadius = 1.1,
	AgentHeight = 5,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 3,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unitOr(v: Vector3, fallback: Vector3): Vector3
	local f = flat(v)
	return if f.Magnitude > 1e-3 then f.Unit else fallback
end

-- A feet CFrame at `point` facing `direction` (flattened).
local function facing(point: Vector3, direction: Vector3, fallback: Vector3): CFrame
	local look = unitOr(direction, fallback)
	return CFrame.lookAt(point, point + look)
end

local function pathLength(from: Vector3, points: { Vector3 }): number
	local total, last = 0, from
	for _, point in points do
		total += (point - last).Magnitude
		last = point
	end
	return total
end

-- The height of the top of a part, however it is turned.
local function topOf(part: BasePart): number
	local cf, size = part.CFrame, part.Size
	local half = math.abs(cf.RightVector.Y) * size.X / 2 + math.abs(cf.UpVector.Y) * size.Y / 2 + math.abs(cf.LookVector.Y) * size.Z / 2
	return cf.Position.Y + half
end

-- Works out the routes of `diner` (with the world's street ends, when there is a world).
function CustomerRoutes.new(world: Handles.WorldHandles?, diner: Handles.DinerHandles): Routes
	local origin = diner.Origin
	local outward = unitOr(origin.LookVector, Vector3.new(0, 0, -1)) -- towards the street
	local queue: { CFrame } = diner.Queue or {}
	local approach: { Vector3 } = diner.Approach or {}
	local pickup = diner.Pickup

	-- The line: the queue (front first), then the way in, backwards.
	local line: { CFrame } = {}
	for _, spot in queue do
		table.insert(line, spot)
	end
	local back = if #queue > 0 then queue[#queue].Position else pickup.Position
	for index = #approach, 1, -1 do
		local point = approach[index]
		local toward = if index < #approach then approach[index + 1] else back
		table.insert(line, facing(point, toward - point, -outward))
	end
	if #line == 0 then
		table.insert(line, pickup)
	end

	local inside = if #approach > 0 then approach[#approach] else origin.Position
	local counter = pickup.Position + pickup.LookVector * 3

	-- Standing spots: a row just inside the door, along the front wall, facing the counter.
	local into = unitOr(back - inside, -outward)
	local side = into:Cross(Vector3.yAxis)
	local standing: { CFrame } = {}
	for _, step in { 1, -1, 2, -2 } do
		local point = inside + into * STAND_IN + side * (step * STAND_STEP)
		table.insert(standing, facing(point, counter - point, into))
	end

	-- Street ends: towards each of the world's guest spawns, but no farther than STREET_REACH from the way in.
	local street = if #approach > 0 then approach[1] else inside + outward * 6
	local ends: { Vector3 } = {}
	local spawns = if world then world.GuestSpawns else nil
	for _, spawnPoint in spawns or {} do
		local offset = spawnPoint - street
		local reach = math.min(offset.Magnitude, STREET_REACH)
		if reach > 4 then
			local point = street + offset.Unit * reach
			table.insert(ends, Vector3.new(point.X, street.Y, point.Z))
		end
	end
	if #ends == 0 then
		local along = outward:Cross(Vector3.yAxis)
		table.insert(ends, street + outward * 4 + along * 30)
		table.insert(ends, street + outward * 4 - along * 30)
	end

	return {
		Diner = diner,
		Line = line,
		QueueSpots = #queue,
		Inside = inside,
		Standing = standing,
		PickupWait = pickup * CFrame.new(0, 0, 3.2),
		Ends = ends,
	}
end

-- The feet CFrame of place `index` in line (1 is at the register), and the index actually used (the line
-- can't run past the street).
function CustomerRoutes.lineSpot(routes: Routes, index: number): (CFrame, number)
	local clamped = math.clamp(index, 1, #routes.Line)
	return routes.Line[clamped], clamped
end

-- Where the root of a seated customer goes: over the seat (at the seat's spot and facing), at the height a
-- customer of `scale` sits at.
function CustomerRoutes.sitAt(seat: Handles.SeatSlot, scale: number, sitHeight: number): CFrame
	local spot = seat.SitCFrame
	local look = unitOr(spot.LookVector, Vector3.new(0, 0, -1))
	local y = spot.Position.Y
	local part = seat.Seat
	if part and part:IsA("BasePart") then
		local top = topOf(part)
		if math.abs(top - y) < 3.5 then
			y = top + sitHeight * scale
		end
	end
	local position = Vector3.new(spot.Position.X, y, spot.Position.Z)
	return CFrame.lookAt(position, position + look)
end

-- Floor points to walk from `from` to `to` (both on the floor), ending exactly at `to`: around furniture
-- when PathfindingService finds a sensible way, else straight. Yields while the path is worked out.
function CustomerRoutes.path(from: Vector3, to: Vector3): { Vector3 }
	local straight = { to }
	local distance = (to - from).Magnitude
	if distance < 3 then
		return straight
	end
	local path = PathfindingService:CreatePath(AGENT)
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return straight
	end
	local waypoints = path:GetWaypoints()
	local count = #waypoints
	local points: { Vector3 } = {}
	for index = 2, count do
		local p = waypoints[index].Position
		local t = (index - 1) / math.max(1, count - 1)
		table.insert(points, Vector3.new(p.X, from.Y + (to.Y - from.Y) * t, p.Z))
	end
	if #points == 0 then
		return straight
	end
	points[#points] = to
	if pathLength(from, points) > distance * DETOUR + 8 then
		return straight
	end
	return points
end

return CustomerRoutes
