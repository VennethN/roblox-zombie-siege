-- Smoke test for the Medic, Marksman and Juggernaut classes on a real Roblox server:
--   python3 tools/run_luau.py --universe-id <u> --place-id <match place> --timeout 300 tests/smoke_classes.luau
-- Like smoke_match.luau it starts the systems itself (no match loop, no physics) and drives bots of each
-- class through their weapons and abilities: piercing shots, marking, mines, heal canister, med station,
-- revive pulse, barrier wall, ground pound and siege mode. Returns a report and any warnings or errors.
local LogService = game:GetService("LogService")
local ServerScriptService = game:GetService("ServerScriptService")

local report: { [string]: any } = {}
local failures: { string } = {}
local function check(ok: boolean, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local ctx = require(Systems.Bootstrap).start({ StartLoop = false, Stage = "Outpost" })
local GameState = require(Systems.GameState)

GameState.setPhase("Wave")
ctx.Bots.Paused = true
local medic = ctx.Bots.add("Medic")
local marksman = ctx.Bots.add("Marksman")
local juggernaut = ctx.Bots.add("Juggernaut")
local all = { medic, marksman, juggernaut }
for index, bot in all do
	local height = (bot.Root :: BasePart).Position.Y
	bot.Model:PivotTo(CFrame.new(-60 + (index - 1) * 60, height, 40))
end
task.wait(0.5)

-- Weapons and guns.
local weapons = {}
for _, bot in all do
	local names = {}
	for _, child in (bot.Model :: Model):GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Weapon") then
			table.insert(names, child:GetAttribute("Weapon"))
		end
	end
	weapons[bot.HeroName] = table.concat(names, ",")
	check(#names == 1, bot.HeroName .. " bot has " .. #names .. " weapons")
	check(bot.Model:GetAttribute("MaxAmmo") ~= nil, bot.HeroName .. " bot has no magazine")
end
report.weapons = weapons

-- Armour sets and the cannon's spinning barrels.
local armor = {}
for _, bot in all do
	local set = (bot.Model :: Model):FindFirstChild("Armor")
	local count = 0
	if set then
		for _, part in set:GetDescendants() do
			if part:IsA("BasePart") then
				count += 1
			end
		end
	end
	armor[bot.HeroName] = count
	check(count >= 8, bot.HeroName .. " bot wears " .. count .. " armour pieces")
end
report.armorPieces = armor
local barrelMotor = (juggernaut.Model :: Model):FindFirstChild("BarrelSpin", true)
report.barrelMotor = barrelMotor ~= nil and barrelMotor:IsA("Motor6D")
check(report.barrelMotor, "the rotary cannon's barrels have no spin motor")
local models = {}
for _, name in { "PulseSMG", "RailRifle", "RotaryCannon", "MedCanister", "MedStation", "ShockMine", "BarrierWall", "Armor_Medic", "Armor_Marksman", "Armor_Juggernaut" } do
	models[name] = ctx.Assets.source(name)
	check(models[name] == "uploaded", name .. " did not load from its upload (" .. tostring(models[name]) .. ")")
end
report.models = models

local function zombieAt(position: Vector3, typeName: string?): any
	local entry = ctx.Zombies.spawn(typeName or "Walker", 1, 1)
	entry.Model:PivotTo(CFrame.new(position))
	entry.Humanoid.WalkSpeed = 0
	return entry
end
local function inFront(bot: any, distance: number): Vector3
	local root = bot.Root :: BasePart
	return (root.CFrame * CFrame.new(0, 0, -distance)).Position
end
local function hurt(bot: any, amount: number)
	bot.Humanoid.Health = math.max(1, bot.Humanoid.Health - amount)
end

-- Marksman: one rail-rifle shot passes through a line of three zombies.
local line = { zombieAt(inFront(marksman, 14)), zombieAt(inFront(marksman, 19)), zombieAt(inFront(marksman, 24)) }
local lineBefore = {}
for i, entry in line do
	lineBefore[i] = entry.Humanoid.Health
end
local fired = ctx.Combat.primary(marksman.Actor, line[3].Root.Position, nil, { Ads = true })
task.wait(0.3)
local pierced = 0
for i, entry in line do
	if entry.Dead or entry.Humanoid.Health < lineBefore[i] then
		pierced += 1
	end
end
report.pierce = { Fired = fired, ZombiesHit = pierced }
check(fired and pierced == 3, "the rail rifle shot hit " .. pierced .. " of 3 zombies in a line")

-- Marksman E: Recon Pulse marks zombies, and marked zombies take 30% more damage.
local markTarget = zombieAt(inFront(marksman, 30))
task.wait(0.8)
local marked = ctx.Combat.ability(marksman.Actor, "E", nil)
task.wait(0.6)
local markBefore = markTarget.Humanoid.Health
local dealt = ctx.Zombies.damage(markTarget, 10, nil, nil, false)
report.mark = { Used = marked, Attribute = markTarget.Model:GetAttribute("MarkedUntil") ~= nil, Dealt = dealt, Before = markBefore }
check(marked and markTarget.Model:GetAttribute("MarkedUntil") ~= nil, "Recon Pulse did not mark a zombie")
check(math.abs(dealt - 13) < 0.01, "a marked zombie took " .. tostring(dealt) .. " instead of 13 from a 10-damage hit")

-- Marksman Q: a shock mine arms, then blows up the first zombie to come near.
task.wait(0.8)
local planted = ctx.Combat.ability(marksman.Actor, "Q", nil)
task.wait(0.6)
local deployables = workspace:FindFirstChild("Deployables")
local mineModel = nil
for _, child in (if deployables then deployables:GetChildren() else {}) do
	if child:GetAttribute("Deployable") == "Mine" then
		mineModel = child
	end
end
check(planted and mineModel ~= nil, "the shock mine was not planted")
local mineVictim = nil
local mineBefore = 0
if mineModel then
	task.wait(1.2) -- arming
	mineVictim = zombieAt((mineModel :: Model):GetPivot().Position + Vector3.new(2, 3, 0))
	mineBefore = mineVictim.Humanoid.Health
	task.wait(0.8)
end
report.mine = {
	Planted = planted,
	Exploded = mineModel ~= nil and (mineModel :: Model).Parent == nil,
	VictimHurt = mineVictim ~= nil and (mineVictim.Dead or mineVictim.Humanoid.Health < mineBefore),
}
check(report.mine.Exploded and report.mine.VictimHurt, "the shock mine did not go off on a zombie")

-- Medic Q: the heal canister heals an ally where it lands.
juggernaut.Model:PivotTo(medic.Root.CFrame * CFrame.new(0, 0, -12))
task.wait(0.2)
hurt(juggernaut, 150)
local healBefore = juggernaut.Humanoid.Health
local thrown = ctx.Combat.ability(medic.Actor, "Q", juggernaut.Root.Position)
task.wait(2)
report.healCanister = { Thrown = thrown, Before = healBefore, After = juggernaut.Humanoid.Health }
check(thrown and juggernaut.Humanoid.Health > healBefore, "the heal canister did not heal an ally")

-- Medic E: the med station heals allies standing near it.
task.wait(0.6)
hurt(juggernaut, 120)
local stationBefore = juggernaut.Humanoid.Health
local placed = ctx.Combat.ability(medic.Actor, "E", nil)
task.wait(0.6)
juggernaut.Model:PivotTo(medic.Root.CFrame * CFrame.new(2, 0, -4))
task.wait(2.5)
report.medStation = { Placed = placed, Before = stationBefore, After = juggernaut.Humanoid.Health }
check(placed and juggernaut.Humanoid.Health > stationBefore, "the med station did not heal an ally beside it")

-- Medic F: the revive pulse gets a downed ally back up.
for _ = 1, 20 do
	if juggernaut.Downed then
		break
	end
	ctx.Bots.damage(juggernaut, 400)
	task.wait(0.05)
end
local wasDowned = juggernaut.Downed
task.wait(0.8)
local pulsed = ctx.Combat.ability(medic.Actor, "F", nil)
task.wait(0.8)
report.revivePulse = { Used = pulsed, WasDowned = wasDowned, Downed = juggernaut.Downed, Health = juggernaut.Humanoid.Health }
check(wasDowned and pulsed and not juggernaut.Downed, "the revive pulse did not revive a downed ally")

-- Juggernaut: the cannon fires.
juggernaut.Model:PivotTo(CFrame.new(60, (juggernaut.Root :: BasePart).Position.Y, 40))
task.wait(1.6) -- revive invulnerability and busy time
local cannonTarget = zombieAt(inFront(juggernaut, 16))
local cannonBefore = cannonTarget.Humanoid.Health
local cannonFired = ctx.Combat.primary(juggernaut.Actor, cannonTarget.Root.Position, nil)
task.wait(0.2)
report.cannon = { Fired = cannonFired, Before = cannonBefore, After = cannonTarget.Humanoid.Health }
check(cannonFired and cannonTarget.Humanoid.Health < cannonBefore, "the rotary cannon did no damage")

-- Juggernaut E: ground pound.
local poundTarget = zombieAt(inFront(juggernaut, 5))
local poundBefore = poundTarget.Humanoid.Health
local pounded = ctx.Combat.ability(juggernaut.Actor, "E", nil)
task.wait(1)
report.groundPound = { Used = pounded, Before = poundBefore, After = poundTarget.Humanoid.Health }
check(pounded and (poundTarget.Dead or poundTarget.Humanoid.Health < poundBefore), "Ground Pound did no damage")

-- Juggernaut Q: a barrier wall goes up, zombies can hurt it, and it disappears when it runs out.
task.wait(0.5)
local raised = ctx.Combat.ability(juggernaut.Actor, "Q", nil)
task.wait(0.8)
local barrier = nil
for _, entry in ctx.Defenders.all() do
	if entry.Type == "Barrier" then
		barrier = entry
	end
end
local barrierReport: { [string]: any } = { Raised = raised, Found = barrier ~= nil }
if barrier then
	local wallBefore = barrier.Humanoid.Health
	ctx.Defenders.damage(barrier, 100)
	barrierReport.HealthBefore = wallBefore
	barrierReport.HealthAfter = barrier.Humanoid.Health
	local groups = {}
	for _, part in barrier.Model:GetDescendants() do
		if part:IsA("BasePart") then
			groups[part.CollisionGroup] = true
		end
	end
	barrierReport.OnlyBarrierGroup = groups.Barriers == true and next(groups, next(groups)) == nil
	barrier.ExpiresAt = GameState.now()
	task.wait(0.5)
	barrierReport.Expired = barrier.Dead and barrier.Model.Parent == nil
	check(barrierReport.HealthAfter < wallBefore, "the barrier wall did not take damage")
	check(barrierReport.OnlyBarrierGroup, "barrier wall parts are not all in the Barriers collision group")
	check(barrierReport.Expired, "the barrier wall did not disappear when it ran out")
end
report.barrier = barrierReport
check(raised and barrier ~= nil, "the barrier wall was not raised")

-- Juggernaut F: siege mode cuts damage taken and slows him down.
task.wait(0.5)
local speedBefore = juggernaut.Humanoid:GetAttribute("BaseWalkSpeed") or juggernaut.Humanoid.WalkSpeed
local sieged = ctx.Combat.ability(juggernaut.Actor, "F", nil)
task.wait(0.2)
local multiplier = ctx.Combat.incomingMultiplier(juggernaut)
local speedAfter = juggernaut.Humanoid:GetAttribute("BaseWalkSpeed") or juggernaut.Humanoid.WalkSpeed
report.siegeMode = { Used = sieged, IncomingMultiplier = multiplier, SpeedBefore = speedBefore, SpeedAfter = speedAfter }
check(sieged and multiplier < 0.7 and multiplier > 0, "siege mode did not cut incoming damage (" .. tostring(multiplier) .. ")")
check(speedAfter < speedBefore, "siege mode did not slow the Juggernaut")

-- Bots fill a squad's gaps with a healer and a tank first.
local picks = ctx.Bots.pickHeroes(3, { "Commando" })
report.botPicks = table.concat(picks, ",")
check(table.find(picks, "Medic") ~= nil, "bots filling a squad did not include a Medic")
check(table.find(picks, "Vanguard") ~= nil or table.find(picks, "Juggernaut") ~= nil, "bots filling a squad did not include a tank")

-- Bot AI with the new kits: unpause and make sure nothing errors for a few seconds.
for _, bot in all do
	zombieAt(inFront(bot, 20))
end
ctx.Bots.Paused = false
task.wait(4)
ctx.Bots.Paused = true

local logged = {}
for _, entry in LogService:GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning then
		table.insert(logged, string.sub(entry.message, 1, 300))
	end
end
report.logged = logged
check(#logged == 0, #logged .. " warnings or errors were logged")
report.failures = failures
report.passed = #failures == 0
return report
