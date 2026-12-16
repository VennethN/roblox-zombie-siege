-- Hero attacks and abilities. The client plays the animation straight away and asks the server; the
-- server checks cooldowns, waits for the animation's impact time and works out what was hit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local Projectiles = require(script.Parent.Projectiles)

local CombatService = {}

type CState = {
	Token: number,
	NextPrimary: number,
	LastShot: number,
	FireRight: boolean,
	BusyUntil: number,
	SpinUntil: number,
	ReloadToken: number,
	OverdriveUntil: number,
	OverdriveMultiplier: number,
	RageUntil: number,
	RageMultiplier: number,
	Lifesteal: number,
}

local ctx: any
local states: { [Player]: CState } = {}

local function now(): number
	return GameState.now()
end

local function getState(player: Player): CState
	local state = states[player]
	if not state then
		state = {
			Token = 0,
			NextPrimary = 0,
			LastShot = 0,
			FireRight = false,
			BusyUntil = 0,
			SpinUntil = 0,
			ReloadToken = 0,
			OverdriveUntil = 0,
			OverdriveMultiplier = 1,
			RageUntil = 0,
			RageMultiplier = 1,
			Lifesteal = 0,
		}
		states[player] = state
	end
	return state
end

function CombatService.resetPlayer(player: Player)
	local state = getState(player)
	state.Token += 1
	state.NextPrimary = 0
	state.BusyUntil = 0
	state.SpinUntil = 0
	state.ReloadToken += 1
	state.OverdriveUntil = 0
	state.RageUntil = 0
	for _, slot in { "Q", "E", "F" } do
		player:SetAttribute("CD_" .. slot, 0)
	end
	player:SetAttribute("OverdriveUntil", nil)
	player:SetAttribute("GuardUntil", nil)
	if player.Character then
		player.Character:SetAttribute("RageUntil", nil)
	end
end

-- Stops anything in progress (used when the player is downed).
function CombatService.cancel(player: Player)
	local state = getState(player)
	state.Token += 1
	state.SpinUntil = 0
end

local function isRaging(state: CState): boolean
	return now() < state.RageUntil
end

local function damageMultiplier(state: CState): number
	return if isRaging(state) then state.RageMultiplier else 1
end

local function hitZombie(player: Player, entry: any, amount: number, knockback: Vector3?): number
	local state = getState(player)
	local dealt = ctx.Zombies.damage(entry, amount * damageMultiplier(state), player, knockback)
	if dealt > 0 then
		ctx.Players.addDamageDealt(player, dealt)
		if isRaging(state) and state.Lifesteal > 0 then
			ctx.Players.heal(player, dealt * state.Lifesteal)
		end
	end
	return dealt
end

-- Every zombie whose body is within `range` of `origin` and inside the `arc` (degrees) in front.
local function meleeArc(player: Player, root: BasePart, range: number, arc: number, damage: number, knockback: number?): number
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
				hitZombie(player, entry, damage, if knockback then direction * knockback else nil)
				hits += 1
			end
		end
	end
	return hits
end

local function areaDamage(player: Player, center: Vector3, radius: number, damage: number, knockback: number?, falloff: boolean?)
	for _, entry in ctx.Zombies.queryRadius(center, radius + 4) do
		local offset = entry.Root.Position - center
		local distance = math.max(0, offset.Magnitude - entry.Radius)
		if distance <= radius then
			local scale = if falloff then 1 - 0.5 * (distance / radius) else 1
			local direction = Util.flatUnit(offset)
			hitZombie(player, entry, damage * scale, if knockback then direction * knockback * scale else nil)
		end
	end
end

local function characterParams(extra: { Instance }?): RaycastParams
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	for _, name in { "Defenders", "Projectiles" } do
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

local function spread(direction: Vector3, degrees: number, rng: Random): Vector3
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber(0, math.pi * 2)
	return (cf * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

local rng = Random.new()

local function startReload(player: Player, hero: any)
	if player:GetAttribute("Reloading") then
		return
	end
	local primary = hero.Primary
	if (player:GetAttribute("Ammo") or 0) >= primary.MagSize then
		return
	end
	local state = getState(player)
	state.ReloadToken += 1
	local token = state.ReloadToken
	player:SetAttribute("Reloading", true)
	task.delay(primary.ReloadTime, function()
		if state.ReloadToken == token then
			player:SetAttribute("Ammo", primary.MagSize)
			player:SetAttribute("Reloading", false)
		end
	end)
end

local function finishReloadNow(player: Player, hero: any)
	local state = getState(player)
	state.ReloadToken += 1
	if hero.Primary.MagSize then
		player:SetAttribute("Ammo", hero.Primary.MagSize)
	end
	player:SetAttribute("Reloading", false)
end

local function handPosition(character: Model, handName: string, fallback: Vector3): Vector3
	local hand = character:FindFirstChild(handName)
	return if hand and hand:IsA("BasePart") then hand.Position else fallback
end

---------------------------------------------------------------------------------------------------
-- Primary attacks

local function onPrimary(player: Player, aimPoint: any, comboIndex: any)
	if not Util.isFiniteVector(aimPoint) then
		return
	end
	local hero = ctx.Players.heroOf(player)
	local character = player.Character
	local root = Util.getRoot(character)
	local head = character and character:FindFirstChild("Head")
	if not (hero and character and root and head and head:IsA("BasePart")) or not ctx.Players.isActive(player) then
		return
	end
	local state = getState(player)
	local t = now()
	if t < state.BusyUntil or t < state.SpinUntil then
		return
	end
	local primary = hero.Primary
	if primary.Type == "Melee" then
		if t < state.NextPrimary - 0.12 then
			return
		end
		local index = 1
		if typeof(comboIndex) == "number" and comboIndex == math.floor(comboIndex) and comboIndex >= 1 and comboIndex <= #primary.Combo then
			index = comboIndex
		end
		local step = primary.Combo[index]
		state.NextPrimary = t + step.Recover
		local token = state.Token
		task.delay(step.Impact, function()
			if state.Token ~= token or not ctx.Players.isActive(player) then
				return
			end
			local currentRoot = Util.getRoot(player.Character)
			if currentRoot then
				meleeArc(player, currentRoot, step.Range, step.Arc, step.Damage, step.Knockback)
				GameState.fx("Swing", { Position = currentRoot.Position + currentRoot.CFrame.LookVector * 3 }, player)
			end
		end)
	elseif primary.Type == "Gun" then
		local overdrive = t < state.OverdriveUntil
		local rate = primary.FireRate * (if overdrive then state.OverdriveMultiplier else 1)
		if t - state.LastShot < (1 / rate) * 0.7 then
			return
		end
		if player:GetAttribute("Reloading") and not overdrive then
			return
		end
		local ammo = player:GetAttribute("Ammo") or 0
		if not overdrive then
			if ammo <= 0 then
				startReload(player, hero)
				return
			end
			ammo -= 1
			player:SetAttribute("Ammo", ammo)
		end
		state.LastShot = t
		state.FireRight = not state.FireRight
		local origin = head.Position
		local direction = aimPoint - origin
		if direction.Magnitude < 1 then
			direction = root.CFrame.LookVector
		end
		direction = spread(direction.Unit, primary.Spread, rng) * primary.Range
		local result = workspace:Raycast(origin, direction, characterParams())
		local hitPosition = if result then result.Position else origin + direction
		if result then
			local entry = ctx.Zombies.fromPart(result.Instance)
			if entry then
				local damage = primary.Damage
				if result.Instance.Name == "Head" then
					damage *= primary.HeadshotMultiplier
				end
				hitZombie(player, entry, damage, nil)
			end
		end
		local muzzle = handPosition(character, if state.FireRight then "RightHand" else "LeftHand", origin)
		GameState.fx("Tracer", { From = muzzle, To = hitPosition }, player)
		if not overdrive and ammo <= 0 then
			startReload(player, hero)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Abilities

local ABILITIES: { [string]: (Player, CState, any, any, Vector3) -> () } = {}

ABILITIES.Slam = function(player, state, _hero, ability, _aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	task.delay(ability.Impact, function()
		local root = Util.getRoot(player.Character)
		if state.Token ~= token or not root or not ctx.Players.isActive(player) then
			return
		end
		local center = root.Position + Util.flatUnit(root.CFrame.LookVector) * 3 - Vector3.new(0, 2.5, 0)
		areaDamage(player, center, ability.Radius, ability.Damage, ability.Knockback, true)
		GameState.fx("Slam", { Position = center, Radius = ability.Radius })
	end)
end

ABILITIES.Spin = function(player, state, hero, ability, _aim)
	local t = now()
	state.SpinUntil = t + ability.Duration
	local token = state.Token
	local humanoid = Util.getHumanoid(player.Character)
	if humanoid then
		humanoid.WalkSpeed = hero.WalkSpeed + ability.SpeedBonus
	end
	task.spawn(function()
		local ticks = math.floor(ability.Duration / ability.Tick)
		for _ = 1, ticks do
			task.wait(ability.Tick)
			if state.Token ~= token or not ctx.Players.isActive(player) then
				break
			end
			local root = Util.getRoot(player.Character)
			if root then
				areaDamage(player, root.Position, ability.Radius, ability.Damage, 12, false)
			end
		end
		if state.Token == token then
			state.SpinUntil = 0
		end
		local currentHumanoid = Util.getHumanoid(player.Character)
		if currentHumanoid and currentHumanoid.Health > 0 and not ctx.Players.isDowned(player) then
			currentHumanoid.WalkSpeed = hero.WalkSpeed
		end
	end)
end

ABILITIES.Guard = function(player, state, _hero, ability, _aim)
	state.BusyUntil = now() + ability.Duration
	ctx.Players.setGuard(player, ability.Duration, ability.DamageReduction)
end

ABILITIES.Grenade = function(player, state, _hero, ability, aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	task.delay(ability.Release, function()
		local character = player.Character
		local root = Util.getRoot(character)
		if state.Token ~= token or not (character and root) or not ctx.Players.isActive(player) then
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
		local params = characterParams()
		Projectiles.launch({
			Origin = origin,
			Velocity = velocity,
			Gravity = gravity,
			Radius = 0.4,
			MaxTime = 4,
			Visual = ctx.Assets.clone("Grenade"),
			SpinAxis = Vector3.xAxis,
			SpinSpeed = 12,
			Params = params,
			OnEnd = function(position)
				areaDamage(player, position, ability.Radius, ability.Damage, 45, true)
				GameState.fx("Explosion", { Position = position, Radius = ability.Radius })
			end,
		})
	end)
end

ABILITIES.Roll = function(player, state, hero, ability, _aim)
	state.BusyUntil = now() + ability.Duration
	ctx.Players.setInvulnerable(player, ability.Invulnerable)
	finishReloadNow(player, hero)
end

ABILITIES.Overdrive = function(player, state, hero, ability, _aim)
	state.OverdriveUntil = now() + ability.Duration
	state.OverdriveMultiplier = ability.FireRateMultiplier
	player:SetAttribute("OverdriveUntil", state.OverdriveUntil)
	finishReloadNow(player, hero)
end

local function setWeaponHidden(character: Model, handName: string, hidden: boolean)
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Hand") == handName then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0
					part.Transparency = if hidden then 1 else 0
				end
			end
		end
	end
end

ABILITIES.AxeThrow = function(player, state, _hero, ability, aim)
	state.BusyUntil = now() + ability.Lock
	local token = state.Token
	task.delay(ability.Release, function()
		local character = player.Character
		local root = Util.getRoot(character)
		if state.Token ~= token or not (character and root) or not ctx.Players.isActive(player) then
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
						local closest = from + segment * t
						if (p - closest).Magnitude <= entry.Radius + 2.5 then
							hit[entry] = true
							hitZombie(player, entry, ability.Damage, direction * 20)
						end
					end
				end
				return false
			end,
		})
	end)
end

ABILITIES.Rage = function(player, state, _hero, ability, _aim)
	local t = now()
	state.BusyUntil = t + 0.6
	state.RageUntil = t + ability.Duration
	state.RageMultiplier = ability.DamageMultiplier
	state.Lifesteal = ability.Lifesteal
	if player.Character then
		player.Character:SetAttribute("RageUntil", state.RageUntil)
	end
end

local function onAbility(player: Player, slot: any, aimPoint: any)
	if slot ~= "Q" and slot ~= "E" and slot ~= "F" then
		return
	end
	local hero = ctx.Players.heroOf(player)
	local character = player.Character
	local root = Util.getRoot(character)
	if not (hero and root) or not ctx.Players.isActive(player) then
		return
	end
	local ability = hero.Abilities[slot]
	local run = ability and ABILITIES[ability.Kind]
	if not run then
		return
	end
	local state = getState(player)
	local t = now()
	if t < (player:GetAttribute("CD_" .. slot) or 0) - 0.15 or t < state.BusyUntil - 0.05 or t < state.SpinUntil then
		return
	end
	if not Util.isFiniteVector(aimPoint) or (aimPoint - root.Position).Magnitude > 600 then
		aimPoint = root.Position + root.CFrame.LookVector * 40
	end
	player:SetAttribute("CD_" .. slot, t + ability.Cooldown)
	run(player, state, hero, ability, aimPoint)
end

function CombatService.init(context)
	ctx = context
	Remotes.get("Primary").OnServerEvent:Connect(onPrimary)
	Remotes.get("Ability").OnServerEvent:Connect(onAbility)
	Remotes.get("Reload").OnServerEvent:Connect(function(player)
		local hero = ctx.Players.heroOf(player)
		if hero and hero.Primary.Type == "Gun" and ctx.Players.isActive(player) then
			startReload(player, hero)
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
		budget[player] = nil
	end)
end

return CombatService
