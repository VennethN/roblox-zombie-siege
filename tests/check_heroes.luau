-- Real-server check of the six heroes' weapons and skills (docs/FANTASY.md, docs/DESIGN.md "Heroes"):
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id <match place> --timeout 300 tests/check_heroes.luau
-- Cloud test servers run no physics and have no players, so heroes are bot rigs (squad members owned by
-- their own models) and the Hollow are R15 dummies behind a stand-in infected service that records every
-- hit, stun, slow, mark and taunt. The remote handlers are driven through WeaponService.Internal the way a
-- client would call them. Covers: every hero's weapons (the bow's draw timed by the server and its arrows
-- dropping and piercing one, mana spent and refused, the charged bolt's burst, a shield blocking from the
-- front and parrying, the buster sword's cleave limits and the heavy's cleave and stagger, a healing bolt
-- on a squadmate, the pair reloaded by the pair, the crossbow's reload), both skills of every hero, bots
-- firing a bow along its drop, the downed weapons, and old class ids in saves and launch data.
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
local function round(x: number): number
	return math.floor(x * 100 + 0.5) / 100
end

local Classes = require(Shared.Config.Classes)
local Weapons = require(Shared.Config.Weapons)
local MatchLaunch = require(Shared.MatchLaunch)

local AssetLoader = require(Systems.AssetLoader)
local Squad = require(Systems.Squad)
local PlayerStats = require(Systems.PlayerStats)
local HealthService = require(Systems.HealthService)
local Inventory = require(Systems.Inventory)
local WeaponService = require(Systems.WeaponService)
local AbilityService = require(Systems.AbilityService)
local DataService = require(Systems.DataService)

local W = WeaponService.Internal

---------------------------------------------------------------------------------------------------
-- The arena: a floor, the Hollow as dummies, the heroes as bot rigs

AssetLoader.init()

local arena = Instance.new("Folder")
arena.Name = "HeroArena"
arena.Parent = workspace
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Anchored = true
floor.Size = Vector3.new(600, 2, 600)
floor.Position = Vector3.new(0, -1, 0)
floor.Parent = arena

local infectedFolder = workspace:FindFirstChild("Infected") or Instance.new("Folder")
infectedFolder.Name = "Infected"
infectedFolder.Parent = workspace

local function rig(name: string, position: Vector3, look: Vector3?): Model
	local model = Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	model.Name = name
	local at = position + Vector3.new(0, 3, 0)
	model:PivotTo(CFrame.lookAt(at, at + (look or Vector3.new(0, 0, -1))))
	return model
end

-- Every hit on a dummy, in order: { Model, Amount, Info }.
local hits: { { Model: Model, Amount: number, Info: any } } = {}
local stuns: { [Model]: number } = {}
local slows: { [Model]: { number } } = {}
local marks: { [Model]: number } = {}
local taunted: { [Model]: Model } = {}

local function dummy(name: string, position: Vector3): Model
	local model = rig(name, position)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = 5000
	humanoid.Health = 5000
	model:SetAttribute("Infected", true)
	model:SetAttribute("Kind", "Shambler")
	model.Parent = infectedFolder
	return model
end

local function clearDummies()
	for _, child in infectedFolder:GetChildren() do
		child:Destroy()
	end
	table.clear(hits)
	table.clear(stuns)
	table.clear(slows)
	table.clear(marks)
	table.clear(taunted)
end

local function damageTo(model: Model, kind: string?): number
	local total = 0
	for _, h in hits do
		if h.Model == model and (kind == nil or h.Info.Kind == kind) then
			total += h.Amount
		end
	end
	return total
end

local function isDummy(inst: Instance?): Model?
	local node = inst
	while node and node.Parent ~= infectedFolder do
		node = node.Parent
	end
	if node and node:IsA("Model") then
		local humanoid = node:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			return node
		end
	end
	return nil
end

local killed = Instance.new("BindableEvent")
local stubInfected = {
	Killed = killed,
	isInfected = isDummy,
	damage = function(model: Model, amount: number, info: any): boolean
		table.insert(hits, { Model = model, Amount = amount, Info = info or {} })
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = math.max(0, humanoid.Health - amount)
			return humanoid.Health <= 0
		end
		return false
	end,
	stun = function(model: Model, seconds: number)
		stuns[model] = math.max(stuns[model] or 0, seconds)
	end,
	slow = function(model: Model, multiplier: number, seconds: number)
		slows[model] = { multiplier, seconds }
	end,
	mark = function(model: Model, seconds: number)
		marks[model] = seconds
	end,
	taunt = function(model: Model, target: Model, _seconds: number)
		taunted[model] = target
	end,
	list = function(): { Model }
		return infectedFolder:GetChildren() :: any
	end,
}

local ctx: any = {
	Squad = Squad,
	Stats = PlayerStats,
	Health = HealthService,
	Inventory = Inventory,
	Weapons = WeaponService,
	Abilities = AbilityService,
	Infected = stubInfected,
	Run = {
		hasModifier = function()
			return false
		end,
		act = function()
			return 1
		end,
		threatActive = function()
			return false
		end,
	},
	Fx = function() end,
}
Inventory.init({ Stats = PlayerStats })
HealthService.init(ctx)
WeaponService.init(ctx)
AbilityService.init(ctx)

local heroes: { [string]: Model } = {}
local function hero(id: string, position: Vector3, look: Vector3?): Model
	local old = heroes[id]
	if old then
		Squad.removeBot(old)
		WeaponService.remove(old)
		old:Destroy()
	end
	local model = rig("Hero_" .. id, position, look)
	model:SetAttribute("Bot", true)
	model:SetAttribute("InRun", true)
	model:SetAttribute("Class", id)
	model.Parent = arena
	Squad.addBot(model)
	PlayerStats.setClass(model, id)
	HealthService.setup(model, model, false)
	local state = HealthService.state(model) :: any
	state.InvulnerableUntil = 0
	WeaponService.equipLoadout(model, model, id, nil)
	AbilityService.resetCooldowns(model)
	local l = W.loadout(model)
	l.ReadyAt = 0
	heroes[id] = model
	return model
end

local function head(model: Model): Vector3
	return (model:FindFirstChild("Head") :: BasePart).Position
end
local function torso(model: Model): BasePart
	return model:FindFirstChild("UpperTorso") :: BasePart
end

local shotId = 0
local function shoot(owner: Model, slot: number, at: Vector3, extra: { [string]: any }?): number
	shotId += 1
	local origin = head(owner)
	local shot = { Id = shotId, Origin = origin, Direction = (at - origin).Unit, Seed = shotId }
	for key, value in extra or {} do
		(shot :: any)[key] = value
	end
	W.fire(owner, slot, { shot })
	return shotId
end
local function report_hit(owner: Model, id: number, part: BasePart, position: Vector3?)
	W.hit(owner, { { Id = id, Pellet = 1, Part = part, Position = position or part.Position } })
end

---------------------------------------------------------------------------------------------------
-- Configs: every hero's kit and skills exist, old ids resolve

try("roster", function()
	check(#Classes.Order == 6, "six heroes expected")
	for _, id in Classes.Order do
		local class = Classes.get(id)
		check(class ~= nil and class.Id == id, "hero missing: " .. id)
		if class then
			check(Weapons.get(class.Primary) ~= nil and Weapons.get(class.AltPrimary) ~= nil and Weapons.get(class.Signature) ~= nil, id .. " weapons missing")
			check(class.Kit == "Kit_" .. id, id .. " kit name wrong")
		end
	end
	for old, new in Classes.Legacy do
		local class = Classes.get(old)
		check(class ~= nil and class.Id == new, "old id " .. old .. " should give " .. new)
	end
	check(Classes.get("Wizard") == nil, "an unknown id must not resolve")
	local downed = {}
	for _, id in Classes.Order do
		local class = Classes.get(id) :: any
		downed[id] = Weapons.downedSlot({ class.Primary, class.Sidearm, class.Melee })
	end
	report.downedSlots = downed
	check(downed.Cleric == 1 and downed.Gunslinger == 1 and downed.Breaker == 2 and downed.Ranger == 2, "downed weapons wrong")
	-- Hero weapon templates with their markers (stand-ins until uploaded).
	local sources = {}
	for _, name in { "Hero_BusterSword", "Hero_Longbow", "Hero_Arrow", "Hero_RuneStaff", "Hero_ArmingSword", "Hero_KiteShield", "Hero_Mace", "Hero_HandCrossbow", "Hero_Flintlock", "Hero_HuntingKnife" } do
		check(AssetLoader.has(name), name .. " has no template")
		sources[name] = AssetLoader.source(name)
	end
	report.heroModels = sources
	local bow = AssetLoader.clone("Hero_Longbow")
	check(bow:FindFirstChild("String", true) ~= nil, "the longbow has no String")
	local motor = bow:FindFirstChild("String", true)
	check(bow:FindFirstChild("Sight", true) ~= nil and bow:FindFirstChild("Muzzle", true) ~= nil, "the longbow lacks markers")
	report.bowStringMoves = motor ~= nil and bow.PrimaryPart ~= nil and bow.PrimaryPart:FindFirstChild("String") ~= nil
	bow:Destroy()
end)

try("legacy saves and launch data", function()
	local profile = DataService.reconcile({
		Version = 2,
		Classes = { Vanguard = { XP = 5000 }, Scout = { XP = 1200 }, Medic = { XP = 300 } },
		Loadout = { Vanguard = "Warden12", Scout = "L308" },
	})
	check(profile.Classes.Breaker.XP == 5000 and profile.Classes.Ranger.XP == 1200 and profile.Classes.Cleric.XP == 300, "old class XP should move to the heroes")
	check(profile.Loadout.Breaker == "Ironbreaker", "an old alternative choice should become the hero's alternative")
	check(profile.Loadout.Ranger == nil, "an old default choice should leave the hero's own weapon")
	check(profile.Version == 3, "migrated profiles are version 3")
	local launch = MatchLaunch.decode(MatchLaunch.encode({ SquadId = "t", HostUserId = 1, Members = { 1, 2 }, Classes = { ["1"] = "Medic", ["2"] = "Knight" } }))
	check(launch ~= nil and launch.Classes["1"] == "Cleric" and launch.Classes["2"] == "Knight", "launch data should carry heroes (old ids as heroes)")
end)

---------------------------------------------------------------------------------------------------
-- The Ranger: the draw, the arrow's drop and pierce, the quiver

try("bow", function()
	clearDummies()
	local ranger = hero("Ranger", Vector3.new(0, 0, 0))
	local l = W.loadout(ranger)
	local bow = Weapons.get("Longbow") :: any
	local quiver = l.Mag[1]
	check(quiver == bow.Quiver, "the quiver should start full, got " .. tostring(quiver))
	local near = dummy("Near", Vector3.new(0, 0, -30))
	-- No draw, no arrow.
	local id = shoot(ranger, 1, torso(near).Position, { Draw = 1 })
	check(l.Shots[id] == nil and l.Mag[1] == quiver, "an arrow loosed without a draw should not fly")
	-- A full draw: full damage.
	W.draw(ranger, true)
	task.wait(bow.Draw.Time + 0.1)
	id = shoot(ranger, 1, torso(near).Position, { Draw = 1 })
	check(l.Shots[id] ~= nil, "a full draw should loose an arrow")
	check(l.Mag[1] == quiver - 1, "an arrow should leave the quiver")
	report_hit(ranger, id, torso(near))
	local full = damageTo(near)
	report.bowFullDraw = round(full)
	check(math.abs(full - bow.Damage) < 1, string.format("a full draw should deal %d, dealt %.1f", bow.Damage, full))
	-- A quick release, claimed as full: the server's clock scales it down.
	task.wait(bow.Draw.Nock + 0.1)
	W.draw(ranger, true)
	task.wait(0.2)
	id = shoot(ranger, 1, torso(near).Position, { Draw = 1 })
	local shot = l.Shots[id]
	check(shot ~= nil, "a light draw past the minimum should still loose")
	if shot then
		report.bowQuickRelease = { Damage = round(shot.DamageScale), Speed = round(shot.Velocity) }
		check(shot.DamageScale < 0.6 and shot.Velocity < bow.Velocity * 0.75, "a quick release must not count as a full draw")
	end
	-- Too light a draw: nothing.
	task.wait(bow.Draw.Nock + 0.1)
	W.draw(ranger, true)
	id = shoot(ranger, 1, torso(near).Position, { Draw = 1 })
	check(l.Shots[id] == nil, "a release before the minimum draw should not loose")
	-- Drop: a far hit below the straight line by the arrow's drop is accepted; one far off it isn't.
	clearDummies()
	local far = dummy("Far", Vector3.new(0, 0, -150))
	task.wait(bow.Draw.Nock + 0.1)
	W.draw(ranger, true)
	task.wait(bow.Draw.Time + 0.1)
	local aimAt = torso(far).Position
	id = shoot(ranger, 1, aimAt, { Draw = 1 })
	local flight = 150 / bow.Velocity
	local dropped = aimAt - Vector3.new(0, 0.5 * bow.Drop * flight * flight, 0)
	report.bowDropAt150 = round(0.5 * bow.Drop * flight * flight)
	task.wait(flight)
	report_hit(ranger, id, torso(far), dropped)
	check(damageTo(far) > 0, "an arrow hit on its dropped path should count")
	clearDummies()
	far = dummy("Far2", Vector3.new(0, 0, -150))
	task.wait(bow.Draw.Nock + 0.1)
	W.draw(ranger, true)
	task.wait(bow.Draw.Time + 0.1)
	id = shoot(ranger, 1, torso(far).Position, { Draw = 1 })
	task.wait(flight)
	report_hit(ranger, id, torso(far), torso(far).Position + Vector3.new(14, 0, 0))
	check(damageTo(far) == 0, "a hit far off the arrow's path should be refused")
	-- Pierce one: two in a file are hit, a third is not.
	clearDummies()
	local a = dummy("FileA", Vector3.new(0, 0, -20))
	local b = dummy("FileB", Vector3.new(0, 0, -24))
	local c = dummy("FileC", Vector3.new(0, 0, -28))
	task.wait(bow.Draw.Nock + 0.1)
	W.draw(ranger, true)
	task.wait(bow.Draw.Time + 0.1)
	id = shoot(ranger, 1, torso(c).Position, { Draw = 1 })
	W.hit(ranger, {
		{ Id = id, Pellet = 1, Part = torso(a), Position = torso(a).Position },
		{ Id = id, Pellet = 1, Part = torso(b), Position = torso(b).Position },
		{ Id = id, Pellet = 1, Part = torso(c), Position = torso(c).Position },
	})
	report.bowPierce = { round(damageTo(a)), round(damageTo(b)), round(damageTo(c)) }
	check(damageTo(a) > 0 and damageTo(b) > 0 and damageTo(c) == 0, "an arrow should pierce one and stop at the second")
	check(damageTo(b) < damageTo(a), "the pierced arrow should hit softer")
	-- A bot looses along the drop and hits.
	clearDummies()
	local target = dummy("BotTarget", Vector3.new(0, 0, -90))
	local loosed = 0
	for _ = 1, 4 do
		l.NextShot = 0
		if WeaponService.botFire(ranger, torso(target).Position) then
			loosed += 1
		end
		task.wait(90 / bow.Velocity + 0.3)
		if damageTo(target) > 0 then
			break
		end
	end
	report.botArrow = { Damage = round(damageTo(target)), Loosed = loosed }
	check(loosed > 0, "a bot ranger should loose")
	check(damageTo(target) > 0, "a bot's arrow should land on a target 90 studs off")
	-- The quiver refills at a cache.
	WeaponService.refill(ranger, 1)
	check(l.Mag[1] == quiver, "a refill should fill the quiver")
end)

---------------------------------------------------------------------------------------------------
-- The Arcanist: mana, refusal, regen, the charged bolt

try("staff", function()
	clearDummies()
	local arcanist = hero("Arcanist", Vector3.new(40, 0, 0))
	local l = W.loadout(arcanist)
	local staff = Weapons.get("RuneStaff") :: any
	local mana, max = WeaponService.manaOf(arcanist)
	check(mana ~= nil and max == staff.Mana.Max, "the staff should start with a full well")
	local target = dummy("Bolted", Vector3.new(40, 0, -25))
	local id = shoot(arcanist, 1, torso(target).Position)
	check(l.Shots[id] ~= nil, "a bolt should fly with mana")
	local after = W.manaAt(arcanist) :: number
	report.manaAfterBolt = round(after)
	check(after < (mana :: number) - staff.Mana.Cost + 0.5, "a bolt should cost mana")
	report_hit(arcanist, id, torso(target))
	check(math.abs(damageTo(target) - staff.Damage) < 1, "a bolt should deal its damage")
	-- Empty: refused.
	local t = workspace:GetServerTimeNow()
	l.Mana.Value = 1
	l.Mana.Stamp = t
	l.Mana.LastCast = t
	id = shoot(arcanist, 1, torso(target).Position)
	check(l.Shots[id] == nil, "a bolt without the mana for it should be refused")
	-- It refills (Arcane Well: faster).
	task.wait(1.2)
	local refilled = W.manaAt(arcanist) :: number
	report.manaAfterRefill = round(refilled)
	check(refilled > 15, "mana should refill, got " .. refilled)
	id = shoot(arcanist, 1, torso(target).Position)
	check(l.Shots[id] ~= nil, "a bolt should fly again once mana is back")
	-- The charged bolt: too short a charge fizzles; a full charge bursts on the target.
	l.Mana.Value = max
	l.Mana.Stamp = workspace:GetServerTimeNow()
	clearDummies()
	local struck = dummy("Struck", Vector3.new(40, 0, -20))
	local beside = dummy("Beside", Vector3.new(44, 0, -21))
	local farAway = dummy("FarAway", Vector3.new(40, 0, -60))
	W.draw(arcanist, true)
	task.wait(0.2)
	shoot(arcanist, 1, torso(struck).Position, { Heavy = true })
	task.wait(0.4)
	check(#hits == 0, "a charged bolt fired too soon should fizzle")
	W.draw(arcanist, true)
	task.wait(staff.Charge.Time + 0.05)
	local beforeCharge = W.manaAt(arcanist) :: number
	shoot(arcanist, 1, torso(struck).Position, { Heavy = true })
	local afterCharge = W.manaAt(arcanist) :: number
	task.wait(0.6)
	report.chargedBolt = { Direct = round(damageTo(struck, "Bullet")), Burst = round(damageTo(struck, "Explosion")), Beside = round(damageTo(beside)), Far = round(damageTo(farAway)) }
	check(damageTo(struck, "Bullet") > 0 and damageTo(struck, "Explosion") > 0, "the charged bolt should strike and burst")
	check(damageTo(beside) > 0 and damageTo(farAway) == 0, "the burst should reach close by and not far")
	report.chargeCost = round(beforeCharge - afterCharge)
	check(beforeCharge - afterCharge > staff.Charge.Cost - 1, "the charged bolt should cost its mana")
end)

---------------------------------------------------------------------------------------------------
-- The Knight: the shield blocks from the front, parries, bashes

try("shield", function()
	clearDummies()
	local knight = hero("Knight", Vector3.new(80, 0, 0), Vector3.new(0, 0, -1))
	local humanoid = knight:FindFirstChildOfClass("Humanoid") :: Humanoid
	local front = dummy("Front", Vector3.new(80, 0, -4))
	local behind = dummy("Behind", Vector3.new(80, 0, 4))
	local sword = Weapons.get("ArmingSword") :: any
	W.block(knight, true)
	-- The parry window first: nothing gets through.
	local before = humanoid.Health
	local result = HealthService.damage(knight, 40, { Kind = "Claw", Source = front })
	check(result == "Parried" and humanoid.Health == before, "a hit just after raising the shield should be parried, got " .. tostring(result))
	task.wait(sword.Shield.Parry + 0.1)
	before = humanoid.Health
	result = HealthService.damage(knight, 40, { Kind = "Claw", Source = front })
	local taken = before - humanoid.Health
	report.shieldFront = { Result = result, Taken = round(taken) }
	check(result == "Blocked" and taken < 40 * 0.2, "the shield should stop most of a claw from the front")
	before = humanoid.Health
	result = HealthService.damage(knight, 20, { Kind = "Spit", Source = front })
	check(result == "Blocked" and before - humanoid.Health < 20 * 0.2, "the shield should stop spit from the front")
	before = humanoid.Health
	result = HealthService.damage(knight, 40, { Kind = "Claw", Source = behind })
	report.shieldBehind = { Result = result, Taken = round(before - humanoid.Health) }
	check(result == "Hit" and before - humanoid.Health > 25, "a claw from behind should get round the shield")
	-- A blade (the Breaker's) only stops claws, bites and lunges.
	local breaker = hero("Breaker", Vector3.new(80, 0, 20), Vector3.new(0, 0, -1))
	local bh = breaker:FindFirstChildOfClass("Humanoid") :: Humanoid
	local bfront = dummy("BreakerFront", Vector3.new(80, 0, 16))
	W.block(breaker, true)
	task.wait(0.35)
	before = bh.Health
	result = HealthService.damage(breaker, 20, { Kind = "Spit", Source = bfront })
	check(result == "Hit", "a blade should not stop spit")
	result = HealthService.damage(breaker, 20, { Kind = "Claw", Source = bfront })
	check(result == "Blocked", "a blade should block a claw")
	W.block(breaker, false)
	-- The bash (heavy): staggers and throws back the ones in front.
	W.block(knight, false)
	clearDummies()
	local bashed = dummy("Bashed", Vector3.new(80, 0, -4))
	W.melee(knight, "Heavy", Vector3.new(0, 0, -1))
	task.wait(sword.Heavy.Impact + 0.15)
	report.bash = { Damage = round(damageTo(bashed)), Stagger = (hits[1] and hits[1].Info.Stagger) or 0 }
	check(damageTo(bashed) > 0 and (hits[1] and (hits[1].Info.Stagger or 0) >= sword.Heavy.Stagger), "the shield bash should hurt and stagger")
end)

---------------------------------------------------------------------------------------------------
-- The Breaker: cleave limits, the heavy's cleave and stagger

try("cleave", function()
	clearDummies()
	local breaker = hero("Breaker", Vector3.new(120, 0, 0), Vector3.new(0, 0, -1))
	local sword = Weapons.get("BusterSword") :: any
	local ring = {}
	for i = 1, 6 do
		local angle = math.rad(-50 + (i - 1) * 20)
		table.insert(ring, dummy("Ring" .. i, Vector3.new(120 + math.sin(angle) * 5, 0, -math.cos(angle) * 5)))
	end
	W.melee(breaker, "Light", Vector3.new(0, 0, -1))
	task.wait(sword.Light.Impact + 0.15)
	local struck = 0
	for _, model in ring do
		if damageTo(model) > 0 then
			struck += 1
		end
	end
	report.lightCleave = struck
	check(struck == sword.Light.Targets, string.format("a light swing should cleave %d, hit %d", sword.Light.Targets, struck))
	-- The heavy: Brawn lets it go through everything in its arc; it staggers.
	clearDummies()
	local file = {}
	for i = 1, 5 do
		table.insert(file, dummy("File" .. i, Vector3.new(120, 0, -2 - i * 1.4)))
	end
	task.wait(sword.Light.Time)
	W.melee(breaker, "Heavy", Vector3.new(0, 0, -1))
	task.wait(sword.Heavy.Impact + 0.15)
	struck = 0
	local stagger = 0
	for _, model in file do
		if damageTo(model) > 0 then
			struck += 1
		end
	end
	for _, h in hits do
		stagger = math.max(stagger, h.Info.Stagger or 0)
	end
	report.heavyCleave = { Hit = struck, Stagger = stagger }
	check(struck == 5 and struck > sword.Heavy.Targets, "the Breaker's heavy should cleave through all five in its arc, hit " .. struck)
	check(stagger >= sword.Heavy.Stagger, "the heavy should stagger")
	-- Without Brawn (another hero holding it) the heavy stops at its Targets.
	local plain = hero("Knight", Vector3.new(160, 0, 0), Vector3.new(0, 0, -1))
	local pl = W.loadout(plain)
	pl.Slots[1] = "BusterSword"
	clearDummies()
	local file2 = {}
	for i = 1, 5 do
		table.insert(file2, dummy("Plain" .. i, Vector3.new(160, 0, -2 - i * 1.4)))
	end
	W.melee(plain, "Heavy", Vector3.new(0, 0, -1))
	task.wait(sword.Heavy.Impact + 0.15)
	struck = 0
	for _, model in file2 do
		if damageTo(model) > 0 then
			struck += 1
		end
	end
	check(struck == sword.Heavy.Targets, "a heavy without the cleave should stop at its targets, hit " .. struck)
end)

---------------------------------------------------------------------------------------------------
-- The Cleric: a healing bolt, the crossbow's reload; the Gunslinger's pair

try("crossbow and pistols", function()
	clearDummies()
	local cleric = hero("Cleric", Vector3.new(200, 0, 0), Vector3.new(0, 0, -1))
	local mate = hero("Breaker", Vector3.new(200, 0, -20))
	local mh = mate:FindFirstChildOfClass("Humanoid") :: Humanoid
	mh.Health = 50
	local l = W.loadout(cleric)
	local crossbow = Weapons.get("HandCrossbow") :: any
	local id = shoot(cleric, 1, torso(mate).Position)
	check(l.Mag[1] == 0, "the crossbow holds one bolt")
	report_hit(cleric, id, torso(mate))
	report.healBolt = round(mh.Health - 50)
	check(math.abs(mh.Health - 50 - crossbow.HealAllies) < 0.5, "a bolt into a squadmate should heal them " .. crossbow.HealAllies)
	WeaponService.reload(cleric)
	check(l.Reloading ~= nil, "the crossbow should reload")
	task.wait(crossbow.Reload.Empty + 0.15)
	check(l.Mag[1] == 1 and l.Reserve[1] == crossbow.Reserve - 1, "the crossbow should hold one bolt after reloading")
	-- The Gunslinger: two shots, then a reload by the pair (never three).
	local gun = hero("Gunslinger", Vector3.new(240, 0, 0), Vector3.new(0, 0, -1))
	local gl = W.loadout(gun)
	local pair = Weapons.get("TwinFlintlocks") :: any
	local target = dummy("Shot", Vector3.new(240, 0, -15))
	shoot(gun, 1, torso(target).Position)
	check(gl.Mag[1] == 1, "the first pistol fired")
	WeaponService.reload(gun)
	task.wait(pair.Reload.Tactical / 1.25 + 0.15)
	check(gl.Mag[1] == 2, "a reload by the pair should leave two, got " .. tostring(gl.Mag[1]))
	task.wait(0.2)
	shoot(gun, 1, torso(target).Position)
	task.wait(60 / pair.RPM + 0.05)
	shoot(gun, 1, torso(target).Position)
	check(gl.Mag[1] == 0, "both pistols fired")
end)

---------------------------------------------------------------------------------------------------
-- Skills

local function use(owner: Model, slot: string, origin: Vector3?, direction: Vector3?)
	AbilityService.resetCooldowns(owner)
	AbilityService.use(owner, slot, origin, direction)
end

try("Breaker skills", function()
	clearDummies()
	local breaker = hero("Breaker", Vector3.new(0, 0, 100), Vector3.new(0, 0, -1))
	local ahead = dummy("Ahead", Vector3.new(0, 0, 85))
	local farAhead = dummy("FarAhead", Vector3.new(0, 0, 78))
	local aside = dummy("Aside", Vector3.new(12, 0, 92))
	use(breaker, "Q")
	task.wait(0.8)
	report.earthsplitter = { Ahead = round(damageTo(ahead)), FarAhead = round(damageTo(farAhead)), Aside = round(damageTo(aside)) }
	check(damageTo(ahead) > 0 and damageTo(farAhead) > 0 and stuns[ahead] ~= nil, "Earthsplitter should run its line ahead and stagger")
	check(damageTo(aside) == 0, "Earthsplitter should miss what is off its line")
	-- Unbreakable: half damage, unmoved, the Hollow near turn on you.
	clearDummies()
	local near = dummy("Near", Vector3.new(5, 0, 100))
	use(breaker, "F")
	check(PlayerStats.get(breaker, "DamageTaken") == 0.5 and PlayerStats.get(breaker, "Unstoppable") > 0, "Unbreakable should halve damage and steady you")
	check(taunted[near] == breaker, "Unbreakable should turn the Hollow near you on you")
	local humanoid = breaker:FindFirstChildOfClass("Humanoid") :: Humanoid
	local before = humanoid.Health
	local root = breaker:FindFirstChild("HumanoidRootPart") :: BasePart
	local velocity = root.AssemblyLinearVelocity
	HealthService.damage(breaker, 30, { Kind = "Slam", Knockback = Vector3.new(0, 40, 60) })
	report.unbreakableTaken = round(before - humanoid.Health)
	check(math.abs((before - humanoid.Health) - 15) < 0.5, "Unbreakable should take half of a slam")
	check((root.AssemblyLinearVelocity - velocity).Magnitude < 1, "Unbreakable should not be knocked back")
end)

try("Ranger skills", function()
	clearDummies()
	local ranger = hero("Ranger", Vector3.new(60, 0, 100), Vector3.new(0, 0, -1))
	local under = dummy("Under", Vector3.new(60, 0, 70))
	local edge = dummy("Edge", Vector3.new(66, 0, 70))
	local outside = dummy("Outside", Vector3.new(60, 0, 40))
	local eye = head(ranger)
	use(ranger, "Q", eye, (torso(under).Position - eye).Unit)
	task.wait(0.6 + 3.3)
	report.volley = { Under = round(damageTo(under)), Edge = round(damageTo(edge)), Outside = round(damageTo(outside)) }
	check(damageTo(under) > 60 and damageTo(edge) > 0, "the volley should rain on the marked spot")
	check(damageTo(outside) == 0, "the volley should not reach outside its spot")
	-- Snare: set at your feet, it springs on what steps in.
	clearDummies()
	use(ranger, "F")
	local mines = AbilityService.Internal.state().Mines[ranger]
	local snare = mines and mines[1]
	check(snare ~= nil and snare.Name == "Snare", "a snare should be set")
	if snare then
		task.wait(1.1)
		local caught = dummy("Caught", snare:GetPivot().Position + Vector3.new(0, 0, -1))
		task.wait(0.6)
		report.snare = { Damage = round(damageTo(caught)), Slow = slows[caught] }
		check(damageTo(caught) > 0 and slows[caught] ~= nil and slows[caught][1] == 0, "the snare should wound and hold what steps in")
		local first = damageTo(caught)
		task.wait(1)
		check(damageTo(caught) > first, "a snared Hollow should keep bleeding")
		check(snare.Parent == nil, "a sprung snare is gone")
	end
end)

try("Knight skills", function()
	clearDummies()
	local knight = hero("Knight", Vector3.new(120, 0, 100), Vector3.new(0, 0, -1))
	local root = knight:FindFirstChild("HumanoidRootPart") :: BasePart
	local start = root.Position
	local inPath = dummy("InPath", Vector3.new(120, 0, 90))
	local offPath = dummy("OffPath", Vector3.new(132, 0, 90))
	use(knight, "Q")
	task.wait(0.6)
	local moved = (root.Position - start).Magnitude
	report.shieldCharge = { Moved = round(moved), Hit = round(damageTo(inPath)), Off = round(damageTo(offPath)) }
	check(damageTo(inPath) > 0 and stuns[inPath] ~= nil, "the shield charge should knock aside what is in its path")
	check(damageTo(offPath) == 0, "the shield charge should miss what is off its path")
	check(moved > 10, "the charge should carry the Knight forward, moved " .. moved)
	-- Rally banner: allies near it take less harm.
	local mate = hero("Arcanist", root.Position + Vector3.new(4, -3, 0))
	use(knight, "F")
	task.wait(0.5)
	check(#AbilityService.Internal.state().Banners >= 1, "a banner should be planted")
	report.bannerResist = PlayerStats.get(mate, "DamageTaken")
	check(PlayerStats.get(mate, "DamageTaken") < 0.8, "an ally by the banner should resist harm")
end)

try("Arcanist skills", function()
	clearDummies()
	local arcanist = hero("Arcanist", Vector3.new(180, 0, 100), Vector3.new(0, 0, -1))
	local hit = dummy("Fireballed", Vector3.new(180, 0, 75))
	local splash = dummy("Splashed", Vector3.new(185, 0, 76))
	local eye = head(arcanist)
	use(arcanist, "Q", eye, (torso(hit).Position - eye).Unit)
	task.wait(0.8)
	report.fireball = { Hit = round(damageTo(hit)), Splash = round(damageTo(splash)), Fires = #AbilityService.Internal.state().Fires }
	check(damageTo(hit, "Explosion") > 0 and damageTo(splash, "Explosion") > 0, "the fireball should burst on the Hollow")
	check(#AbilityService.Internal.state().Fires >= 1, "the fireball should leave the ground burning")
	-- Frost nova.
	clearDummies()
	local close = dummy("Chilled", Vector3.new(185, 0, 100))
	local far = dummy("Unchilled", Vector3.new(205, 0, 100))
	use(arcanist, "F")
	report.frostNova = { Close = round(damageTo(close)), Slow = slows[close], Far = round(damageTo(far)) }
	check(damageTo(close) > 0 and slows[close] ~= nil and slows[close][1] < 1 and stuns[close] ~= nil, "frost nova should chill, slow and stop what is near")
	check(damageTo(far) == 0 and slows[far] == nil, "frost nova should not reach past its ring")
end)

try("Cleric skills", function()
	clearDummies()
	local cleric = hero("Cleric", Vector3.new(240, 0, 100), Vector3.new(0, 0, -1))
	local mate = hero("Gunslinger", Vector3.new(240, 0, 92))
	local mh = mate:FindFirstChildOfClass("Humanoid") :: Humanoid
	mh.Health = 40
	local mateRoot = mate:FindFirstChild("HumanoidRootPart") :: BasePart
	-- Mending light dropped at the mate's feet.
	use(cleric, "Q", mateRoot.Position + Vector3.new(0, 4, 0), Vector3.new(0, -1, 0))
	task.wait(2.5)
	report.mendingLight = round(mh.Health - 40)
	check(mh.Health > 50, "mending light should heal the squadmate it lands by")
	-- Sanctuary: heals and speeds revives near it.
	mh.Health = 40
	local cleric2 = hero("Cleric", Vector3.new(240, 0, 95), Vector3.new(0, 0, -1))
	use(cleric2, "F")
	task.wait(1.2)
	report.sanctuary = { Healed = round(mh.Health - 40), ReviveSpeed = PlayerStats.get(mate, "ReviveSpeed") }
	check(#AbilityService.Internal.state().Stations >= 1, "a sanctuary should stand")
	check(mh.Health > 41, "the sanctuary should heal")
	check(PlayerStats.get(mate, "ReviveSpeed") >= 2, "the sanctuary should speed revives near it")
end)

try("Gunslinger skills", function()
	clearDummies()
	local gun = hero("Gunslinger", Vector3.new(0, 0, 200), Vector3.new(0, 0, -1))
	use(gun, "F")
	report.quickdraw = { FireRate = PlayerStats.get(gun, "FireRate"), ReloadSpeed = PlayerStats.get(gun, "ReloadSpeed") }
	check(PlayerStats.get(gun, "FireRate") > 1.5 and PlayerStats.get(gun, "ReloadSpeed") > 2.5, "Quickdraw should speed firing and reloads")
	local pack = dummy("Packed", Vector3.new(0, 0, 186))
	local eye = head(gun)
	use(gun, "Q", eye, (torso(pack).Position - eye).Unit)
	task.wait(3)
	report.powderBomb = round(damageTo(pack, "Explosion"))
	check(damageTo(pack, "Explosion") > 0, "the powder bomb should burst on the pack")
end)

-- Clean up
for _, model in heroes do
	model:Destroy()
end
clearDummies()
arena:Destroy()

report.passed = #failures == 0
report.failures = failures
return report
