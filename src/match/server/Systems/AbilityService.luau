-- Hero skills (Q and F, docs/DESIGN.md "Heroes", Config.Classes) and thrown items. Cooldowns are published
-- as player attributes CD_Q / CD_F (server time when ready). Deployed things live in workspace.Deployables.
--
-- Kinds: Throw (a thrown item: the powder bomb), SelfBuff (timed stats on yourself: Unbreakable, which also
-- turns the Hollow nearby on you, and Quickdraw), ThrowHeal (a thrown glow that heals an area: Mending
-- light), Deploy (Rally banner, Sanctuary, and the old trauma station, ammo crate and sandbag wall), Mine
-- (the Snare roots and wounds; the old tripwire explodes), ThrowMark, Cone (an arc, or a shockwave line
-- with Params.Width: Earthsplitter), Aura, Dash (Shield charge: a short rush that knocks the Hollow
-- aside), Barrage (Volley: arrows rain on a spot), Nova (Frost nova: a ring round you) and Bolt (Fireball:
-- a spell that bursts and leaves fire).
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

type Station = {
	Model: Model,
	Owner: any,
	Ends: number,
	Radius: number,
	PerSecond: number,
	Mended: { [Model]: boolean },
	ReviveAfter: number?,
	ReviveSpeed: number?,
}

local ctx: any
local cooldowns: { [any]: { Q: number, F: number, Throw: number } } = {}
local mines: { [any]: { Model } } = {}
local walls: { { Model: Model, Health: number, Max: number, Ends: number, Cframe: CFrame } } = {}
local stations: { Station } = {}
local crates: { { Model: Model, Ends: number, Radius: number, Used: { [any]: boolean } } } = {}
local flares: { { Position: Vector3, Ends: number, Radius: number, Seconds: number } } = {}
local fires: { { Position: Vector3, Ends: number, Radius: number, Dps: number, Owner: any } } = {}
local banners: { { Model: Model, Owner: any, Ends: number, Radius: number, Resist: number, Stamina: number } } = {}
local volleys: { { Position: Vector3, Starts: number, Ends: number, Radius: number, Dps: number, Owner: any, Mark: number? } } = {}
local wounds: { { Model: Model, Dps: number, Ends: number, Owner: any } } = {}
local taunts: { { Character: Model, Ends: number, Radius: number } } = {}

local deployables = workspace:FindFirstChild("Deployables") or Instance.new("Folder")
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

local function attackerOf(owner: any): Player?
	return if isPlayer(owner) then owner else nil
end

local function flatUnit(v: Vector3, fallback: Vector3?): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 0.05 then
		return fallback or Vector3.new(0, 0, -1)
	end
	return f.Unit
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

-- What thrown things and placed props pass through: the squad, the infected, effects and projectiles.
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

-- What a spell flies through: the squad, effects, projectiles and deployables (it bursts on the Hollow).
local function spellParams(): RaycastParams
	local list: { Instance } = { deployables }
	for _, member in ctx.Squad.targets() do
		table.insert(list, member)
	end
	for _, name in { "ClientEffects", "Projectiles" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = list
	return params
end

local function fx(kind: string, data: { [string]: any })
	if ctx and ctx.Fx then
		ctx.Fx(kind, data)
	end
end

---------------------------------------------------------------------------------------------------
-- Effects

function AbilityService.explode(position: Vector3, damage: number, radius: number, owner: any?, stun: number?)
	local attacker = attackerOf(owner)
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
	fx("Explosion", { Position = position, Radius = radius })
end

local function flash(position: Vector3, radius: number, seconds: number, owner: any?)
	local stun = seconds * (if owner then PlayerStats.get(owner, "StunTime") else 1)
	for _, model in ctx.Weapons.infectedNear(position, radius) do
		ctx.Infected.stun(model, stun)
	end
	fx("Flashbang", { Position = position, Radius = radius })
end

local function startFire(position: Vector3, item: any, owner: any?)
	table.insert(fires, { Position = position, Ends = now() + (item.BurnTime or 7), Radius = item.Radius or 10, Dps = item.BurnDps or 20, Owner = owner })
	fx("Fire", { Position = position, Radius = item.Radius or 10, Duration = item.BurnTime or 7 })
end

-- Turns an infected on `target` for a while (Unbreakable). Uses InfectedService.taunt when it has one;
-- otherwise points the infected's own target at the character and holds off its next retarget.
local function provoke(model: Model, target: Model, seconds: number)
	local infected = ctx.Infected
	if typeof(infected.taunt) == "function" then
		infected.taunt(model, target, seconds)
		return
	end
	local internal = infected.Internal
	local entryOf = internal and internal.entryOf
	if typeof(entryOf) ~= "function" then
		return
	end
	local ok, entry = pcall(entryOf, model)
	if not ok or typeof(entry) ~= "table" or entry.Dead then
		return
	end
	if entry.Target ~= target then
		entry.Target = target
		entry.Path = nil
		entry.PathGoal = nil
		entry.NextDirectCheck = 0
	end
	entry.NextRetarget = math.max(typeof(entry.NextRetarget) == "number" and entry.NextRetarget or 0, now() + seconds)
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
	local look = flatUnit(root.CFrame.LookVector)
	local spot = groundBelow(root.Position + look * distance, excludeList())
	local cf = CFrame.lookAt(spot, spot + look)
	local model = AssetLoader.placeProp(prop, cf, deployables, prop == "SandbagWall")
	return model, cf
end

-- A healing post: the old trauma station, or the Cleric's sanctuary (which also speeds revives near it).
local function deployStation(owner: any, prop: string, params: { [string]: any })
	local model = placeInFront(owner, prop, 3)
	if not model then
		return
	end
	local healing = PlayerStats.get(owner, "AbilityHealing")
	local radius = params.Radius * PlayerStats.get(owner, "AbilityRadius")
	local duration = params.Duration * PlayerStats.get(owner, "DeployTime")
	table.insert(stations, {
		Model = model,
		Owner = owner,
		Ends = now() + duration,
		Radius = radius,
		PerSecond = params.HealPerSecond * healing,
		Mended = {},
		ReviveAfter = PlayerStats.hook(owner, "StationRevive"),
		ReviveSpeed = params.ReviveSpeed,
	})
	local sanctuary = prop == "SanctuaryWard"
	fx("Station", { Model = model, Radius = radius, Duration = duration, Color = if sanctuary then Color3.fromRGB(255, 220, 140) else nil, Sanctuary = sanctuary })
end

local function deployBanner(owner: any, params: { [string]: any })
	local model = placeInFront(owner, "RallyBanner", 2.5)
	if not model then
		return
	end
	local radius = params.Radius * PlayerStats.get(owner, "AbilityRadius")
	local duration = params.Duration * PlayerStats.get(owner, "DeployTime")
	table.insert(banners, {
		Model = model,
		Owner = owner,
		Ends = now() + duration,
		Radius = radius,
		Resist = params.Resist,
		Stamina = params.Stamina or 0,
	})
	fx("Banner", { Model = model, Radius = radius, Duration = duration })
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

-- A trap at your feet: the Snare (Params.Root: holds and wounds what steps in) or the old tripwire (blows).
local function placeMine(owner: any, prop: string, params: { [string]: any })
	local model = placeInFront(owner, prop, 2.5)
	if not model then
		return
	end
	model:SetAttribute("ArmedAt", now() + 1)
	model:SetAttribute("Damage", params.Damage * PlayerStats.get(owner, if params.Root then "TrapDamage" else "ExplosiveDamage"))
	model:SetAttribute("Radius", params.Radius)
	model:SetAttribute("Trigger", params.Trigger)
	if params.Root then
		model:SetAttribute("Root", params.Root * PlayerStats.get(owner, "RootTime"))
		model:SetAttribute("Bleed", (params.Bleed or 0) * PlayerStats.get(owner, "TrapDamage"))
		model:SetAttribute("Targets", params.Targets or 3)
	end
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

-- A snare snaps shut: the nearest few in its jaws are held (slowed to nothing), staggered and wounded.
local function springSnare(owner: any, mine: Model, position: Vector3)
	local attacker = attackerOf(owner)
	local root = mine:GetAttribute("Root") or 4
	local bleed = mine:GetAttribute("Bleed") or 0
	local damage = mine:GetAttribute("Damage") or 60
	local caught = {}
	for _, model in ctx.Weapons.infectedNear(position, mine:GetAttribute("Radius") or 6) do
		local r = rootOf(model)
		if r and not model:GetAttribute("Boss") then
			table.insert(caught, { Model = model, Distance = (r.Position - position).Magnitude })
		end
	end
	table.sort(caught, function(a, b)
		return a.Distance < b.Distance
	end)
	for i = 1, math.min(#caught, mine:GetAttribute("Targets") or 3) do
		local model = caught[i].Model
		ctx.Infected.damage(model, damage, { Attacker = attacker, Zone = "Limb", Kind = "Melee", Stagger = 0.6, Position = position })
		if model.Parent then
			if ctx.Infected.slow then
				ctx.Infected.slow(model, 0, root)
			end
			model:SetAttribute("Snared", now() + root)
			if bleed > 0 then
				table.insert(wounds, { Model = model, Dps = bleed, Ends = now() + root, Owner = owner })
			end
		end
	end
	fx("Snare", { Position = position, Radius = mine:GetAttribute("Radius") or 6 })
end

---------------------------------------------------------------------------------------------------
-- The new kinds

-- Infected within `width` / 2 of the line from `from` along `look` for `length` (a shockwave, a charge).
local function infectedAlong(from: Vector3, look: Vector3, length: number, width: number): { Model }
	local out = {}
	for _, model in ctx.Weapons.infectedNear(from + look * (length / 2), length / 2 + width) do
		local troot = rootOf(model)
		if troot then
			local flat = Vector3.new(troot.Position.X - from.X, 0, troot.Position.Z - from.Z)
			local along = flat:Dot(look)
			local side = (flat - look * along).Magnitude
			if along >= -1.5 and along <= length + 1 and side <= width / 2 + troot.Size.X / 2 and math.abs(troot.Position.Y - from.Y) < 10 then
				table.insert(out, model)
			end
		end
	end
	return out
end

-- Shield charge: you rush `Distance` ahead (stopping short of walls); what is in the way is knocked
-- aside, staggered and hurt. Players move themselves on the Dash effect; bots are moved here.
local function dash(owner: any, character: Model, params: { [string]: any })
	local root = rootOf(character)
	if not root then
		return
	end
	local look = flatUnit(root.CFrame.LookVector)
	local start = root.Position
	local distance = params.Distance * PlayerStats.get(owner, "AbilityRange")
	local wallParams = RaycastParams.new()
	wallParams.FilterType = Enum.RaycastFilterType.Exclude
	wallParams.FilterDescendantsInstances = excludeList()
	local wall = workspace:Raycast(start, look * distance, wallParams)
	local reach = if wall then math.max(0, wall.Distance - 2) else distance
	local duration = params.Time or 0.35
	if isPlayer(owner) then
		Remotes.get("Fx"):FireClient(owner, "Dash", { Direction = look, Distance = reach, Time = duration })
	else
		task.spawn(function()
			local moved = 0
			local began = os.clock()
			while moved < reach and root.Parent and not character:GetAttribute("Downed") do
				local step = math.min(reach - moved, reach * math.min(1, (os.clock() - began) / duration) - moved)
				if step > 0 then
					root.CFrame += look * step
					moved += step
				end
				if os.clock() - began >= duration then
					break
				end
				RunService.Heartbeat:Wait()
			end
		end)
	end
	local attacker = attackerOf(owner)
	local hit: { [Model]: boolean } = {}
	local function strike()
		for _, model in infectedAlong(start, look, reach + 3, params.Width or 5) do
			if not hit[model] then
				hit[model] = true
				ctx.Infected.damage(model, params.Damage, { Attacker = attacker, Zone = "Torso", Kind = "Melee", Stagger = params.Stun, Position = start })
				if model.Parent then
					ctx.Infected.stun(model, params.Stun)
					local troot = rootOf(model)
					if troot then
						local flat = Vector3.new(troot.Position.X - start.X, 0, troot.Position.Z - start.Z)
						local side = flat - look * flat:Dot(look)
						local away = if side.Magnitude > 0.2 then side.Unit else look
						troot.AssemblyLinearVelocity = (away * 0.7 + look * 0.7).Unit * params.Knockback + Vector3.new(0, 14, 0)
					end
				end
			end
		end
	end
	strike()
	task.delay(duration * 0.6, strike)
	fx("ShieldCharge", { Position = start, Direction = look, Distance = reach, Time = duration })
end

-- Volley: arrows rain for Duration seconds on the spot the aim meets (up to Range away), after Delay.
local function barrage(owner: any, origin: Vector3, direction: Vector3, params: { [string]: any })
	local range = params.Range or 90
	local hit = workspace:Raycast(origin, direction.Unit * range, (function()
		local p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Exclude
		local list = excludeList()
		-- The volley lands on the Hollow you aim at, not behind them.
		for i = #list, 1, -1 do
			if list[i].Name == "Infected" then
				table.remove(list, i)
			end
		end
		p.FilterDescendantsInstances = list
		return p
	end)())
	local point = if hit then hit.Position else groundBelow(origin + direction.Unit * range, excludeList())
	local infected = hit and ctx.Infected.isInfected(hit.Instance)
	if infected then
		point = groundBelow(point, excludeList())
	end
	local t = now()
	local delay = params.Delay or 0.5
	table.insert(volleys, {
		Position = point,
		Starts = t + delay,
		Ends = t + delay + params.Duration,
		Radius = params.Radius,
		Dps = params.Dps,
		Owner = owner,
		Mark = PlayerStats.hook(owner, "VolleyMark"),
	})
	fx("Volley", { Position = point, Radius = params.Radius, Duration = params.Duration, Delay = delay })
end

-- Frost nova: everything within Radius is hurt, slowed for SlowTime and stopped for Stun.
local function nova(owner: any, character: Model, params: { [string]: any })
	local root = rootOf(character)
	if not root then
		return
	end
	local attacker = attackerOf(owner)
	local radius = params.Radius * PlayerStats.get(owner, "AbilityRadius")
	local slowTime = params.SlowTime * PlayerStats.get(owner, "SlowTime")
	for _, model in ctx.Weapons.infectedNear(root.Position, radius) do
		ctx.Infected.damage(model, params.Damage, { Attacker = attacker, Zone = "Torso", Kind = "Explosion", Stagger = params.Stun, Position = root.Position })
		if model.Parent then
			if ctx.Infected.slow then
				ctx.Infected.slow(model, params.Slow, slowTime)
			end
			ctx.Infected.stun(model, params.Stun)
			model:SetAttribute("Chilled", now() + slowTime)
		end
	end
	fx("FrostNova", { Position = root.Position, Radius = radius })
end

-- Fireball: a spell projectile that bursts where it meets anything (the Hollow included) and leaves fire.
local function bolt(owner: any, prop: string, origin: Vector3, direction: Vector3, params: { [string]: any })
	fx("Fireball", { Position = origin })
	local visual = AssetLoader.clone(prop)
	local glow = visual:FindFirstChild("Glow", true)
	if glow and glow:IsA("BasePart") then
		local light = Instance.new("PointLight")
		light.Color = glow.Color
		light.Range = 16
		light.Brightness = 3
		light.Parent = glow
	end
	local burn = PlayerStats.get(owner, "BurnDamage")
	local done = false
	Projectiles.launch({
		Origin = origin,
		Velocity = direction.Unit * params.Speed,
		Gravity = params.Gravity or 0,
		Radius = 0.5,
		MaxTime = 3,
		Visual = visual,
		Params = spellParams(),
		OnEnd = function(position, hit)
			if done then
				return
			end
			done = true
			local at = if hit then position + hit.Normal * 0.5 else position
			AbilityService.explode(at, params.Damage, params.Radius, owner, nil)
			if params.BurnTime then
				startFire(groundBelow(at, excludeList()), { BurnTime = params.BurnTime, Radius = params.BurnRadius or 8, BurnDps = (params.BurnDps or 20) * burn }, owner)
			end
		end,
	})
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
		if params.HealOverTime then
			ctx.Health.healOverTime(character, params.HealOverTime, params.HealTime or 5)
		end
		local burst = PlayerStats.hook(owner, "StimBurst")
		if burst then
			ctx.Health.heal(character, burst)
		end
		local duration = (params.Duration or 8) * PlayerStats.get(owner, "BuffTime")
		local buff: { [string]: number } = {}
		if params.Speed then
			buff.MoveSpeed = params.Speed
		end
		for name, value in params.Buff or {} do
			buff[name] = value
		end
		PlayerStats.addBuff(owner, ability.Id, buff, duration)
		if params.Speed or buff.Unstoppable then
			-- Shakes off a daze.
			ctx.Health.concuss(character, 0)
			local state = ctx.Health.state(character)
			if state then
				state.ConcussedUntil = 0
			end
		end
		if params.Taunt and root then
			table.insert(taunts, { Character = character, Ends = t + duration, Radius = params.Taunt })
			for _, model in ctx.Weapons.infectedNear(root.Position, params.Taunt) do
				provoke(model, character, 1)
			end
		end
		character:SetAttribute("Buff_" .. ability.Id, t + duration)
		task.delay(duration, function()
			if character.Parent and (character:GetAttribute("Buff_" .. ability.Id) or 0) <= now() + 0.05 then
				character:SetAttribute("Buff_" .. ability.Id, nil)
			end
		end)
		fx("SelfBuff", { Character = character, Id = ability.Id, Duration = duration })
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
				fx("HealBurst", { Position = position, Radius = radius })
			end,
		})
	elseif ability.Kind == "Deploy" then
		if ability.Prop == "TraumaStation" or ability.Prop == "SanctuaryWard" then
			deployStation(owner, ability.Prop, params)
		elseif ability.Prop == "RallyBanner" then
			deployBanner(owner, params)
		elseif ability.Prop == "AmmoCrate" then
			deployCrate(owner, params)
		elseif ability.Prop == "SandbagWall" then
			deployWall(owner, params)
		end
	elseif ability.Kind == "Mine" then
		placeMine(owner, ability.Prop or "Tripwire", params)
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
				fx("Flare", { Position = position, Radius = params.Radius, Duration = seconds })
			end,
		})
	elseif ability.Kind == "Cone" then
		task.delay(params.Impact or 0.2, function()
			local r = rootOf(character)
			if not r or character:GetAttribute("Downed") then
				return
			end
			local attacker = attackerOf(owner)
			local look = flatUnit(r.CFrame.LookVector)
			local range = params.Range * PlayerStats.get(owner, "AbilityRange")
			local targets: { Model } = {}
			if params.Width then
				-- A shockwave line ahead (Earthsplitter).
				targets = infectedAlong(r.Position, look, range, params.Width)
			else
				local cosLimit = math.cos(math.rad(params.Arc / 2))
				for _, model in ctx.Weapons.infectedNear(r.Position, range) do
					local troot = rootOf(model)
					if troot then
						local to = troot.Position - r.Position
						local flat = Vector3.new(to.X, 0, to.Z)
						if flat.Magnitude < 2 or flat.Unit:Dot(look) >= cosLimit then
							table.insert(targets, model)
						end
					end
				end
			end
			for _, model in targets do
				local troot = rootOf(model)
				ctx.Infected.damage(model, params.Damage, { Attacker = attacker, Zone = "Torso", Kind = "Melee", Stagger = params.Stun, Position = r.Position })
				if model.Parent and troot then
					ctx.Infected.stun(model, params.Stun)
					local push = if params.Width then look else flatUnit(troot.Position - r.Position, look)
					troot.AssemblyLinearVelocity = push * params.Knockback + Vector3.new(0, 14, 0)
				end
			end
			if params.Width then
				fx("Earthsplitter", { Position = r.Position, Direction = look, Range = range, Width = params.Width })
			else
				fx("Shove", { Position = r.Position + look * 4 })
			end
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
			fx("Rally", { Position = r.Position, Radius = params.Radius })
		end
	elseif ability.Kind == "Dash" then
		dash(owner, character, params)
	elseif ability.Kind == "Barrage" then
		barrage(owner, throwOrigin, throwDir, params)
	elseif ability.Kind == "Nova" then
		nova(owner, character, params)
	elseif ability.Kind == "Bolt" then
		bolt(owner, ability.Prop or "Fireball", throwOrigin, throwDir, params)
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
	table.clear(banners)
	table.clear(volleys)
	table.clear(wounds)
	table.clear(taunts)
end

---------------------------------------------------------------------------------------------------

local accumulator = 0
local function tick(dt: number)
	local t = now()
	-- Healing posts: trauma stations and sanctuaries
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
				local memberOwner = PlayerStats.ownerOf(member)
				if s.ReviveSpeed and memberOwner then
					-- Revives go faster inside the ward (the prompts follow; a bot's revive comes sooner).
					PlayerStats.addBuff(memberOwner, "Sanctuary", { ReviveSpeed = s.ReviveSpeed }, 0.6)
				end
				if member:GetAttribute("Downed") then
					local state = ctx.Health.state and ctx.Health.state(member)
					if s.ReviveSpeed and state and state.BotReviver then
						state.BotReviver.Ends -= dt * (s.ReviveSpeed - 1)
					end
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
	-- Rally banners: allies near one take less harm and get their stamina back.
	for i = #banners, 1, -1 do
		local b = banners[i]
		if t >= b.Ends or not b.Model.Parent then
			b.Model:Destroy()
			table.remove(banners, i)
			continue
		end
		local origin = b.Model:GetPivot().Position
		for _, member in ctx.Squad.standing() do
			local root = rootOf(member)
			local memberOwner = PlayerStats.ownerOf(member)
			if root and memberOwner and (root.Position - origin).Magnitude <= b.Radius then
				PlayerStats.addBuff(memberOwner, "RallyBanner", { DamageTaken = b.Resist }, 0.6)
				if b.Stamina > 0 and ctx.Weapons.restoreStamina then
					ctx.Weapons.restoreStamina(member, b.Stamina * dt)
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
	-- Traps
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
					if mine:GetAttribute("Root") then
						springSnare(owner, mine, position)
						mine:Destroy()
					else
						local damage = mine:GetAttribute("Damage") or 300
						local radius = mine:GetAttribute("Radius") or 12
						mine:Destroy()
						fx("MineClick", { Position = position })
						AbilityService.explode(position + Vector3.new(0, 1, 0), damage, radius, owner, nil)
					end
				end
			end
		end
	end
	-- Wounds from snares
	for i = #wounds, 1, -1 do
		local w = wounds[i]
		if t >= w.Ends or not w.Model.Parent then
			table.remove(wounds, i)
			continue
		end
		ctx.Infected.damage(w.Model, w.Dps * dt, { Attacker = attackerOf(w.Owner), Zone = "Limb", Kind = "Melee" })
	end
	-- Volleys: arrows rain on their spot.
	for i = #volleys, 1, -1 do
		local v = volleys[i]
		if t >= v.Ends then
			table.remove(volleys, i)
			continue
		end
		if t >= v.Starts then
			local attacker = attackerOf(v.Owner)
			local step = math.min(dt, t - v.Starts + 1e-3)
			for _, model in ctx.Weapons.infectedNear(v.Position, v.Radius) do
				ctx.Infected.damage(model, v.Dps * step, { Attacker = attacker, Zone = "Torso", Kind = "Bullet", Position = v.Position })
				if v.Mark and model.Parent then
					ctx.Infected.mark(model, v.Mark)
				end
			end
		end
	end
	-- Unbreakable: the Hollow near you keep coming for you.
	for i = #taunts, 1, -1 do
		local taunt = taunts[i]
		local root = rootOf(taunt.Character)
		if t >= taunt.Ends or not root or taunt.Character:GetAttribute("Downed") then
			table.remove(taunts, i)
			continue
		end
		for _, model in ctx.Weapons.infectedNear(root.Position, taunt.Radius) do
			provoke(model, taunt.Character, 0.6)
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
			ctx.Infected.damage(model, f.Dps * dt, { Attacker = attackerOf(f.Owner), Zone = "Torso", Kind = "Fire" })
		end
	end
end

-- For the tests (tests/check_heroes.luau): run a tick now, and see what is standing.
AbilityService.Internal = {
	tick = tick,
	state = function(): any
		return { Stations = stations, Banners = banners, Volleys = volleys, Wounds = wounds, Taunts = taunts, Fires = fires, Mines = mines }
	end,
}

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
