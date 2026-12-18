-- Real-server check of the infected (Config/Enemies, InfectedService, BossService):
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id 72664042853100 --timeout 300 tests/check_infected.luau
--
-- Open Cloud Luau servers run no physics (humanoids don't walk) but have raycasts, PathfindingService
-- and Heartbeat. So this builds its own arena (a baseplate and a few walls), stands dummies in it, stubs
-- ctx.Health and ctx.Squad, and drives the infected directly: every kind's stats and attributes, health
-- scaling by act, damage, kills, the Killed event and assists, marks, stuns and slows, corpses, melee
-- timing and parries, a wave against its quota and alive cap, the trickle, every special (scream, burst
-- pool, gas, tether snap and fling, lunge cancel, slam blocked by cover, leech link and grab, stalker),
-- AI choices (straight line, path round a wall, stuck recovery), the cost of thinking for 40 infected,
-- spawn → beacon paths, and the bosses' attacks, shrouds and pustules. Also the Hollow's look (display
-- names, materials, the sunken-eyed face) and that the Green Silence boss is now the dragon (its own
-- check: tests/check_dragon.luau). Returns a report with `passed`.
local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local t0 = os.clock()
local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local Enemies = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Enemies")) :: any
local InfectedService = require(Systems:WaitForChild("InfectedService")) :: any
local BossService = require(Systems:WaitForChild("BossService")) :: any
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

---------------------------------------------------------------------------------------------------
-- Arena, dummies and the stub core

local arena = Instance.new("Folder")
arena.Name = "InfectedTestArena"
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

block("Baseplate", Vector3.new(1000, 4, 1000), Vector3.new(0, -2, 0))
-- Between the wave site's beacon and its east spawn point.
block("SiteWall", Vector3.new(2, 14, 60), Vector3.new(50, 7, 0))

local healthLog: { { Target: Model, Amount: number, Info: any } } = {}
local resultFor: { [Model]: string } = {}
local downed: { [Model]: boolean } = {}
local rooted: { [Model]: number? } = {}
local rootCalls: { { Target: Model, Until: number? } } = {}
local gas: { [Model]: number } = {}
local targetsList: { Model } = {}

local ctx = {
	Health = {
		damage = function(character: Model, amount: number, info: any): string
			table.insert(healthLog, { Target = character, Amount = amount, Info = info })
			if downed[character] then
				return "Ignored"
			end
			return resultFor[character] or "Hit"
		end,
		isDowned = function(character: Model): boolean
			return downed[character] == true
		end,
		setRooted = function(character: Model, untilTime: number?)
			rooted[character] = untilTime
			table.insert(rootCalls, { Target = character, Until = untilTime })
		end,
		addGas = function(character: Model, amount: number)
			gas[character] = (gas[character] or 0) + amount
		end,
	},
	Squad = {
		targets = function(): { Model }
			return targetsList
		end,
		isDowned = function(model: Model): boolean
			return downed[model] == true
		end,
	},
	Map = {
		RoamSpawns = {} :: { Vector3 },
		Bounds = { Min = Vector3.new(-500, -20, -500), Max = Vector3.new(500, 200, 500) },
	},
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
dummies.Name = "InfectedTestDummies"
dummies.Parent = workspace
local dummyCount = 0

-- A minimal character (root, torso, head, humanoid) standing with its feet at `feet`.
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
	task.wait(0.15) -- InfectedService caches the squad for 0.1 s
end

local function rootOf(model: Model): BasePart
	return model:FindFirstChild("HumanoidRootPart") :: BasePart
end

local function spawnAt(kind: string, position: Vector3): Model
	local model = InfectedService.spawn(kind, position)
	assert(model, "could not spawn " .. kind)
	return model
end

local A = { Name = "PlayerA" }
local B = { Name = "PlayerB" }
local C = { Name = "PlayerC" }
local OLD = { Name = "PlayerOld" }
local killedEvents: { any } = {}
InfectedService.Killed.Event:Connect(function(model, kind, killer, assisters)
	table.insert(killedEvents, { Model = model, Kind = kind, Killer = killer, Assisters = assisters })
end)

local function setWave(act: number, healthScale: number?, threats: { [string]: boolean }?)
	local wave = I.wave()
	wave.Act = act
	wave.HealthScale = healthScale or 1
	wave.DamageScale = 1
	wave.Threats = threats or {}
end

---------------------------------------------------------------------------------------------------
-- Rigs

step("uploads", function()
	-- Load the uploaded Blender gear first, so the roster and the gear step see the real sets.
	local AssetLoader = require(Systems:WaitForChild("AssetLoader")) :: any
	AssetLoader.init()
	AssetLoader.waitForUploads(90)
	local loaded, missing = 0, {}
	for _, kind in Enemies.Order do
		local cfg = Enemies[kind]
		local name = cfg and cfg.Accessory
		if name then
			if AssetLoader.source(name) == "uploaded" or AssetLoader.has(name) then
				loaded += 1
			else
				table.insert(missing, name)
			end
		end
	end
	report.gearSetsLoaded = loaded
	report.gearSetsMissing = missing
end)

step("templates", function()
	local ready = InfectedService.waitForTemplates(60)
	check(ready, "not every infected rig was built within 60 s")
	local shambler = I.templates:FindFirstChild("Shambler")
	report.rigParts = if shambler then #shambler:GetChildren() else 0
	report.rigFromDescription = shambler ~= nil and shambler:FindFirstChildWhichIsA("MeshPart", true) ~= nil
end)

---------------------------------------------------------------------------------------------------
-- Every kind: stats and attributes

step("roster", function()
	local roster = {}
	local folder = workspace:FindFirstChild("Infected")
	for index, kind in Enemies.Order do
		if kind ~= "Stalker" then
			local cfg = Enemies[kind]
			setWave(cfg.FirstAct)
			local model = spawnAt(kind, Vector3.new(150 + (index - 1) * 10, 0, 150))
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			local head = model:FindFirstChild("Head")
			local entry = I.entryOf(model)
			check(model.Parent == folder, kind .. " is not a direct child of workspace.Infected")
			check(humanoid ~= nil and root ~= nil, kind .. " has no Humanoid or HumanoidRootPart")
			check(model:GetAttribute("Infected") == true and model:GetAttribute("Kind") == kind, kind .. " lacks Infected/Kind")
			check(model:GetAttribute("Act") == cfg.FirstAct and typeof(model:GetAttribute("Id")) == "number", kind .. " lacks Act/Id")
			check(humanoid and near(humanoid.MaxHealth, cfg.Health) and near(humanoid.Health, cfg.Health), kind .. " health " .. tostring(humanoid and humanoid.MaxHealth) .. " ~= " .. cfg.Health)
			check(humanoid and humanoid.WalkSpeed >= cfg.WalkSpeed[1] - 0.01 and humanoid.WalkSpeed <= cfg.WalkSpeed[2] + 0.01, kind .. " walk speed out of range")
			check(math.abs(model:GetScale() / cfg.Scale - 1) <= (cfg.ScaleJitter or 0) + 0.01, kind .. " scale " .. model:GetScale())
			check(root and not (root :: BasePart).CanQuery, kind .. "'s root part can be hit")
			check(head and (head :: BasePart).CanQuery and head:GetAttribute("Zone") == "Head", kind .. "'s head is not hittable with Zone = Head")
			-- The Hollow's look: a name of its own, its materials, sunken eyes instead of a zombie face.
			check(typeof(cfg.DisplayName) == "string" and cfg.DisplayName ~= kind, kind .. " has no DisplayName")
			check(head and head:FindFirstChild("HollowFace") ~= nil and head:FindFirstChild("ZombieFace") == nil, kind .. " lacks the Hollow face")
			local torso = model:FindFirstChild("UpperTorso")
			local wantTorso = cfg.Materials and cfg.Materials.Shirt
			check(torso and wantTorso and (torso :: BasePart).Material.Name == wantTorso, kind .. "'s torso should be " .. tostring(wantTorso) .. ", is " .. tostring(torso and (torso :: BasePart).Material.Name))
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part.Material == Enum.Material.SmoothPlastic then
					check(false, kind .. "'s " .. part.Name .. " is SmoothPlastic")
				end
			end
			check(InfectedService.isInfected(head) == model, "isInfected(head) failed for " .. kind)
			check(typeof(model:GetAttribute("WalkAnim")) == "string" and typeof(model:GetAttribute("IdleAnim")) == "string", kind .. " lacks WalkAnim/IdleAnim")
			local feetY = if root then (root :: BasePart).Position.Y - entry.Standing else -99
			check(math.abs(feetY) < 0.6, kind .. " feet at " .. string.format("%.2f", feetY) .. " instead of on the ground")
			check(typeof(cfg.Scrip) == "number" and cfg.Scrip > 0, kind .. " has no scrip value")
			roster[kind] = string.format(
				"%s: hp %d, speed %.1f, scale %.2f, walk %s, gear %s",
				Enemies.displayName(kind),
				humanoid and humanoid.MaxHealth or 0,
				humanoid and humanoid.WalkSpeed or 0,
				model:GetScale(),
				tostring(model:GetAttribute("WalkAnim")),
				tostring(model:GetAttribute("Gear"))
			)
		end
	end
	report.roster = roster
	-- Health by act: the table's value in the kind's first act, then the ratio of act multipliers.
	setWave(6)
	local s6 = spawnAt("Shambler", Vector3.new(150, 0, 190))
	check(near((s6:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth, 136), "a Shambler in act VI should have 136 health")
	setWave(5)
	local b5 = spawnAt("Brute", Vector3.new(170, 0, 190))
	check(near((b5:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth, 700 * 2.8 / 2.2, 0.5), "a Brute in act V should have about 891 health")
	setWave(4, 1.35)
	local b4 = spawnAt("Brute", Vector3.new(190, 0, 190))
	check(near((b4:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth, 945, 0.5), "a Brute in act IV on Veteran should have 945 health")
	report.healthByAct = {
		ShamblerActVI = (s6:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth,
		BruteActV = math.floor((b5:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth + 0.5),
		BruteActIVVeteran = (b4:FindFirstChildOfClass("Humanoid") :: Humanoid).MaxHealth,
	}
	setWave(1)
	InfectedService.clearAll()
	check(#InfectedService.list() == 0, "clearAll left infected behind")
end)

---------------------------------------------------------------------------------------------------
-- Blender accessories: a stand-in Inf_Bloater (character frame, pieces named <BodyPart>_<Name>) put
-- where AssetLoader keeps its models is fitted onto Bloaters through AssetLoader.mountKit.

step("gear", function()
	local AssetLoader = require(Systems:WaitForChild("AssetLoader")) :: any
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	check(assets ~= nil, "AssetLoader has no ReplicatedStorage.Assets folder")
	if not assets then
		return
	end
	-- The uploaded Blender set when it loaded; otherwise a stand-in with the same piece names.
	local uploaded = AssetLoader.source("Inf_Bloater") == "uploaded"
	local stand: Model? = nil
	if not uploaded then
		local model = Instance.new("Model")
		model.Name = "Inf_Bloater"
		local sac = Instance.new("Part")
		sac.Name = "UpperTorso_Sac"
		sac.Shape = Enum.PartType.Ball
		sac.Size = Vector3.new(2.4, 2.4, 2.4)
		sac.CFrame = CFrame.new(0, 3, -0.8) -- in front of the rest-pose UpperTorso (centre 0, 3.2, 0)
		sac.Parent = model
		local glow = Instance.new("Part")
		glow.Name = "Glow_UpperTorso"
		glow.Size = Vector3.new(0.4, 0.4, 0.2)
		glow.CFrame = CFrame.new(0, 3.4, -1.9)
		glow.Parent = model
		model.Parent = assets
		stand = model
	end
	setWave(2)
	local bloater = spawnAt("Bloater", Vector3.new(150, 0, 220))
	local kit = bloater:FindFirstChild("Kit") or bloater:FindFirstChild("InfectedGear")
	check(kit ~= nil and bloater:GetAttribute("Gear") == true, "the Bloater did not get its accessory")
	-- Uploaded models keep a nested sub-model, so look pieces up anywhere in the kit.
	local piece = kit and kit:FindFirstChild("UpperTorso_Sac", true)
	local torso = bloater:FindFirstChild("UpperTorso") :: BasePart
	if piece and piece:IsA("BasePart") then
		local weld = piece:FindFirstChildOfClass("WeldConstraint")
		check(weld ~= nil and (weld.Part0 == torso or weld.Part1 == torso), "the sac is not welded to the UpperTorso")
		check((piece.Position - torso.Position).Magnitude < 3 * bloater:GetScale(), "the sac is not on the torso")
		check(piece.CanQuery and piece:GetAttribute("Zone") == "Torso" and not piece.CanCollide, "the sac should be hittable, zoned Torso and not collide")
		check(InfectedService.isInfected(piece) == bloater, "a hit on the sac does not resolve to the Bloater")
		local glows, lit = 0, 0
		for _, d in (kit :: Instance):GetDescendants() do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Glow_" then
				glows += 1
				if d.Material == Enum.Material.Neon then
					lit += 1
				end
			end
		end
		check(glows > 0 and lit == glows, string.format("glow pieces should glow (%d of %d do)", lit, glows))
		report.gear = string.format(
			"sac %.2f studs from the torso, %s, %s, %d glow pieces",
			(piece.Position - torso.Position).Magnitude,
			(kit :: Instance).Name,
			if uploaded then "uploaded set" else "stand-in",
			glows
		)
	else
		check(false, "the sac piece is missing from the Bloater's accessory")
	end
	if stand then
		stand:Destroy()
	end
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- Damage, kills, Killed and assists, marks, stuns, slows, corpses

step("damage", function()
	setWave(1)
	local victim = spawnAt("Shambler", Vector3.new(-400, 0, 0))
	local entry = I.entryOf(victim)
	local first = InfectedService.damage(victim, 10, { Attacker = A, Zone = "Torso", Kind = "Bullet" })
	local second = InfectedService.damage(victim, 10, { Attacker = B, Zone = "Limb", Kind = "Bullet" })
	entry.Damagers[OLD] = I.now() - 11
	check(not first and not second and near(entry.Health, 20), "two 10-damage hits on a 40-health Shambler")
	local before = #killedEvents
	local lethal = InfectedService.damage(victim, 30, { Attacker = C, Zone = "Head", Kind = "Bullet" })
	task.wait()
	check(lethal == true, "a lethal hit did not return true")
	local event = killedEvents[before + 1]
	-- (BindableEvents copy tables, so the stand-in players arrive as copies: compare names. Real
	-- Player instances pass through as themselves.)
	check(event ~= nil and event.Model == victim and event.Kind == "Shambler" and event.Killer and event.Killer.Name == "PlayerC", "Killed did not fire with the killer")
	if event then
		local names = {}
		for _, who in event.Assisters do
			names[who.Name] = true
		end
		check(names.PlayerA and names.PlayerB and not names.PlayerOld and not names.PlayerC, "assisters should be A and B only")
		report.assisters = (function()
			local list = {}
			for name in names do
				table.insert(list, name)
			end
			table.sort(list)
			return table.concat(list, ",")
		end)()
	end
	local head = victim:FindFirstChild("Head") :: BasePart
	check(InfectedService.isInfected(head) == nil, "a corpse still counts as infected")
	check(victim:GetAttribute("Dead") == true and (victim:FindFirstChildOfClass("Humanoid") :: Humanoid).Health == 0, "a corpse has no Dead attribute or a living humanoid")
	-- Screens draw the fall (InfectedFx) from these.
	local tilt, side, feet = victim:GetAttribute("DeathTilt"), victim:GetAttribute("DeathSide"), victim:GetAttribute("DeathFeet")
	check(typeof(tilt) == "number" and tilt > 1 and tilt < 1.6 and (side == 1 or side == -1) and typeof(feet) == "number" and feet > 0,
		string.format("a corpse's fall is wrong for screens (DeathTilt %s, DeathSide %s, DeathFeet %s)", tostring(tilt), tostring(side), tostring(feet)))
	local torso = victim:FindFirstChild("UpperTorso") :: BasePart
	local hit = workspace:Raycast(torso.Position + Vector3.new(0, 0, 8), Vector3.new(0, 0, -16))
	check(hit == nil or not hit.Instance:IsDescendantOf(victim), "a corpse blocks shots")
	check(not InfectedService.damage(victim, 10, { Attacker = A }), "a corpse took damage")
	check(waitFor(function()
		return victim.Parent == nil
	end, 4), "the corpse was not removed within 4 s")

	-- Marked: +25 % damage.
	local marked = spawnAt("Shambler", Vector3.new(-400, 0, 20))
	InfectedService.mark(marked, 5)
	check(typeof(marked:GetAttribute("Marked")) == "number", "mark did not set Marked")
	InfectedService.damage(marked, 10, {})
	check(near(I.entryOf(marked).Health, 27.5), "a marked Shambler should take 12.5 from a 10 hit")

	-- A stun cancels a wind-up.
	local d = dummy(Vector3.new(-400, 0, 23))
	setTargets({ d })
	I.startSpecial(marked, "Melee", d)
	local entryM = I.entryOf(marked)
	check(entryM.Action == "Attack", "the melee wind-up did not start")
	InfectedService.stun(marked, 1)
	check(marked:GetAttribute("Stunned") ~= nil and entryM.StunnedUntil > I.now(), "stun did not stun")
	task.wait(0.8)
	check(#hitsOn(d) == 0, "a stunned infected's wind-up still hit")

	-- Slows: the latest call wins.
	InfectedService.slow(marked, 0.5, 2)
	check(near(entryM.Humanoid.WalkSpeed, entryM.Speed * 0.5), "slow did not halve the walk speed")
	InfectedService.slow(marked, 0.75, 2)
	check(near(entryM.Humanoid.WalkSpeed, entryM.Speed * 0.75), "the latest slow did not win")

	-- A taunt turns it on someone and holds it there (the Breaker's Unbreakable).
	local other = dummy(Vector3.new(-400, 0, 30))
	InfectedService.taunt(marked, other, 3)
	check(entryM.Target == other and entryM.NextRetarget >= I.now() + 2.9, "taunt did not turn the infected on its target and hold it")
	InfectedService.taunt(marked, d, 1)
	check(entryM.Target == d and entryM.NextRetarget >= I.now() + 2.5, "a shorter taunt should keep the longer hold")

	-- A stagger in the damage info staggers.
	local staggered = spawnAt("Shambler", Vector3.new(-400, 0, 40))
	InfectedService.damage(staggered, 5, { Stagger = 0.6, Zone = "Torso", Kind = "Melee" })
	check(I.entryOf(staggered).StunnedUntil > I.now() + 0.3, "Stagger in the damage info did not stagger")

	report.query = #InfectedService.query(Vector3.new(-400, 0, 30), 15)
	check(report.query >= 2, "query found " .. report.query .. " infected near the test spot")
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- Melee timing, misses, blocks and parries, the Bleeding threat

step("melee", function()
	setWave(1)
	local d = dummy(Vector3.new(-400, 0, 63))
	local s = spawnAt("Shambler", Vector3.new(-400, 0, 60))
	setTargets({ d })
	I.startSpecial(s, "Melee", d)
	task.wait(0.3)
	check(#hitsOn(d) == 0, "the claw landed before its wind-up")
	task.wait(0.45)
	local claws = hitsOn(d, "Claw")
	check(#claws == 1 and near(claws[1].Amount, 8) and claws[1].Info.Source == s, "the Shambler's claw did not land 8 damage once")
	check(#claws == 0 or claws[1].Info.Bleed == nil, "a claw bled without the Bleeding threat")
	-- Step away during the wind-up: a miss.
	local entry = I.entryOf(s)
	entry.Action = nil
	I.startSpecial(s, "Melee", d)
	task.wait(0.15)
	moveDummy(d, Vector3.new(-400, 0, 75))
	task.wait(0.6)
	check(#hitsOn(d, "Claw") == 1, "a claw hit someone who had stepped out of reach")
	moveDummy(d, Vector3.new(-400, 0, 63))
	-- Parried and blocked hits stagger the attacker.
	resultFor[d] = "Parried"
	entry.Action = nil
	I.startSpecial(s, "Melee", d)
	task.wait(0.7)
	check(entry.StunnedUntil > I.now() + 0.5, "a parried claw did not stagger the Shambler")
	resultFor[d] = "Blocked"
	entry.StunnedUntil = 0
	entry.Action = nil
	I.startSpecial(s, "Melee", d)
	task.wait(0.65)
	check(entry.StunnedUntil > I.now(), "a blocked claw did not stagger the Shambler")
	resultFor[d] = nil
	-- Act IV threat: claws bleed.
	setWave(4, 1, { Bleeding = true })
	local bleeder = spawnAt("Shambler", Vector3.new(-397, 0, 63))
	local before = #hitsOn(d, "Claw")
	I.startSpecial(bleeder, "Melee", d)
	task.wait(0.75)
	local after = hitsOn(d, "Claw")
	check(#after == before + 1 and after[#after].Info.Bleed == 1, "claws did not bleed under the Bleeding threat")
	-- The AI attacks a target in reach by itself.
	setWave(1)
	InfectedService.clearAll()
	local ai = spawnAt("Shambler", Vector3.new(-400, 0, 60))
	setTargets({ d })
	local aiBefore = #hitsOn(d, "Claw")
	InfectedService.Paused = false
	check(waitFor(function()
		return #hitsOn(d, "Claw") > aiBefore
	end, 3), "the AI never clawed a target standing in reach")
	InfectedService.Paused = true
	report.aiClawTarget = I.entryOf(ai) and I.entryOf(ai).Target == d
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- Spawn → beacon paths, a wave against its quota and alive cap

local site = {
	Id = "TestSite",
	Name = "Test site",
	Act = 2,
	Beacon = CFrame.new(0, 0, 0),
	Radius = 30,
	Spawns = {} :: { Vector3 },
}
for i = 1, 12 do
	local a = (i - 1) / 12 * math.pi * 2
	table.insert(site.Spawns, Vector3.new(math.cos(a) * 90, 0, math.sin(a) * 90))
end

step("paths", function()
	local beaconDummy = dummy(Vector3.new(0, 0, 6))
	setTargets({ beaconDummy })
	InfectedService.setSite(site)
	local computed = waitFor(function()
		local paths = I.sitePaths()
		for i = 1, #site.Spawns do
			if paths[i] == nil then
				return false
			end
		end
		return true
	end, 40)
	check(computed, "the spawn → beacon paths were not computed within 40 s")
	local paths = I.sitePaths()
	local ok, lengths = 0, {}
	for i = 1, #site.Spawns do
		local path = paths[i]
		if typeof(path) == "table" and #path >= 2 then
			ok += 1
		end
		table.insert(lengths, if typeof(path) == "table" then #path else 0)
	end
	check(ok == #site.Spawns, ok .. "/" .. #site.Spawns .. " spawn points have a path to the beacon")
	-- The east spawn's straight line crosses the wall: its path must go round an end of it.
	local east = paths[1]
	local around = false
	if typeof(east) == "table" then
		for _, waypoint in east do
			if waypoint.Position.X > 44 and waypoint.Position.X < 56 and math.abs(waypoint.Position.Z) > 29 then
				around = true
			end
		end
	end
	check(around, "the path from behind the wall does not go round it")
	report.sitePaths = { Computed = ok, Waypoints = table.concat(lengths, ","), EastGoesRound = around, Stats = I.pathStats() }
	-- Clear walks: through the wall no, across open ground yes.
	local behind = spawnAt("Shambler", Vector3.new(70, 0, 0))
	local open = spawnAt("Shambler", Vector3.new(0, 0, -60))
	local root = rootOf(beaconDummy)
	check(not I.clearWalk(I.entryOf(behind), root.Position, beaconDummy), "clearWalk saw through the wall")
	check(I.clearWalk(I.entryOf(open), root.Position, beaconDummy), "clearWalk refused open ground")
	InfectedService.clearAll()
end)

step("wave", function()
	local beaconDummy = dummy(Vector3.new(4, 0, 4))
	setTargets({ beaconDummy })
	local pointSet = site.Spawns
	InfectedService.startWave({
		Quota = 10,
		AliveCap = 4,
		Pool = { Shambler = 3, Runner = 1 },
		HealthScale = 1,
		DamageScale = 1,
		Act = 2,
		Threats = { Shrouded = true },
	})
	local maxAlive = 0
	local filled = waitFor(function()
		local _, _, alive = InfectedService.waveState()
		maxAlive = math.max(maxAlive, alive)
		return alive >= 4
	end, 6)
	check(filled, "the wave did not fill to its alive cap")
	local seen: { [Model]: boolean } = {}
	local stats = { Spawned = 0, Shrouded = 0, AtSpawnPoints = 0, OnSharedPath = 0, Runners = 0 }
	local function survey()
		for _, model in InfectedService.list(true) do
			if not seen[model] then
				seen[model] = true
				stats.Spawned += 1
				if model:GetAttribute("Shrouded") then
					stats.Shrouded += 1
				end
				if model:GetAttribute("Kind") == "Runner" then
					stats.Runners += 1
				end
				local root = rootOf(model)
				for _, point in pointSet do
					if Vector3.new(root.Position.X - point.X, 0, root.Position.Z - point.Z).Magnitude < 4 then
						stats.AtSpawnPoints += 1
						break
					end
				end
				local entry = I.entryOf(model)
				if entry and entry.Path and entry.PathToBeacon then
					stats.OnSharedPath += 1
				end
				check(model:GetAttribute("Act") == 2, "a wave infected has the wrong Act")
			end
		end
	end
	for _ = 1, 30 do
		survey()
		local killed, quota, alive = InfectedService.waveState()
		maxAlive = math.max(maxAlive, alive)
		if killed >= quota then
			break
		end
		local victim = InfectedService.list(true)[1]
		if victim then
			InfectedService.damage(victim, 1e6, { Attacker = A })
		end
		local refillStart = os.clock()
		while os.clock() - refillStart < 0.5 do
			local _, _, nowAlive = InfectedService.waveState()
			maxAlive = math.max(maxAlive, nowAlive)
			task.wait(0.05)
		end
	end
	survey()
	local killed, quota, alive = InfectedService.waveState()
	check(killed == 10 and quota == 10, string.format("wave state %d/%d after the quota", killed, quota))
	check(maxAlive <= 4, "the alive cap was exceeded: " .. maxAlive)
	check(not I.wave().Active, "the wave kept spawning after its quota")
	task.wait(1)
	local _, _, aliveLater = InfectedService.waveState()
	check(aliveLater <= alive, "infected were added after the quota")
	check(stats.Shrouded > 0, "no infected was shrouded under the Shrouded threat")
	check(stats.AtSpawnPoints == stats.Spawned, stats.AtSpawnPoints .. "/" .. stats.Spawned .. " spawned at the site's spawn points")
	check(stats.OnSharedPath > 0, "no wave infected was given its spawn point's path")
	stats.MaxAlive = maxAlive
	stats.AliveAfterQuota = aliveLater
	report.wave = stats
	-- stopWave and a fresh wave.
	InfectedService.clearAll()
	InfectedService.startWave({ Quota = 50, AliveCap = 3, Pool = { Shambler = 1 }, HealthScale = 1, DamageScale = 1, Act = 1, Threats = {} })
	task.wait(1.2)
	InfectedService.stopWave()
	local _, _, stoppedAlive = InfectedService.waveState()
	task.wait(0.8)
	local _, _, laterAlive = InfectedService.waveState()
	check(stoppedAlive > 0 and laterAlive == stoppedAlive, "stopWave did not stop spawning (or nothing spawned)")
	InfectedService.clearAll()
	InfectedService.setSite(nil)
end)

step("trickle", function()
	local center = dummy(Vector3.new(0, 0, 0))
	setTargets({ center })
	for i = 1, 20 do
		local a = i / 20 * math.pi * 2
		table.insert(ctx.Map.RoamSpawns, Vector3.new(math.cos(a) * 170, 0, math.sin(a) * 170))
	end
	InfectedService.setTrickle(240)
	task.wait(2.2)
	InfectedService.setTrickle(0)
	local list = InfectedService.list(true)
	check(#list >= 3, "the trickle spawned " .. #list .. " infected in 2 s at 240 a minute")
	local atRoam = 0
	for _, model in list do
		local root = rootOf(model)
		for _, point in ctx.Map.RoamSpawns do
			if Vector3.new(root.Position.X - point.X, 0, root.Position.Z - point.Z).Magnitude < 4 then
				atRoam += 1
				break
			end
		end
	end
	check(atRoam == #list, "trickle infected did not spawn at roam spawns")
	report.trickle = #list
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- Specials

step("scream", function()
	setWave(2)
	local center = Vector3.new(-400, 0, -400)
	local howler = spawnAt("Howler", center)
	local close = dummy(center + Vector3.new(8, 0, 0))
	local far = dummy(center + Vector3.new(40, 0, 0))
	setTargets({ close, far })
	local before = #InfectedService.list(true)
	I.startSpecial(howler, "Scream", close)
	check(howler:GetAttribute("Telegraph") == "Scream" and howler:GetAttribute("TelegraphRadius") == 22, "the scream wind-up has no Telegraph")
	task.wait(1.3)
	check(#hitsOn(close, "Scream") == 1 and #hitsOn(far, "Scream") == 0, "the scream hit the wrong people")
	local hit = hitsOn(close, "Scream")[1]
	check(hit and hit.Info.Unblockable == true and near(hit.Amount, 10), "the scream should be 10 unblockable damage")
	check(I.entryOf(howler).Called == 3 and #InfectedService.list(true) - before >= 3, "the scream did not call 3 more infected")
	check(howler:GetAttribute("Telegraph") == nil, "the scream's Telegraph was not cleared")
	report.scream = { Called = I.entryOf(howler).Called }
	InfectedService.clearAll()
end)

step("burst", function()
	setWave(2)
	local center = Vector3.new(-200, 0, -400)
	local bloater = spawnAt("Bloater", center)
	local standing = dummy(center + Vector3.new(3, 0, 0))
	local down = dummy(center + Vector3.new(-3, 0, 0))
	downed[down] = true
	setTargets({ standing, down })
	InfectedService.damage(bloater, 1e6, { Attacker = A })
	check(#hitsOn(standing, "Acid") >= 1, "the burst did not hit someone next to it")
	local zone = nil
	for _, z in I.zones() do
		if z.Kind == "Acid" and Vector3.new(z.Position.X - center.X, 0, z.Position.Z - center.Z).Magnitude < 1 then
			zone = z
		end
	end
	check(zone ~= nil, "no acid pool where the Bloater burst")
	local marker = zone and zone.Marker
	check(marker and marker.Parent == workspace:FindFirstChild("InfectedZones") and marker:GetAttribute("Zone") == "Acid", "the acid pool has no marker in workspace.InfectedZones")
	check(zone and near(zone.Ends - zone.Started, 6), "the acid pool should last 6 s")
	check(waitFor(function()
		return bloater.Parent == nil
	end, 1), "the Bloater was not removed when it burst")
	task.wait(1.3)
	local standingTicks = hitsOn(standing, "Acid")
	local downTicks = hitsOn(down, "Acid")
	check(#standingTicks >= 3 and #downTicks >= 2, "the pool did not keep hurting")
	local last = standingTicks[#standingTicks]
	local lastDown = downTicks[#downTicks]
	check(last and near(last.Amount, 3.5) and lastDown and near(lastDown.Amount, 12), "pool ticks should be 3.5 standing and 12 downed")
	report.burst = { StandingTicks = #standingTicks, DownedTicks = #downTicks }
	downed[down] = nil
	InfectedService.clearAll()
	check(#I.zones() == 0, "clearAll left zones")
end)

step("gas", function()
	setWave(3)
	local center = Vector3.new(0, 0, -400)
	local spitter = spawnAt("Spitter", center)
	local target = dummy(center + Vector3.new(0, 0, 25))
	setTargets({ target })
	I.startSpecial(spitter, "Spit", target)
	check(spitter:GetAttribute("Crouched") == true and spitter:GetAttribute("Telegraph") == "Spit", "the Spitter did not crouch to spit")
	check(waitFor(function()
		return (gas[target] or 0) > 0
	end, 4), "the gas cloud never gassed the target")
	local cloud = nil
	for _, z in I.zones() do
		if z.Kind == "Gas" then
			cloud = z
		end
	end
	check(cloud ~= nil and (cloud.Position - (center + Vector3.new(0, 0, 25))).Magnitude < 6, "no gas cloud at the target")
	task.wait(1)
	report.gas = { Gas = gas[target], DirectHit = #hitsOn(target, "Spit") }
	check(spitter:GetAttribute("Crouched") == nil, "the Spitter stayed crouched")
	InfectedService.clearAll()
end)

step("tether", function()
	setWave(3)
	local center = Vector3.new(200, 0, -400)
	local binder = spawnAt("Binder", center)
	local victim = dummy(center + Vector3.new(0, 0, 15))
	setTargets({ victim })
	I.startSpecial(binder, "Tether", victim)
	check(binder:GetAttribute("Telegraph") == "Tether", "the tether has no wind-up")
	task.wait(0.8)
	check(binder:GetAttribute("Tether") == victim.Name and typeof(rooted[victim]) == "number", "the tether did not root its target")
	local entry = I.entryOf(binder)
	InfectedService.damage(binder, 25, { Attacker = A })
	check(binder:GetAttribute("Tether") == nil and rooted[victim] == nil and entry.LastRelease == "snap", "shooting the Binder did not snap the tether")
	check(entry.StunnedUntil > I.now(), "the snapped Binder was not staggered")
	-- Left alone it flings.
	local center2 = Vector3.new(400, 0, -400)
	local binder2 = spawnAt("Binder", center2)
	local victim2 = dummy(center2 + Vector3.new(0, 0, 15))
	setTargets({ victim2 })
	I.startSpecial(binder2, "Tether", victim2)
	task.wait(0.8)
	check(binder2:GetAttribute("Tether") == victim2.Name, "the second tether did not attach")
	local entry2 = I.entryOf(binder2)
	local deadline = os.clock() + 5
	while os.clock() < deadline and #hitsOn(victim2, "Fling") == 0 do
		I.think(entry2, I.now())
		task.wait(0.1)
	end
	local flings = hitsOn(victim2, "Fling")
	check(#flings == 1 and near(flings[1].Amount, 40) and flings[1].Info.Bleed == 1, "an unbroken tether did not fling for 40")
	check(flings[1] and flings[1].Info.Knockback and flings[1].Info.Knockback.Magnitude > 40, "the fling has no knockback")
	check(rooted[victim2] == nil, "the fling did not free its target")
	report.tether = { Snapped = entry.LastRelease, Fling = flings[1] and flings[1].Amount }
	InfectedService.clearAll()
end)

step("lunge", function()
	setWave(4)
	local center = Vector3.new(-400, 0, 400)
	local ripper = spawnAt("Ripper", center)
	local victim = dummy(center + Vector3.new(0, 0, 4))
	setTargets({ victim })
	I.startSpecial(ripper, "Lunge", victim)
	check(ripper:GetAttribute("Telegraph") == "Lunge", "the lunge has no red-flash wind-up")
	task.wait(0.3)
	InfectedService.damage(ripper, 70, { Attacker = A })
	check(ripper:GetAttribute("Telegraph") == nil and I.entryOf(ripper).StunnedUntil > I.now(), "70 damage did not cancel the lunge")
	task.wait(1.2)
	check(#hitsOn(victim, "Lunge") == 0, "a cancelled lunge still hit")
	-- Not enough damage: the lunge lands on the head.
	local center2 = Vector3.new(-200, 0, 400)
	local ripper2 = spawnAt("Ripper", center2)
	local victim2 = dummy(center2 + Vector3.new(0, 0, 4))
	setTargets({ victim2 })
	I.startSpecial(ripper2, "Lunge", victim2)
	task.wait(0.3)
	InfectedService.damage(ripper2, 20, { Attacker = A })
	task.wait(1.1)
	local lunges = hitsOn(victim2, "Lunge")
	check(#lunges == 1 and lunges[1].Info.Limb == "Head" and near(lunges[1].Amount, 40) and lunges[1].Info.Bleed == 1, "the lunge did not land 40 on the head")
	report.lunge = { Cancelled = #hitsOn(victim, "Lunge") == 0, Landed = #lunges }
	InfectedService.clearAll()
end)

step("slam", function()
	setWave(4)
	local center = Vector3.new(0, 0, 400)
	local brute = spawnAt("Brute", center)
	local exposed = dummy(center + Vector3.new(8, 0, 0))
	local hidden = dummy(center + Vector3.new(-9, 0, 0))
	block("CoverWall", Vector3.new(1, 12, 12), center + Vector3.new(-5, 6, 0))
	setTargets({ exposed, hidden })
	I.startSpecial(brute, "Slam", exposed)
	check(brute:GetAttribute("Telegraph") == "Slam" and brute:GetAttribute("TelegraphRadius") == 14, "the slam has no telegraph ring")
	local ends = brute:GetAttribute("TelegraphEnds")
	check(typeof(ends) == "number" and near(ends - I.now(), 3.5, 0.15), "the slam wind-up should be 3.5 s")
	task.wait(1)
	InfectedService.damage(brute, 30, { Attacker = A, Stagger = 0.3 })
	check(brute:GetAttribute("Telegraph") == "Slam", "a light stagger broke the Brute's wind-up")
	task.wait(2.8)
	local slams = hitsOn(exposed, "Slam")
	check(#slams == 1 and #hitsOn(hidden, "Slam") == 0, "the slam should hit the exposed dummy only (cover blocks it)")
	check(slams[1] and slams[1].Info.Concuss == 3 and slams[1].Info.Unblockable == true and near(slams[1].Amount, 35), "the slam should be 35 unblockable with a 3 s concussion")
	-- A stun cancels it.
	local center2 = Vector3.new(200, 0, 400)
	local brute2 = spawnAt("Brute", center2)
	local victim2 = dummy(center2 + Vector3.new(6, 0, 0))
	setTargets({ victim2 })
	I.startSpecial(brute2, "Slam", victim2)
	task.wait(1)
	InfectedService.stun(brute2, 2)
	check(brute2:GetAttribute("Telegraph") == nil, "a stun did not cancel the slam")
	task.wait(2.8)
	check(#hitsOn(victim2, "Slam") == 0, "a cancelled slam still hit")
	report.slam = { Exposed = #slams, BehindCover = #hitsOn(hidden, "Slam") }
	InfectedService.clearAll()
end)

step("leech", function()
	setWave(5)
	local center = Vector3.new(400, 0, 400)
	local leech = spawnAt("Leech", center)
	local linked = {}
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2
		table.insert(linked, spawnAt("Shambler", center + Vector3.new(math.cos(a) * 8, 0, math.sin(a) * 8)))
	end
	local farOne = spawnAt("Shambler", center + Vector3.new(30, 0, 0))
	local leechEntry = I.entryOf(leech)
	I.updateLinks(leechEntry, I.now())
	local allLinked = true
	for _, model in linked do
		if model:GetAttribute("Linked") ~= true or model:GetAttribute("LinkedBy") ~= leech:GetAttribute("Id") then
			allLinked = false
		end
	end
	check(allLinked, "the Leech did not link the infected round it")
	check(farOne:GetAttribute("Linked") == nil, "the Leech linked an infected 30 studs away")
	local shambler = I.entryOf(linked[1])
	local before = shambler.Health
	InfectedService.damage(linked[1], 10, { Attacker = A })
	check(near(before - shambler.Health, 2), "a linked infected should take 20 % damage")
	-- Its grab can be parried (and the stagger drops its links).
	local victim = dummy(center + Vector3.new(0, 0, -4))
	setTargets({ victim })
	resultFor[victim] = "Parried"
	I.startSpecial(leech, "Grab", victim)
	check(leech:GetAttribute("Telegraph") == "Grab", "the grab has no wind-up")
	task.wait(0.85)
	check(leechEntry.LastGrab == "Parried" and leechEntry.StunnedUntil - I.now() > 1.2, "a parried grab did not stagger the Leech")
	check(linked[1]:GetAttribute("Linked") == nil, "a staggered Leech kept its links")
	resultFor[victim] = nil
	-- A landed grab holds and drains.
	local center2 = Vector3.new(300, 0, 400)
	local leech2 = spawnAt("Leech", center2)
	local victim2 = dummy(center2 + Vector3.new(0, 0, -4))
	setTargets({ victim2 })
	I.startSpecial(leech2, "Grab", victim2)
	task.wait(0.85)
	check(typeof(rooted[victim2]) == "number", "a landed grab did not hold its victim")
	task.wait(1.9)
	check(#hitsOn(victim2, "Bite") >= 5 and rooted[victim2] == nil, "the grab did not drain then let go")
	-- Killing a Leech drops its links.
	local friend = spawnAt("Shambler", center2 + Vector3.new(6, 0, 0))
	I.updateLinks(I.entryOf(leech2), I.now() + 1)
	check(friend:GetAttribute("Linked") == true, "the second Leech did not link")
	InfectedService.damage(leech2, 1e6, { Attacker = A })
	check(friend:GetAttribute("Linked") == nil, "a dead Leech's link stayed")
	report.leech = { Linked = #linked, Drain = #hitsOn(victim2, "Bite") }
	InfectedService.clearAll()
end)

step("stalker", function()
	setWave(3)
	local center = Vector3.new(400, 0, 0)
	local prey = dummy(center)
	setTargets({ prey })
	local _, _, aliveBefore = InfectedService.waveState()
	local killsBefore = #killedEvents
	local stalker = InfectedService.spawnStalker(center)
	check(stalker ~= nil and stalker:GetAttribute("Kind") == "Stalker", "spawnStalker did not spawn a Stalker")
	if not stalker then
		return
	end
	local distance = (rootOf(stalker).Position - center).Magnitude
	check(distance >= 25 and distance <= 75, string.format("the Stalker appeared %.0f studs away", distance))
	check(math.abs(stalker:GetScale() - 1.3) < 0.02, "the Stalker should be scaled 1.3")
	check(InfectedService.spawnStalker(center) == stalker, "a second Stalker spawned")
	check(InfectedService.damage(stalker, 1e9, { Attacker = A, Kind = "Bullet" }) == false, "the Stalker died")
	check(InfectedService.isInfected(stalker:FindFirstChild("Head")) == stalker and stalker:GetAttribute("Dead") == nil, "the Stalker is not standing after 1e9 damage")
	check(I.entryOf(stalker).StunnedUntil > I.now(), "damage did not stagger the Stalker")
	local _, _, aliveWith = InfectedService.waveState()
	check(aliveWith == aliveBefore, "the Stalker counts as a wave infected")
	InfectedService.removeStalker()
	check(InfectedService.isInfected(stalker:FindFirstChild("Head")) == nil, "removeStalker left it hittable")
	check(waitFor(function()
		return stalker.Parent == nil
	end, 4), "removeStalker did not remove it")
	check(#killedEvents == killsBefore, "removing the Stalker fired Killed")
	report.stalker = string.format("appeared %.0f studs away", distance)
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- AI choices without physics: a straight line in the open, a path round a wall, stuck recovery

step("ai", function()
	setWave(1)
	local center = Vector3.new(400, 0, 200)
	block("AIWall", Vector3.new(2, 14, 40), center + Vector3.new(0, 7, 0))
	local target = dummy(center + Vector3.new(-15, 0, 0))
	setTargets({ target })
	local open = spawnAt("Shambler", center + Vector3.new(-15, 0, -40))
	local blocked = spawnAt("Shambler", center + Vector3.new(20, 0, 0))
	local requested = I.pathStats().Requested
	InfectedService.Paused = false
	task.wait(1.5)
	local eo, eb = I.entryOf(open), I.entryOf(blocked)
	check(eo.Target == target and eo.Direct == true, "the infected in the open did not head straight for its target")
	local openRoot = rootOf(open)
	local walk = eo.Humanoid.WalkToPoint - openRoot.Position
	local toTarget = rootOf(target).Position - openRoot.Position
	check(Vector3.new(walk.X, 0, walk.Z):Dot(Vector3.new(toTarget.X, 0, toTarget.Z)) > 0, "the infected in the open is not walking towards its target")
	check(eb.Direct == false, "the infected behind the wall thinks it can walk straight")
	check(waitFor(function()
		return eb.Path ~= nil
	end, 4), "the infected behind the wall got no path")
	local around = false
	for _, waypoint in eb.Path or {} do
		if math.abs(waypoint.Position.Z - center.Z) > 19 then
			around = true
		end
	end
	check(around, "the path does not go round the wall")
	check(I.pathStats().Requested > requested, "no path was requested")
	report.ai = { OpenDirect = eo.Direct, BlockedDirect = eb.Direct, BlockedPathWaypoints = eb.Path and #eb.Path or 0, PathRoundWall = around }
	-- Without physics nothing moves: the stuck check must notice and, unseen, move them on.
	local blockedStart = rootOf(blocked).Position
	local recovered = waitFor(function()
		return (eb.Relocations or 0) > 0 or (rootOf(blocked).Position - blockedStart).Magnitude > 3
	end, 9)
	check(eb.StuckLevel >= 2 or recovered, "the stuck check never noticed a stuck infected")
	check(recovered, "a stuck infected was never moved on")
	InfectedService.Paused = true
	report.ai.Recovered = recovered
	report.ai.Relocations = (eb.Relocations or 0) + (eo.Relocations or 0)
	InfectedService.clearAll()
end)

-- The scrum round a target: two infected on the same spot step apart between swings; a lone one holds.
step("scrum", function()
	setWave(1)
	local center = Vector3.new(200, 0, 0)
	local target = dummy(center)
	setTargets({ target })
	local a = spawnAt("Shambler", center + Vector3.new(3.5, 0, 0))
	local b = spawnAt("Shambler", center + Vector3.new(3.5, 0, 0.4))
	local lone = spawnAt("Shambler", center + Vector3.new(-3.5, 0, 0))
	local entries = { I.entryOf(a), I.entryOf(b), I.entryOf(lone) }
	for _, entry in entries do
		entry.NextAttack = I.now() + 10 -- between swings
		I.think(entry, I.now())
	end
	local function walk(model: Model, entry: any): Vector3
		local offset = entry.Humanoid.WalkToPoint - rootOf(model).Position
		return Vector3.new(offset.X, 0, offset.Z)
	end
	local wa, wb, wl = walk(a, entries[1]), walk(b, entries[2]), walk(lone, entries[3])
	check(wa.Magnitude > 1 and wb.Magnitude > 1 and wa:Dot(wb) < 0, "two infected on one spot by their target did not step apart")
	check(wl.Magnitude < 0.5, "a lone infected in reach did not hold its ground")
	report.scrum = string.format("stacked pair stepped %.1f and %.1f studs apart; lone one %.1f", wa.Magnitude, wb.Magnitude, wl.Magnitude)
	InfectedService.clearAll()
end)

-- What thinking costs: 40 infected round a target, each thinking 10 times a second for 3 s.
step("cost", function()
	setWave(1)
	local target = dummy(Vector3.new(0, 0, 0))
	setTargets({ target })
	local entries = {}
	for i = 1, 40 do
		local a = i / 40 * math.pi * 2
		local r = 15 + (i % 5) * 10
		table.insert(entries, I.entryOf(spawnAt(if i % 4 == 0 then "Runner" else "Shambler", Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))))
	end
	local spent, thinks = 0, 0
	for _ = 1, 30 do
		local started = os.clock()
		for _, entry in entries do
			I.think(entry, I.now())
			thinks += 1
		end
		spent += os.clock() - started
		task.wait(0.1)
	end
	local perThink = spent / thinks * 1e6
	report.cost = string.format("%.0f µs per think; 40 infected at 10 Hz = %.1f ms per second", perThink, perThink * 400 / 1000)
	check(perThink < 400, "thinking is too slow: " .. string.format("%.0f µs", perThink))
	InfectedService.clearAll()
end)

---------------------------------------------------------------------------------------------------
-- Bosses

local bossCenter = Vector3.new(-200, 0, 200)
local bossSite = {
	Id = "BossTest",
	Name = "Boss test",
	Act = 6,
	Beacon = CFrame.new(bossCenter),
	Radius = 40,
	Spawns = {} :: { Vector3 },
	Pustules = {} :: { Vector3 },
}
for i = 1, 6 do
	local a = i / 6 * math.pi * 2
	table.insert(bossSite.Pustules, bossCenter + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22))
end

step("boss", function()
	setWave(6)
	InfectedService.clearAll()
	local p1 = dummy(bossCenter + Vector3.new(0, 0, -12))
	local p2 = dummy(bossCenter + Vector3.new(15, 0, 10))
	setTargets({ p1, p2 })
	local defeated = false
	local shroudEvents = 0
	local boss = BossService.start("LowTide", bossSite, {
		OnDefeated = function()
			defeated = true
		end,
		OnShroud = function()
			shroudEvents += 1
		end,
	})
	check(boss ~= nil, "BossService.start returned no boss")
	if not boss then
		return
	end
	local humanoid = boss:FindFirstChildOfClass("Humanoid") :: Humanoid
	check(boss.Parent == workspace:FindFirstChild("Infected") and boss:GetAttribute("Boss") == true and boss:GetAttribute("Kind") == "Matriarch", "the boss is not a Boss = true Matriarch in workspace.Infected")
	check(boss:GetAttribute("BossName") == "The Drowned Queen", "the Matriarch should be shown as the Drowned Queen, not " .. tostring(boss:GetAttribute("BossName")))
	check(near(humanoid.MaxHealth, 12000 * 1.7, 1), "a 2-person squad's Matriarch should have 20,400 health, not " .. humanoid.MaxHealth)
	check(math.abs(boss:GetScale() - 2.8) < 0.05, "the boss should be scaled 2.8")
	local bossRoot = rootOf(boss)
	check(Vector3.new(bossRoot.Position.X - bossCenter.X, 0, bossRoot.Position.Z - bossCenter.Z).Magnitude <= 40, "the boss spawned outside its arena")
	check(BossService.current() == boss, "BossService.current is wrong")
	-- Put the dummies in front of and behind the boss.
	local look = bossRoot.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z).Unit
	local feet = Vector3.new(bossRoot.Position.X, 0, bossRoot.Position.Z)
	moveDummy(p1, feet + flatLook * 15)
	moveDummy(p2, feet - flatLook * 15)
	task.wait(0.15)
	local attacks = {}

	-- Cone (bile for the Matriarch): in front only.
	BossService.Internal.perform("Cone", p1)
	check(boss:GetAttribute("Telegraph") == "Cone", "the cone has no telegraph")
	task.wait(2.4)
	attacks.Cone = string.format("front %d, behind %d", #hitsOn(p1, "Acid"), #hitsOn(p2, "Acid"))
	check(#hitsOn(p1, "Acid") >= 1 and #hitsOn(p2, "Acid") == 0, "the cone should hit in front only: " .. attacks.Cone)

	-- Stomp: the dummy on the ground is hit, the one in the air is not.
	moveDummy(p2, feet - flatLook * 15 + Vector3.new(0, 4, 0))
	task.wait(0.1)
	local fight = BossService.Internal.fight()
	BossService.Internal.perform("Stomp", p1)
	check(boss:GetAttribute("Telegraph") == "Stomp", "the stomp has no telegraph")
	task.wait(1.0 + 15 / 34 + 0.5)
	local stomps1 = 0
	for _, hit in hitsOn(p1, "Boss") do
		if hit.Info.Knockback and hit.Info.Unblockable then
			stomps1 += 1
		end
	end
	check(stomps1 >= 1 and (fight.StompDodges or 0) >= 1 and #hitsOn(p2, "Boss") == 0, "the stomp should hit the grounded dummy and miss the jumping one")
	attacks.Stomp = string.format("grounded hit %d, airborne dodged %d", stomps1, fight.StompDodges or 0)
	moveDummy(p2, feet - flatLook * 15)

	-- Geysers launch.
	local before = #hitsOn(p1, "Boss")
	BossService.Internal.perform("Geyser", p1)
	task.wait(2)
	local launches = 0
	for _, hit in hitsOn(p1, "Boss") do
		if hit.Info.Knockback and hit.Info.Knockback.Y >= 90 then
			launches += 1
		end
	end
	check(#hitsOn(p1, "Boss") > before and launches >= 1, "the geyser did not launch the dummy standing on it")
	attacks.Geyser = "launches " .. launches

	-- Root traps: step on one once it is armed.
	BossService.Internal.perform("Traps", p1)
	task.wait(1)
	local trap = nil
	local traps = 0
	for _, zone in I.zones() do
		if zone.Kind == "Trap" then
			traps += 1
			if zone.Armed and not zone.BurstAt and not trap then
				trap = zone
			end
		end
	end
	check(traps == Enemies.Matriarch.Attacks.Traps.Count and trap ~= nil, "expected " .. Enemies.Matriarch.Attacks.Traps.Count .. " traps, one armed; got " .. traps)
	if trap then
		local trapHitsBefore = #hitsOn(p1, "Boss")
		moveDummy(p1, trap.Position)
		check(waitFor(function()
			return typeof(rooted[p1]) == "number"
		end, 1), "stepping on a trap did not root")
		check(waitFor(function()
			return #hitsOn(p1, "Boss") > trapHitsBefore and rooted[p1] == nil
		end, 2.5), "the trap did not burst and free its victim")
		attacks.Traps = "rooted then burst"
	end
	moveDummy(p1, feet + flatLook * 15)

	-- Homing orbs.
	local homingBefore = #hitsOn(p1, "Boss") + #hitsOn(p2, "Boss")
	BossService.Internal.perform("Homing", p1)
	task.wait(1.2)
	local orbs = 0
	for _, child in (workspace:FindFirstChild("InfectedZones") :: Folder):GetChildren() do
		if child:GetAttribute("Orb") then
			orbs += 1
		end
	end
	check(orbs >= 1 or #I.projectiles() >= 1, "no homing orbs flew")
	check(waitFor(function()
		return #hitsOn(p1, "Boss") + #hitsOn(p2, "Boss") > homingBefore
	end, 6), "no homing orb reached a dummy")
	attacks.Homing = string.format("%d orbs in flight, %d hits", orbs, #hitsOn(p1, "Boss") + #hitsOn(p2, "Boss") - homingBefore)

	-- Swipe up close.
	moveDummy(p1, feet + flatLook * 7)
	task.wait(0.1)
	local swipeBefore = #hitsOn(p1, "Boss")
	BossService.Internal.perform("Swipe", p1)
	task.wait(1)
	check(#hitsOn(p1, "Boss") > swipeBefore, "the swipe missed a dummy 7 studs in front")
	report.bossAttacks = attacks

	-- Shrouds at 80/60/40/20 %, three pustules each.
	local phases = {}
	local guardsSeen = 0
	for phase = 1, 4 do
		local max = humanoid.MaxHealth
		InfectedService.damage(boss, max * 0.3, { Attacker = A, Kind = "Bullet" })
		task.wait(0.15)
		local threshold = max * (1 - 0.2 * phase)
		check(boss:GetAttribute("Shroud") == true, "no shroud at " .. (100 - 20 * phase) .. " %")
		check(near(humanoid.Health, threshold, 1), string.format("the boss should stop at %.0f, not %.0f", threshold, humanoid.Health))
		local pustules = {}
		for _, child in (workspace:FindFirstChild("Infected") :: Folder):GetChildren() do
			if child:GetAttribute("Pustule") and InfectedService.isInfected(child) then
				table.insert(pustules, child)
			end
		end
		check(#pustules == 3, "phase " .. phase .. " has " .. #pustules .. " pustules")
		for _, pustule in pustules do
			local pHumanoid = pustule:FindFirstChildOfClass("Humanoid")
			check(pHumanoid and pHumanoid.Health > 0 and pustule:FindFirstChild("HumanoidRootPart") ~= nil, "a pustule has no living Humanoid or root part")
			local part = pustule:FindFirstChild("Sac") or pustule:FindFirstChild("Glow") or pustule:FindFirstChildWhichIsA("BasePart")
			check(InfectedService.isInfected(part) == pustule, "a pustule part does not resolve to the pustule")
		end
		local held = humanoid.Health
		InfectedService.damage(boss, 1000, { Attacker = A })
		check(near(humanoid.Health, held), "the shrouded boss took damage")
		if phase == 2 then
			-- Unpause the boss for a moment: the pustules send out guards.
			local listBefore = #InfectedService.list(true)
			BossService.Paused = false
			task.wait(2.2)
			BossService.Paused = true
			guardsSeen = #InfectedService.list(true) - listBefore
			check(guardsSeen >= 3, "the pustules sent out " .. guardsSeen .. " guards")
		end
		for _, pustule in pustules do
			InfectedService.damage(pustule, 1e6, { Attacker = A })
		end
		task.wait(0.15)
		check(boss:GetAttribute("Shroud") == nil, "destroying the pustules did not drop shroud " .. phase)
		table.insert(phases, string.format("%d%%: %d pustules", 100 - 20 * phase, #pustules))
	end
	check(shroudEvents == 4, "OnShroud ran " .. shroudEvents .. " times")
	local killsBefore = #killedEvents
	InfectedService.damage(boss, 1e9, { Attacker = A })
	task.wait(0.3)
	check(defeated, "OnDefeated did not run")
	local bossKill = killedEvents[killsBefore + 1]
	check(bossKill and bossKill.Kind == "Matriarch" and bossKill.Killer and bossKill.Killer.Name == "PlayerA", "Killed did not fire for the boss")
	check(BossService.current() == nil, "the fight did not end")
	report.bossShrouds = { Phases = table.concat(phases, "; "), Guards = guardsSeen }
	InfectedService.clearAll()

	-- The other two bosses: their own kinds. The Frost Giant's cone is frost; the Green Silence boss is
	-- now the dragon Cindermaw (built by DragonBoss, not a template; tests/check_dragon.luau checks it).
	setTargets({ p1, p2 })
	local warden = BossService.start("ColdIron", bossSite, {})
	check(warden and warden:GetAttribute("Kind") == "Warden" and warden:GetAttribute("BossName") == "The Frost Giant", "ColdIron did not start the Frost Giant (Warden)")
	if warden then
		local wardenRoot = rootOf(warden)
		local wardenLook = Vector3.new(wardenRoot.CFrame.LookVector.X, 0, wardenRoot.CFrame.LookVector.Z).Unit
		moveDummy(p1, Vector3.new(wardenRoot.Position.X, 0, wardenRoot.Position.Z) + wardenLook * 12)
		task.wait(0.15)
		local coneBefore = #hitsOn(p1, "Boss")
		BossService.Internal.perform("Cone", p1)
		task.wait(2.4)
		check(#hitsOn(p1, "Boss") > coneBefore, "the Frost Giant's cone did not hit in front")
	end
	BossService.stop()
	check(warden == nil or warden.Parent == nil, "BossService.stop left the Warden")
	local dragon = BossService.start("GreenSilence", bossSite, {})
	check(dragon and dragon:GetAttribute("Kind") == "Dragon" and dragon:GetAttribute("BossName") == "Cindermaw", "GreenSilence did not start the dragon Cindermaw")
	check(I.templates:FindFirstChild("Dragon") == nil, "the dragon should not get an R15 template")
	BossService.stop()
	check(dragon == nil or dragon.Parent == nil, "BossService.stop left the dragon")
	check(BossService.current() == nil, "BossService.stop did not end the fight")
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
