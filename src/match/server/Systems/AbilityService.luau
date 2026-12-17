-- Class abilities (Q and F, docs/DESIGN.md "Classes") and thrown items. Cooldowns are published as
-- player attributes CD_Q / CD_F (server time when ready). Deployed things live in workspace.Deployables.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local Items = require(Shared.Config.Items)
local Remotes = require(Shared.Remotes)
local Damage = require(Shared.Combat.Damage)
local PlayerStats = require(script.Parent.PlayerStats)
local AssetLoader = require(script.Parent.AssetLoader)
local Projectiles = require(script.Parent.Projectiles)

local AbilityService = {}

local ctx: any
local cooldowns: { [any]: { Q: number, F: number, Throw: number } } = {}
local mines: { [any]: { Model } } = {}
local walls: { { Model: Model, Health: number, Max: number, Ends: number, Cframe: CFrame } } = {}
local stations: { { Model: Model, Owner: any, Ends: number, Radius: number, PerSecond: number, Mended: { [Model]: boolean }, ReviveAfter: number? } } = {}
local crates: { { Model: Model, Ends: number, Radius: number, Used: { [any]: boolean } } } = {}
local flares: { { Position: Vector3, Ends: number, Radius: number, Seconds: number } } = {}
local fires: { { Position: Vector3, Ends: number, Radius: number, Dps: number, Owner: any } } = {}

local deployables = Instance.new("Folder")
deployables.Name = "Deployables"
deployables.Parent = workspace

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isPlayer(owner: any): boolean
	return typeof(owner) == "Instance" and owner:IsA("Player")
end

local function characterOf(owner: any): Model?
	if isPlayer(owner) then
		return owner.Character
	end
	return owner
end

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function publish(owner: any)
	local cd = cooldowns[owner]
	if cd and isPlayer(owner) then
		owner:SetAttribute("CD_Q", cd.Q)
		owner:SetAttribute("CD_F", cd.F)
	end
end

local function groundBelow(position: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	return if result then result.Position else position
end

local function excludeList(): { Instance }
	local list: { Instance } = { deployables }
	for _, member in ctx.Squad.targets() do
		table.insert(list, member)
	end
	local infected = workspace:FindFirstChild("Infected")
	if infected then
		table.insert(list, infected)
	end
	for _, name in { "ClientEffects", "Projectiles" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	return list
end

---------------------------------------------------------------------------------------------------
-- Effects

function AbilityService.explode(position: Vector3, damage: number, radius: number, owner: any?, stun: number?)
	local attacker = if isPlayer(owner) then owner else nil
	local damageScale = if owner then PlayerStats.get(owner, "ExplosiveDamage") else 1
	local radiusScale = if owner then PlayerStats.get(owner, "ExplosiveRadius") else 1
	radius *= radiusScale
	local extraStun = owner and PlayerStats.hook(owner, "ExplosionStun")
	for _, model in ctx.Weapons.infectedNear(position, radius) do
		local root = rootOf(model)
		if root then
			local distance = (root.Position - position).Magnitude
			local amount = Damage.explosion(damage * damageScale, radius, distance)
			if amount > 0 then
				ctx.Infected.damage(model, amount, { Attacker = attacker, Zone = "Torso", Kind = "Explosion", Stagger = 0.6, Position = position })
			end
			local stunFor = math.max(stun or 0, extraStun or 0)
			if stunFor > 0 and model.Parent then
				ctx.Infected.stun(model, stunFor)
			end
		end
	end
	ctx.Fx("Explosion", { Position = position, Radius = radius })
end

local function flash(position: Vector3, radius: number, seconds: number, owner: any?)
	local stun = seconds * (if owner then PlayerStats.get(owner, "StunTime") else 1)
	for _, model in ctx.Weapons.infectedNear(position, radius) do
		ctx.Infected.stun(model, stun)
	end
	ctx.Fx("Flashbang", { Position = position, Radius = radius })
end

local function startFire(position: Vector3, item: any, owner: any?)
	table.insert(fires, { Position = position, Ends = now() + (item.BurnTime or 7), Radius = item.Radius or 10, Dps = item.BurnDps or 20, Owner = owner })
	ctx.Fx("Fire", { Position = position, Radius = item.Radius or 10, Duration = item.BurnTime or 7 })
end

-- Throws an item (grenade-like) from origin along direction.
local function launchThrowable(owner: any, itemId: string, origin: Vector3, direction: Vector3)
	local item = Items.get(itemId)
	if not item then
		return
	end
	local visual = AssetLoader.clone(item.Model or itemId)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList()
	local speed = if itemId == "Molotov" then 70 else 80
	local velocity = direction.Unit * speed + Vector3.new(0, 18, 0)
	local landed = false
	local thrownAt = now()
	local function detonate(position: Vector3)
		if itemId == "Flashbang" then
			flash(position, item.Radius or 22, item.Stun or 3, owner)
		elseif itemId == "Molotov" then
			startFire(position, item, owner)
		else
			AbilityService.explode(position, item.Damage or 200, item.Radius or 16, owner, nil)
		end
	end
	Projectiles.launch({
		Origin = origin,
		Velocity = velocity,
		Gravity = 120,
		Radius = 0.3,
		MaxTime = item.Fuse or 4,
		Visual = visual,
		SpinAxis = Vector3.xAxis,
		SpinSpeed = 12,
		Params = params,
		OnEnd = function(position, hit)
			if landed then
				return
			end
			landed = true
			if itemId == "Molotov" then
				detonate(position)
				return
			end
			-- Grenades roll to a stop and wait out their fuse where they landed.
			local fuse = (item.Fuse or 2.5) - (now() - thrownAt)
			local rest = if hit then position + hit.Normal * 0.25 else position
			if fuse > 0.05 then
				local marker = AssetLoader.clone(item.Model or itemId)
				for _, part in marker:GetDescendants() do
					if part:IsA("BasePart") then
						part.Anchored = true
						part.CanCollide = false
						part.CanQuery = false
					end
				end
				marker:PivotTo(CFrame.new(rest))
				marker.Parent = deployables
				task.delay(fuse, function()
					marker:Destroy()
					detonate(rest)
				end)
			else
				detonate(rest)
			end
		end,
	})
end

---------------------------------------------------------------------------------------------------
-- Deployables

local function placeInFront(owner: any, prop: string, distance: number): (Model?, CFrame?)
	local character = characterOf(owner)
	local root = rootOf(character)
	if not character or not root then
		return nil, nil
	end
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if look.Magnitude < 0.1 then
		look = Vector3.new(0, 0, -1)
	end
	look = look.Unit
	local spot = groundBelow(root.Position + look * distance, excludeList())
	local cf = CFrame.lookAt(spot, spot + look)
	local model = AssetLoader.placeProp(prop, cf, deployables, prop == "SandbagWall")
	return model, cf
end

local function deployStation(owner: any, params: { [string]: any })
	local model = placeInFront(owner, "TraumaStation", 3)
	if not model then
		return
	end
	local healing = PlayerStats.get(owner, "AbilityHealing")
	table.insert(stations, {
		Model = model,
		Owner = owner,
		Ends = now() + params.Duration,
		Radius = params.Radius,
		PerSecond = params.HealPerSecond * healing,
		Mended = {},
		ReviveAfter = PlayerStats.hook(owner, "StationRevive"),
	})
	ctx.Fx("Station", { Model = model, Radius = params.Radius, Duration = params.Duration })
end

local function deployCrate(owner: any, params: { [string]: any })
	local model = placeInFront(owner, "AmmoCrate", 3)
	if model then
		table.insert(crates, { Model = model, Ends = now() + params.Duration, Radius = params.Radius, Used = {} })
	end
end

local function deployWall(owner: any, params: { [string]: any })
	local model, cf = placeInFront(owner, "SandbagWall", 6)
	if not model or not cf then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Barriers"
			part.CanCollide = true
		end
	end
	local health = params.Health * PlayerStats.get(owner, "WallHealth")
	table.insert(walls, { Model = model, Health = health, Max = health, Ends = now() + params.Duration, Cframe = cf })
	model:SetAttribute("Health", health)
	model:SetAttribute("MaxHealth", health)
end

local function placeMine(owner: any, params: { [string]: any })
	local model = placeInFront(owner, "Tripwire", 2.5)
	if not model then
		return
	end
	model:SetAttribute("ArmedAt", now() + 1)
	model:SetAttribute("Damage", params.Damage)
	model:SetAttribute("Radius", params.Radius)
	model:SetAttribute("Trigger", params.Trigger)
	local list = mines[owner] or {}
	mines[owner] = list
	table.insert(list, model)
	local max = params.Max + PlayerStats.get(owner, "ExtraMines")
	while #list > max do
		local oldest = table.remove(list, 1)
		if oldest then
			oldest:Destroy()
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Using abilities

local function useAbility(owner: any, slot: string, origin: Vector3?, direction: Vector3?)
	local character = characterOf(owner)
	if not character or character:GetAttribute("Downed") or character:GetAttribute("Dead") then
		return
	end
	local classId = PlayerStats.classOf(owner)
	local class = classId and Classes.get(classId)
	local ability = class and (class.Abilities :: any)[slot]
	if not ability then
		return
	end
	local cd = cooldowns[owner]
	if not cd then
		cd = { Q = 0, F = 0, Throw = 0 }
		cooldowns[owner] = cd
	end
	local t = now()
	if t < (cd :: any)[slot] - 0.1 then
		return
	end
	local cooldown = ability.Cooldown * PlayerStats.get(owner, "Cooldown" .. slot) * PlayerStats.get(owner, "CooldownRate")
	;(cd :: any)[slot] = t + cooldown
	publish(owner)
	local params = ability.Params
	local root = rootOf(character)
	if ability.Anim then
		Remotes.get("PlayAnim"):FireAllClients(character, ability.Anim, 1)
	end
	local throwOrigin = origin or (root and root.Position + Vector3.new(0, 1.5, 0)) or Vector3.zero
	local throwDir = direction or (root and root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	if ability.Kind == "Throw" and ability.Item then
		launchThrowable(owner, ability.Item, throwOrigin, throwDir)
	elseif ability.Kind == "SelfBuff" then
		ctx.Health.healOverTime(character, params.HealOverTime, params.HealTime)
		local burst = PlayerStats.hook(owner, "StimBurst")
		if burst then
			ctx.Health.heal(character, burst)
		end
		PlayerStats.addBuff(owner, "AdrenalShot", { MoveSpeed = params.Speed }, params.Duration)
		ctx.Health.concuss(character, 0)
		local state = ctx.Health.state(character)
		if state then
			state.ConcussedUntil = 0
		end
	elseif ability.Kind == "ThrowHeal" then
		local visual = AssetLoader.clone(ability.Prop or "MedPack")
		local params2 = RaycastParams.new()
		params2.FilterType = Enum.RaycastFilterType.Exclude
		params2.FilterDescendantsInstances = excludeList()
		Projectiles.launch({
			Origin = throwOrigin,
			Velocity = throwDir.Unit * 60 + Vector3.new(0, 16, 0),
			Gravity = 120,
			Radius = 0.3,
			MaxTime = 3,
			Visual = visual,
			Params = params2,
			OnEnd = function(position)
				local radius = params.Radius * PlayerStats.get(owner, "AbilityRadius")
				local heal = params.Heal * PlayerStats.get(owner, "AbilityHealing")
				for _, member in ctx.Squad.standing() do
					local mroot = rootOf(member)
					if mroot and (mroot.Position - position).Magnitude <= radius then
						ctx.Health.healOverTime(member, heal, params.Time)
						ctx.Health.stopBleeding(member)
					end
				end
				ctx.Fx("HealBurst", { Position = position, Radius = radius })
			end,
		})
	elseif ability.Kind == "Deploy" then
		if ability.Prop == "TraumaStation" then
			deployStation(owner, params)
		elseif ability.Prop == "AmmoCrate" then
			deployCrate(owner, params)
		elseif ability.Prop == "SandbagWall" then
			deployWall(owner, params)
		end
	elseif ability.Kind == "Mine" then
		placeMine(owner, params)
	elseif ability.Kind == "ThrowMark" then
		local visual = AssetLoader.clone(ability.Prop or "Flare")
		local params2 = RaycastParams.new()
		params2.FilterType = Enum.RaycastFilterType.Exclude
		params2.FilterDescendantsInstances = excludeList()
		local seconds = params.Duration + PlayerStats.get(owner, "FlareTime")
		Projectiles.launch({
			Origin = throwOrigin,
			Velocity = throwDir.Unit * 75 + Vector3.new(0, 15, 0),
			Gravity = 120,
			Radius = 0.25,
			MaxTime = 3,
			Visual = visual,
			Params = params2,
			OnEnd = function(position)
				table.insert(flares, { Position = position, Ends = now() + seconds, Radius = params.Radius, Seconds = 1.5 })
				ctx.Fx("Flare", { Position = position, Radius = params.Radius, Duration = seconds })
			end,
		})
	elseif ability.Kind == "Cone" then
		task.delay(params.Impact or 0.2, function()
			local r = rootOf(character)
			if not r or character:GetAttribute("Downed") then
				return
			end
			local look = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z).Unit
			local cosLimit = math.cos(math.rad(params.Arc / 2))
			for _, model in ctx.Weapons.infectedNear(r.Position, params.Range) do
				local troot = rootOf(model)
				if troot then
					local to = troot.Position - r.Position
					local flat = Vector3.new(to.X, 0, to.Z)
					if flat.Magnitude < 2 or flat.Unit:Dot(look) >= cosLimit then
						ctx.Infected.damage(model, params.Damage, { Attacker = if isPlayer(owner) then owner else nil, Zone = "Torso", Kind = "Melee", Stagger = params.Stun, Position = r.Position })
						if model.Parent then
							ctx.Infected.stun(model, params.Stun)
							local push = if flat.Magnitude > 0.1 then flat.Unit else look
							troot.AssemblyLinearVelocity = push * params.Knockback + Vector3.new(0, 14, 0)
						end
					end
				end
			end
			ctx.Fx("Shove", { Position = r.Position + look * 4 })
		end)
	elseif ability.Kind == "Aura" then
		local r = rootOf(character)
		if r then
			local duration = params.Duration * PlayerStats.get(owner, "RallyTime")
			for _, member in ctx.Squad.standing() do
				local mroot = rootOf(member)
				if mroot and (mroot.Position - r.Position).Magnitude <= params.Radius then
					ctx.Health.heal(member, params.Heal)
					local memberOwner = PlayerStats.ownerOf(member)
					if memberOwner then
						PlayerStats.addBuff(memberOwner, "Rally", { DamageTaken = params.Resist }, duration)
					end
				end
			end
			ctx.Fx("Rally", { Position = r.Position, Radius = params.Radius })
		end
	end
end

AbilityService.use = useAbility

-- Throws one carried throwable (G or slot 5).
function AbilityService.throwItem(owner: any, itemId: string, origin: Vector3?, direction: Vector3?)
	local character = characterOf(owner)
	local item = Items.get(itemId)
	if not character or not item or item.Kind ~= "Throwable" or character:GetAttribute("Downed") then
		return
	end
	local cd = cooldowns[owner]
	if not cd then
		cd = { Q = 0, F = 0, Throw = 0 }
		cooldowns[owner] = cd
	end
	local t = now()
	if t < cd.Throw then
		return
	end
	if not ctx.Inventory.take(owner, itemId) then
		return
	end
	cd.Throw = t + 0.8
	Remotes.get("PlayAnim"):FireAllClients(character, "Gunslinger_Throw", 1)
	local root = rootOf(character)
	local o = origin or (root and root.Position + Vector3.new(0, 1.5, 0)) or Vector3.zero
	local d = direction or (root and root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	task.delay(0.25, function()
		launchThrowable(owner, itemId, o, d)
	end)
end

-- Server time when an ability slot ("Q" or "F") is ready again.
function AbilityService.cooldownOf(owner: any, slot: string): number
	local cd = cooldowns[owner]
	return if cd then (cd :: any)[slot] or 0 else 0
end

function AbilityService.resetCooldowns(owner: any)
	cooldowns[owner] = { Q = 0, F = 0, Throw = 0 }
	publish(owner)
end

function AbilityService.clearDeployables()
	for _, child in deployables:GetChildren() do
		child:Destroy()
	end
	table.clear(walls)
	table.clear(stations)
	table.clear(crates)
	table.clear(flares)
	table.clear(fires)
	table.clear(mines)
end

---------------------------------------------------------------------------------------------------

local accumulator = 0
local function tick(dt: number)
	local t = now()
	-- Trauma stations
	for i = #stations, 1, -1 do
		local s = stations[i]
		if t >= s.Ends or not s.Model.Parent then
			s.Model:Destroy()
			table.remove(stations, i)
			continue
		end
		local origin = s.Model:GetPivot().Position
		for _, member in ctx.Squad.targets() do
			local root = rootOf(member)
			if root and (root.Position - origin).Magnitude <= s.Radius then
				if member:GetAttribute("Downed") then
					if s.ReviveAfter then
						local key = "StationRevive"
						local since = member:GetAttribute(key)
						if not since then
							member:SetAttribute(key, t)
						elseif t - since >= s.ReviveAfter then
							member:SetAttribute(key, nil)
							ctx.Health.revive(member, characterOf(s.Owner))
						end
					end
				else
					ctx.Health.heal(member, s.PerSecond * dt)
					if not s.Mended[member] then
						s.Mended[member] = true
						ctx.Health.mendAll(member)
					end
				end
			end
		end
	end
	-- Ammo crates
	for i = #crates, 1, -1 do
		local c = crates[i]
		if t >= c.Ends or not c.Model.Parent then
			c.Model:Destroy()
			table.remove(crates, i)
			continue
		end
		local origin = c.Model:GetPivot().Position
		for _, member in ctx.Squad.standing() do
			local owner = PlayerStats.ownerOf(member)
			local root = rootOf(member)
			if owner and root and not c.Used[owner] and (root.Position - origin).Magnitude <= c.Radius then
				c.Used[owner] = true
				ctx.Weapons.refill(owner, 1)
				if isPlayer(owner) then
					Remotes.get("Notify"):FireClient(owner, "Ammo refilled", Color3.fromRGB(220, 200, 120), 1.5)
				end
			end
		end
	end
	-- Sandbag walls: infected pressed against them tear them down.
	for i = #walls, 1, -1 do
		local w = walls[i]
		if t >= w.Ends or w.Health <= 0 or not w.Model.Parent then
			w.Model:Destroy()
			table.remove(walls, i)
			continue
		end
		local attackers = #ctx.Weapons.infectedNear(w.Cframe.Position, 7)
		if attackers > 0 then
			w.Health -= attackers * 18 * dt
			w.Model:SetAttribute("Health", w.Health)
		end
	end
	-- Mines
	for owner, list in mines do
		for i = #list, 1, -1 do
			local mine = list[i]
			if not mine.Parent then
				table.remove(list, i)
				continue
			end
			if t >= (mine:GetAttribute("ArmedAt") or 0) then
				local position = mine:GetPivot().Position
				local near = ctx.Weapons.infectedNear(position, mine:GetAttribute("Trigger") or 6)
				if #near > 0 then
					table.remove(list, i)
					local damage = mine:GetAttribute("Damage") or 300
					local radius = mine:GetAttribute("Radius") or 12
					mine:Destroy()
					ctx.Fx("MineClick", { Position = position })
					AbilityService.explode(position + Vector3.new(0, 1, 0), damage, radius, owner, nil)
				end
			end
		end
	end
	-- Flares keep marking whatever walks into their light.
	for i = #flares, 1, -1 do
		local f = flares[i]
		if t >= f.Ends then
			table.remove(flares, i)
			continue
		end
		for _, model in ctx.Weapons.infectedNear(f.Position, f.Radius) do
			ctx.Infected.mark(model, f.Seconds)
		end
	end
	-- Fires
	for i = #fires, 1, -1 do
		local f = fires[i]
		if t >= f.Ends then
			table.remove(fires, i)
			continue
		end
		for _, model in ctx.Weapons.infectedNear(f.Position, f.Radius) do
			ctx.Infected.damage(model, f.Dps * dt, { Attacker = if isPlayer(f.Owner) then f.Owner else nil, Zone = "Torso", Kind = "Fire" })
		end
	end
end

function AbilityService.init(context: any)
	ctx = context
	Remotes.get("Ability").OnServerEvent:Connect(function(player, slot, origin, direction)
		if slot ~= "Q" and slot ~= "F" then
			return
		end
		local o = if typeof(origin) == "Vector3" then origin else nil
		local d = if typeof(direction) == "Vector3" and direction.Magnitude > 0.1 then direction.Unit else nil
		local character = player.Character
		local root = rootOf(character)
		if o and not (root and (o - root.Position).Magnitude <= 8) then
			o = nil
		end
		useAbility(player, slot, o, d)
	end)
	Remotes.get("Throw").OnServerEvent:Connect(function(player, itemId, origin, direction)
		if typeof(itemId) ~= "string" then
			return
		end
		local o = if typeof(origin) == "Vector3" then origin else nil
		local d = if typeof(direction) == "Vector3" and direction.Magnitude > 0.1 then direction.Unit else nil
		local root = rootOf(player.Character)
		if o and not (root and (o - root.Position).Magnitude <= 8) then
			o = nil
		end
		AbilityService.throwItem(player, itemId, o, d)
	end)
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.2 then
			local step = accumulator
			accumulator = 0
			tick(step)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
		local list = mines[player]
		if list then
			for _, mine in list do
				mine:Destroy()
			end
			mines[player] = nil
		end
	end)
end

return AbilityService
