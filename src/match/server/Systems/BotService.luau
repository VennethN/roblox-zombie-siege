-- Bot squadmates for empty slots: they stand inside the beacon's light, shoot the infected they can see,
-- revive downed teammates, patch themselves up, use their class abilities and follow the squad between
-- acts. Bots are R15 rigs in workspace.Bots with attributes Bot, InRun, Class.
local PathfindingService = game:GetService("PathfindingService")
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

local BotService = {}

local NAMES = { "Ash", "Brick", "Cole", "Dune", "Ember", "Flint", "Harper", "Ivo", "Juno", "Kestrel" }

type Bot = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Class: string,
	Index: number,
	Goal: Vector3?,
	Path: { Vector3 },
	PathGoal: Vector3?,
	LastPos: Vector3,
	StuckFor: number,
	NextThink: number,
	NextAbility: number,
	Target: Model?,
	TargetSince: number,
	Reviving: Model?,
}

local ctx: any
local folder: Folder
local bots: { Bot } = {}
local desired = 0
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Classes for bots: the ones nobody in the squad plays first, a medic early.
local function pickClasses(count: number): { string }
	local taken: { [string]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local class = player:GetAttribute("Class")
		if typeof(class) == "string" then
			taken[class] = true
		end
	end
	local order = { "Medic", "Rifleman", "Gunner", "Scout", "Breacher", "Vanguard" }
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

local function spawnBot(index: number, classId: string, cf: CFrame): Bot?
	local class = Classes.get(classId)
	if not class then
		return nil
	end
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
	humanoid.WalkSpeed = 15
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
		Goal = nil,
		Path = {},
		PathGoal = nil,
		LastPos = root.Position,
		StuckFor = 0,
		NextThink = 0,
		NextAbility = now() + rng:NextNumber(4, 8),
		Target = nil,
		TargetSince = 0,
		Reviving = nil,
	}
	table.insert(bots, bot)
	return bot
end

function BotService.setDesired(count: number)
	desired = math.clamp(count, 0, 3)
end

function BotService.spawnAll(spawns: { CFrame })
	BotService.despawnAll()
	local classes = pickClasses(desired)
	for i = 1, desired do
		local cf = spawns[((i + 1) % #spawns) + 1] or spawns[1]
		spawnBot(i, classes[i], cf * CFrame.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)))
	end
end

function BotService.despawnAll()
	for _, bot in bots do
		ctx.Squad.removeBot(bot.Model)
		ctx.Weapons.remove(bot.Model)
		ctx.Inventory.remove(bot.Model)
		ctx.Scrip.remove(bot.Model)
		PlayerStats.remove(bot.Model)
		bot.Model:Destroy()
	end
	bots = {}
end

-- Dead bots come back with the squad at the next act.
function BotService.respawnDead(near: Vector3)
	for i = #bots, 1, -1 do
		local bot = bots[i]
		if not bot.Model.Parent or bot.Model:GetAttribute("Dead") then
			local classId, index = bot.Class, bot.Index
			ctx.Squad.removeBot(bot.Model)
			ctx.Weapons.remove(bot.Model)
			local scrip = ctx.Scrip.get(bot.Model)
			local perks = PlayerStats.perks(bot.Model)
			PlayerStats.remove(bot.Model)
			bot.Model:Destroy()
			table.remove(bots, i)
			local fresh = spawnBot(index, classId, CFrame.new(near + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6))))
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
	local classes = pickClasses(1)
	spawnBot(#bots + 1, classes[1], CFrame.new(near))
end

function BotService.removeOne()
	local bot = table.remove(bots)
	if bot then
		desired = math.max(0, desired - 1)
		ctx.Squad.removeBot(bot.Model)
		ctx.Weapons.remove(bot.Model)
		PlayerStats.remove(bot.Model)
		bot.Model:Destroy()
	end
end

---------------------------------------------------------------------------------------------------
-- Thinking

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Include

local function canSee(from: Vector3, to: Vector3): boolean
	local mapFolder = ctx.Map and ctx.Map.Folder
	losParams.FilterDescendantsInstances = if mapFolder then { mapFolder, workspace.Terrain } else { workspace.Terrain }
	local delta = to - from
	return workspace:Raycast(from, delta, losParams) == nil
end

local function moveTo(bot: Bot, goal: Vector3)
	bot.Goal = goal
	local flat = Vector3.new(goal.X - bot.Root.Position.X, 0, goal.Z - bot.Root.Position.Z)
	if flat.Magnitude < 2.5 then
		bot.Humanoid:MoveTo(bot.Root.Position)
		bot.Path = {}
		return
	end
	-- Use a path when the straight line is blocked or the bot got stuck.
	if bot.PathGoal == nil or (bot.PathGoal - goal).Magnitude > 8 or bot.StuckFor > 1.5 then
		bot.Path = {}
		bot.PathGoal = goal
		if not canSee(bot.Root.Position + Vector3.new(0, 1, 0), goal + Vector3.new(0, 2, 0)) or bot.StuckFor > 1.5 then
			local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
			local ok = pcall(function()
				path:ComputeAsync(bot.Root.Position, goal)
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				for _, waypoint in path:GetWaypoints() do
					table.insert(bot.Path, waypoint.Position)
				end
			end
		end
		if bot.StuckFor > 1.5 then
			bot.Humanoid.Jump = true
			bot.StuckFor = 0
		end
	end
	while #bot.Path > 0 and (Vector3.new(bot.Path[1].X - bot.Root.Position.X, 0, bot.Path[1].Z - bot.Root.Position.Z)).Magnitude < 3 do
		table.remove(bot.Path, 1)
	end
	bot.Humanoid:MoveTo(if #bot.Path > 0 then bot.Path[1] else goal)
end

local function face(bot: Bot, point: Vector3)
	local flat = Vector3.new(point.X - bot.Root.Position.X, 0, point.Z - bot.Root.Position.Z)
	if flat.Magnitude > 0.1 then
		bot.Humanoid.AutoRotate = false
		bot.Root.CFrame = CFrame.lookAt(bot.Root.Position, bot.Root.Position + flat)
	end
end

local function nearestInfected(bot: Bot, range: number): (Model?, number)
	local best, bestDistance = nil, range
	for _, model in ctx.Weapons.infectedNear(bot.Root.Position, range) do
		local root = rootOf(model)
		if root then
			local distance = (root.Position - bot.Root.Position).Magnitude
			if distance < bestDistance and canSee(bot.Root.Position + Vector3.new(0, 1.5, 0), root.Position) then
				best, bestDistance = model, distance
			end
		end
	end
	return best, bestDistance
end

local function goalPosition(bot: Bot): Vector3?
	local phase = GameState.get("Phase")
	local site = ctx.Beacons.activeSite()
	if (phase == "Surge" or phase == "Boarding" or phase == "EvacCall") and ctx.Map.Evac then
		local lz = ctx.Map.Evac.LandingZone
		local angle = bot.Index * 2.1
		return lz + Vector3.new(math.cos(angle) * 6, 0, math.sin(angle) * 6)
	end
	if phase == "Supply" then
		local position = ctx.Supply.position()
		if position then
			return position + Vector3.new(bot.Index * 3 - 6, 0, 6)
		end
	end
	if site and phase ~= "Travel" then
		local angle = bot.Index * 2.1 + 0.6
		local r = site.Radius * 0.42
		return site.Beacon.Position + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
	end
	-- Travelling: follow the nearest player, or head for the armed beacon.
	local best, bestDistance = nil, math.huge
	for _, player in ctx.Squad.players() do
		local root = rootOf(player.Character)
		if root and not (player.Character :: Model):GetAttribute("Downed") then
			local distance = (root.Position - bot.Root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = root.Position, distance
			end
		end
	end
	if best then
		if bestDistance < 10 then
			return nil
		end
		return best
	end
	local armed = ctx.Beacons.armedSite()
	return armed and armed.Beacon.Position or nil
end

local function useAbilities(bot: Bot, target: Model?, targetDistance: number)
	local t = now()
	if t < bot.NextAbility then
		return
	end
	bot.NextAbility = t + rng:NextNumber(3, 6)
	local class = Classes.get(bot.Class)
	if not class then
		return
	end
	local health = bot.Humanoid.Health / math.max(1, bot.Humanoid.MaxHealth)
	for _, slot in { "Q", "F" } do
		local ability = (class.Abilities :: any)[slot]
		local ready = now() >= ((ctx.Abilities.cooldownOf and ctx.Abilities.cooldownOf(bot.Model, slot)) or 0)
		if not ready then
			continue
		end
		local use = false
		local troot = rootOf(target)
		if ability.Kind == "Throw" or ability.Kind == "ThrowMark" then
			use = troot ~= nil and targetDistance > 10 and #ctx.Weapons.infectedNear(troot.Position, 10) >= 3
		elseif ability.Kind == "SelfBuff" then
			use = health < 0.55
		elseif ability.Kind == "ThrowHeal" or ability.Kind == "Aura" then
			for _, member in ctx.Squad.standing() do
				local humanoid = member:FindFirstChildOfClass("Humanoid")
				local mroot = rootOf(member)
				if humanoid and mroot and humanoid.Health / humanoid.MaxHealth < 0.6 and (mroot.Position - bot.Root.Position).Magnitude < 20 then
					use = true
				end
			end
		elseif ability.Kind == "Deploy" or ability.Kind == "Mine" then
			use = ctx.Beacons.activeSite() ~= nil and GameState.get("Phase") == "Wave" and target ~= nil
		elseif ability.Kind == "Cone" then
			use = #ctx.Weapons.infectedNear(bot.Root.Position, 8) >= 2
		end
		if use then
			local origin = bot.Root.Position + Vector3.new(0, 1.5, 0)
			local direction = if troot then (troot.Position - origin).Unit else bot.Root.CFrame.LookVector
			ctx.Abilities.use(bot.Model, slot, origin, direction)
			return
		end
	end
end

local function think(bot: Bot, dt: number)
	local model = bot.Model
	if not model.Parent or model:GetAttribute("Dead") then
		return
	end
	if model:GetAttribute("Downed") then
		bot.Humanoid:MoveTo(bot.Root.Position)
		bot.Humanoid.WalkSpeed = 2
		return
	end
	bot.Humanoid.WalkSpeed = 15 * (model:GetAttribute("SpeedMult") or 1)
	-- Stuck detection
	local moved = (bot.Root.Position - bot.LastPos).Magnitude
	if bot.Goal and moved < 0.4 * dt * 10 and (bot.Goal - bot.Root.Position).Magnitude > 4 then
		bot.StuckFor += dt
	else
		bot.StuckFor = 0
	end
	bot.LastPos = bot.Root.Position
	-- Heal up
	local health = bot.Humanoid.Health / math.max(1, bot.Humanoid.MaxHealth)
	if (health < 0.45 or (model:GetAttribute("Bleed") or 0) > 0) and not model:GetAttribute("Using") then
		for _, item in { "Bandage", "TraumaPad" } do
			if ctx.Inventory.count(model, item) > 0 then
				ctx.Health.beginUse(model, item)
				break
			end
		end
	end
	-- Revive a downed teammate nearby
	local revivee: Model? = nil
	for _, member in ctx.Squad.targets() do
		if member ~= model and member:GetAttribute("Downed") then
			local mroot = rootOf(member)
			if mroot and (mroot.Position - bot.Root.Position).Magnitude < 50 then
				revivee = member
				break
			end
		end
	end
	if revivee then
		local mroot = rootOf(revivee) :: BasePart
		if (mroot.Position - bot.Root.Position).Magnitude <= 4.5 then
			bot.Humanoid:MoveTo(bot.Root.Position)
			if bot.Reviving ~= revivee then
				bot.Reviving = revivee
				ctx.Health.startBotRevive(revivee, model)
				model:SetAttribute("AnimState", "Revive")
			end
			return
		end
		moveTo(bot, mroot.Position)
	else
		if bot.Reviving then
			ctx.Health.cancelBotRevive(model)
			bot.Reviving = nil
			model:SetAttribute("AnimState", nil)
		end
		local goal = goalPosition(bot)
		if goal then
			moveTo(bot, goal)
		else
			bot.Goal = nil
			bot.Humanoid:MoveTo(bot.Root.Position)
		end
	end
	-- Fight
	local weaponId = model:GetAttribute("WeaponId")
	local weapon = weaponId and Weapons.get(weaponId)
	local melee = weapon and weapon.Kind == "Melee"
	local target, distance = nearestInfected(bot, if melee then 18 else 110)
	if target then
		local troot = rootOf(target) :: BasePart
		if target ~= bot.Target then
			bot.Target = target
			bot.TargetSince = now()
		end
		face(bot, troot.Position)
		if melee then
			if distance <= 6.5 then
				ctx.Weapons.botMelee(model, troot.Position - bot.Root.Position)
			elseif not revivee and distance < 18 then
				moveTo(bot, troot.Position)
			end
		elseif now() - bot.TargetSince > 0.35 then
			local head = target:FindFirstChild("Head") :: BasePart?
			local aim = if head and rng:NextNumber() < 0.35 then head.Position else troot.Position + Vector3.new(0, 0.6, 0)
			ctx.Weapons.botFire(model, aim)
		end
		useAbilities(bot, target, distance)
	else
		bot.Target = nil
		bot.Humanoid.AutoRotate = true
		local mag, reserve = ctx.Weapons.botAmmo(model)
		if weapon and weapon.Kind == "Gun" and weapon.Mag and mag < weapon.Mag and reserve > 0 then
			ctx.Weapons.reload(model)
		end
	end
end

function BotService.init(context: any)
	ctx = context
	folder = workspace:FindFirstChild("Bots") :: Folder or Instance.new("Folder")
	folder.Name = "Bots"
	folder.Parent = workspace
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.15 then
			return
		end
		local step = accumulator
		accumulator = 0
		for _, bot in bots do
			local ok, err = pcall(think, bot, step)
			if not ok then
				warn("[BotService] " .. tostring(err))
			end
		end
	end)
end

return BotService
