-- Real-server check that every stage is playable: builds each stage in turn and walks every lane the
-- way ZombieService does (each zombie keeps a sideways offset of -1..1 lane widths, steers for the next
-- waypoint until it is within 6 studs, then for its spot on the ring round the core). Along each path
-- it looks for ground under the zombie, steps it couldn't climb, drops, and collidable map parts in a
-- zombie-sized box above the ground. It also checks the defence pads, the player spawn, the ammo
-- crates, the bot posts and the landing zone aren't inside geometry.
--
--   python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 300 tests/check_stage_paths.luau
--
-- Prints a line per stage and lane; returns "ok" or the failures.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Game)
local Stages = require(ReplicatedStorage.Shared.Config.Stages)
local MapBuilder = require(game.ServerScriptService.Server.Systems.MapBuilder)

local STEP = 1.5 -- studs between samples
local BODY = Vector3.new(2.6, 4.4, 2.6) -- a walker's body above its feet, ignoring the bottom 1.6 studs
local CLEARANCE = 1.6 -- bumps lower than this are stepped over
local MAX_STEP = 2.2 -- the most a zombie climbs between two samples
local MAX_DROP = 4 -- a bigger drop between samples means it fell off something

local failures: { string } = {}
local lines: { string } = {}

local probeFolder = Instance.new("Folder")
probeFolder.Name = "PathProbe"
probeFolder.Parent = workspace
local probe = Instance.new("Part")
probe.Anchored = true
probe.CanCollide = false
probe.CanTouch = false
probe.Transparency = 1
probe.Parent = probeFolder

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function fullName(inst: Instance, root: Instance): string
	local names = {}
	local current: Instance? = inst
	while current and current ~= root do
		table.insert(names, 1, current.Name)
		current = current.Parent
	end
	return table.concat(names, ".")
end

-- Collidable map parts overlapping a box (exact shapes, so ramps count by their slope, not their box).
local function blockers(map: any, cf: CFrame, size: Vector3, ignore: { Instance }): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map.Folder }
	params.RespectCanCollide = true
	probe.Size = size
	probe.CFrame = cf
	local found = {}
	for _, hit in workspace:GetPartsInPart(probe, params) do
		if not table.find(ignore, hit) and hit.Name ~= "Boundary" then
			table.insert(found, hit)
		end
	end
	return found
end

local function groundAt(map: any, position: Vector3, fromY: number): (number?, BasePart?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map.Folder }
	params.RespectCanCollide = true
	local result = workspace:Raycast(Vector3.new(position.X, fromY, position.Z), Vector3.new(0, -40, 0), params)
	if result then
		return result.Position.Y, result.Instance :: BasePart
	end
	return nil, nil
end

-- Mirrors ZombieService's laneWaypoint.
local function waypoint(points: { Vector3 }, i: number, offset: number): Vector3
	local point = points[i]
	local previous = points[i - 1] or points[i]
	local d = flat(point - previous)
	local direction = if d.Magnitude > 0.01 then d.Unit else Vector3.new(0, 0, -1)
	local side = Vector3.new(-direction.Z, 0, direction.X)
	local width = if i >= #points - 1 then 4 else 8
	return point + side * offset * width
end

-- The straight legs a zombie with this offset walks: from the lane start to each waypoint in turn
-- (switching when within 6 studs), then (with a coreAngle) to its spot by the core.
local function legs(map: any, points: { Vector3 }, offset: number, coreAngle: number?): { { Vector3 } }
	local result = {}
	local position = points[1]
	for i = 2, #points do
		local target = waypoint(points, i, offset)
		local toTarget = flat(target - position)
		if toTarget.Magnitude > 6 then
			local stop = position + toTarget.Unit * (toTarget.Magnitude - 6)
			table.insert(result, { position, Vector3.new(stop.X, target.Y, stop.Z) })
			position = Vector3.new(stop.X, target.Y, stop.Z)
		end
	end
	if not coreAngle then
		return result
	end
	local arrival = points[#points] - map.CorePosition
	local angle = math.atan2(arrival.Z, arrival.X) + coreAngle
	local spot = map.CorePosition + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (Config.CoreAttackRadius - 2.5)
	table.insert(result, { position, spot })
	return result
end

local function walk(map: any, lane: any, offset: number, coreAngle: number?): string?
	local ignore = { map.CoreHitbox }
	local groundY = groundAt(map, lane.Points[1], lane.Points[1].Y + 9)
	if not groundY then
		return string.format("no ground at the lane start %s", tostring(lane.Points[1]))
	end
	for _, leg in legs(map, lane.Points, offset, coreAngle) do
		local a, b = leg[1], leg[2]
		local span = flat(b - a)
		local count = math.max(1, math.ceil(span.Magnitude / STEP))
		local heading = if span.Magnitude > 0.01 then span.Unit else Vector3.new(0, 0, -1)
		for s = 1, count do
			local p = a + span * (s / count)
			local y, floor = groundAt(map, p, (groundY :: number) + 9)
			local where = string.format("(%.0f, %.0f, %.0f)", p.X, (y or groundY) :: number, p.Z)
			if not y then
				return "no ground at " .. where
			end
			if y - (groundY :: number) > MAX_STEP then
				return string.format("a %.1f-stud step up at %s onto %s", y - (groundY :: number), where, fullName(floor :: BasePart, map.Folder))
			end
			if (groundY :: number) - y > MAX_DROP then
				return string.format("a %.1f-stud drop at %s", (groundY :: number) - y, where)
			end
			groundY = y
			local center = Vector3.new(p.X, y + CLEARANCE + BODY.Y / 2, p.Z)
			local hits = blockers(map, CFrame.lookAt(center, center + heading), BODY, ignore)
			if #hits > 0 then
				return string.format("blocked at %s by %s", where, fullName(hits[1], map.Folder))
			end
		end
	end
	return nil
end

-- Something standing on `position` (feet at its top) would not be inside map geometry.
local function standClear(map: any, label: string, position: Vector3, size: Vector3, ignore: { Instance }): string?
	local y = groundAt(map, position, position.Y + 6)
	if not y then
		return label .. ": no ground at " .. tostring(position)
	end
	local center = Vector3.new(position.X, y + 0.3 + size.Y / 2, position.Z)
	local hits = blockers(map, CFrame.new(center), size, ignore)
	if #hits > 0 then
		return string.format("%s at (%.0f, %.0f, %.0f) overlaps %s", label, position.X, y, position.Z, fullName(hits[1], map.Folder))
	end
	return nil
end

local function check(stageId: string)
	local map = MapBuilder.build(stageId)
	local partCount, lightCount = 0, 0
	for _, inst in map.Folder:GetDescendants() do
		if inst:IsA("BasePart") then
			partCount += 1
		elseif inst:IsA("Light") then
			lightCount += 1
		end
	end
	table.insert(lines, string.format("%s: %d parts, %d lights, %d lanes", stageId, partCount, lightCount, #map.Lanes))
	local function fail(text: string)
		table.insert(failures, stageId .. ": " .. text)
		table.insert(lines, "  FAIL " .. text)
	end

	for _, lane in map.Lanes do
		local problems = 0
		for _, offset in { -1, -0.5, 0, 0.5, 1 } do
			for _, coreAngle in { -0.9, 0, 0.9 } do
				local problem = walk(map, lane, offset, coreAngle)
				if problem then
					problems += 1
					if problems <= 3 then
						fail(string.format("lane %s, offset %+.1f, core side %+.1f: %s", lane.Name, offset, coreAngle, problem))
					end
				end
			end
		end
		if problems == 0 then
			table.insert(lines, string.format("  lane %s walkable (%d points)", lane.Name, #lane.Points))
		end
	end

	local clear = {}
	for _, pad in map.Pads do
		local problem = standClear(map, "pad " .. pad.Id, pad.Position, Vector3.new(4, 5, 4), { pad.Part, map.CoreHitbox })
		if problem then
			fail(problem)
		else
			table.insert(clear, "pad " .. pad.Id)
		end
	end
	local spawn = map.PlayerSpawn
	local spawnProblem = standClear(map, "player spawn", spawn.Position, Vector3.new(spawn.Size.X - 1, 5, spawn.Size.Z - 1), { spawn })
	if spawnProblem then
		fail(spawnProblem)
	end
	for index, position in map.ResupplyPositions or {} do
		-- The crate itself is built after the map, so only the ground and what's around it matter here.
		local problem = standClear(map, "ammo crate " .. index, position, Vector3.new(3.4, 2, 2.2), {})
		if problem then
			fail(problem)
		end
	end
	for index, position in map.BotPosts or {} do
		local problem = standClear(map, "bot post " .. index, position, Vector3.new(3, 5, 3), {})
		if problem then
			fail(problem)
		end
	end
	local radius = Config.LandingZoneRadius
	local lzProblem = standClear(map, "landing zone", map.LandingZone, Vector3.new(radius * 1.4, 8, radius * 1.4), {})
	if lzProblem then
		fail(lzProblem)
	end
	-- The extraction gate opens the way from the spawn to the landing zone.
	map.openSouthGate()
	local ok, route = pcall(function()
		local route = { spawn.Position - Vector3.new(0, 0.5, 0) }
		for _, point in map.ExtractionRoute or { map.LandingZone } do
			table.insert(route, point)
		end
		return walk(map, { Name = "Extraction", Points = route }, 0, nil)
	end)
	map.closeSouthGate()
	if not ok then
		fail("extraction route check errored: " .. tostring(route))
	elseif route then
		fail("extraction route from the spawn to the landing zone: " .. route)
	else
		table.insert(lines, "  extraction route walkable")
	end
	table.insert(lines, string.format("  %d/%d pads clear, spawn %s", #clear, #map.Pads, if spawnProblem then "blocked" else "clear"))
	map.Folder:Destroy()
end

for _, stageId in Stages.Order do
	local ok, err = pcall(check, stageId)
	if not ok then
		table.insert(failures, stageId .. ": build or check errored: " .. tostring(err))
		table.insert(lines, stageId .. ": ERROR " .. tostring(err))
		local leftover = workspace:FindFirstChild("Map")
		if leftover then
			leftover:Destroy()
		end
	end
end
probeFolder:Destroy()

for _, line in lines do
	print(line)
end
if #failures > 0 then
	return "FAILED:\n" .. table.concat(failures, "\n")
end
return "ok"
