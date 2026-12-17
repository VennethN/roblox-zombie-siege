-- Defenders: R15 characters that players hire on the defence pads. They hold their pad and fight.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Defenders = require(Shared.Config.Defenders)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local GameState = require(script.Parent.GameState)
local NpcFactory = require(script.Parent.NpcFactory)

local DefenderService = {}

export type Entry = {
	Type: string,
	Config: any,
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Pad: any,
	Owner: Player?,
	NextAction: number,
	Dead: boolean,
	-- Turrets: the parts that turn with the head, relative to the pivot, and the current yaw.
	TurretParts: { { Part: BasePart, Offset: CFrame } }?,
	Pivot: Vector3?,
	Yaw: number?,
	-- Barrier walls: when they run out, who put them up, and the wall's ends (zombies attack the
	-- nearest point on it).
	ExpiresAt: number?,
	OwnerKey: any,
	Segment: { Vector3 }?,
}

local ctx: any
local templates = Instance.new("Folder")
templates.Name = "DefenderTemplates"
templates.Parent = ServerStorage

local list: { Entry } = {}
local TICK = 0.15

local function now(): number
	return GameState.now()
end

function DefenderService.buildTemplates()
	for typeName, cfg in Defenders do
		if typeof(cfg) == "table" and cfg.Colors then
			task.spawn(function()
				local model = NpcFactory.create(typeName, cfg.Colors, { CollisionGroup = "Defenders" })
				model.Parent = templates
			end)
		end
	end
end

function DefenderService.all(): { Entry }
	return list
end

local function setPadPrompt(pad: any, enabled: boolean)
	local prompt = pad.Part:FindFirstChild("HirePrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = enabled
	end
end

local function remove(entry: Entry)
	local index = table.find(list, entry)
	if index then
		table.remove(list, index)
	end
	if entry.Pad and entry.Pad.Defender == entry then
		entry.Pad.Defender = nil
		setPadPrompt(entry.Pad, true)
	end
end

local function label(model: Model, text: string)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "DefenderLabel"
	gui.Size = UDim2.fromOffset(160, 24)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 80
	gui.AlwaysOnTop = false
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.TextColor3 = Color3.fromRGB(190, 230, 255)
	textLabel.TextStrokeTransparency = 0.4
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = head
end

function DefenderService.hire(player: Player, padId: number, typeName: string): (boolean, string?)
	local phase = GameState.get("Phase")
	if phase ~= "Prep" and phase ~= "Wave" and phase ~= "Extraction" then
		return false, "Defenders can be hired once the match starts."
	end
	local cfg = Defenders[typeName]
	local pad = ctx.Map.Pads[padId]
	local template = templates:FindFirstChild(typeName)
	if not (cfg and pad and (template or cfg.Model) and cfg.Cost) then
		return false, nil
	end
	if pad.Defender then
		return false, "That pad already has a defender."
	end
	local root = Util.getRoot(player.Character)
	if not root or Util.flat(root.Position - pad.Position).Magnitude > 16 then
		return false, "Move closer to the pad."
	end
	local cost = math.floor(cfg.Cost * ctx.Stats.get(player, "DefenderCost") + 0.5)
	if not ctx.Players.spendCoins(player, cost) then
		return false, "Not enough coins."
	end

	if cfg.Model then
		return DefenderService.placeTurret(player, pad, typeName, cfg)
	end
	local model = (template :: Model):Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local npcRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = NpcFactory.standingHeight(model)
	local position = pad.Position + Vector3.new(0, 0.5 + height, 0)
	model:PivotTo(CFrame.lookAt(position, position + pad.Facing))
	for _, weapon in cfg.Weapons do
		ctx.Assets.mountWeapon(model, weapon.Model, weapon.Hand)
	end
	npcRoot.Anchored = true
	humanoid.MaxHealth = math.floor(cfg.Health * ctx.Stats.get(player, "DefenderHealth"))
	humanoid.Health = humanoid.MaxHealth
	model:SetAttribute("Defender", typeName)
	model:SetAttribute("HoldAnim", cfg.HoldAnim)
	model:SetAttribute("Owner", player.DisplayName)
	label(model, string.format("%s · %s", cfg.DisplayName, player.DisplayName))
	model.Parent = workspace:FindFirstChild("Defenders")

	local entry: Entry = {
		Type = typeName,
		Config = cfg,
		Model = model,
		Humanoid = humanoid,
		Root = npcRoot,
		Pad = pad,
		Owner = player,
		NextAction = now() + 0.5,
		Dead = false,
	}
	pad.Defender = entry
	setPadPrompt(pad, false)
	table.insert(list, entry)
	GameState.fx("Heal", { Position = position })
	return true, nil
end

local function baseName(name: string): string
	return (string.gsub(name, "[%._]%d+$", ""))
end

-- Turrets are props, not characters: a Humanoid inside the model just stores (and shows) their health.
function DefenderService.placeTurret(player: Player, pad: any, typeName: string, cfg: any): (boolean, string?)
	local folder = workspace:FindFirstChild("Defenders")
	local position = pad.Position + Vector3.new(0, 0.5, 0)
	local facing = CFrame.lookAt(position, position + pad.Facing)
	local model = ctx.Assets.placeProp(cfg.Model, facing, folder :: Instance)
	model.Name = cfg.DisplayName
	local base: BasePart? = nil
	local pivot: Vector3? = nil
	local rotating: { { Part: BasePart, Offset: CFrame } } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("Attachment") and inst.Name == "Pivot" then
			pivot = inst.WorldPosition
		end
	end
	local pivotPosition = pivot or (position + Vector3.new(0, 3.3, 0))
	local pivotFrame = CFrame.new(pivotPosition) * facing.Rotation
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = true
			part.CanQuery = true
			local key = baseName(part.Name)
			if key == "Head" or key == "Barrel" or key == "Glow" then
				table.insert(rotating, { Part = part, Offset = pivotFrame:ToObjectSpace(part.CFrame) })
			elseif not base or key == "Base" then
				base = part
			end
		end
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = math.floor(cfg.Health * ctx.Stats.get(player, "DefenderHealth"))
	humanoid.Health = humanoid.MaxHealth
	humanoid.DisplayName = ""
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	humanoid.Parent = model
	model:SetAttribute("Defender", typeName)
	model:SetAttribute("Owner", player.DisplayName)
	label(model, string.format("%s · %s", cfg.DisplayName, player.DisplayName))
	local _, yaw, _ = facing:ToOrientation()
	local entry: Entry = {
		Type = typeName,
		Config = cfg,
		Model = model,
		Humanoid = humanoid,
		Root = base or (model.PrimaryPart :: BasePart),
		Pad = pad,
		Owner = player,
		NextAction = now() + 0.5,
		Dead = false,
		TurretParts = rotating,
		Pivot = pivotPosition,
		Yaw = yaw,
	}
	pad.Defender = entry
	setPadPrompt(pad, false)
	table.insert(list, entry)
	GameState.fx("Heal", { Position = position + Vector3.new(0, 2, 0) })
	return true, nil
end

local function die(entry: Entry)
	if entry.Dead then
		return
	end
	entry.Dead = true
	remove(entry)
	if entry.Type == "Barrier" then
		-- The wall flickers out instead of falling over.
		GameState.fx("Pulse", { Position = entry.Root.Position, Radius = 6, Color = Color3.fromRGB(255, 200, 60) })
		entry.Model:Destroy()
		return
	end
	if entry.TurretParts then
		GameState.fx("Explosion", { Position = entry.Root.Position + Vector3.new(0, 2, 0), Radius = 6 })
	end
	entry.Model:SetAttribute("HoldAnim", nil)
	for _, joint in entry.Model:GetDescendants() do
		if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
			joint:Destroy()
		end
	end
	entry.Root.Anchored = false
	if entry.Owner and entry.Owner.Parent then
		GameState.notify(entry.Owner, "Your " .. entry.Config.DisplayName .. " has fallen.", Color3.fromRGB(255, 140, 100), 2.5)
	end
	task.delay(2.5, function()
		entry.Model:Destroy()
	end)
end

-- The Juggernaut's barrier wall: blocks zombies (not heroes or bullets) and draws them to attack it
-- until it breaks or runs out. One per hero; a new one replaces the old.
local BARRIER_CONFIG = { DisplayName = "Barrier Wall", TauntRadius = 18 }

function DefenderService.placeBarrier(actor: any, cf: CFrame, ability: any): Entry
	for _, other in table.clone(list) do
		if other.Type == "Barrier" and other.OwnerKey == actor.Key then
			die(other)
		end
	end
	local folder = workspace:FindFirstChild("Defenders")
	local model = ctx.Assets.placeProp("BarrierWall", cf, folder :: Instance)
	model.Name = "Barrier Wall"
	local field: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = true
			part.CanQuery = false
			part.CollisionGroup = "Barriers"
			if string.find(part.Name, "Field") then
				field = part
			end
		end
	end
	local _, size = model:GetBoundingBox()
	local root = field or model:FindFirstChildWhichIsA("BasePart", true) :: BasePart
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = math.floor(ability.Health * (if actor.Player then ctx.Stats.get(actor.Player, "DefenderHealth") else 1))
	humanoid.Health = humanoid.MaxHealth
	humanoid.DisplayName = ""
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.Parent = model
	model:SetAttribute("Defender", "Barrier")
	local halfWidth = size.X / 2 - 0.5
	local centre = cf.Position + Vector3.new(0, 3, 0)
	local entry: Entry = {
		Type = "Barrier",
		Config = BARRIER_CONFIG,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Pad = nil,
		Owner = actor.Player,
		NextAction = now(),
		Dead = false,
		ExpiresAt = now() + ability.Duration,
		OwnerKey = actor.Key,
		Segment = { centre - cf.RightVector * halfWidth, centre + cf.RightVector * halfWidth },
	}
	table.insert(list, entry)
	return entry
end

function DefenderService.damage(entry: Entry, amount: number)
	if entry.Dead or amount <= 0 then
		return
	end
	amount *= 1 - (entry.Config.DamageReduction or 0)
	entry.Humanoid.Health -= amount
	GameState.fx("Hit", { Position = entry.Root.Position + Vector3.new(0, 1.5, 0), Amount = math.floor(amount + 0.5), Attacker = 0, Friendly = true })
	if entry.Humanoid.Health <= 0 then
		die(entry)
	end
end

function DefenderService.heal(entry: Entry, amount: number)
	if not entry.Dead then
		entry.Humanoid.Health = math.min(entry.Humanoid.MaxHealth, entry.Humanoid.Health + amount)
	end
end

function DefenderService.clearAll()
	for _, entry in table.clone(list) do
		entry.Dead = true
		remove(entry)
		entry.Model:Destroy()
	end
end

---------------------------------------------------------------------------------------------------
-- AI

local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude

local function face(entry: Entry, position: Vector3)
	local root = entry.Root
	local flat = Vector3.new(position.X, root.Position.Y, position.Z)
	if (flat - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
end

-- The owner's combat actor, so kills earn them coins; nil once they have left.
local function attacker(entry: Entry): any
	return if entry.Owner and entry.Owner.Parent then ctx.Combat.actorForPlayer(entry.Owner) else nil
end

local function ownerDamage(entry: Entry, base: number): number
	if entry.Owner and entry.Owner.Parent then
		return base * ctx.Stats.get(entry.Owner, "DefenderDamage")
	end
	return base
end

local function nearestZombie(entry: Entry, range: number, needSight: boolean): any
	local position = entry.Root.Position
	local best, bestDistance = nil, math.huge
	for _, zombie in ctx.Zombies.queryRadius(position, range) do
		local distance = (zombie.Root.Position - position).Magnitude
		if distance < bestDistance then
			if needSight then
				-- Turrets look from their rotating head (the pivot), so low cover in front of
				-- the pad doesn't blind them; soldiers look from their Head.
				local head = entry.Model:FindFirstChild("Head") :: BasePart?
				local origin = if entry.Pivot then entry.Pivot elseif head then head.Position else position
				local hit = workspace:Raycast(origin, zombie.Root.Position - origin, sightParams)
				if hit then
					continue
				end
			end
			best, bestDistance = zombie, distance
		end
	end
	return best
end

local function rifleman(entry: Entry, t: number)
	local cfg = entry.Config
	local target = nearestZombie(entry, cfg.Range, true)
	if not target then
		face(entry, entry.Root.Position + entry.Pad.Facing)
		return
	end
	face(entry, target.Root.Position)
	if t < entry.NextAction then
		return
	end
	entry.NextAction = t + cfg.FireInterval
	GameState.playAnim(entry.Model, cfg.AttackAnim, 1)
	local hand = entry.Model:FindFirstChild("RightHand") :: BasePart?
	local muzzle = (if hand then hand.Position else entry.Root.Position) + entry.Root.CFrame.LookVector * 3
	GameState.fx("Tracer", { From = muzzle, To = target.Root.Position, Color = Color3.fromRGB(255, 220, 140) })
	ctx.Zombies.damage(target, ownerDamage(entry, cfg.Damage), attacker(entry), nil)
end

local function knight(entry: Entry, t: number)
	local cfg = entry.Config
	local target = nearestZombie(entry, cfg.Range + 2, false)
	if not target then
		face(entry, entry.Root.Position + entry.Pad.Facing)
		return
	end
	face(entry, target.Root.Position)
	if t < entry.NextAction then
		return
	end
	entry.NextAction = t + cfg.FireInterval
	GameState.playAnim(entry.Model, cfg.AttackAnim, 1)
	task.delay(cfg.AttackImpact, function()
		if entry.Dead then
			return
		end
		local origin = entry.Root.Position
		local forward = Util.flatUnit(entry.Root.CFrame.LookVector)
		local cosHalf = math.cos(math.rad(cfg.Arc / 2))
		for _, zombie in ctx.Zombies.queryRadius(origin, cfg.Range + 3) do
			local offset = Util.flat(zombie.Root.Position - origin)
			if offset.Magnitude - zombie.Radius <= cfg.Range and (offset.Magnitude < 2 or offset.Unit:Dot(forward) >= cosHalf) then
				ctx.Zombies.damage(zombie, ownerDamage(entry, cfg.Damage), attacker(entry), Util.flatUnit(offset) * 25)
			end
		end
	end)
end

local function medic(entry: Entry, t: number)
	local cfg = entry.Config
	if t < entry.NextAction then
		return
	end
	entry.NextAction = t + 1
	local position = entry.Root.Position
	for _, target in ctx.Players.activeTargets() do
		if (target.Root.Position - position).Magnitude <= cfg.HealRadius and target.Humanoid.Health < target.Humanoid.MaxHealth then
			ctx.Players.heal(target.Player, cfg.HealPerSecond)
			GameState.fx("Heal", { Position = target.Root.Position })
		end
	end
	for _, bot in ctx.Bots.activeTargets() do
		if (bot.Root.Position - position).Magnitude <= cfg.HealRadius and bot.Humanoid.Health < bot.Humanoid.MaxHealth then
			ctx.Bots.heal(bot, cfg.HealPerSecond)
			GameState.fx("Heal", { Position = bot.Root.Position })
		end
	end
	for _, other in list do
		if (other.Root.Position - position).Magnitude <= cfg.HealRadius and other.Humanoid.Health < other.Humanoid.MaxHealth then
			DefenderService.heal(other, cfg.HealPerSecond)
		end
	end
	if Util.flat(position - ctx.Core.position()).Magnitude <= cfg.HealRadius + 10 then
		ctx.Core.repair(cfg.CoreRepairPerSecond)
	end
end

local function barrier(entry: Entry, t: number)
	if entry.ExpiresAt and t >= entry.ExpiresAt then
		die(entry)
	end
end

local function turret(entry: Entry, t: number)
	local cfg = entry.Config
	local pivot = entry.Pivot :: Vector3
	local target = nearestZombie(entry, cfg.Range, true)
	local desired = entry.Yaw :: number
	if target then
		local offset = target.Root.Position - pivot
		desired = math.atan2(-offset.X, -offset.Z)
	end
	-- Turn the head towards the target at a limited rate.
	local current = entry.Yaw :: number
	local delta = (desired - current + math.pi) % (2 * math.pi) - math.pi
	local maxStep = math.rad(cfg.TurnRate) * TICK
	current += math.clamp(delta, -maxStep, maxStep)
	entry.Yaw = current
	local frame = CFrame.new(pivot) * CFrame.Angles(0, current, 0)
	for _, item in entry.TurretParts :: { { Part: BasePart, Offset: CFrame } } do
		item.Part.CFrame = frame * item.Offset
	end
	if not target or math.abs(delta) > math.rad(12) or t < entry.NextAction then
		return
	end
	entry.NextAction = t + cfg.FireInterval
	local muzzle = frame.Position + frame.LookVector * 2.6
	GameState.fx("Tracer", { From = muzzle, To = target.Root.Position, Color = Color3.fromRGB(120, 240, 255), Sound = "TurretShot" })
	ctx.Zombies.damage(target, ownerDamage(entry, cfg.Damage), attacker(entry), nil)
end

local BEHAVIOURS = { Rifleman = rifleman, Knight = knight, Medic = medic, Turret = turret, Barrier = barrier }

function DefenderService.init(context)
	ctx = context
	Remotes.get("HireDefender").OnServerEvent:Connect(function(player, padId, typeName)
		if typeof(padId) ~= "number" or typeof(typeName) ~= "string" then
			return
		end
		local ok, message = DefenderService.hire(player, padId, typeName)
		if not ok and message then
			GameState.notify(player, message, Color3.fromRGB(255, 160, 120), 2)
		elseif ok then
			GameState.notify(player, Defenders[typeName].DisplayName .. " hired!", Color3.fromRGB(140, 220, 255), 2)
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < TICK then
			return
		end
		accumulator = 0
		local t = now()
		local exclude: { Instance } = {}
		for _, name in { "Zombies", "Defenders", "Projectiles", "Bots" } do
			local folder = workspace:FindFirstChild(name)
			if folder then
				table.insert(exclude, folder)
			end
		end
		for _, player in game:GetService("Players"):GetPlayers() do
			if player.Character then
				table.insert(exclude, player.Character)
			end
		end
		sightParams.FilterDescendantsInstances = exclude
		for _, entry in table.clone(list) do
			local behaviour = BEHAVIOURS[entry.Type]
			if behaviour and not entry.Dead then
				local ok, err = pcall(behaviour, entry, t)
				if not ok then
					warn("[DefenderService] " .. tostring(err))
				end
			end
		end
	end)
end

return DefenderService
