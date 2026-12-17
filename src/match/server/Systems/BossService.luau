-- The campaign bosses on one engine (docs/DESIGN.md act VI, docs/CODE_CONTRACT.md, docs/FANTASY.md): the
-- Drowned Queen (internal id Matriarch, LowTide), the Frost Giant (Warden, ColdIron) and the dragon
-- Cindermaw (Dragon, GreenSilence). The first two are big R15 rigs; the dragon is a flying rig of
-- rigid parts whose body and brain live in DragonBoss (it uses the fight, shrouds, pustules and
-- callbacks below like the others). Every boss is in workspace.Infected (attribute Boss = true, BossName
-- = what players call it) registered with InfectedService, so weapons hurt it through
-- InfectedService.damage and its death fires InfectedService.Killed.
--
-- The fight happens in the site's circle. The boss walks slowly after the nearest standing target
-- (never leaving the circle), swipes whoever gets close, and between short breathers picks one of five
-- telegraphed attacks by its own weights and cooldowns:
--   Cone    a spew in a locked direction (outline on the ground during the wind-up; cover blocks it)
--   Homing  slow orbs that turn after people, break on walls and expire
--   Stomp   a ring from its feet; anyone on the ground when it passes is hit: jump over it
--   Geyser  markers under people, then they erupt and launch whoever is still on them
--   Traps   rings near people: they arm, root whoever steps in, then burst
-- At 80/60/40/20 % health it raises a shroud (attribute Shroud = true, ignores damage) and three
-- pustules grow at the site's Pustules spots (Models in workspace.Infected with Pustule = true, a
-- Humanoid and a HumanoidRootPart, hurt through InfectedService.damage); each sends out guards until it
-- is destroyed. When all three are gone (or the core calls BossService.dropShroud) the shroud falls and
-- the boss reels for a moment. Health scales with the squad size and the wave's HealthScale. The
-- dragon's shroud is "it climbs out of reach" and its pustules are egg sacs (DragonBoss).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local InfectedService = require(script.Parent.InfectedService)
local DragonBoss = require(script.Parent.DragonBoss)

local AssetLoader = nil
do
	local module = script.Parent:FindFirstChild("AssetLoader")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			AssetLoader = result
		end
	end
end

local I = InfectedService.Internal

local BossService = {}

-- (up: boolean, phase: number) when a shroud rises (phase 1-4) and when it falls.
BossService.Shroud = Instance.new("BindableEvent")

local THINK = 0.1
local STAGGER_AFTER_SHROUD = 2.2
local INTRO = 2.4
local DRAGON_INTRO = 3.5 -- it flies in from beyond the circle

type Fight = { [string]: any }

local fight: Fight? = nil
local rng = Random.new()

local FLAVOUR_COLOURS = {
	Bile = Color3.fromRGB(170, 210, 80),
	Brine = Color3.fromRGB(120, 220, 200),
	Belly = Color3.fromRGB(160, 200, 190),
	Spout = Color3.fromRGB(150, 220, 230),
	Kelp = Color3.fromRGB(90, 160, 90),
	Frost = Color3.fromRGB(190, 230, 255),
	Shard = Color3.fromRGB(170, 220, 255),
	Quake = Color3.fromRGB(200, 220, 240),
	Steam = Color3.fromRGB(230, 230, 230),
	Clamp = Color3.fromRGB(170, 210, 255),
	Spores = Color3.fromRGB(200, 230, 110),
	Seed = Color3.fromRGB(220, 200, 120),
	Roots = Color3.fromRGB(150, 120, 80),
	Spore = Color3.fromRGB(210, 240, 120),
	Fire = Color3.fromRGB(255, 132, 46),
	Landing = Color3.fromRGB(150, 120, 96),
}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function alive(f: Fight?): boolean
	return f ~= nil and fight == f and not f.Entry.Dead and not f.Stopped
end

local function squadSize(): number
	return math.max(1, #I.targets())
end

-- Targets that are standing (not downed).
local function standing(): { Model }
	local result = {}
	for _, model in I.targets() do
		if not I.isDowned(model) then
			table.insert(result, model)
		end
	end
	return result
end

local function feetOf(f: Fight): Vector3
	local root = f.Entry.Root
	return root.Position - Vector3.new(0, f.Entry.Standing, 0)
end

-- Keeps a point inside the arena (the site's circle), `margin` studs from its edge.
local function clampToArena(f: Fight, point: Vector3, margin: number): Vector3
	local offset = flat(point - f.Center)
	local limit = math.max(4, f.Radius - margin)
	if offset.Magnitude > limit then
		offset = offset.Unit * limit
	end
	return Vector3.new(f.Center.X + offset.X, point.Y, f.Center.Z + offset.Z)
end

local function groundPoint(point: Vector3): Vector3
	local y = I.groundAt(point, 8, 30)
	return Vector3.new(point.X, y or point.Y, point.Z)
end

local function scaleOf(f: Fight): number
	return f.Entry.DamageScale or 1
end

-- On the ground (not jumping): nothing under the root further than its standing height plus `slack`.
local function grounded(model: Model, slack: number): boolean
	local root = I.rootOf(model)
	if not root then
		return true
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local standingHeight = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local result = I.raycast(root.Position, Vector3.new(0, -(standingHeight + slack + 6), 0))
	if not result then
		return false
	end
	return root.Position.Y - result.Position.Y <= standingHeight + slack
end

local function flavourOf(f: Fight, attack: string): string
	return (f.Cfg.Flavour and f.Cfg.Flavour[attack]) or attack
end

local function token(f: Fight): number
	f.Token += 1
	return f.Token
end

local function stillOn(f: Fight, t: number): boolean
	return alive(f) and f.Token == t
end

---------------------------------------------------------------------------------------------------
-- Attacks

local Attacks = {}

function Attacks.Swipe(f: Fight, target: Model)
	local a = f.Cfg.Attacks.Swipe
	local entry = f.Entry
	local root = I.rootOf(target)
	if not root then
		return
	end
	I.stopMoving(entry)
	I.face(entry, root.Position)
	I.playRole(entry, "Slam", a.Windup)
	I.sfx(entry, "Attack")
	f.BusyUntil = now() + a.Windup + 0.5
	local my = token(f)
	task.delay(a.Windup, function()
		if not stillOn(f, my) then
			return
		end
		local hitRoot = I.rootOf(target)
		if hitRoot and I.flatDist(hitRoot.Position, entry.Root.Position) <= a.Range + 2 then
			I.hurt(entry, target, a.Damage * scaleOf(f), {
				Kind = "Boss",
				Knockback = I.flatUnit(hitRoot.Position - entry.Root.Position) * a.Knockback + Vector3.new(0, 30, 0),
			})
		end
	end)
	return a.Windup + 0.5
end

function Attacks.Cone(f: Fight, target: Model): number?
	local a = f.Cfg.Attacks.Cone
	local entry = f.Entry
	local root = I.rootOf(target)
	if not root then
		return nil
	end
	local feet = feetOf(f)
	local direction = I.flatUnit(root.Position - entry.Root.Position)
	local flavour = flavourOf(f, "Cone")
	I.stopMoving(entry)
	I.face(entry, root.Position)
	I.setTelegraph(entry, "Cone", a.Windup, a.Range)
	entry.Model:SetAttribute("ConeAngle", a.Angle)
	I.fx("BossCone", { M = entry.Model, P = feet, D = direction, A = a.Angle, R = a.Range, W = a.Windup, L = a.Active, F = flavour })
	I.playRole(entry, "Spew", a.Windup)
	I.sfx(entry, "Spew")
	local total = a.Windup + a.Active + 0.4
	f.BusyUntil = now() + total
	local my = token(f)
	task.delay(a.Windup, function()
		if not stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		local half = math.rad(a.Angle / 2)
		local lastHit: { [Model]: number } = {}
		local stopAt = now() + a.Active
		while stillOn(f, my) and now() < stopAt do
			local mouth = I.headOf(entry)
			local t = now()
			for _, model in I.targets() do
				local targetRoot = I.rootOf(model)
				if targetRoot then
					local offset = flat(targetRoot.Position - feet)
					local distance = offset.Magnitude
					local inside = distance <= a.Range and (distance < 2 or math.acos(math.clamp(offset.Unit:Dot(direction), -1, 1)) <= half)
					if inside and math.abs(targetRoot.Position.Y - entry.Root.Position.Y) < 12 and t - (lastHit[model] or -99) >= a.HitGap then
						local aim = I.torsoOf(model) or targetRoot.Position
						if I.lineOfSight(mouth, aim, model) then
							lastHit[model] = t
							f.ConeHits = (f.ConeHits or 0) + 1
							if a.Kind == "Gas" then
								I.addGas(model, (a.Gas or 0.5) * scaleOf(f))
								if (a.Damage or 0) > 0 then
									I.hurt(entry, model, a.Damage * scaleOf(f), { Kind = "Gas", Unblockable = true })
								end
							else
								I.hurt(entry, model, a.Damage * scaleOf(f), { Kind = a.Kind or "Boss", Unblockable = true })
							end
						end
					end
				end
			end
			task.wait(a.Tick)
		end
	end)
	return total
end

local function orbPart(colour: Color3): BasePart
	local orb = Instance.new("Part")
	orb.Name = "Orb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.6, 1.6, 1.6)
	orb.Material = Enum.Material.Neon
	orb.Color = colour
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb:SetAttribute("Orb", true)
	local light = Instance.new("PointLight")
	light.Color = colour
	light.Range = 10
	light.Brightness = 2
	light.Parent = orb
	return orb
end

function Attacks.Homing(f: Fight, _target: Model): number?
	local a = f.Cfg.Attacks.Homing
	local entry = f.Entry
	local prey = standing()
	if #prey == 0 then
		return nil
	end
	local flavour = flavourOf(f, "Homing")
	local colour = FLAVOUR_COLOURS[flavour] or Color3.fromRGB(200, 255, 160)
	I.stopMoving(entry)
	I.setTelegraph(entry, "Homing", a.Windup)
	I.playRole(entry, "Cast", a.Windup)
	I.sfx(entry, "Homing")
	local count = math.min(a.Max, a.Count + a.PerExtra * (squadSize() - 1))
	local total = a.Windup + count * 0.15 + 0.5
	f.BusyUntil = now() + total
	local my = token(f)
	task.delay(a.Windup, function()
		if not stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		local zoneFolder = I.zoneFolder()
		for i = 1, count do
			if not stillOn(f, my) then
				return
			end
			local target = prey[(i - 1) % #prey + 1]
			local chest = entry.Root.Position + Vector3.new(0, 2 * entry.Scale, 0)
			local look = I.flatUnit(entry.Root.CFrame.LookVector)
			local side = Vector3.new(-look.Z, 0, look.X)
			local spread = (i - (count + 1) / 2) * 0.6
			local velocity = (look + side * spread + Vector3.new(0, 0.9, 0)).Unit * a.Speed * 0.8
			local orb = orbPart(colour)
			orb.CFrame = CFrame.new(chest)
			orb:SetAttribute("Flavour", flavour)
			orb.Parent = zoneFolder
			local damageScale = scaleOf(f)
			local projectile = I.launch({
				Origin = chest,
				Velocity = velocity,
				Gravity = 0,
				Radius = 0.8,
				MaxTime = a.Life,
				Part = orb,
				Homing = { Target = target, Speed = a.Speed, Turn = a.Turn },
				OnImpact = function(_p, position)
					I.fx("HomingBurst", { P = position, R = a.Radius, F = flavour })
					for _, model in I.targets() do
						local root = I.rootOf(model)
						if root and (root.Position - position).Magnitude <= a.Radius + 1 then
							I.hurt(nil, model, a.Damage * damageScale, {
								Kind = "Boss",
								Unblockable = true,
								Source = if entry.Dead then nil else entry.Model,
								Knockback = I.flatUnit(root.Position - position) * 20 + Vector3.new(0, 15, 0),
							})
						end
					end
				end,
			})
			table.insert(f.Projectiles, projectile)
			task.wait(0.15)
		end
	end)
	return total
end

-- A ring sweeping out from `center` along the ground (a: Speed, MaxRadius, Band, Damage, Knockback,
-- Airborne): anyone on the ground when it passes is hit; jump over it. The stomp, and the dragon landing.
local function shockwave(f: Fight, center: Vector3, a: any, flavour: string): any
	local entry = f.Entry
	local started = now()
	local travel = a.MaxRadius / a.Speed
	I.sfx(entry, "Stomp")
	I.fx("BossStomp", { P = center, S = a.Speed, R = a.MaxRadius, B = a.Band, F = flavour, T = started })
	local resolved: { [Model]: boolean } = {}
	local damageScale = scaleOf(f)
	local zone = I.addZone({
		Kind = "Stomp",
		Position = center,
		Radius = a.MaxRadius,
		Height = 4,
		Duration = travel + 0.1,
		Flavour = flavour,
		Attributes = { Speed = a.Speed, Band = a.Band },
		OnStep = function(_zone, t)
			local radius = (t - started) * a.Speed
			for _, model in I.targets() do
				local root = I.rootOf(model)
				if root and not resolved[model] then
					local distance = I.flatDist(root.Position, center)
					if distance <= radius and distance <= a.MaxRadius then
						resolved[model] = true
						if math.abs(root.Position.Y - center.Y) < 9 and grounded(model, a.Airborne) then
							f.StompHits = (f.StompHits or 0) + 1
							I.hurt(entry, model, a.Damage * damageScale, {
								Kind = "Boss",
								Unblockable = true,
								Knockback = I.flatUnit(root.Position - center) * a.Knockback + Vector3.new(0, 30, 0),
							})
						else
							f.StompDodges = (f.StompDodges or 0) + 1
						end
					end
				end
			end
		end,
	})
	table.insert(f.Zones, zone)
	return zone
end

function Attacks.Stomp(f: Fight, _target: Model): number?
	local a = f.Cfg.Attacks.Stomp
	local entry = f.Entry
	local flavour = flavourOf(f, "Stomp")
	I.stopMoving(entry)
	I.setTelegraph(entry, "Stomp", a.Windup, a.MaxRadius)
	I.playRole(entry, "Stomp", a.Windup)
	local total = a.Windup + 0.8
	f.BusyUntil = now() + total
	local my = token(f)
	task.delay(a.Windup, function()
		if not stillOn(f, my) then
			return
		end
		I.setTelegraph(entry, nil)
		shockwave(f, feetOf(f), a, flavour)
	end)
	return total
end

function Attacks.Geyser(f: Fight, _target: Model): number?
	local a = f.Cfg.Attacks.Geyser
	local entry = f.Entry
	local prey = standing()
	if #prey == 0 then
		return nil
	end
	local flavour = flavourOf(f, "Geyser")
	I.stopMoving(entry)
	I.setTelegraph(entry, "Geyser", a.Windup)
	I.playRole(entry, "Cast", a.Windup)
	local spots = {}
	for i = 1, a.Count do
		local model = prey[(i - 1) % #prey + 1]
		local root = I.rootOf(model)
		if root then
			local offset = if i > #prey then Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8)) else Vector3.zero
			table.insert(spots, groundPoint(clampToArena(f, root.Position + offset, 2)))
		end
	end
	local damageScale = scaleOf(f)
	local eruptAt = now() + a.Windup
	for _, spot in spots do
		local zone = I.addZone({
			Kind = "Geyser",
			Position = spot,
			Radius = a.Radius,
			Height = 6,
			Duration = a.Windup + 0.7,
			Flavour = flavour,
			Attributes = { EruptAt = eruptAt },
			OnStep = function(zone, t)
				if zone.Erupted or t < eruptAt or not alive(f) then
					return
				end
				zone.Erupted = true
				I.fx("GeyserErupt", { P = spot, R = a.Radius, F = flavour })
				for _, model in I.targets() do
					local root = I.rootOf(model)
					if root then
						local dy = root.Position.Y - spot.Y
						if I.flatDist(root.Position, spot) <= a.Radius + 0.5 and dy > -2 and dy < 9 then
							f.GeyserHits = (f.GeyserHits or 0) + 1
							I.hurt(entry, model, a.Damage * damageScale, {
								Kind = "Boss",
								Unblockable = true,
								Knockback = Vector3.new(0, a.Launch, 0) + I.flatUnit(root.Position - spot) * 8,
							})
						end
					end
				end
			end,
		})
		table.insert(f.Zones, zone)
	end
	local total = a.Windup + 0.6
	f.BusyUntil = now() + total
	token(f)
	task.delay(a.Windup, function()
		if alive(f) and entry.Model:GetAttribute("Telegraph") == "Geyser" then
			I.setTelegraph(entry, nil)
		end
	end)
	return total
end

function Attacks.Traps(f: Fight, _target: Model): number?
	local a = f.Cfg.Attacks.Traps
	local entry = f.Entry
	local prey = standing()
	if #prey == 0 then
		return nil
	end
	local flavour = flavourOf(f, "Traps")
	I.stopMoving(entry)
	I.setTelegraph(entry, "Traps", a.Arm)
	I.playRole(entry, "Cast", a.Arm)
	I.sfx(entry, "TrapArm")
	local damageScale = scaleOf(f)
	for i = 1, a.Count do
		local model = prey[(i - 1) % #prey + 1]
		local root = I.rootOf(model)
		if root then
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = rng:NextNumber(5, 13)
			local spot = groundPoint(clampToArena(f, root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance, 2))
			local started = now()
			local armsAt = started + a.Arm
			local zone = I.addZone({
				Kind = "Trap",
				Position = spot,
				Radius = a.TriggerRadius,
				Height = 5,
				Duration = a.Arm + a.Life + a.BurstDelay + 2,
				Flavour = flavour,
				Attributes = { ArmsAt = armsAt, BurstRadius = a.BurstRadius },
				OnStep = function(zone, t)
					if zone.Burst or not alive(f) then
						return
					end
					local marker = zone.Marker
					if t < armsAt then
						return
					end
					if not zone.Armed then
						zone.Armed = true
						if marker then
							marker:SetAttribute("Armed", true)
						end
					end
					if not zone.BurstAt then
						for _, victim in I.targets() do
							local victimRoot = I.rootOf(victim)
							if victimRoot and I.flatDist(victimRoot.Position, spot) <= a.TriggerRadius and math.abs(victimRoot.Position.Y - spot.Y) < 6 then
								zone.Caught = victim
								zone.BurstAt = t + a.BurstDelay
								I.setRooted(victim, t + a.Root)
								f.TrapRoots = (f.TrapRoots or 0) + 1
								break
							end
						end
						if not zone.BurstAt and t >= armsAt + a.Life then
							zone.BurstAt = t + 0.8 -- worn out: bursts on its own after a last warning
						end
						if zone.BurstAt and marker then
							marker:SetAttribute("BurstAt", zone.BurstAt)
						end
					elseif t >= zone.BurstAt then
						zone.Burst = true
						I.fx("TrapBurst", { P = spot, R = a.BurstRadius, F = flavour })
						for _, victim in I.targets() do
							local victimRoot = I.rootOf(victim)
							if victimRoot and I.flatDist(victimRoot.Position, spot) <= a.BurstRadius and math.abs(victimRoot.Position.Y - spot.Y) < 7 then
								f.TrapHits = (f.TrapHits or 0) + 1
								I.hurt(entry, victim, a.Damage * damageScale, {
									Kind = "Boss",
									Unblockable = true,
									Knockback = I.flatUnit(victimRoot.Position - spot) * 30 + Vector3.new(0, 25, 0),
								})
							end
						end
						if zone.Caught then
							I.setRooted(zone.Caught, nil)
							zone.Caught = nil
						end
						zone.Ends = t + 0.3
					end
				end,
				OnEnd = function(zone)
					if zone.Caught then
						I.setRooted(zone.Caught, nil)
					end
				end,
			})
			table.insert(f.Zones, zone)
		end
	end
	local total = a.Arm + 0.5
	f.BusyUntil = now() + total
	token(f)
	task.delay(a.Arm, function()
		if alive(f) and entry.Model:GetAttribute("Telegraph") == "Traps" then
			I.setTelegraph(entry, nil)
		end
	end)
	return total
end

---------------------------------------------------------------------------------------------------
-- Shrouds and pustules

local PUSTULE_CFG = {
	Name = "Pustule",
	StaggerResist = 0,
	Anims = {},
	Sounds = { Death = "Trap_Burst" },
}

local function buildPustule(f: Fight, spot: Vector3): Model
	local model: Model
	local colour = f.Cfg.Glow or Color3.fromRGB(220, 255, 140)
	local fromAsset = false
	if f.Dragon then
		-- The dragon's egg sacs: eggs in a ring of scorched stones, ember light in their cracks.
		model = DragonBoss.eggSac(f)
		fromAsset = true
	elseif AssetLoader and AssetLoader.has then
		local ok, has = pcall(AssetLoader.has, "Pustule")
		if ok and has then
			local okClone, clone = pcall(AssetLoader.clone, "Pustule")
			if okClone and typeof(clone) == "Instance" and clone:IsA("Model") then
				model = clone
				fromAsset = true
			end
		end
	end
	if not fromAsset then
		model = Instance.new("Model")
		local stalk = Instance.new("Part")
		stalk.Name = "Stalk"
		stalk.Shape = Enum.PartType.Cylinder
		stalk.Size = Vector3.new(1.6, 0.8, 0.8)
		stalk.CFrame = CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.rad(90))
		stalk.Color = Color3.fromRGB(96, 84, 92)
		stalk.Material = Enum.Material.Slate
		stalk.Parent = model
		local sac = Instance.new("Part")
		sac.Name = "Sac"
		sac.Shape = Enum.PartType.Ball
		sac.Size = Vector3.new(2.2, 2.2, 2.2)
		sac.CFrame = CFrame.new(0, 2.1, 0)
		sac.Color = Color3.fromRGB(150, 130, 110)
		sac.Material = Enum.Material.Slate
		sac.Parent = model
		local glow = Instance.new("Part")
		glow.Name = "Glow"
		glow.Shape = Enum.PartType.Ball
		glow.Size = Vector3.new(1.3, 1.3, 1.3)
		glow.CFrame = CFrame.new(0, 2.2, -0.5)
		glow.Parent = model
		model.WorldPivot = CFrame.new(0, 0, 0)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = true
			part:SetAttribute("Zone", "Torso")
			if string.find(part.Name, "Glow") then
				part.Material = Enum.Material.Neon
				part.Color = colour
				part.CastShadow = false
			end
		end
	end
	local _, size = model:GetBoundingBox()
	-- A Humanoid and a HumanoidRootPart so the core treats it like any other infected. The root's
	-- pivot offset keeps the model's pivot at its foot once the root is the primary part.
	local height = math.max(2, size.Y)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, height, 2)
	root.CFrame = model:GetPivot() * CFrame.new(0, height / 2, 0)
	root.PivotOffset = CFrame.new(0, -height / 2, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model
	model.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.Parent = model
	local light = Instance.new("PointLight")
	light.Color = colour
	light.Range = 14
	light.Brightness = 1.6
	light.Parent = root
	model.Name = "Pustule"
	model:SetAttribute("Pustule", true)
	model:PivotTo(CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	return model
end

local dropShroud: (f: Fight, reason: string) -> ()

local function pickPustuleSpots(f: Fight, count: number): { Vector3 }
	local spots = {}
	local pool = {}
	local fromSite = f.Site and f.Site.Pustules
	if typeof(fromSite) == "table" and #fromSite >= count then
		for _, spot in fromSite do
			table.insert(pool, spot)
		end
	else
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2
			table.insert(pool, groundPoint(f.Center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * f.Radius * 0.6))
		end
	end
	-- Spread them: start anywhere, then always take the spot furthest from the ones taken.
	local first = rng:NextInteger(1, #pool)
	table.insert(spots, table.remove(pool, first) :: Vector3)
	while #spots < count and #pool > 0 do
		local bestIndex, bestScore = 1, -1
		for index, spot in pool do
			local nearest = math.huge
			for _, taken in spots do
				nearest = math.min(nearest, I.flatDist(spot, taken))
			end
			if nearest > bestScore then
				bestIndex, bestScore = index, nearest
			end
		end
		table.insert(spots, table.remove(pool, bestIndex) :: Vector3)
	end
	return spots
end

local function spawnGuards(f: Fight, from: Vector3, count: number)
	local pool = f.Cfg.Guards or { Shambler = 1 }
	local total = 0
	for _, weight in pool do
		total += weight
	end
	for _ = 1, count do
		local roll = rng:NextNumber(0, total)
		local kind = "Shambler"
		for name, weight in pool do
			roll -= weight
			if roll <= 0 then
				kind = name
				break
			end
		end
		local angle = rng:NextNumber(0, math.pi * 2)
		local spot = groundPoint(from + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(3, 5))
		local entry = I.spawnEntry(kind, spot, { Act = 6, DamageScale = scaleOf(f), WaitForTemplate = 0 })
		if entry then
			f.Guards += 1
		end
	end
end

local function spawnPustule(f: Fight, spot: Vector3)
	local cfg = f.Cfg.Pustule
	local health = cfg.Health * (1 + (cfg.SquadHealth or 0.5) * (squadSize() - 1)) * f.HealthScale
	local model = buildPustule(f, spot)
	model.Parent = I.folder()
	local pustule = {} :: { [string]: any }
	local entry = I.register(model, "Pustule", PUSTULE_CFG, {
		Health = health,
		Brain = "Pustule",
		NoAI = true,
		Regular = false,
		Act = 6,
		OnDeath = function(_entry)
			pustule.Dead = true
			I.fx("PustuleBurst", { P = spot + Vector3.new(0, 2, 0) })
			task.delay(0.1, function()
				model:Destroy()
			end)
			if fight == f and f.Shroud then
				local remaining = 0
				for _, other in f.Pustules do
					if not other.Dead then
						remaining += 1
					end
				end
				if remaining == 0 then
					dropShroud(f, "pustules")
				end
			end
		end,
	})
	pustule.Entry = entry
	pustule.Model = model
	pustule.Position = spot
	pustule.NextGuard = now() + 1.5
	pustule.Dead = false
	table.insert(f.Pustules, pustule)
end

local function raiseShroud(f: Fight)
	if f.Shroud or not alive(f) then
		return
	end
	local entry = f.Entry
	f.Shroud = true
	f.ShroudIndex += 1
	token(f) -- cancels the attack in progress
	I.setTelegraph(entry, nil)
	entry.Model:SetAttribute("Shroud", true)
	entry.Model:SetAttribute("ShroudPhase", f.ShroudIndex)
	I.sfx(entry, "ShroudUp")
	I.fx("ShroudUp", { M = entry.Model })
	I.playRole(entry, "Roar", 0.6)
	f.BusyUntil = now() + 1.6
	f.Pustules = {}
	for _, spot in pickPustuleSpots(f, 3) do
		spawnPustule(f, spot)
	end
	if f.Dragon then
		DragonBoss.onShroud(f) -- it climbs out of reach
	end
	BossService.Shroud:Fire(true, f.ShroudIndex)
	local callback = f.Callbacks and f.Callbacks.OnShroud
	if callback then
		task.spawn(callback, f.ShroudIndex)
	end
end

dropShroud = function(f: Fight, reason: string)
	if not f.Shroud then
		return
	end
	f.Shroud = false
	local entry = f.Entry
	for _, pustule in f.Pustules do
		if not pustule.Dead and pustule.Entry and not pustule.Entry.Dead then
			pustule.Dead = true
			I.removeEntry(pustule.Entry)
		end
	end
	f.Pustules = {}
	if entry.Dead then
		return
	end
	entry.Model:SetAttribute("Shroud", nil)
	I.sfx(entry, "ShroudBreak")
	I.fx("ShroudBreak", { M = entry.Model, Why = reason })
	-- It reels: a window to hit it.
	token(f)
	I.stopMoving(entry)
	I.playRole(entry, "Stagger")
	f.BusyUntil = now() + STAGGER_AFTER_SHROUD
	f.NextAttack = now() + STAGGER_AFTER_SHROUD + 0.5
	if f.Dragon then
		DragonBoss.onShroudBroken(f, reason) -- it falls out of the sky and reels
	end
	BossService.Shroud:Fire(false, f.ShroudIndex)
	local callback = f.Callbacks and f.Callbacks.OnShroudBroken
	if callback then
		task.spawn(callback, f.ShroudIndex)
	end
end

---------------------------------------------------------------------------------------------------
-- The brain

local function nearestStanding(f: Fight): Model?
	local position = f.Entry.Root.Position
	local best, bestDistance = nil, math.huge
	for _, model in standing() do
		local root = I.rootOf(model)
		if root then
			local d = (root.Position - position).Magnitude
			-- Prefer people inside the arena.
			if I.flatDist(root.Position, f.Center) > f.Radius + 6 then
				d += 40
			end
			if d < bestDistance then
				best, bestDistance = model, d
			end
		end
	end
	return best
end

local ORDER = { "Cone", "Homing", "Stomp", "Geyser", "Traps" }

local function chooseAttack(f: Fight, target: Model, t: number): string?
	local root = I.rootOf(target)
	if not root then
		return nil
	end
	local attacks = f.Cfg.Attacks
	local distance = I.flatDist(root.Position, f.Entry.Root.Position)
	if not f.Shroud and distance <= attacks.Swipe.Range and t >= (f.Cooldowns.Swipe or 0) then
		return "Swipe"
	end
	local options, total = {}, 0
	for _, name in ORDER do
		local weight = f.Cfg.Weights[name] or 0
		local ready = t >= (f.Cooldowns[name] or 0)
		local usable = true
		if name == "Cone" then
			usable = distance <= attacks.Cone.Range * 0.9
		elseif name == "Stomp" then
			usable = distance <= attacks.Stomp.MaxRadius * 0.75
		end
		if f.Shroud and name ~= "Homing" and name ~= "Geyser" then
			usable = false
		end
		if weight > 0 and ready and usable then
			table.insert(options, { Name = name, Weight = weight })
			total += weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber(0, total)
	for _, option in options do
		roll -= option.Weight
		if roll <= 0 then
			return option.Name
		end
	end
	return options[#options].Name
end

-- Starts an attack by name (the tests call this directly). Returns how long it keeps the boss busy.
local function perform(f: Fight, name: string, target: Model): number?
	if f.Dragon then
		return DragonBoss.perform(f, name, target)
	end
	local attack = (Attacks :: any)[name]
	if not attack then
		return nil
	end
	local duration = attack(f, target)
	if duration then
		local cfg = f.Cfg.Attacks[name]
		local cooldown = cfg and cfg.Cooldown or 3
		if f.Shroud then
			cooldown *= 1.5
		end
		f.Cooldowns[name] = now() + cooldown
		local gap = f.Cfg.AttackGap or { 2.5, 3.5 }
		f.NextAttack = now() + duration + (if name == "Swipe" then 0.4 else rng:NextNumber(gap[1], gap[2]))
		f.LastAttack = name
		f.AttackCount = (f.AttackCount or 0) + 1
	end
	return duration
end

-- Pustules (egg sacs) send out guards while the shroud is up.
local function tickPustules(f: Fight, t: number)
	if f.Shroud then
		local every = f.Cfg.Pustule.GuardEvery or 9
		for _, pustule in f.Pustules do
			if not pustule.Dead and t >= pustule.NextGuard then
				pustule.NextGuard = t + every
				spawnGuards(f, pustule.Position, f.Cfg.Pustule.Guards or 2)
			end
		end
	end
end

local function thinkBoss(f: Fight, t: number)
	local entry = f.Entry
	local root = entry.Root
	-- Never leaves the arena.
	if I.flatDist(root.Position, f.Center) > f.Radius + 8 or root.Position.Y < f.Center.Y - 30 then
		local back = groundPoint(clampToArena(f, root.Position, 8))
		entry.Model:PivotTo(CFrame.new(back + Vector3.new(0, entry.Standing + 0.2, 0)) * root.CFrame.Rotation)
	end
	tickPustules(f, t)
	if t < f.BusyUntil then
		return
	end
	local target = nearestStanding(f)
	if not target then
		I.stopMoving(entry)
		return
	end
	local targetRoot = I.rootOf(target) :: BasePart
	if t >= f.NextAttack then
		local name = chooseAttack(f, target, t)
		if name and perform(f, name, target) then
			return
		end
	end
	-- Walk after it, staying inside the circle; hunker near the beacon while shrouded.
	local goal = if f.Shroud then f.Center else targetRoot.Position
	local standoff = if f.Shroud then 4 else 11
	local distance = I.flatDist(root.Position, goal)
	if distance > standoff then
		local aim = clampToArena(f, goal, 5)
		I.steer(entry, aim, t, 0, I.flatDist(root.Position, aim) - (if f.Shroud then 0 else standoff * 0.6))
	else
		I.stopMoving(entry)
		I.face(entry, targetRoot.Position)
	end
end

---------------------------------------------------------------------------------------------------
-- Public API

local function finish(f: Fight)
	if f.Stopped then
		return
	end
	f.Stopped = true
	if f.Connection then
		f.Connection:Disconnect()
		f.Connection = nil
	end
	if f.Dragon then
		DragonBoss.finish(f)
	end
	for _, zone in f.Zones do
		I.removeZone(zone)
	end
	f.Zones = {}
	for _, projectile in f.Projectiles do
		if not projectile.Done then
			projectile.OnImpact = nil
			projectile.Done = true
			local list = I.projectiles()
			local index = table.find(list, projectile)
			if index then
				table.remove(list, index)
			end
			if projectile.Part then
				projectile.Part:Destroy()
			end
		end
	end
	f.Projectiles = {}
	for _, pustule in f.Pustules do
		if not pustule.Dead and pustule.Entry then
			pustule.Dead = true
			I.removeEntry(pustule.Entry)
		end
	end
	f.Pustules = {}
	if fight == f then
		fight = nil
	end
end

-- Damage hook: no damage under the shroud; a hit that would cross the next shroud threshold stops on
-- it and raises the shroud.
local function onDamage(f: Fight, entry: any, amount: number): number
	if f.Shroud or f.Stopped then
		return 0
	end
	local thresholds = f.Cfg.ShroudAt or {}
	local nextShare = thresholds[f.ShroudIndex + 1]
	if nextShare then
		local floor = entry.MaxHealth * nextShare
		if entry.Health - amount <= floor then
			local allowed = math.max(0, entry.Health - floor)
			task.defer(raiseShroud, f)
			return allowed
		end
	end
	return amount
end

function BossService.init(context: any)
	-- InfectedService.init gets the context; nothing else to set up.
	local _ = context
end

-- Starts the boss of a campaign (or a boss id) at a site. callbacks.OnDefeated runs when it dies;
-- optional OnShroud(phase) and OnShroudBroken(phase) run when a shroud rises and falls.
function BossService.start(campaignId: string, site: any, callbacks: { [string]: any }?): Model?
	BossService.stop()
	local kind = Enemies.BossByCampaign[campaignId] or campaignId
	local cfg = Enemies[kind]
	if typeof(cfg) ~= "table" or not cfg.Boss then
		warn("[BossService] no boss for " .. tostring(campaignId))
		return nil
	end
	local beacon = site and site.Beacon
	local center = if typeof(beacon) == "CFrame" then beacon.Position elseif typeof(beacon) == "Vector3" then beacon else Vector3.zero
	local radius = (site and site.Radius) or 50
	local wave = I.wave()
	local healthScale = wave.HealthScale or 1
	local health = cfg.Health * (1 + (cfg.SquadHealth or 0.7) * (squadSize() - 1)) * healthScale

	-- Enter on the far side of the circle from the squad.
	local sum, count = Vector3.zero, 0
	for _, model in I.targets() do
		local root = I.rootOf(model)
		if root then
			sum += root.Position
			count += 1
		end
	end
	local squadCenter = if count > 0 then sum / count else center + Vector3.new(0, 0, 10)
	local away = I.flatUnit(center - squadCenter)
	local spot = groundPoint(center + away * radius * 0.55)

	local intro = if cfg.Dragon then DRAGON_INTRO else INTRO
	local f: Fight = {
		Kind = kind,
		Cfg = cfg,
		Site = site,
		Center = Vector3.new(center.X, center.Y, center.Z),
		Radius = radius,
		Callbacks = callbacks or {},
		HealthScale = healthScale,
		Shroud = false,
		ShroudIndex = 0,
		Pustules = {},
		Zones = {},
		Projectiles = {},
		Cooldowns = {},
		Guards = 0,
		Token = 0,
		BusyUntil = now() + intro,
		NextAttack = now() + intro + 1.5,
		Stopped = false,
		Dragon = cfg.Dragon == true,
	}
	local hooks = {
		DamageScale = wave.DamageScale or 1,
		OnDamage = function(e, amount, info)
			if f.Dragon then
				amount = DragonBoss.adjustDamage(f, amount, info)
			end
			return onDamage(f, e, amount)
		end,
		OnDeath = function()
			local defeated = f.Callbacks.OnDefeated
			I.fx("BossDeath", { M = f.Entry.Model, P = f.Entry.Root.Position })
			finish(f)
			if defeated then
				task.spawn(defeated)
			end
		end,
		OnRemoved = function()
			finish(f)
		end,
	}
	local entry
	if f.Dragon then
		-- Cindermaw flies in from beyond the circle (DragonBoss builds, registers and moves it).
		local ok, result = pcall(DragonBoss.spawn, f, health, hooks)
		if ok then
			entry = result
		else
			warn("[BossService] could not build the dragon: " .. tostring(result))
		end
	else
		entry = I.spawnEntry(kind, spot, {
			Regular = false,
			NoAI = true,
			Brain = "Boss",
			Health = health,
			Act = 6,
			DamageScale = hooks.DamageScale,
			Face = squadCenter,
			WaitForTemplate = 10,
			OnDamage = hooks.OnDamage,
			OnDeath = hooks.OnDeath,
			OnRemoved = hooks.OnRemoved,
		})
	end
	if not entry then
		warn("[BossService] could not spawn " .. kind)
		return nil
	end
	f.Entry = entry
	local title = Enemies.titleName(kind)
	entry.Model:SetAttribute("Boss", true)
	entry.Model:SetAttribute("BossName", title)
	entry.Model:SetAttribute("Campaign", cfg.Campaign)
	fight = f
	I.playRole(entry, "Roar", 1)
	I.sfx(entry, "Roar")
	I.fx("BossIntro", { M = entry.Model, N = title, E = cfg.Epithet })

	local clock = 0
	f.Connection = RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if clock < THINK then
			return
		end
		clock = 0
		if not alive(f) then
			if f.Entry.Dead or not f.Entry.Model.Parent then
				finish(f)
			end
			return
		end
		if BossService.Paused then
			return
		end
		local t = now()
		local ok, err = pcall(function()
			if f.Dragon then
				tickPustules(f, t)
				DragonBoss.think(f, t)
			else
				thinkBoss(f, t)
			end
		end)
		if not ok then
			warn("[BossService] " .. tostring(err))
		end
	end)
	return entry.Model
end

-- Removes the boss, its pustules, traps and orbs (no OnDefeated).
function BossService.stop()
	local f = fight
	if not f then
		return
	end
	local entry = f.Entry
	finish(f)
	if entry and not entry.Dead then
		I.removeEntry(entry)
	end
end

-- Drops the shroud without its pustules (the core calls this when the shroud's wave is cleared).
function BossService.dropShroud()
	local f = fight
	if f and f.Shroud then
		dropShroud(f, "wave")
	end
end

function BossService.current(): Model?
	return fight and fight.Entry and fight.Entry.Model
end

-- Tests: pause the boss brain; inspect the fight; force an attack.
BossService.Paused = false
BossService.Internal = {
	fight = function(): Fight?
		return fight
	end,
	perform = function(name: string, target: Model): number?
		local f = fight
		if not f then
			return nil
		end
		return perform(f, name, target)
	end,
	raiseShroud = function()
		if fight then
			raiseShroud(fight)
		end
	end,
	-- The dragon's state (position, Mode, Motion, Pose, counters), or nil.
	dragon = function(): any
		return fight and fight.D
	end,
	grounded = grounded,
}

-- What the dragon borrows from the fight engine.
DragonBoss.bind({
	token = token,
	stillOn = stillOn,
	alive = alive,
	standing = standing,
	squadSize = squadSize,
	scaleOf = scaleOf,
	clampToArena = clampToArena,
	groundPoint = groundPoint,
	orbPart = orbPart,
	spawnGuards = spawnGuards,
	shockwave = shockwave,
	grounded = grounded,
})

return BossService
