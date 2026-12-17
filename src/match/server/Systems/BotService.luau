-- AI heroes that fill empty squad slots. Each bot plays one of the three heroes with the same combat
-- code as players: it holds a gate, fights nearby zombies, uses its abilities when they pay off,
-- revives downed teammates, and runs to the landing zone during extraction. Bots can be downed and
-- revived like players.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local NpcFactory = require(script.Parent.NpcFactory)
local Flashlight = require(script.Parent.Flashlight)
local Shields = require(script.Parent.Shields)

local BotService = {}

-- Stops the bot AI (used by tests to check combat one step at a time).
BotService.Paused = false

export type Bot = {
	Id: number,
	Name: string,
	HeroName: string,
	Hero: any,
	Model: Model?,
	Humanoid: Humanoid?,
	Root: BasePart?,
	Actor: any,
	Downed: boolean,
	DownedToken: number,
	Respawning: boolean,
	Removed: boolean,
	Post: Vector3,
	ComboIndex: number,
	LastPrimary: number,
	ReviveTarget: any,
	ReviveStart: number?,
	LastMoveTarget: Vector3?,
	LastMoveAt: number,
	StuckFrom: Vector3,
	StuckChecks: number,
	NextStuckCheck: number,
}

local ctx: any
local bots: { Bot } = {}
local nextId = 0
local rng = Random.new()
local TICK = 0.15

local NAMES = { "Ace", "Blaze", "Comet", "Dash", "Echo", "Flint", "Gizmo", "Nova", "Pixel", "Rex" }
local SKIN = { Color3.fromRGB(245, 205, 48), Color3.fromRGB(234, 184, 146), Color3.fromRGB(160, 110, 80), Color3.fromRGB(204, 142, 105) }

local templates = Instance.new("Folder")
templates.Name = "BotTemplates"
templates.Parent = ServerStorage

local folder: Folder

local function now(): number
	return GameState.now()
end

function BotService.all(): { Bot }
	return bots
end

function BotService.isActive(bot: Bot): boolean
	local humanoid = bot.Humanoid
	return not bot.Removed and not bot.Downed and not bot.Respawning and humanoid ~= nil and humanoid.Health > 0 and bot.Model ~= nil and bot.Model.Parent ~= nil
end

export type Target = { Bot: Bot, Root: BasePart, Humanoid: Humanoid, Hero: any }

-- Bots that zombies can attack (alive, not downed). Each entry is the bot itself.
function BotService.activeTargets(): { Bot }
	local list = {}
	for _, bot in bots do
		if BotService.isActive(bot) then
			table.insert(list, bot)
		end
	end
	return list
end

-- Where bots stand guard between fights; each stage lists its own.
local function posts(): { Vector3 }
	local fromMap = ctx.Map and ctx.Map.BotPosts
	if typeof(fromMap) == "table" and #fromMap > 0 then
		return fromMap
	end
	return { Vector3.new(0, 0, -48), Vector3.new(48, 0, 0), Vector3.new(-48, 0, 0) }
end

---------------------------------------------------------------------------------------------------
-- Bodies

function BotService.buildTemplates()
	for _, heroName in Heroes.Order do
		local hero = Heroes[heroName]
		local colors = { Skin = SKIN[1], Shirt = hero.Color, Pants = Color3.fromRGB(50, 55, 70) }
		local model = NpcFactory.create(heroName, colors, { CollisionGroup = "Characters" })
		model.Parent = templates
	end
end

local function label(model: Model, text: string, color: Color3)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "BotLabel"
	gui.Size = UDim2.fromOffset(180, 26)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 120
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.GothamBlack
	textLabel.TextScaled = true
	textLabel.TextColor3 = color
	textLabel.TextStrokeTransparency = 0.3
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = head
end

local function spawnBody(bot: Bot)
	local template = templates:FindFirstChild(bot.HeroName)
	if not template then
		return
	end
	local model = (template :: Model):Clone()
	model.Name = "Bot " .. bot.Name
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == "Head" or string.find(part.Name, "Arm") or string.find(part.Name, "Hand")) then
			if part.Name ~= "UpperTorso" then
				part.Color = SKIN[(bot.Id - 1) % #SKIN + 1]
			end
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local spawn = ctx.Map.PlayerSpawn.Position + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-4, 4))
	local height = NpcFactory.standingHeight(model)
	model:PivotTo(CFrame.lookAt(spawn + Vector3.new(0, height + 0.5, 0), ctx.Map.CorePosition + Vector3.new(0, height + 0.5, 0)))
	for _, weapon in bot.Hero.Weapons do
		ctx.Assets.mountWeapon(model, weapon.Model, weapon.Hand)
	end
	ctx.Assets.mountArmor(model, bot.HeroName)
	Flashlight.attach(model)
	humanoid.MaxHealth = math.floor(bot.Hero.MaxHealth * ctx.Stats.get(bot, "MaxHealth"))
	humanoid.Health = humanoid.MaxHealth
	Util.setWalkSpeed(humanoid, bot.Hero.WalkSpeed + ctx.Stats.get(bot, "MoveSpeed"))
	humanoid.BreakJointsOnDeath = false
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.HealthDisplayDistance = 60
	model:SetAttribute("Bot", true)
	model:SetAttribute("Hero", bot.HeroName)
	model:SetAttribute("HoldAnim", bot.Hero.HoldAnim)
	label(model, string.format("BOT %s · %s", bot.Name, bot.Hero.DisplayName), bot.Hero.Color)
	model.Parent = folder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	bot.Model, bot.Humanoid, bot.Root = model, humanoid, root
	Shields.setup(model, bot, bot.Hero.MaxShield)
	bot.Downed, bot.Respawning = false, false
	bot.StuckFrom = root.Position
	bot.LastMoveTarget = nil
	ctx.Combat.resetActor(bot.Actor)
	humanoid.Died:Connect(function()
		if bot.Model == model then
			-- A dead bot is no longer downed, and its body can't be revived.
			bot.DownedToken += 1
			bot.Downed = false
			model:SetAttribute("Downed", nil)
			local prompt = model:FindFirstChild("RevivePrompt", true)
			if prompt then
				prompt:Destroy()
			end
			bot.Respawning = true
			task.delay(1.5, function()
				model:Destroy()
			end)
			task.delay(Config.RespawnTime or 8, function()
				if not bot.Removed and bot.Model == model then
					spawnBody(bot)
				end
			end)
		end
	end)
end

function BotService.add(heroName: string): Bot
	nextId += 1
	local hero = Heroes[heroName] or Heroes[Heroes.Order[1]]
	local bot: Bot
	bot = {
		Id = nextId,
		Name = NAMES[(nextId - 1) % #NAMES + 1],
		HeroName = heroName,
		Hero = hero,
		Model = nil,
		Humanoid = nil,
		Root = nil,
		Actor = nil,
		Downed = false,
		DownedToken = 0,
		Respawning = false,
		Removed = false,
		Post = posts()[(nextId - 1) % 3 + 1],
		ComboIndex = 0,
		LastPrimary = 0,
		ReviveTarget = nil,
		ReviveStart = nil,
		LastMoveTarget = nil,
		LastMoveAt = 0,
		StuckFrom = Vector3.zero,
		StuckChecks = 0,
		NextStuckCheck = 0,
	}
	bot.Actor = {
		Key = bot,
		Player = nil,
		UserId = 0,
		character = function()
			return bot.Model
		end,
		hero = function()
			return bot.Hero
		end,
		attrs = function()
			return bot.Model
		end,
		isActive = function()
			return BotService.isActive(bot)
		end,
		heal = function(amount)
			BotService.heal(bot, amount)
		end,
		baseSpeed = function()
			return bot.Hero.WalkSpeed + ctx.Stats.get(bot, "MoveSpeed")
		end,
	}
	table.insert(bots, bot)
	spawnBody(bot)
	return bot
end

function BotService.remove(bot: Bot)
	bot.Removed = true
	local index = table.find(bots, bot)
	if index then
		table.remove(bots, index)
	end
	if bot.Model then
		bot.Model:Destroy()
	end
	ctx.Stats.reset(bot)
	ctx.Combat.forget(bot)
end

function BotService.clearAll()
	for _, bot in table.clone(bots) do
		BotService.remove(bot)
	end
	nextId = 0
end

-- Heroes for `count` bots, preferring heroes nobody in the squad plays yet.
-- Bots fill the squad's gaps: a healer first, then a tank, then any class nobody plays yet (in a
-- random order), and only then repeats.
local ROLE_PRIORITY = { { "Medic" }, { "Vanguard", "Juggernaut" } }

function BotService.pickHeroes(count: number, taken: { string }): { string }
	local chosen = {}
	local used = table.clone(taken)
	local function take(heroName: string)
		table.insert(chosen, heroName)
		table.insert(used, heroName)
	end
	for _, role in ROLE_PRIORITY do
		if #chosen >= count then
			break
		end
		local covered = false
		for _, heroName in role do
			covered = covered or table.find(used, heroName) ~= nil
		end
		if not covered and Heroes[role[1]] then
			take(role[rng:NextInteger(1, #role)])
		end
	end
	local rest = {}
	for _, heroName in Heroes.Order do
		if not table.find(used, heroName) then
			table.insert(rest, heroName)
		end
	end
	for i = #rest, 2, -1 do
		local j = rng:NextInteger(1, i)
		rest[i], rest[j] = rest[j], rest[i]
	end
	while #chosen < count do
		take(table.remove(rest, 1) or Heroes.Order[rng:NextInteger(1, #Heroes.Order)])
	end
	return chosen
end

function BotService.refreshStats(bot: Bot)
	local humanoid = bot.Humanoid
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local fraction = humanoid.Health / math.max(1, humanoid.MaxHealth)
	humanoid.MaxHealth = math.floor(bot.Hero.MaxHealth * ctx.Stats.get(bot, "MaxHealth"))
	if not bot.Downed then
		humanoid.Health = math.max(1, humanoid.MaxHealth * fraction)
		Util.setWalkSpeed(humanoid, bot.Actor.baseSpeed())
	end
	local size = ctx.Combat.magazineSize(bot.Actor)
	if size and bot.Model then
		bot.Model:SetAttribute("MaxAmmo", size)
	end
end

---------------------------------------------------------------------------------------------------
-- Health, downed, revive

function BotService.heal(bot: Bot, amount: number)
	local humanoid = bot.Humanoid
	if humanoid and BotService.isActive(bot) then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	end
end

function BotService.knockback(bot: Bot, velocity: Vector3)
	if bot.Root and BotService.isActive(bot) then
		bot.Root.AssemblyLinearVelocity += velocity
	end
end

function BotService.revive(bot: Bot, reviverName: string?)
	local humanoid = bot.Humanoid
	if not (bot.Downed and humanoid and bot.Model) or humanoid.Health <= 0 then
		return
	end
	bot.DownedToken += 1
	bot.Downed = false
	bot.Model:SetAttribute("Downed", nil)
	if bot.Model:GetAttribute("AnimState") == "Downed" then
		bot.Model:SetAttribute("AnimState", nil)
	end
	local prompt = bot.Model:FindFirstChild("RevivePrompt", true)
	if prompt then
		prompt:Destroy()
	end
	humanoid.Health = humanoid.MaxHealth * Config.ReviveHealthFraction
	Util.setWalkSpeed(humanoid, bot.Actor.baseSpeed())
	ctx.Combat.setInvulnerable(bot, 1.5)
	if reviverName then
		GameState.notifyAll(string.format("%s revived bot %s", reviverName, bot.Name), Color3.fromRGB(120, 255, 140), 2)
	end
end

local function enterDowned(bot: Bot)
	local humanoid = bot.Humanoid
	local model = bot.Model
	if not (humanoid and model) then
		return
	end
	bot.Downed = true
	bot.DownedToken += 1
	-- A bot that was mid-revive starts over once it is back up.
	bot.ReviveTarget = nil
	bot.ReviveStart = nil
	local token = bot.DownedToken
	humanoid.Health = 1
	Util.setWalkSpeed(humanoid, 0)
	humanoid:MoveTo(bot.Root and bot.Root.Position or Vector3.zero)
	model:SetAttribute("Downed", true)
	model:SetAttribute("AnimState", "Downed")
	ctx.Combat.cancel(bot)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RevivePrompt"
	prompt.ActionText = "Revive"
	prompt.ObjectText = "Bot " .. bot.Name
	prompt.HoldDuration = Config.ReviveHoldDuration
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	-- Everyone holding the prompt plays the revive animation until the prompt goes away.
	local holders: { [Player]: boolean } = {}
	local function stopReviving(reviver: Player)
		if reviver.Character and reviver.Character:GetAttribute("AnimState") == "Revive" then
			reviver.Character:SetAttribute("AnimState", nil)
		end
	end
	prompt.PromptButtonHoldBegan:Connect(function(reviver)
		if ctx.Players.isActive(reviver) and reviver.Character then
			holders[reviver] = true
			reviver.Character:SetAttribute("AnimState", "Revive")
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(reviver)
		holders[reviver] = nil
		stopReviving(reviver)
	end)
	prompt.Destroying:Connect(function()
		for reviver in holders do
			stopReviving(reviver)
		end
		table.clear(holders)
	end)
	prompt.Triggered:Connect(function(reviver)
		if ctx.Players.isActive(reviver) then
			BotService.revive(bot, reviver.DisplayName)
		end
	end)
	prompt.Parent = bot.Root
	task.delay(Config.DownedDuration, function()
		if bot.DownedToken == token and bot.Downed and humanoid.Parent then
			humanoid.Health = 0
		end
	end)
	if ctx.Stats.useSelfRevive(bot) then
		task.delay(2.5, function()
			if bot.DownedToken == token and bot.Downed then
				BotService.revive(bot, nil)
			end
		end)
	end
end

function BotService.damage(bot: Bot, amount: number)
	local humanoid = bot.Humanoid
	if not humanoid or not BotService.isActive(bot) then
		return
	end
	local multiplier = ctx.Combat.incomingMultiplier(bot)
	if multiplier <= 0 then
		return
	end
	amount = Shields.absorb(bot, amount * multiplier)
	if amount <= 0 then
		if bot.Root then
			GameState.fx("ShieldHit", { Position = bot.Root.Position })
		end
		return
	end
	amount = math.max(1, math.floor(amount + 0.5))
	if humanoid.Health - amount <= 0 then
		enterDowned(bot)
	else
		humanoid.Health -= amount
		if amount >= Config.Movement.FlinchThreshold and bot.Model and rng:NextNumber() < 0.5 then
			GameState.playAnim(bot.Model, "Hit_Flinch", 1)
		end
	end
	if bot.Root then
		GameState.fx("PlayerHit", { Position = bot.Root.Position, Amount = amount })
	end
end

function BotService.setVictoryPoses(center: Vector3, radius: number)
	for _, bot in bots do
		if BotService.isActive(bot) and bot.Root and Util.flat(bot.Root.Position - center).Magnitude <= radius and bot.Model then
			bot.Model:SetAttribute("AnimState", "Victory")
		end
	end
end

---------------------------------------------------------------------------------------------------
-- AI

local function moveTo(bot: Bot, position: Vector3)
	local humanoid = bot.Humanoid :: Humanoid
	local t = now()
	if bot.LastMoveTarget and (bot.LastMoveTarget - position).Magnitude < 1.5 and t - bot.LastMoveAt < 2 then
		return
	end
	bot.LastMoveTarget = position
	bot.LastMoveAt = t
	humanoid:MoveTo(position)
end

local function stop(bot: Bot)
	if bot.LastMoveTarget and bot.Root and bot.Humanoid then
		bot.LastMoveTarget = nil
		bot.Humanoid:MoveTo(bot.Root.Position)
	end
end

local function face(bot: Bot, position: Vector3)
	local root = bot.Root :: BasePart
	local flat = Vector3.new(position.X, root.Position.Y, position.Z)
	if (flat - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
end

local function countWithin(position: Vector3, radius: number): (number, boolean)
	local count, boss = 0, false
	for _, entry in ctx.Zombies.queryRadius(position, radius) do
		count += 1
		if entry.Config.Boss then
			boss = true
		end
	end
	return count, boss
end

local function nearestZombie(position: Vector3, radius: number): any
	local best, bestDistance = nil, math.huge
	for _, entry in ctx.Zombies.queryRadius(position, radius) do
		local distance = (entry.Root.Position - position).Magnitude
		if distance < bestDistance then
			best, bestDistance = entry, distance
		end
	end
	return best
end

-- The point with the most zombies around it, for grenades.
local function bestCluster(position: Vector3, range: number, need: number): Vector3?
	local best, bestCount = nil, need - 1
	local candidates = ctx.Zombies.queryRadius(position, range)
	for _, entry in candidates do
		local count = 0
		for _, other in candidates do
			if (other.Root.Position - entry.Root.Position).Magnitude <= 10 then
				count += 1
			end
		end
		if count > bestCount then
			best, bestCount = entry.Root.Position, count
		end
	end
	return best
end

local function roll(bot: Bot, ability: any, away: Vector3)
	local root = bot.Root
	if not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.PlaneVelocity = Vector2.new(away.X, away.Z) * (ability.Distance / ability.Duration)
	velocity.MaxForce = 1e6
	velocity.Parent = root
	task.delay(ability.Duration, function()
		velocity:Destroy()
		attachment:Destroy()
	end)
end

-- Allies (players and bots, this bot included) within `radius` whose health is below `fraction`,
-- and where the most hurt of them stands.
local function hurtAllies(position: Vector3, radius: number, fraction: number): (number, Vector3?)
	local count, worst, worstFraction = 0, nil, math.huge
	local function consider(root: BasePart, humanoid: Humanoid)
		if (root.Position - position).Magnitude <= radius then
			local f = humanoid.Health / math.max(1, humanoid.MaxHealth)
			if f < fraction then
				count += 1
				if f < worstFraction then
					worst, worstFraction = root.Position, f
				end
			end
		end
	end
	for _, target in ctx.Players.activeTargets() do
		consider(target.Root, target.Humanoid)
	end
	for _, other in BotService.activeTargets() do
		if other.Root and other.Humanoid then
			consider(other.Root, other.Humanoid)
		end
	end
	return count, worst
end

local function downedWithin(position: Vector3, radius: number): number
	local count = 0
	for _, player in game:GetService("Players"):GetPlayers() do
		local root = Util.getRoot(player.Character)
		if ctx.Players.isDowned(player) and root and (root.Position - position).Magnitude <= radius then
			count += 1
		end
	end
	for _, other in bots do
		if other.Downed and other.Root and (other.Root.Position - position).Magnitude <= radius then
			count += 1
		end
	end
	return count
end

local function tryAbilities(bot: Bot, target: any)
	local actor = bot.Actor
	if ctx.Combat.isBusy(actor) then
		return
	end
	local root = bot.Root :: BasePart
	local humanoid = bot.Humanoid :: Humanoid
	local position = root.Position
	local healthFraction = humanoid.Health / humanoid.MaxHealth
	-- Roll away when hurt and something is right on top of us.
	local threat = nearestZombie(position, 6)
	if threat and healthFraction < 0.35 and ctx.Combat.stamina(actor) > 30 and ctx.Combat.dodge(actor) then
		roll(bot, { Distance = Config.Movement.DodgeDistance, Duration = Config.Movement.DodgeDuration }, Util.flatUnit(position - threat.Root.Position))
		return
	end
	for _, slot in { "Q", "E", "F" } do
		if ctx.Combat.cooldownLeft(actor, slot) <= 0 then
			local ability = bot.Hero.Abilities[slot]
			local kind = ability.Kind
			local use, aim = false, nil
			if kind == "Slam" then
				local count, boss = countWithin(position, ability.Radius * 0.8)
				use = count >= 3 or boss
			elseif kind == "Spin" then
				use = countWithin(position, ability.Radius) >= 3
			elseif kind == "Guard" then
				use = healthFraction < 0.45 and countWithin(position, 10) >= 2
			elseif kind == "Grenade" then
				aim = bestCluster(position, 55, 3)
				use = aim ~= nil
			elseif kind == "Stim" then
				use = healthFraction < 0.55
			elseif kind == "Overdrive" then
				local count, boss = countWithin(position, 45)
				use = count >= 6 or boss
			elseif kind == "AxeThrow" then
				if target and (target.Root.Position - position).Magnitude <= 60 then
					use = target.Config.Boss or countWithin(target.Root.Position, 12) >= 2
					aim = target.Root.Position
				end
			elseif kind == "Rage" then
				local count, boss = countWithin(position, 16)
				use = count >= 4 or boss
			elseif kind == "HealGrenade" then
				local hurt, where = hurtAllies(position, 50, 0.7)
				use = hurt >= 1 and where ~= nil
				aim = where
			elseif kind == "MedStation" then
				local hurt = hurtAllies(position, ability.Radius, 0.8)
				use = (hurt >= 2 or healthFraction < 0.6) and countWithin(position, 35) >= 2
			elseif kind == "RevivePulse" then
				local hurt = hurtAllies(position, ability.Radius, 0.4)
				use = downedWithin(position, ability.Radius) >= 1 or hurt >= 2
			elseif kind == "Mine" then
				-- Plant mines in the path of an approaching group, not under our own feet mid-melee.
				use = countWithin(position, 35) >= 2 and nearestZombie(position, 8) == nil
				aim = bestCluster(position, 35, 2)
			elseif kind == "Mark" then
				local count, boss = countWithin(position, ability.Radius * 0.8)
				use = count >= 6 or boss
			elseif kind == "Barrier" then
				aim = bestCluster(position, 25, 3)
				use = aim ~= nil and healthFraction < 0.9
			end
			if use then
				if aim then
					face(bot, aim)
				end
				if ctx.Combat.ability(actor, slot, aim) then
					return
				end
			end
		end
	end
end

local function findDownedAlly(bot: Bot, position: Vector3, radius: number): (any, Vector3?)
	for _, player in game:GetService("Players"):GetPlayers() do
		if ctx.Players.isDowned(player) then
			local root = Util.getRoot(player.Character)
			if root and (root.Position - position).Magnitude <= radius then
				return player, root.Position
			end
		end
	end
	for _, other in bots do
		if other ~= bot and other.Downed and other.Root and (other.Root.Position - position).Magnitude <= radius then
			return other, other.Root.Position
		end
	end
	return nil, nil
end

local function clearRevive(bot: Bot)
	bot.ReviveTarget = nil
	bot.ReviveStart = nil
	if bot.Model and bot.Model:GetAttribute("AnimState") == "Revive" then
		bot.Model:SetAttribute("AnimState", nil)
	end
end

local function handleRevive(bot: Bot, position: Vector3, t: number): boolean
	if countWithin(position, 9) >= 3 then
		clearRevive(bot)
		return false
	end
	local ally, allyPosition = findDownedAlly(bot, position, 45)
	if not ally or not allyPosition then
		clearRevive(bot)
		return false
	end
	if bot.ReviveTarget ~= ally then
		clearRevive(bot)
		bot.ReviveTarget = ally
	end
	if Util.flat(allyPosition - position).Magnitude > 4.5 then
		bot.ReviveStart = nil
		moveTo(bot, allyPosition)
		return true
	end
	stop(bot)
	face(bot, allyPosition)
	if not bot.ReviveStart then
		bot.ReviveStart = t
		if bot.Model then
			bot.Model:SetAttribute("AnimState", "Revive")
		end
	elseif t - bot.ReviveStart >= Config.ReviveHoldDuration then
		if typeof(ally) == "Instance" then
			ctx.Players.revive(ally, nil, "Bot " .. bot.Name)
		else
			BotService.revive(ally, "Bot " .. bot.Name)
		end
		clearRevive(bot)
	end
	return true
end

local function checkStuck(bot: Bot, t: number)
	if t < bot.NextStuckCheck or not bot.Root or not bot.Humanoid then
		return
	end
	bot.NextStuckCheck = t + 2
	local position = bot.Root.Position
	if bot.LastMoveTarget and (position - bot.StuckFrom).Magnitude < 1.5 then
		bot.StuckChecks += 1
		bot.Humanoid.Jump = true
		if bot.StuckChecks >= 3 then
			bot.Root.CFrame += Util.flatUnit(bot.LastMoveTarget - position) * 5 + Vector3.new(0, 2, 0)
			bot.StuckChecks = 0
		end
	else
		bot.StuckChecks = 0
	end
	bot.StuckFrom = position
	if position.Y < -30 then
		bot.Humanoid.Health = 0
	end
end

local function fight(bot: Bot, target: any, t: number)
	local root = bot.Root :: BasePart
	local position = root.Position
	local targetPosition = target.Root.Position
	local distance = Util.flat(targetPosition - position).Magnitude - target.Radius
	local primary = bot.Hero.Primary
	if primary.Type == "Melee" then
		local reach = primary.Combo[1].Range * ctx.Stats.get(bot, "MeleeReach") * 0.75
		if distance > reach then
			moveTo(bot, targetPosition)
			return
		end
		stop(bot)
		face(bot, targetPosition)
		if t - bot.LastPrimary > primary.ComboReset then
			bot.ComboIndex = 1
		else
			bot.ComboIndex = bot.ComboIndex % #primary.Combo + 1
		end
		-- Heavy attack into a crowd when there's stamina to spare.
		if bot.Hero.Heavy and ctx.Combat.stamina(bot.Actor) > 60 and countWithin(targetPosition, 8) >= 2 and rng:NextNumber() < 0.3 then
			if ctx.Combat.heavy(bot.Actor) then
				bot.LastPrimary = t
				return
			end
		end
		if ctx.Combat.primary(bot.Actor, targetPosition, bot.ComboIndex) then
			bot.LastPrimary = t
		end
	else
		-- Each gun has a range the bot likes to fight at: close for the SMG and the cannon, far
		-- for the rail rifle.
		local preferred = primary.BotRange or 40
		if distance > preferred then
			moveTo(bot, targetPosition)
			return
		elseif distance < math.max(9, preferred * 0.3) then
			moveTo(bot, position + Util.flatUnit(position - targetPosition) * 10)
		else
			stop(bot)
		end
		face(bot, targetPosition)
		ctx.Combat.primary(bot.Actor, targetPosition + Vector3.new(0, target.Radius * 0.4, 0), nil, { Ads = true })
	end
end

-- During extraction, bots walk the stage's route (base → gate → landing zone) instead of
-- straight at the landing zone through walls. The next waypoint is the end of the route
-- segment the bot is closest to, so a bot that was knocked aside or respawned rejoins it.
local function extractionWaypoint(position: Vector3): Vector3
	local landing: Vector3 = ctx.Map.LandingZone
	local route = ctx.Map.ExtractionRoute
	if typeof(route) ~= "table" or #route == 0 then
		return landing
	end
	local points: { Vector3 } = { ctx.Map.CorePosition }
	for _, point in route do
		table.insert(points, point)
	end
	if Util.flat(points[#points] - landing).Magnitude > 1 then
		table.insert(points, landing)
	end
	local here = Util.flat(position)
	local best, bestDistance = #points, math.huge
	for i = 1, #points - 1 do
		local a, b = Util.flat(points[i]), Util.flat(points[i + 1])
		local ab = b - a
		local along = if ab.Magnitude > 0.01 then math.clamp((here - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
		local distance = (a + ab * along - here).Magnitude
		-- On a near-tie (standing on a waypoint) the later segment wins, so bots move on.
		if distance <= bestDistance + 0.5 then
			best, bestDistance = i + 1, math.min(distance, bestDistance)
		end
	end
	return points[best]
end

local function think(bot: Bot, t: number)
	if not BotService.isActive(bot) then
		return
	end
	local root = bot.Root :: BasePart
	local position = root.Position
	checkStuck(bot, t)
	if handleRevive(bot, position, t) then
		return
	end
	local phase = GameState.get("Phase")
	local melee = bot.Hero.Primary.Type == "Melee"
	local engage = if melee then 32 else math.max(55, (bot.Hero.Primary.BotRange or 40) + 15)
	local target = nearestZombie(position, engage)
	if not target and (phase == "Wave" or phase == "Prep") then
		-- Defend the gate even if the zombie is a little beyond our own reach.
		target = nearestZombie(bot.Post, engage)
	end
	tryAbilities(bot, target)
	if ctx.Combat.isBusy(bot.Actor) then
		return
	end
	if phase == "Extraction" then
		local landing = ctx.Map.LandingZone
		if Util.flat(landing - position).Magnitude > Config.LandingZoneRadius * 0.6 then
			if target and (target.Root.Position - position).Magnitude < 10 then
				fight(bot, target, t)
			else
				local waypoint = extractionWaypoint(position)
				local spread = if waypoint == landing then 6 else 1.5
				moveTo(bot, waypoint + Vector3.new(rng:NextNumber(-spread, spread), 0, rng:NextNumber(-spread, spread)))
			end
			return
		end
	end
	if target then
		fight(bot, target, t)
		return
	end
	if phase == "Wave" or phase == "Prep" then
		if Util.flat(bot.Post - position).Magnitude > 8 then
			moveTo(bot, bot.Post + Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5)))
		else
			stop(bot)
		end
	else
		stop(bot)
	end
end

function BotService.init(context)
	ctx = context
	folder = Instance.new("Folder")
	folder.Name = "Bots"
	folder.Parent = workspace
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < TICK or BotService.Paused then
			return
		end
		accumulator = 0
		local t = now()
		for _, bot in table.clone(bots) do
			local ok, err = pcall(think, bot, t)
			if not ok then
				warn("[BotService] " .. tostring(err))
			end
		end
	end)
end

return BotService
