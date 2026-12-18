-- Real-server check of the core systems (no players, no physics on cloud test servers):
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id <match place> --timeout 240 tests/check_core.luau
-- Covers: config consistency, ballistics and damage math, the asset templates the view model needs, the
-- body (HealthService) on a real R15 rig, scrip pooling, upgrade stats and hooks, beacons and the dark, and
-- a whole run driven end to end by RunDirector with stand-in infected, boss and evac at fast timings.
-- Returns { passed, failures, report }.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Systems = ServerScriptService.Server.Systems

local failures: { string } = {}
local report: { [string]: any } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end
local function try(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		table.insert(failures, name .. " errored: " .. tostring(err))
	end
end

local Classes = require(Shared.Config.Classes)
local Weapons = require(Shared.Config.Weapons)
local Items = require(Shared.Config.Items)
local Perks = require(Shared.Config.Perks)
local Run = require(Shared.Config.Run)
local Config = require(Shared.Config.Game)
local Ballistics = require(Shared.Combat.Ballistics)
local Damage = require(Shared.Combat.Damage)
local Stats = require(Shared.Combat.Stats)
local okEnemies, Enemies = pcall(require, Shared.Config.Enemies)

---------------------------------------------------------------------------------------------------
-- Configs

try("configs", function()
	for _, id in Classes.Order do
		local class = Classes.get(id)
		check(class ~= nil, "class missing: " .. id)
		if not class then
			continue
		end
		for _, key in { "Primary", "AltPrimary", "Signature" } do
			check(Weapons.get((class :: any)[key]) ~= nil, string.format("%s.%s is not a weapon: %s", id, key, tostring((class :: any)[key])))
		end
		if class.Sidearm then
			check(Weapons.get(class.Sidearm) ~= nil, id .. ".Sidearm is not a weapon")
		end
		if class.Melee then
			check(Weapons.get(class.Melee) ~= nil, id .. ".Melee is not a weapon")
		end
		-- Every hero can fight while downed: a sidearm, or a primary gun that works lying down.
		check(Weapons.downedSlot({ class.Primary, class.Sidearm, class.Melee }) ~= nil, id .. " has nothing to fight with while downed")
		for slot, ability in class.Abilities do
			if ability.Item then
				check(Items.get(ability.Item) ~= nil, string.format("%s %s item %s missing", id, slot, ability.Item))
			end
			check(ability.Cooldown > 0, id .. " " .. slot .. " has no cooldown")
		end
		local sig = Perks.get(class.SignaturePerk)
		check(sig ~= nil and sig.Signature == true, id .. " signature perk missing")
		for item in class.StartItems do
			check(Items.get(item) ~= nil, id .. " start item missing: " .. item)
		end
	end
	for key, weapon in Weapons do
		if typeof(weapon) == "table" and weapon.Id then
			check(weapon.Id == key, "weapon id mismatch " .. key)
			check(weapon.Anims and weapon.Anims.Hold, key .. " has no hold animation")
			if weapon.Kind == "Gun" then
				for _, field in { "Damage", "RPM", "Mag", "Reserve", "Velocity", "Recoil", "Reload", "Sound" } do
					check((weapon :: any)[field] ~= nil, key .. " gun missing " .. field)
				end
			elseif weapon.Kind == "Bow" then
				for _, field in { "Damage", "Quiver", "Velocity", "Drop", "Draw", "Recoil", "Sound" } do
					check((weapon :: any)[field] ~= nil, key .. " bow missing " .. field)
				end
			elseif weapon.Kind == "Staff" then
				for _, field in { "Damage", "RPM", "Velocity", "Mana", "Charge", "Recoil", "Sound" } do
					check((weapon :: any)[field] ~= nil, key .. " staff missing " .. field)
				end
			else
				check(weapon.Light and weapon.Heavy, key .. " melee missing attacks")
			end
		end
	end
	for _, id in Items.ShopOrder do
		check(Items.get(id) ~= nil, "shop item missing " .. id)
	end
	for _, id in Weapons.ShopPrimaries do
		check(Items.WeaponPrices[id] ~= nil, "no price for " .. id)
	end
	local seen = {}
	for _, perk in Perks.List do
		check(not seen[perk.Id], "duplicate perk " .. perk.Id)
		seen[perk.Id] = true
		check(perk.Stars >= 0 and perk.Stars <= 4, perk.Id .. " stars out of range")
		check(perk.Class == nil or Classes.get(perk.Class) ~= nil, perk.Id .. " has an unknown class")
	end
	check(#Run.Acts == 6 and #Run.BeaconCost == 6 and #Run.Pools == 6 and #Run.HealthScale == 6, "run tables need 6 acts")
	check(okEnemies, "Config.Enemies failed to load: " .. tostring(Enemies))
	if okEnemies then
		for act, pool in Run.Pools do
			for kind in pool do
				check(Enemies[kind] ~= nil, string.format("act %d pool uses unknown infected %s", act, kind))
			end
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Ballistics and damage

try("ballistics", function()
	local dir = Vector3.new(0.3, 0.1, -1).Unit
	local a = Ballistics.pellets(dir, 3, 9, 4, 12345)
	local b = Ballistics.pellets(dir, 3, 9, 4, 12345)
	check(#a == 9, "nine pellets expected")
	for i = 1, #a do
		check((a[i] - b[i]).Magnitude < 1e-6, "pellets differ for the same seed")
	end
	local maxAngle = 0
	local rng = Random.new(7)
	for _ = 1, 400 do
		local d = Ballistics.spread(dir, 2.5, rng)
		maxAngle = math.max(maxAngle, math.deg(math.acos(math.clamp(d:Dot(dir), -1, 1))))
	end
	report.maxSpreadAngle = math.floor(maxAngle * 100) / 100
	check(maxAngle <= 2.51 and maxAngle > 1.5, "spread cone wrong: " .. maxAngle)
	local along, off = Ballistics.offLine(Vector3.zero, Vector3.new(0, 0, -1), Vector3.new(1, 0, -10))
	check(math.abs(along - 10) < 1e-6 and math.abs(off - 1) < 1e-6, "offLine wrong")
	local p = Ballistics.at(Vector3.zero, Vector3.new(0, 0, -2000), 30, 0.1)
	check(math.abs(p.Z + 200) < 1e-6 and math.abs(p.Y + 0.15) < 1e-6, "projectile step wrong")
end)

try("damage", function()
	check(Damage.zoneOf("Head") == "Head" and Damage.zoneOf("UpperTorso") == "Torso" and Damage.zoneOf("LeftLowerLeg") == "Limb", "zones wrong")
	check(Damage.limbOf("RightHand") == "RightArm", "limbOf wrong")
	local r7 = Weapons.get("R7")
	check(Damage.bullet(r7, "Head", 10, 0, {}) == r7.Damage * 2.5, "headshot multiplier wrong")
	check(Damage.bullet(r7, "Torso", 1000, 0, {}) < r7.Damage, "falloff missing")
	check(Damage.bullet(r7, "Torso", 10, 1, {}) < r7.Damage, "pierce falloff missing")
	check(Damage.explosion(100, 10, 0) == 100 and Damage.explosion(100, 10, 11) == 0, "explosion falloff wrong")
	-- Shots to kill a Shambler (40 at act I) by act, body / head, at 30 studs.
	local ttk = {}
	for _, id in { "Flintlock", "TwinFlintlocks", "HandCrossbow", "Longbow", "RuneStaff", "P9", "R7", "Anvil" } do
		local w = Weapons.get(id)
		local row = {}
		for _, act in { 1, 3, 5 } do
			local hp = 40 * Run.HealthScale[act]
			local body = Damage.bullet(w, "Torso", 30, 0, {}) * (w.Pellets or 1)
			local head = Damage.bullet(w, "Head", 30, 0, {})
			table.insert(row, string.format("A%d %d/%d", act, math.ceil(hp / body), math.ceil(hp / head)))
		end
		ttk[id] = table.concat(row, " ")
	end
	report.shotsToKillShambler = ttk
end)

try("stats", function()
	local combined = Stats.combine({ { MaxHealth = 15, Recoil = 0.8 }, { MaxHealth = 25, Recoil = 0.75 } })
	check(combined.MaxHealth == 40, "additive stat wrong")
	check(math.abs(combined.Recoil - 0.6) < 1e-6, "multiplicative stat wrong")
	check(Stats.get(nil, "Recoil") == 1 and Stats.get(nil, "MaxHealth") == 0, "stat defaults wrong")
end)

---------------------------------------------------------------------------------------------------
-- Assets

local AssetLoader = require(Systems.AssetLoader)
try("assets", function()
	AssetLoader.init()
	AssetLoader.waitForUploads(20)
	local sources = {}
	for _, weapon in Weapons do
		if typeof(weapon) == "table" and weapon.Model and not sources[weapon.Model] then
			local model = AssetLoader.clone(weapon.Model)
			sources[weapon.Model] = AssetLoader.source(weapon.Model) or "?"
			check(model.PrimaryPart ~= nil, weapon.Model .. " has no primary part")
			-- The pivot is the grip frame the hand takes (setting PrimaryPart used to keep only its position, so
			-- weapons mounted turned): a template clone sits with its grip frame at the origin.
			check(model:GetPivot():FuzzyEq(CFrame.identity, 1e-3), weapon.Model .. " pivot is not the grip frame")
			if weapon.Kind == "Gun" then
				for _, marker in { "Muzzle", "Sight", "Support" } do
					local found = model:FindFirstChild(marker, true)
					check(found and found:IsA("Attachment"), weapon.Model .. " lacks " .. marker)
				end
				local sight = model:FindFirstChild("Sight", true) :: Attachment?
				if sight then
					check(math.abs(sight.WorldPosition.X) < 0.05, weapon.Model .. " sight is off-centre")
				end
			end
		end
	end
	report.weaponSources = sources
	for _, prop in { "Beacon", "SupplyCache", "RadioSet", "JournalNote", "TraumaStation", "AmmoCrate", "SandbagWall", "Tripwire", "Pustule", "Snare", "RallyBanner", "SanctuaryWard" } do
		local model = AssetLoader.placeProp(prop, CFrame.new(0, 50, 0), workspace, false)
		local cf, size = model:GetBoundingBox()
		check(math.abs(cf.Position.Y - size.Y / 2 - 50) < 0.2, prop .. " pivot is not at its foot")
		model:Destroy()
	end
end)

---------------------------------------------------------------------------------------------------
-- The body

local Squad = require(Systems.Squad)
local PlayerStats = require(Systems.PlayerStats)
local HealthService = require(Systems.HealthService)
local Inventory = require(Systems.Inventory)
local ScripService = require(Systems.ScripService)

local function rig(name: string, position: Vector3): Model
	local model = Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	model.Name = name
	model:SetAttribute("Bot", true)
	model:SetAttribute("InRun", true)
	model:PivotTo(CFrame.new(position))
	model.Parent = workspace
	return model
end

local fakeKilled = Instance.new("BindableEvent")
local healthCtx = {
	Weapons = { defense = function() return nil end },
	Run = { hasModifier = function() return false end, act = function() return 1 end, threatActive = function() return false end },
	Inventory = Inventory,
	Fx = function() end,
}

try("health", function()
	Inventory.init({ Stats = PlayerStats })
	HealthService.init(healthCtx)
	local body = rig("TestBody", Vector3.new(0, 5, 0))
	Squad.addBot(body)
	-- An old class id still works: the Rifleman is the Gunslinger now.
	PlayerStats.setClass(body, "Rifleman")
	check(PlayerStats.classOf(body) == "Gunslinger", "the old Rifleman id should resolve to the Gunslinger")
	HealthService.setup(body, body, false)
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	check(humanoid.MaxHealth == 100, "Gunslinger max health should be 100, got " .. humanoid.MaxHealth)
	local state = HealthService.state(body) :: any
	state.InvulnerableUntil = 0
	HealthService.damage(body, 30, { Kind = "Claw", Limb = "LeftLeg" })
	check(math.abs(humanoid.Health - 70) < 0.01, "damage not applied: " .. humanoid.Health)
	check(body:GetAttribute("Limb_LeftLeg") == 40, "leg limb not damaged")
	HealthService.damage(body, 45, { Kind = "Claw", Limb = "LeftLeg", Bleed = 1 })
	check(body:GetAttribute("Frac_LeftLeg") == true, "leg should be fractured")
	check(body:GetAttribute("Bleed") == 1, "bleeding not applied")
	task.wait(0.6)
	check(humanoid.Health < 25, "bleeding should drain health")
	check(body:GetAttribute("SpeedMult") < 0.8, "fracture/bleed should slow")
	Inventory.add(body, "Bandage", 1)
	check(HealthService.beginUse(body, "Bandage"), "bandage should start")
	task.wait(2.2)
	check(body:GetAttribute("Bleed") == 0, "bandage should stop bleeding")
	check(Inventory.count(body, "Bandage") == 0, "bandage not consumed")
	HealthService.mendFracture(body)
	check(not body:GetAttribute("Frac_LeftLeg"), "splint/mend failed")
	-- Armour absorbs.
	HealthService.equipArmor(body, "HeavyVest")
	local before = humanoid.Health
	HealthService.damage(body, 10, { Kind = "Claw", Limb = "Torso" })
	check(math.abs((before - humanoid.Health) - 6) < 0.01, "heavy vest should take 40%")
	-- Down, revive, death.
	HealthService.damage(body, 500, { Kind = "Slam", Limb = "Torso" })
	check(body:GetAttribute("Downed") == true, "should be downed")
	local downedUntil = body:GetAttribute("DownedUntil")
	HealthService.damage(body, 5, { Kind = "Claw" })
	check(body:GetAttribute("DownedUntil") < downedUntil, "hits on a downed body should shorten the bleed-out")
	HealthService.revive(body, nil)
	check(not body:GetAttribute("Downed") and humanoid.Health == Config.Health.ReviveHealth, "revive failed")
	state.InvulnerableUntil = 0
	local old = Config.Health.DownedDuration
	Config.Health.DownedDuration = 0.3
	HealthService.damage(body, 500, { Kind = "Slam", Limb = "Torso" })
	task.wait(0.6)
	Config.Health.DownedDuration = old
	check(body:GetAttribute("Dead") == true, "bleeding out should kill")
	report.health = "ok"
	Squad.removeBot(body)
	body:Destroy()
end)

try("scrip and stats", function()
	local a, b, c = {}, {}, {}
	ScripService.add(a, 100)
	ScripService.add(b, 250)
	ScripService.add(c, 40)
	local ok, paid = ScripService.pool(a, { b, c }, 300)
	check(ok and paid[a] == 100 and paid[b] == 200 and ScripService.get(b) == 50, "pooled payment wrong")
	local notOk = ScripService.pool(a, { b, c }, 1000)
	check(not notOk, "a pool can't pay more than it has")
	local owner = {}
	PlayerStats.setClass(owner, "Breaker")
	check(PlayerStats.get(owner, "MaxHealth") == 40, "the Breaker's Brawn should add 40 max health")
	PlayerStats.addPerk(owner, "IronWill")
	PlayerStats.addPerk(owner, "SteadyHands")
	check(PlayerStats.get(owner, "MaxHealth") == 55 and math.abs(PlayerStats.get(owner, "Recoil") - 0.8) < 1e-6, "perk stats wrong")
	check(PlayerStats.starsUsed(owner) == 3, "stars used wrong")
	PlayerStats.addPerk(owner, "Bloodthirst")
	check(PlayerStats.hook(owner, "KillHeal") == 3, "perk hook missing")
	PlayerStats.addBuff(owner, "Test", { MoveSpeed = 1.5 }, 0.2)
	check(PlayerStats.get(owner, "MoveSpeed") == 1.5, "buff missing")
	task.wait(0.3)
	check(PlayerStats.get(owner, "MoveSpeed") == 1, "buff should expire")
end)

---------------------------------------------------------------------------------------------------
-- A whole run with stand-ins

local function testMap(): any
	local folder = Instance.new("Folder")
	folder.Name = "TestMap"
	folder.Parent = workspace
	local floor = Instance.new("Part")
	floor.Anchored = true
	floor.Size = Vector3.new(1200, 2, 1200)
	floor.Position = Vector3.new(0, -1, 0)
	floor.Parent = folder
	local sites = {}
	local names = { "Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot" }
	for i = 1, 6 do
		local position = Vector3.new(i * 140 - 420, 0, 0)
		local spawns = {}
		for k = 1, 10 do
			table.insert(spawns, position + Vector3.new(math.cos(k) * 90, 0, math.sin(k) * 90))
		end
		table.insert(sites, {
			Id = names[i],
			Name = names[i] .. " Site",
			Act = i,
			Beacon = CFrame.new(position),
			Radius = 50,
			Spawns = spawns,
			Pustules = if i == 6 then { position + Vector3.new(10, 0, 0), position + Vector3.new(-10, 0, 0), position + Vector3.new(0, 0, 10) } else nil,
		})
	end
	return {
		Folder = folder,
		CampaignId = "LowTide",
		DisplayName = "Test",
		PlayerSpawns = { CFrame.new(-420, 3, 20), CFrame.new(-415, 3, 20) },
		Sites = sites,
		SupplySites = { CFrame.new(0, 0, 60), CFrame.new(100, 0, 60) },
		Evac = { Radio = CFrame.new(400, 0, 40), LandingZone = Vector3.new(420, 0, 60), Radius = 20, Vehicle = "Chopper", Approach = { CFrame.new(420, 100, 400), CFrame.new(420, 2, 60) } },
		Notes = {},
		RoamSpawns = { Vector3.new(0, 0, 200), Vector3.new(200, 0, 200) },
		Bounds = { Min = Vector3.new(-600, -50, -600), Max = Vector3.new(600, 200, 600) },
		-- Real presets, so the run also drives the dusk-to-night lighting, the storm and the blackout.
		Lighting = {
			Start = require(Systems.StageLighting).Presets.LowTideDusk,
			End = require(Systems.StageLighting).Presets.LowTideNight,
		},
	}
end

try("run", function()
	local GameState = require(Systems.GameState)
	local BeaconService = require(Systems.BeaconService)
	local SupplyService = require(Systems.SupplyService)
	local StoryService = require(Systems.StoryService)
	local PerkService = require(Systems.PerkService)
	local AbilityService = require(Systems.AbilityService)
	local WeaponService = require(Systems.WeaponService)
	local RunDirector = require(Systems.RunDirector)
	-- Fast timings
	Run.WaveBreak = 0.2
	Run.FirstWaveDelay = 0.2
	Run.SupplyTime = 0.4
	Run.NeglectTime = 8
	Run.NeglectWarning = 2
	Run.FinalSurgeTime = 0.5
	Run.EvacBoardTime = 0.3
	Run.EvacArriveTime = 0.2
	Config.ResultsDuration = 0.5
	local map = testMap()
	local phases: { string } = {}
	local lastPhase = nil
	local waves = 0
	local quota = 0
	local stubInfected = {
		Killed = fakeKilled,
		init = function() end,
		setSite = function() end,
		startWave = function(spec)
			waves += 1
			quota = spec.Quota
		end,
		waveState = function()
			return quota, quota, 0
		end,
		stopWave = function() end,
		clearAll = function() end,
		setTrickle = function() end,
		spawn = function() return nil end,
		spawnStalker = function() end,
		removeStalker = function() end,
		damage = function() return false end,
		stun = function() end,
		mark = function() end,
		isInfected = function() return nil end,
	}
	local bossStarted = false
	local stubBoss = {
		start = function(_campaign, _site, callbacks)
			bossStarted = true
			task.delay(0.3, callbacks.OnDefeated)
		end,
		stop = function() end,
	}
	local member = rig("RunBot", Vector3.new(-420, 4, 10))
	local stubBots = {
		spawnAll = function() end,
		respawnDead = function() end,
		despawnAll = function() end,
	}
	local stubPlayers = {
		spawn = function() end,
		classOf = function() return "Gunslinger" end,
		kills = function() return 0 end,
		resetKills = function() end,
		despawn = function() end,
	}
	local evacArrived = false
	local stubEvac = {
		armRadio = function(_map, _cost, called)
			task.delay(0.2, called)
		end,
		arrive = function()
			evacArrived = true
		end,
		aboard = function()
			return { member }
		end,
		depart = function() end,
		reset = function() end,
	}
	local ctx: any = {
		Map = map,
		Squad = Squad,
		Stats = PlayerStats,
		Health = HealthService,
		Inventory = Inventory,
		Weapons = WeaponService,
		Abilities = AbilityService,
		Infected = stubInfected,
		Boss = stubBoss,
		Enemies = if okEnemies then Enemies else {},
		Scrip = ScripService,
		Perks = PerkService,
		Beacons = BeaconService,
		Supply = SupplyService,
		Story = StoryService,
		Evac = stubEvac,
		Run = RunDirector,
		RunConfig = Run,
		Players = stubPlayers,
		Bots = stubBots,
		Data = nil,
		Fx = function() end,
	}
	HealthService.init(ctx)
	ScripService.init(ctx)
	PerkService.init(ctx)
	BeaconService.init(ctx)
	SupplyService.init(ctx)
	StoryService.init(ctx)
	RunDirector.init(ctx)
	BeaconService.setup(map)
	StoryService.load("LowTide")
	RunDirector.configure("LowTide", "Survivor", {})
	RunDirector.AllowBotsOnly = true
	Squad.addBot(member)
	PlayerStats.setClass(member, "Rifleman")
	HealthService.setup(member, member, false)
	ScripService.add(member, 100000)
	-- Stand in for the squad powering each beacon as soon as it is armed.
	local powering = true
	local mostPerks = 0
	local hadSignature = false
	task.spawn(function()
		while powering do
			local site = BeaconService.armedSite()
			if site then
				task.wait(0.1)
				member:PivotTo(site.Beacon + Vector3.new(0, 4, 5))
				BeaconService.light(site.Id)
			end
			mostPerks = math.max(mostPerks, #PlayerStats.perks(member))
			hadSignature = hadSignature or PlayerStats.hasPerk(member, "Sig_Gunslinger")
			local phase = GameState.get("Phase")
			if phase ~= lastPhase then
				lastPhase = phase
				table.insert(phases, tostring(phase))
			end
			task.wait(0.05)
		end
	end)
	RunDirector.start(map)
	local deadline = os.clock() + 120
	while os.clock() < deadline and GameState.get("Result") == nil do
		task.wait(0.1)
	end
	powering = false
	report.runPhases = table.concat(phases, " > ")
	report.runResult = GameState.get("Result")
	report.runWaves = waves
	report.runActReached = RunDirector.act()
	check(GameState.get("Result") == "Victory", "the run should end in victory, got " .. tostring(GameState.get("Result")))
	check(RunDirector.act() == 6, "the run should reach act VI")
	check(bossStarted and evacArrived, "boss and evac should happen")
	check(waves >= 20, "expected at least 20 waves, got " .. waves)
	check(table.find(phases, "Supply") ~= nil, "a supply round should happen")
	-- (The results reset clears upgrades, so these were recorded during the run.)
	report.runMostPerks = mostPerks
	check(mostPerks >= 6, "the bot should have drafted upgrades, got " .. mostPerks)
	check(hadSignature, "signature upgrade missing at act V")
end)

report.passed = #failures == 0
report.failures = failures
return report
