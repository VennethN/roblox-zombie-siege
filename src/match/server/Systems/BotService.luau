-- Bot squadmates for empty slots (docs/DESIGN.md "Bots"). Bots are R15 rigs in workspace.Bots with
-- attributes Bot, InRun, Class. This module spawns and respawns them and runs their thinking.
--
-- Every THINK seconds: a snapshot of the world (the squad, the infected and their wind-ups, hazards on
-- the ground, the phase's objective) goes to BotBrain, which plans the squad (posts, formation, who
-- revives whom) and decides each bot's intent; this module then carries the intents out: walking
-- (BotNav), facing, weapon swaps, reloads, revives, meds, abilities and restocking at a supply cache.
-- Shots are fired every frame from the intent's bursts, re-checking the line of fire. Nothing in the
-- think yields: paths are computed in their own threads (BotNav), abilities start in their own threads.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local Weapons = require(Shared.Config.Weapons)
local AssetLoader = require(script.Parent.AssetLoader)
local Flashlight = require(script.Parent.Flashlight)
local NpcFactory = require(script.Parent.NpcFactory)
local PlayerStats = require(script.Parent.PlayerStats)
local GameState = require(script.Parent.GameState)
local BotBrain = require(script.Parent.BotBrain)
local BotNav = require(script.Parent.BotNav)

local BotService = {}

-- Tests: no thinking on Heartbeat (they call BotService.Internal.step); triggers and paths still run.
BotService.Paused = false

local NAMES = { "Ash", "Brick", "Cole", "Dune", "Ember", "Flint", "Harper", "Ivo", "Juno", "Kestrel" }
local THINK = 0.15
local WALK_SPEED = 14
local SPRINT_SPEED = 19.5 -- a little under a player's sprint, so bots don't overtake their leader
local CRAWL_SPEED = 2.5
local MEDS = { "Bandage", "TraumaPad", "Splint", "Medkit", "Adrenaline" }
local MAX_RANGE = 100 -- bots don't snipe what players can't see in the dark
local BOLT_RANGE = 125

type Bot = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Class: string,
	Index: number,
	Memory: { [string]: any },
	Nav: any,
	Intent: any?,
	Trigger: { Target: Model, Offset: Vector3, Left: number, Until: number, Pause: number }?,
	NextBurst: number,
	NextLineCheck: number,
	ClearShot: boolean,
	Sight: { [Model]: { Visible: boolean, Until: number } },
	Reviving: Model?,
	Align: AlignOrientation?,
}

local ctx: any
local folder: Folder
local bots: { Bot } = {}
local byModel: { [Model]: Bot } = {}
local desired = 0
local rng = Random.new()
local lastWorld: any = nil
local lastPlan: any = nil
local lastViews: { any } = {}
local remembered: { [Model]: any } = {} -- boss cones: they stay dangerous after the telegraph ends
local stepStats = { Steps = 0, Total = 0, Worst = 0 }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(model: Instance?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function unitFlat(v: Vector3): Vector3
	local m = math.sqrt(v.X * v.X + v.Z * v.Z)
	if m < 1e-4 then
		return Vector3.zero
	end
	return Vector3.new(v.X / m, 0, v.Z / m)
end

---------------------------------------------------------------------------------------------------
-- Spawning

-- Heroes for bots: the ones nobody in the squad plays first, the Cleric early.
local function pickClasses(count: number): { string }
	local taken: { [string]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local class = Classes.resolve(player:GetAttribute("Class"))
		if class then
			taken[class] = true
		end
	end
	for _, bot in bots do
		taken[bot.Class] = true
	end
	local order = { "Cleric", "Gunslinger", "Arcanist", "Ranger", "Knight", "Breaker" }
	local out = {}
	for _, id in order do
		if #out >= count then
			break
		end
		if not taken[id] then
			table.insert(out, id)
		end
	end
	while #out < count do
		table.insert(out, order[rng:NextInteger(1, 3)])
	end
	return out
end

-- Where squad members stand now (so a new bot doesn't appear inside one).
local function occupied(): { Vector3 }
	local out = {}
	for _, model in ctx.Squad.targets() do
		local root = rootOf(model)
		if root then
			table.insert(out, root.Position)
		end
	end
	return out
end

-- A free spot on the ground near `near`, at least BotBrain.Spacing studs from `taken`.
local function freeSpot(near: Vector3, taken: { Vector3 }): Vector3
	for _, radius in { 0, 3, 5, 7, 9, 12, 15 } do
		local count = if radius == 0 then 1 else 10
		local start = rng:NextNumber(0, math.pi * 2)
		for i = 1, count do
			local angle = start + i / count * math.pi * 2
			local point = near + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			local ground = BotNav.ground(point)
			if ground then
				local clear = true
				for _, other in taken do
					if flatDist(ground, other) < BotBrain.Spacing then
						clear = false
						break
					end
				end
				if clear then
					return ground
				end
			end
		end
	end
	return near + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6))
end

-- An AlignOrientation on the root turns the bot to face what it shoots while it walks another way.
local function attachFacing(root: BasePart): AlignOrientation?
	local ok, align = pcall(function()
		local attachment = Instance.new("Attachment")
		attachment.Name = "BotFacing"
		attachment.Parent = root
		local a = Instance.new("AlignOrientation")
		a.Name = "BotFacing"
		a.Mode = Enum.OrientationAlignmentMode.OneAttachment
		a.Attachment0 = attachment
		a.RigidityEnabled = false
		a.Responsiveness = 35
		a.MaxTorque = 1e7
		a.Enabled = false
		a.Parent = root
		return a
	end)
	return if ok then align else nil
end

local function spawnBot(index: number, requested: string, cf: CFrame): Bot?
	local class = Classes.get(requested)
	if not class then
		return nil
	end
	local classId = class.Id
	local colors = {
		Skin = Color3.fromRGB(rng:NextInteger(120, 230), rng:NextInteger(90, 190), rng:NextInteger(70, 160)),
		Shirt = class.Color,
		Pants = Color3.fromRGB(45, 48, 44),
	}
	local name = "Bot " .. NAMES[((index - 1) % #NAMES) + 1]
	local model = NpcFactory.create(name, colors, { CollisionGroup = "Characters" })
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = rootOf(model) :: BasePart
	humanoid.DisplayName = name
	humanoid.NameDisplayDistance = 60
	humanoid.WalkSpeed = WALK_SPEED
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 38
	model:SetAttribute("Bot", true)
	model:SetAttribute("InRun", true)
	model:SetAttribute("Class", classId)
	model:PivotTo(cf + Vector3.new(0, NpcFactory.standingHeight(model), 0))
	model.Parent = folder
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:CanSetNetworkOwnership() then
			part:SetNetworkOwner(nil)
		end
	end
	AssetLoader.mountKit(model, class.Kit)
	Flashlight.attach(model)
	ctx.Squad.addBot(model)
	PlayerStats.setClass(model, classId)
	ctx.Health.setup(model, model, false)
	ctx.Weapons.equipLoadout(model, model, classId, nil)
	for item, count in class.StartItems do
		ctx.Inventory.add(model, item, count)
	end
	ctx.Abilities.resetCooldowns(model)
	local bot: Bot = {
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Class = classId,
		Index = index,
		Memory = { Seed = index * 7919 + rng:NextInteger(1, 100000) },
		Nav = BotNav.new(),
		Intent = nil,
		Trigger = nil,
		NextBurst = 0,
		NextLineCheck = 0,
		ClearShot = false,
		Sight = {},
		Reviving = nil,
		Align = attachFacing(root),
	}
	table.insert(bots, bot)
	byModel[model] = bot
	return bot
end

local function forget(bot: Bot)
	BotNav.drop(bot.Nav)
	byModel[bot.Model] = nil
	ctx.Squad.removeBot(bot.Model)
	ctx.Weapons.remove(bot.Model)
end

function BotService.setDesired(count: number)
	desired = math.clamp(count, 0, 3)
end

-- The run starts: one bot per empty slot, each on its own spot (the players take the first spawns).
function BotService.spawnAll(spawns: { CFrame })
	BotService.despawnAll()
	local classes = pickClasses(desired)
	local humans = #ctx.Squad.players()
	local taken = occupied()
	for i = 1, desired do
		local cf = if #spawns > 0 then spawns[((humans + i - 1) % #spawns) + 1] else CFrame.new()
		local spot = freeSpot(cf.Position, taken)
		table.insert(taken, spot)
		spawnBot(i, classes[i], CFrame.new(spot) * cf.Rotation)
	end
end

function BotService.despawnAll()
	for _, bot in bots do
		forget(bot)
		ctx.Inventory.remove(bot.Model)
		ctx.Scrip.remove(bot.Model)
		PlayerStats.remove(bot.Model)
		bot.Model:Destroy()
	end
	bots = {}
	lastPlan = nil
	table.clear(remembered)
end

-- Dead bots come back with the squad at the next act.
function BotService.respawnDead(near: Vector3)
	local taken = occupied()
	for i = #bots, 1, -1 do
		local bot = bots[i]
		if not bot.Model.Parent or bot.Model:GetAttribute("Dead") then
			local classId, index = bot.Class, bot.Index
			forget(bot)
			local scrip = ctx.Scrip.get(bot.Model)
			local perks = PlayerStats.perks(bot.Model)
			ctx.Inventory.remove(bot.Model)
			ctx.Scrip.remove(bot.Model)
			PlayerStats.remove(bot.Model)
			bot.Model:Destroy()
			table.remove(bots, i)
			local spot = freeSpot(near + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(4, 10)), taken)
			table.insert(taken, spot)
			local fresh = spawnBot(index, classId, CFrame.new(spot))
			if fresh then
				ctx.Scrip.add(fresh.Model, scrip)
				for _, id in perks do
					PlayerStats.addPerk(fresh.Model, id)
				end
			end
		end
	end
end

-- A player left: a bot takes the slot if the squad fills with bots.
function BotService.replacePlayer(near: Vector3)
	if #bots >= 3 then
		return
	end
	desired = math.min(3, desired + 1)
	local used: { [number]: boolean } = {}
	for _, bot in bots do
		used[bot.Index] = true
	end
	local index = 1
	while used[index] do
		index += 1
	end
	local classes = pickClasses(1)
	spawnBot(index, classes[1], CFrame.new(freeSpot(near, occupied())))
end

function BotService.removeOne()
	local bot = table.remove(bots)
	if bot then
		desired = math.max(0, desired - 1)
		forget(bot)
		PlayerStats.remove(bot.Model)
		bot.Model:Destroy()
	end
end

---------------------------------------------------------------------------------------------------
-- Seeing

-- What blocks a bullet: everything but the squad, the infected (they are what gets hit), effects and
-- deployables (bot shots pass those too, WeaponService.botFire).
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.IgnoreWater = true

local function refreshSight()
	local exclude: { Instance } = {}
	for _, model in ctx.Squad.targets() do
		table.insert(exclude, model)
	end
	for _, name in { "Bots", "Infected", "InfectedZones", "Deployables", "ClientEffects", "Projectiles", "SporeClouds" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	sightParams.FilterDescendantsInstances = exclude
end

local function eyeOf(bot: Bot): Vector3
	local head = bot.Model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position + Vector3.new(0, -0.2, 0)
	end
	return bot.Root.Position + Vector3.new(0, 1.5, 0)
end

local function clearLine(from: Vector3, to: Vector3): boolean
	return workspace:Raycast(from, to - from, sightParams) == nil
end

-- Line of sight from the bot's eyes to an enemy's aim point, cached briefly per enemy.
local function canSee(bot: Bot, enemy: any, t: number): boolean
	local cached = bot.Sight[enemy.Key]
	if cached and cached.Until > t then
		return cached.Visible
	end
	local visible = clearLine(eyeOf(bot), enemy.Aim)
	bot.Sight[enemy.Key] = { Visible = visible, Until = t + 0.25 }
	return visible
end

---------------------------------------------------------------------------------------------------
-- The world snapshot (docs in BotBrain)

local function circleOf(site: any): any
	return { Id = site.Id, Center = site.Beacon.Position, Radius = site.Radius, Spawns = site.Spawns }
end

-- The route of the leg being travelled: Routes[k] leads to site k, the last one to the landing zone.
local function routeFor(map: any, phase: string?, armed: any): { Vector3 }?
	local routes = map and map.Routes
	if typeof(routes) ~= "table" or #routes == 0 then
		return nil
	end
	if armed then
		for i, site in map.Sites or {} do
			if site.Id == armed.Id then
				return routes[i]
			end
		end
	end
	if phase == "EvacCall" or phase == "Surge" or phase == "Boarding" then
		return routes[#routes]
	end
	return nil
end

local aimCache: { [Model]: Vector3 } = {}

-- The point to shoot at: the chest, or a pustule's sac (its root can't be hit).
local function aimOf(model: Model, root: BasePart, pustule: boolean): Vector3
	if pustule then
		local cached = aimCache[model]
		if not cached then
			local sac = model:FindFirstChild("Sac") or model:FindFirstChild("Glow")
			if sac and sac:IsA("BasePart") then
				cached = sac.Position
			else
				local cf = model:GetBoundingBox()
				cached = cf.Position
			end
			aimCache[model] = cached
		end
		return cached :: Vector3
	end
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.Position
	end
	return root.Position + Vector3.new(0, 0.5, 0)
end

local function feetOf(model: Model, root: BasePart): Vector3
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local standing = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	return root.Position - Vector3.new(0, standing, 0)
end

local function infectedModels(): { Model }
	if ctx.Infected and ctx.Infected.list then
		local ok, list = pcall(ctx.Infected.list)
		if ok and typeof(list) == "table" then
			return list
		end
	end
	local out = {}
	local f = workspace:FindFirstChild("Infected")
	for _, child in if f then f:GetChildren() else {} do
		if child:IsA("Model") then
			table.insert(out, child)
		end
	end
	return out
end

local function addEnemies(world: any, t: number)
	for _, model in infectedModels() do
		local root = rootOf(model)
		if not root or model:GetAttribute("Dead") then
			continue
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local pustule = model:GetAttribute("Pustule") == true
		if humanoid and humanoid.Health <= 0 and not pustule then
			continue
		end
		local health, maxHealth = 1, 1
		if ctx.Infected and ctx.Infected.healthOf then
			health, maxHealth = ctx.Infected.healthOf(model)
		elseif humanoid then
			health, maxHealth = humanoid.Health, humanoid.MaxHealth
		end
		local head = model:FindFirstChild("Head")
		local kind = model:GetAttribute("Kind") or (if pustule then "Pustule" else "Shambler")
		local look = unitFlat(root.CFrame.LookVector)
		local enemy = {
			Key = model,
			Kind = kind,
			Position = root.Position,
			Aim = aimOf(model, root, pustule),
			Head = if head and head:IsA("BasePart") then head.Position else nil,
			Velocity = root.AssemblyLinearVelocity,
			Look = look,
			Health = health,
			MaxHealth = maxHealth,
			Boss = model:GetAttribute("Boss") == true,
			Pustule = pustule,
			Shroud = model:GetAttribute("Shroud") == true,
			Telegraph = model:GetAttribute("Telegraph"),
			TelegraphEnds = model:GetAttribute("TelegraphEnds"),
			TelegraphRadius = model:GetAttribute("TelegraphRadius"),
			Tether = model:GetAttribute("Tether"),
			Linked = model:GetAttribute("Linked") == true,
			Marked = (model:GetAttribute("Marked") or 0) > t,
		}
		table.insert(world.Enemies, enemy)
		-- Wind-ups and bodies that are hazards to stand near.
		local feet = feetOf(model, root)
		local telegraph = enemy.Telegraph
		local ends = enemy.TelegraphEnds or t
		if telegraph == "Slam" then
			table.insert(world.Hazards, { Kind = "Slam", Position = feet, Radius = enemy.TelegraphRadius or 14, Ends = ends + 0.4 })
		elseif telegraph == "Scream" then
			table.insert(world.Hazards, { Kind = "Scream", Position = feet, Radius = enemy.TelegraphRadius or 22, Ends = ends + 0.2 })
		elseif telegraph == "Lunge" then
			table.insert(world.Hazards, { Kind = "Lunge", Shape = "Line", Position = root.Position, Direction = look, Radius = 17, Width = 2.5, Ends = ends + 0.45 })
		elseif telegraph == "Grab" then
			table.insert(world.Hazards, { Kind = "Grab", Position = feet, Radius = 6.5, Ends = ends + 0.2 })
		elseif telegraph == "Cone" then
			-- Locked when the wind-up starts; it spews for about a second after the telegraph clears.
			local angle = model:GetAttribute("ConeAngle") or 55
			remembered[model] = {
				Kind = "Cone",
				Shape = "Cone",
				Position = feet,
				Direction = look,
				Radius = enemy.TelegraphRadius or 32,
				Angle = math.rad(angle / 2),
				Ends = ends + 1.15,
			}
		end
		if kind == "Bloater" then
			table.insert(world.Hazards, { Kind = "Bloater", Position = feet, Radius = 8.5 })
		end
		if enemy.Boss and not enemy.Shroud then
			table.insert(world.Hazards, { Kind = "BossReach", Position = feet, Radius = 12 * math.max(1, model:GetScale() / 2.8) })
		end
	end
	for model, hazard in remembered do
		if hazard.Ends <= t or not model.Parent then
			remembered[model] = nil
		else
			table.insert(world.Hazards, hazard)
		end
	end
end

-- Acid pools, gas clouds and the bosses' geysers, traps and stomp rings (InfectedService and
-- BossService leave marker parts with their size and timing), and the act II spore drift.
local function addZones(world: any, t: number)
	local zones = workspace:FindFirstChild("InfectedZones")
	for _, marker in if zones then zones:GetChildren() else {} do
		if not marker:IsA("BasePart") then
			continue
		end
		local zone = marker:GetAttribute("Zone")
		local radius = marker:GetAttribute("Radius") or 6
		local ends = marker:GetAttribute("Ends")
		local position = marker.Position
		if zone == "Acid" or zone == "Gas" then
			table.insert(world.Hazards, { Kind = zone, Position = position, Radius = radius, Height = marker:GetAttribute("Height"), Ends = ends, Static = true })
		elseif zone == "Geyser" then
			local erupt = marker:GetAttribute("EruptAt") or ends or t
			table.insert(world.Hazards, { Kind = "Geyser", Position = position, Radius = radius, Ends = erupt + 0.8, Static = true })
		elseif zone == "Trap" then
			local burstAt = marker:GetAttribute("BurstAt")
			if burstAt then
				table.insert(world.Hazards, { Kind = "TrapBurst", Position = position, Radius = marker:GetAttribute("BurstRadius") or 5.5, Ends = burstAt + 0.3, Static = true })
			else
				table.insert(world.Hazards, { Kind = "Trap", Position = position, Radius = radius, Ends = ends, Static = true })
			end
		elseif zone == "Stomp" then
			table.insert(world.Hazards, {
				Kind = "Stomp",
				Shape = "Ring",
				Position = position,
				Radius = radius,
				Speed = marker:GetAttribute("Speed") or 34,
				Started = marker:GetAttribute("Started") or t,
				Ends = ends,
			})
		end
	end
	local spores = workspace:FindFirstChild("SporeClouds")
	for _, cloud in if spores then spores:GetChildren() else {} do
		if cloud:IsA("BasePart") then
			table.insert(world.Hazards, { Kind = "Gas", Position = cloud.Position - Vector3.new(0, 4, 0), Radius = 9, Height = 9 })
		end
	end
end

local function addDeployables(world: any)
	local deployables = workspace:FindFirstChild("Deployables")
	for _, child in if deployables then deployables:GetChildren() else {} do
		if child:IsA("Model") then
			if child.Name == "AmmoCrate" then
				table.insert(world.Crates, child:GetPivot().Position)
			elseif child.Name == "TraumaStation" or child.Name == "SanctuaryWard" then
				table.insert(world.Stations, child:GetPivot().Position)
			end
		end
	end
end

local function buildWorld(t: number): any
	local phase = GameState.get("Phase")
	local beacons = ctx.Beacons
	local site = beacons and beacons.activeSite and beacons.activeSite()
	local armed = beacons and beacons.armedSite and beacons.armedSite()
	local map = ctx.Map
	local supply = ctx.Supply and ctx.Supply.position and ctx.Supply.position()
	local evac = map and map.Evac
	local world = {
		Time = t,
		Phase = phase,
		Site = if site then circleOf(site) else nil,
		Armed = if armed then circleOf(armed) else nil,
		Route = routeFor(map, phase, armed),
		Supply = supply,
		SupplyKey = if supply then (GameState.get("SupplyEnds") or tostring(supply)) else nil,
		Evac = if evac then { Center = evac.LandingZone, Radius = evac.Radius or 18 } else nil,
		Dark = site ~= nil,
		Members = {},
		Enemies = {},
		Hazards = {},
		Crates = {},
		Stations = {},
		Ground = BotNav.ground,
	}
	for _, model in ctx.Squad.targets() do
		local root = rootOf(model)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then
			continue
		end
		local bot = byModel[model]
		local isBot = bot ~= nil or model:GetAttribute("Bot") == true
		local state = ctx.Health.state and ctx.Health.state(model)
		local reviver = state and state.BotReviver and state.BotReviver.Model
		table.insert(world.Members, {
			Key = model,
			Name = model.Name,
			Position = root.Position,
			Velocity = root.AssemblyLinearVelocity,
			Look = root.CFrame.LookVector,
			IsBot = isBot,
			IsPlayer = not isBot and BotService.Internal.playerOf(model) ~= nil,
			Downed = model:GetAttribute("Downed") == true,
			DownedUntil = model:GetAttribute("DownedUntil"),
			Health = humanoid.Health,
			MaxHealth = humanoid.MaxHealth,
			Bleed = model:GetAttribute("Bleed") or 0,
			Reviver = reviver,
			Index = bot and bot.Index,
		})
	end
	addEnemies(world, t)
	addZones(world, t)
	addDeployables(world)
	return world
end

-- A weapon as the brain sees it. A bow is a gun whose magazine is its quiver (no reloads); a staff a
-- full-auto gun whose magazine is the bolts its mana pays for, its reserve standing for the refill (so
-- the brain waits for mana instead of switching weapons, and saves it in lulls).
local function describe(slot: number, weapon: any, loadout: any): any
	if weapon.Kind == "Bow" then
		return {
			Slot = slot,
			Id = weapon.Id,
			Kind = "Gun",
			Type = "Bow",
			Auto = false,
			Mag = loadout.Mag[slot] or 0,
			MagSize = loadout.MagSize[slot] or weapon.Quiver or 1,
			Reserve = 0,
			ReserveFull = 0,
			Reloading = false,
			Range = MAX_RANGE + 10,
			Velocity = weapon.Velocity,
		}
	elseif weapon.Kind == "Staff" then
		local cost = (weapon.Mana and weapon.Mana.Cost) or 5
		local bolts = math.floor((loadout.ManaMax or 100) / cost)
		return {
			Slot = slot,
			Id = weapon.Id,
			Kind = "Gun",
			Type = "Staff",
			Auto = true,
			Mag = math.floor((loadout.Mana or 0) / cost),
			MagSize = bolts,
			Reserve = bolts,
			ReserveFull = bolts,
			Reloading = false,
			Range = math.min(MAX_RANGE, (weapon.FalloffEnd or 200) * 1.1),
			Velocity = weapon.Velocity,
		}
	end
	if weapon.Kind == "Gun" then
		local cap = if weapon.Type == "Bolt" or weapon.Type == "DMR" then BOLT_RANGE else MAX_RANGE
		local range = math.min(cap, (weapon.FalloffEnd or 200) * 1.25)
		if (weapon.Pellets or 1) > 1 then
			range = math.min(range, 36)
		end
		return {
			Slot = slot,
			Id = weapon.Id,
			Kind = "Gun",
			Type = weapon.Type,
			Auto = table.find(weapon.Modes or {}, "Auto") ~= nil,
			Mag = loadout.Mag[slot] or 0,
			MagSize = loadout.MagSize[slot] or weapon.Mag or 1,
			Reserve = loadout.Reserve[slot] or 0,
			ReserveFull = loadout.ReserveSize[slot] or weapon.Reserve or 0,
			Reloading = loadout.Reloading == slot,
			Range = range,
			Velocity = weapon.Velocity,
			Pellets = weapon.Pellets,
			HealAllies = weapon.HealAllies ~= nil,
		}
	end
	return {
		Slot = slot,
		Id = weapon.Id,
		Kind = "Melee",
		Type = weapon.Type,
		Mag = 0,
		MagSize = 0,
		Reserve = 0,
		Range = 10,
		MeleeRange = if weapon.Light then weapon.Light.Range else 6,
	}
end

-- One bot as the brain sees it.
local function botView(bot: Bot, world: any, t: number): any
	local model = bot.Model
	local member = nil
	for _, m in world.Members do
		if m.Key == model then
			member = m
			break
		end
	end
	if not member then
		return nil
	end
	local loadout = ctx.Weapons.botLoadout and ctx.Weapons.botLoadout(model)
	local slots = {}
	local equipped = nil
	if loadout then
		for slot = 1, 3 do
			local id = loadout.Slots[slot]
			local weapon = id and Weapons.get(id)
			if weapon then
				slots[slot] = describe(slot, weapon, loadout)
			end
		end
		equipped = slots[loadout.Equipped]
	end
	local items = {}
	for _, id in MEDS do
		items[id] = ctx.Inventory.count(model, id)
	end
	local abilities = {}
	local class = Classes.get(bot.Class)
	if class then
		for _, slot in { "Q", "F" } do
			local ability = (class.Abilities :: any)[slot]
			if ability then
				local readyAt = if ctx.Abilities.cooldownOf then ctx.Abilities.cooldownOf(model, slot) else 0
				abilities[slot] = { Id = ability.Id, Kind = ability.Kind, Item = ability.Item, Prop = ability.Prop, Params = ability.Params, Ready = t >= readyAt }
			end
		end
	end
	return {
		Key = model,
		Index = bot.Index,
		Class = bot.Class,
		Member = member,
		Memory = bot.Memory,
		Weapon = equipped or { Slot = 0, Kind = "None", Mag = 0, MagSize = 0, Reserve = 0, Range = 0 },
		Slots = slots,
		Items = items,
		Abilities = abilities,
		Using = model:GetAttribute("Using"),
		Rooted = model:GetAttribute("Rooted") == true,
		Concussed = (model:GetAttribute("Concussed") or 0) > t,
		Mask = (model:GetAttribute("Mask") or 0) > 0,
		Fractured = {
			Leg = model:GetAttribute("Frac_LeftLeg") == true or model:GetAttribute("Frac_RightLeg") == true,
			Arm = model:GetAttribute("Frac_LeftArm") == true or model:GetAttribute("Frac_RightArm") == true,
		},
		CanSee = function(enemy: any): boolean
			return canSee(bot, enemy, t)
		end,
	}
end

---------------------------------------------------------------------------------------------------
-- Doing

local function face(bot: Bot, point: Vector3?)
	local root = bot.Root
	if point then
		local direction = unitFlat(point - root.Position)
		if direction.Magnitude > 0.5 then
			bot.Humanoid.AutoRotate = false
			local align = bot.Align
			if align and align.Parent then
				align.CFrame = CFrame.lookAt(Vector3.zero, direction)
				align.Enabled = true
			else
				root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
			end
			return
		end
	end
	bot.Humanoid.AutoRotate = true
	if bot.Align then
		bot.Align.Enabled = false
	end
end

-- Turns the bot at once (a deployable goes where the root looks).
local function turnNow(bot: Bot, direction: Vector3)
	local flatDir = unitFlat(direction)
	if flatDir.Magnitude < 0.5 then
		return
	end
	local root = bot.Root
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flatDir)
	if bot.Align then
		bot.Align.CFrame = CFrame.lookAt(Vector3.zero, flatDir)
	end
end

local function useAbility(bot: Bot, ability: any)
	local root = bot.Root
	local turn = ability.Face or (if ability.Point then ability.Point - root.Position else nil) or ability.Direction
	if turn then
		turnNow(bot, turn)
	end
	local direction = ability.Direction or root.CFrame.LookVector
	-- In a thread of its own: whatever the ability does, the think goes on.
	task.spawn(ctx.Abilities.use, bot.Model, ability.Slot, eyeOf(bot), direction)
end

-- At a supply cache: a full reserve (a full quiver) and bandages up to two. Bots earn no kill scrip, so
-- they don't shop like players; this keeps them in the fight for the whole run.
local function restock(bot: Bot)
	local model = bot.Model
	local loadout = ctx.Weapons.botLoadout and ctx.Weapons.botLoadout(model)
	if loadout then
		local low = false
		for slot = 1, 2 do
			local full = loadout.ReserveSize[slot]
			local weapon = Weapons.get(loadout.Slots[slot])
			if weapon and weapon.Kind == "Bow" then
				full = loadout.MagSize[slot]
				if full and (loadout.Mag[slot] or 0) < full * 0.6 then
					low = true
				end
			elseif full and full > 0 and (loadout.Reserve[slot] or 0) < full * 0.6 then
				low = true
			end
		end
		if low then
			ctx.Weapons.refill(model, 1)
		end
	end
	local bandages = ctx.Inventory.count(model, "Bandage")
	if bandages < 2 then
		ctx.Inventory.add(model, "Bandage", 2 - bandages)
	end
end

local function startBurst(bot: Bot, intent: any, t: number)
	if bot.Trigger or t < bot.NextBurst then
		return
	end
	local target = intent.Target.Key
	local root = rootOf(target)
	if not root or not intent.Aim then
		return
	end
	local rounds = math.max(1, intent.Burst or 1)
	bot.Trigger = {
		Target = target,
		Offset = intent.Aim - root.Position,
		Left = rounds,
		Until = t + 0.7,
		-- Full auto comes in bursts with a breath between them.
		Pause = if rounds > 1 then 0.15 + rng:NextNumber(0, 0.25) else 0,
	}
	bot.NextLineCheck = 0
end

local function act(bot: Bot, intent: any, t: number)
	local model = bot.Model
	-- Revives: start, keep going, or let go.
	local revivee = intent.Revive and intent.Revive.Key
	if revivee then
		local state = ctx.Health.state and ctx.Health.state(revivee)
		local mine = state and state.BotReviver and state.BotReviver.Model == model
		if bot.Reviving ~= revivee or not mine then
			if bot.Reviving and bot.Reviving ~= revivee then
				ctx.Health.cancelBotRevive(model)
			end
			if ctx.Health.startBotRevive(revivee, model) then
				bot.Reviving = revivee
				model:SetAttribute("AnimState", "Revive")
			end
		end
	elseif bot.Reviving then
		ctx.Health.cancelBotRevive(model)
		bot.Reviving = nil
		if model:GetAttribute("AnimState") == "Revive" then
			model:SetAttribute("AnimState", nil)
		end
	end
	-- Weapons
	if intent.Equip then
		ctx.Weapons.botEquip(model, intent.Equip)
		bot.Trigger = nil
	elseif intent.Reload then
		ctx.Weapons.reload(model)
		bot.Trigger = nil
	end
	if intent.Fire and intent.Target and not intent.Equip and not intent.Reload then
		if bot.Trigger and bot.Trigger.Target ~= intent.Target.Key then
			bot.Trigger = nil
		end
		startBurst(bot, intent, t)
	elseif not intent.Fire then
		bot.Trigger = nil
	end
	if intent.Melee and intent.Target then
		ctx.Weapons.botMelee(model, intent.Target.Position - bot.Root.Position, intent.Heavy == true)
	end
	-- The Cleric's healing bolt at a hurt squadmate.
	if intent.HealShot and intent.Aim and not intent.Equip and not intent.Reload then
		bot.Trigger = nil
		ctx.Weapons.botFire(model, intent.Aim, intent.HealShot.Key)
	end
	-- Meds, abilities, restocking
	if intent.UseItem and not model:GetAttribute("Using") then
		ctx.Health.beginUse(model, intent.UseItem)
	end
	if intent.Ability then
		useAbility(bot, intent.Ability)
	end
	if intent.Restock then
		restock(bot)
	end
	-- What other clients see: the sprint pose, and the aiming pose when shooting at range.
	model:SetAttribute("Sprinting", if intent.Speed == "Sprint" and not intent.Fire then true else nil)
	local aiming = intent.Fire and intent.Target and flatDist(intent.Target.Position, bot.Root.Position) > 15
	model:SetAttribute("Aiming", if aiming then true else nil)
end

local function move(bot: Bot, intent: any, world: any, t: number)
	local model = bot.Model
	local humanoid = bot.Humanoid
	local speed = intent.Speed
	local base = if speed == "Sprint" then SPRINT_SPEED elseif speed == "Crawl" then CRAWL_SPEED else WALK_SPEED
	if model:GetAttribute("Using") then
		base *= 0.5
	end
	if model:GetAttribute("Rooted") then
		base = 0
	end
	humanoid.WalkSpeed = base * (model:GetAttribute("SpeedMult") or 1) * PlayerStats.get(model, "MoveSpeed")
	local others = {}
	local except = intent.Revive and intent.Revive.Key
	for _, member in world.Members do
		if member.Key ~= model and member.Key ~= except then
			table.insert(others, member.Position)
		end
	end
	local goal = if speed == "Still" then nil else intent.Goal
	BotNav.drive(bot.Nav, humanoid, bot.Root, goal, { Arrive = intent.Arrive, Others = others }, t)
	if intent.Jump then
		humanoid.Jump = true
	end
	face(bot, if model:GetAttribute("Downed") then nil else intent.Face)
end

-- Fires the bursts the intents started, every frame, re-checking the line of fire (walls and teammates).
local function pullTriggers(t: number)
	for _, bot in bots do
		local trigger = bot.Trigger
		if not trigger then
			continue
		end
		local target = trigger.Target
		local root = rootOf(target)
		if trigger.Left <= 0 or t > trigger.Until or not root or not target.Parent or target:GetAttribute("Dead") or bot.Model:GetAttribute("Dead") then
			bot.Trigger = nil
			bot.NextBurst = t + trigger.Pause
			continue
		end
		local aim = root.Position + trigger.Offset
		if t >= bot.NextLineCheck then
			bot.NextLineCheck = t + 0.1
			local eye = eyeOf(bot)
			local clear = clearLine(eye, aim)
			if clear and lastWorld then
				local members = {}
				for _, model in ctx.Squad.targets() do
					local r = rootOf(model)
					if r and model ~= bot.Model then
						table.insert(members, { Key = model, Position = r.Position, Downed = model:GetAttribute("Downed") == true })
					end
				end
				clear = not BotBrain.lineBlocked({ Members = members }, { Member = { Key = bot.Model, Position = bot.Root.Position } }, aim)
			end
			bot.ClearShot = clear
		end
		if bot.ClearShot and ctx.Weapons.botFire(bot.Model, aim) then
			trigger.Left -= 1
		end
	end
end

-- Boss stomp rings: jump the moment one is about to pass (every frame, the timing is tight).
local function jumpRings(t: number)
	local world = lastWorld
	if not world or #world.Hazards == 0 then
		return
	end
	for _, bot in bots do
		if bot.Model.Parent and not bot.Model:GetAttribute("Downed") and BotBrain.ringJump(bot.Root.Position, world.Hazards, t, 0.12) then
			bot.Humanoid.Jump = true
		end
	end
end

local nextRefresh = 0

-- One think for every bot. Never yields.
local function step(_dt: number)
	local started = os.clock()
	local t = now()
	if t >= nextRefresh then
		nextRefresh = t + 2
		BotNav.refreshParams()
		for _, bot in bots do
			table.clear(bot.Sight)
		end
		table.clear(aimCache)
	end
	refreshSight()
	local world = buildWorld(t)
	lastWorld = world
	local views = {}
	for _, bot in bots do
		local model = bot.Model
		if model.Parent and not model:GetAttribute("Dead") then
			local view = botView(bot, world, t)
			if view then
				table.insert(views, view)
			end
		else
			bot.Trigger = nil
		end
	end
	table.sort(views, function(a, b)
		return a.Index < b.Index
	end)
	lastViews = views
	local plan = BotBrain.plan(world, views, lastPlan)
	lastPlan = plan
	local claims = {}
	for _, view in views do
		local bot = byModel[view.Key]
		local ok, intent = pcall(BotBrain.decide, world, view, plan, claims)
		if not ok then
			warn("[BotService] decide: " .. tostring(intent))
			continue
		end
		bot.Intent = intent
		table.insert(claims, intent.Goal or view.Member.Position)
		local okAct, errAct = pcall(act, bot, intent, t)
		if not okAct then
			warn("[BotService] act: " .. tostring(errAct))
		end
		local okMove, errMove = pcall(move, bot, intent, world, t)
		if not okMove then
			warn("[BotService] move: " .. tostring(errMove))
		end
	end
	local spent = os.clock() - started
	stepStats.Steps += 1
	stepStats.Total += spent
	stepStats.Worst = math.max(stepStats.Worst, spent)
end

function BotService.init(context: any)
	ctx = context
	folder = workspace:FindFirstChild("Bots") :: Folder or Instance.new("Folder")
	folder.Name = "Bots"
	folder.Parent = workspace
	BotNav.refreshParams()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		BotNav.step(dt)
		if #bots == 0 then
			return
		end
		local t = now()
		pullTriggers(t)
		jumpRings(t)
		accumulator += dt
		if accumulator < THINK or BotService.Paused then
			return
		end
		local elapsed = accumulator
		accumulator = 0
		local ok, err = pcall(step, elapsed)
		if not ok then
			warn("[BotService] " .. tostring(err))
		end
	end)
end

-- For tests (tests/check_bots.luau) and debugging.
BotService.Internal = {
	step = step,
	bots = function(): { Bot }
		return bots
	end,
	botOf = function(model: Model): Bot?
		return byModel[model]
	end,
	world = function(): any
		return lastWorld
	end,
	plan = function(): any
		return lastPlan
	end,
	views = function(): { any }
		return lastViews
	end,
	stats = function(): any
		return stepStats
	end,
	pullTriggers = pullTriggers,
	buildWorld = buildWorld,
	freeSpot = freeSpot,
	-- Whose character a model is (tests stand dummies in for players).
	playerOf = function(model: Model): Player?
		return Players:GetPlayerFromCharacter(model)
	end,
}

return BotService
