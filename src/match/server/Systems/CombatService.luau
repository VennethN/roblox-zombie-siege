-- Hero attacks and abilities, for players and bots alike. A player's client plays the animation straight
-- away and asks the server; bots ask directly. The server checks cooldowns, waits for the animation's
-- impact time, works out what was hit and applies card stats (StatsService).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local Projectiles = require(script.Parent.Projectiles)
local Shields = require(script.Parent.Shields)

local CombatService = {}

-- Who is fighting: a player or a bot. Attributes (ammo, cooldowns) live on the player or the bot model.
export type Actor = {
	Key: any,
	Player: Player?,
	UserId: number,
	character: () -> Model?,
	hero: () -> any,
	attrs: () -> Instance?,
	isActive: () -> boolean,
	heal: (amount: number) -> (),
	baseSpeed: () -> number,
}

type CState = {
	Token: number,
	NextPrimary: number,
	LastShot: number,
	FireRight: boolean,
	BusyUntil: number,
	CommitUntil: number,
	SpinUntil: number,
	ComboIndex: number,
	LastSwing: number,
	ShotCredit: number,
	ReloadToken: number,
	OverdriveUntil: number,
	OverdriveMultiplier: number,
	OverdriveDamage: number,
	OverdrivePierce: number,
	OverdriveReduction: number,
	RageUntil: number,
	RageMultiplier: number,
	RageLifesteal: number,
	GuardUntil: number,
	GuardReduction: number,
	InvulnerableUntil: number,
	Stamina: number,
	StaminaSpentAt: number,
	Sprinting: boolean,
	Actor: any,
}

local ctx: any
local states: { [any]: CState } = {}
local playerActors: { [Player]: Actor } = {}
local rng = Random.new()

local function now(): number
	return GameState.now()
end

-- Marks an attack or ability whose cost is paid and whose hit lands after `delay`; dodging
-- can't cancel it before then.
local function commitUntil(state: CState, delay: number)
	state.CommitUntil = math.max(state.CommitUntil, now() + delay)
end

local function getState(key: any): CState
	local state = states[key]
	if not state then
		state = {
			Token = 0,
			NextPrimary = 0,
			LastShot = 0,
			FireRight = false,
			BusyUntil = 0,
			CommitUntil = 0,
			SpinUntil = 0,
			ComboIndex = 0,
			LastSwing = 0,
			ShotCredit = 0,
			ReloadToken = 0,
			OverdriveUntil = 0,
			OverdriveMultiplier = 1,
			OverdriveDamage = 1,
			OverdrivePierce = 0,
			OverdriveReduction = 0,
			RageUntil = 0,
			RageMultiplier = 1,
			RageLifesteal = 0,
			GuardUntil = 0,
			GuardReduction = 0,
			InvulnerableUntil = 0,
			Stamina = Config.Stamina.Max,
			StaminaSpentAt = 0,
			Sprinting = false,
			Actor = nil,
		}
		states[key] = state
	end
	return state
end

-- State for an actor (remembers the actor, so stamina can be published on its attributes).
local function stateOf(actor: Actor): CState
	local state = getState(actor.Key)
	state.Actor = actor
	return state
end

local function stat(actor: Actor, name: string): number
	return ctx.Stats.get(actor.Key, name)
end

local function getAttr(actor: Actor, name: string): any
	local holder = actor.attrs()
	return holder and holder:GetAttribute(name)
end

local function setAttr(actor: Actor, name: string, value: any)
	local holder = actor.attrs()
	if holder then
		holder:SetAttribute(name, value)
	end
end

function CombatService.actorForPlayer(player: Player): Actor
	local existing = playerActors[player]
	if existing then
		return existing
	end
	local actor: Actor = {
		Key = player,
		Player = player,
		UserId = player.UserId,
		character = function()
			return player.Character
		end,
		hero = function()
			return ctx.Players.heroOf(player)
		end,
		attrs = function()
			return player
		end,
		isActive = function()
			return ctx.Players.isActive(player)
		end,
		heal = function(amount)
			ctx.Players.heal(player, amount)
		end,
		baseSpeed = function()
			local hero = ctx.Players.heroOf(player)
			return (if hero then hero.WalkSpeed else 16) + ctx.Stats.get(player, "MoveSpeed")
		end,
	}
	playerActors[player] = actor
	return actor
end

---------------------------------------------------------------------------------------------------
-- State shared with the damage code in PlayerService and BotService

function CombatService.isGuarding(key: any): boolean
	local state = states[key]
	return state ~= nil and now() < state.GuardUntil
end

function CombatService.setInvulnerable(key: any, duration: number)
	local state = getState(key)
	state.InvulnerableUntil = math.max(state.InvulnerableUntil, now() + duration)
end

-- Multiplier for damage this actor takes (0 = immune right now).
function CombatService.incomingMultiplier(key: any): number
	local state = states[key]
	local t = now()
	if state and t < state.InvulnerableUntil then
		return 0
	end
	local multiplier = ctx.Stats.get(key, "DamageTaken")
	if state and t < state.GuardUntil then
		multiplier *= 1 - state.GuardReduction
	end
	if state and t < state.OverdriveUntil then
		multiplier *= 1 - state.OverdriveReduction
	end
	return multiplier
end

function CombatService.isBusy(actor: Actor): boolean
	local state = stateOf(actor)
	local t = now()
	return t < state.BusyUntil or t < state.SpinUntil
end

function CombatService.cooldownLeft(actor: Actor, slot: string): number
	return math.max(0, (getAttr(actor, "CD_" .. slot) or 0) - now())
end

function CombatService.magazineSize(actor: Actor): number?
	local hero = actor.hero()
	if not hero or hero.Primary.Type ~= "Gun" then
		return nil
	end
	return math.floor(hero.Primary.MagSize * stat(actor, "MagSize") + 0.5)
end

local function setSpeed(actor: Actor, speed: number)
	local humanoid = Util.getHumanoid(actor.character())
	if humanoid then
		Util.setWalkSpeed(humanoid, speed)
	end
end
CombatService.setSpeed = setSpeed

---------------------------------------------------------------------------------------------------
-- Stamina

function CombatService.stamina(actor: Actor): number
	return stateOf(actor).Stamina
end

-- Spends stamina for an action. Like Dark Souls, any action is allowed while there is some stamina
-- left; it just can't go below zero.
function CombatService.spendStamina(actor: Actor, cost: number): boolean
	local state = stateOf(actor)
	if state.Stamina <= 0 then
		return false
	end
	state.Stamina = math.max(0, state.Stamina - cost)
	state.StaminaSpentAt = now()
	return true
end

function CombatService.setSprinting(actor: Actor, sprinting: boolean)
	local state = stateOf(actor)
	state.Sprinting = sprinting and state.Stamina > 0 and actor.isActive()
	setAttr(actor, "Sprinting", state.Sprinting)
end

function CombatService.resetActor(actor: Actor)
	local state = stateOf(actor)
	state.Stamina = Config.Stamina.Max
	state.Sprinting = false
	setAttr(actor, "MaxStamina", Config.Stamina.Max)
	setAttr(actor, "Stamina", Config.Stamina.Max)
	state.Token += 1
	state.NextPrimary = 0
	state.BusyUntil = 0
	state.SpinUntil = 0
	state.ReloadToken += 1
	state.OverdriveUntil = 0
	state.RageUntil = 0
	state.GuardUntil = 0
	state.InvulnerableUntil = 0
	for _, slot in { "Q", "E", "F" } do
		setAttr(actor, "CD_" .. slot, 0)
	end
	setAttr(actor, "OverdriveUntil", nil)
	setAttr(actor, "GuardUntil", nil)
	local size = CombatService.magazineSize(actor)
	setAttr(actor, "MaxAmmo", size)
	setAttr(actor, "Ammo", size)
	setAttr(actor, "Reloading", false)
	local hero = actor.hero()
	-- Players carry reserve ammo; bots have unlimited reserves.
	local reserve = if actor.Player and hero and hero.Primary.ReserveAmmo then hero.Primary.ReserveAmmo else nil
	setAttr(actor, "ReserveAmmo", reserve)
	setAttr(actor, "MaxReserveAmmo", reserve)
	local character = actor.character()
	if character then
		character:SetAttribute("RageUntil", nil)
	end
end

-- Fills the reserve ammo back up. Returns false if this actor has no gun.
function CombatService.refillReserve(actor: Actor): boolean
	local hero = actor.hero()
	if not hero or hero.Primary.Type ~= "Gun" then
		return false
	end
	if actor.Player and hero.Primary.ReserveAmmo then
		setAttr(actor, "ReserveAmmo", hero.Primary.ReserveAmmo)
	end
	return true
end

function CombatService.resetPlayer(player: Player)
	CombatService.resetActor(CombatService.actorForPlayer(player))
end

-- Stops anything in progress (used when an actor is downed).
function CombatService.cancel(key: any)
	local state = getState(key)
	state.Token += 1
	state.SpinUntil = 0
	state.GuardUntil = 0
end

---------------------------------------------------------------------------------------------------
-- Dealing damage

local function hitZombie(actor: Actor, entry: any, amount: number, knockback: Vector3?, headshot: boolean?): number
	local state = stateOf(actor)
	local t = now()
	local multiplier = stat(actor, "Damage")
	if t < state.RageUntil then
		multiplier *= state.RageMultiplier
	end
	if entry.Config.Boss then
		multiplier *= stat(actor, "BossDamage")
	end
	if entry.Humanoid.Health < entry.Humanoid.MaxHealth * 0.3 then
		multiplier *= 1 + stat(actor, "Execute")
	end
	local crit = rng:NextNumber() < stat(actor, "CritChance")
	if crit then
		multiplier *= 2
	end
	local dealt = ctx.Zombies.damage(entry, amount * multiplier, actor, knockback, crit)
	if dealt > 0 then
		if actor.Player then
			ctx.Players.addDamageDealt(actor.Player, dealt)
			;(Remotes.get("Fx") :: any):FireClient(actor.Player, "HitMarker", { Kill = entry.Dead == true, Headshot = headshot == true })
		end
		local lifesteal = stat(actor, "Lifesteal") + (if t < state.RageUntil then state.RageLifesteal else 0)
		if lifesteal > 0 then
			actor.heal(dealt * lifesteal)
		end
	end
	return dealt
end

-- Every zombie whose body is within `range` of the actor and inside the `arc` (degrees) in front.
local function meleeArc(actor: Actor, root: BasePart, range: number, arc: number, damage: number, knockback: number?): number
	local origin = root.Position
	local forward = Util.flatUnit(root.CFrame.LookVector)
	local cosHalf = math.cos(math.rad(arc / 2))
	local hits = 0
	for _, entry in ctx.Zombies.queryRadius(origin, range + 6) do
		local offset = Util.flat(entry.Root.Position - origin)
		local distance = offset.Magnitude
		if distance - entry.Radius <= range and math.abs(entry.Root.Position.Y - origin.Y) < 8 + entry.Radius then
			local direction = if distance > 0.01 then offset.Unit else forward
			if direction:Dot(forward) >= cosHalf or distance < entry.Radius + 2 then
				hitZombie(actor, entry, damage, if knockback then direction * knockback else nil)
				hits += 1
			end
		end
	end
	return hits
end

local function areaDamage(actor: Actor, center: Vector3, radius: number, damage: number, knockback: number?, falloff: boolean?)
	for _, entry in ctx.Zombies.queryRadius(center, radius + 4) do
		local offset = entry.Root.Position - center
		local distance = math.max(0, offset.Magnitude - entry.Radius)
		if distance <= radius then
			local scale = if falloff then 1 - 0.5 * (distance / radius) else 1
			local direction = Util.flatUnit(offset)
			hitZombie(actor, entry, damage * scale, if knockback then direction * knockback * scale else nil)
		end
	end
end

-- Raycast parameters that skip every hero (players and bots), defenders and projectiles.
local function characterParams(extra: { Instance }?): RaycastParams
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	for _, name in { "Defenders", "Projectiles", "Bots" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	for _, inst in extra or {} do
		table.insert(exclude, inst)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	return params
end
CombatService.characterParams = characterParams

local function spread(direction: Vector3, degrees: number): Vector3
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber(0, math.pi * 2)
	return (cf * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

local function startReload(actor: Actor)
	local hero = actor.hero()
	if not hero or hero.Primary.Type ~= "Gun" or getAttr(actor, "Reloading") then
		return
	end
	local primary = hero.Primary
	local size = CombatService.magazineSize(actor) or primary.MagSize
	local ammo = getAttr(actor, "Ammo") or 0
	local reserve = getAttr(actor, "ReserveAmmo")
	-- A tactical reload keeps the round in the chamber (size + 1); an empty one doesn't.
	local capacity = if ammo > 0 then size + 1 else size
	if ammo >= capacity or (reserve ~= nil and reserve <= 0) then
		return
	end
	local state = stateOf(actor)
	state.ReloadToken += 1
	local token = state.ReloadToken
	setAttr(actor, "Reloading", true)
	local duration = if ammo > 0 then primary.ReloadTime else (primary.EmptyReloadTime or primary.ReloadTime)
	task.delay(duration / stat(actor, "ReloadSpeed"), function()
		if state.ReloadToken ~= token then
			return
		end
		local current = getAttr(actor, "Ammo") or 0
		local currentReserve = getAttr(actor, "ReserveAmmo")
		local take = capacity - current
		if currentReserve ~= nil then
			take = math.min(take, currentReserve)
			setAttr(actor, "ReserveAmmo", currentReserve - take)
		end
		setAttr(actor, "Ammo", current + math.max(0, take))
		setAttr(actor, "Reloading", false)
	end)
end
CombatService.reload = startReload

local function finishReloadNow(actor: Actor)
	local state = stateOf(actor)
	state.ReloadToken += 1
	local size = CombatService.magazineSize(actor)
	if size then
		local current = getAttr(actor, "Ammo") or 0
		local reserve = getAttr(actor, "ReserveAmmo")
		local take = math.max(0, size - current)
		if reserve ~= nil then
			take = math.min(take, reserve)
			setAttr(actor, "ReserveAmmo", reserve - take)
		end
		setAttr(actor, "MaxAmmo", size)
		setAttr(actor, "Ammo", current + take)
	end
	setAttr(actor, "Reloading", false)
end

local function handPosition(character: Model, handName: string, fallback: Vector3): Vector3
	local hand = character:FindFirstChild(handName)
	return if hand and hand:IsA("BasePart") then hand.Position else fallback
end

-- The muzzle of the gun in `handName` (the model's Muzzle attachment), or the hand.
local function muzzlePosition(character: Model, handName: string, fallback: Vector3): Vector3
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Hand") == handName then
			local muzzle = child:FindFirstChild("Muzzle", true)
			if muzzle and muzzle:IsA("Attachment") then
				return muzzle.WorldPosition
			end
		end
	end
	return handPosition(character, handName, fallback)
end

---------------------------------------------------------------------------------------------------
-- Primary attacks

export type ShotOptions = { Ads: boolean?, Moving: boolean? }

-- Returns true if the attack happened. `comboIndex` is the melee combo step the client played.
function CombatService.primary(actor: Actor, aimPoint: Vector3, comboIndex: number?, options: ShotOptions?): boolean
	local hero = actor.hero()
	local character = actor.character()
	local root = Util.getRoot(character)
	local head = character and character:FindFirstChild("Head")
	if not (hero and character and root and head and head:IsA("BasePart")) or not actor.isActive() then
		return false
	end
	local state = stateOf(actor)
	local t = now()
	if t < state.BusyUntil or t < state.SpinUntil then
		return false
	end
	local primary = hero.Primary
	if primary.Type == "Melee" then
		if t < state.NextPrimary - 0.12 then
			return false
		end
		-- The server keeps the combo: the next step only follows a swing inside the combo
		-- window. The client's step is accepted only when it is that step or a fresh start.
		local expected = if t - state.LastSwing <= primary.ComboReset + 0.3 then state.ComboIndex % #primary.Combo + 1 else 1
		local index = expected
		if comboIndex == 1 then
			index = 1
		end
		local step = primary.Combo[index]
		if not CombatService.spendStamina(actor, step.Stamina or Config.Stamina.LightAttackCost) then
			return false
		end
		state.Sprinting = false
		state.ComboIndex = index
		state.LastSwing = t
		state.NextPrimary = t + step.Recover / stat(actor, "AttackSpeed")
		local token = state.Token
		commitUntil(state, step.Impact)
		if not actor.Player then
			GameState.playAnim(character, step.Anim, 1)
		end
		task.delay(step.Impact, function()
			if state.Token ~= token or not actor.isActive() then
				return
			end
			local currentRoot = Util.getRoot(actor.character())
			if currentRoot then
				meleeArc(actor, currentRoot, step.Range * stat(actor, "MeleeReach"), step.Arc, step.Damage, step.Knockback)
				GameState.fx("Swing", { Position = currentRoot.Position + currentRoot.CFrame.LookVector * 3, Sound = hero.Primary.SwingSound }, actor.Player)
			end
		end)
		return true
	elseif primary.Type == "Gun" then
		if state.Sprinting then
			return false
		end
		local overdrive = t < state.OverdriveUntil
		local rate = primary.FireRate * stat(actor, "AttackSpeed") * (if overdrive then state.OverdriveMultiplier else 1)
		-- Shot credit builds up with time and each shot spends one interval, so network
		-- jitter can bunch two shots together but the average rate never beats the gun's.
		local interval = 1 / rate
		local credit = math.min(state.ShotCredit + (t - state.LastShot), interval * 2)
		if credit < interval * 0.9 then
			return false
		end
		if getAttr(actor, "Reloading") and not overdrive then
			return false
		end
		local ammo = getAttr(actor, "Ammo") or 0
		if not overdrive then
			if ammo <= 0 then
				startReload(actor)
				return false
			end
			ammo -= 1
			setAttr(actor, "Ammo", ammo)
		end
		state.LastShot = t
		state.ShotCredit = credit - interval
		state.FireRight = not state.FireRight
		if not actor.Player then
			GameState.playAnim(character, if state.FireRight then primary.FireAnims[1] else primary.FireAnims[2], 1)
		end
		local origin = head.Position
		local direction = aimPoint - origin
		if direction.Magnitude < 1 then
			direction = root.CFrame.LookVector
		end
		-- Movement is checked on the server too: a fast-moving player is never steady, and
		-- nobody sprints while aiming down sights.
		local flatSpeed = Util.flat(root.AssemblyLinearVelocity).Magnitude
		local ads = options ~= nil and options.Ads == true and flatSpeed <= (hero.WalkSpeed or 16) * 1.15
		local moving = (options ~= nil and options.Moving == true) or flatSpeed > 4
		local spreadDegrees = if ads then (primary.AdsSpread or primary.Spread or 0.5) else (primary.HipSpread or primary.Spread or 2)
		if moving and not ads then
			spreadDegrees += primary.MoveSpread or 0
		end
		direction = spread(direction.Unit, spreadDegrees) * primary.Range
		-- A piercing shot carries on through each zombie it hits, up to `pierce` more of them.
		local pierce = (primary.Pierce or 0) + math.floor(stat(actor, "Pierce")) + (if overdrive then state.OverdrivePierce else 0)
		local damageScale = if overdrive then state.OverdriveDamage else 1
		local params = characterParams()
		local from = origin
		local remaining = direction
		local hitPosition = origin + direction
		for _ = 0, pierce do
			local result = workspace:Raycast(from, remaining, params)
			if not result then
				hitPosition = from + remaining
				break
			end
			hitPosition = result.Position
			local entry = ctx.Zombies.fromPart(result.Instance)
			if not entry then
				break
			end
			local damage = primary.Damage
			-- Damage falls off between FalloffStart and FalloffEnd.
			if primary.FalloffStart and primary.FalloffEnd and primary.MinDamage then
				local distance = (result.Position - origin).Magnitude
				local alpha = math.clamp((distance - primary.FalloffStart) / (primary.FalloffEnd - primary.FalloffStart), 0, 1)
				damage = primary.Damage + (primary.MinDamage - primary.Damage) * alpha
			end
			local headshot = result.Instance.Name == "Head"
			if headshot then
				damage *= primary.HeadshotMultiplier
			end
			hitZombie(actor, entry, damage * damageScale, nil, headshot)
			params:AddToFilter(entry.Model)
			local travelled = (result.Position - origin).Magnitude
			if travelled >= primary.Range then
				break
			end
			from = result.Position
			remaining = direction.Unit * (primary.Range - travelled)
		end
		local muzzle = if #hero.Weapons == 1
			then muzzlePosition(character, hero.Weapons[1].Hand, origin)
			else muzzlePosition(character, if state.FireRight then "RightHand" else "LeftHand", origin)
		GameState.fx("Tracer", { From = muzzle, To = hitPosition, Sound = primary.FireSound }, actor.Player)
		if not overdrive and ammo <= 0 then
			startReload(actor)
		end
		return true
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Abilities

local ABILITIES: { [string]: (Actor, CState, any, any, Vector3) -> () } = {}

ABILITIES.Slam = function(actor, state, _hero, ability, _aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	commitUntil(state, ability.Impact)
	task.delay(ability.Impact, function()
		local root = Util.getRoot(actor.character())
		if state.Token ~= token or not root or not actor.isActive() then
			return
		end
		local radius = ability.Radius * stat(actor, "Area")
		local center = root.Position + Util.flatUnit(root.CFrame.LookVector) * 3 - Vector3.new(0, 2.5, 0)
		areaDamage(actor, center, radius, ability.Damage, ability.Knockback, true)
		GameState.fx("Slam", { Position = center, Radius = radius })
	end)
end

ABILITIES.Spin = function(actor, state, _hero, ability, _aim)
	state.SpinUntil = now() + ability.Duration
	local token = state.Token
	local humanoid = Util.getHumanoid(actor.character())
	if humanoid then
		Util.setWalkSpeed(humanoid, actor.baseSpeed() + ability.SpeedBonus)
	end
	task.spawn(function()
		local ticks = math.floor(ability.Duration / ability.Tick)
		for _ = 1, ticks do
			task.wait(ability.Tick)
			if state.Token ~= token or not actor.isActive() then
				break
			end
			local root = Util.getRoot(actor.character())
			if root then
				areaDamage(actor, root.Position, ability.Radius * stat(actor, "Area"), ability.Damage, 12, false)
			end
		end
		if state.Token == token then
			state.SpinUntil = 0
		end
		local currentHumanoid = Util.getHumanoid(actor.character())
		if currentHumanoid and actor.isActive() then
			Util.setWalkSpeed(currentHumanoid, actor.baseSpeed())
		end
	end)
end

ABILITIES.Guard = function(actor, state, _hero, ability, _aim)
	local t = now()
	state.BusyUntil = t + ability.Duration
	state.GuardUntil = t + ability.Duration
	state.GuardReduction = ability.DamageReduction
	setAttr(actor, "GuardUntil", state.GuardUntil)
end

ABILITIES.Grenade = function(actor, state, _hero, ability, aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	commitUntil(state, ability.Release)
	task.delay(ability.Release, function()
		local character = actor.character()
		local root = Util.getRoot(character)
		if state.Token ~= token or not (character and root) or not actor.isActive() then
			return
		end
		local origin = handPosition(character, "LeftHand", root.Position) + Vector3.new(0, 1, 0)
		local target = aim
		local horizontal = Util.flat(target - origin)
		if horizontal.Magnitude > 90 then
			target = origin + horizontal.Unit * 90 + Vector3.new(0, target.Y - origin.Y, 0)
			horizontal = Util.flat(target - origin)
		end
		local gravity = 70
		local flightTime = math.max(0.3, horizontal.Magnitude / ability.Speed)
		local vertical = (target.Y - origin.Y + 0.5 * gravity * flightTime * flightTime) / flightTime
		local velocity = (if horizontal.Magnitude > 0.1 then horizontal.Unit * (horizontal.Magnitude / flightTime) else Vector3.zero)
			+ Vector3.new(0, vertical, 0)
		local radius = ability.Radius * stat(actor, "Area")
		Projectiles.launch({
			Origin = origin,
			Velocity = velocity,
			Gravity = gravity,
			Radius = 0.4,
			MaxTime = 4,
			Visual = ctx.Assets.clone("Grenade"),
			SpinAxis = Vector3.xAxis,
			SpinSpeed = 12,
			Params = characterParams(),
			OnEnd = function(position)
				areaDamage(actor, position, radius, ability.Damage, 45, true)
				GameState.fx("Explosion", { Position = position, Radius = radius })
			end,
		})
	end)
end

ABILITIES.Roll = function(actor, state, _hero, ability, _aim)
	state.BusyUntil = now() + ability.Duration
	CombatService.setInvulnerable(actor.Key, ability.Invulnerable)
	finishReloadNow(actor)
end

ABILITIES.Stim = function(actor, state, _hero, ability, _aim)
	state.BusyUntil = now() + (ability.Lock or 0.5)
	local token = state.Token
	local impact = ability.Impact or 0.3
	commitUntil(state, impact)
	task.delay(impact, function()
		local humanoid = Util.getHumanoid(actor.character())
		if state.Token ~= token or not humanoid or not actor.isActive() then
			return
		end
		actor.heal(humanoid.MaxHealth * ability.Heal)
		setSpeed(actor, actor.baseSpeed() + ability.SpeedBonus)
		local root = Util.getRoot(actor.character())
		if root then
			GameState.fx("Heal", { Position = root.Position })
		end
		task.delay(ability.Duration, function()
			if actor.isActive() then
				setSpeed(actor, actor.baseSpeed())
			end
		end)
	end)
end

-- Dead Eye, Overcharge and Siege Mode: for a while, faster fire with no reloading, and optionally
-- harder-hitting piercing shots, less damage taken and slower movement.
ABILITIES.Overdrive = function(actor, state, _hero, ability, _aim)
	local untilTime = now() + ability.Duration
	state.OverdriveUntil = untilTime
	state.OverdriveMultiplier = ability.FireRateMultiplier or 1
	state.OverdriveDamage = ability.DamageMultiplier or 1
	state.OverdrivePierce = ability.Pierce or 0
	state.OverdriveReduction = ability.DamageReduction or 0
	setAttr(actor, "OverdriveUntil", untilTime)
	finishReloadNow(actor)
	if ability.SpeedMultiplier then
		setSpeed(actor, actor.baseSpeed() * ability.SpeedMultiplier)
		task.delay(ability.Duration, function()
			if actor.isActive() and stateOf(actor).OverdriveUntil == untilTime then
				setSpeed(actor, actor.baseSpeed())
			end
		end)
	end
end

---------------------------------------------------------------------------------------------------
-- Support abilities (Medic, Marksman, Juggernaut)

-- Heals every active player and bot within `radius` of `center`. Returns how many were healed.
local function healAround(center: Vector3, radius: number, amount: number): number
	local count = 0
	for _, target in ctx.Players.activeTargets() do
		if (target.Root.Position - center).Magnitude <= radius then
			ctx.Players.heal(target.Player, amount)
			GameState.fx("Heal", { Position = target.Root.Position })
			count += 1
		end
	end
	for _, bot in ctx.Bots.activeTargets() do
		if bot.Root and (bot.Root.Position - center).Magnitude <= radius then
			ctx.Bots.heal(bot, amount)
			GameState.fx("Heal", { Position = bot.Root.Position })
			count += 1
		end
	end
	return count
end
CombatService.healAround = healAround
CombatService.areaDamage = areaDamage

-- Throws something along an arc to `aim` (at most 90 studs away) and calls `onLand` where it lands.
local function lob(actor: Actor, aim: Vector3, speed: number, visual: string, onLand: (Vector3) -> ())
	local character = actor.character()
	local root = Util.getRoot(character)
	if not (character and root) then
		return
	end
	local origin = handPosition(character, "LeftHand", root.Position) + Vector3.new(0, 1, 0)
	local target = aim
	local horizontal = Util.flat(target - origin)
	if horizontal.Magnitude > 90 then
		target = origin + horizontal.Unit * 90 + Vector3.new(0, target.Y - origin.Y, 0)
		horizontal = Util.flat(target - origin)
	end
	local gravity = 70
	local flightTime = math.max(0.3, horizontal.Magnitude / speed)
	local vertical = (target.Y - origin.Y + 0.5 * gravity * flightTime * flightTime) / flightTime
	local velocity = (if horizontal.Magnitude > 0.1 then horizontal.Unit * (horizontal.Magnitude / flightTime) else Vector3.zero)
		+ Vector3.new(0, vertical, 0)
	Projectiles.launch({
		Origin = origin,
		Velocity = velocity,
		Gravity = gravity,
		Radius = 0.4,
		MaxTime = 4,
		Visual = ctx.Assets.clone(visual),
		SpinAxis = Vector3.xAxis,
		SpinSpeed = 10,
		Params = characterParams(),
		OnEnd = onLand,
	})
end

-- Runs `fn` at the ability's impact time unless the actor was interrupted (dodge, death).
local function atImpact(actor: Actor, state: CState, ability: any, fn: (Model, BasePart) -> ())
	state.BusyUntil = now() + (ability.Lock or 0.5)
	local token = state.Token
	local impact = ability.Impact or ability.Release or 0.3
	commitUntil(state, impact)
	task.delay(impact, function()
		local character = actor.character()
		local root = Util.getRoot(character)
		if state.Token ~= token or not (character and root) or not actor.isActive() then
			return
		end
		fn(character :: Model, root :: BasePart)
	end)
end

-- Where on the ground something set down `distance` studs in front of `root` goes.
local function groundInFront(root: BasePart, distance: number): CFrame
	local forward = Util.flatUnit(root.CFrame.LookVector)
	local spot = root.Position + forward * distance
	local hit = workspace:Raycast(spot + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), characterParams())
	local y = if hit then hit.Position.Y else root.Position.Y - 3
	return CFrame.lookAt(Vector3.new(spot.X, y, spot.Z), Vector3.new(spot.X, y, spot.Z) + forward)
end

ABILITIES.HealGrenade = function(actor, state, _hero, ability, aim)
	atImpact(actor, state, ability, function()
		lob(actor, aim, ability.Speed, "MedCanister", function(position)
			healAround(position, ability.Radius * stat(actor, "Area"), ability.Heal * stat(actor, "HealPower"))
			GameState.fx("HealBurst", { Position = position, Radius = ability.Radius * stat(actor, "Area") })
		end)
	end)
end

ABILITIES.MedStation = function(actor, state, _hero, ability, _aim)
	atImpact(actor, state, ability, function(_character, root)
		ctx.Deployables.placeStation(actor, groundInFront(root, 3), ability)
	end)
end

ABILITIES.Mine = function(actor, state, _hero, ability, _aim)
	atImpact(actor, state, ability, function(_character, root)
		ctx.Deployables.placeMine(actor, groundInFront(root, 2.5), ability)
	end)
end

ABILITIES.Barrier = function(actor, state, _hero, ability, _aim)
	atImpact(actor, state, ability, function(_character, root)
		ctx.Defenders.placeBarrier(actor, groundInFront(root, ability.Distance or 8), ability)
	end)
end

ABILITIES.RevivePulse = function(actor, state, _hero, ability, _aim)
	atImpact(actor, state, ability, function(_character, root)
		local center = root.Position
		local radius = ability.Radius * stat(actor, "Area")
		local reviverName = if actor.Player then actor.Player.DisplayName else (actor.character() :: Model).Name
		-- Downed allies get up first, then everyone around is healed and their shields refilled.
		for _, player in Players:GetPlayers() do
			local otherRoot = Util.getRoot(player.Character)
			if ctx.Players.isDowned(player) and otherRoot and (otherRoot.Position - center).Magnitude <= radius then
				ctx.Players.revive(player, nil, reviverName)
			end
		end
		for _, bot in ctx.Bots.all() do
			if bot.Downed and bot.Root and (bot.Root.Position - center).Magnitude <= radius then
				ctx.Bots.revive(bot, reviverName)
			end
		end
		for _, target in ctx.Players.activeTargets() do
			if (target.Root.Position - center).Magnitude <= radius then
				ctx.Players.heal(target.Player, target.Humanoid.MaxHealth * ability.HealFraction * stat(actor, "HealPower"))
				Shields.refill(target.Player)
			end
		end
		for _, bot in ctx.Bots.activeTargets() do
			if bot.Root and bot.Humanoid and (bot.Root.Position - center).Magnitude <= radius then
				ctx.Bots.heal(bot, bot.Humanoid.MaxHealth * ability.HealFraction * stat(actor, "HealPower"))
				Shields.refill(bot)
			end
		end
		GameState.fx("Pulse", { Position = center, Radius = radius, Color = Color3.fromRGB(90, 230, 140) })
	end)
end

ABILITIES.Mark = function(actor, state, _hero, ability, _aim)
	atImpact(actor, state, ability, function(_character, root)
		local center = root.Position
		local radius = ability.Radius * stat(actor, "Area")
		local untilTime = now() + ability.Duration
		for _, entry in ctx.Zombies.queryRadius(center, radius) do
			ctx.Zombies.mark(entry, untilTime, ability.DamageBonus)
		end
		GameState.fx("Pulse", { Position = center, Radius = radius, Color = Color3.fromRGB(170, 120, 255) })
	end)
end

local function setWeaponHidden(character: Model, handName: string, hidden: boolean)
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Hand") == handName then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = if hidden then 1 else 0
				end
			end
		end
	end
end

ABILITIES.AxeThrow = function(actor, state, _hero, ability, aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	commitUntil(state, ability.Release)
	task.delay(ability.Release, function()
		local character = actor.character()
		local root = Util.getRoot(character)
		if state.Token ~= token or not (character and root) or not actor.isActive() then
			return
		end
		local origin = handPosition(character, "RightHand", root.Position) + Vector3.new(0, 1, 0)
		local direction = aim - origin
		if direction.Magnitude < 1 then
			direction = root.CFrame.LookVector
		end
		direction = direction.Unit
		local hit: { [any]: boolean } = {}
		local zombiesFolder = workspace:FindFirstChild("Zombies")
		local flightTime = ability.Range / ability.Speed
		setWeaponHidden(character, "RightHand", true)
		task.delay(flightTime + 0.25, function()
			if character.Parent then
				setWeaponHidden(character, "RightHand", false)
			end
		end)
		Projectiles.launch({
			Origin = origin,
			Velocity = direction * ability.Speed,
			Gravity = 0,
			Radius = 0.5,
			MaxTime = flightTime,
			Visual = ctx.Assets.clone("BattleAxe"),
			SpinAxis = Vector3.xAxis,
			SpinSpeed = -25,
			Params = characterParams(if zombiesFolder then { zombiesFolder } else nil),
			OnStep = function(from, to)
				local segment = to - from
				for _, entry in ctx.Zombies.queryRadius((from + to) / 2, segment.Magnitude / 2 + 8) do
					if not hit[entry] then
						local p = entry.Root.Position
						local t = if segment.Magnitude > 0 then math.clamp((p - from):Dot(segment) / segment:Dot(segment), 0, 1) else 0
						if (p - (from + segment * t)).Magnitude <= entry.Radius + 2.5 then
							hit[entry] = true
							hitZombie(actor, entry, ability.Damage, direction * 20)
						end
					end
				end
				return false
			end,
		})
	end)
end

ABILITIES.Rage = function(actor, state, _hero, ability, _aim)
	local t = now()
	state.BusyUntil = t + 0.6
	state.RageUntil = t + ability.Duration
	state.RageMultiplier = ability.DamageMultiplier
	state.RageLifesteal = ability.Lifesteal
	local character = actor.character()
	if character then
		character:SetAttribute("RageUntil", state.RageUntil)
	end
end

-- Heavy melee attack (right mouse for melee heroes). Returns true if it happened.
function CombatService.heavy(actor: Actor): boolean
	local hero = actor.hero()
	local heavy = hero and hero.Heavy
	local character = actor.character()
	if not (heavy and character) or not actor.isActive() then
		return false
	end
	local state = stateOf(actor)
	local t = now()
	if t < state.BusyUntil or t < state.SpinUntil or t < state.NextPrimary - 0.12 then
		return false
	end
	if not CombatService.spendStamina(actor, heavy.Stamina) then
		return false
	end
	state.Sprinting = false
	local recover = heavy.Recover / stat(actor, "AttackSpeed")
	state.NextPrimary = t + recover
	state.BusyUntil = t + recover * 0.8
	if not actor.Player then
		GameState.playAnim(character, heavy.Anim, 1)
	end
	local token = state.Token
	commitUntil(state, heavy.Impact)
	task.delay(heavy.Impact, function()
		if state.Token ~= token or not actor.isActive() then
			return
		end
		local root = Util.getRoot(actor.character())
		if root then
			meleeArc(actor, root, heavy.Range * stat(actor, "MeleeReach"), heavy.Arc, heavy.Damage, heavy.Knockback)
			local front = root.Position + Util.flatUnit(root.CFrame.LookVector) * 4 - Vector3.new(0, 2.5, 0)
			GameState.fx("Slam", { Position = front, Radius = 5 })
		end
	end)
	return true
end

-- Dodge roll: stamina, a moment of invulnerability. The roll's movement is done by whoever owns the
-- character's physics (the player's client, or BotService for bots). Returns true if allowed.
function CombatService.dodge(actor: Actor): boolean
	if not actor.isActive() then
		return false
	end
	local state = stateOf(actor)
	local t = now()
	-- A roll may cancel the tail end of an attack, like in Dark Souls, but not an attack or
	-- ability that is about to land: its cost is already paid.
	if t < state.BusyUntil - 0.25 or t < state.SpinUntil or t < state.CommitUntil then
		return false
	end
	if not CombatService.spendStamina(actor, Config.Stamina.DodgeCost) then
		return false
	end
	state.Sprinting = false
	state.Token += 1
	state.BusyUntil = t + Config.Movement.DodgeDuration * 0.85
	CombatService.setInvulnerable(actor.Key, Config.Movement.DodgeInvulnerable)
	if not actor.Player then
		local character = actor.character()
		if character then
			GameState.playAnim(character, "Dodge_Roll", 1)
		end
	end
	return true
end

-- Returns true if the ability was used.
function CombatService.ability(actor: Actor, slot: string, aimPoint: Vector3?): boolean
	if slot ~= "Q" and slot ~= "E" and slot ~= "F" then
		return false
	end
	local hero = actor.hero()
	local character = actor.character()
	local root = Util.getRoot(character)
	if not (hero and character and root) or not actor.isActive() then
		return false
	end
	local ability = hero.Abilities[slot]
	local run = ability and ABILITIES[ability.Kind]
	if not run then
		return false
	end
	local state = stateOf(actor)
	local t = now()
	if t < (getAttr(actor, "CD_" .. slot) or 0) - 0.15 or t < state.BusyUntil - 0.05 or t < state.SpinUntil then
		return false
	end
	local aim = aimPoint
	if not aim or not Util.isFiniteVector(aim) or (aim - root.Position).Magnitude > 600 then
		aim = root.Position + root.CFrame.LookVector * 40
	end
	setAttr(actor, "CD_" .. slot, t + ability.Cooldown * stat(actor, "Cooldown"))
	if not actor.Player and ability.Anim then
		local looped = ability.Kind == "Spin" or ability.Kind == "Guard"
		GameState.playAnim(character, ability.Anim, 1)
		if looped then
			task.delay(ability.Duration, function()
				if character.Parent then
					GameState.stopAnim(character, ability.Anim)
				end
			end)
		end
	end
	run(actor, state, hero, ability, aim :: Vector3)
	return true
end

function CombatService.init(context)
	ctx = context
	Remotes.get("Primary").OnServerEvent:Connect(function(player, aimPoint, comboIndex, options)
		if Util.isFiniteVector(aimPoint) then
			local shot: ShotOptions = {}
			if typeof(options) == "table" then
				shot.Ads = options.Ads == true
				shot.Moving = options.Moving == true
			end
			CombatService.primary(CombatService.actorForPlayer(player), aimPoint, if typeof(comboIndex) == "number" then comboIndex else nil, shot)
		end
	end)
	Remotes.get("Heavy").OnServerEvent:Connect(function(player)
		CombatService.heavy(CombatService.actorForPlayer(player))
	end)
	Remotes.get("Dodge").OnServerEvent:Connect(function(player)
		CombatService.dodge(CombatService.actorForPlayer(player))
	end)
	Remotes.get("Sprint").OnServerEvent:Connect(function(player, sprinting)
		CombatService.setSprinting(CombatService.actorForPlayer(player), sprinting == true)
	end)

	-- Stamina regeneration and sprint drain, published ~10 times a second.
	local publishClock = 0
	RunService.Heartbeat:Connect(function(dt)
		local t = now()
		publishClock += dt
		local publish = publishClock >= 0.1
		if publish then
			publishClock = 0
		end
		for _, state in states do
			local actor = state.Actor
			if state.Sprinting then
				state.Stamina = math.max(0, state.Stamina - Config.Stamina.SprintPerSecond * dt)
				state.StaminaSpentAt = t
				if state.Stamina <= 0 then
					state.Sprinting = false
					if actor then
						setAttr(actor, "Sprinting", false)
					end
				end
			elseif t - state.StaminaSpentAt >= Config.Stamina.RegenDelay and state.Stamina < Config.Stamina.Max then
				state.Stamina = math.min(Config.Stamina.Max, state.Stamina + Config.Stamina.RegenPerSecond * dt)
			end
			if publish and actor then
				local rounded = math.floor(state.Stamina + 0.5)
				if getAttr(actor, "Stamina") ~= rounded then
					setAttr(actor, "Stamina", rounded)
				end
			end
		end
	end)
	Remotes.get("Ability").OnServerEvent:Connect(function(player, slot, aimPoint)
		if typeof(slot) == "string" then
			CombatService.ability(CombatService.actorForPlayer(player), slot, if Util.isFiniteVector(aimPoint) then aimPoint else nil)
		end
	end)
	Remotes.get("Reload").OnServerEvent:Connect(function(player)
		local actor = CombatService.actorForPlayer(player)
		if actor.isActive() then
			startReload(actor)
		end
	end)

	-- Fallback animations on a player's own character don't replicate: pass them on to everyone else.
	local budget: { [Player]: { Count: number, Window: number } } = {}
	Remotes.get("PlayAnim").OnServerEvent:Connect(function(player, name, speed, stopIt, looped)
		if typeof(name) ~= "string" or #name > 40 or not player.Character then
			return
		end
		local t = os.clock()
		local entry = budget[player]
		if not entry or t - entry.Window > 1 then
			entry = { Count = 0, Window = t }
			budget[player] = entry
		end
		entry.Count += 1
		if entry.Count > 25 then
			return
		end
		local safeSpeed = if typeof(speed) == "number" and speed == speed then math.clamp(speed, 0.1, 5) else 1
		local remote = Remotes.get("PlayAnim")
		for _, other in Players:GetPlayers() do
			if other ~= player then
				remote:FireClient(other, player.Character, name, safeSpeed, stopIt == true, if typeof(looped) == "boolean" then looped else nil)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		playerActors[player] = nil
		budget[player] = nil
	end)
end

function CombatService.forget(key: any)
	states[key] = nil
end

return CombatService
