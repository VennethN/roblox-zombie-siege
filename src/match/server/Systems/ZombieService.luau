-- Zombie spawning, AI and damage. Zombies walk their lane towards the core and attack players and
-- defenders that come close; once at the core they attack it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Zombies = require(Shared.Config.Zombies)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local NpcFactory = require(script.Parent.NpcFactory)
local Projectiles = require(script.Parent.Projectiles)

local ZombieService = {}

-- Set by GameLoop from the difficulty: scales the damage zombies deal and the coins they drop.
ZombieService.DamageMultiplier = 1
ZombieService.CoinMultiplier = 1

export type Entry = {
	Id: number,
	Type: string,
	Config: any,
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Radius: number,
	Lane: { Vector3 },
	Waypoint: number,
	LaneOffset: number,
	CoreSpot: Vector3,
	TargetKind: string?,
	Target: any,
	NextRetarget: number,
	NextAttack: number,
	NextSlam: number,
	NextSpit: number,
	BusyUntil: number,
	FuseAt: number?,
	Detonated: boolean,
	LastMoveTarget: Vector3?,
	LastMoveAt: number,
	StuckFrom: Vector3,
	StuckChecks: number,
	NextStuckCheck: number,
	LastAttacker: any, -- CombatService actor (player or bot)
	Dead: boolean,
	-- Recon Pulse: until when the zombie is marked and how much more damage it takes.
	MarkedUntil: number?,
	MarkBonus: number?,
}

local ctx: any
local templates = Instance.new("Folder")
templates.Name = "ZombieTemplates"
templates.Parent = ServerStorage

local list: { Entry } = {}
local byModel: { [Model]: Entry } = {}
local nextId = 0
local rng = Random.new()

local TICK = 0.1

local function now(): number
	return GameState.now()
end

function ZombieService.buildTemplates()
	local threads = {}
	for typeName, cfg in Zombies do
		table.insert(
			threads,
			task.spawn(function()
				local model = NpcFactory.create(typeName, cfg.Colors, { CollisionGroup = "Zombies", ZombieEyes = cfg.Eyes, Scale = cfg.Scale })
				model.Parent = templates
			end)
		)
	end
	local deadline = os.clock() + 20
	while os.clock() < deadline do
		local ready = true
		for typeName in Zombies do
			if not templates:FindFirstChild(typeName) then
				ready = false
			end
		end
		if ready then
			break
		end
		task.wait(0.1)
	end
end

function ZombieService.count(): number
	return #list
end

function ZombieService.all(): { Entry }
	return list
end

function ZombieService.queryRadius(position: Vector3, radius: number): { Entry }
	local found = {}
	for _, entry in list do
		if not entry.Dead and (entry.Root.Position - position).Magnitude <= radius + entry.Radius then
			table.insert(found, entry)
		end
	end
	return found
end

function ZombieService.fromPart(part: Instance): Entry?
	local folder = workspace:FindFirstChild("Zombies")
	local current: Instance? = part
	while current and current.Parent ~= folder do
		current = current.Parent
	end
	if current and current:IsA("Model") then
		local entry = byModel[current]
		if entry and not entry.Dead then
			return entry
		end
	end
	return nil
end

local function remove(entry: Entry)
	byModel[entry.Model] = nil
	local index = table.find(list, entry)
	if index then
		table.remove(list, index)
	end
end

local function fadeAndDestroy(model: Model, delayTime: number)
	task.delay(delayTime, function()
		for _ = 1, 10 do
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					part.Transparency = math.min(1, part.Transparency + 0.1)
				end
			end
			task.wait(0.05)
		end
		model:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------
-- Damage and death

local function explosion(entry: Entry, position: Vector3, hurtsHeroes: boolean)
	local cfg = entry.Config.Explode
	GameState.fx("Explosion", { Position = position, Radius = cfg.Radius })
	if hurtsHeroes then
		for _, target in ctx.Players.activeTargets() do
			local distance = (target.Root.Position - position).Magnitude
			if distance <= cfg.Radius then
				ctx.Players.damage(target.Player, (cfg.Damage * (1 - 0.4 * distance / cfg.Radius)) * ZombieService.DamageMultiplier)
				ctx.Players.knockback(target.Player, Util.flatUnit(target.Root.Position - position) * 50 + Vector3.new(0, 30, 0))
			end
		end
		for _, bot in ctx.Bots.activeTargets() do
			local distance = (bot.Root.Position - position).Magnitude
			if distance <= cfg.Radius then
				ctx.Bots.damage(bot, (cfg.Damage * (1 - 0.4 * distance / cfg.Radius)) * ZombieService.DamageMultiplier)
				ctx.Bots.knockback(bot, Util.flatUnit(bot.Root.Position - position) * 50 + Vector3.new(0, 30, 0))
			end
		end
		for _, defender in table.clone((ctx.Defenders.all())) do
			if (defender.Root.Position - position).Magnitude <= cfg.Radius then
				ctx.Defenders.damage(defender, (cfg.Damage) * ZombieService.DamageMultiplier)
			end
		end
		if (Util.flat(position - ctx.Core.position())).Magnitude <= Config.CoreAttackRadius + cfg.Radius * 0.5 then
			ctx.Core.damage((cfg.CoreDamage) * ZombieService.DamageMultiplier)
		end
	else
		-- Shot before it reached anyone: the blast hurts the zombies around it instead.
		local killer = entry.LastAttacker
		for _, other in ZombieService.queryRadius(position, cfg.Radius) do
			if other ~= entry then
				ZombieService.damage(other, cfg.Damage * 1.5, killer, Util.flatUnit(other.Root.Position - position) * 40)
			end
		end
	end
end

local function onDied(entry: Entry)
	if entry.Dead then
		return
	end
	entry.Dead = true
	remove(entry)
	-- The body lingers while it fades; it must not soak up bullets or the aim ray.
	for _, part in entry.Model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery = false
		end
	end
	local position = entry.Root.Position
	local killer = entry.LastAttacker
	local killerPlayer: Player? = killer and killer.Player
	if killerPlayer and killerPlayer.Parent and not entry.Detonated then
		local coins = math.floor(entry.Config.Coins * ctx.Stats.get(killerPlayer, "CoinGain") * ZombieService.CoinMultiplier + 0.5)
		ctx.Players.addCoins(killerPlayer, coins)
		ctx.Players.addKill(killerPlayer)
		;(Remotes.get("Fx") :: any):FireClient(killerPlayer, "Coins", { Position = position, Amount = coins })
	end
	if entry.Config.Explode and not entry.Detonated then
		entry.Detonated = true
		explosion(entry, position, false)
	elseif killer and rng:NextNumber() < ctx.Stats.get(killer.Key, "KillExplode") then
		-- Chain Reaction card.
		GameState.fx("Explosion", { Position = position, Radius = 9 })
		task.defer(function()
			for _, other in ZombieService.queryRadius(position, 9) do
				ZombieService.damage(other, 45, killer, Util.flatUnit(other.Root.Position - position) * 35)
			end
		end)
	end
	if entry.Config.Boss then
		GameState.notifyAll(entry.Config.DisplayName .. " defeated!", Color3.fromRGB(255, 220, 90), 3)
	end
	ctx.Loop.onZombieDied(entry)
	fadeAndDestroy(entry.Model, 2)
end

-- Returns the damage dealt.
-- `attacker` is a CombatService actor (player or bot), or nil for defenders without an owner.
function ZombieService.damage(entry: Entry, amount: number, attacker: any, knockback: Vector3?, crit: boolean?): number
	if entry.Dead or amount <= 0 then
		return 0
	end
	local humanoid = entry.Humanoid
	if entry.MarkedUntil and GameState.now() < entry.MarkedUntil then
		amount *= 1 + (entry.MarkBonus or 0)
	end
	amount = math.min(amount, humanoid.Health)
	if attacker then
		entry.LastAttacker = attacker
	end
	humanoid.Health -= amount
	if knockback and not entry.Config.Boss then
		local scale = if entry.Config.Scale >= 1.3 then 0.35 else 1
		entry.Root.AssemblyLinearVelocity = knockback * scale + Vector3.new(0, knockback.Magnitude * 0.35 * scale, 0)
	end
	GameState.fx("Hit", {
		Position = entry.Root.Position + Vector3.new(0, entry.Radius, 0),
		Amount = math.floor(amount + 0.5),
		Attacker = if attacker then attacker.UserId else 0,
		Crit = crit == true,
	})
	if humanoid.Health <= 0 then
		onDied(entry)
	end
	return amount
end

-- Marks a zombie (Recon Pulse): it takes more damage until `untilTime`, and every client
-- outlines it through walls (the "MarkedUntil" attribute).
function ZombieService.mark(entry: Entry, untilTime: number, bonus: number)
	if entry.Dead then
		return
	end
	if (entry.MarkedUntil or 0) < untilTime then
		entry.MarkedUntil = untilTime
		entry.MarkBonus = math.max(entry.MarkBonus or 0, bonus)
		entry.Model:SetAttribute("MarkedUntil", untilTime)
	end
end

---------------------------------------------------------------------------------------------------
-- Spawning

function ZombieService.spawn(typeName: string, laneIndex: number, healthMultiplier: number): Entry?
	local cfg = Zombies[typeName]
	local template = templates:FindFirstChild(typeName)
	local lane = ctx.Map.Lanes[laneIndex]
	if not (cfg and template and lane) then
		return nil
	end
	local model = (template :: Model):Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local start = lane.Points[1] + Vector3.new(rng:NextNumber(-9, 9), 0, rng:NextNumber(-9, 9))
	local height = NpcFactory.standingHeight(model)
	local facing = lane.Points[2]
	model:PivotTo(CFrame.lookAt(start + Vector3.new(0, height + 0.5, 0), Vector3.new(facing.X, start.Y + height + 0.5, facing.Z)))
	humanoid.MaxHealth = math.floor(cfg.Health * healthMultiplier)
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = cfg.WalkSpeed * rng:NextNumber(0.9, 1.1)
	model:SetAttribute("Zombie", typeName)
	if cfg.Boss then
		model:SetAttribute("Boss", cfg.DisplayName)
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	model.Parent = workspace:FindFirstChild("Zombies")
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	nextId += 1
	-- A point on a ring around the core, on the side the lane arrives from.
	local arrival = lane.Points[#lane.Points]
	local toArrival = arrival - ctx.Core.position()
	local angle = math.atan2(toArrival.Z, toArrival.X) + rng:NextNumber(-0.9, 0.9)
	local coreRadius = Config.CoreAttackRadius - 2.5
	local entry: Entry = {
		Id = nextId,
		Type = typeName,
		Config = cfg,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Radius = 1.2 * cfg.Scale,
		Lane = lane.Points,
		Waypoint = 2,
		LaneOffset = rng:NextNumber(-1, 1),
		CoreSpot = ctx.Map.CorePosition + Vector3.new(math.cos(angle), 0, math.sin(angle)) * coreRadius,
		TargetKind = nil,
		Target = nil,
		NextRetarget = 0,
		NextAttack = 0,
		NextSlam = now() + 4,
		NextSpit = now() + rng:NextNumber(0.5, 2),
		BusyUntil = 0,
		FuseAt = nil,
		Detonated = false,
		LastMoveTarget = nil,
		LastMoveAt = 0,
		StuckFrom = root.Position,
		StuckChecks = 0,
		NextStuckCheck = now() + 2,
		LastAttacker = nil,
		Dead = false,
	}
	byModel[model] = entry
	table.insert(list, entry)
	humanoid.Died:Connect(function()
		onDied(entry)
	end)
	if cfg.Boss then
		GameState.notifyAll(cfg.DisplayName .. " is coming!", Color3.fromRGB(255, 80, 60), 3)
	end
	return entry
end

function ZombieService.clearAll()
	for _, entry in table.clone(list) do
		entry.Dead = true
		remove(entry)
		entry.Model:Destroy()
	end
end

---------------------------------------------------------------------------------------------------
-- AI

local function moveTo(entry: Entry, position: Vector3)
	local t = now()
	if entry.LastMoveTarget and (entry.LastMoveTarget - position).Magnitude < 1.5 and t - entry.LastMoveAt < 2 then
		return
	end
	entry.LastMoveTarget = position
	entry.LastMoveAt = t
	entry.Humanoid:MoveTo(position)
end

local function stop(entry: Entry)
	entry.LastMoveTarget = nil
	entry.Humanoid:MoveTo(entry.Root.Position)
end

local function face(entry: Entry, position: Vector3)
	local root = entry.Root
	local flat = Vector3.new(position.X, root.Position.Y, position.Z)
	if (flat - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
end

-- Where the current target is and how far its body extends.
local function targetInfo(entry: Entry): (Vector3?, number)
	local kind, target = entry.TargetKind, entry.Target
	if kind == "Player" then
		if ctx.Players.isActive(target) then
			local root = Util.getRoot(target.Character)
			if root then
				return root.Position, 1.2
			end
		end
	elseif kind == "Defender" then
		if not target.Dead and target.Root.Parent then
			local segment = target.Segment
			if segment then
				-- A barrier wall: go for the nearest point along it.
				local a, b = segment[1], segment[2]
				local ab = b - a
				local along = math.clamp((entry.Root.Position - a):Dot(ab) / math.max(ab:Dot(ab), 0.01), 0, 1)
				return a + ab * along, 0.8
			end
			return target.Root.Position, 1.4
		end
	elseif kind == "Bot" then
		if ctx.Bots.isActive(target) then
			return target.Root.Position, 1.2
		end
	elseif kind == "Core" then
		return entry.CoreSpot, 0
	end
	return nil, 0
end

local function tauntRadiusFor(key: any, hero: any): number?
	if not ctx.Combat.isGuarding(key) then
		return nil
	end
	local guard = hero and hero.Abilities.F
	return if guard and guard.TauntRadius then guard.TauntRadius else 30
end

local function selectTarget(entry: Entry)
	local cfg = entry.Config
	local position = entry.Root.Position
	local best, bestKind, bestScore = nil, nil, math.huge
	for _, target in ctx.Players.activeTargets() do
		local distance = (target.Root.Position - position).Magnitude
		local taunt = tauntRadiusFor(target.Player, ctx.Players.heroOf(target.Player))
		local score = distance
		if taunt and distance <= taunt then
			score -= 1000
		elseif distance > cfg.AggroRange then
			score = math.huge
		end
		if score < bestScore then
			best, bestKind, bestScore = target.Player, "Player", score
		end
	end
	for _, bot in ctx.Bots.activeTargets() do
		local distance = (bot.Root.Position - position).Magnitude
		local taunt = tauntRadiusFor(bot, bot.Hero)
		local score = distance
		if taunt and distance <= taunt then
			score -= 1000
		elseif distance > cfg.AggroRange then
			score = math.huge
		end
		if score < bestScore then
			best, bestKind, bestScore = bot, "Bot", score
		end
	end
	for _, defender in ctx.Defenders.all() do
		local distance = (defender.Root.Position - position).Magnitude
		local score = distance
		local taunt = defender.Config.TauntRadius
		if taunt and distance <= taunt then
			score -= 500
		elseif distance > cfg.AggroRange then
			score = math.huge
		end
		if score < bestScore then
			best, bestKind, bestScore = defender, "Defender", score
		end
	end
	local coreDistance = Util.flat(position - ctx.Core.position()).Magnitude
	local atCore = coreDistance <= Config.CoreAttackRadius + 6 or entry.Waypoint > #entry.Lane
	if best and not (atCore and bestScore > cfg.AttackRange * 2 and bestScore > 0) then
		entry.TargetKind, entry.Target = bestKind, best
	elseif atCore then
		entry.TargetKind, entry.Target = "Core", nil
	else
		entry.TargetKind, entry.Target = nil, nil
	end
end

local function laneWaypoint(entry: Entry): Vector3
	local points = entry.Lane
	local i = entry.Waypoint
	local point = points[i]
	local previous = points[i - 1] or points[i]
	local direction = Util.flatUnit(point - previous)
	local side = Vector3.new(-direction.Z, 0, direction.X)
	-- Spread out on the open road, squeeze together through the gate.
	local width = if i >= #points - 1 then 4 else 8
	return point + side * entry.LaneOffset * width
end

local function followLane(entry: Entry)
	local position = entry.Root.Position
	while entry.Waypoint <= #entry.Lane do
		local waypoint = laneWaypoint(entry)
		if Util.flat(waypoint - position).Magnitude < 6 then
			entry.Waypoint += 1
		else
			moveTo(entry, waypoint)
			return
		end
	end
	entry.TargetKind = "Core"
	moveTo(entry, entry.CoreSpot)
end

local function meleeAttack(entry: Entry, targetPosition: Vector3)
	local cfg = entry.Config
	local speed = cfg.AttackSpeed or 1
	local t = now()
	entry.NextAttack = t + cfg.AttackCooldown
	entry.BusyUntil = t + 0.55 / speed
	stop(entry)
	face(entry, targetPosition)
	GameState.playAnim(entry.Model, "Zombie_Attack", speed)
	local kind, target = entry.TargetKind, entry.Target
	task.delay(cfg.AttackImpact / speed, function()
		if entry.Dead or entry.TargetKind ~= kind or entry.Target ~= target then
			return
		end
		local position, radius = targetInfo(entry)
		if kind == "Core" then
			if Util.flat(entry.Root.Position - ctx.Core.position()).Magnitude <= Config.CoreAttackRadius + 2 then
				ctx.Core.damage((cfg.CoreDamage) * ZombieService.DamageMultiplier)
			end
			return
		end
		if not position or Util.flat(position - entry.Root.Position).Magnitude > cfg.AttackRange + radius + 2.5 then
			return
		end
		-- Zombies can't claw someone standing on a wall or roof above them.
		if math.abs(position.Y - entry.Root.Position.Y) > 7 * (cfg.Scale or 1) then
			return
		end
		if kind == "Player" then
			ctx.Players.damage(target, (cfg.Damage) * ZombieService.DamageMultiplier)
			if cfg.Knockback then
				ctx.Players.knockback(target, Util.flatUnit(position - entry.Root.Position) * cfg.Knockback + Vector3.new(0, 20, 0))
			end
		elseif kind == "Bot" then
			ctx.Bots.damage(target, (cfg.Damage) * ZombieService.DamageMultiplier)
			if cfg.Knockback then
				ctx.Bots.knockback(target, Util.flatUnit(position - entry.Root.Position) * cfg.Knockback + Vector3.new(0, 20, 0))
			end
		elseif kind == "Defender" then
			ctx.Defenders.damage(target, (cfg.Damage) * ZombieService.DamageMultiplier)
		end
	end)
end

local function bossSlam(entry: Entry)
	local slam = entry.Config.Slam
	local t = now()
	entry.NextSlam = t + slam.Cooldown
	entry.NextAttack = t + 1.6
	entry.BusyUntil = t + 1.4
	stop(entry)
	GameState.playAnim(entry.Model, slam.Anim, 1)
	task.delay(slam.Impact, function()
		if entry.Dead then
			return
		end
		local center = entry.Root.Position + Util.flatUnit(entry.Root.CFrame.LookVector) * 5
		center = Vector3.new(center.X, 0.5, center.Z)
		GameState.fx("Slam", { Position = center, Radius = slam.Radius, Big = true })
		for _, target in ctx.Players.activeTargets() do
			local offset = Util.flat(target.Root.Position - center)
			if offset.Magnitude <= slam.Radius then
				ctx.Players.damage(target.Player, (slam.Damage) * ZombieService.DamageMultiplier)
				ctx.Players.knockback(target.Player, Util.flatUnit(offset) * slam.Knockback + Vector3.new(0, 45, 0))
			end
		end
		for _, bot in ctx.Bots.activeTargets() do
			local offset = Util.flat(bot.Root.Position - center)
			if offset.Magnitude <= slam.Radius then
				ctx.Bots.damage(bot, (slam.Damage) * ZombieService.DamageMultiplier)
				ctx.Bots.knockback(bot, Util.flatUnit(offset) * slam.Knockback + Vector3.new(0, 45, 0))
			end
		end
		for _, defender in table.clone((ctx.Defenders.all())) do
			if Util.flat(defender.Root.Position - center).Magnitude <= slam.Radius then
				ctx.Defenders.damage(defender, (slam.Damage) * ZombieService.DamageMultiplier)
			end
		end
		if Util.flat(center - ctx.Core.position()).Magnitude <= Config.CoreAttackRadius + slam.Radius * 0.5 then
			ctx.Core.damage((entry.Config.CoreDamage) * ZombieService.DamageMultiplier)
		end
	end)
end

local spitParams = RaycastParams.new()
spitParams.FilterType = Enum.RaycastFilterType.Exclude

local function spit(entry: Entry, targetPosition: Vector3)
	local ranged = entry.Config.Ranged
	local t = now()
	entry.NextSpit = t + ranged.Cooldown
	entry.BusyUntil = t + 0.6
	stop(entry)
	face(entry, targetPosition)
	GameState.playAnim(entry.Model, "Zombie_Spit", 1)
	task.delay(ranged.Release, function()
		if entry.Dead then
			return
		end
		local head = entry.Model:FindFirstChild("Head")
		local origin = if head and head:IsA("BasePart") then head.Position else entry.Root.Position + Vector3.new(0, 2, 0)
		local horizontal = Util.flat(targetPosition - origin)
		local gravity = 50
		local flightTime = math.max(0.25, horizontal.Magnitude / ranged.Speed)
		local vertical = (targetPosition.Y - origin.Y + 0.5 * gravity * flightTime * flightTime) / flightTime
		local velocity = (if horizontal.Magnitude > 0.1 then horizontal.Unit * (horizontal.Magnitude / flightTime) else Vector3.zero)
			+ Vector3.new(0, vertical, 0)
		local glob = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(1, 1, 1)
		ball.Color = Color3.fromRGB(150, 255, 80)
		ball.Material = Enum.Material.Neon
		ball.Parent = glob
		spitParams.FilterDescendantsInstances = { workspace:FindFirstChild("Zombies"), workspace:FindFirstChild("Projectiles") }
		Projectiles.launch({
			Origin = origin,
			Velocity = velocity,
			Gravity = gravity,
			Radius = 0.5,
			MaxTime = 3,
			Visual = glob,
			Params = spitParams,
			OnEnd = function(position)
				GameState.fx("Splash", { Position = position, Radius = ranged.Splash })
				for _, target in ctx.Players.activeTargets() do
					if (target.Root.Position - position).Magnitude <= ranged.Splash + 1.5 then
						ctx.Players.damage(target.Player, (ranged.Damage) * ZombieService.DamageMultiplier)
					end
				end
				for _, bot in ctx.Bots.activeTargets() do
					if (bot.Root.Position - position).Magnitude <= ranged.Splash + 1.5 then
						ctx.Bots.damage(bot, (ranged.Damage) * ZombieService.DamageMultiplier)
					end
				end
				for _, defender in table.clone((ctx.Defenders.all())) do
					if (defender.Root.Position - position).Magnitude <= ranged.Splash + 1.5 then
						ctx.Defenders.damage(defender, (ranged.Damage) * ZombieService.DamageMultiplier)
					end
				end
				if Util.flat(position - ctx.Core.position()).Magnitude <= Config.CoreAttackRadius then
					ctx.Core.damage((ranged.CoreDamage) * ZombieService.DamageMultiplier)
				end
			end,
		})
	end)
end

local function detonate(entry: Entry)
	if entry.Dead or entry.Detonated then
		return
	end
	entry.Detonated = true
	explosion(entry, entry.Root.Position, true)
	entry.Humanoid.Health = 0
end

local function checkStuck(entry: Entry, t: number)
	if t < entry.NextStuckCheck then
		return
	end
	entry.NextStuckCheck = t + 2
	local position = entry.Root.Position
	local moving = entry.LastMoveTarget ~= nil and t >= entry.BusyUntil
	if moving and (position - entry.StuckFrom).Magnitude < 1.5 then
		entry.StuckChecks += 1
		entry.Humanoid.Jump = true
		if entry.StuckChecks >= 3 and entry.LastMoveTarget then
			local direction = Util.flatUnit(entry.LastMoveTarget - position)
			entry.Root.CFrame = entry.Root.CFrame + direction * 5 + Vector3.new(0, 2, 0)
			entry.StuckChecks = 0
		end
	else
		entry.StuckChecks = 0
	end
	entry.StuckFrom = position
	if position.Y < -30 then
		entry.Humanoid.Health = 0
	end
end

local function anyPlayerWithin(position: Vector3, radius: number): boolean
	for _, target in ctx.Players.activeTargets() do
		if Util.flat(target.Root.Position - position).Magnitude <= radius then
			return true
		end
	end
	for _, bot in ctx.Bots.activeTargets() do
		if Util.flat(bot.Root.Position - position).Magnitude <= radius then
			return true
		end
	end
	return false
end

local function think(entry: Entry, t: number)
	if entry.Dead then
		return
	end
	local cfg = entry.Config
	if entry.FuseAt then
		if t >= entry.FuseAt then
			detonate(entry)
		end
		return
	end
	checkStuck(entry, t)
	if t < entry.BusyUntil then
		return
	end
	if t >= entry.NextRetarget then
		entry.NextRetarget = t + rng:NextNumber(0.35, 0.6)
		selectTarget(entry)
	end
	local position = entry.Root.Position
	if cfg.Slam and t >= entry.NextSlam and anyPlayerWithin(position, cfg.Slam.Radius * 0.75) then
		bossSlam(entry)
		return
	end
	local targetPosition, targetRadius = targetInfo(entry)
	if not targetPosition then
		entry.TargetKind, entry.Target = nil, nil
		followLane(entry)
		return
	end
	local distance
	if entry.TargetKind == "Core" then
		distance = Util.flat(position - ctx.Core.position()).Magnitude - Config.CoreAttackRadius + cfg.AttackRange
	else
		distance = Util.flat(targetPosition - position).Magnitude - targetRadius
	end
	if cfg.Ranged and entry.TargetKind ~= "Core" and distance <= cfg.Ranged.Range and t >= entry.NextSpit then
		spit(entry, targetPosition)
		return
	end
	if distance <= cfg.AttackRange then
		if cfg.Explode then
			entry.FuseAt = t + cfg.Explode.Fuse
			entry.Model:SetAttribute("Fuse", true)
			stop(entry)
			return
		end
		if t >= entry.NextAttack then
			meleeAttack(entry, if entry.TargetKind == "Core" then ctx.Core.position() else targetPosition)
		else
			stop(entry)
		end
		return
	end
	if cfg.Ranged and entry.TargetKind ~= "Core" and distance <= cfg.Ranged.Range * 0.7 then
		stop(entry)
		face(entry, targetPosition)
		return
	end
	moveTo(entry, targetPosition)
end

function ZombieService.init(context)
	ctx = context
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < TICK then
			return
		end
		accumulator = 0
		local t = now()
		for _, entry in table.clone(list) do
			local ok, err = pcall(think, entry, t)
			if not ok then
				warn("[ZombieService] " .. tostring(err))
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, entry in list do
			if entry.Target == player then
				entry.Target, entry.TargetKind = nil, nil
			end
			if entry.LastAttacker and entry.LastAttacker.Player == player then
				entry.LastAttacker = nil
			end
		end
	end)
end

return ZombieService
