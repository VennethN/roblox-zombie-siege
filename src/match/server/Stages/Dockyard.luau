-- Dockyard: a cargo port on a rainy night. The core stands in a floodlit loading yard walled in by
-- stacked shipping containers, with three ways in:
--   North: a long, straight, open road between warehouses and container stacks (long sight lines,
--          two gantry cranes overhead).
--   East:  a tight maze of container stacks: short sight lines and blind corners.
--   West:  the waterfront, along the quay under the ship-to-shore cranes, water on one side.
-- The extraction chopper lands at the end of the pier, through the gate in the yard's south wall.
local Kit = require(script.Parent.Kit)
local StageLighting = require(script.Parent.Parent.Systems.StageLighting)

local COLORS = Kit.COLORS
local part, deco = Kit.part, Kit.deco

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Dockyard = {
	Id = "Dockyard",
	DisplayName = "Dockyard",
	Description = "A rainy cargo port. A long open road, a container maze and the waterfront.",
	Lighting = {
		Start = {
			ClockTime = 18.6,
			Brightness = 1.7,
			ExposureCompensation = 0.1,
			Ambient = rgb(54, 58, 68),
			OutdoorAmbient = rgb(98, 106, 124),
			EnvironmentDiffuseScale = 0.5,
			EnvironmentSpecularScale = 0.95,
			ShadowSoftness = 0.4,
			Atmosphere = { Density = 0.36, Offset = 0.12, Color = rgb(150, 160, 176), Decay = rgb(72, 82, 102), Glare = 0.15, Haze = 1.8 },
			ColorCorrection = { TintColor = rgb(236, 240, 255), Contrast = 0.12, Saturation = -0.04, Brightness = 0.01 },
			Bloom = { Intensity = 0.8, Size = 26, Threshold = 1.15 },
			SunRays = { Intensity = 0.04, Spread = 0.5 },
			Clouds = { Cover = 0.86, Density = 0.62, Color = rgb(120, 126, 142) },
		} :: StageLighting.Preset,
		End = {
			ClockTime = 21.8,
			Brightness = 1.4,
			ExposureCompensation = 0.3,
			Ambient = rgb(36, 42, 54),
			OutdoorAmbient = rgb(66, 78, 100),
			EnvironmentDiffuseScale = 0.45,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.4,
			Atmosphere = { Density = 0.42, Offset = 0.15, Color = rgb(82, 98, 120), Decay = rgb(30, 40, 58), Glare = 0.05, Haze = 2.2 },
			ColorCorrection = { TintColor = rgb(216, 228, 255), Contrast = 0.16, Saturation = -0.08, Brightness = 0.02 },
			Bloom = { Intensity = 1.1, Size = 30, Threshold = 0.95 },
			SunRays = { Intensity = 0.02, Spread = 0.4 },
			Clouds = { Cover = 0.92, Density = 0.7, Color = rgb(60, 66, 80) },
		} :: StageLighting.Preset,
	},
}

local ASPHALT = rgb(40, 42, 46)
local QUAY_Z = 92 -- the water starts here
local YARD = 67.2 -- centre line of the yard's container walls
local CW, CH = 9.6, 9.6 -- container width and height
local CONTAINER_COLORS = {
	rgb(146, 62, 46), -- rust red
	rgb(46, 78, 118), -- navy
	rgb(46, 108, 96), -- teal green
	rgb(190, 110, 44), -- orange
	rgb(116, 120, 126), -- grey
	rgb(176, 148, 62), -- ochre
	rgb(196, 198, 194), -- white
	rgb(88, 64, 92), -- plum
}

---------------------------------------------------------------------------------------------------
-- Containers

local function containerColor(rng: Random): Color3
	return CONTAINER_COLORS[rng:NextInteger(1, #CONTAINER_COLORS)]
end

-- One container, its doors at the +Z end. `cf` is the box's centre.
local function container(parent: Instance, cf: CFrame, length: number, color: Color3, width: number?, doors: boolean?)
	local w = width or CW
	part(parent, { Name = "Container", Size = Vector3.new(w, CH, length), CFrame = cf, Color = color, Material = Enum.Material.Metal })
	if doors ~= false then
		deco(parent, {
			Name = "ContainerDoors",
			Size = Vector3.new(w + 0.12, CH + 0.12, 0.3),
			CFrame = cf * CFrame.new(0, 0, length / 2 - 0.1),
			Color = color:Lerp(Color3.new(0, 0, 0), 0.4),
			Material = Enum.Material.Metal,
		})
	end
end

-- A stack of `tiers` containers on the ground at `position`, lying along X or Z.
local function stack(parent: Instance, position: Vector3, alongX: boolean, length: number, tiers: number, rng: Random, width: number?, doors: boolean?)
	for tier = 1, tiers do
		local nudge = if tier > 1 then rng:NextNumber(-0.6, 0.6) else 0
		local flip = rng:NextNumber() < 0.5
		local yaw = (if alongX then 90 else 0) + (if flip then 180 else 0) + (if tier > 1 then rng:NextNumber(-0.8, 0.8) else 0)
		local cf = CFrame.new(position + Vector3.new(0, (tier - 0.5) * CH + (tier - 1) * 0.04, 0)) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.new(0, 0, nudge)
		container(parent, cf, length, containerColor(rng), width, doors)
	end
end

-- Containers end to end from `a` to `b` (an axis-aligned line on the ground), each stack a random
-- number of tiers between `minTiers` and `maxTiers`.
local function containerRow(parent: Instance, a: Vector3, b: Vector3, minTiers: number, maxTiers: number, rng: Random)
	local alongX = math.abs(b.X - a.X) > math.abs(b.Z - a.Z)
	local length = (b - a).Magnitude
	local count = math.max(1, math.ceil(length / 44))
	local piece = length / count
	for i = 1, count do
		local center = a:Lerp(b, (i - 0.5) / count)
		stack(parent, center, alongX, piece - 0.6, rng:NextInteger(minTiers, maxTiers), rng)
	end
end

---------------------------------------------------------------------------------------------------
-- Port structures

-- Gate frame at a wall opening: two hazard-striped posts and a lintel with a lamp.
local function gateFrame(parent: Instance, center: Vector3, alongX: boolean, half: number, height: number)
	local cf = CFrame.new(center) * CFrame.Angles(0, if alongX then 0 else math.rad(90), 0)
	for _, side in { -1, 1 } do
		local post = cf * CFrame.new(side * (half + 1.3), height / 2, 0)
		part(parent, { Name = "GatePost", Size = Vector3.new(2.6, height, CW + 0.6), CFrame = post, Color = COLORS.WallDark, Material = Enum.Material.Metal })
		for i = 0, 2 do
			deco(parent, {
				Name = "HazardStripe",
				Size = Vector3.new(2.7, 0.9, CW + 0.7),
				CFrame = post * CFrame.new(0, -height / 2 + 1.2 + i * 1.8, 0),
				Color = if i % 2 == 0 then COLORS.Hazard else COLORS.WallDark,
			})
		end
	end
	deco(parent, { Name = "Lintel", Size = Vector3.new(half * 2 + 5.2, 1.8, 1.6), CFrame = cf * CFrame.new(0, height - 0.9, 0), Color = COLORS.WallDark, Material = Enum.Material.Metal })
	local strip = deco(parent, { Name = "GateStrip", Size = Vector3.new(half * 2 + 4, 0.3, 1.7), CFrame = cf * CFrame.new(0, height - 2, 0), Color = COLORS.Orange, Material = Enum.Material.Neon })
	Kit.light(strip, COLORS.Sodium, 26, 1.1)
end

-- A dockside warehouse: a long shed with roll-up doors facing the road (towards +X when faceX = 1) and
-- lamps over them.
local function warehouse(parent: Instance, center: Vector3, size: Vector3, faceX: number)
	local model = Instance.new("Model")
	model.Name = "Warehouse"
	local body = rgb(86, 94, 106)
	part(model, { Name = "Shed", Size = size, CFrame = CFrame.new(center + Vector3.new(0, size.Y / 2, 0)), Color = body, Material = Enum.Material.Metal })
	deco(model, { Name = "Roof", Size = Vector3.new(size.X + 2, 1.2, size.Z + 2), CFrame = CFrame.new(center + Vector3.new(0, size.Y + 0.6, 0)), Color = rgb(52, 56, 64), Material = Enum.Material.Metal })
	deco(model, { Name = "Band", Size = Vector3.new(size.X + 0.2, 1.4, size.Z + 0.2), CFrame = CFrame.new(center + Vector3.new(0, 3.5, 0)), Color = rgb(60, 66, 76), Material = Enum.Material.Metal })
	local front = center.X + faceX * (size.X / 2 + 0.15)
	local doors = math.max(1, math.floor(size.Z / 30))
	for i = 1, doors do
		local z = center.Z - size.Z / 2 + (i - 0.5) * (size.Z / doors)
		deco(model, { Name = "RollerDoor", Size = Vector3.new(0.3, 14, 16), CFrame = CFrame.new(front, 7, z), Color = rgb(150, 154, 160), Material = Enum.Material.Metal })
		local lamp = deco(model, {
			Name = "DoorLamp",
			Size = Vector3.new(1.2, 0.5, 2.4),
			CFrame = CFrame.new(front + faceX * 0.6, 16.5, z),
			Color = COLORS.Sodium,
			Material = Enum.Material.Neon,
		})
		if i % 2 == 1 then
			Kit.light(lamp, COLORS.Sodium, 24, 1.2)
		end
		deco(model, {
			Name = "Windows",
			Size = Vector3.new(0.3, 1.6, 12),
			CFrame = CFrame.new(front, size.Y - 5, z),
			Color = rgb(150, 190, 210),
			Material = Enum.Material.Neon,
			Transparency = 0.35,
		})
	end
	model.Parent = parent
end

-- A ship-to-shore crane straddling the quay at `x`: legs on the landward rail (z = 60) and at the quay
-- edge (z = 90), its boom out over the water, lamps under the boom lighting the lane below.
local function quayCrane(parent: Instance, x: number)
	local model = Instance.new("Model")
	model.Name = "QuayCrane"
	local paint = rgb(196, 120, 40)
	local dark = rgb(60, 50, 44)
	local legTop = 46
	for _, z in { 60, 90 } do
		for _, dx in { -11, 11 } do
			part(model, { Name = "CraneLeg", Size = Vector3.new(2.4, legTop, 2.4), CFrame = CFrame.new(x + dx, legTop / 2, z), Color = paint, Material = Enum.Material.Metal })
			deco(model, { Name = "Bogie", Size = Vector3.new(5, 2, 3.2), CFrame = CFrame.new(x + dx, 1, z), Color = dark, Material = Enum.Material.Metal })
		end
		deco(model, { Name = "Portal", Size = Vector3.new(26, 3, 2.6), CFrame = CFrame.new(x, legTop - 1.5, z), Color = paint, Material = Enum.Material.Metal })
		deco(model, { Name = "SillBeam", Size = Vector3.new(24, 1.6, 2.2), CFrame = CFrame.new(x, 24, z), Color = paint, Material = Enum.Material.Metal })
	end
	for _, dx in { -11, 11 } do
		deco(model, { Name = "Girder", Size = Vector3.new(2, 2.4, 34), CFrame = CFrame.new(x + dx, legTop, 75), Color = paint, Material = Enum.Material.Metal })
		Kit.beam(model, Vector3.new(x + dx, 24, 60), Vector3.new(x + dx, legTop - 2, 90), 1, paint)
	end
	-- Boom from the backreach over the land out over the water.
	local boomY = legTop + 6
	deco(model, { Name = "Boom", Size = Vector3.new(6, 3.2, 150), CFrame = CFrame.new(x, boomY, 105), Color = paint, Material = Enum.Material.Metal })
	deco(model, { Name = "MachineHouse", Size = Vector3.new(14, 7, 16), CFrame = CFrame.new(x, boomY + 5, 50), Color = rgb(200, 200, 196), Material = Enum.Material.Metal })
	deco(model, { Name = "Apex", Size = Vector3.new(2, 22, 2), CFrame = CFrame.new(x, boomY + 12, 70), Color = paint, Material = Enum.Material.Metal })
	Kit.beam(model, Vector3.new(x, boomY + 22, 70), Vector3.new(x, boomY + 1, 172), 0.5, dark)
	Kit.beam(model, Vector3.new(x, boomY + 22, 70), Vector3.new(x, boomY + 1, 36), 0.5, dark)
	deco(model, { Name = "Trolley", Size = Vector3.new(7, 3, 8), CFrame = CFrame.new(x, boomY - 3, 128), Color = dark, Material = Enum.Material.Metal })
	deco(model, { Name = "Cab", Size = Vector3.new(4, 3.5, 5), CFrame = CFrame.new(x, boomY - 6.5, 128), Color = rgb(120, 170, 190), Material = Enum.Material.Glass, Transparency = 0.3 })
	Kit.beam(model, Vector3.new(x, boomY - 4.5, 128), Vector3.new(x, 18, 128), 0.2, dark)
	deco(model, { Name = "Spreader", Size = Vector3.new(40, 1.2, 8.6), CFrame = CFrame.new(x, 17.4, 128), Color = COLORS.Hazard, Material = Enum.Material.Metal })
	for _, z in { 72, 110 } do
		local lamp = deco(model, {
			Name = "BoomLamp",
			Size = Vector3.new(2.4, 2.4, 0.6),
			CFrame = CFrame.lookAt(Vector3.new(x, boomY - 2, z), Vector3.new(x, 0, z + 1)),
			Color = rgb(255, 236, 200),
			Material = Enum.Material.Neon,
		})
		Kit.spot(lamp, rgb(255, 226, 180), 60, 2.2, 70, z == 72)
	end
	for _, z in { 30, 178 } do
		local warning = deco(model, { Name = "WarningLight", Shape = Enum.PartType.Ball, Size = Vector3.one, CFrame = CFrame.new(x, boomY + 2.2, z), Color = COLORS.Warning, Material = Enum.Material.Neon })
		Kit.light(warning, COLORS.Warning, 10, 1)
	end
	model.Parent = parent
end

-- A gantry crane straddling the north road (legs at x = ±span).
local function roadGantry(parent: Instance, z: number, span: number)
	local model = Instance.new("Model")
	model.Name = "Gantry"
	local paint = rgb(70, 120, 150)
	local height = 34
	for _, side in { -1, 1 } do
		for _, dz in { -9, 9 } do
			part(model, { Name = "GantryLeg", Size = Vector3.new(2, height, 2), CFrame = CFrame.new(side * span, height / 2, z + dz), Color = paint, Material = Enum.Material.Metal })
		end
		deco(model, { Name = "GantrySill", Size = Vector3.new(3, 2.4, 22), CFrame = CFrame.new(side * span, 1.2, z), Color = rgb(40, 44, 50), Material = Enum.Material.Metal })
		Kit.beam(model, Vector3.new(side * span, 4, z - 9), Vector3.new(side * span, height - 3, z + 9), 0.8, paint)
	end
	for _, dz in { -9, 9 } do
		deco(model, { Name = "GantryBeam", Size = Vector3.new(span * 2 + 6, 3, 2.4), CFrame = CFrame.new(0, height + 1.5, z + dz), Color = paint, Material = Enum.Material.Metal })
	end
	deco(model, { Name = "GantryTrolley", Size = Vector3.new(10, 3.6, 22), CFrame = CFrame.new(span * 0.3, height + 4, z), Color = rgb(200, 200, 196), Material = Enum.Material.Metal })
	for _, x in { -span * 0.5, span * 0.5 } do
		local lamp = deco(model, {
			Name = "GantryLamp",
			Size = Vector3.new(2.2, 2.2, 0.6),
			CFrame = CFrame.lookAt(Vector3.new(x, height - 0.2, z), Vector3.new(x, 0, z + 6)),
			Color = rgb(255, 236, 200),
			Material = Enum.Material.Neon,
		})
		Kit.spot(lamp, rgb(255, 226, 180), 56, 2, 75)
	end
	local warning = deco(model, { Name = "WarningLight", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, CFrame = CFrame.new(span + 2, height + 3.6, z), Color = COLORS.Warning, Material = Enum.Material.Neon })
	Kit.light(warning, COLORS.Warning, 8, 0.8)
	model.Parent = parent
end

-- The cargo ship moored along the quay (decoration out on the water).
local function ship(parent: Instance, rng: Random)
	local model = Instance.new("Model")
	model.Name = "CargoShip"
	local x0, x1, z = -350, -160, 124
	local hull = rgb(40, 52, 70)
	deco(model, { Name = "Hull", Size = Vector3.new(x1 - x0, 20, 38), CFrame = CFrame.new((x0 + x1) / 2, 2, z), Color = hull, Material = Enum.Material.Metal })
	deco(model, { Name = "Bow", Size = Vector3.new(26.9, 20, 26.9), CFrame = CFrame.new(x1 + 2, 2, z) * CFrame.Angles(0, math.rad(45), 0), Color = hull, Material = Enum.Material.Metal })
	deco(model, { Name = "Boot", Size = Vector3.new(x1 - x0 + 2, 3, 38.4), CFrame = CFrame.new((x0 + x1) / 2, -6, z), Color = rgb(120, 40, 36), Material = Enum.Material.Metal })
	deco(model, { Name = "Rail", Size = Vector3.new(x1 - x0, 0.5, 38.6), CFrame = CFrame.new((x0 + x1) / 2, 12.3, z), Color = rgb(200, 200, 196), Material = Enum.Material.Metal })
	-- Superstructure at the stern with lit bridge windows.
	local sx = x0 + 18
	deco(model, { Name = "Bridge", Size = Vector3.new(20, 26, 34), CFrame = CFrame.new(sx, 25, z), Color = rgb(206, 206, 200), Material = Enum.Material.Metal })
	for level = 0, 3 do
		deco(model, { Name = "BridgeWindows", Size = Vector3.new(20.2, 1.2, 34.2), CFrame = CFrame.new(sx, 16 + level * 5.5, z), Color = rgb(255, 222, 160), Material = Enum.Material.Neon, Transparency = 0.25 })
	end
	deco(model, { Name = "Wings", Size = Vector3.new(6, 1.5, 44), CFrame = CFrame.new(sx + 4, 37, z), Color = rgb(206, 206, 200), Material = Enum.Material.Metal })
	deco(model, { Name = "Funnel", Size = Vector3.new(8, 12, 8), CFrame = CFrame.new(sx - 4, 44, z), Color = rgb(60, 70, 80), Material = Enum.Material.Metal })
	local mast = deco(model, { Name = "MastLight", Shape = Enum.PartType.Ball, Size = Vector3.one, CFrame = CFrame.new(sx + 2, 52, z), Color = COLORS.Warning, Material = Enum.Material.Neon })
	Kit.light(mast, COLORS.Warning, 12, 1)
	-- Deck cargo: bays of stacked containers.
	for bay = 0, 6 do
		local bx = sx + 26 + bay * 22
		if bx > x1 - 10 then
			break
		end
		for row = -1, 1 do
			local tiers = rng:NextInteger(2, 4)
			for tier = 1, tiers do
				deco(model, {
					Name = "DeckContainer",
					Size = Vector3.new(20.6, CH, CW + 1.6),
					CFrame = CFrame.new(bx, 12.5 + (tier - 0.5) * CH, z + row * 11.4),
					Color = containerColor(rng),
					Material = Enum.Material.Metal,
				})
			end
		end
	end
	for _, x in { x0 + 4, x1 + 12 } do
		local navigation = deco(model, { Name = "NavLight", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.8, CFrame = CFrame.new(x, 14, z), Color = rgb(120, 255, 160), Material = Enum.Material.Neon })
		Kit.light(navigation, rgb(120, 255, 160), 10, 0.8)
	end
	model.Parent = parent
end

local function puddle(parent: Instance, position: Vector3, rng: Random)
	local w = rng:NextNumber(4, 10)
	local p = Kit.cylinder(parent, position + Vector3.new(0, 0.03, 0), w, 0.06, {
		Name = "Puddle",
		Color = rgb(22, 26, 32),
		Material = Enum.Material.Glass,
		Reflectance = 0.35,
		Transparency = 0.15,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	p.Size = Vector3.new(0.06, w, w * rng:NextNumber(0.5, 1))
end

local function bollard(parent: Instance, position: Vector3)
	Kit.cylinder(parent, position + Vector3.new(0, 1, 0), 1.6, 2, { Name = "Bollard", Color = rgb(40, 44, 50), Material = Enum.Material.Metal })
	Kit.cylinder(parent, position + Vector3.new(0, 2.1, 0), 2.2, 0.4, { Name = "BollardCap", Color = COLORS.Hazard, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false })
end

---------------------------------------------------------------------------------------------------
-- The container maze east of the yard: a grid of 24-stud cells. Corridor cells are open; every cell
-- touching a corridor gets a container stack, so the corridors are walled in.

local CELL = 24
local MAZE_X0, MAZE_X1 = 84, 324 -- cell centres
local MAZE_Z0, MAZE_Z1 = -120, 72

local function cellKey(x: number, z: number): string
	return x .. "," .. z
end

local function mazeCorridors(points: { Vector3 }): { [string]: boolean }
	local open: { [string]: boolean } = {}
	local function snap(value: number, origin: number): number
		return math.floor((value - origin) / CELL + 0.5) * CELL + origin
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local steps = math.max(1, math.ceil(math.max(math.abs(b.X - a.X), math.abs(b.Z - a.Z)) / (CELL / 2)))
		for s = 0, steps do
			local p = a:Lerp(b, s / steps)
			open[cellKey(snap(p.X, MAZE_X0), snap(p.Z, MAZE_Z0))] = true
		end
	end
	-- The plaza where the horde comes in.
	for _, x in { 300, 324 } do
		for _, z in { -96, -72, -48 } do
			open[cellKey(x, z)] = true
		end
	end
	return open
end

local function buildMaze(parent: Instance, corridor: { Vector3 }, rng: Random)
	local open = mazeCorridors(corridor)
	local function isOpen(x: number, z: number): boolean
		return open[cellKey(x, z)] == true
	end
	for x = MAZE_X0, MAZE_X1 + CELL, CELL do
		for z = MAZE_Z0, MAZE_Z1, CELL do
			if isOpen(x, z) then
				continue
			end
			local besideX, besideZ, near = false, false, false
			for dx = -1, 1 do
				for dz = -1, 1 do
					if isOpen(x + dx * CELL, z + dz * CELL) then
						near = true
						if dz == 0 and dx ~= 0 then
							besideX = true -- a corridor to the east or west: the wall runs along Z
						elseif dx == 0 and dz ~= 0 then
							besideZ = true -- a corridor to the north or south: the wall runs along X
						end
					end
				end
			end
			if not near then
				continue
			end
			-- Lie the containers along the corridor next to them.
			local alongX = besideZ or not besideX
			local tiers = rng:NextInteger(2, 3)
			for _, offset in { -5.85, 5.85 } do
				local position = Vector3.new(x, 0, z) + (if alongX then Vector3.new(0, 0, offset) else Vector3.new(offset, 0, 0))
				local height = math.clamp(tiers + (if rng:NextNumber() < 0.25 then 1 else 0) - (if rng:NextNumber() < 0.2 then 1 else 0), 2, 4)
				stack(parent, position, alongX, CELL - 0.8, height, rng, 11.2, false)
			end
			if rng:NextNumber() < 0.16 then
				local lamp = deco(parent, {
					Name = "StackLamp",
					Size = Vector3.new(1.2, 0.6, 1.2),
					CFrame = CFrame.new(x, 2 * CH + 0.4, z),
					Color = COLORS.Sodium,
					Material = Enum.Material.Neon,
				})
				Kit.light(lamp, COLORS.Sodium, 30, 1.3)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------

function Dockyard.build(): Kit.Map
	local rng = Random.new(2042)
	local root = Kit.folder("Map", workspace)
	local groundFolder = Kit.folder("Ground", root)
	local yard = Kit.folder("Yard", root)
	local port = Kit.folder("Port", root)
	Kit.worldFolders()

	-- Wet asphalt up to the quay, then the harbour.
	Kit.ground(groundFolder, Vector3.new(0, 0, (QUAY_Z - 410) / 2), Vector2.new(820, QUAY_Z + 410), ASPHALT, Enum.Material.Asphalt, { Reflectance = 0.04 })
	part(groundFolder, { Name = "QuayWall", Size = Vector3.new(820, 8, 2), CFrame = CFrame.new(0, -6, QUAY_Z - 1), Color = rgb(92, 94, 96), Material = Enum.Material.Concrete })
	deco(groundFolder, { Name = "QuayEdge", Size = Vector3.new(820, 0.1, 1.2), CFrame = CFrame.new(0, 0.05, QUAY_Z - 0.6), Color = COLORS.Hazard, Material = Enum.Material.SmoothPlastic })
	deco(groundFolder, {
		Name = "Water",
		Size = Vector3.new(840, 1, 330),
		CFrame = CFrame.new(0, -5, QUAY_Z + 165),
		Color = rgb(18, 32, 42),
		Material = Enum.Material.Glass,
		Reflectance = 0.3,
		Transparency = 0.1,
	})
	Kit.boundary(groundFolder, 410, -30, 120)
	Kit.barrier(groundFolder, Vector3.new(-410, 0, QUAY_Z - 0.5), Vector3.new(-14, 0, QUAY_Z - 0.5))
	Kit.barrier(groundFolder, Vector3.new(14, 0, QUAY_Z - 0.5), Vector3.new(410, 0, QUAY_Z - 0.5))

	local lanes: { Kit.Lane } = {
		{
			Name = "North",
			Points = { Vector3.new(0, 0, -340), Vector3.new(0, 0, -250), Vector3.new(0, 0, -160), Vector3.new(0, 0, -84), Vector3.new(0, 0, -56), Vector3.new(0, 0, -26) },
		},
		{
			Name = "East",
			Points = {
				Vector3.new(310, 0, -72),
				Vector3.new(252, 0, -72),
				Vector3.new(252, 0, 24),
				Vector3.new(180, 0, 24),
				Vector3.new(180, 0, -24),
				Vector3.new(132, 0, -24),
				Vector3.new(132, 0, 0),
				Vector3.new(70, 0, 0),
				Vector3.new(30, 0, 0),
			},
		},
		{
			Name = "West",
			Points = { Vector3.new(-330, 0, 75), Vector3.new(-240, 0, 76), Vector3.new(-150, 0, 74), Vector3.new(-100, 0, 30), Vector3.new(-68, 0, 30), Vector3.new(-30, 0, 8) },
		},
	}

	-- The loading yard: container walls with openings north (road), east (maze) and west (waterfront),
	-- and the extraction gate south to the pier.
	local Y = YARD
	containerRow(yard, Vector3.new(-Y - 4.8, 0, -Y), Vector3.new(-15.6, 0, -Y), 2, 3, rng)
	containerRow(yard, Vector3.new(15.6, 0, -Y), Vector3.new(Y + 4.8, 0, -Y), 2, 3, rng)
	containerRow(yard, Vector3.new(Y, 0, -Y + 4.8), Vector3.new(Y, 0, -15.6), 2, 3, rng)
	containerRow(yard, Vector3.new(Y, 0, 15.6), Vector3.new(Y, 0, Y - 4.8), 2, 3, rng)
	containerRow(yard, Vector3.new(-Y, 0, -Y + 4.8), Vector3.new(-Y, 0, 12.4), 2, 3, rng)
	containerRow(yard, Vector3.new(-Y, 0, 47.6), Vector3.new(-Y, 0, Y - 4.8), 2, 3, rng)
	containerRow(yard, Vector3.new(-Y - 4.8, 0, Y), Vector3.new(-15.2, 0, Y), 2, 2, rng)
	containerRow(yard, Vector3.new(15.2, 0, Y), Vector3.new(Y + 4.8, 0, Y), 2, 2, rng)
	-- Fences closing the quay apron off from the waterfront and the maze.
	containerRow(yard, Vector3.new(-Y, 0, Y + 4.8), Vector3.new(-Y, 0, QUAY_Z - 0.4), 1, 2, rng)
	containerRow(yard, Vector3.new(Y, 0, Y + 4.8), Vector3.new(Y, 0, QUAY_Z - 0.4), 1, 2, rng)
	gateFrame(yard, Vector3.new(0, 0, -Y), true, 14, 22)
	gateFrame(yard, Vector3.new(Y, 0, 0), false, 14, 22)
	gateFrame(yard, Vector3.new(-Y, 0, 30), false, 16, 22)
	gateFrame(yard, Vector3.new(0, 0, Y), true, 12.25, 20)
	local southGate, openSouthGate, closeSouthGate = Kit.extractionGate(yard, CFrame.new(0, 8, Y), 24.5, 16)

	-- Yard paving: painted bays, a gantry overhead and floodlights on the corners.
	deco(yard, { Name = "YardPaving", Size = Vector3.new(Y * 2 - 9.6, 0.1, Y * 2 - 9.6), CFrame = CFrame.new(0, 0.05, 0), Color = rgb(52, 54, 58), Material = Enum.Material.Concrete, Reflectance = 0.05 })
	for _, x in { -40, -20, 20, 40 } do
		deco(yard, { Name = "BayLine", Size = Vector3.new(0.5, 0.1, Y * 2 - 20), CFrame = CFrame.new(x, 0.12, 0), Color = rgb(200, 180, 90), Material = Enum.Material.SmoothPlastic })
	end
	for _, position in { Vector3.new(-54, 0, -54), Vector3.new(54, 0, -54), Vector3.new(-54, 0, 54), Vector3.new(54, 0, 54) } do
		Kit.floodMast(yard, position, Vector3.zero, 32, COLORS.Sodium, 3)
	end
	do -- Rail-mounted gantry over the yard, a container hanging from it.
		local paint = rgb(196, 120, 40)
		for _, side in { -1, 1 } do
			for _, dz in { -7, 7 } do
				part(yard, { Name = "YardGantryLeg", Size = Vector3.new(2.2, 30, 2.2), CFrame = CFrame.new(side * 55, 15, -30 + dz), Color = paint, Material = Enum.Material.Metal })
			end
			deco(yard, { Name = "GantryRail", Size = Vector3.new(1.2, 0.3, Y * 2 - 12), CFrame = CFrame.new(side * 55, 0.15, 0), Color = rgb(90, 92, 96), Material = Enum.Material.Metal })
		end
		for _, dz in { -7, 7 } do
			deco(yard, { Name = "YardGantryBeam", Size = Vector3.new(116, 2.6, 2), CFrame = CFrame.new(0, 31.3, -30 + dz), Color = paint, Material = Enum.Material.Metal })
		end
		deco(yard, { Name = "YardGantryTrolley", Size = Vector3.new(9, 3, 18), CFrame = CFrame.new(-18, 34, -30), Color = rgb(200, 200, 196), Material = Enum.Material.Metal })
		local lamp = deco(yard, { Name = "GantryLamp", Size = Vector3.new(2.4, 2.4, 0.6), CFrame = CFrame.lookAt(Vector3.new(-18, 32, -30), Vector3.new(-18, 0, -20)), Color = rgb(255, 236, 200), Material = Enum.Material.Neon })
		Kit.spot(lamp, rgb(255, 226, 180), 50, 1.8, 70)
		Kit.beam(yard, Vector3.new(-18, 32.5, -30), Vector3.new(-18, 22, -30), 0.25, rgb(50, 50, 50))
		deco(yard, { Name = "HangingContainer", Size = Vector3.new(30, CH, CW), CFrame = CFrame.new(-18, 16.6, -30), Color = CONTAINER_COLORS[2], Material = Enum.Material.Metal })
	end
	-- Cover: barriers inside the openings, a few low container stacks and crates.
	for _, cf in {
		CFrame.new(-22, 0, -40) * CFrame.Angles(0, math.rad(-8), 0),
		CFrame.new(22, 0, -40) * CFrame.Angles(0, math.rad(8), 0),
		CFrame.new(40, 0, -24) * CFrame.Angles(0, math.rad(82), 0),
		CFrame.new(40, 0, 24) * CFrame.Angles(0, math.rad(98), 0),
		CFrame.new(-40, 0, 54) * CFrame.Angles(0, math.rad(90), 0),
		CFrame.new(-36, 0, 0) * CFrame.Angles(0, math.rad(60), 0),
	} do
		Kit.barricade(yard, cf)
	end
	stack(yard, Vector3.new(-36, 0, -24), false, 20, 1, rng)
	stack(yard, Vector3.new(36, 0, 32), true, 20, 1, rng)
	stack(yard, Vector3.new(-26, 0, 57), true, 20, 2, rng)
	for _, position in { Vector3.new(30, 0, -40), Vector3.new(-48, 0, -48), Vector3.new(50, 0, 48), Vector3.new(-22, 0, 40) } do
		Kit.crates(yard, position, rng)
	end
	-- Control booth by the spawn.
	part(yard, { Name = "Booth", Size = Vector3.new(12, 9, 8), CFrame = CFrame.new(32, 4.5, 50), Color = rgb(200, 200, 196), Material = Enum.Material.Metal })
	deco(yard, { Name = "BoothWindows", Size = Vector3.new(12.2, 2.4, 8.2), CFrame = CFrame.new(32, 6, 50), Color = rgb(160, 220, 240), Material = Enum.Material.Neon, Transparency = 0.3 })
	local boothLamp = deco(yard, { Name = "BoothLamp", Size = Vector3.new(2, 0.4, 1), CFrame = CFrame.new(32, 9.3, 45.6), Color = COLORS.Teal, Material = Enum.Material.Neon })
	Kit.light(boothLamp, COLORS.Teal, 18, 1)

	-- The core, defence pads (two inside each opening, two by the core) and the spawn.
	local corePosition = Vector3.zero
	local coreHitbox = Kit.corePlatform(yard, corePosition)
	local pads = Kit.pads(root, {
		{ Vector3.new(-18, 0, -48), Vector3.new(0, 0, -1) },
		{ Vector3.new(18, 0, -48), Vector3.new(0, 0, -1) },
		{ Vector3.new(48, 0, -16), Vector3.new(1, 0, 0) },
		{ Vector3.new(48, 0, 16), Vector3.new(1, 0, 0) },
		{ Vector3.new(-52, 0, 8), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-50, 0, 50), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-16, 0, 20), Vector3.new(-1, 0, 1).Unit },
		{ Vector3.new(16, 0, -18), Vector3.new(1, 0, -1).Unit },
	}, COLORS.Orange)
	local playerSpawn = Kit.playerSpawn(yard, Vector3.new(0, 0, 44), Vector3.new(0, 0, -1))

	-- North: the long road between warehouses (west) and container stacks (east).
	for i = 0, 3 do
		local z0 = -72 - i * 84
		warehouse(port, Vector3.new(-68, 0, z0 - 42), Vector3.new(80, 30, 84), 1)
	end
	for column, x in { 35, 45.4 } do
		for i = 0, 7 do
			local z = -93.5 - i * 44
			local tiers = if column == 1 then (if i % 3 == 1 then 1 else rng:NextInteger(1, 3)) else rng:NextInteger(2, 4)
			stack(port, Vector3.new(x, 0, z), false, 43, tiers, rng)
		end
	end
	part(port, { Name = "StackBlock", Size = Vector3.new(22, 28, 338), CFrame = CFrame.new(61, 14, -241), Color = rgb(70, 64, 60), Material = Enum.Material.Metal })
	-- Fence across the far end of the road, broken where the horde comes through.
	for _, side in { -1, 1 } do
		part(port, { Name = "Fence", Size = Vector3.new(16, 10, 0.6), CFrame = CFrame.new(side * 22, 5, -356), Color = rgb(90, 96, 100), Material = Enum.Material.DiamondPlate, Transparency = 0.2 })
		part(port, { Name = "FencePost", Size = Vector3.new(1.4, 12, 1.4), CFrame = CFrame.new(side * 13.5, 6, -356), Color = COLORS.WallDark, Material = Enum.Material.Metal })
		deco(port, {
			Name = "FallenGate",
			Size = Vector3.new(11, 0.4, 9),
			CFrame = CFrame.new(side * 7, 0.3, -350) * CFrame.Angles(0, math.rad(side * 20), math.rad(side * 6)),
			Color = rgb(90, 96, 100),
			Material = Enum.Material.DiamondPlate,
		})
	end
	roadGantry(port, -170, 24)
	roadGantry(port, -280, 24)
	for z = -100, -330, -20 do
		deco(port, { Name = "RoadDash", Size = Vector3.new(0.6, 0.1, 9), CFrame = CFrame.new(0, 0.06, z), Color = rgb(220, 210, 160), Material = Enum.Material.SmoothPlastic })
	end
	for _, x in { -25.5, 25.5 } do
		deco(port, { Name = "RoadEdge", Size = Vector3.new(0.5, 0.1, 270), CFrame = CFrame.new(x, 0.06, -215), Color = rgb(220, 220, 220), Material = Enum.Material.SmoothPlastic })
	end
	for i, z in { -110, -150, -200, -240, -300, -330 } do
		Kit.lightPost(port, Vector3.new(if i % 2 == 0 then -24 else 24, 0, z), COLORS.Sodium)
	end

	-- East: the container maze, with a work lamp slung across each blind corner.
	buildMaze(port, lanes[2].Points, rng)
	do
		local points = lanes[2].Points
		for i = 2, 7 do
			local corner, previous = points[i], points[i - 1]
			local dir = Vector3.new(corner.X - previous.X, 0, corner.Z - previous.Z).Unit
			local across = Vector3.new(-dir.Z, 0, dir.X)
			local top = Vector3.new(corner.X, 2 * CH + 0.5, corner.Z)
			Kit.beam(port, top - across * 13, top + across * 13, 0.5, rgb(60, 60, 64))
			local lamp = deco(port, {
				Name = "CornerLamp",
				Size = Vector3.new(2, 0.5, 1),
				CFrame = CFrame.lookAt(top - Vector3.new(0, 0.6, 0), top - Vector3.new(0, 0.6, 0) + dir),
				Color = COLORS.Sodium,
				Material = Enum.Material.Neon,
			})
			Kit.light(lamp, COLORS.Sodium, 34, 1.4)
		end
	end

	-- West: the waterfront. Container rows on the landward side, cranes over the lane, the ship moored
	-- alongside, and walls around the corner where the lane turns into the yard.
	containerRow(port, Vector3.new(-400, 0, 43.2), Vector3.new(-154, 0, 43.2), 2, 4, rng)
	containerRow(port, Vector3.new(-400, 0, 53.4), Vector3.new(-154, 0, 53.4), 1, 3, rng)
	containerRow(port, Vector3.new(-158.8, 0, 0), Vector3.new(-158.8, 0, 38.4), 2, 3, rng)
	containerRow(port, Vector3.new(-154, 0, 0), Vector3.new(-72, 0, 0), 2, 3, rng)
	quayCrane(port, -215)
	quayCrane(port, -305)
	ship(port, rng)
	for x = -390, -20, 26 do
		bollard(port, Vector3.new(x, 0, QUAY_Z - 3))
	end
	for i, x in { -380, -270, -170, -110 } do
		Kit.lightPost(port, Vector3.new(x, 0, 62 + (i % 2) * 2), COLORS.Sodium)
	end
	part(port, { Name = "StackBlock", Size = Vector3.new(240, 24, 30), CFrame = CFrame.new(-284, 12, 20), Color = rgb(64, 70, 78), Material = Enum.Material.Metal })

	-- The pier and the landing zone at its end.
	local landingZone = Vector3.new(0, 0, 184)
	part(port, { Name = "PierDeck", Size = Vector3.new(28, 2, 60), CFrame = CFrame.new(0, -1, QUAY_Z + 29), Color = rgb(70, 72, 76), Material = Enum.Material.Concrete })
	part(port, { Name = "PierHead", Size = Vector3.new(68, 2, 66), CFrame = CFrame.new(0, -1, 183), Color = rgb(70, 72, 76), Material = Enum.Material.Concrete })
	for z = QUAY_Z + 6, 210, 14 do
		local half = if z < 150 then 13 else 33
		for _, side in { -1, 1 } do
			Kit.cylinder(port, Vector3.new(side * half, -6, z), 1.8, 10, { Name = "Piling", Color = rgb(60, 58, 54), Material = Enum.Material.Wood, CanCollide = false, CanQuery = false })
		end
	end
	for _, spec in {
		{ Vector3.new(-14, 0, QUAY_Z), Vector3.new(-14, 0, 150) },
		{ Vector3.new(14, 0, QUAY_Z), Vector3.new(14, 0, 150) },
		{ Vector3.new(-14, 0, 150), Vector3.new(-34, 0, 150) },
		{ Vector3.new(14, 0, 150), Vector3.new(34, 0, 150) },
		{ Vector3.new(-34, 0, 150), Vector3.new(-34, 0, 216) },
		{ Vector3.new(34, 0, 150), Vector3.new(34, 0, 216) },
		{ Vector3.new(-34, 0, 216), Vector3.new(34, 0, 216) },
	} do
		Kit.barrier(port, spec[1], spec[2])
		deco(port, {
			Name = "PierEdge",
			Size = Vector3.new(0.8, 0.6, (spec[2] - spec[1]).Magnitude),
			CFrame = CFrame.lookAt((spec[1] + spec[2]) / 2 + Vector3.new(0, 0.3, 0), spec[2] + Vector3.new(0, 0.3, 0)),
			Color = COLORS.Hazard,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	Kit.trail(port, Vector3.new(0, 0, Y + 5), Vector3.new(0, 0, 150), 10, rgb(56, 60, 66), Enum.Material.DiamondPlate)
	Kit.helipad(port, landingZone)
	for _, corner in { Vector3.new(-31, 0, 153), Vector3.new(31, 0, 153), Vector3.new(-31, 0, 213), Vector3.new(31, 0, 213) } do
		Kit.lightPost(port, corner, COLORS.Teal)
	end

	-- Where the horde comes in.
	Kit.breachPoint(port, lanes[1].Points[1], Vector3.new(0, 0, 1), { Arch = false })
	Kit.breachPoint(port, lanes[2].Points[1], Vector3.new(-1, 0, 0), { Arch = false })
	Kit.breachPoint(port, lanes[3].Points[1], Vector3.new(1, 0, 0), { Arch = false })

	-- Rain and puddles.
	Kit.weather(root, "Rain", Vector3.new(0, 0, -40), 230, 70)
	for _ = 1, 34 do
		local position = Vector3.new(rng:NextNumber(-56, 56), 0, rng:NextNumber(-56, 56))
		if rng:NextNumber() < 0.45 then
			position = Vector3.new(rng:NextNumber(-18, 18), 0, rng:NextNumber(-330, -90))
		end
		if position.Magnitude > 16 then
			puddle(groundFolder, position, rng)
		end
	end

	return {
		Lighting = Dockyard.Lighting,
		Folder = root,
		CorePosition = corePosition,
		CoreHitbox = coreHitbox,
		CoreAnchor = CFrame.new(corePosition + Vector3.new(0, 1.2, 0)),
		Pads = pads,
		Lanes = lanes,
		PlayerSpawn = playerSpawn,
		LandingZone = landingZone,
		SouthGate = southGate,
		ChopperRestPosition = landingZone + Vector3.new(0, 0.3, 0),
		openSouthGate = openSouthGate,
		closeSouthGate = closeSouthGate,
		BotPosts = { Vector3.new(0, 0, -50), Vector3.new(50, 0, 0), Vector3.new(-50, 0, 30) },
		ResupplyPositions = { Vector3.new(-14, 0, 34), Vector3.new(14, 0, 34) },
		ExtractionRoute = { Vector3.new(0, 0, 52), Vector3.new(0, 0, 82), Vector3.new(0, 0, 148), landingZone },
	}
end

return Dockyard
