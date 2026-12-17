-- Real-server check of the campaign maps: builds each campaign with MapBuilder and checks the Map shape
-- of docs/CODE_CONTRACT.md, that every beacon stands on solid ground with room for the beacon, that each
-- light circle is mostly walkable open ground, that every infected spawn has a path (PathfindingService,
-- agent radius 2.5, height 5, can jump) to its beacon, that every site, supply spot and the landing zone
-- can be reached from the insertion, that notes lie on surfaces, that nothing important is inside
-- geometry, and that each site has its tagged lamps. Requires only MapBuilder and the configs it uses.
--
--   python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 300 tests/check_maps.luau
--
-- CAMPAIGNS limits the run (e.g. { "LowTide" }); nil checks all of them. Prints a block per campaign and
-- returns "ok" or the failures.
local CAMPAIGNS: { string }? = nil

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
local MapBuilder = require(game.ServerScriptService.Server.Systems.MapBuilder)

local EXPECTED_SITES = {
	LowTide = { "Customs", "Cannery", "Market", "Cranes", "Sluice", "Ferry" },
	ColdIron = { "Depot", "Chapel", "Bridge", "Mast", "Sanatorium", "Gallery" },
	GreenSilence = { "Landing", "Village", "Crash", "Gatehouse", "Camp", "Mine" },
}
local NOTE_PREFIX = { LowTide = "LT", ColdIron = "CI", GreenSilence = "GS" }
local VEHICLE = { LowTide = "Boat", ColdIron = "Chopper", GreenSilence = "Chopper" }

local failures: { string } = {}
local lines: { string } = {}

local probeFolder = Instance.new("Folder")
probeFolder.Name = "CheckProbe"
probeFolder.Parent = workspace
local probe = Instance.new("Part")
probe.Anchored = true
probe.CanCollide = false
probe.CanQuery = false
probe.CanTouch = false
probe.Transparency = 1
probe.Parent = probeFolder

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function fmt(v: Vector3): string
	return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

local function fullName(inst: Instance, root: Instance): string
	local names = {}
	local current: Instance? = inst
	while current and current ~= root and current ~= workspace do
		table.insert(names, 1, current.Name)
		current = current.Parent
	end
	return table.concat(names, ".")
end

local currentMap: any = nil

-- Collidable map parts overlapping a box (exact shapes).
local function blockers(cf: CFrame, size: Vector3): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { currentMap.Folder }
	params.RespectCanCollide = true
	probe.Size = size
	probe.CFrame = cf
	return workspace:GetPartsInPart(probe, params)
end

local function rayDown(position: Vector3, fromAbove: number, length: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { currentMap.Folder, workspace.Terrain }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return workspace:Raycast(position + Vector3.new(0, fromAbove, 0), Vector3.new(0, -length, 0), params)
end

-- Something standing on `position` (feet at its top) is not inside geometry and has ground under it.
local function standClear(label: string, position: Vector3, size: Vector3): string?
	local hit = rayDown(position, 2, 5)
	if not hit then
		return label .. ": no ground under " .. fmt(position)
	end
	if math.abs(hit.Position.Y - position.Y) > 1.2 then
		return string.format("%s at %s: ground is at %.1f", label, fmt(position), hit.Position.Y)
	end
	local center = Vector3.new(position.X, hit.Position.Y + 0.35 + size.Y / 2, position.Z)
	local found = blockers(CFrame.new(center), size)
	if #found > 0 then
		return string.format("%s at %s overlaps %s", label, fmt(position), fullName(found[1], currentMap.Folder))
	end
	return nil
end

local agent = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })

-- (ok, status, length of the path in studs)
local function pathBetween(a: Vector3, b: Vector3): (boolean, string, number)
	local ok, err = pcall(function()
		agent:ComputeAsync(a + Vector3.new(0, 2.6, 0), b + Vector3.new(0, 2.6, 0))
	end)
	if not ok then
		return false, "error " .. tostring(err), 0
	end
	if agent.Status ~= Enum.PathStatus.Success then
		return false, agent.Status.Name, 0
	end
	local points = agent:GetWaypoints()
	local length = 0
	for i = 2, #points do
		length += (points[i].Position - points[i - 1].Position).Magnitude
	end
	local last = points[#points]
	if last and flat(last.Position - b).Magnitude > 8 then
		return false, "ends " .. math.floor(flat(last.Position - b).Magnitude) .. " studs short", length
	end
	return true, "Success", length
end

local function lineOfSight(a: Vector3, b: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { currentMap.Folder, workspace.Terrain }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return workspace:Raycast(a, b - a, params) == nil
end

local function check(campaignId: string)
	local started = os.clock()
	local map = MapBuilder.build(campaignId)
	currentMap = map
	local buildTime = os.clock() - started
	task.wait(0.5)
	local partCount, lightCount = 0, 0
	for _, inst in map.Folder:GetDescendants() do
		if inst:IsA("BasePart") then
			partCount += 1
		elseif inst:IsA("Light") then
			lightCount += 1
		end
	end
	table.insert(lines, string.format("%s: built in %.1f s, %d parts, %d lights", campaignId, buildTime, partCount, lightCount))
	local function fail(text: string)
		table.insert(failures, campaignId .. ": " .. text)
		table.insert(lines, "  FAIL " .. text)
	end
	local function note(text: string)
		table.insert(lines, "  " .. text)
	end
	if partCount > 6000 then
		fail(string.format("%d parts (limit about 6,000)", partCount))
	end

	-- Shape.
	if map.CampaignId ~= campaignId then
		fail("CampaignId is " .. tostring(map.CampaignId))
	end
	if typeof(map.DisplayName) ~= "string" or map.DisplayName ~= (Campaigns :: any)[campaignId].DisplayName then
		fail("DisplayName is " .. tostring(map.DisplayName))
	end
	if not (map.Folder and map.Folder:IsA("Folder") and map.Folder.Parent == workspace) then
		fail("Folder is not a Folder in the workspace")
	end
	if not (map.Lighting and map.Lighting.Start and map.Lighting.End) then
		fail("no Lighting.Start / End")
	end
	if #map.PlayerSpawns < 4 then
		fail(#map.PlayerSpawns .. " player spawns (want 4+)")
	end
	if #map.Sites ~= 6 then
		fail(#map.Sites .. " sites (want 6)")
	end
	for index, site in map.Sites do
		local want = EXPECTED_SITES[campaignId][index]
		if site.Id ~= want or site.Act ~= index or typeof(site.Name) ~= "string" then
			fail(string.format("site %d is %s act %s (want %s act %d)", index, tostring(site.Id), tostring(site.Act), want, index))
		end
		if site.Radius < 45 or site.Radius > 65 then
			fail(string.format("%s radius %s", site.Id, tostring(site.Radius)))
		end
		if #site.Spawns < 10 or #site.Spawns > 16 then
			fail(string.format("%s has %d spawns (want 10-16)", site.Id, #site.Spawns))
		end
		if index == 6 then
			if not site.Pustules or #site.Pustules ~= 6 then
				fail(string.format("%s has %d pustules (want 6)", site.Id, site.Pustules and #site.Pustules or 0))
			end
		elseif site.Pustules then
			fail(site.Id .. " has pustules but isn't act VI")
		end
	end
	if #map.SupplySites ~= 4 then
		fail(#map.SupplySites .. " supply sites (want 4)")
	end
	local evac = map.Evac
	if not evac or evac.Vehicle ~= VEHICLE[campaignId] or evac.Radius < 14 or evac.Radius > 24 or #evac.Approach < 2 then
		fail("evac is incomplete or wrong: " .. (if evac then tostring(evac.Vehicle) .. " r" .. tostring(evac.Radius) else "nil"))
	end
	if #map.Notes ~= 10 then
		fail(#map.Notes .. " notes (want 10)")
	end
	local noteIds = {}
	for _, n in map.Notes do
		noteIds[n.Id] = true
	end
	for i = 1, 10 do
		local id = string.format("%s%02d", NOTE_PREFIX[campaignId], i)
		if not noteIds[id] then
			fail("note " .. id .. " missing")
		end
	end
	if #map.RoamSpawns < 20 then
		fail(#map.RoamSpawns .. " roam spawns (want 20+)")
	end
	if campaignId == "LowTide" then
		local water = map.Water
		if not (water and water.Part and water.LowY < water.HighY) then
			fail("LowTide needs Water { Part, LowY, HighY }")
		end
	end
	local function inBounds(p: Vector3): boolean
		return p.X >= map.Bounds.Min.X and p.X <= map.Bounds.Max.X and p.Z >= map.Bounds.Min.Z and p.Z <= map.Bounds.Max.Z
	end

	-- Lamps.
	local lampsBySite: { [string]: number } = {}
	for _, lamp in CollectionService:GetTagged("SiteLamp") do
		if lamp:IsDescendantOf(map.Folder) then
			local siteId = lamp:GetAttribute("Site")
			if not lamp:FindFirstChildWhichIsA("Light") then
				fail("SiteLamp " .. fullName(lamp, map.Folder) .. " has no light")
			end
			if typeof(siteId) == "string" then
				lampsBySite[siteId] = (lampsBySite[siteId] or 0) + 1
			else
				fail("SiteLamp without a Site attribute: " .. fullName(lamp, map.Folder))
			end
		end
	end

	-- Sites: ground, room for the beacon, walkability, spawns, paths.
	local insertion = map.PlayerSpawns[1].Position
	local siteSummaries = {}
	local spawnFailures = 0
	for _, site in map.Sites do
		local beacon = site.Beacon.Position
		local hit = rayDown(beacon, 4, 12)
		if not hit or math.abs(hit.Position.Y - beacon.Y) > 0.8 or hit.Normal.Y < 0.9 then
			fail(string.format("%s beacon %s is not on flat solid ground (hit %s)", site.Id, fmt(beacon), if hit then string.format("%.1f n%.2f", hit.Position.Y, hit.Normal.Y) else "nothing"))
		end
		local room = blockers(CFrame.new(beacon + Vector3.new(0, 6, 0)), Vector3.new(4, 11, 4))
		if #room > 0 then
			fail(string.format("%s beacon has no room: %s", site.Id, fullName(room[1], map.Folder)))
		end
		-- Walkable share of the circle.
		local total, open = 0, 0
		for ring = 1, 8 do
			local r = site.Radius * (ring - 0.5) / 8
			local steps = math.max(6, math.floor(2 * math.pi * r / 7))
			for s = 0, steps - 1 do
				local angle = s / steps * math.pi * 2
				local p = beacon + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
				total += 1
				local g = rayDown(Vector3.new(p.X, beacon.Y, p.Z), 14, 30)
				if g and g.Normal.Y > 0.8 and math.abs(g.Position.Y - beacon.Y) < 6 then
					local clear = blockers(CFrame.new(g.Position + Vector3.new(0, 2.8, 0)), Vector3.new(2, 4.6, 2))
					if #clear == 0 then
						open += 1
					end
				end
			end
		end
		local walkable = open / total
		if walkable < 0.7 then
			fail(string.format("%s circle is only %d%% walkable", site.Id, math.floor(walkable * 100)))
		end
		-- Spawns.
		local hidden, long, worst = 0, 0, 0
		local eye = beacon + Vector3.new(0, 6, 0)
		for index, spawn in site.Spawns do
			local d = flat(spawn - beacon).Magnitude
			if d < 69 or d > 131 then
				fail(string.format("%s spawn %d is %.0f studs from the beacon", site.Id, index, d))
			end
			local problem = standClear(site.Id .. " spawn " .. index, spawn, Vector3.new(2.4, 4.4, 2.4))
			if problem then
				fail(problem)
			end
			if not lineOfSight(eye, spawn + Vector3.new(0, 3, 0)) then
				hidden += 1
			end
			local ok, status, length = pathBetween(spawn, beacon)
			if not ok then
				spawnFailures += 1
				fail(string.format("%s spawn %d %s has no path to the beacon (%s)", site.Id, index, fmt(spawn), status))
			else
				local ratio = length / math.max(1, d)
				worst = math.max(worst, ratio)
				if ratio > 2.6 or length > 330 then
					long += 1
				end
			end
		end
		local okIn, statusIn, lengthIn = pathBetween(insertion, beacon)
		if not okIn then
			fail(string.format("%s: no path from the insertion (%s)", site.Id, statusIn))
		end
		if (lampsBySite[site.Id] or 0) < 3 then
			fail(string.format("%s has %d SiteLamps (want 3+)", site.Id, lampsBySite[site.Id] or 0))
		end
		if site.Pustules then
			for index, p in site.Pustules do
				if flat(p - beacon).Magnitude > site.Radius then
					fail(string.format("%s pustule %d is outside the circle", site.Id, index))
				end
				local problem = standClear(site.Id .. " pustule " .. index, p, Vector3.new(2, 3, 2))
				if problem then
					fail(problem)
				end
			end
		end
		table.insert(siteSummaries, string.format(
			"  %-10s %s r%d: %d%% walkable, %d spawns (%d hidden from the beacon, %d long paths, worst ratio %.1f), %d lamps, from insertion %.0f studs",
			site.Id,
			fmt(beacon),
			site.Radius,
			math.floor(walkable * 100),
			#site.Spawns,
			hidden,
			long,
			worst,
			lampsBySite[site.Id] or 0,
			lengthIn
		))
	end
	for _, line in siteSummaries do
		table.insert(lines, line)
	end
	-- Consecutive sites.
	local gaps = {}
	for i = 2, #map.Sites do
		table.insert(gaps, string.format("%.0f", flat(map.Sites[i].Beacon.Position - map.Sites[i - 1].Beacon.Position).Magnitude))
	end
	note("site to site (straight): " .. table.concat(gaps, ", "))

	-- Player spawns.
	for index, cf in map.PlayerSpawns do
		local problem = standClear("player spawn " .. index, cf.Position, Vector3.new(2, 5, 2))
		if problem then
			fail(problem)
		end
	end
	-- Supply.
	for index, cf in map.SupplySites do
		local problem = standClear("supply " .. index, cf.Position, Vector3.new(4.2, 3, 2.8))
		if problem then
			fail(problem)
		end
		local ok, status = pathBetween(insertion, cf.Position)
		if not ok then
			fail(string.format("supply %d %s unreachable from the insertion (%s)", index, fmt(cf.Position), status))
		end
		if not inBounds(cf.Position) then
			fail("supply " .. index .. " out of bounds")
		end
	end
	-- Evac.
	if evac then
		local problem = standClear("radio", evac.Radio.Position, Vector3.new(1.8, 1.4, 1.4))
		if problem then
			fail(problem)
		end
		if flat(evac.Radio.Position - evac.LandingZone).Magnitude > evac.Radius + 30 then
			fail("the radio is far from the landing zone")
		end
		local lzProblem = standClear("landing zone", evac.LandingZone, Vector3.new(evac.Radius * 1.1, 6, evac.Radius * 1.1))
		if lzProblem then
			fail(lzProblem)
		end
		local last = map.Sites[#map.Sites].Beacon.Position
		local ok, status, length = pathBetween(last, evac.LandingZone)
		if not ok then
			fail("landing zone unreachable from the last site (" .. status .. ")")
		end
		local okR, statusR = pathBetween(evac.LandingZone, evac.Radio.Position)
		if not okR then
			fail("radio unreachable from the landing zone (" .. statusR .. ")")
		end
		note(string.format("evac %s at %s r%d, %.0f studs walk from the last beacon, approach %d points", evac.Vehicle, fmt(evac.LandingZone), evac.Radius, length, #evac.Approach))
	end
	-- Notes lie on something.
	for _, n in map.Notes do
		local hit = rayDown(n.CFrame.Position, 0.6, 2)
		if not hit or math.abs(hit.Position.Y - n.CFrame.Position.Y) > 0.3 then
			fail(string.format("note %s at %s doesn't rest on a surface", n.Id, fmt(n.CFrame.Position)))
		end
		local above = blockers(CFrame.new(n.CFrame.Position + Vector3.new(0, 0.8, 0)), Vector3.new(1, 1.2, 1))
		if #above > 0 then
			fail(string.format("note %s is inside %s", n.Id, fullName(above[1], map.Folder)))
		end
	end
	-- Notes sit at the sites the story gives them (skipped if the story module is missing or broken).
	local storyFolder = ReplicatedStorage.Shared:FindFirstChild("Story")
	local storyModule = storyFolder and storyFolder:FindFirstChild(campaignId)
	if storyModule then
		local okStory, story = pcall(require, storyModule)
		if okStory and typeof(story) == "table" and typeof(story.Notes) == "table" then
			local siteOf = {}
			for _, n in story.Notes do
				siteOf[n.Id] = n.Site
			end
			for _, n in map.Notes do
				if siteOf[n.Id] and siteOf[n.Id] ~= n.Site then
					fail(string.format("note %s is at %s but the story puts it at %s", n.Id, tostring(n.Site), tostring(siteOf[n.Id])))
				end
				local site = nil
				for _, s in map.Sites do
					if s.Id == n.Site then
						site = s
					end
				end
				if site and flat(n.CFrame.Position - site.Beacon.Position).Magnitude > site.Radius + 40 then
					fail(string.format("note %s is %.0f studs from its site %s", n.Id, flat(n.CFrame.Position - site.Beacon.Position).Magnitude, n.Site))
				end
			end
		else
			note("story module didn't load; note sites not compared")
		end
	end
	-- Roam spawns.
	local roamBad = 0
	for index, p in map.RoamSpawns do
		local problem = standClear("roam spawn " .. index, p, Vector3.new(2, 4.4, 2))
		if problem then
			roamBad += 1
			if roamBad <= 3 then
				fail(problem)
			end
		end
	end
	-- A sample of roam spawns must reach the nearest site.
	local roamPathFails = 0
	for index = 1, #map.RoamSpawns, 4 do
		local p = map.RoamSpawns[index]
		local best, bestD = nil, math.huge
		for _, site in map.Sites do
			local d = flat(site.Beacon.Position - p).Magnitude
			if d < bestD then
				best, bestD = site, d
			end
		end
		local ok, status = pathBetween(p, best.Beacon.Position)
		if not ok then
			roamPathFails += 1
			fail(string.format("roam spawn %d %s has no path to %s (%s)", index, fmt(p), best.Id, status))
		end
	end
	note(string.format("%d player spawns, %d supply sites, %d notes, %d roam spawns (%d sampled paths failed), %d spawn paths failed", #map.PlayerSpawns, #map.SupplySites, #map.Notes, #map.RoamSpawns, roamPathFails, spawnFailures))
	note(string.format("checked in %.1f s", os.clock() - started))
	map.Folder:Destroy()
	workspace.Terrain:Clear()
end

for _, campaignId in CAMPAIGNS or Campaigns.Order do
	local ok, err = pcall(check, campaignId)
	if not ok then
		table.insert(failures, campaignId .. ": build or check errored: " .. tostring(err))
		table.insert(lines, campaignId .. ": ERROR " .. tostring(err))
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
	return "FAILED (" .. #failures .. "):\n" .. table.concat(failures, "\n")
end
return "ok"
