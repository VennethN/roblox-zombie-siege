-- The beacons (docs/DESIGN.md "A run"): one at each of the map's six sites. The next one is armed when
-- an act can start; holding E at it feeds it scrip (yours first, then teammates near it, then bots).
-- Once powered it lights a circle; during an act, standing outside the light hurts ("the Dark").
--
-- GameState attributes: BeaconSite, BeaconName, BeaconPos, BeaconRadius, BeaconCost, BeaconLit.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Game)
local Remotes = require(Shared.Remotes)
local AssetLoader = require(script.Parent.AssetLoader)
local GameState = require(script.Parent.GameState)
local PlayerStats = require(script.Parent.PlayerStats)

local BeaconService = {}

type Beacon = {
	Site: any,
	Model: Model,
	Lamp: BasePart?,
	Circle: BasePart?,
	Lights: { Light },
	Lit: boolean,
	Prompt: ProximityPrompt?,
}

local ctx: any
local beacons: { [string]: Beacon } = {}
local active: Beacon? = nil -- the lit beacon whose circle matters
local armed: Beacon? = nil
local armedCost = 0
local onPowered: ((site: any) -> ())? = nil
local darkEnabled = false
local outside: { [Model]: number } = {}
local folder: Folder

local WARM = Color3.fromRGB(255, 226, 178)

local function glowParts(model: Model): { BasePart }
	local out = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and string.find(string.lower(part.Name), "glow", 1, true) then
			table.insert(out, part)
		end
	end
	return out
end

local function setGlow(b: Beacon, on: boolean, strength: number?)
	for _, part in glowParts(b.Model) do
		part.Material = if on then Enum.Material.Neon else Enum.Material.Glass
		part.Color = if on then WARM else Color3.fromRGB(70, 70, 66)
	end
	for _, light in b.Lights do
		light.Enabled = on
		if on and strength then
			if light:IsA("SpotLight") then
				light.Brightness = 3.2 * strength
			elseif light:IsA("PointLight") then
				light.Brightness = 1.4 * strength
			end
		end
	end
	if b.Circle then
		b.Circle.Transparency = if on then 0.93 else 1
	end
end

local function build(site: any): Beacon
	local model = AssetLoader.placeProp(if AssetLoader.has("Wardfire") then "Wardfire" else "Beacon", site.Beacon, folder, true)
	model.Name = "Beacon_" .. site.Id
	local lamp: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == "Lamp" or string.find(string.lower(part.Name), "glow", 1, true)) then
			lamp = part
		end
	end
	local lights: { Light } = {}
	local top = model:GetPivot().Position + Vector3.new(0, 10.5, 0)
	local anchor = Instance.new("Part")
	anchor.Name = "LightAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.lookAt(top, top - Vector3.new(0, 1, 0))
	anchor.Parent = model
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 120
	spot.Range = 60
	spot.Brightness = 3.2
	spot.Color = WARM
	spot.Shadows = true
	spot.Parent = anchor
	table.insert(lights, spot)
	local fill = Instance.new("PointLight")
	fill.Range = 28
	fill.Brightness = 1.4
	fill.Color = WARM
	fill.Parent = anchor
	table.insert(lights, fill)
	-- The edge of the light on the ground.
	local circle = Instance.new("Part")
	circle.Name = "LightCircle"
	circle.Shape = Enum.PartType.Cylinder
	circle.Anchored = true
	circle.CanCollide = false
	circle.CanQuery = false
	circle.CanTouch = false
	circle.CastShadow = false
	circle.Material = Enum.Material.Neon
	circle.Color = WARM
	circle.Size = Vector3.new(0.15, site.Radius * 2, site.Radius * 2)
	circle.CFrame = CFrame.new(site.Beacon.Position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	circle.Transparency = 1
	circle.Parent = model
	local b: Beacon = { Site = site, Model = model, Lamp = lamp, Circle = circle, Lights = lights, Lit = false, Prompt = nil }
	setGlow(b, false)
	return b
end

function BeaconService.setup(map: any)
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Beacons"
	folder.Parent = workspace
	beacons = {}
	active = nil
	armed = nil
	for _, site in map.Sites do
		beacons[site.Id] = build(site)
	end
end

local function publishArmed()
	if armed then
		local site = armed.Site
		GameState.set("BeaconSite", site.Id)
		GameState.set("BeaconName", site.Name)
		GameState.set("BeaconPos", site.Beacon.Position)
		GameState.set("BeaconRadius", site.Radius)
		GameState.set("BeaconCost", armedCost)
		GameState.set("BeaconLit", false)
	elseif active then
		local site = active.Site
		GameState.set("BeaconSite", site.Id)
		GameState.set("BeaconName", site.Name)
		GameState.set("BeaconPos", site.Beacon.Position)
		GameState.set("BeaconRadius", site.Radius)
		GameState.set("BeaconCost", 0)
		GameState.set("BeaconLit", true)
	else
		GameState.set("BeaconSite", nil)
		GameState.set("BeaconPos", nil)
		GameState.set("BeaconLit", false)
	end
end

local function tryPower(player: Player)
	local b = armed
	if not b then
		return
	end
	local center = b.Site.Beacon.Position
	local others = {}
	for _, member in ctx.Squad.targets() do
		local owner = PlayerStats.ownerOf(member)
		local root = member:FindFirstChild("HumanoidRootPart") :: BasePart?
		if owner and owner ~= player and root then
			local isBot = member:GetAttribute("Bot") == true
			if isBot or (root.Position - center).Magnitude <= 45 then
				table.insert(others, owner)
			end
		end
	end
	local ok, paid = ctx.Scrip.pool(player, others, armedCost)
	if not ok then
		Remotes.get("Notify"):FireClient(player, string.format("The wardfire needs %d embers (the squad near it is short)", armedCost), Color3.fromRGB(255, 120, 90), 2.5)
		Remotes.get("Fx"):FireClient(player, "Deny", {})
		return
	end
	for owner, amount in paid do
		if typeof(owner) == "Instance" and owner:IsA("Player") and owner ~= player and amount > 0 then
			Remotes.get("Notify"):FireClient(owner, string.format("%d of your embers went into the wardfire", amount), Color3.fromRGB(230, 210, 150), 2)
		end
	end
	BeaconService.light(b.Site.Id)
end

-- Arms the beacon of `siteId` for `cost` scrip; `powered` runs when someone pays.
function BeaconService.arm(siteId: string, cost: number, powered: (site: any) -> ())
	local b = beacons[siteId]
	if not b then
		return
	end
	if armed and armed.Prompt then
		armed.Prompt:Destroy()
	end
	armed = b
	armedCost = math.floor(cost)
	onPowered = powered
	local base = b.Model:FindFirstChild("LightAnchor") :: BasePart?
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PowerBeacon"
	prompt.ActionText = if armedCost > 0 then string.format("Kindle the wardfire (%d embers)", armedCost) else "Kindle the wardfire"
	prompt.ObjectText = b.Site.Name
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	local holder = Instance.new("Attachment")
	holder.Position = Vector3.new(0, 3, 0)
	holder.Parent = b.Model.PrimaryPart or (b.Model:FindFirstChildWhichIsA("BasePart") :: BasePart)
	prompt.Parent = holder
	prompt.Triggered:Connect(function(player)
		tryPower(player)
	end)
	b.Prompt = prompt
	if base then
		base:SetAttribute("Armed", true)
	end
	publishArmed()
end

function BeaconService.setCost(cost: number)
	armedCost = math.floor(cost)
	if armed and armed.Prompt then
		armed.Prompt.ActionText = if armedCost > 0 then string.format("Kindle the wardfire (%d embers)", armedCost) else "Kindle the wardfire"
	end
	GameState.set("BeaconCost", armedCost)
end

function BeaconService.light(siteId: string)
	local b = beacons[siteId]
	if not b then
		return
	end
	if active and active ~= b then
		active.Lit = false
		setGlow(active, false)
	end
	if b.Prompt then
		local holder = b.Prompt.Parent
		b.Prompt:Destroy()
		if holder then
			holder:Destroy()
		end
		b.Prompt = nil
	end
	b.Lit = true
	setGlow(b, true, 1)
	active = b
	if armed == b then
		armed = nil
	end
	publishArmed()
	ctx.Fx("BeaconOn", { Position = b.Site.Beacon.Position, Radius = b.Site.Radius })
	local callback = onPowered
	onPowered = nil
	if callback then
		task.spawn(callback, b.Site)
	end
end

-- Dims the lit beacon (an act ended).
function BeaconService.dim()
	if active then
		active.Lit = false
		setGlow(active, false)
		ctx.Fx("BeaconOff", { Position = active.Site.Beacon.Position })
		active = nil
	end
	darkEnabled = false
	table.clear(outside)
	publishArmed()
end

-- Act III's threat: the site's lamps die and the beacon burns low.
function BeaconService.powerFail(on: boolean)
	local siteId = active and active.Site.Id
	for _, part in CollectionService:GetTagged("SiteLamp") do
		if not siteId or part:GetAttribute("Site") == siteId then
			for _, light in part:GetDescendants() do
				if light:IsA("Light") then
					light.Enabled = not on
				end
			end
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon and on then
				part:SetAttribute("WasNeon", true)
				part.Material = Enum.Material.Glass
			elseif part:IsA("BasePart") and part:GetAttribute("WasNeon") and not on then
				part.Material = Enum.Material.Neon
			end
		end
	end
	if active then
		setGlow(active, true, if on then 0.35 else 1)
	end
	if on then
		ctx.Fx("PowerFail", {})
	end
end

-- Lamps of every site off for the whole run (Dark Hours).
function BeaconService.allLampsOff()
	for _, part in CollectionService:GetTagged("SiteLamp") do
		for _, light in part:GetDescendants() do
			if light:IsA("Light") then
				light.Enabled = false
			end
		end
	end
end

function BeaconService.setDark(enabled: boolean)
	darkEnabled = enabled
	table.clear(outside)
end

function BeaconService.activeSite(): any
	return active and active.Site
end

function BeaconService.armedSite(): any
	return armed and armed.Site
end

function BeaconService.isInside(position: Vector3): boolean
	if not active then
		return true
	end
	local center = active.Site.Beacon.Position
	local flat = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
	return flat.Magnitude <= active.Site.Radius and math.abs(position.Y - center.Y) < 40
end

function BeaconService.reset()
	for _, b in beacons do
		b.Lit = false
		setGlow(b, false)
		if b.Prompt then
			b.Prompt:Destroy()
			b.Prompt = nil
		end
	end
	active = nil
	armed = nil
	darkEnabled = false
	publishArmed()
end

local accumulator = 0
function BeaconService.init(context: any)
	ctx = context
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.25 then
			return
		end
		local step = accumulator
		accumulator = 0
		if not darkEnabled or not active then
			return
		end
		local cfg = Config.Dark
		for _, member in ctx.Squad.targets() do
			local root = member:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				continue
			end
			if BeaconService.isInside(root.Position) then
				if outside[member] then
					outside[member] = nil
					member:SetAttribute("InDark", nil)
				end
				continue
			end
			local since = (outside[member] or 0) + step
			outside[member] = since
			member:SetAttribute("InDark", true)
			if since > cfg.Grace then
				local dps = math.min(cfg.MaxDamage, cfg.StartDamage + cfg.RampPerSecond * (since - cfg.Grace))
				ctx.Health.damage(member, dps * step, { Kind = "Dark" })
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			outside[player.Character] = nil
		end
	end)
end

return BeaconService
