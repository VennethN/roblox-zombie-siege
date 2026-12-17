-- The Hollow ("the infected" in code): spawning, AI, special attacks and damage (docs/CODE_CONTRACT.md
-- "Infected API", docs/DESIGN.md "The Hollow", docs/FANTASY.md). Stats and looks live in
-- Shared/Config/Enemies; players only see each kind's DisplayName there.
--
-- Look. Every kind is an R15 rig from NpcFactory in its Enemies colours, restyled here for weathered
-- dark fantasy: its Materials (leather skin, cloth, the Troll's stone, the Wight's spectral skin, the
-- Pale Knight's steel), a face of sunken sockets with an ember in each (Face, EyeGlow) instead of a
-- zombie mouth, and its Blender gear set (Accessory: Inf_<Kind>, Boss_<Kind>) once uploaded. The newer
-- sets AssetLoader doesn't list are loaded by HollowAssets. The dragon is not a template: BossService
-- builds it (DragonBoss).
--
-- Spawning. Waves spawn at the current site's spawn points (map.RoamSpawns between acts), preferring
-- points no player can see and that are not too close, until the kill quota is met, keeping at most
-- AliveCap regular infected alive (refilled a few per second). setTrickle adds a light roaming
-- trickle from map.RoamSpawns while no wave runs.
--
-- Movement. Each infected thinks 3-10 times a second (staggered, a frame budget caps the work). It
-- hunts the nearest player or bot (downed ones count, at lower priority, and crowded targets cost a
-- little so the horde spreads over the squad). When it has line of sight and a clear walk (body sweep
-- plus ground probes) it steers straight at the target, ending on a slot round it; otherwise it follows
-- a PathfindingService path: from its spawn point it reuses the spawn → beacon path computed once when
-- the site is set, and other paths are queued, computed a few at a time and cached by start and goal
-- cell. A separation force keeps them from stacking. A stuck check every second escalates: jump, side
-- step and repath, then (unseen, or after long enough) a hop to the next waypoint or to a hidden spawn
-- point. Infected that fall out of the world or get lost far away are moved back the same way.
--
-- Attacks. A wind-up (animation timed so its impact frame lands on the check), then the hit lands if
-- the target is still in reach. ctx.Health.damage answering "Blocked" or "Parried" staggers them.
-- Specials (Howler, Spitter, Binder, Ripper, Brute, Leech, Stalker, Bloater) are below, each with
-- state attributes for the client effects (Shared/Config/Enemies documents the numbers):
--   Telegraph ("Slam" | "Lunge" | "Scream" | "Grab" | "Spit" | "Tether"), TelegraphEnds (server time),
--   TelegraphRadius, Tether (character name), TetherEnds, Linked, LinkedBy (the Leech's Id), Marked
--   (server time), Stunned (server time), Shrouded, Crouched, Dead, plus Infected, Kind, Act, Id and the
--   locomotion hints WalkAnim, IdleAnim, WalkAnimSpeed for the AnimationController.
-- Gas clouds and acid pools are invisible marker parts in workspace.InfectedZones (attributes Zone,
-- Radius, Height, Ends, Flavour); one-shot effects go through the InfectedFx remote.
--
-- Every infected (bosses and pustules too) is a direct child Model of workspace.Infected with a
-- Humanoid and a HumanoidRootPart; a dead one's Humanoid is at 0 health while its corpse fades.
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local NpcFactory = require(script.Parent.NpcFactory)

local function optionalRequire(instance: Instance?): any
	if not instance then
		return nil
	end
	local ok, result = pcall(require, instance)
	if ok then
		return result
	end
	warn("[InfectedService] could not load " .. instance:GetFullName() .. ": " .. tostring(result))
	return nil
end

local AnimLibrary = optionalRequire(Shared:FindFirstChild("AnimLibrary"))
local AssetLoader = optionalRequire(script.Parent:FindFirstChild("AssetLoader"))
local HollowAssets = optionalRequire(script.Parent:FindFirstChild("HollowAssets"))
optionalRequire(Shared:FindFirstChild("Remotes")) -- creates ReplicatedStorage.Remotes and its events

local InfectedService = {}

-- (model, kind, killer: Player?, assisters: { Player })
InfectedService.Killed = Instance.new("BindableEvent")
-- Tests: stop the AI thinking (spawning, zones and projectiles keep running).
InfectedService.Paused = false

export type WaveSpec = {
	Quota: number,
	AliveCap: number,
	Pool: { [string]: number },
	HealthScale: number,
	DamageScale: number,
	Act: number,
	Threats: { [string]: boolean },
}

type Entry = { [string]: any }

local COLLISION_GROUP = "Infected"
local CHARACTER_GROUP = "Characters"

local ASSIST_WINDOW = 10 -- seconds: damage this recent earns an assist
local SHROUDED_SHARE = 0.35 -- share of infected that are shrouded while the "Shrouded" threat is on
local TARGET_RADIUS = 1.1 -- a target's body, added to attack ranges
local HIT_GRACE = 1.2 -- the hit still lands this much further than the wind-up started
local VERTICAL_REACH = 4.5 -- studs up or down an infected (scale 1) can claw
local PARRY_STUN = 1.4
local BLOCK_STUN = 0.5
local DIRECT_MAX = 75 -- beyond this, always follow a path
local SPAWN_GAP = 0.28 -- seconds between wave spawns
local SPAWN_MIN_DISTANCE = 40 -- never spawn closer than this to a player or bot if anything else will do
local THINK_BUDGET = 16 -- AI updates per frame at most
local PATH_IN_FLIGHT = 3
local PATH_PER_SECOND = 14
local PATH_CACHE_TIME = 6
local PATH_CELL = 8

local rng = Random.new()
local ctx: any = nil
local initialized = false

local list: { Entry } = {}
local byModel: { [Model]: Entry } = {}
local nextId = 0

local folder: Folder
local zoneFolder: Folder
local templates = ServerStorage:FindFirstChild("InfectedTemplates") or Instance.new("Folder")
templates.Name = "InfectedTemplates"
templates.Parent = ServerStorage
local building: { [string]: boolean } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------------------------------------------
-- Small helpers

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	local m = f.Magnitude
	if m < 1e-4 then
		return Vector3.new(0, 0, -1)
	end
	return f / m
end

local function rotateY(v: Vector3, angle: number): Vector3
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

local function randomUnit(): Vector3
	local a = rng:NextNumber(0, math.pi * 2)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local function rootOf(model: Instance?): BasePart?
	if not model then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	if model:IsA("Model") and model.PrimaryPart then
		return model.PrimaryPart
	end
	return nil
end

local function torsoOf(model: Model): Vector3?
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.Position
	end
	local root = rootOf(model)
	return if root then root.Position + Vector3.new(0, 1, 0) else nil
end

local function headOf(entry: Entry): Vector3
	local head = entry.Model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	return entry.Root.Position + Vector3.new(0, 1.5 * entry.Scale, 0)
end

local function distanceToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return (p - a).Magnitude
	end
	local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function remoteNamed(name: string, unreliable: boolean): any
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local found = remotes:FindFirstChild(name)
	if not found then
		found = Instance.new(if unreliable then "UnreliableRemoteEvent" else "RemoteEvent")
		found.Name = name
		found.Parent = remotes
	end
	return found
end

local function fx(kind: string, data: { [string]: any })
	local remote = remoteNamed("InfectedFx", true)
	pcall(remote.FireAllClients, remote, kind, data)
end

local function fxTo(player: Player, kind: string, data: { [string]: any })
	local remote = remoteNamed("InfectedFx", true)
	pcall(remote.FireClient, remote, player, kind, data)
end

---------------------------------------------------------------------------------------------------
-- Animations and sounds

local animExists: { [string]: boolean } = {}

local function hasAnim(name: string): boolean
	local known = animExists[name]
	if known ~= nil then
		return known
	end
	local found = false
	if AnimLibrary then
		local okId, id = pcall(AnimLibrary.getAssetId, name)
		local okClip, clip = pcall(AnimLibrary.getClip, name)
		found = (okId and id ~= nil) or (okClip and clip ~= nil)
	end
	animExists[name] = found
	return found
end

local function resolveAnim(candidates: { string }?): string?
	if not candidates then
		return nil
	end
	for _, name in candidates do
		if hasAnim(name) then
			return name
		end
	end
	return nil
end

local function playAnimNamed(model: Model, name: string, speed: number?, looped: boolean?)
	local remote = remoteNamed("PlayAnim", false)
	pcall(remote.FireAllClients, remote, model, name, speed or 1, false, looped)
end

-- Plays the kind's clip for `role`; with a wind-up time the clip is sped up or slowed down so that its
-- impact frame lands at the end of the wind-up.
local function playRole(entry: Entry, role: string, windup: number?): string?
	local anims = entry.Cfg.Anims
	local name = resolveAnim(anims and anims[role])
	if not name then
		return nil
	end
	local speed = 1
	if windup and windup > 0 then
		local impact = Enemies.AnimImpact[name]
		if impact then
			speed = math.clamp(impact / windup, 0.15, 3)
		end
	end
	playAnimNamed(entry.Model, name, speed)
	return name
end

local function setAnimState(entry: Entry, role: string?)
	local name = if role then resolveAnim(entry.Cfg.Anims and entry.Cfg.Anims[role]) else nil
	entry.Model:SetAttribute("AnimState", name)
end

local function sfx(entry: Entry, role: string)
	local cue = entry.Cfg.Sounds and entry.Cfg.Sounds[role]
	if cue then
		fx("Sfx", { M = entry.Model, C = cue })
	end
end

local function setTelegraph(entry: Entry, name: string?, duration: number?, radius: number?)
	local model = entry.Model
	model:SetAttribute("Telegraph", name)
	model:SetAttribute("TelegraphEnds", if name and duration then now() + duration else nil)
	model:SetAttribute("TelegraphRadius", if name then radius else nil)
end

---------------------------------------------------------------------------------------------------
-- The squad (ctx.Squad) and the core's health API (ctx.Health)

local targetCache: { Model } = {}
local targetCacheAt = -1
local downedCache: { [Model]: boolean } = {}
local attackers: { [Model]: number } = {}

local function targets(): { Model }
	local t = os.clock()
	if t - targetCacheAt < 0.1 then
		return targetCache
	end
	targetCacheAt = t
	local result = {}
	local squad = ctx and ctx.Squad
	if squad and squad.targets then
		local ok, found = pcall(squad.targets)
		if ok and typeof(found) == "table" then
			for _, model in found do
				if typeof(model) == "Instance" and model:IsA("Model") and model.Parent and rootOf(model) then
					table.insert(result, model)
				end
			end
		end
	end
	targetCache = result
	table.clear(downedCache)
	return result
end

local function isDowned(model: Model): boolean
	local cached = downedCache[model]
	if cached ~= nil then
		return cached
	end
	local downed = false
	local squad = ctx and ctx.Squad
	local health = ctx and ctx.Health
	if squad and squad.isDowned then
		local ok, result = pcall(squad.isDowned, model)
		downed = ok and result == true
	elseif health and health.isDowned then
		local ok, result = pcall(health.isDowned, model)
		downed = ok and result == true
	end
	downedCache[model] = downed
	return downed
end

local function isTarget(model: Model?): boolean
	if not model or not model.Parent then
		return false
	end
	return table.find(targets(), model) ~= nil
end

local warnedHealth = false

-- ctx.Health.damage with the infected as the source; returns "Hit" | "Blocked" | "Parried" | "Ignored".
local function hurt(entry: Entry?, target: Model, amount: number, info: { [string]: any }): string
	local health = ctx and ctx.Health
	if not health or not health.damage then
		return "Ignored"
	end
	if entry and info.Source == nil then
		info.Source = entry.Model
	end
	local ok, result = pcall(health.damage, target, amount, info)
	if not ok then
		if not warnedHealth then
			warnedHealth = true
			warn("[InfectedService] ctx.Health.damage failed: " .. tostring(result))
		end
		return "Ignored"
	end
	return if typeof(result) == "string" then result else "Hit"
end

local function setRooted(target: Model, untilTime: number?)
	local health = ctx and ctx.Health
	if health and health.setRooted then
		pcall(health.setRooted, target, untilTime)
	end
end

local function addGas(target: Model, amount: number)
	local health = ctx and ctx.Health
	if health and health.addGas then
		pcall(health.addGas, target, amount)
	end
end

-- Eyes of real players (for spawning out of sight).
local function playerEyes(): { Vector3 }
	local eyes = {}
	for _, model in targets() do
		if Players:GetPlayerFromCharacter(model) then
			local head = model:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				table.insert(eyes, head.Position)
			else
				local root = rootOf(model)
				if root then
					table.insert(eyes, root.Position + Vector3.new(0, 1.6, 0))
				end
			end
		end
	end
	return eyes
end

---------------------------------------------------------------------------------------------------
-- The world: raycasts with the infected's collision group (characters and other infected are ignored)

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true
worldParams.IgnoreWater = false

local function refreshWorldParams()
	local exclude = {}
	if folder then
		table.insert(exclude, folder)
	end
	if zoneFolder then
		table.insert(exclude, zoneFolder)
	end
	local camera = workspace.CurrentCamera
	if camera then
		table.insert(exclude, camera)
	end
	worldParams.FilterDescendantsInstances = exclude
	if PhysicsService:IsCollisionGroupRegistered(COLLISION_GROUP) then
		worldParams.CollisionGroup = COLLISION_GROUP
	end
end

local function raycast(origin: Vector3, direction: Vector3): RaycastResult?
	return workspace:Raycast(origin, direction, worldParams)
end

-- Ground height below a point (searching from `above` studs over it), or nil.
local function groundAt(position: Vector3, above: number?, depth: number?): number?
	local up = above or 6
	local result = workspace:Raycast(position + Vector3.new(0, up, 0), Vector3.new(0, -(up + (depth or 30)), 0), worldParams)
	return if result then result.Position.Y else nil
end

-- True when nothing solid is between the two points (a hit on `targetModel` itself counts as clear).
local function lineOfSight(from: Vector3, to: Vector3, targetModel: Instance?): boolean
	local result = raycast(from, to - from)
	if not result then
		return true
	end
	return targetModel ~= nil and result.Instance:IsDescendantOf(targetModel)
end

-- True when the infected can walk straight to `to`: similar height, nothing in the way at knee height
-- and ground under the whole line.
local function clearWalk(entry: Entry, to: Vector3, targetModel: Model?): boolean
	local from = entry.Root.Position
	local distance = flatDist(from, to)
	if distance < 2.5 then
		return true
	end
	if distance > DIRECT_MAX then
		return false
	end
	local scale = entry.Scale
	local feetY = from.Y - entry.Standing
	local toFeetY = to.Y - 3
	if math.abs(toFeetY - feetY) > 5 * math.max(1, scale * 0.8) then
		return false
	end
	local knee = 1.9 * scale
	local radius = math.min(0.95 * scale, 2)
	local a = Vector3.new(from.X, feetY + knee, from.Z)
	local b = Vector3.new(to.X, toFeetY + knee, to.Z)
	local sweep = b - a
	local length = sweep.Magnitude
	if length > 1 then
		sweep = sweep.Unit * math.max(0.1, length - 1.5)
		local ok, hit = pcall(workspace.Spherecast, workspace, a, radius, sweep, worldParams)
		if ok and hit and not (targetModel and hit.Instance:IsDescendantOf(targetModel)) then
			return false
		end
	end
	local probes = math.min(9, math.floor(distance / 7))
	for i = 1, probes do
		local f = i / (probes + 1)
		local x = from.X + (to.X - from.X) * f
		local z = from.Z + (to.Z - from.Z) * f
		local lineY = feetY + (toFeetY - feetY) * f
		local result = workspace:Raycast(Vector3.new(x, lineY + 3, z), Vector3.new(0, -7.5, 0), worldParams)
		if not result or result.Material == Enum.Material.Water then
			return false
		end
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- Templates (R15 rigs from NpcFactory, plus the Blender accessories when they are uploaded)

local R15_PARTS = {
	"LowerTorso",
	"UpperTorso",
	"Head",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
}

local function zoneOf(partName: string): string
	if partName == "Head" then
		return "Head"
	elseif partName == "UpperTorso" or partName == "LowerTorso" or partName == "Torso" then
		return "Torso"
	end
	return "Limb"
end

local function baseName(name: string): string
	return (string.gsub(name, "[%._]%d+$", ""))
end

-- The R15 part a Blender accessory piece belongs to: "UpperTorso_Sac" → UpperTorso, "Glow_Head" → Head.
local function bodyPartFor(pieceName: string): string?
	local key = baseName(pieceName)
	local glowless = string.match(key, "^Glow_(.+)$") or key
	local best: string? = nil
	for _, name in R15_PARTS do
		if glowless == name or string.sub(glowless, 1, #name + 1) == name .. "_" then
			if not best or #name > #best then
				best = name
			end
		end
	end
	return best
end

-- Makes a mounted accessory piece part of the infected: hittable (with the Zone of the body part it
-- sits on), weightless, never colliding; Glow pieces glow in the kind's colour.
local function finishGearPiece(piece: BasePart, partName: string, cfg: any)
	piece.Anchored = false
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = true
	piece.Massless = true
	piece.CollisionGroup = COLLISION_GROUP
	piece:SetAttribute("Zone", zoneOf(partName))
	if string.find(baseName(piece.Name), "Glow") then
		piece.Material = Enum.Material.Neon
		piece.Color = cfg.Glow or cfg.Eyes or piece.Color
		piece.CastShadow = false
	end
end

-- Mounts the kind's Blender accessory set (Inf_*, Boss_*) when it is uploaded, fitted by the core's
-- AssetLoader.mountKit (each piece placed relative to its body part as in the blocky rest pose and
-- stretched to the part's size). Without mountKit it fits the pieces the same way itself.
local function mountGear(model: Model, cfg: any): boolean
	local name = cfg.Accessory
	if not (name and AssetLoader and AssetLoader.has) then
		return false
	end
	local okHas, has = pcall(AssetLoader.has, name)
	if not (okHas and has) then
		return false
	end
	if AssetLoader.removeKit then
		pcall(AssetLoader.removeKit, model)
	end
	local old = model:FindFirstChild("InfectedGear")
	if old then
		old:Destroy()
	end
	local mounted = 0
	if AssetLoader.mountKit then
		local ok, kit = pcall(AssetLoader.mountKit, model, name)
		if not ok or typeof(kit) ~= "Instance" then
			return false
		end
		for _, piece in kit:GetDescendants() do
			if piece:IsA("BasePart") then
				local weld = piece:FindFirstChildOfClass("WeldConstraint")
				local bodyPart = weld and (if weld.Part0 == piece then weld.Part1 else weld.Part0)
				finishGearPiece(piece, if bodyPart then bodyPart.Name else (bodyPartFor(piece.Name) or "UpperTorso"), cfg)
				mounted += 1
			end
		end
		return mounted > 0
	end
	local okClone, gear = pcall(AssetLoader.clone, name)
	if not okClone or typeof(gear) ~= "Instance" then
		return false
	end
	for _, piece in gear:GetDescendants() do
		if piece:IsA("BasePart") then
			local partName = bodyPartFor(piece.Name)
			local bodyPart = partName and model:FindFirstChild(partName)
			local rest = partName and NpcFactory.RestParts[partName]
			if partName and bodyPart and bodyPart:IsA("BasePart") and rest then
				local offset = CFrame.new(rest.Center):ToObjectSpace(piece.CFrame)
				local stretch = bodyPart.Size / rest.Size
				piece.Size = piece.Size * stretch
				piece.CFrame = bodyPart.CFrame * CFrame.new(offset.Position * stretch) * offset.Rotation
				finishGearPiece(piece, partName, cfg)
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = bodyPart
				weld.Part1 = piece
				weld.Parent = piece
				mounted += 1
			else
				piece:Destroy()
			end
		end
	end
	gear.Name = "InfectedGear"
	gear.Parent = model
	return mounted > 0
end

-- Body colours are stored as bytes, so compare them in 0-255 steps.
local function sameColor(a: Color3, b: Color3): boolean
	return math.abs(a.R - b.R) < 0.006 and math.abs(a.G - b.G) < 0.006 and math.abs(a.B - b.B) < 0.006
end

local MATERIALS: { [string]: Enum.Material } = {}
for _, item in Enum.Material:GetEnumItems() do
	MATERIALS[item.Name] = item
end

-- The kind's materials on the body parts of each colour (Skin, Shirt, Pants), never SmoothPlastic.
local function restyle(model: Model, cfg: any)
	local colors, materials = cfg.Colors, cfg.Materials
	if typeof(colors) ~= "table" or typeof(materials) ~= "table" then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			for key, color in colors do
				local material = MATERIALS[materials[key] or ""]
				if material and typeof(color) == "Color3" and sameColor(part.Color, color) then
					part.Material = material
					break
				end
			end
			if part.Material == Enum.Material.SmoothPlastic then
				part.Material = Enum.Material.Plastic
			end
		end
	end
end

-- The Hollow's face: dark sunken sockets, each with an ember of light (a soft halo round a small bright
-- core); "Wide" sockets for the gaunt ones, "Small" deep-set eyes under a heavy brow, "Slits" for a
-- visor. No mouth: the jaws, veils and helms of the gear do that.
local FACES = {
	Sockets = { Socket = Vector2.new(0.24, 0.17), Eye = Vector2.new(0.085, 0.07), Y = 0.42, X = 0.19 },
	Wide = { Socket = Vector2.new(0.28, 0.22), Eye = Vector2.new(0.1, 0.085), Y = 0.43, X = 0.2 },
	Small = { Socket = Vector2.new(0.19, 0.12), Eye = Vector2.new(0.07, 0.055), Y = 0.46, X = 0.17 },
	Slits = { Socket = Vector2.new(0.26, 0.07), Eye = Vector2.new(0.22, 0.035), Y = 0.42, X = 0.18 },
}

local function hollowFace(head: BasePart, cfg: any)
	for _, child in head:GetChildren() do
		if child:IsA("Decal") or (child:IsA("SurfaceGui") and (child.Name == "ZombieFace" or child.Name == "HollowFace")) then
			child:Destroy()
		end
	end
	local style = FACES[cfg.Face or "Sockets"] or FACES.Sockets
	local eye = if typeof(cfg.Eyes) == "Color3" then cfg.Eyes else Color3.fromRGB(220, 180, 110)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "HollowFace"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = cfg.EyeGlow or 2
	gui.CanvasSize = Vector2.new(100, 100)
	gui.Parent = head
	local function oval(x: number, y: number, size: Vector2, color: Color3, transparency: number, z: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(size.X, size.Y)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency
		f.BorderSizePixel = 0
		f.ZIndex = z
		f.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
	end
	local socket = Color3.fromRGB(14, 11, 10)
	for _, side in { -1, 1 } do
		local x = 0.5 + side * style.X
		oval(x, style.Y, style.Socket, socket, 0.12, 1)
		oval(x, style.Y, style.Eye * 2.2, eye, 0.72, 2) -- the halo
		oval(x, style.Y, style.Eye, eye, 0, 3)
	end
end

local function prepareTemplate(model: Model, kind: string, cfg: any)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.NameDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 40
	humanoid.AutoRotate = true
	for _, state in
		{
			Enum.HumanoidStateType.Climbing,
			Enum.HumanoidStateType.FallingDown,
			Enum.HumanoidStateType.Ragdoll,
			Enum.HumanoidStateType.Seated,
			Enum.HumanoidStateType.Flying,
			Enum.HumanoidStateType.PlatformStanding,
		}
	do
		humanoid:SetStateEnabled(state, false)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanTouch = false
			if part.Name == "HumanoidRootPart" then
				-- Shots hit the body, not the invisible box round it.
				part.CanQuery = false
			else
				part.CanQuery = true
				part:SetAttribute("Zone", zoneOf(part.Name))
			end
		end
	end
	restyle(model, cfg)
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		hollowFace(head, cfg)
	end
	model:SetAttribute("Infected", true)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Gear", mountGear(model, cfg))
end

-- Kinds InfectedService builds from an R15 template (every kind but the dragon, which BossService builds).
local function usesTemplate(kind: string): boolean
	local cfg = Enemies[kind]
	return typeof(cfg) == "table" and not cfg.Dragon
end

local function buildTemplate(kind: string)
	local cfg = Enemies[kind]
	if building[kind] or templates:FindFirstChild(kind) or typeof(cfg) ~= "table" or cfg.Dragon then
		return
	end
	building[kind] = true
	local ok, model = pcall(NpcFactory.create, kind, cfg.Colors, { CollisionGroup = COLLISION_GROUP, ZombieEyes = cfg.Eyes, Scale = cfg.Scale })
	if ok and model then
		prepareTemplate(model, kind, cfg)
		model.Name = kind
		model.Parent = templates
	else
		warn("[InfectedService] could not build the " .. kind .. " rig: " .. tostring(model))
	end
	building[kind] = false
end

function InfectedService.buildTemplates()
	for _, kind in Enemies.Order do
		task.spawn(buildTemplate, kind)
	end
	for _, kind in Enemies.BossOrder do
		if usesTemplate(kind) then
			task.spawn(buildTemplate, kind)
		end
	end
end

-- Waits until every template is built (or the timeout passes); returns whether they all are.
function InfectedService.waitForTemplates(timeout: number?): boolean
	local deadline = os.clock() + (timeout or 20)
	while os.clock() < deadline do
		local ready = true
		for _, kind in Enemies.Order do
			if not templates:FindFirstChild(kind) then
				ready = false
			end
		end
		for _, kind in Enemies.BossOrder do
			if usesTemplate(kind) and not templates:FindFirstChild(kind) then
				ready = false
			end
		end
		if ready then
			return true
		end
		task.wait(0.1)
	end
	return false
end

local function templateFor(kind: string, waitFor: number?): Model?
	local template = templates:FindFirstChild(kind)
	if not template then
		task.spawn(buildTemplate, kind)
		local deadline = os.clock() + (waitFor or 0)
		while not template and os.clock() < deadline do
			task.wait(0.05)
			template = templates:FindFirstChild(kind)
		end
	end
	if template and template:IsA("Model") then
		-- The accessory may have finished loading after the template was built.
		local cfg = Enemies[kind]
		if not template:GetAttribute("Gear") and cfg and cfg.Accessory and AssetLoader and AssetLoader.has then
			local ok, has = pcall(AssetLoader.has, cfg.Accessory)
			if ok and has then
				template:SetAttribute("Gear", mountGear(template, cfg))
			end
		end
		return template
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Registry

local wave = {
	Active = false,
	Quota = 0,
	Killed = 0,
	AliveCap = 0,
	Pool = {} :: { [string]: number },
	HealthScale = 1,
	DamageScale = 1,
	Act = 1,
	Threats = {} :: { [string]: boolean },
}
local site: any = nil
local sitePaths: { [number]: any } = {}
local siteToken = 0
local trickleRate = 0
local trickleClock = 0
local nextSpawnAt = 0
local stalker: Entry? = nil

local function regularAlive(): number
	local count = 0
	for _, entry in list do
		if entry.Regular and not entry.Dead then
			count += 1
		end
	end
	return count
end

local function aliveOfKind(kind: string): number
	local count = 0
	for _, entry in list do
		if entry.Kind == kind and not entry.Dead then
			count += 1
		end
	end
	return count
end

local function unregister(entry: Entry)
	local index = table.find(list, entry)
	if index then
		table.remove(list, index)
	end
	byModel[entry.Model] = nil
	if stalker == entry then
		stalker = nil
	end
end

local function standingHeight(model: Model): number
	local ok, height = pcall(NpcFactory.standingHeight, model)
	return if ok and typeof(height) == "number" then height else 3
end

local function setNetworkOwner(root: BasePart)
	pcall(function()
		if not root.Anchored then
			root:SetNetworkOwner(nil)
		end
	end)
end

-- Adds a model (already parented under workspace.Infected) to the registry.
local function register(model: Model, kind: string, cfg: any, opts: { [string]: any }): Entry
	nextId += 1
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = rootOf(model) :: BasePart
	local health = math.max(1, opts.Health or 100)
	local t = now()
	local entry: Entry = {
		Id = nextId,
		Kind = kind,
		Cfg = cfg,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Health = health,
		MaxHealth = health,
		Dead = false,
		Brain = opts.Brain or kind,
		NoAI = opts.NoAI == true,
		Regular = opts.Regular ~= false,
		Act = opts.Act or wave.Act,
		DamageScale = opts.DamageScale or wave.DamageScale,
		ThreatBleed = opts.ThreatBleed == true,
		Scale = opts.Scale or model:GetScale(),
		Standing = if humanoid then standingHeight(model) else 0,
		Speed = opts.Speed or 10,
		SlowMultiplier = 1,
		SlowUntil = 0,
		Token = 0,
		Action = nil,
		BusyUntil = 0,
		StunnedUntil = 0,
		MarkedUntil = 0,
		Target = nil,
		NextRetarget = 0,
		NextThink = t + rng:NextNumber(0, 0.2),
		NextAttack = 0,
		NextSpecial = t + rng:NextNumber(1, 3),
		Direct = false,
		NextDirectCheck = 0,
		Path = nil,
		PathIndex = 1,
		PathGoal = nil,
		PathPending = false,
		NextRepath = 0,
		PathToBeacon = false,
		PathFailedUntil = 0,
		SlotBias = rng:NextNumber(-0.7, 0.7),
		StuckFrom = root.Position,
		StuckLevel = 0,
		NextStuckCheck = t + 1.5,
		WantsMove = false,
		DetourUntil = 0,
		Detour = nil,
		Damagers = {},
		WindupDamage = 0,
		NextLink = 0,
		StaggerPool = 0,
		NextStaggerAllowed = 0,
		NextLOS = 0,
		LastLOS = false,
		LOSTarget = nil,
		NextAlert = 0,
		SpawnedAt = t,
		FarSince = nil,
		OnDamage = opts.OnDamage,
		OnDeath = opts.OnDeath,
		OnRemoved = opts.OnRemoved,
		OnCorpse = opts.OnCorpse, -- replaces the usual topple-and-fade (the dragon falls and lies)
	}
	if humanoid then
		humanoid.MaxHealth = health
		humanoid.Health = health
	end
	model:SetAttribute("Infected", true)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Act", entry.Act)
	model:SetAttribute("Id", entry.Id)
	byModel[model] = entry
	table.insert(list, entry)
	return entry
end

local function ensureFolders()
	if not folder or not folder.Parent then
		local existing = workspace:FindFirstChild("Infected")
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			folder = Instance.new("Folder")
			folder.Name = "Infected"
			folder.Parent = workspace
		end
	end
	if not zoneFolder or not zoneFolder.Parent then
		local existing = workspace:FindFirstChild("InfectedZones")
		if existing and existing:IsA("Folder") then
			zoneFolder = existing
		else
			zoneFolder = Instance.new("Folder")
			zoneFolder.Name = "InfectedZones"
			zoneFolder.Parent = workspace
		end
	end
	refreshWorldParams()
end

local function ensureCollisionGroups()
	pcall(function()
		for _, group in { COLLISION_GROUP, CHARACTER_GROUP } do
			if not PhysicsService:IsCollisionGroupRegistered(group) then
				PhysicsService:RegisterCollisionGroup(group)
			end
		end
		-- The infected pass through each other (separation steering spreads them) and through people;
		-- the map, barricades and deployables stop them.
		PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, COLLISION_GROUP, false)
		PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, CHARACTER_GROUP, false)
		for _, other in { "Zombies", "Defenders", "Bots" } do
			if PhysicsService:IsCollisionGroupRegistered(other) then
				PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, other, false)
			end
		end
	end)
end

local function firstDelayOf(cfg: any): { number }?
	for _, key in { "Scream", "Tether", "Lunge", "Slam" } do
		local special = cfg[key]
		if special and special.FirstDelay then
			return special.FirstDelay
		end
	end
	return nil
end

-- Clones a kind's rig, places it with its feet on the ground at `position` and registers it.
local function spawnEntry(kind: string, position: Vector3, opts: { [string]: any }?): Entry?
	local o = opts or {}
	local cfg = Enemies[kind]
	if typeof(cfg) ~= "table" then
		return nil
	end
	ensureFolders()
	local template = templateFor(kind, o.WaitForTemplate or 6)
	if not template then
		return nil
	end
	local model = template:Clone()
	local jitter = cfg.ScaleJitter or 0
	if jitter > 0 then
		pcall(function()
			model:ScaleTo(model:GetScale() * (1 + rng:NextNumber(-jitter, jitter)))
		end)
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local standing = standingHeight(model)
	local ground = groundAt(position, 5, 25) or position.Y
	local feet = Vector3.new(position.X, ground, position.Z)
	local facing = o.Face
	if not facing then
		local beacon = site and site.Beacon
		facing = if typeof(beacon) == "CFrame" then beacon.Position else feet + Vector3.new(0, 0, -1)
	end
	local look = flatUnit((facing :: Vector3) - feet)
	local base = feet + Vector3.new(0, standing + 0.1, 0)
	model:PivotTo(CFrame.lookAt(base, base + look))
	local speedRange = cfg.WalkSpeed or { 10, 10 }
	local speed = rng:NextNumber(speedRange[1], speedRange[2])
	humanoid.WalkSpeed = speed
	model:SetAttribute("WalkAnim", resolveAnim(cfg.Anims and cfg.Anims.Walk))
	model:SetAttribute("IdleAnim", resolveAnim(cfg.Anims and cfg.Anims.Idle))
	model:SetAttribute("WalkAnimSpeed", cfg.WalkAnimSpeed or 7 * model:GetScale())
	model.Name = kind
	local act = o.Act or wave.Act
	local health = o.Health
	if not health then
		health = Enemies.healthFor(kind, act) * (o.HealthScale or wave.HealthScale)
	end
	model.Parent = folder
	local root = rootOf(model) :: BasePart
	setNetworkOwner(root)
	local entry = register(model, kind, cfg, {
		Health = health,
		Act = act,
		DamageScale = o.DamageScale or wave.DamageScale,
		Regular = o.Regular,
		Brain = o.Brain,
		NoAI = o.NoAI,
		ThreatBleed = o.ThreatBleed,
		Speed = speed,
		OnDamage = o.OnDamage,
		OnDeath = o.OnDeath,
		OnRemoved = o.OnRemoved,
	})
	if o.Shrouded then
		model:SetAttribute("Shrouded", true)
	end
	local firstDelay = firstDelayOf(cfg)
	if firstDelay then
		entry.NextSpecial = now() + rng:NextNumber(firstDelay[1], firstDelay[2])
	end
	return entry
end

---------------------------------------------------------------------------------------------------
-- Movement

local function stopMoving(entry: Entry)
	local humanoid = entry.Humanoid
	if humanoid and entry.Root then
		humanoid:MoveTo(entry.Root.Position)
	end
	entry.WantsMove = false
end

local function face(entry: Entry, position: Vector3)
	local root = entry.Root
	local p = root.Position
	local flatTarget = Vector3.new(position.X, p.Y, position.Z)
	if (flatTarget - p).Magnitude > 0.3 then
		root.CFrame = CFrame.lookAt(p, flatTarget)
	end
end

-- Walk speed after slows (InfectedService.slow); the Ripper's dash sets its own.
local function updateSpeed(entry: Entry, t: number)
	local humanoid = entry.Humanoid
	if not humanoid or entry.Action == "Lunge" then
		return
	end
	local speed = entry.Speed
	if t < entry.SlowUntil then
		speed *= entry.SlowMultiplier
	end
	if math.abs(humanoid.WalkSpeed - speed) > 0.01 then
		humanoid.WalkSpeed = speed
	end
end

local function separation(entry: Entry, position: Vector3): Vector3
	local push = Vector3.zero
	local myRadius = 1.45 * entry.Scale
	for _, other in list do
		if other ~= entry and not other.Dead and not other.NoAI then
			local o = other.Root.Position
			local dx, dz = position.X - o.X, position.Z - o.Z
			local r = myRadius + 1.45 * other.Scale
			local d2 = dx * dx + dz * dz
			if d2 < r * r and math.abs(position.Y - o.Y) < 6 then
				local d = math.sqrt(d2)
				if d < 0.05 then
					push += randomUnit()
				else
					push += Vector3.new(dx / d, 0, dz / d) * (1 - d / r)
				end
			end
		end
	end
	return push
end

-- Path waypoints: { Position: Vector3, Jump: boolean }.
local pathQueue: { { Entry: Entry, Goal: Vector3, Key: string, Agent: string } } = {}
local pathCache: { [string]: { Waypoints: { any }?, Expires: number } } = {}
local pathsInFlight = 0
local pathTokens = PATH_PER_SECOND
local pathStats = { Requested = 0, Computed = 0, Failed = 0, CacheHits = 0 }

local function agentFor(entry: Entry): string
	return if entry.Scale >= 1.35 then "Large" else "Normal"
end

local AGENTS = {
	Normal = { AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4, Costs = { Water = 8 } },
	Large = { AgentRadius = 2.2, AgentHeight = 7.6, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 5, Costs = { Water = 8 } },
}

local function createPath(agent: string): Path?
	local params: { [string]: any } = table.clone(AGENTS[agent] or AGENTS.Normal)
	params.PathSettings = { SupportPartialPath = true }
	local ok, path = pcall(PathfindingService.CreatePath, PathfindingService, params)
	if ok and path then
		return path
	end
	params.PathSettings = nil
	local ok2, path2 = pcall(PathfindingService.CreatePath, PathfindingService, params)
	return if ok2 then path2 else nil
end

-- Computes a path now (yields). Returns waypoints (nil if none) and the status name.
local function computePath(agent: string, from: Vector3, to: Vector3): ({ any }?, string)
	local path = createPath(agent)
	if not path then
		return nil, "NoPathObject"
	end
	local ok, err = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not ok then
		path:Destroy()
		return nil, "Error: " .. tostring(err)
	end
	local status = path.Status
	if status == Enum.PathStatus.Success or status == Enum.PathStatus.ClosestNoPath or status == Enum.PathStatus.ClosestOutOfRange then
		local waypoints = {}
		for _, waypoint in path:GetWaypoints() do
			table.insert(waypoints, { Position = waypoint.Position, Jump = waypoint.Action == Enum.PathWaypointAction.Jump })
		end
		path:Destroy()
		if #waypoints == 0 then
			return nil, status.Name
		end
		return waypoints, status.Name
	end
	path:Destroy()
	return nil, status.Name
end

local function cellKey(p: Vector3): string
	return string.format("%d,%d,%d", math.floor(p.X / PATH_CELL), math.floor(p.Y / (PATH_CELL * 1.5)), math.floor(p.Z / PATH_CELL))
end

local function applyPath(entry: Entry, waypoints: { any }?, goal: Vector3, toBeacon: boolean)
	entry.Path = waypoints
	entry.PathIndex = 1
	entry.PathGoal = goal
	entry.PathToBeacon = toBeacon
	if waypoints then
		-- Start from the nearest of the first waypoints (cached paths start a few studs away).
		local position = entry.Root.Position
		local bestIndex, bestDistance = 1, math.huge
		for i = 1, math.min(#waypoints, 8) do
			local d = flatDist(position, waypoints[i].Position)
			if d < bestDistance then
				bestIndex, bestDistance = i, d
			end
		end
		entry.PathIndex = bestIndex
	end
end

local function requestPath(entry: Entry, goal: Vector3, t: number)
	if entry.PathPending or t < entry.PathFailedUntil then
		return
	end
	entry.NextRepath = t + rng:NextNumber(1.6, 2.6)
	local agent = agentFor(entry)
	local key = agent .. ":" .. cellKey(entry.Root.Position) .. ">" .. cellKey(goal)
	pathStats.Requested += 1
	local cached = pathCache[key]
	if cached and cached.Expires > t then
		pathStats.CacheHits += 1
		if cached.Waypoints then
			applyPath(entry, cached.Waypoints, goal, false)
		else
			entry.PathFailedUntil = t + 1.5
		end
		return
	end
	entry.PathPending = true
	table.insert(pathQueue, { Entry = entry, Goal = goal, Key = key, Agent = agent })
end

local function stepPathQueue(dt: number, t: number)
	pathTokens = math.min(PATH_PER_SECOND, pathTokens + dt * PATH_PER_SECOND)
	while #pathQueue > 0 and pathsInFlight < PATH_IN_FLIGHT and pathTokens >= 1 do
		local job = table.remove(pathQueue, 1) :: any
		local entry = job.Entry
		if entry.Dead or not entry.Root.Parent then
			entry.PathPending = false
			continue
		end
		pathTokens -= 1
		pathsInFlight += 1
		task.spawn(function()
			local waypoints, status = computePath(job.Agent, entry.Root.Position, job.Goal)
			pathsInFlight -= 1
			entry.PathPending = false
			local stamp = now()
			pathCache[job.Key] = { Waypoints = waypoints, Expires = stamp + PATH_CACHE_TIME }
			if waypoints then
				pathStats.Computed += 1
				if not entry.Dead then
					applyPath(entry, waypoints, job.Goal, false)
				end
			else
				pathStats.Failed += 1
				entry.PathFailedUntil = stamp + 1.5
				entry.LastPathStatus = status
			end
		end)
	end
	-- Drop stale cache entries now and then.
	if rng:NextInteger(1, 120) == 1 then
		for key, cached in pathCache do
			if cached.Expires < t then
				pathCache[key] = nil
			end
		end
	end
end

-- The waypoint to walk towards next, advancing past reached ones.
local function currentWaypoint(entry: Entry, position: Vector3): Vector3?
	local path = entry.Path
	if not path then
		return nil
	end
	local i = entry.PathIndex
	-- Fast ones look further ahead so they don't stop short of a waypoint between two thinks.
	local speed = if entry.Humanoid then entry.Humanoid.WalkSpeed else 10
	local reach = math.max(2.6 * math.max(1, entry.Scale * 0.8), speed * 0.3)
	while i <= #path do
		local wp = path[i].Position
		local d = flatDist(position, wp)
		if d < reach and math.abs(wp.Y - (position.Y - entry.Standing)) < 4 then
			i += 1
		elseif i < #path and flatDist(position, path[i + 1].Position) < flatDist(wp, path[i + 1].Position) then
			i += 1 -- already past it
		else
			break
		end
	end
	entry.PathIndex = i
	if i > #path then
		entry.Path = nil
		return nil
	end
	local waypoint = path[i]
	if waypoint.Jump and flatDist(position, waypoint.Position) < 6 and entry.Humanoid then
		entry.Humanoid.Jump = true
	end
	return waypoint.Position
end

-- Walks towards `aim`, mixing in separation. With `finalDistance` (how far it still wants to go) it
-- stops on arrival instead of walking past.
local function steer(entry: Entry, aim: Vector3, t: number, sepWeight: number, finalDistance: number?)
	local root = entry.Root
	local position = root.Position
	local toAim = Vector3.new(aim.X - position.X, 0, aim.Z - position.Z)
	local distance = toAim.Magnitude
	if finalDistance and finalDistance <= 0.4 then
		stopMoving(entry)
		return
	end
	local direction = if distance > 0.05 then toAim / distance else Vector3.zero
	if t < entry.DetourUntil and entry.Detour then
		local mixed = direction * 0.4 + entry.Detour
		direction = if mixed.Magnitude > 0.01 then mixed.Unit else entry.Detour
	end
	local push = separation(entry, position)
	local final = direction + push * sepWeight
	if final.Magnitude < 0.05 then
		stopMoving(entry)
		return
	end
	final = final.Unit
	local step = math.clamp(if finalDistance then math.min(finalDistance, distance) else distance, 1.5, 9)
	entry.Humanoid:MoveTo(position + final * step)
	entry.WantsMove = true
end

local function beaconPosition(): Vector3?
	local beacon = site and site.Beacon
	if typeof(beacon) == "CFrame" then
		return beacon.Position
	elseif typeof(beacon) == "Vector3" then
		return beacon
	end
	return nil
end

-- Moves towards the target: straight when the walk is clear, along a path otherwise. `standoff` is how
-- far from the target to stop.
local function chase(entry: Entry, t: number, target: Model, targetRoot: BasePart, standoff: number)
	local position = entry.Root.Position
	local targetPosition = targetRoot.Position
	local distance = flatDist(position, targetPosition)
	if t >= entry.NextDirectCheck then
		entry.NextDirectCheck = t + rng:NextNumber(0.3, 0.5)
		entry.Direct = clearWalk(entry, targetPosition, target)
	end
	if entry.Direct then
		-- A slot on the ring round the target, on the side it comes from (a little off to its own side).
		local away = flatUnit(position - targetPosition)
		if distance < 16 then
			away = rotateY(away, entry.SlotBias * math.clamp((16 - distance) / 10, 0, 1))
		end
		local goal = targetPosition + away * standoff
		steer(entry, goal, t, 1.1, flatDist(position, goal))
		return
	end
	-- Path mode.
	local goalStale = entry.PathGoal == nil or (not entry.PathToBeacon and flatDist(entry.PathGoal, targetPosition) > 10)
	if entry.PathToBeacon then
		-- The shared spawn → beacon path is fine while the target is round the beacon.
		local beacon = beaconPosition()
		local radius = (site and site.Radius) or 30
		if not beacon or flatDist(beacon, targetPosition) > radius + 12 then
			goalStale = true
		end
	end
	if (entry.Path == nil or goalStale) and t >= entry.NextRepath then
		requestPath(entry, targetPosition, t)
	end
	local waypoint = currentWaypoint(entry, position)
	if waypoint then
		steer(entry, waypoint, t, 0.45, nil)
	else
		-- No path (yet): head straight for it and let the stuck check sort out walls.
		steer(entry, targetPosition, t, 0.8, math.max(0, distance - standoff))
	end
end

-- In the scrum round a target: steps sideways round it, away from its neighbours, instead of
-- standing inside them. Returns whether it moved.
local function spaceOut(entry: Entry, targetPosition: Vector3): boolean
	local position = entry.Root.Position
	local push = separation(entry, position)
	if push.Magnitude < 0.3 then
		return false
	end
	local radial = flatUnit(position - targetPosition)
	local sideways = push - radial * push:Dot(radial)
	local direction = sideways + radial * 0.2
	if direction.Magnitude < 0.05 then
		direction = Vector3.new(-radial.Z, 0, radial.X)
	end
	entry.Humanoid:MoveTo(position + direction.Unit * 1.8)
	entry.WantsMove = false -- a shuffle, not a journey: the stuck check leaves it alone
	return true
end

-- Backs away from a point (a Spitter keeping its distance, a Leech hanging back).
local function retreat(entry: Entry, from: Vector3, t: number)
	local position = entry.Root.Position
	local away = flatUnit(position - from)
	local goal = position + away * 6
	if not groundAt(goal, 4, 8) then
		away = rotateY(away, if rng:NextNumber() < 0.5 then 1.2 else -1.2)
		goal = position + away * 6
	end
	steer(entry, goal, t, 0.8, 6)
end

---------------------------------------------------------------------------------------------------
-- Recovery (stuck, fallen, lost)

local function hiddenFromPlayers(position: Vector3, eyes: { Vector3 }?): boolean
	local seers = eyes or playerEyes()
	local point = position + Vector3.new(0, 2.5, 0)
	for _, eye in seers do
		local offset = point - eye
		if offset.Magnitude < 320 and not raycast(eye, offset) then
			return false
		end
	end
	return true
end

local visibility: { [Vector3]: { At: number, Hidden: boolean } } = {}

local function hiddenCached(point: Vector3, t: number, eyes: { Vector3 }): boolean
	local cached = visibility[point]
	if cached and t - cached.At < 1 then
		return cached.Hidden
	end
	local hidden = hiddenFromPlayers(point, eyes)
	visibility[point] = { At = t, Hidden = hidden }
	return hidden
end

local recentSpawns: { [Vector3]: number } = {}

-- Picks a spawn point: hidden from players, not too close, in the preferred distance band, not used
-- a moment ago (and near `near` when given). Returns the point and its index.
local function chooseSpawn(points: { Vector3 }, t: number, preferMin: number, preferMax: number, near: Vector3?): (Vector3?, number?)
	if #points == 0 then
		return nil, nil
	end
	local eyes = playerEyes()
	local others = {}
	for _, model in targets() do
		local root = rootOf(model)
		if root then
			table.insert(others, root.Position)
		end
	end
	local best, bestIndex, bestScore = nil, nil, -math.huge
	for index, point in points do
		local nearest = math.huge
		for _, p in others do
			nearest = math.min(nearest, (p - point).Magnitude)
		end
		local score = rng:NextNumber(0, 30)
		if nearest < SPAWN_MIN_DISTANCE then
			score -= 300
		elseif nearest >= preferMin and nearest <= preferMax then
			score += 40
		end
		if hiddenCached(point, t, eyes) then
			score += 100
		end
		if recentSpawns[point] and t - recentSpawns[point] < 1.5 then
			score -= 25
		end
		if near then
			score -= (point - near).Magnitude * 0.6
		end
		if score > bestScore then
			best, bestIndex, bestScore = point, index, score
		end
	end
	if best then
		recentSpawns[best] = t
	end
	return best, bestIndex
end

local function roamSpawns(): { Vector3 }
	local map = ctx and ctx.Map
	local points = map and map.RoamSpawns
	return if typeof(points) == "table" then points else {}
end

local function siteSpawns(): { Vector3 }
	local points = site and site.Spawns
	return if typeof(points) == "table" then points else {}
end

-- Somewhere for an infected to (re)appear: the site's spawns, else roam spawns, else a ring round the
-- beacon or the squad.
local function fallbackPoints(): { Vector3 }
	local points = siteSpawns()
	if #points > 0 then
		return points
	end
	points = roamSpawns()
	if #points > 0 then
		return points
	end
	local center = beaconPosition()
	if not center then
		local sum, count = Vector3.zero, 0
		for _, model in targets() do
			local root = rootOf(model)
			if root then
				sum += root.Position
				count += 1
			end
		end
		center = if count > 0 then sum / count else Vector3.zero
	end
	local ring = {}
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local p = (center :: Vector3) + Vector3.new(math.cos(a), 0, math.sin(a)) * 80
		local y = groundAt(p, 40, 80)
		if y then
			table.insert(ring, Vector3.new(p.X, y, p.Z))
		end
	end
	return ring
end

local function placeAt(entry: Entry, point: Vector3)
	local y = groundAt(point, 5, 25) or point.Y
	local root = entry.Root
	local look = root.CFrame.LookVector
	local base = Vector3.new(point.X, y + entry.Standing + 0.1, point.Z)
	entry.Model:PivotTo(CFrame.lookAt(base, base + flatUnit(look)))
	root.AssemblyLinearVelocity = Vector3.zero
	entry.Path = nil
	entry.PathPending = false
	entry.Direct = false
	entry.NextDirectCheck = 0
	entry.StuckFrom = root.Position
	entry.StuckLevel = 0
end

-- Moves a lost or stuck infected to a hidden spawn point.
local function relocate(entry: Entry, t: number)
	local point = chooseSpawn(fallbackPoints(), t, 50, 120)
	if point then
		placeAt(entry, point)
		entry.Relocations = (entry.Relocations or 0) + 1
	end
end

local function barricadeAhead(entry: Entry): Model?
	local root = entry.Root
	local look = flatUnit(root.CFrame.LookVector)
	local hit = raycast(root.Position, look * (3 + 2 * entry.Scale))
	if not hit then
		return nil
	end
	local barrier = (hit.Instance :: BasePart).CollisionGroup == "Barriers"
	local current: Instance? = hit.Instance
	local outermost: Model? = nil
	while current and current ~= workspace do
		if current:IsA("Model") then
			if current:GetAttribute("Barricade") or current:GetAttribute("InfectedBreakable") then
				return current
			end
			outermost = current
		end
		current = current.Parent
	end
	-- A sandbag wall (the core's "Barriers" group): its owner wears it down, we only claw at it.
	return if barrier then outermost else nil
end

local function checkStuck(entry: Entry, t: number)
	if t < entry.NextStuckCheck then
		return
	end
	entry.NextStuckCheck = t + 1
	local root = entry.Root
	local position = root.Position
	local map = ctx and ctx.Map
	local bounds = map and map.Bounds
	local minY = (if bounds and typeof(bounds.Min) == "Vector3" then bounds.Min.Y else -60) - 40
	if position.Y < minY or position.Y < workspace.FallenPartsDestroyHeight + 40 then
		relocate(entry, t)
		return
	end
	if not entry.WantsMove then
		entry.StuckLevel = 0
		entry.StuckFrom = position
		return
	end
	-- In the scrum round its target it is waiting its turn, not stuck.
	local targetRoot = entry.Target and rootOf(entry.Target)
	local toTarget = if targetRoot then flatDist(position, targetRoot.Position) else math.huge
	if toTarget <= entry.Cfg.Attack.Range + TARGET_RADIUS + 4 then
		entry.StuckLevel = 0
		entry.StuckFrom = position
		entry.StuckDistance = toTarget
		return
	end
	local moved = flatDist(position, entry.StuckFrom)
	local closer = (entry.StuckDistance or math.huge) - toTarget
	local expected = (entry.Humanoid and entry.Humanoid.WalkSpeed or 8) * 0.2
	entry.StuckFrom = position
	entry.StuckDistance = toTarget
	if moved >= math.max(1, expected) or (closer >= 1.5 and closer < math.huge) then
		entry.StuckLevel = math.max(0, entry.StuckLevel - 1)
		return
	end
	entry.StuckLevel += 1
	local level = entry.StuckLevel
	local humanoid = entry.Humanoid
	if humanoid then
		humanoid.Jump = true
	end
	if level >= 2 then
		-- Something in the way: a barricade gets torn down, anything else gets walked round.
		local barricade = barricadeAhead(entry)
		if barricade then
			entry.Barricade = barricade
			entry.BarricadeUntil = t + 6
		end
		entry.Detour = rotateY(flatUnit(root.CFrame.LookVector), if rng:NextNumber() < 0.5 then 1.6 else -1.6)
		entry.DetourUntil = t + 0.8
		entry.Path = nil
		entry.Direct = false
		entry.NextDirectCheck = t + 2
		entry.NextRepath = 0
		entry.PathFailedUntil = 0
	end
	if level >= 5 then
		-- Out of sight it hops to its next waypoint (or a hidden spawn point); in sight only after a
		-- long time and with nobody near enough to watch it vanish.
		if hiddenFromPlayers(position) then
			local path = entry.Path
			local nextPoint = path and path[math.min(#path, entry.PathIndex + 1)]
			if nextPoint and level < 8 then
				placeAt(entry, nextPoint.Position)
			else
				relocate(entry, t)
			end
		elseif level >= 12 then
			local nearest = math.huge
			for _, model in targets() do
				local root_ = rootOf(model)
				if root_ and Players:GetPlayerFromCharacter(model) then
					nearest = math.min(nearest, (root_.Position - position).Magnitude)
				end
			end
			if nearest > 45 then
				relocate(entry, t)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Actions, stuns and marks

local releaseTether: (entry: Entry, reason: string) -> ()
local releaseHold: (entry: Entry) -> ()
local dropLinks: (entry: Entry) -> ()

local function busy(entry: Entry, action: string, duration: number)
	entry.Action = action
	entry.BusyUntil = now() + duration
end

local function cancelAction(entry: Entry)
	entry.Token += 1
	entry.WindupDamage = 0
	if entry.Action == "Lunge" and entry.Humanoid then
		entry.Humanoid.WalkSpeed = entry.Speed
	end
	entry.Action = nil
	entry.BusyUntil = 0
	if entry.Model:GetAttribute("Telegraph") then
		setTelegraph(entry, nil)
	end
	if entry.Tether then
		releaseTether(entry, "cancel")
	end
	if entry.Holding then
		releaseHold(entry)
	end
	if entry.Model:GetAttribute("Crouched") then
		entry.Model:SetAttribute("Crouched", nil)
		setAnimState(entry, nil)
	end
end

local function applyStun(entry: Entry, seconds: number, quiet: boolean?)
	if entry.Dead then
		return
	end
	local resist = entry.Cfg.StaggerResist
	if resist == nil then
		resist = 1
	end
	seconds *= resist
	if seconds < 0.05 then
		return
	end
	cancelAction(entry)
	if entry.Links then
		dropLinks(entry)
	end
	local untilTime = now() + seconds
	if untilTime > entry.StunnedUntil then
		entry.StunnedUntil = untilTime
		entry.Model:SetAttribute("Stunned", untilTime)
	end
	stopMoving(entry)
	if not quiet then
		playRole(entry, "Stagger")
		sfx(entry, "Hit")
	end
end

local function defend(entry: Entry, result: string)
	if result == "Parried" then
		applyStun(entry, PARRY_STUN)
	elseif result == "Blocked" then
		applyStun(entry, BLOCK_STUN, true)
	end
end

local function inReach(entry: Entry, targetRoot: BasePart, range: number): boolean
	local position = entry.Root.Position
	local tp = targetRoot.Position
	return flatDist(position, tp) <= range and math.abs(tp.Y - position.Y) <= VERTICAL_REACH * math.max(1, entry.Scale)
end

local function bleedFor(entry: Entry, attack: any): number?
	if attack.Bleed then
		return attack.Bleed
	end
	if entry.ThreatBleed and attack.Kind == "Claw" then
		return 1
	end
	return nil
end

local function meleeAttack(entry: Entry, target: Model, t: number)
	local attack = entry.Cfg.Attack
	local targetRoot = rootOf(target)
	if not targetRoot then
		return
	end
	entry.NextAttack = t + attack.Cooldown * rng:NextNumber(0.9, 1.15)
	busy(entry, "Attack", attack.Windup + 0.25)
	stopMoving(entry)
	face(entry, targetRoot.Position)
	playRole(entry, "Attack", attack.Windup)
	sfx(entry, "Attack")
	local token = entry.Token
	task.delay(attack.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		local root = rootOf(target)
		if not root or not target.Parent then
			return
		end
		if not inReach(entry, root, attack.Range + TARGET_RADIUS + HIT_GRACE) then
			return -- it stepped away during the wind-up
		end
		local knockback = nil
		if attack.Knockback then
			knockback = flatUnit(root.Position - entry.Root.Position) * attack.Knockback + Vector3.new(0, 14, 0)
		end
		local result = hurt(entry, target, attack.Damage * entry.DamageScale, {
			Kind = attack.Kind,
			Limb = attack.Limb,
			Bleed = bleedFor(entry, attack),
			Knockback = knockback,
		})
		defend(entry, result)
	end)
end

-- Claws at a barricade it is stuck on (a Barricade / InfectedBreakable model, or a sandbag wall in the
-- "Barriers" group). Only an InfectedBreakable model loses Health here; the barricade's owner removes
-- it at 0 (sandbag walls are worn down by the core from the infected pressed against them).
local function hitBarricade(entry: Entry, barricade: Model, t: number)
	local attack = entry.Cfg.Attack
	entry.NextAttack = t + attack.Cooldown
	busy(entry, "Attack", attack.Windup + 0.25)
	stopMoving(entry)
	face(entry, barricade:GetPivot().Position)
	playRole(entry, "Attack", attack.Windup)
	sfx(entry, "Attack")
	local token = entry.Token
	task.delay(attack.Windup, function()
		if entry.Dead or entry.Token ~= token or not barricade.Parent then
			return
		end
		local health = barricade:GetAttribute("Health")
		if barricade:GetAttribute("InfectedBreakable") and typeof(health) == "number" then
			barricade:SetAttribute("Health", math.max(0, health - attack.Damage * entry.DamageScale))
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Zones (acid pools, gas clouds; bosses add their own) and projectiles

type Zone = { [string]: any }
local zones: { Zone } = {}

local function targetsInZone(zone: Zone): { Model }
	local inside = {}
	local radius = zone.Radius
	local height = zone.Height or 6
	for _, model in targets() do
		local root = rootOf(model)
		if root then
			local p = root.Position
			local dy = p.Y - zone.Position.Y
			if flatDist(p, zone.Position) <= radius and dy >= -3 and dy <= height + 3 then
				table.insert(inside, model)
			end
		end
	end
	return inside
end

local function removeZone(zone: Zone)
	local index = table.find(zones, zone)
	if index then
		table.remove(zones, index)
	end
	if zone.Marker then
		zone.Marker:Destroy()
		zone.Marker = nil
	end
	if zone.OnEnd then
		task.spawn(zone.OnEnd, zone)
	end
end

-- spec: { Kind, Position (on the ground), Radius, Height?, Duration, Tick?, FirstTick?,
-- OnTick?(zone, inside, t), OnStep?(zone, t), OnEnd?(zone), Flavour?, Attributes? }
local function addZone(spec: { [string]: any }): Zone
	ensureFolders()
	local t = now()
	local zone: Zone = table.clone(spec)
	zone.Started = t
	zone.Ends = t + (spec.Duration or 5)
	zone.NextTick = t + (spec.FirstTick or spec.Tick or 0.5)
	local marker = Instance.new("Part")
	marker.Name = spec.Kind
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.new(0.2, 0.2, 0.2)
	marker.CFrame = CFrame.new(spec.Position)
	marker:SetAttribute("Zone", spec.Kind)
	marker:SetAttribute("Radius", spec.Radius)
	marker:SetAttribute("Height", spec.Height or 6)
	marker:SetAttribute("Started", t)
	marker:SetAttribute("Ends", zone.Ends)
	marker:SetAttribute("Flavour", spec.Flavour)
	for key, value in spec.Attributes or {} do
		marker:SetAttribute(key, value)
	end
	marker.Parent = zoneFolder
	zone.Marker = marker
	table.insert(zones, zone)
	return zone
end

local function stepZones(t: number)
	for i = #zones, 1, -1 do
		local zone = zones[i]
		if not zone then
			continue
		end
		if t >= zone.Ends then
			removeZone(zone)
		else
			if zone.OnStep then
				local ok, err = pcall(zone.OnStep, zone, t)
				if not ok then
					warn("[InfectedService] zone step: " .. tostring(err))
				end
			end
			if zone.OnTick and t >= zone.NextTick and table.find(zones, zone) then
				zone.NextTick += zone.Tick or 0.5
				local ok, err = pcall(zone.OnTick, zone, targetsInZone(zone), t)
				if not ok then
					warn("[InfectedService] zone tick: " .. tostring(err))
				end
			end
		end
	end
end

type Projectile = { [string]: any }
local projectiles: { Projectile } = {}

-- spec: { Origin, Velocity, Gravity?, Radius?, MaxTime?, Part?, Homing? = { Target, Speed, Turn },
-- OnImpact(projectile, position, target: Model?) }
local function launch(spec: { [string]: any }): Projectile
	local projectile: Projectile = table.clone(spec)
	projectile.Position = spec.Origin
	projectile.Started = now()
	table.insert(projectiles, projectile)
	return projectile
end

local function endProjectile(projectile: Projectile, position: Vector3, target: Model?)
	if projectile.Done then
		return
	end
	projectile.Done = true
	local index = table.find(projectiles, projectile)
	if index then
		table.remove(projectiles, index)
	end
	if projectile.Part then
		projectile.Part:Destroy()
	end
	if projectile.OnImpact then
		task.spawn(projectile.OnImpact, projectile, position, target)
	end
end

local function stepProjectiles(dt: number, t: number)
	if #projectiles == 0 then
		return
	end
	local roots = {}
	for _, model in targets() do
		local root = rootOf(model)
		if root then
			table.insert(roots, { Model = model, Position = root.Position })
		end
	end
	for i = #projectiles, 1, -1 do
		local p = projectiles[i]
		if not p or p.Done then
			continue
		end
		local homing = p.Homing
		if homing and homing.Target then
			local root = rootOf(homing.Target)
			if root and homing.Target.Parent then
				local desired = root.Position - p.Position
				if desired.Magnitude > 0.1 then
					desired = desired.Unit
					local current = if p.Velocity.Magnitude > 0.01 then p.Velocity.Unit else desired
					local angle = math.acos(math.clamp(current:Dot(desired), -1, 1))
					local maxTurn = math.rad(homing.Turn or 80) * dt
					local newDir = desired
					if angle > maxTurn and angle > 1e-3 then
						local axis = current:Cross(desired)
						if axis.Magnitude < 1e-4 then
							axis = Vector3.yAxis
						end
						newDir = CFrame.fromAxisAngle(axis.Unit, maxTurn):VectorToWorldSpace(current)
					end
					p.Velocity = newDir * (homing.Speed or p.Velocity.Magnitude)
				end
			end
		end
		local gravity = p.Gravity or 0
		local velocity = p.Velocity
		local delta = velocity * dt + Vector3.new(0, -0.5 * gravity * dt * dt, 0)
		p.Velocity = velocity + Vector3.new(0, -gravity * dt, 0)
		local from = p.Position
		local to = from + delta
		local radius = p.Radius or 0.6
		local hitTarget = nil
		for _, candidate in roots do
			if distanceToSegment(candidate.Position, from, to) <= radius + 1.7 then
				hitTarget = candidate
				break
			end
		end
		if hitTarget then
			endProjectile(p, hitTarget.Position, hitTarget.Model)
			continue
		end
		local hit = raycast(from, delta)
		if hit then
			endProjectile(p, hit.Position, nil)
			continue
		end
		p.Position = to
		if p.Part then
			p.Part.CFrame = CFrame.new(to)
		end
		if t - p.Started > (p.MaxTime or 4) then
			endProjectile(p, to, nil)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Damage, death and the Killed event

local function eligibleAssister(who: any, killer: any, t: number, at: number): boolean
	if who == killer or t - at > ASSIST_WINDOW then
		return false
	end
	if typeof(who) == "Instance" then
		return who:IsA("Player") and who.Parent ~= nil
	end
	return true
end

local function corpse(entry: Entry)
	local model = entry.Model
	model:SetAttribute("Dead", true)
	model:SetAttribute("Telegraph", nil)
	if entry.Humanoid then
		entry.Humanoid.Health = 0
	end
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery = false
			part.CanCollide = false
			part.CanTouch = false
			part.Anchored = true
			table.insert(parts, part)
		elseif part:IsA("SurfaceGui") then
			part.Enabled = false
		end
	end
	task.spawn(function()
		-- Topple backwards round the feet, then sink and fade.
		local start = model:GetPivot()
		local feet = CFrame.new(start.Position - Vector3.new(0, entry.Standing, 0)) * start.Rotation
		local offset = feet:ToObjectSpace(start)
		local side = if rng:NextNumber() < 0.5 then 1 else -1
		local tilt = math.rad(rng:NextNumber(70, 85))
		for step = 1, 6 do
			if not model.Parent then
				return
			end
			local a = step / 6
			model:PivotTo(feet * CFrame.Angles(tilt * a * a, 0, side * 0.15 * a) * offset)
			task.wait(0.05)
		end
		task.wait(0.5)
		for _ = 1, 8 do
			if not model.Parent then
				return
			end
			for _, part in parts do
				if part.Name ~= "HumanoidRootPart" then
					part.Transparency = math.min(1, part.Transparency + 0.125)
				end
			end
			model:PivotTo(model:GetPivot() - Vector3.new(0, 0.12 * entry.Scale, 0))
			task.wait(0.06)
		end
		model:Destroy()
	end)
end

local function burst(entry: Entry)
	local cfg = entry.Cfg
	local position = entry.Root.Position
	local ground = groundAt(position, 2, 12) or (position.Y - entry.Standing)
	local feet = Vector3.new(position.X, ground, position.Z)
	local damageScale = entry.DamageScale
	fx("Burst", { P = feet, R = cfg.Burst.Radius })
	for _, model in targets() do
		local root = rootOf(model)
		if root and (root.Position - feet).Magnitude <= cfg.Burst.Radius + 1 then
			hurt(entry, model, cfg.Burst.Damage * damageScale, {
				Kind = "Acid",
				Unblockable = true,
				Knockback = flatUnit(root.Position - feet) * 25 + Vector3.new(0, 18, 0),
			})
		end
	end
	local pool = cfg.Pool
	addZone({
		Kind = "Acid",
		Position = feet,
		Radius = pool.Radius,
		Height = 4,
		Duration = pool.Duration,
		Tick = pool.Tick,
		FirstTick = 0.25,
		OnTick = function(_zone, inside)
			for _, model in inside do
				if isDowned(model) then
					hurt(nil, model, pool.DownedDamage * damageScale, { Kind = "Acid", Unblockable = true })
				else
					hurt(nil, model, pool.Damage * damageScale, { Kind = "Acid", Unblockable = true })
				end
			end
		end,
	})
end

local function die(entry: Entry, info: { [string]: any }?)
	if entry.Dead then
		return
	end
	local t = now()
	cancelAction(entry)
	if entry.Links then
		dropLinks(entry)
	end
	entry.Dead = true
	unregister(entry)
	if entry.Humanoid then
		entry.Humanoid.Health = 0
	end
	local killer = info and info.Attacker
	local assisters = {}
	for who, at in entry.Damagers do
		if eligibleAssister(who, killer, t, at) then
			table.insert(assisters, who)
		end
	end
	if entry.Regular and wave.Active then
		wave.Killed += 1
		if wave.Killed >= wave.Quota then
			wave.Active = false -- quota met: the wave is over, the rest keep fighting
		end
	end
	if entry.OnDeath then
		local ok, err = pcall(entry.OnDeath, entry, info)
		if not ok then
			warn("[InfectedService] OnDeath: " .. tostring(err))
		end
	end
	if entry.Cfg.Burst then
		burst(entry)
		entry.Model:SetAttribute("Dead", true)
		task.delay(0.05, function()
			entry.Model:Destroy()
		end)
	elseif entry.OnCorpse then
		local ok, err = pcall(entry.OnCorpse, entry)
		if not ok then
			warn("[InfectedService] OnCorpse: " .. tostring(err))
			corpse(entry)
		end
	elseif entry.Brain ~= "Pustule" then
		corpse(entry)
	end
	if entry.Brain ~= "Pustule" then
		InfectedService.Killed:Fire(entry.Model, entry.Kind, killer, assisters)
	end
end

local function damageEntry(entry: Entry, amount: number, info: { [string]: any }): boolean
	if entry.Dead or typeof(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return false
	end
	local t = now()
	if entry.MarkedUntil > t then
		amount *= 1.25
	end
	local leech = entry.LinkedBy
	if leech and not leech.Dead then
		amount *= 1 - leech.Cfg.Link.Resist
	end
	if entry.OnDamage then
		local ok, result = pcall(entry.OnDamage, entry, amount, info)
		if ok and typeof(result) == "number" then
			amount = result
		end
		if amount <= 0 then
			return false
		end
	end
	local attacker = info.Attacker
	if attacker ~= nil then
		entry.Damagers[attacker] = t
	end
	local cfg = entry.Cfg
	if cfg.Unkillable then
		-- The Stalker: damage only builds up to a stagger.
		entry.StaggerPool += amount
		local heavy = info.Kind == "Explosion"
		if (entry.StaggerPool >= cfg.StaggerEvery or heavy) and t >= entry.NextStaggerAllowed then
			entry.StaggerPool = 0
			entry.NextStaggerAllowed = t + cfg.StaggerGap
			applyStun(entry, cfg.StaggerTime * (if heavy then 2 else 1) / math.max(0.05, cfg.StaggerResist or 1))
		end
		return false
	end
	entry.Health -= amount
	if entry.Humanoid then
		entry.Humanoid.Health = math.max(0, entry.Health)
	end
	if entry.Health <= 0 then
		die(entry, info)
		return true
	end
	-- Reactions to the hit.
	local action = entry.Action
	if action == "LungeWindup" or action == "SlamWindup" or action == "ScreamWindup" then
		entry.WindupDamage += amount
	end
	if entry.Tether then
		entry.Tether.Damage += amount
		if entry.Tether.Damage >= entry.Tether.Threshold then
			releaseTether(entry, "snap")
			applyStun(entry, 0.9)
		end
	end
	if action == "LungeWindup" and entry.WindupDamage >= entry.MaxHealth * cfg.Lunge.CancelShare then
		applyStun(entry, 1)
		entry.NextSpecial = t + 4.5
		fx("Cancel", { M = entry.Model })
		return false
	end
	local stagger = info.Stagger or 0
	if info.Kind == "Explosion" then
		stagger = math.max(stagger, 0.7)
	end
	if info.Zone == "Head" and stagger > 0 then
		stagger *= 1.3
	end
	if stagger > 0 then
		if action == "SlamWindup" and stagger < (cfg.Slam and cfg.Slam.CancelStagger or 0) then
			return false -- too light to break a Brute's wind-up
		end
		applyStun(entry, stagger)
		if action == "SlamWindup" then
			entry.NextSpecial = t + 5
		end
		if info.Kind == "Explosion" and entry.Humanoid and entry.Scale < 1.4 and typeof(info.Position) == "Vector3" then
			entry.Root.AssemblyLinearVelocity += flatUnit(entry.Root.Position - info.Position) * 30 + Vector3.new(0, 18, 0)
		end
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Specials

-- Howler: stop and scream.
local function callReinforcements(entry: Entry, count: number): number
	local cfg = entry.Cfg.Scream
	local points = fallbackPoints()
	local t = now()
	local called = 0
	for _ = 1, count do
		local kind = "Shambler"
		local total = 0
		for _, weight in cfg.CallPool do
			total += weight
		end
		local roll = rng:NextNumber(0, total)
		for name, weight in cfg.CallPool do
			roll -= weight
			if roll <= 0 then
				kind = name
				break
			end
		end
		local point = chooseSpawn(points, t, 30, 90, entry.Root.Position)
		if point then
			local jitter = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
			if spawnEntry(kind, point + jitter, { Act = entry.Act, DamageScale = entry.DamageScale, ThreatBleed = entry.ThreatBleed, WaitForTemplate = 0 }) then
				called += 1
			end
		end
	end
	return called
end

local function startScream(entry: Entry, t: number)
	local cfg = entry.Cfg.Scream
	entry.NextSpecial = t + cfg.Cooldown
	busy(entry, "ScreamWindup", cfg.Windup + 0.7)
	stopMoving(entry)
	if entry.Target then
		local root = rootOf(entry.Target)
		if root then
			face(entry, root.Position)
		end
	end
	setTelegraph(entry, "Scream", cfg.Windup, cfg.Radius)
	playRole(entry, "Scream", cfg.Windup)
	sfx(entry, "Scream")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		setTelegraph(entry, nil)
		entry.Action = "Scream"
		local origin = headOf(entry)
		fx("Scream", { P = origin, R = cfg.Radius })
		for _, model in targets() do
			local root = rootOf(model)
			if root and (root.Position - origin).Magnitude <= cfg.Radius then
				local result = hurt(entry, model, cfg.Damage * entry.DamageScale, { Kind = "Scream", Unblockable = true })
				local player = Players:GetPlayerFromCharacter(model)
				if player and result ~= "Ignored" then
					local closeness = 1 - (root.Position - origin).Magnitude / cfg.Radius
					fxTo(player, "ScreamHit", { T = cfg.Blur, S = 0.5 + 0.5 * closeness, P = origin })
				end
			end
		end
		entry.Called = callReinforcements(entry, cfg.Calls + (if entry.Act >= 4 then 1 else 0))
	end)
end

-- Spitter: crouch and lob a glob that leaves a gas cloud.
local function gasCloud(position: Vector3, cloud: any, damageScale: number, flavour: string?): Zone
	local ground = groundAt(position, 3, 14) or position.Y
	local feet = Vector3.new(position.X, ground, position.Z)
	local gasPerTick = cloud.Gas * damageScale
	return addZone({
		Kind = "Gas",
		Position = feet,
		Radius = cloud.Radius,
		Height = cloud.Height,
		Duration = cloud.Duration,
		Tick = cloud.Tick,
		FirstTick = 0.2,
		Flavour = flavour,
		OnTick = function(_zone, inside)
			for _, model in inside do
				addGas(model, gasPerTick)
			end
		end,
	})
end

local function startSpit(entry: Entry, target: Model, t: number)
	local cfg = entry.Cfg.Spit
	entry.NextSpecial = t + cfg.Cooldown * rng:NextNumber(0.9, 1.15)
	busy(entry, "Spit", cfg.Windup + 0.6)
	stopMoving(entry)
	local targetRoot = rootOf(target)
	if targetRoot then
		face(entry, targetRoot.Position)
	end
	entry.Model:SetAttribute("Crouched", true)
	setAnimState(entry, "Crouch")
	setTelegraph(entry, "Spit", cfg.Windup)
	playRole(entry, "Spit", cfg.Windup)
	sfx(entry, "Spit")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		setTelegraph(entry, nil)
		local root = rootOf(target)
		if not root then
			return
		end
		local origin = headOf(entry) + flatUnit(entry.Root.CFrame.LookVector) * 1
		-- Lead the target a little; aim at its feet.
		local lead = root.AssemblyLinearVelocity
		local aim = root.Position + Vector3.new(lead.X, 0, lead.Z) * 0.35 - Vector3.new(0, 2, 0)
		local horizontal = Vector3.new(aim.X - origin.X, 0, aim.Z - origin.Z)
		local flightTime = math.max(0.35, horizontal.Magnitude / cfg.Speed)
		local vertical = (aim.Y - origin.Y + 0.5 * cfg.Gravity * flightTime * flightTime) / flightTime
		local velocity = (if horizontal.Magnitude > 0.1 then horizontal.Unit * (horizontal.Magnitude / flightTime) else Vector3.zero)
			+ Vector3.new(0, vertical, 0)
		local damageScale = entry.DamageScale
		local source = entry.Model
		fx("Spit", { O = origin, V = velocity, G = cfg.Gravity, T = math.min(3, flightTime + 1) })
		launch({
			Origin = origin,
			Velocity = velocity,
			Gravity = cfg.Gravity,
			Radius = 0.5,
			MaxTime = 3,
			OnImpact = function(_p, position, hitModel)
				if hitModel then
					hurt(nil, hitModel, cfg.HitDamage * damageScale, { Kind = "Spit", Source = source })
				end
				gasCloud(position, cfg.Cloud, damageScale, nil)
			end,
		})
		task.delay(0.6, function()
			if entry.Token == token and not entry.Dead then
				entry.Model:SetAttribute("Crouched", nil)
				setAnimState(entry, nil)
			end
		end)
	end)
end

-- Binder: root itself and tether someone.
local tetheredBy: { [Model]: Entry } = {}

releaseTether = function(entry: Entry, reason: string)
	local tether = entry.Tether
	if not tether then
		return
	end
	entry.Tether = nil
	if tetheredBy[tether.Target] == entry then
		tetheredBy[tether.Target] = nil
	end
	setRooted(tether.Target, nil)
	entry.Model:SetAttribute("Tether", nil)
	entry.Model:SetAttribute("TetherEnds", nil)
	setAnimState(entry, nil)
	entry.NextSpecial = now() + entry.Cfg.Tether.Cooldown
	if entry.Action == "Tether" then
		entry.Action = nil
		entry.BusyUntil = 0
	end
	entry.LastRelease = reason
	if reason == "snap" then
		sfx(entry, "Snap")
		local root = rootOf(tether.Target) or entry.Root
		fx("TetherSnap", { M = entry.Model, P = root.Position })
	end
end

local function fling(entry: Entry)
	local tether = entry.Tether
	if not tether then
		return
	end
	local cfg = entry.Cfg.Tether
	local target = tether.Target
	local root = rootOf(target)
	releaseTether(entry, "fling")
	if root then
		local away = flatUnit(root.Position - entry.Root.Position)
		hurt(entry, target, cfg.FlingDamage * entry.DamageScale, {
			Kind = "Fling",
			Unblockable = true,
			Bleed = cfg.FlingBleed,
			Knockback = away * cfg.Fling + Vector3.new(0, 32, 0),
		})
		fx("Fling", { M = entry.Model, P = root.Position })
	end
end

local function startTether(entry: Entry, target: Model, t: number)
	local cfg = entry.Cfg.Tether
	entry.NextSpecial = t + 3
	busy(entry, "TetherWindup", cfg.Windup + 0.2)
	stopMoving(entry)
	local targetRoot = rootOf(target)
	if targetRoot then
		face(entry, targetRoot.Position)
	end
	setTelegraph(entry, "Tether", cfg.Windup)
	playRole(entry, "Attack", cfg.Windup)
	sfx(entry, "Tether")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		setTelegraph(entry, nil)
		local root = rootOf(target)
		if not root or not isTarget(target) or tetheredBy[target] or isDowned(target) then
			entry.Action = nil
			return
		end
		local distance = flatDist(root.Position, entry.Root.Position)
		if distance > cfg.BreakRange or not lineOfSight(headOf(entry), root.Position, target) then
			entry.Action = nil
			return
		end
		local ends = now() + cfg.Duration
		entry.Tether = {
			Target = target,
			Ends = ends,
			Damage = 0,
			Threshold = math.max(cfg.SnapMin, entry.MaxHealth * cfg.SnapShare),
		}
		tetheredBy[target] = entry
		busy(entry, "Tether", cfg.Duration + 1)
		entry.Model:SetAttribute("Tether", target.Name)
		entry.Model:SetAttribute("TetherEnds", ends)
		setAnimState(entry, "Tether")
		setRooted(target, ends + 0.3)
	end)
end

local function updateTether(entry: Entry, t: number)
	local tether = entry.Tether
	local target = tether.Target
	local root = rootOf(target)
	if not root or not isTarget(target) or isDowned(target) then
		releaseTether(entry, "lost")
		return
	end
	face(entry, root.Position)
	if flatDist(root.Position, entry.Root.Position) > entry.Cfg.Tether.BreakRange then
		releaseTether(entry, "snap")
		return
	end
	if t >= tether.Ends then
		fling(entry)
	end
end

-- Ripper: red flash, then a lunge at the head.
local function startLunge(entry: Entry, target: Model, t: number)
	local cfg = entry.Cfg.Lunge
	entry.NextSpecial = t + cfg.Cooldown
	entry.WindupDamage = 0
	busy(entry, "LungeWindup", cfg.Windup + cfg.Dash + 0.4)
	stopMoving(entry)
	local targetRoot = rootOf(target)
	if targetRoot then
		face(entry, targetRoot.Position)
	end
	setTelegraph(entry, "Lunge", cfg.Windup)
	sfx(entry, "Screech")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		setTelegraph(entry, nil)
		local root = rootOf(target)
		if not root then
			entry.Action = nil
			return
		end
		entry.Action = "Lunge"
		entry.WindupDamage = 0
		playRole(entry, "Lunge", cfg.Dash)
		sfx(entry, "Lunge")
		local direction = flatUnit(root.Position - entry.Root.Position)
		local humanoid = entry.Humanoid
		if humanoid then
			humanoid.WalkSpeed = cfg.DashSpeed
			humanoid:MoveTo(root.Position + direction * 2)
		end
		task.delay(cfg.Dash, function()
			if entry.Dead or entry.Token ~= token then
				return
			end
			if humanoid then
				humanoid.WalkSpeed = entry.Speed
			end
			entry.Action = nil
			entry.BusyUntil = now() + 0.35
			local hitRoot = rootOf(target)
			if hitRoot and target.Parent and inReach(entry, hitRoot, cfg.HitRange) then
				local result = hurt(entry, target, cfg.Damage * entry.DamageScale, {
					Kind = "Lunge",
					Limb = "Head",
					Bleed = cfg.Bleed,
					Knockback = direction * 25 + Vector3.new(0, 10, 0),
				})
				defend(entry, result)
			end
			stopMoving(entry)
		end)
	end)
end

-- Brute: a long glowing wind-up, then an area slam that cover blocks.
local function covered(origin: Vector3, target: Model): boolean
	local aim = torsoOf(target)
	if not aim then
		return false
	end
	return not lineOfSight(origin, aim, target)
end

local function slam(entry: Entry): { Model }
	local cfg = entry.Cfg.Slam
	setTelegraph(entry, nil)
	entry.Action = "Slam"
	local position = entry.Root.Position
	local feet = Vector3.new(position.X, position.Y - entry.Standing, position.Z)
	local origin = position + Vector3.new(0, 1.5 * entry.Scale, 0)
	fx("Slam", { P = feet, R = cfg.Radius, M = entry.Model })
	sfx(entry, "Slam")
	local hits = {}
	for _, model in targets() do
		local root = rootOf(model)
		if root then
			local tp = root.Position
			if flatDist(tp, feet) <= cfg.Radius and math.abs(tp.Y - position.Y) <= 7 and not covered(origin, model) then
				local away = flatUnit(tp - feet)
				hurt(entry, model, cfg.Damage * entry.DamageScale, {
					Kind = "Slam",
					Concuss = cfg.Concuss,
					Unblockable = true,
					Knockback = away * cfg.Knockback + Vector3.new(0, 28, 0),
				})
				table.insert(hits, model)
			end
		end
	end
	return hits
end

local function startSlam(entry: Entry, target: Model, t: number)
	local cfg = entry.Cfg.Slam
	entry.NextSpecial = t + cfg.Windup + cfg.Cooldown
	entry.WindupDamage = 0
	busy(entry, "SlamWindup", cfg.Windup + 0.9)
	stopMoving(entry)
	local targetRoot = rootOf(target)
	if targetRoot then
		face(entry, targetRoot.Position)
	end
	setTelegraph(entry, "Slam", cfg.Windup, cfg.Radius)
	playRole(entry, "Windup", cfg.Windup)
	sfx(entry, "Windup")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		entry.LastSlamHits = slam(entry)
	end)
end

-- Leech: link the infected round it, hang back, grab whoever comes close.
dropLinks = function(entry: Entry)
	for _, other in entry.Links or {} do
		if other.LinkedBy == entry then
			other.LinkedBy = nil
			if other.Model.Parent then
				other.Model:SetAttribute("Linked", nil)
				other.Model:SetAttribute("LinkedBy", nil)
			end
		end
	end
	entry.Links = nil
	entry.NextLink = math.max(entry.NextLink, now() + 0.5)
	if entry.Model.Parent then
		entry.Model:SetAttribute("LinkCount", nil)
		if entry.Model:GetAttribute("AnimState") then
			setAnimState(entry, nil)
		end
	end
end

local function updateLinks(entry: Entry, t: number)
	if t < entry.NextLink then
		return
	end
	local cfg = entry.Cfg.Link
	entry.NextLink = t + cfg.Refresh
	local position = entry.Root.Position
	local candidates = {}
	for _, other in list do
		if other ~= entry and not other.Dead and other.Regular and other.Kind ~= "Leech" and other.Humanoid then
			local d = (other.Root.Position - position).Magnitude
			if d <= cfg.Radius and (other.LinkedBy == nil or other.LinkedBy == entry or other.LinkedBy.Dead) then
				table.insert(candidates, { Entry = other, Distance = d })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.Distance < b.Distance
	end)
	local chosen = {}
	for i = 1, math.min(cfg.Max, #candidates) do
		chosen[candidates[i].Entry] = true
	end
	for _, other in entry.Links or {} do
		if not chosen[other] and other.LinkedBy == entry then
			other.LinkedBy = nil
			if other.Model.Parent then
				other.Model:SetAttribute("Linked", nil)
				other.Model:SetAttribute("LinkedBy", nil)
			end
		end
	end
	local links = {}
	for other in chosen do
		other.LinkedBy = entry
		other.Model:SetAttribute("Linked", true)
		other.Model:SetAttribute("LinkedBy", entry.Id)
		table.insert(links, other)
	end
	entry.Links = links
	entry.Model:SetAttribute("LinkCount", #links)
	local wantAnim = #links > 0
	local hasLoop = entry.Model:GetAttribute("AnimState") ~= nil
	if wantAnim ~= hasLoop then
		setAnimState(entry, if wantAnim then "Link" else nil)
	end
end

releaseHold = function(entry: Entry)
	local held = entry.Holding
	entry.Holding = nil
	if held then
		setRooted(held, nil)
	end
end

local function startGrab(entry: Entry, target: Model, t: number)
	local cfg = entry.Cfg.Grab
	entry.NextSpecial = t + cfg.Cooldown
	entry.NextAttack = t + cfg.Windup + 0.8
	busy(entry, "GrabWindup", cfg.Windup + 0.3)
	stopMoving(entry)
	local targetRoot = rootOf(target)
	if targetRoot then
		face(entry, targetRoot.Position)
	end
	setTelegraph(entry, "Grab", cfg.Windup)
	playRole(entry, "Attack", cfg.Windup)
	sfx(entry, "Attack")
	local token = entry.Token
	task.delay(cfg.Windup, function()
		if entry.Dead or entry.Token ~= token then
			return
		end
		setTelegraph(entry, nil)
		entry.Action = nil
		local root = rootOf(target)
		if not root or not inReach(entry, root, cfg.Range + TARGET_RADIUS + HIT_GRACE) then
			return
		end
		local result = hurt(entry, target, cfg.Damage * entry.DamageScale, { Kind = "Bite" })
		entry.LastGrab = result
		if result == "Parried" then
			applyStun(entry, 2.2)
			return
		elseif result == "Blocked" then
			applyStun(entry, 0.6, true)
			return
		elseif result ~= "Hit" then
			return
		end
		-- Held and drained.
		entry.Holding = target
		busy(entry, "Grab", cfg.Hold)
		setRooted(target, now() + cfg.Hold)
		for i = 1, cfg.DrainTicks do
			task.delay(cfg.Hold * i / cfg.DrainTicks, function()
				if entry.Dead or entry.Token ~= token or entry.Holding ~= target then
					return
				end
				local drained = cfg.DrainDamage * entry.DamageScale
				if hurt(entry, target, drained, { Kind = "Bite", Unblockable = true }) == "Hit" then
					entry.Health = math.min(entry.MaxHealth, entry.Health + drained)
					if entry.Humanoid then
						entry.Humanoid.Health = entry.Health
					end
				end
				if i == cfg.DrainTicks then
					releaseHold(entry)
				end
			end)
		end
	end)
end

-- Stalker: reappears out of sight near its prey when it falls far behind.
local function blink(entry: Entry, target: Model, _t: number): boolean
	local root = rootOf(target)
	if not root then
		return false
	end
	local cfg = entry.Cfg
	local eyes = playerEyes()
	for _ = 1, 10 do
		local distance = rng:NextNumber(cfg.BlinkDistance[1], cfg.BlinkDistance[2])
		local point = root.Position + randomUnit() * distance
		local y = groundAt(point, 30, 60)
		if y then
			local spot = Vector3.new(point.X, y, point.Z)
			if hiddenFromPlayers(spot, eyes) then
				placeAt(entry, spot)
				fx("StalkerBlink", { M = entry.Model })
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Targeting and thinking

local function retarget(entry: Entry, t: number)
	entry.NextRetarget = t + rng:NextNumber(0.4, 0.7)
	local position = entry.Root.Position
	local best, bestScore = nil, math.huge
	local stalking = entry.Cfg.Unkillable
	for _, model in targets() do
		local root = rootOf(model)
		if root then
			local d = (root.Position - position).Magnitude
			local score = d
			if isDowned(model) then
				score = if stalking then d * 4 + 60 else d * 2 + 25
			end
			if model == entry.Target then
				score -= math.max(6, d * 0.2)
			end
			score += (attackers[model] or 0) * 1.5
			if score < bestScore then
				best, bestScore = model, score
			end
		end
	end
	if best ~= entry.Target then
		entry.Target = best
		entry.Path = nil
		entry.PathGoal = nil
		entry.NextDirectCheck = 0
		if best and entry.Kind == "Runner" and t >= entry.NextAlert then
			entry.NextAlert = t + 8
			sfx(entry, "Alert")
		end
	end
end

local function hasSight(entry: Entry, target: Model, t: number): boolean
	if entry.LOSTarget ~= target or t >= entry.NextLOS then
		local root = rootOf(target)
		entry.LOSTarget = target
		entry.NextLOS = t + 0.35
		entry.LastLOS = root ~= nil and lineOfSight(headOf(entry), root.Position + Vector3.new(0, 1, 0), target)
	end
	return entry.LastLOS
end

local function chaseAndMelee(entry: Entry, t: number, target: Model, targetRoot: BasePart)
	local attack = entry.Cfg.Attack
	if entry.Barricade then
		local barricade = entry.Barricade
		local health = barricade:GetAttribute("Health")
		if
			barricade.Parent
			and t < (entry.BarricadeUntil or 0)
			and (typeof(health) ~= "number" or health > 0)
			and flatDist(barricade:GetPivot().Position, entry.Root.Position) < 12
		then
			if t >= entry.NextAttack then
				hitBarricade(entry, barricade, t)
			end
			return
		end
		entry.Barricade = nil
	end
	if inReach(entry, targetRoot, attack.Range + TARGET_RADIUS) then
		if t >= entry.NextAttack then
			meleeAttack(entry, target, t)
		elseif not spaceOut(entry, targetRoot.Position) then
			-- Between swings: hold, facing it, unless crowded (then sidestep round it).
			stopMoving(entry)
			face(entry, targetRoot.Position)
		end
		return
	end
	chase(entry, t, target, targetRoot, attack.Range * 0.7)
end

-- Holds a position facing the target (spreading out from neighbours).
local function hold(entry: Entry, targetRoot: BasePart)
	if not spaceOut(entry, targetRoot.Position) then
		stopMoving(entry)
		face(entry, targetRoot.Position)
	end
end

local Brains: { [string]: (Entry, number, Model, BasePart) -> () } = {}

Brains.Howler = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg.Scream
	local d = flatDist(entry.Root.Position, targetRoot.Position)
	if t >= entry.NextSpecial and d <= cfg.Trigger and not isDowned(target) and hasSight(entry, target, t) then
		startScream(entry, t)
		return
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

Brains.Spitter = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg.Spit
	local d = flatDist(entry.Root.Position, targetRoot.Position)
	if inReach(entry, targetRoot, entry.Cfg.Attack.Range + TARGET_RADIUS) then
		chaseAndMelee(entry, t, target, targetRoot)
		return
	end
	local sight = hasSight(entry, target, t)
	if sight and t >= entry.NextSpecial and d <= cfg.MaxRange and d >= cfg.MinRange * 0.5 then
		startSpit(entry, target, t)
		return
	end
	if d < cfg.MinRange and sight then
		retreat(entry, targetRoot.Position, t)
	elseif d > cfg.PreferRange[2] or not sight then
		chase(entry, t, target, targetRoot, cfg.PreferRange[1])
	else
		hold(entry, targetRoot)
	end
end

Brains.Binder = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg.Tether
	local d = flatDist(entry.Root.Position, targetRoot.Position)
	if
		t >= entry.NextSpecial
		and d >= cfg.MinRange
		and d <= cfg.Range
		and not isDowned(target)
		and not tetheredBy[target]
		and hasSight(entry, target, t)
	then
		startTether(entry, target, t)
		return
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

Brains.Ripper = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg.Lunge
	local position = entry.Root.Position
	local d = flatDist(position, targetRoot.Position)
	if
		t >= entry.NextSpecial
		and d >= cfg.MinRange
		and d <= cfg.Range
		and math.abs(targetRoot.Position.Y - position.Y) < 4
		and hasSight(entry, target, t)
	then
		startLunge(entry, target, t)
		return
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

Brains.Brute = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg.Slam
	local position = entry.Root.Position
	if t >= entry.NextSpecial and flatDist(position, targetRoot.Position) <= cfg.Trigger and math.abs(targetRoot.Position.Y - position.Y) < 6 then
		startSlam(entry, target, t)
		return
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

Brains.Leech = function(entry, t, target, targetRoot)
	updateLinks(entry, t)
	local grab = entry.Cfg.Grab
	local d = flatDist(entry.Root.Position, targetRoot.Position)
	if t >= entry.NextSpecial and inReach(entry, targetRoot, grab.Range + TARGET_RADIUS) then
		startGrab(entry, target, t)
		return
	end
	local linked = entry.Links and #entry.Links > 0
	if linked and d > entry.Cfg.Attack.Range + 4 then
		-- Hang back behind the horde it protects.
		local hang = entry.Cfg.Link.HangBack
		if d < hang - 3 then
			retreat(entry, targetRoot.Position, t)
		elseif d > hang + 4 then
			chase(entry, t, target, targetRoot, hang)
		else
			hold(entry, targetRoot)
		end
		return
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

Brains.Stalker = function(entry, t, target, targetRoot)
	local cfg = entry.Cfg
	local d = flatDist(entry.Root.Position, targetRoot.Position)
	if d > cfg.BlinkRange and t >= (entry.NextBlink or 0) then
		entry.NextBlink = t + 6
		if blink(entry, target, t) then
			return
		end
	end
	chaseAndMelee(entry, t, target, targetRoot)
end

local function wander(entry: Entry, t: number)
	-- No one to hunt: drift towards the beacon (or stand).
	local beacon = beaconPosition()
	local distance = if beacon then flatDist(beacon, entry.Root.Position) else 0
	if beacon and distance > ((site and site.Radius) or 30) + 15 then
		steer(entry, beacon, t, 0.8, distance - 10)
	else
		stopMoving(entry)
	end
end

local function think(entry: Entry, t: number)
	if entry.Dead or entry.NoAI then
		return
	end
	local root = entry.Root
	if not root or not root.Parent or not entry.Model.Parent then
		unregister(entry)
		return
	end
	checkStuck(entry, t)
	entry.WantsMove = false
	if t < entry.StunnedUntil then
		return
	end
	if entry.Model:GetAttribute("Stunned") then
		entry.Model:SetAttribute("Stunned", nil)
	end
	updateSpeed(entry, t)
	if entry.Tether then
		updateTether(entry, t)
		return
	end
	if entry.Action then
		if t < entry.BusyUntil then
			-- Track the target while winding up a lunge or a slam.
			if (entry.Action == "LungeWindup" or entry.Action == "SlamWindup") and entry.Target then
				local targetRoot = rootOf(entry.Target)
				if targetRoot then
					face(entry, targetRoot.Position)
				end
			end
			return
		end
		entry.Action = nil
	end
	if t >= entry.NextRetarget or (entry.Target and not entry.Target.Parent) then
		retarget(entry, t)
	end
	local target = entry.Target
	local targetRoot = target and rootOf(target)
	if not target or not targetRoot then
		wander(entry, t)
		return
	end
	-- Lost far away from everyone for a while: bring it back.
	if flatDist(root.Position, targetRoot.Position) > 320 then
		entry.FarSince = entry.FarSince or t
		if t - entry.FarSince > 15 then
			entry.FarSince = nil
			relocate(entry, t)
			return
		end
	else
		entry.FarSince = nil
	end
	local brain = Brains[entry.Brain] or chaseAndMelee
	brain(entry, t, target, targetRoot)
end

local function thinkInterval(entry: Entry): number
	local target = entry.Target
	local root = target and rootOf(target)
	if not root then
		return 0.3
	end
	local d = flatDist(entry.Root.Position, root.Position)
	if d < 40 or entry.Action then
		return 0.1
	elseif d < 140 then
		return 0.2
	end
	return 0.3
end

local thinkCursor = 1

local function stepAI(t: number)
	local count = #list
	if count == 0 then
		return
	end
	-- Who is after whom (spreads the horde over the squad).
	table.clear(attackers)
	for _, entry in list do
		if entry.Target and not entry.Dead then
			attackers[entry.Target] = (attackers[entry.Target] or 0) + 1
		end
	end
	local budget = THINK_BUDGET
	local visited = 0
	while visited < count and budget > 0 do
		if thinkCursor > #list then
			thinkCursor = 1
		end
		local entry = list[thinkCursor]
		thinkCursor += 1
		visited += 1
		if entry and not entry.Dead and not entry.NoAI and t >= entry.NextThink then
			budget -= 1
			entry.NextThink = t + thinkInterval(entry) * rng:NextNumber(0.9, 1.1)
			local ok, err = pcall(think, entry, t)
			if not ok then
				warn("[InfectedService] " .. entry.Kind .. ": " .. tostring(err))
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Waves and the trickle

local function pickKind(pool: { [string]: number }): string?
	local total = 0
	local options = {}
	for kind, weight in pool do
		local cfg = Enemies[kind]
		if typeof(weight) == "number" and weight > 0 and typeof(cfg) == "table" and not cfg.Boss and not cfg.Unkillable then
			if not templates:FindFirstChild(kind) then
				task.spawn(buildTemplate, kind)
			elseif not cfg.MaxAlive or aliveOfKind(kind) < cfg.MaxAlive then
				table.insert(options, { Kind = kind, Weight = weight })
				total += weight
			end
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber(0, total)
	for _, option in options do
		roll -= option.Weight
		if roll <= 0 then
			return option.Kind
		end
	end
	return options[#options].Kind
end

local function spawnFromPool(pool: { [string]: number }, points: { Vector3 }, t: number, usePaths: boolean): Entry?
	local kind = pickKind(pool)
	if not kind then
		return nil
	end
	local point, index = chooseSpawn(points, t, 55, 135)
	if not point then
		return nil
	end
	local spot = point + Vector3.new(rng:NextNumber(-2.5, 2.5), 0, rng:NextNumber(-2.5, 2.5))
	local y = groundAt(spot, 4, 8)
	if not y or math.abs(y - point.Y) > 2.5 then
		spot = point
	end
	local cfg = Enemies[kind]
	local threats = wave.Threats or {}
	local entry = spawnEntry(kind, spot, {
		Act = wave.Act,
		HealthScale = wave.HealthScale,
		DamageScale = wave.DamageScale,
		ThreatBleed = threats.Bleeding == true,
		Shrouded = threats.Shrouded == true and not cfg.Boss and rng:NextNumber() < SHROUDED_SHARE,
		WaitForTemplate = 0,
	})
	if entry and usePaths and index then
		local shared = sitePaths[index]
		local beacon = beaconPosition()
		if shared and beacon and agentFor(entry) == "Normal" then
			applyPath(entry, shared, beacon, true)
		end
	end
	return entry
end

local function stepSpawner(t: number, dt: number)
	if wave.Active and wave.Killed < wave.Quota then
		if t >= nextSpawnAt and regularAlive() < wave.AliveCap then
			nextSpawnAt = t + SPAWN_GAP * rng:NextNumber(0.8, 1.2)
			local points = siteSpawns()
			local usePaths = #points > 0
			if not usePaths then
				points = fallbackPoints()
			end
			spawnFromPool(wave.Pool, points, t, usePaths)
		end
		return
	end
	if trickleRate > 0 and not wave.Active then
		trickleClock += dt
		local cap = 6 + 2 * #targets()
		if trickleClock >= 60 / trickleRate and regularAlive() < cap then
			trickleClock = 0
			local points = roamSpawns()
			if #points == 0 then
				points = fallbackPoints()
			end
			local kind = pickKind({ Shambler = 3, Runner = if wave.Act >= 2 then 1 else 0 })
			local point = kind and chooseSpawn(points, t, 60, 160)
			if kind and point then
				spawnEntry(kind, point, {
					Act = wave.Act,
					HealthScale = wave.HealthScale,
					DamageScale = wave.DamageScale,
					ThreatBleed = wave.Threats.Bleeding == true,
					WaitForTemplate = 0,
				})
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Public API (docs/CODE_CONTRACT.md)

function InfectedService.init(context: any)
	ctx = context
	ensureCollisionGroups()
	ensureFolders()
	if initialized then
		return
	end
	initialized = true
	InfectedService.buildTemplates()
	if HollowAssets and HollowAssets.ensureAll then
		HollowAssets.ensureAll() -- Inf_Shambler, Inf_Runner, Boss_Dragon once they are uploaded
	end
	local spawnerClock = 0
	RunService.Heartbeat:Connect(function(dt)
		local t = now()
		local ok, err = pcall(function()
			stepProjectiles(dt, t)
			stepZones(t)
			stepPathQueue(dt, t)
			spawnerClock += dt
			if spawnerClock >= 0.1 then
				stepSpawner(t, spawnerClock)
				spawnerClock = 0
			end
			if not InfectedService.Paused then
				stepAI(t)
			end
		end)
		if not ok then
			warn("[InfectedService] " .. tostring(err))
		end
	end)
end

-- Where waves spawn. Precomputes a path from every spawn point to the beacon for the horde to share.
function InfectedService.setSite(newSite: any)
	site = newSite
	siteToken += 1
	sitePaths = {}
	table.clear(visibility)
	local token = siteToken
	local beacon = beaconPosition()
	if not (newSite and beacon and typeof(newSite.Spawns) == "table") then
		return
	end
	task.spawn(function()
		for index, point in newSite.Spawns do
			if token ~= siteToken then
				return
			end
			local waypoints, status = computePath("Normal", point + Vector3.new(0, 3, 0), (beacon :: Vector3) + Vector3.new(0, 3, 0))
			if token ~= siteToken then
				return
			end
			sitePaths[index] = waypoints or false
			if not waypoints then
				warn(string.format("[InfectedService] no path from spawn %d of %s to its beacon (%s)", index, tostring(newSite.Id), status))
			end
		end
	end)
end

function InfectedService.startWave(spec: WaveSpec)
	wave.Active = true
	wave.Quota = math.max(0, spec.Quota or 0)
	wave.Killed = 0
	wave.AliveCap = math.max(0, spec.AliveCap or 20)
	wave.Pool = spec.Pool or { Shambler = 1 }
	wave.HealthScale = spec.HealthScale or 1
	wave.DamageScale = spec.DamageScale or 1
	wave.Act = math.clamp(spec.Act or 1, 1, 6)
	wave.Threats = spec.Threats or {}
	nextSpawnAt = 0
	if wave.Quota <= 0 then
		wave.Active = false
	end
end

function InfectedService.waveState(): (number, number, number)
	return wave.Killed, wave.Quota, regularAlive()
end

function InfectedService.stopWave()
	wave.Active = false
end

local function removeEntry(entry: Entry)
	if entry.Dead then
		return
	end
	cancelAction(entry)
	if entry.Links then
		dropLinks(entry)
	end
	entry.Dead = true
	unregister(entry)
	if entry.OnRemoved then
		pcall(entry.OnRemoved, entry)
	end
	entry.Model:Destroy()
end

function InfectedService.clearAll()
	wave.Active = false
	for _, entry in table.clone(list) do
		removeEntry(entry)
	end
	for _, zone in table.clone(zones) do
		removeZone(zone) -- (end callbacks only free rooted people)
	end
	for _, projectile in table.clone(projectiles) do
		projectile.OnImpact = nil
		endProjectile(projectile, projectile.Position, nil)
	end
	table.clear(pathQueue)
	table.clear(tetheredBy)
	if folder then
		for _, child in folder:GetChildren() do
			if child:GetAttribute("Dead") then
				child:Destroy()
			end
		end
	end
end

function InfectedService.setTrickle(perMinute: number)
	trickleRate = math.max(0, tonumber(perMinute) or 0)
	trickleClock = 0
end

function InfectedService.spawn(kind: string, position: Vector3): Model?
	if not Enemies.isKind(kind) or typeof(position) ~= "Vector3" or not usesTemplate(kind) then
		return nil
	end
	if kind == "Stalker" then
		return InfectedService.spawnStalker(position)
	end
	local entry = spawnEntry(kind, position, {
		Act = wave.Act,
		HealthScale = wave.HealthScale,
		DamageScale = wave.DamageScale,
		ThreatBleed = wave.Threats.Bleeding == true,
	})
	return entry and entry.Model
end

-- The Stalker appears out of sight 45-65 studs from `near` (or as close as it can manage).
function InfectedService.spawnStalker(near: Vector3): Model?
	if stalker and not stalker.Dead and stalker.Model.Parent then
		return stalker.Model
	end
	local cfg = Enemies.Stalker
	local eyes = playerEyes()
	local spot = nil
	for attempt = 1, 16 do
		local distance = rng:NextNumber(cfg.BlinkDistance[1], cfg.BlinkDistance[2]) * (if attempt > 10 then 0.7 else 1)
		local point = near + randomUnit() * distance
		local y = groundAt(point, 30, 60)
		if y then
			local candidate = Vector3.new(point.X, y, point.Z)
			spot = spot or candidate
			if hiddenFromPlayers(candidate, eyes) then
				spot = candidate
				break
			end
		end
	end
	local entry = spawnEntry("Stalker", spot or near, { Regular = false, Act = wave.Act, DamageScale = wave.DamageScale, Health = cfg.Health, Face = near })
	if not entry then
		return nil
	end
	stalker = entry
	sfx(entry, "Sting")
	fx("StalkerAppear", { M = entry.Model })
	return entry.Model
end

-- Burns the Stalker away (the beacon was powered).
function InfectedService.removeStalker()
	local entry = stalker
	stalker = nil
	if not entry or entry.Dead then
		return
	end
	cancelAction(entry)
	entry.Dead = true
	unregister(entry)
	fx("StalkerBurn", { P = entry.Root.Position, M = entry.Model })
	corpse(entry)
end

function InfectedService.damage(model: Model, amount: number, info: { [string]: any }?): boolean
	local entry = byModel[model]
	if not entry then
		return false
	end
	return damageEntry(entry, amount, info or {})
end

function InfectedService.stun(model: Model, seconds: number)
	local entry = byModel[model]
	if entry and not entry.Dead and entry.Humanoid and typeof(seconds) == "number" then
		local action = entry.Action
		applyStun(entry, seconds)
		if action == "SlamWindup" then
			entry.NextSpecial = now() + 5
		end
	end
end

function InfectedService.mark(model: Model, seconds: number)
	local entry = byModel[model]
	if entry and not entry.Dead and typeof(seconds) == "number" then
		local untilTime = now() + seconds
		if untilTime > entry.MarkedUntil then
			entry.MarkedUntil = untilTime
			model:SetAttribute("Marked", untilTime)
		end
	end
end

-- Turns an infected on `target` (a character) for `seconds`: it drops its own choice of target and picks
-- no other until then (the Breaker's Unbreakable). Calling it again extends the hold.
function InfectedService.taunt(model: Model, target: Model, seconds: number)
	local entry = byModel[model]
	if not entry or entry.Dead or typeof(seconds) ~= "number" or typeof(target) ~= "Instance" or not target.Parent then
		return
	end
	if entry.Target ~= target then
		entry.Target = target
		entry.Path = nil
		entry.PathGoal = nil
		entry.NextDirectCheck = 0
	end
	entry.NextRetarget = math.max(entry.NextRetarget, now() + math.max(0, seconds))
end

-- Scales an infected's walk speed (e.g. 0.75 for 2 s). The latest call wins; slows never stack.
function InfectedService.slow(model: Model, multiplier: number, seconds: number)
	local entry = byModel[model]
	if not entry or entry.Dead or typeof(multiplier) ~= "number" or typeof(seconds) ~= "number" then
		return
	end
	entry.SlowMultiplier = math.clamp(multiplier, 0, 1)
	entry.SlowUntil = now() + math.max(0, seconds)
	updateSpeed(entry, now())
end

function InfectedService.isInfected(inst: Instance?): Model?
	local current = inst
	while current and current ~= workspace and current ~= game do
		if current:IsA("Model") then
			local entry = byModel[current :: Model]
			if entry then
				return if entry.Dead then nil else entry.Model
			end
		end
		current = current.Parent
	end
	return nil
end

-- Extras for the core (not in the contract): every living infected model (bosses and pustules
-- included unless `regularOnly`), and those within `radius` of a point (explosions, flares, bots).
function InfectedService.list(regularOnly: boolean?): { Model }
	local result = {}
	for _, entry in list do
		if not entry.Dead and (not regularOnly or entry.Regular) then
			table.insert(result, entry.Model)
		end
	end
	return result
end

function InfectedService.query(position: Vector3, radius: number): { Model }
	local result = {}
	for _, entry in list do
		if not entry.Dead and entry.Root and (entry.Root.Position - position).Magnitude <= radius + 1.2 * entry.Scale then
			table.insert(result, entry.Model)
		end
	end
	return result
end

-- Current and max health of an infected (0, 0 if it isn't one).
function InfectedService.healthOf(model: Model): (number, number)
	local entry = byModel[model]
	if not entry then
		return 0, 0
	end
	return math.max(0, entry.Health), entry.MaxHealth
end

---------------------------------------------------------------------------------------------------
-- Internals shared with BossService and the tests (tests/check_infected.luau)

InfectedService.Internal = {
	now = now,
	rng = rng,
	context = function()
		return ctx
	end,
	entryOf = function(model: Model): Entry?
		return byModel[model]
	end,
	entries = function(): { Entry }
		return list
	end,
	wave = function()
		return wave
	end,
	site = function()
		return site
	end,
	sitePaths = function()
		return sitePaths
	end,
	pathStats = function()
		return pathStats
	end,
	zones = function(): { Zone }
		return zones
	end,
	projectiles = function(): { Projectile }
		return projectiles
	end,
	templates = templates,
	folder = function(): Folder
		ensureFolders()
		return folder
	end,
	zoneFolder = function(): Folder
		ensureFolders()
		return zoneFolder
	end,
	targets = targets,
	isDowned = isDowned,
	rootOf = rootOf,
	torsoOf = torsoOf,
	headOf = headOf,
	flatDist = flatDist,
	flatUnit = flatUnit,
	groundAt = groundAt,
	raycast = raycast,
	lineOfSight = lineOfSight,
	clearWalk = clearWalk,
	computePath = computePath,
	hiddenFromPlayers = hiddenFromPlayers,
	chooseSpawn = chooseSpawn,
	fallbackPoints = fallbackPoints,
	spawnEntry = spawnEntry,
	register = register,
	removeEntry = removeEntry,
	die = die,
	corpse = corpse,
	hurt = hurt,
	setRooted = setRooted,
	addGas = addGas,
	fx = fx,
	fxTo = fxTo,
	sfx = sfx,
	playRole = playRole,
	playAnimNamed = playAnimNamed,
	resolveAnim = resolveAnim,
	setTelegraph = setTelegraph,
	setAnimState = setAnimState,
	stopMoving = stopMoving,
	face = face,
	steer = steer,
	chase = chase,
	busy = busy,
	cancelAction = cancelAction,
	applyStun = applyStun,
	addZone = addZone,
	removeZone = removeZone,
	launch = launch,
	gasCloud = gasCloud,
	think = think,
	retarget = retarget,
	checkStuck = checkStuck,
	relocate = relocate,
	updateLinks = updateLinks,
	-- Starts a special right away (tests): "Scream", "Spit", "Tether", "Lunge", "Slam", "Grab",
	-- "Melee", "Fling", "Blink".
	startSpecial = function(model: Model, name: string, target: Model): boolean
		local entry = byModel[model]
		if not entry or entry.Dead then
			return false
		end
		local t = now()
		entry.Target = target
		if name == "Scream" then
			startScream(entry, t)
		elseif name == "Spit" then
			startSpit(entry, target, t)
		elseif name == "Tether" then
			startTether(entry, target, t)
		elseif name == "Lunge" then
			startLunge(entry, target, t)
		elseif name == "Slam" then
			startSlam(entry, target, t)
		elseif name == "Grab" then
			startGrab(entry, target, t)
		elseif name == "Melee" then
			meleeAttack(entry, target, t)
		elseif name == "Fling" then
			fling(entry)
		elseif name == "Blink" then
			return blink(entry, target, t)
		else
			return false
		end
		return true
	end,
	slam = slam,
	covered = covered,
}

return InfectedService
