-- Walking for the bot squadmates (BotService). A bot walks straight at its goal when the way is clear
-- (nothing at knee or chest height, ground all along); otherwise it follows a PathfindingService path.
-- Paths are asked for, not waited for: requests queue up and a few are computed at a time, each in its
-- own thread, so a bot's think never yields; until a path lands the bot keeps walking the old one (or
-- straight). Steering keeps clear of the rest of the squad (characters pass through each other, so
-- without it bots would stack). Getting stuck escalates: a jump, a sidestep, a fresh path, and at last
-- a hop to the next waypoint.
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")

local BotNav = {}

-- The map contract's agent: 2.5 studs wide, 5 tall, jumps 4 studs. Water costs (bots wade round it).
local AGENT = {
	AgentRadius = 1.5,
	AgentHeight = 5,
	AgentCanJump = true,
	AgentCanClimb = false,
	WaypointSpacing = 4,
	Costs = { Water = 12 },
}
local IN_FLIGHT = 2 -- paths computed at once
local PER_SECOND = 8 -- path computations started per second, at most
local REPATH_MOVED = 6 -- the goal moved this far from the path's end: ask for a new path
local REPATH_EVERY = 4 -- seconds: a long path is refreshed this often while the goal moves
local DIRECT_RANGE = 70 -- beyond this, always a path
local SEPARATION = 4.6 -- studs: squad members closer than this push each other apart
local STUCK_EVERY = 0.8 -- seconds between progress checks
local STUCK_MOVE = 1.1 -- less than this in a check while trying to move counts as stuck

export type Waypoint = { Position: Vector3, Jump: boolean }
export type Nav = {
	Path: { Waypoint }?,
	PathIndex: number,
	PathGoal: Vector3?,
	Pending: boolean,
	Token: number,
	FailedUntil: number,
	NextRepath: number,
	Direct: boolean,
	DirectGoal: Vector3?,
	NextDirectCheck: number,
	StuckFrom: Vector3?,
	NextStuckCheck: number,
	StuckLevel: number,
	SidestepUntil: number,
	Sidestep: Vector3?,
	Stopped: boolean,
	Hops: number,
	Dropped: boolean,
}

local queue: { { Nav: Nav, Root: BasePart, Goal: Vector3, Token: number } } = {}
local inFlight = 0
local tokens = PER_SECOND

BotNav.Stats = { Requested = 0, Computed = 0, Failed = 0, Hops = 0 }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function unitFlat(v: Vector3, fallback: Vector3?): Vector3
	local m = math.sqrt(v.X * v.X + v.Z * v.Z)
	if m < 1e-4 then
		return fallback or Vector3.zero
	end
	return Vector3.new(v.X / m, 0, v.Z / m)
end

---------------------------------------------------------------------------------------------------
-- The world as a walking character sees it: what collides with the squad's collision group (other
-- characters, the infected, sandbag walls and deployables don't).

local walkParams = RaycastParams.new()
walkParams.FilterType = Enum.RaycastFilterType.Exclude
walkParams.RespectCanCollide = true
walkParams.IgnoreWater = false

local function refreshParams()
	if PhysicsService:IsCollisionGroupRegistered("Characters") then
		walkParams.CollisionGroup = "Characters"
	end
	local exclude = {}
	for _, name in { "Bots", "Infected", "InfectedZones", "Deployables", "ClientEffects", "Projectiles" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	walkParams.FilterDescendantsInstances = exclude
end
BotNav.refreshParams = refreshParams

function BotNav.raycast(origin: Vector3, direction: Vector3): RaycastResult?
	return workspace:Raycast(origin, direction, walkParams)
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.RespectCanCollide = true

local probe: Part? = nil
local function probePart(): Part
	local p = probe
	if p and p.Parent then
		return p
	end
	p = Instance.new("Part")
	p.Name = "BotNavProbe"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1.8, 3.4, 1.8)
	p.Parent = workspace
	probe = p
	return p
end

local groundCache: { [string]: { Point: Vector3?, Expires: number } } = {}
local groundCount = 0

-- The ground a character could stand on at `point` (searching a few studs above and below it), or
-- nil: no ground, too steep, water, or no room to stand (inside a wall or a prop). Cached by cell.
function BotNav.ground(point: Vector3): Vector3?
	local key = string.format("%d,%d,%d", math.floor(point.X), math.floor(point.Z), math.floor(point.Y / 4))
	local t = os.clock()
	local cached = groundCache[key]
	if cached and cached.Expires > t then
		return cached.Point
	end
	local found: Vector3? = nil
	local hit = workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -16, 0), walkParams)
	if hit and hit.Normal.Y > 0.55 and hit.Material ~= Enum.Material.Water then
		local p = probePart()
		p.CFrame = CFrame.new(hit.Position + Vector3.new(0, 2.6, 0))
		overlap.FilterDescendantsInstances = walkParams.FilterDescendantsInstances
		if walkParams.CollisionGroup then
			overlap.CollisionGroup = walkParams.CollisionGroup
		end
		local blocking = workspace:GetPartsInPart(p, overlap)
		if #blocking == 0 then
			found = hit.Position
		end
	end
	groundCount += 1
	if groundCount > 4000 then
		groundCount = 0
		groundCache = {}
	end
	groundCache[key] = { Point = found, Expires = t + 20 }
	return found
end

---------------------------------------------------------------------------------------------------
-- Paths

local function createPath(): Path?
	local params: { [string]: any } = table.clone(AGENT)
	params.PathSettings = { SupportPartialPath = true }
	local ok, path = pcall(PathfindingService.CreatePath, PathfindingService, params)
	if ok and path then
		return path
	end
	params.PathSettings = nil
	local ok2, path2 = pcall(PathfindingService.CreatePath, PathfindingService, params)
	return if ok2 then path2 else nil
end

-- Computes a path now (yields: only ever called from a thread of its own).
local function compute(from: Vector3, to: Vector3): { Waypoint }?
	local path = createPath()
	if not path then
		return nil
	end
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	local waypoints: { Waypoint }? = nil
	local status = path.Status
	if ok and (status == Enum.PathStatus.Success or status == Enum.PathStatus.ClosestNoPath or status == Enum.PathStatus.ClosestOutOfRange) then
		local list = {}
		for _, waypoint in path:GetWaypoints() do
			table.insert(list, { Position = waypoint.Position, Jump = waypoint.Action == Enum.PathWaypointAction.Jump })
		end
		if #list > 0 then
			waypoints = list
		end
	end
	path:Destroy()
	return waypoints
end

function BotNav.new(): Nav
	return {
		Path = nil,
		PathIndex = 1,
		PathGoal = nil,
		Pending = false,
		Token = 0,
		FailedUntil = 0,
		NextRepath = 0,
		Direct = false,
		DirectGoal = nil,
		NextDirectCheck = 0,
		StuckFrom = nil,
		NextStuckCheck = 0,
		StuckLevel = 0,
		SidestepUntil = 0,
		Sidestep = nil,
		Stopped = true,
		Hops = 0,
		Dropped = false,
	}
end

-- Asks for a path from the root's position (when the computation starts) to `goal`. Never yields.
function BotNav.request(nav: Nav, root: BasePart, goal: Vector3, t: number)
	if nav.Pending or t < nav.FailedUntil then
		return
	end
	nav.Pending = true
	nav.Token += 1
	nav.NextRepath = t + REPATH_EVERY
	BotNav.Stats.Requested += 1
	table.insert(queue, { Nav = nav, Root = root, Goal = goal, Token = nav.Token })
end

-- Starts queued path computations within the budget (Heartbeat). Never yields.
function BotNav.step(dt: number)
	tokens = math.min(PER_SECOND, tokens + dt * PER_SECOND)
	while #queue > 0 and inFlight < IN_FLIGHT and tokens >= 1 do
		local job = table.remove(queue, 1) :: any
		local nav = job.Nav
		if nav.Dropped or nav.Token ~= job.Token or not job.Root.Parent then
			nav.Pending = false
			continue
		end
		tokens -= 1
		inFlight += 1
		task.spawn(function()
			local ok, waypoints = pcall(compute, job.Root.Position, job.Goal)
			inFlight -= 1
			if nav.Token ~= job.Token then
				return -- dropped or superseded meanwhile
			end
			nav.Pending = false
			if ok and waypoints then
				BotNav.Stats.Computed += 1
				nav.Path = waypoints
				nav.PathGoal = job.Goal
				-- Start from the nearest of the first waypoints (the bot walked on while it was computed).
				local position = job.Root.Position
				local best, bestDistance = 1, math.huge
				for i = 1, math.min(#waypoints, 6) do
					local d = flatDist(position, waypoints[i].Position)
					if d < bestDistance then
						best, bestDistance = i, d
					end
				end
				nav.PathIndex = best
			else
				BotNav.Stats.Failed += 1
				nav.Path = nil
				nav.FailedUntil = now() + 1.5
			end
		end)
	end
end

function BotNav.pending(): number
	return #queue + inFlight
end

-- Forgets the bot's path (it despawned, or a new goal makes it useless).
function BotNav.drop(nav: Nav)
	nav.Dropped = true
	nav.Token += 1
	nav.Path = nil
	nav.Pending = false
end

-- The waypoint to walk to next, skipping those already reached or passed.
local function currentWaypoint(nav: Nav, position: Vector3, humanoid: Humanoid): Vector3?
	local path = nav.Path
	if not path then
		return nil
	end
	local i = nav.PathIndex
	local reach = math.max(2.4, humanoid.WalkSpeed * 0.22)
	while i <= #path do
		local wp = path[i].Position
		if flatDist(position, wp) < reach and math.abs(wp.Y - position.Y) < 6 then
			i += 1
		elseif i < #path and flatDist(position, path[i + 1].Position) < flatDist(wp, path[i + 1].Position) then
			i += 1 -- already past it
		else
			break
		end
	end
	nav.PathIndex = i
	if i > #path then
		nav.Path = nil
		return nil
	end
	local waypoint = path[i]
	if waypoint.Jump and flatDist(position, waypoint.Position) < 5 then
		humanoid.Jump = true
	end
	return waypoint.Position
end

-- True when the bot can walk straight to `goal`: clear at knee and chest height, ground all the way.
local function canWalkStraight(nav: Nav, root: BasePart, goal: Vector3, t: number): boolean
	if nav.DirectGoal and t < nav.NextDirectCheck and flatDist(nav.DirectGoal, goal) < 2.5 then
		return nav.Direct
	end
	nav.DirectGoal = goal
	nav.NextDirectCheck = t + 0.45
	local position = root.Position
	local offset = Vector3.new(goal.X - position.X, 0, goal.Z - position.Z)
	local distance = offset.Magnitude
	local direct = true
	if distance > DIRECT_RANGE or math.abs((goal.Y + 3) - position.Y) > 6 then
		direct = false
	elseif distance > 0.5 then
		local knee = position - Vector3.new(0, 1.7, 0)
		local chest = position + Vector3.new(0, 0.6, 0)
		if BotNav.raycast(knee, offset) or BotNav.raycast(chest, offset) then
			direct = false
		else
			local dir = offset / distance
			local s = 5
			while s < distance do
				local p = position + dir * s
				local hit = BotNav.raycast(p + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0))
				if not hit or hit.Material == Enum.Material.Water then
					direct = false
					break
				end
				s += 5
			end
		end
	end
	nav.Direct = direct
	return direct
end

-- A push away from squad members closer than SEPARATION studs.
local function separation(position: Vector3, others: { Vector3 }?): Vector3
	local push = Vector3.zero
	for _, other in others or {} do
		local dx, dz = position.X - other.X, position.Z - other.Z
		local d2 = dx * dx + dz * dz
		if d2 < SEPARATION * SEPARATION and math.abs(position.Y - other.Y) < 6 then
			local d = math.sqrt(d2)
			if d < 0.05 then
				push += Vector3.new(1, 0, 0)
			else
				push += Vector3.new(dx / d, 0, dz / d) * (1 - d / SEPARATION)
			end
		end
	end
	return push
end
BotNav.separation = separation

local function stop(nav: Nav, humanoid: Humanoid, root: BasePart)
	if not nav.Stopped then
		humanoid:MoveTo(root.Position)
		nav.Stopped = true
	end
end

-- Escalates when the bot tries to move and doesn't: jump, sidestep, a fresh path, then a hop forward.
local function checkStuck(nav: Nav, humanoid: Humanoid, root: BasePart, aim: Vector3, t: number, wantsMove: boolean)
	if t < nav.NextStuckCheck then
		return
	end
	nav.NextStuckCheck = t + STUCK_EVERY
	local position = root.Position
	local from = nav.StuckFrom
	nav.StuckFrom = position
	if not wantsMove or not from then
		nav.StuckLevel = 0
		return
	end
	if flatDist(position, from) >= STUCK_MOVE then
		nav.StuckLevel = 0
		return
	end
	nav.StuckLevel += 1
	local level = nav.StuckLevel
	local toward = unitFlat(aim - position, root.CFrame.LookVector)
	if level == 1 then
		humanoid.Jump = true
	elseif level == 2 or level == 4 then
		local side = Vector3.new(-toward.Z, 0, toward.X) * (if level == 2 then 1 else -1)
		nav.Sidestep = side
		nav.SidestepUntil = t + 0.7
		humanoid.Jump = true
	elseif level == 3 then
		nav.Path = nil
		nav.Direct = false
		nav.NextDirectCheck = t + 2
		nav.Pending = false
		nav.FailedUntil = 0
		BotNav.request(nav, root, aim, t)
	elseif level >= 6 then
		-- Still stuck after ~5 s: hop to the next waypoint (or a little towards the aim).
		local path = nav.Path
		local target = if path and path[nav.PathIndex] then path[nav.PathIndex].Position else position + toward * 4
		local ground = BotNav.ground(target) or target
		local standing = humanoid.HipHeight + root.Size.Y / 2
		local model = root.Parent
		if model and model:IsA("Model") then
			model:PivotTo(CFrame.lookAt(ground + Vector3.new(0, standing, 0), ground + Vector3.new(0, standing, 0) + toward))
		end
		nav.Hops += 1
		BotNav.Stats.Hops += 1
		nav.StuckLevel = 0
	end
end

-- Walks the humanoid one think towards `goal` (nil: stand). options: Arrive (studs), Others (squad
-- positions to keep clear of). Returns true while it is moving. Never yields.
function BotNav.drive(nav: Nav, humanoid: Humanoid, root: BasePart, goal: Vector3?, options: any, t: number): boolean
	local position = root.Position
	if not goal then
		checkStuck(nav, humanoid, root, position, t, false)
		stop(nav, humanoid, root)
		return false
	end
	local distance = flatDist(position, goal)
	local arrive = (options and options.Arrive) or 1.2
	local others = options and options.Others
	if distance <= arrive then
		checkStuck(nav, humanoid, root, goal, t, false)
		-- There; still make room if someone walked into the bot.
		local push = separation(position, others)
		if push.Magnitude > 0.35 then
			humanoid:MoveTo(position + unitFlat(push) * 2.5)
			nav.Stopped = false
			return true
		end
		nav.Path = nil
		stop(nav, humanoid, root)
		return false
	end
	local aim = goal
	if canWalkStraight(nav, root, goal, t) then
		nav.Path = nil
	else
		local path = nav.Path
		local stale = not path or not nav.PathGoal or flatDist(nav.PathGoal :: Vector3, goal) > REPATH_MOVED
		if stale or (t >= nav.NextRepath and distance > 20) then
			BotNav.request(nav, root, goal, t)
		end
		aim = currentWaypoint(nav, position, humanoid) or goal
	end
	checkStuck(nav, humanoid, root, aim, t, true)
	local direction = unitFlat(aim - position)
	local final = direction + separation(position, others) * 1.3
	if t < nav.SidestepUntil and nav.Sidestep then
		final = nav.Sidestep + direction * 0.3
	end
	final = unitFlat(final, direction)
	if final.Magnitude < 0.5 then
		stop(nav, humanoid, root)
		return false
	end
	local step = math.clamp(math.min(flatDist(position, aim), distance), 1.5, 8)
	humanoid:MoveTo(Vector3.new(position.X + final.X * step, aim.Y, position.Z + final.Z * step))
	nav.Stopped = false
	return true
end

refreshParams()

return BotNav
