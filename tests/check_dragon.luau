-- Real-server check of the dragon Cindermaw (Enemies.Dragon, BossService + DragonBoss, DragonRig):
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id 72664042853100 --timeout 300 tests/check_dragon.luau
--
-- Open Cloud Luau servers run no physics and have no players, but the dragon is kinematic (the server
-- sets its root every frame), so its flight is checked for real. Like check_infected this builds its own
-- arena, stands dummies in it and stubs ctx.Health and ctx.Squad, then: GreenSilence starts the dragon
-- (names, health, parts, hit zones, rig), it flies in and circles the wardfire, each attack (breath
-- sweep from a hover, fireballs, dive with the crush and the shockwave, bite and its parry, tail sweep,
-- ground flame, roar, take-off) hits who it should and misses who it shouldn't, hits on its parts count
-- with the right zones (head the weak point, wings less), the four egg-sac phases (it climbs out of
-- reach, the egg sacs, then it falls and reels), its death and stop. Returns a report with `passed`.
local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local t0 = os.clock()
local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared:WaitForChild("Config"):WaitForChild("Enemies")) :: any
local Weapons = require(Shared.Config:WaitForChild("Weapons")) :: any
local Damage = require(Shared:WaitForChild("Combat"):WaitForChild("Damage")) :: any
local InfectedService = require(Systems:WaitForChild("InfectedService")) :: any
local BossService = require(Systems:WaitForChild("BossService")) :: any
local DragonRig = require(StarterPlayer:WaitForChild("StarterPlayerScripts"):WaitForChild("Client"):WaitForChild("Controllers"):WaitForChild("DragonRig")) :: any
local I = InfectedService.Internal

local report: { [string]: any } = {}
local failures: { string } = {}

local function check(ok: any, message: string): boolean
	if not ok then
		table.insert(failures, message)
		return false
	end
	return true
end

local function near(a: number?, b: number, tolerance: number?): boolean
	return typeof(a) == "number" and math.abs(a - b) <= (tolerance or 0.01)
end

local function waitFor(predicate: () -> boolean, timeout: number): boolean
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		if predicate() then
			return true
		end
		task.wait(0.05)
	end
	return predicate()
end

local function step(name: string, fn: () -> ())
	local started = os.clock()
	local ok, err = pcall(fn)
	if not ok then
		check(false, name .. " errored: " .. tostring(err))
	end
	report["time_" .. name] = string.format("%.1f s", os.clock() - started)
end

local function fmt(v: Vector3?): string
	if not v then
		return "nil"
	end
	return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

---------------------------------------------------------------------------------------------------
-- Arena, dummies and the stub core

local arena = Instance.new("Folder")
arena.Name = "DragonTestArena"
arena.Parent = workspace

local function block(name: string, size: Vector3, position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Material = Enum.Material.Concrete
	part.Parent = arena
	return part
end

block("Baseplate", Vector3.new(1200, 4, 1200), Vector3.new(0, -2, 0))
-- A ridge across one side of the circle (x 38-58, 30 high): the flight path must rise over it.
block("Ridge", Vector3.new(20, 30, 50), Vector3.new(48, 15, 0))

local healthLog: { { Target: Model, Amount: number, Info: any } } = {}
local resultFor: { [Model]: string } = {}
local rooted: { [Model]: number? } = {}
local gas: { [Model]: number } = {}
local targetsList: { Model } = {}

local ctx = {
	Health = {
		damage = function(character: Model, amount: number, info: any): string
			table.insert(healthLog, { Target = character, Amount = amount, Info = info })
			return resultFor[character] or "Hit"
		end,
		isDowned = function(_character: Model): boolean
			return false
		end,
		setRooted = function(character: Model, untilTime: number?)
			rooted[character] = untilTime
		end,
		addGas = function(character: Model, amount: number)
			gas[character] = (gas[character] or 0) + amount
		end,
	},
	Squad = {
		targets = function(): { Model }
			return targetsList
		end,
		isDowned = function(_model: Model): boolean
			return false
		end,
	},
	Map = { RoamSpawns = {} :: { Vector3 }, Bounds = { Min = Vector3.new(-600, -20, -600), Max = Vector3.new(600, 300, 600) } },
}

local function hitsOn(target: Model, kind: string?): { any }
	local found = {}
	for _, entry in healthLog do
		if entry.Target == target and (kind == nil or entry.Info.Kind == kind) then
			table.insert(found, entry)
		end
	end
	return found
end

InfectedService.init(ctx)
InfectedService.Paused = true
BossService.Paused = true

local dummies = Instance.new("Folder")
dummies.Name = "DragonTestDummies"
dummies.Parent = workspace
local dummyCount = 0

local function dummy(feet: Vector3): Model
	dummyCount += 1
	local model = Instance.new("Model")
	model.Name = "Dummy" .. dummyCount
	local function piece(name: string, size: Vector3, offset: Vector3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Anchored = true
		part.CanCollide = false
		part.CFrame = CFrame.new(feet + offset)
		part.CollisionGroup = "Characters"
		part.Parent = model
		return part
	end
	local root = piece("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0))
	root.Transparency = 1
	piece("UpperTorso", Vector3.new(2, 1.6, 1), Vector3.new(0, 3.2, 0))
	piece("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0))
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = 2
	humanoid.Parent = model
	model.PrimaryPart = root
	model.Parent = dummies
	return model
end

local function moveDummy(model: Model, feet: Vector3)
	model:PivotTo(CFrame.new(feet + Vector3.new(0, 3, 0)))
end

local function setTargets(list: { Model })
	targetsList = list
	task.wait(0.15)
end

local function rootOf(model: Model): BasePart
	return model:FindFirstChild("HumanoidRootPart") :: BasePart
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local killedEvents: { any } = {}
InfectedService.Killed.Event:Connect(function(model, kind, killer)
	table.insert(killedEvents, { Model = model, Kind = kind, Killer = killer })
end)

local wave = I.wave()
wave.Act = 6
wave.HealthScale = 1
wave.DamageScale = 1
wave.Threats = {}

local A = { Name = "PlayerA" }
local center = Vector3.new(0, 0, 0)
local site = {
	Id = "Mine",
	Name = "Mine Mouth",
	Act = 6,
	Beacon = CFrame.new(center),
	Radius = 50,
	Spawns = {} :: { Vector3 },
	Pustules = {} :: { Vector3 },
}
for i = 1, 6 do
	local a = i / 6 * math.pi * 2
	table.insert(site.Pustules, center + Vector3.new(math.cos(a) * 24, 0, math.sin(a) * 24))
end

local p1 = dummy(center + Vector3.new(0, 0, 10))
local p2 = dummy(center + Vector3.new(12, 0, -8))
local p3 = dummy(center + Vector3.new(-200, 0, -200)) -- parked far away until needed

local dragon: Model? = nil
local D: any = nil
local defeated = false
local shroudUps, shroudDowns = 0, 0

local function groundY(): number
	return center.Y
end

local function lookOf(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function altitude(): number
	return rootOf(dragon :: Model).Position.Y - groundY()
end

---------------------------------------------------------------------------------------------------

step("config", function()
	check(Enemies.BossByCampaign.GreenSilence == "Dragon", "GreenSilence's boss should be the Dragon, not " .. tostring(Enemies.BossByCampaign.GreenSilence))
	check(table.find(Enemies.BossOrder, "Dragon") ~= nil and table.find(Enemies.BossOrder, "Bloom") == nil, "BossOrder should list the Dragon instead of the Bloom")
	check(Enemies.Dragon and Enemies.Dragon.Boss and Enemies.Dragon.Dragon, "Enemies.Dragon should be a boss built by DragonBoss")
	check(Enemies.titleName("Dragon") == "Cindermaw", "the dragon's name should be Cindermaw")
	local names = {}
	for _, kind in Enemies.Order do
		local cfg = Enemies[kind]
		check(typeof(cfg.DisplayName) == "string" and cfg.DisplayName ~= kind, kind .. " has no DisplayName of its own")
		names[kind] = Enemies.displayName(kind)
	end
	for _, kind in Enemies.BossOrder do
		names[kind] = Enemies.titleName(kind)
	end
	check(names.Shambler == "Husk" and names.Runner == "Ghoul" and names.Brute == "Troll" and names.Stalker == "the Pale Knight", "display names: " .. tostring(names.Shambler) .. ", " .. tostring(names.Stalker))
	check(names.Matriarch == "The Drowned Queen" and names.Warden == "The Frost Giant", "boss names: " .. tostring(names.Matriarch) .. ", " .. tostring(names.Warden))
	report.names = names
end)

step("spawn", function()
	setTargets({ p1, p2 })
	dragon = BossService.start("GreenSilence", site, {
		OnDefeated = function()
			defeated = true
		end,
		OnShroud = function()
			shroudUps += 1
		end,
		OnShroudBroken = function()
			shroudDowns += 1
		end,
	})
	check(dragon ~= nil, "BossService.start returned no dragon")
	if not dragon then
		return
	end
	D = BossService.Internal.dragon()
	check(D ~= nil, "BossService.Internal.dragon() is nil")
	check(dragon.Parent == workspace:FindFirstChild("Infected") and dragon:GetAttribute("Boss") == true and dragon:GetAttribute("Kind") == "Dragon", "the dragon is not a Boss = true Dragon in workspace.Infected")
	check(dragon:GetAttribute("BossName") == "Cindermaw" and dragon:GetAttribute("Dragon") == true, "BossName should be Cindermaw (got " .. tostring(dragon:GetAttribute("BossName")) .. ")")
	local humanoid = dragon:FindFirstChildOfClass("Humanoid") :: Humanoid
	check(humanoid and near(humanoid.MaxHealth, 12000 * 1.7, 1), "a 2-person squad's dragon should have 20,400 health, not " .. tostring(humanoid and humanoid.MaxHealth))
	check(BossService.current() == dragon, "BossService.current is not the dragon")
	-- The rig: one part per segment with the right zone, joined by a Motor6D, an anchored root shots pass.
	local root = rootOf(dragon)
	check(root.Anchored and not root.CanQuery, "the dragon's root must be anchored and not hittable")
	local motors, missing, badZone = 0, {}, {}
	for _, inst in dragon:GetDescendants() do
		if inst:IsA("Motor6D") then
			motors += 1
		end
	end
	for _, seg in DragonRig.Segments do
		local part = dragon:FindFirstChild(seg.Name, true)
		if not (part and part:IsA("BasePart")) then
			table.insert(missing, seg.Name)
		else
			if part:GetAttribute("Zone") ~= seg.Zone or not part.CanQuery or part.Anchored then
				table.insert(badZone, seg.Name)
			end
			check(InfectedService.isInfected(part) == dragon, "isInfected(" .. seg.Name .. ") does not resolve to the dragon")
		end
	end
	check(#missing == 0, "segments missing: " .. table.concat(missing, ", "))
	check(#badZone == 0, "segments with the wrong zone or not hittable: " .. table.concat(badZone, ", "))
	check(motors == #DragonRig.Segments, string.format("%d motors for %d segments", motors, #DragonRig.Segments))
	local zones = {}
	for _, name in { "Head", "Jaw", "Torso", "Neck2", "Hips", "WingL1", "WingR3", "Tail4", "LegL2" } do
		zones[name] = Damage.zoneOfPart(dragon:FindFirstChild(name, true))
	end
	check(zones.Head == "Head" and zones.Jaw == "Head" and zones.Torso == "Torso" and zones.Neck2 == "Torso" and zones.Hips == "Torso", "head, jaw, body and neck zones are wrong")
	check(zones.WingL1 == "Limb" and zones.WingR3 == "Limb" and zones.Tail4 == "Limb" and zones.LegL2 == "Limb", "wing, tail and leg zones should be Limb")
	local pieces, glows, lit, wings = 0, 0, 0, 0
	for _, inst in dragon:GetDescendants() do
		if inst:IsA("BasePart") and inst ~= root then
			pieces += 1
			check(inst.Material ~= Enum.Material.SmoothPlastic, "a dragon part is SmoothPlastic: " .. inst.Name)
			if string.find(inst.Name, "Glow", 1, true) then
				glows += 1
				if inst.Material == Enum.Material.Neon then
					lit += 1
				end
			end
			if inst:GetAttribute("Wing") then
				wings += 1
			end
		end
	end
	check(glows >= 3 and lit == glows, string.format("glow parts should glow (%d of %d)", lit, glows))
	check(wings >= 6, "too few wing parts: " .. wings)
	-- It arrives from beyond the circle, in the air.
	local position = root.Position
	check(flat(position - center).Magnitude > site.Radius * 1.5 and position.Y - center.Y > 30, "the dragon should arrive from beyond the circle, high: " .. fmt(position))
	report.spawn = { Source = D.Source, Parts = pieces, Motors = motors, Glows = glows, WingParts = wings, Start = fmt(position), Zones = zones, Health = humanoid and humanoid.MaxHealth }
end)

step("flight", function()
	if not dragon then
		return
	end
	-- With nobody to fight it only flies: in over the circle, then round the wardfire.
	setTargets({})
	BossService.Paused = false
	local root = rootOf(dragon)
	local start = root.Position
	check(waitFor(function()
		return D.Mode == "Air"
	end, 8), "the dragon never started circling (mode " .. tostring(D.Mode) .. ")")
	task.wait(1.5)
	local samples = {}
	local lowest, highest = math.huge, -math.huge
	for i = 1, 30 do
		local p = root.Position
		table.insert(samples, p)
		lowest = math.min(lowest, p.Y - center.Y)
		highest = math.max(highest, p.Y - center.Y)
		task.wait(0.2)
	end
	local first, last = samples[1], samples[#samples]
	local a0 = math.atan2(first.Z - center.Z, first.X - center.X)
	local a1 = math.atan2(last.Z - center.Z, last.X - center.X)
	local swept = math.abs((a1 - a0 + math.pi) % (2 * math.pi) - math.pi)
	local radii = {}
	for _, p in samples do
		table.insert(radii, flat(p - center).Magnitude)
	end
	table.sort(radii)
	local median = radii[math.floor(#radii / 2)]
	check((start - root.Position).Magnitude > 20, "the dragon did not move: it should fly")
	check(swept > 0.5, string.format("it went only %.2f rad round the wardfire in 6 s", swept))
	check(median > site.Radius * 0.6 and median < site.Radius * 1.4, string.format("orbit radius %.1f is not round the circle (radius %d)", median, site.Radius))
	check(lowest > 18, string.format("it flew as low as %.1f studs", lowest))
	-- Over the ridge (30 high, x 38-58, z -25..25) it must stay well clear of the top.
	local overRidge, clearOfRidge = 0, true
	for _, p in samples do
		if p.X > 38 and p.X < 58 and math.abs(p.Z) < 25 then
			overRidge += 1
			if p.Y - center.Y < 30 + 8 then
				clearOfRidge = false
			end
		end
	end
	check(clearOfRidge, "it flew too low over the ridge")
	report.flight = string.format("swept %.2f rad in 6 s, radius %.1f, altitude %.1f-%.1f, %d samples over the ridge (clear: %s), flying attribute %s, pose %s", swept, median, lowest, highest, overRidge, tostring(clearOfRidge), tostring(dragon:GetAttribute("Flying")), tostring(dragon:GetAttribute("Pose")))
	check(dragon:GetAttribute("Flying") == true and dragon:GetAttribute("Pose") == "Fly", "while circling it should be Flying with Pose Fly")
	BossService.Paused = true
	setTargets({ p1, p2 })
end)

local attacks: { [string]: string } = {}

-- Clears burning ground, dive marks and fireballs still in flight, so each attack's hits are its own.
local function quiet()
	local zones = I.zones()
	for i = #zones, 1, -1 do
		I.removeZone(zones[i])
	end
	local projectiles = I.projectiles()
	for i = #projectiles, 1, -1 do
		local projectile = projectiles[i]
		projectile.OnImpact = nil
		projectile.Done = true
		if projectile.Part then
			projectile.Part:Destroy()
		end
		table.remove(projectiles, i)
	end
end

step("breath", function()
	if not dragon then
		return
	end
	local root = rootOf(dragon)
	-- p1 across the circle from it (the sweep centres on p1); p2 behind it, out beyond the edge.
	local out = (flat(root.Position - center)).Unit
	moveDummy(p1, center - out * 14)
	moveDummy(p2, center + out * 78)
	task.wait(0.15)
	quiet()
	local before1, before2 = #hitsOn(p1, "Boss"), #hitsOn(p2, "Boss")
	local a = Enemies.Dragon.Attacks.Breath
	BossService.Internal.perform("Breath", p1)
	check(dragon:GetAttribute("Pose") == "Hover", "the breath should start with a hover")
	check(waitFor(function()
		return dragon:GetAttribute("Telegraph") == "Cone"
	end, a.Approach + 0.5), "the breath never wound up (no Cone telegraph)")
	check(typeof(dragon:GetAttribute("BreathFrom")) == "Vector3", "the breath has no sweep")
	local hoverHeight = altitude()
	local standoff = flat(rootOf(p1).Position - root.Position).Magnitude
	task.wait(a.Windup * 0.8)
	local settled = altitude()
	task.wait(a.Windup * 0.2 + a.Sweep + 0.3)
	local burns = 0
	for _, zone in I.zones() do
		if zone.Kind == "Acid" and zone.Flavour == "Fire" then
			burns += 1
		end
	end
	local front, behind = #hitsOn(p1, "Boss") - before1, #hitsOn(p2, "Boss") - before2
	attacks.Breath = string.format("hover %.1f then %.1f studs up, %.1f from its victim, %d hits in the sweep, %d behind, %d burning patches", hoverHeight, settled, standoff, front, behind, burns)
	check(settled > 10 and settled < 30, string.format("it should hover low to breathe (was %.1f up)", settled))
	check(front >= 1 and behind == 0, "the breath should hit across the arc only: " .. attacks.Breath)
	check(burns >= 3, "the breath should leave burning ground: " .. burns)
end)

step("fireballs", function()
	if not dragon then
		return
	end
	quiet()
	moveDummy(p1, center + Vector3.new(6, 0, 6))
	moveDummy(p2, center + Vector3.new(-10, 0, 4))
	task.wait(0.15)
	local before = #hitsOn(p1, "Boss") + #hitsOn(p2, "Boss")
	BossService.Internal.perform("Fireballs", p1)
	check(dragon:GetAttribute("Telegraph") == "Homing", "the fireballs have no telegraph")
	local flying = waitFor(function()
		for _, child in (workspace:FindFirstChild("InfectedZones") :: Folder):GetChildren() do
			if child:GetAttribute("Orb") and child:GetAttribute("Flavour") == "Fire" then
				return true
			end
		end
		return false
	end, 2)
	check(flying, "no fireball flew")
	check(waitFor(function()
		return #hitsOn(p1, "Boss") + #hitsOn(p2, "Boss") > before
	end, 8), "no fireball reached a dummy")
	task.wait(2.5)
	attacks.Fireballs = string.format("%d hits", D.FireballHits or 0)
end)

step("dive", function()
	if not dragon then
		return
	end
	local f = BossService.Internal.fight()
	quiet()
	moveDummy(p1, center + Vector3.new(8, 0, -6))
	task.wait(0.15)
	local a = Enemies.Dragon.Attacks.Dive
	BossService.Internal.perform("Dive", p1)
	local landing = D.Landing :: Vector3
	check(typeof(landing) == "Vector3", "the dive picked no landing spot")
	if typeof(landing) ~= "Vector3" then
		return
	end
	local marked = false
	for _, zone in I.zones() do
		if zone.Kind == "Geyser" and zone.Flavour == "Dive" and flat(zone.Position - landing).Magnitude < 0.5 then
			marked = true
		end
	end
	check(marked, "the landing spot is not marked on the ground")
	check(flat(landing - (center + Vector3.new(8, 0, -6))).Magnitude < 12, "it should dive near its target: " .. fmt(landing))
	-- p1 under it (the crush), p2 out on the ground (the shockwave), p3 jumping (it passes under).
	local inward = flat(center - landing)
	local dir = if inward.Magnitude > 1 then inward.Unit else Vector3.new(1, 0, 0)
	moveDummy(p1, landing + Vector3.new(2, 0, 0))
	moveDummy(p2, landing + dir * 20)
	moveDummy(p3, landing - dir * 24 + Vector3.new(0, 4, 0))
	setTargets({ p1, p2, p3 })
	local stompHits, stompDodges = f.StompHits or 0, f.StompDodges or 0
	local crushBefore = #hitsOn(p1, "Boss")
	local crushCount = D.CrushHits or 0
	check(waitFor(function()
		return D.Mode == "Ground"
	end, a.Windup + a.Time + 1), "the dragon did not land (mode " .. tostring(D.Mode) .. ")")
	local root = rootOf(dragon)
	local standHeight = root.Position.Y - landing.Y
	check(flat(root.Position - landing).Magnitude < 3 and near(standHeight, DragonRig.StandHeight, 1.5), string.format("it should stand on the landing spot: %s, %.1f up", fmt(root.Position), standHeight))
	check(#hitsOn(p1, "Boss") > crushBefore and (D.CrushHits or 0) == crushCount + 1, "the landing should crush the dummy under it (and only it)")
	task.wait(0.9)
	check((f.StompHits or 0) > stompHits and (f.StompDodges or 0) > stompDodges, string.format("the shockwave should hit the grounded dummy and miss the jumping one (hits %d, dodges %d)", (f.StompHits or 0) - stompHits, (f.StompDodges or 0) - stompDodges))
	check(dragon:GetAttribute("Flying") == false, "a landed dragon should not be Flying")
	attacks.Dive = string.format("landed at %s, %.1f studs up, crush %d, shockwave hit %d dodged %d", fmt(landing), standHeight, (D.CrushHits or 0) - crushCount, (f.StompHits or 0) - stompHits, (f.StompDodges or 0) - stompDodges)
	moveDummy(p3, center + Vector3.new(-200, 0, -200))
	setTargets({ p1, p2 })
end)

-- Puts p1 `ahead` studs in front of the dragon (negative: behind) and p2 `ahead2`.
local function placeAround(ahead: number, ahead2: number): Vector3
	local root = rootOf(dragon :: Model)
	local look = lookOf(D.Yaw)
	local feet = Vector3.new(root.Position.X, center.Y, root.Position.Z)
	moveDummy(p1, feet + look * ahead)
	moveDummy(p2, feet + look * ahead2)
	task.wait(0.15)
	return look
end

step("ground attacks", function()
	if not dragon or D.Mode ~= "Ground" then
		check(false, "the ground attacks need the dragon on the ground")
		return
	end
	local f = BossService.Internal.fight()
	quiet()
	-- Bite: the one in front, not the one behind; a parried bite rocks it back.
	placeAround(11, -11)
	local before1, before2 = #hitsOn(p1, "Bite"), #hitsOn(p2, "Bite")
	BossService.Internal.perform("Bite", p1)
	check(dragon:GetAttribute("Telegraph") == "Lunge", "the bite has no Lunge telegraph")
	task.wait(Enemies.Dragon.Attacks.Bite.Windup + 0.3)
	attacks.Bite = string.format("front %d, behind %d", #hitsOn(p1, "Bite") - before1, #hitsOn(p2, "Bite") - before2)
	check(#hitsOn(p1, "Bite") > before1 and #hitsOn(p2, "Bite") == before2, "the bite should hit in front only: " .. attacks.Bite)
	task.wait(0.6)
	resultFor[p1] = "Parried"
	BossService.Internal.perform("Bite", p1)
	task.wait(Enemies.Dragon.Attacks.Bite.Windup + 0.15)
	check((D.Parried or 0) >= 1 and f.BusyUntil - I.now() > 0.6, "a parried bite should rock the dragon back")
	resultFor[p1] = nil
	task.wait(1.5)
	-- Tail: everyone close all round it (the one behind), not the one far off.
	quiet()
	placeAround(-13, 34)
	local tailBefore1, tailBefore2 = #hitsOn(p1, "Boss"), #hitsOn(p2, "Boss")
	local yaw0 = D.Yaw
	BossService.Internal.perform("Tail", p1)
	check(dragon:GetAttribute("Telegraph") == "Slam" and dragon:GetAttribute("TelegraphRadius") == Enemies.Dragon.Attacks.Tail.Radius, "the tail sweep has no ring telegraph")
	task.wait(Enemies.Dragon.Attacks.Tail.Windup + Enemies.Dragon.Attacks.Tail.Spin + 0.3)
	local tailHits = #hitsOn(p1, "Boss") - tailBefore1
	attacks.Tail = string.format("behind %d, far %d, turned %.0f deg", tailHits, #hitsOn(p2, "Boss") - tailBefore2, math.deg(D.Yaw - yaw0))
	check(tailHits >= 1 and #hitsOn(p2, "Boss") == tailBefore2, "the tail sweep should hit the near one only: " .. attacks.Tail)
	check(math.abs(math.deg(D.Yaw - yaw0) - 360) < 5, "the tail sweep should turn it all the way round once")
	task.wait(0.4)
	-- Flame: the one in front at range, not the one behind.
	quiet()
	placeAround(22, -14)
	local flameBefore1, flameBefore2 = #hitsOn(p1, "Boss"), #hitsOn(p2, "Boss")
	BossService.Internal.perform("Flame", p1)
	check(dragon:GetAttribute("Telegraph") == "Cone", "the ground flame has no Cone telegraph")
	task.wait(Enemies.Dragon.Attacks.Flame.Windup + Enemies.Dragon.Attacks.Flame.Sweep + 0.3)
	attacks.Flame = string.format("front %d, behind %d", #hitsOn(p1, "Boss") - flameBefore1, #hitsOn(p2, "Boss") - flameBefore2)
	check(#hitsOn(p1, "Boss") > flameBefore1 and #hitsOn(p2, "Boss") == flameBefore2, "the ground flame should hit in front only: " .. attacks.Flame)
	task.wait(0.3)
	-- Roar: shakes the near one, calls the Hollow.
	quiet()
	placeAround(15, 60)
	local roarBefore = #hitsOn(p1, "Scream")
	local listBefore = #InfectedService.list(true)
	BossService.Internal.perform("Roar", p1)
	check(dragon:GetAttribute("Telegraph") == "Scream", "the roar has no Scream telegraph")
	task.wait(Enemies.Dragon.Attacks.Roar.Windup + 0.4)
	local called = #InfectedService.list(true) - listBefore
	attacks.Roar = string.format("near %d, far %d, called %d", #hitsOn(p1, "Scream") - roarBefore, #hitsOn(p2, "Scream"), called)
	check(#hitsOn(p1, "Scream") > roarBefore and #hitsOn(p2, "Scream") == 0, "the roar should hit the near one only: " .. attacks.Roar)
	check(called >= Enemies.Dragon.Attacks.Roar.Calls, "the roar called " .. called .. " Hollow")
	task.wait(1)
	-- Take off again.
	BossService.Internal.perform("TakeOff", p1)
	check(waitFor(function()
		return D.Mode == "Air"
	end, Enemies.Dragon.Attacks.TakeOff.Time + 1), "it did not take off (mode " .. tostring(D.Mode) .. ")")
	check(altitude() > 18, string.format("after taking off it is only %.1f studs up", altitude()))
	attacks.TakeOff = string.format("%.1f studs up", altitude())
	report.attacks = attacks
end)

step("hits", function()
	if not dragon then
		return
	end
	local entry = I.entryOf(dragon)
	local function hitAt(partName: string, amount: number): number
		local part = dragon:FindFirstChild(partName, true) :: BasePart
		local before = entry.Health
		InfectedService.damage(dragon, amount, { Attacker = A, Zone = Damage.zoneOfPart(part), Kind = "Bullet", Position = part.Position })
		return before - entry.Health
	end
	local torso = hitAt("Torso", 100)
	local wing = hitAt("WingL3", 100)
	local head = hitAt("Head", 100)
	check(near(torso, 100) and near(head, 100), "body and head hits should take the full amount")
	check(near(wing, 100 * Enemies.Dragon.WingDamage), string.format("a wing hit should take %d%%, took %.1f", Enemies.Dragon.WingDamage * 100, wing))
	-- What a real gun does to each part (the weapon applies the zone multiplier).
	local gun = nil
	for _, weapon in Weapons do
		if typeof(weapon) == "table" and typeof(weapon.Damage) == "number" and weapon.Kind == "Gun" then
			gun = weapon
			break
		end
	end
	if gun then
		local headDamage = Damage.bullet(gun, Damage.zoneOfPart(dragon:FindFirstChild("Head", true)), 40, 0, {})
		local bodyDamage = Damage.bullet(gun, Damage.zoneOfPart(dragon:FindFirstChild("Torso", true)), 40, 0, {})
		local wingDamage = Damage.bullet(gun, Damage.zoneOfPart(dragon:FindFirstChild("WingR2", true)), 40, 0, {}) * Enemies.Dragon.WingDamage
		check(headDamage > bodyDamage and bodyDamage > wingDamage, "the head should take most, the wings least")
		report.hits = string.format("%s: head %.1f, body %.1f, wing %.1f (100-point hits: body %.0f, wing %.0f, head %.0f)", tostring(gun.Id or gun.Name), headDamage, bodyDamage, wingDamage, torso, wing, head)
	else
		report.hits = string.format("100-point hits: body %.0f, wing %.0f, head %.0f", torso, wing, head)
	end
	local root = rootOf(dragon)
	check(root.Size.Magnitude / 2 >= 9, "the root should be big enough for explosions to reach the body")
end)

step("egg sacs", function()
	if not dragon then
		return
	end
	local humanoid = dragon:FindFirstChildOfClass("Humanoid") :: Humanoid
	local phases = {}
	moveDummy(p1, center + Vector3.new(0, 0, 12))
	moveDummy(p2, center + Vector3.new(10, 0, -10))
	task.wait(0.15)
	for phase = 1, 4 do
		local max = humanoid.MaxHealth
		InfectedService.damage(dragon, max * 0.3, { Attacker = A, Kind = "Bullet" })
		task.wait(0.2)
		local threshold = max * (1 - 0.2 * phase)
		check(dragon:GetAttribute("Shroud") == true, "no shroud at " .. (100 - 20 * phase) .. " %")
		check(near(humanoid.Health, threshold, 1), string.format("the dragon should stop at %.0f, not %.0f", threshold, humanoid.Health))
		check(D.Mode == "Climbing" or D.Mode == "Climb", "it should climb out of reach (mode " .. tostring(D.Mode) .. ")")
		local sacs = {}
		for _, child in (workspace:FindFirstChild("Infected") :: Folder):GetChildren() do
			if child:GetAttribute("Pustule") and InfectedService.isInfected(child) then
				table.insert(sacs, child)
			end
		end
		check(#sacs == 3, "phase " .. phase .. " has " .. #sacs .. " egg sacs")
		for _, sac in sacs do
			local shell = sac:FindFirstChild("Sac")
			check(shell and InfectedService.isInfected(shell) == sac and sac:FindFirstChild("Glow"), "an egg sac has no hittable Sac or Glow")
		end
		local held = humanoid.Health
		InfectedService.damage(dragon, 1000, { Attacker = A })
		check(near(humanoid.Health, held), "the climbing dragon took damage")
		local high, guards = 0, 0
		if phase == 1 then
			-- Let it climb (and the egg sacs send out the brood).
			local listBefore = #InfectedService.list(true)
			BossService.Paused = false
			waitFor(function()
				return altitude() > 55 and D.Mode == "Climb"
			end, 8)
			BossService.Paused = true
			high = altitude()
			guards = #InfectedService.list(true) - listBefore
			check(high > 55, string.format("it should climb out of reach (only %.1f studs up)", high))
			check(guards >= 3, "the egg sacs sent out " .. guards .. " of the brood")
			check(D.Mode == "Climb", "it should circle high while the egg sacs live (mode " .. tostring(D.Mode) .. ")")
		end
		for _, sac in sacs do
			InfectedService.damage(sac, 1e6, { Attacker = A })
		end
		task.wait(0.2)
		check(dragon:GetAttribute("Shroud") == nil, "bursting the egg sacs did not end climb " .. phase)
		check(D.Mode == "Fall", "it should fall when its egg sacs burst (mode " .. tostring(D.Mode) .. ")")
		check(waitFor(function()
			return D.Mode == "Reel"
		end, Enemies.Dragon.Attacks.Crash.Time + 1), "it never crashed and reeled (mode " .. tostring(D.Mode) .. ")")
		local root = rootOf(dragon)
		local down = root.Position.Y - center.Y
		check(near(down, DragonRig.StandHeight, 2) and dragon:GetAttribute("Pose") == "Reel", string.format("it should lie reeling on the ground (%.1f up, pose %s)", down, tostring(dragon:GetAttribute("Pose"))))
		check(flat(root.Position - center).Magnitude < site.Radius, "it crashed outside the circle")
		table.insert(phases, string.format("%d%%: %d sacs%s", 100 - 20 * phase, #sacs, if phase == 1 then string.format(", climbed to %.0f, brood %d", high, guards) else ""))
	end
	check(shroudUps == 4 and shroudDowns == 4, string.format("OnShroud ran %d times, OnShroudBroken %d", shroudUps, shroudDowns))
	report.eggSacs = table.concat(phases, "; ")
end)

step("defeat", function()
	if not dragon then
		return
	end
	local killsBefore = #killedEvents
	local head = dragon:FindFirstChild("Head", true) :: BasePart
	InfectedService.damage(dragon, 1e9, { Attacker = A, Zone = "Head", Kind = "Bullet" })
	task.wait(0.3)
	check(defeated, "OnDefeated did not run")
	local kill = killedEvents[killsBefore + 1]
	check(kill and kill.Kind == "Dragon" and kill.Killer and kill.Killer.Name == "PlayerA", "Killed did not fire for the dragon")
	check(BossService.current() == nil, "the fight did not end")
	check(dragon:GetAttribute("Dead") == true and InfectedService.isInfected(head) == nil and not head.CanQuery, "the dead dragon is still hittable")
	check(waitFor(function()
		return dragon:GetAttribute("Pose") == "Dead"
	end, 4), "the dead dragon never lay down (pose " .. tostring(dragon:GetAttribute("Pose")) .. ")")
	check(dragon.Parent ~= nil, "the carcass vanished at once")
	report.defeat = string.format("pose %s, %.1f up", tostring(dragon:GetAttribute("Pose")), rootOf(dragon).Position.Y - center.Y)
end)

step("stop", function()
	InfectedService.clearAll()
	setTargets({ p1, p2 })
	local again = BossService.start("GreenSilence", site, {})
	check(again and again:GetAttribute("Kind") == "Dragon", "GreenSilence did not start the dragon again")
	BossService.stop()
	check(again == nil or again.Parent == nil, "BossService.stop left the dragon")
	check(BossService.current() == nil, "BossService.stop did not end the fight")
	-- The other two bosses keep their names.
	local queen = BossService.start("LowTide", site, {})
	check(queen and queen:GetAttribute("BossName") == "The Drowned Queen", "LowTide's boss should be the Drowned Queen")
	BossService.stop()
	local giant = BossService.start("ColdIron", site, {})
	check(giant and giant:GetAttribute("BossName") == "The Frost Giant", "ColdIron's boss should be the Frost Giant")
	BossService.stop()
end)

-- The procedural poses on the engine's own CFrames: every pose gives every joint a transform, and the
-- standing pose keeps the feet on the ground and the folded wings hanging just clear of it.
step("poses", function()
	local bad = {}
	for name in DragonRig.Poses do
		local transforms = DragonRig.transforms({ Pose = name, Since = 10, Time = 1.3 })
		for _, seg in DragonRig.Segments do
			local cf = transforms[seg.Name]
			if typeof(cf) ~= "CFrame" or cf.Position.X ~= cf.Position.X then
				table.insert(bad, name .. "." .. seg.Name)
			end
		end
	end
	check(#bad == 0, "poses without a transform: " .. table.concat(bad, ", "))
	local tf = DragonRig.transforms({ Pose = "Ground", Since = 10, Time = 0 })
	local delta: { [string]: CFrame } = { HumanoidRootPart = CFrame.identity }
	local pending = #DragonRig.Segments
	while pending > 0 do
		for _, seg in DragonRig.Segments do
			if not delta[seg.Name] and delta[seg.Parent] then
				local j = CFrame.new(seg.Joint)
				delta[seg.Name] = delta[seg.Parent] * j * tf[seg.Name] * j:Inverse()
				pending -= 1
			end
		end
	end
	local wrist = delta.WingL3 * DragonRig.ByName.WingL3.Joint
	local fingerTip = delta.WingL3 * Vector3.new(-18.6, 11.8, 9.6)
	local toes = delta.LegR2 * Vector3.new(3.4, 0.2, 1.4)
	local tail = delta.Tail5 * Vector3.new(0, 6.82, 26.62)
	check(toes.Y < 1 and tail.Y < 3, string.format("standing, the toes (%.2f) and the tail tip (%.2f) should be on the ground", toes.Y, tail.Y))
	check(fingerTip.Y > 0.5 and fingerTip.Y < 6 and wrist.Y > 10, string.format("folded, the wing should hang clear of the ground (finger tip %.2f, wrist %.2f)", fingerTip.Y, wrist.Y))
	report.poses = string.format("%d poses; standing wrist %s, toes %s", #(function()
		local list = {}
		for name in DragonRig.Poses do
			table.insert(list, name)
		end
		return list
	end)(), fmt(wrist), fmt(toes))
end)

---------------------------------------------------------------------------------------------------

InfectedService.clearAll()
BossService.stop()
arena:Destroy()
dummies:Destroy()

local logged = {}
for _, entry in LogService:GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning then
		table.insert(logged, string.sub(entry.message, 1, 240))
	end
end
report.logged = logged
report.seconds = math.floor(os.clock() - t0)
report.failures = failures
report.passed = #failures == 0
return report
