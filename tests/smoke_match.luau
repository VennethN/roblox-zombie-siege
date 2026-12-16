-- Smoke test for the match place on a real Roblox server:
--   python3 tools/run_luau.py --universe-id <u> --place-id <match place> --timeout 200 tests/smoke_match.luau
-- Open Cloud Luau Execution servers don't run the place's scripts or physics, so this starts the systems
-- itself (Bootstrap without the match loop) and checks what works without physics: uploaded models and
-- animations load for this experience, rigs and weapons build, melee/gun/ability hits land, zombies hit
-- bots, and cards apply. It returns a report and every warning or error the game logged.
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local report: { [string]: any } = {}
local failures: { string } = {}
local function check(ok: boolean, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local t0 = os.clock()
local ctx = require(Systems.Bootstrap).start({ StartLoop = false })
report.startSeconds = math.floor(os.clock() - t0)

local AssetIds = require(ReplicatedStorage.Shared.Generated.AssetIds)
local GameState = require(Systems.GameState)

-- Heartbeat drives AI and projectiles; make sure it ticks here.
local beats = 0
local connection = RunService.Heartbeat:Connect(function()
	beats += 1
end)
task.wait(1)
connection:Disconnect()
report.heartbeatsPerSecond = beats

-- Uploaded models.
local sources = {}
for name in AssetIds.Models do
	sources[name] = ctx.Assets.source(name)
	check(sources[name] == "uploaded", name .. " did not load from its upload (" .. tostring(sources[name]) .. ")")
end
report.models = sources
local _, swordSize = ctx.Assets.clone("BusterSword"):GetBoundingBox()
report.swordSize = string.format("%.2f x %.2f x %.2f", swordSize.X, swordSize.Y, swordSize.Z)

-- Uploaded animations: can this experience load them?
local animationFailures = {}
local animationCount = 0
for name, id in AssetIds.Animations do
	animationCount += 1
	local ok, sequence = pcall(function()
		return KeyframeSequenceProvider:GetKeyframeSequenceAsync("rbxassetid://" .. tostring(id))
	end)
	if not ok or not sequence or #sequence:GetKeyframes() == 0 then
		table.insert(animationFailures, name .. ": " .. tostring(sequence))
	end
end
report.animationsChecked = animationCount
report.animationFailures = animationFailures
check(#animationFailures == 0, #animationFailures .. " animations failed to load")

-- Bots with weapons, spread out so each check has its own space, AI paused until the end.
GameState.setPhase("Wave")
ctx.Bots.Paused = true
local vanguard = ctx.Bots.add("Vanguard")
local gunslinger = ctx.Bots.add("Gunslinger")
local ravager = ctx.Bots.add("Ravager")
for index, bot in { vanguard, gunslinger, ravager } do
	local height = (bot.Root :: BasePart).Position.Y
	bot.Model:PivotTo(CFrame.new(-50 + (index - 1) * 50, height, 40) * CFrame.Angles(0, 0, 0))
end
local mounted = {}
for _, bot in { vanguard, gunslinger, ravager } do
	local count = 0
	for _, child in (bot.Model :: Model):GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Weapon") then
			count += 1
		end
	end
	mounted[bot.HeroName] = count
end
report.weaponsMounted = mounted
check(mounted.Vanguard == 1 and mounted.Gunslinger == 2 and mounted.Ravager == 2, "bots are missing weapons")

-- Park a zombie in front of an actor and return it.
local function zombieInFront(actor: any, distance: number, typeName: string?): any
	local entry = ctx.Zombies.spawn(typeName or "Walker", 1, 1)
	local root = actor.Root :: BasePart
	entry.Model:PivotTo(root.CFrame * CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0))
	entry.Humanoid.WalkSpeed = 0
	return entry
end

-- Melee hit.
local target = zombieInFront(vanguard, 4)
local before = target.Humanoid.Health
local swung = ctx.Combat.primary(vanguard.Actor, target.Root.Position, 1)
task.wait(0.5)
report.melee = { Swung = swung, Before = before, After = target.Humanoid.Health }
check(swung and target.Humanoid.Health < before, "Vanguard's sword swing did no damage")

-- Gun hit.
local shotTarget = zombieInFront(gunslinger, 18)
local shotBefore = shotTarget.Humanoid.Health
local fired = ctx.Combat.primary(gunslinger.Actor, shotTarget.Root.Position, nil)
task.wait(0.2)
report.gun = { Fired = fired, Before = shotBefore, After = shotTarget.Humanoid.Health, Ammo = gunslinger.Model:GetAttribute("Ammo") }
check(fired and shotTarget.Humanoid.Health < shotBefore, "Gunslinger's shot did no damage")

-- Ability: Ravager whirlwind around a cluster.
local spinTargets = { zombieInFront(ravager, 3), zombieInFront(ravager, 5) }
local spinBefore = spinTargets[1].Humanoid.Health + spinTargets[2].Humanoid.Health
local used = ctx.Combat.ability(ravager.Actor, "E", nil)
task.wait(1.2)
local spinAfter = spinTargets[1].Humanoid.Health + spinTargets[2].Humanoid.Health
report.whirlwind = { Used = used, Before = spinBefore, After = spinAfter, Cooldown = ravager.Model:GetAttribute("CD_E") }
check(used and spinAfter < spinBefore, "Whirlwind did no damage")

-- Grenade (projectile on Heartbeat).
local grenadeTarget = zombieInFront(gunslinger, 20)
local grenadeBefore = grenadeTarget.Humanoid.Health
local thrown = ctx.Combat.ability(gunslinger.Actor, "Q", grenadeTarget.Root.Position)
task.wait(2)
report.grenade = { Thrown = thrown, Before = grenadeBefore, After = grenadeTarget.Humanoid.Health }
check(thrown and grenadeTarget.Humanoid.Health < grenadeBefore, "Grenade did no damage")

-- Kill credit and coins go nowhere for bots, but kills must not error.
local victim = zombieInFront(vanguard, 4)
ctx.Zombies.damage(victim, 10000, vanguard.Actor, nil, false)
task.wait(0.2)
report.killedDead = victim.Dead

-- Bot AI: unpause and let each bot deal with a zombie in reach.
ctx.Bots.Paused = false
local aiTargets = {}
for _, bot in { vanguard, gunslinger } do
	local entry = zombieInFront(bot, if bot == gunslinger then 15 else 4)
	table.insert(aiTargets, { Bot = bot.HeroName, Entry = entry, Before = entry.Humanoid.Health })
end
task.wait(3)
local aiResults = {}
for _, item in aiTargets do
	aiResults[item.Bot] = string.format("%d -> %d", item.Before, math.max(0, item.Entry.Humanoid.Health))
	check(item.Entry.Humanoid.Health < item.Before, item.Bot .. " bot AI did not attack a zombie in reach")
end
report.botAI = aiResults

-- Zombie hits a bot (AI runs on Heartbeat; the zombie is already in reach).
local biter = zombieInFront(ravager, 3, "Brute")
biter.Humanoid.WalkSpeed = 0
local botBefore = ravager.Humanoid.Health
task.wait(4)
report.zombieOnBot = { Before = botBefore, After = ravager.Humanoid.Health, Downed = ravager.Downed }
check(ravager.Humanoid.Health < botBefore or ravager.Downed, "a zombie next to a bot never hurt it")

-- Cards.
ctx.Cards.offerAll(2)
local cards = {}
for _, bot in { vanguard, gunslinger, ravager } do
	cards[bot.HeroName] = table.concat(ctx.Stats.cardsOf(bot), ",")
	check(#ctx.Stats.cardsOf(bot) == 1, bot.HeroName .. " bot did not get a card")
end
report.botCards = cards

local logged = {}
for _, entry in LogService:GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning then
		table.insert(logged, string.sub(entry.message, 1, 300))
	end
end
report.logged = logged
report.failures = failures
report.passed = #failures == 0
return report
