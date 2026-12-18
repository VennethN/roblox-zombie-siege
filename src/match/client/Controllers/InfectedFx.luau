-- What the Hollow and the bosses look and sound like on this client (docs/CODE_CONTRACT.md,
-- docs/FANTASY.md), driven by the attributes InfectedService and BossService set and by the InfectedFx
-- remote. Names shown to players are the kinds' DisplayNames (Enemies.titleName): the boss's title card
-- when it appears (the run director's banners name the Pale Knight). The dragon Cindermaw is posed by
-- DragonFx (started here);
-- its breath, burning ground, fireballs, dive marks and landings are drawn here.
--   * wind-ups (Telegraph / TelegraphEnds / TelegraphRadius): a glow and a light on the infected, and a
--     ground ring that fills as the wind-up runs out (Brute slam, Howler scream, boss stomp)
--   * Binder tethers (Tether = character name) and Leech links (LinkedBy = the Leech's Id) as beams
--   * Marked infected outlined, shrouded infected (Shrouded) fading in only near the camera
--   * boss shrouds (Shroud), pustules (Pustule), zones in workspace.InfectedZones (acid pools, gas
--     clouds, geysers, root traps, stomp shockwaves) and the bosses' homing orbs
--   * one-shot effects from the remote (spit globs, bursts, screams, slams, boss cones, ...), with blur
--     and distortion for the local player when a scream hits them, and camera shake near big impacts
--   * the infected's voices: groans round the camera, attack and special sounds, deaths, loops
-- Locomotion animations are the AnimationController's (WalkAnim / IdleAnim attributes).
-- Sounds are cue names from docs/AUDIO.md (Shared/Config/Enemies lists each kind's).
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared:WaitForChild("Config"):WaitForChild("Enemies"))
local EffectsController = require(script.Parent:WaitForChild("EffectsController"))

local UIKit: any = nil
do
	local ui = Shared:FindFirstChild("UI")
	local module = ui and ui:FindFirstChild("UIKit")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			UIKit = result
		end
	end
end

local Sounds: any = nil
do
	local module = Shared:FindFirstChild("Sounds")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			Sounds = result
		end
	end
end

local LocalPlayer = Players.LocalPlayer

local InfectedFx = {}

local rng = Random.new()
local fxFolder: Folder
local started = false

local TELEGRAPH_COLOURS = {
	Slam = Color3.fromRGB(255, 130, 40),
	Lunge = Color3.fromRGB(255, 35, 35),
	Scream = Color3.fromRGB(255, 215, 160),
	Grab = Color3.fromRGB(110, 255, 225),
	Spit = Color3.fromRGB(170, 255, 80),
	Tether = Color3.fromRGB(190, 120, 255),
	Cone = Color3.fromRGB(255, 175, 70),
	Homing = Color3.fromRGB(150, 255, 210),
	Stomp = Color3.fromRGB(255, 205, 130),
	Geyser = Color3.fromRGB(130, 220, 255),
	Traps = Color3.fromRGB(205, 160, 255),
	Dive = Color3.fromRGB(255, 120, 50),
}
local RINGED = { Slam = true, Scream = true, Stomp = true }

local FLAVOUR_COLOURS = {
	Bile = Color3.fromRGB(170, 210, 80),
	Brine = Color3.fromRGB(120, 220, 200),
	Belly = Color3.fromRGB(160, 200, 190),
	Spout = Color3.fromRGB(150, 220, 230),
	Kelp = Color3.fromRGB(90, 170, 90),
	Frost = Color3.fromRGB(190, 230, 255),
	Shard = Color3.fromRGB(170, 220, 255),
	Quake = Color3.fromRGB(210, 225, 240),
	Steam = Color3.fromRGB(235, 235, 235),
	Clamp = Color3.fromRGB(170, 210, 255),
	Spores = Color3.fromRGB(200, 230, 110),
	Seed = Color3.fromRGB(225, 205, 120),
	Roots = Color3.fromRGB(170, 140, 90),
	Spore = Color3.fromRGB(210, 240, 120),
	Fire = Color3.fromRGB(255, 136, 48),
	Landing = Color3.fromRGB(150, 122, 98),
	Dive = Color3.fromRGB(255, 120, 50),
}
local ACID = Color3.fromRGB(150, 225, 60)
local FIRE = Color3.fromRGB(255, 136, 48)
local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local GAS = Color3.fromRGB(175, 195, 95)
local TETHER = Color3.fromRGB(185, 110, 255)
local LINK = Color3.fromRGB(110, 255, 230)
local MARK = Color3.fromRGB(255, 170, 60)

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local function now(): number
	return workspace:GetServerTimeNow()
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

local function cameraPosition(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function myRoot(): BasePart?
	return rootOf(LocalPlayer.Character)
end

local function colourOf(flavour: any, default: Color3): Color3
	return (typeof(flavour) == "string" and FLAVOUR_COLOURS[flavour]) or default
end

---------------------------------------------------------------------------------------------------
-- Building blocks

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

local function refreshParams()
	local exclude: { Instance } = { fxFolder }
	for _, name in { "Infected", "InfectedZones" } do
		local found = workspace:FindFirstChild(name)
		if found then
			table.insert(exclude, found)
		end
	end
	if workspace.CurrentCamera then
		table.insert(exclude, workspace.CurrentCamera)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	groundParams.FilterDescendantsInstances = exclude
end

local function groundAt(position: Vector3): Vector3
	local result = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), groundParams)
	if result then
		return result.Position
	end
	return position
end

local function effectPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = fxFolder
	return part
end

local function fadeOut(inst: Instance, duration: number, goal: { [string]: any }?)
	local properties = goal or { Transparency = 1 }
	local ok = pcall(function()
		TweenService:Create(inst, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), properties):Play()
	end)
	if not ok and inst:IsA("BasePart") then
		inst.Transparency = 1
	end
	Debris:AddItem(inst, duration + 0.1)
end

-- A flat disc lying on the ground.
local function disc(center: Vector3, radius: number, colour: Color3, transparency: number, height: number?): Part
	local h = height or 0.12
	return effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, math.max(0.1, radius * 2), math.max(0.1, radius * 2)),
		CFrame = CFrame.new(center + Vector3.new(0, h / 2 + 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = colour,
		Transparency = transparency,
	})
end

local function setDisc(part: BasePart, center: Vector3, radius: number)
	local h = part.Size.X
	part.Size = Vector3.new(h, math.max(0.1, radius * 2), math.max(0.1, radius * 2))
	part.CFrame = CFrame.new(center + Vector3.new(0, h / 2 + 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
end

type Ring = { Model: Model, Parts: { BasePart }, Height: number, Thickness: number }

-- A ring of thin segments lying on the ground.
local function makeRing(colour: Color3, segments: number, thickness: number, height: number, transparency: number?): Ring
	local model = Instance.new("Model")
	model.Name = "Ring"
	local parts = {}
	for i = 1, segments do
		local part = effectPart({ Color = colour, Transparency = transparency or 0.25, Size = Vector3.new(1, height, thickness) })
		part.Parent = model
		parts[i] = part
	end
	model.Parent = fxFolder
	return { Model = model, Parts = parts, Height = height, Thickness = thickness }
end

-- Places a ring round `center`; with `direction` and `arc` (radians) only that arc of it.
local function placeRing(ring: Ring, center: Vector3, radius: number, direction: Vector3?, arc: number?)
	local parts = ring.Parts
	local n = #parts
	local span = arc or math.pi * 2
	local base = 0
	if direction and arc then
		base = math.atan2(direction.Z, direction.X) - arc / 2
	end
	local segment = math.max(0.1, span * radius / n * 1.08)
	for i, part in parts do
		local a = base + (i - 0.5) / n * span
		local position = center + Vector3.new(math.cos(a) * radius, ring.Height / 2 + 0.05, math.sin(a) * radius)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		part.Size = Vector3.new(segment, ring.Height, ring.Thickness)
		part.CFrame = CFrame.fromMatrix(position, tangent, Vector3.yAxis)
	end
end

local function setRingTransparency(ring: Ring, transparency: number)
	for _, part in ring.Parts do
		part.Transparency = transparency
	end
end

local function burstParticles(position: Vector3, colour: Color3, count: number, speed: number, size: number?, texture: string?)
	local holder = effectPart({ Size = Vector3.one * 0.2, Transparency = 1, CFrame = CFrame.new(position) })
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colour)
	emitter.LightEmission = 0.6
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size or 0.5), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.4, 0.9)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.Rate = 0
	if texture then
		emitter.Texture = texture
	end
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 1.5)
end

local function flash(position: Vector3, colour: Color3, range: number, brightness: number, duration: number)
	local holder = effectPart({ Size = Vector3.one * 0.2, Transparency = 1, CFrame = CFrame.new(position) })
	local light = Instance.new("PointLight")
	light.Color = colour
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = holder
	fadeOut(light, duration, { Brightness = 0 })
	Debris:AddItem(holder, duration + 0.2)
end

-- Plays a cue once at a position or on a part (3D), or in your ears (nil).
local function playCue(cue: string?, at: (Vector3 | BasePart)?, volume: number?, pitch: number?): Sound?
	if not cue or not Sounds or not Sounds.has or not Sounds.has(cue) then
		return nil
	end
	local sound = Instance.new("Sound")
	if not Sounds.apply(sound, cue, volume) then
		sound:Destroy()
		return nil
	end
	sound.PlaybackSpeed *= pitch or 1
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 260
	local length = if sound.PlaybackRegionsEnabled then sound.PlaybackRegion.Max - sound.PlaybackRegion.Min else 3
	local lifetime = length / math.max(0.1, sound.PlaybackSpeed) + 0.3
	if typeof(at) == "Vector3" then
		local holder = effectPart({ Size = Vector3.one * 0.1, Transparency = 1, CFrame = CFrame.new(at) })
		sound.Parent = holder
		Debris:AddItem(holder, lifetime)
	elseif typeof(at) == "Instance" then
		sound.Parent = at
		Debris:AddItem(sound, lifetime)
	else
		sound.Parent = workspace.CurrentCamera
		Debris:AddItem(sound, lifetime)
	end
	sound:Play()
	return sound
end

-- A looping cue on a part (stopped by destroying the returned Sound).
local function loopCue(cue: string?, part: BasePart, volume: number?, maxDistance: number?): Sound?
	if not cue or not Sounds or not Sounds.has or not Sounds.has(cue) then
		return nil
	end
	local sound = Instance.new("Sound")
	if not Sounds.apply(sound, cue, volume) then
		sound:Destroy()
		return nil
	end
	sound.Looped = true
	if sound.PlaybackRegionsEnabled then
		sound.LoopRegion = sound.PlaybackRegion
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = maxDistance or 120
	sound.Parent = part
	sound:Play()
	return sound
end

local function kindCfg(model: Instance): any
	local kind = model:GetAttribute("Kind")
	local cfg = if typeof(kind) == "string" then Enemies[kind] else nil
	return if typeof(cfg) == "table" then cfg else nil
end

---------------------------------------------------------------------------------------------------
-- Camera shake and the local player's screen

local shakeAmount = 0
-- The core's camera shake (EffectsController.shake feeds the first-person camera's spring); without
-- it, a small shake of our own is applied after the camera.
local externalShake: ((number) -> ())? = nil
local EXTERNAL_SHAKE_SCALE = 0.12

local function shake(amount: number)
	if externalShake then
		pcall(externalShake, amount * EXTERNAL_SHAKE_SCALE)
		return
	end
	shakeAmount = math.min(2, shakeAmount + amount)
end

local function shakeFrom(position: Vector3, strength: number, range: number)
	local d = (cameraPosition() - position).Magnitude
	if d < range then
		shake(strength * (1 - d / range))
	end
end

local blur: BlurEffect
local tint: ColorCorrectionEffect

local function screamHit(strength: number, duration: number)
	strength = math.clamp(strength, 0.2, 1)
	blur.Size = 6 + 16 * strength
	tint.Saturation = -0.5 * strength
	tint.Contrast = 0.15 * strength
	tint.TintColor = Color3.fromRGB(255, 225, 235)
	TweenService:Create(blur, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = 0 }):Play()
	TweenService:Create(tint, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Saturation = 0,
		Contrast = 0,
		TintColor = Color3.new(1, 1, 1),
	}):Play()
	shake(0.6 * strength)
end

---------------------------------------------------------------------------------------------------
-- Updaters run every frame until they return false

local updaters: { (dt: number, t: number) -> boolean } = {}

local function addUpdater(fn: (dt: number, t: number) -> boolean)
	table.insert(updaters, fn)
end

---------------------------------------------------------------------------------------------------
-- Per-infected watchers

type Watch = {
	Model: Model,
	Cfg: any,
	Connections: { RBXScriptConnection },
	Tele: { Instance }?,
	TeleInfo: { [string]: any }?,
	TetherParts: { Instance }?,
	TetherTarget: Model?,
	LinkParts: { Instance }?,
	MarkHighlight: Highlight?,
	ShroudParts: { Instance }?,
	PustuleParts: { Instance }?,
	Loop: Sound?,
	Shrouded: boolean,
	FadeAlpha: number,
	Id: number?,
	Dead: boolean,
	Ashed: boolean?,
}

local watched: { [Model]: Watch } = {}
local byId: { [number]: Model } = {}

local function destroyAll(list: { Instance }?)
	for _, inst in list or {} do
		inst:Destroy()
	end
end

local function clearTelegraph(w: Watch)
	destroyAll(w.Tele)
	w.Tele = nil
	w.TeleInfo = nil
end

local function showTelegraph(w: Watch)
	clearTelegraph(w)
	local model = w.Model
	local name = model:GetAttribute("Telegraph")
	if typeof(name) ~= "string" or w.Dead then
		return
	end
	local ends = model:GetAttribute("TelegraphEnds")
	local radius = model:GetAttribute("TelegraphRadius")
	local colour = TELEGRAPH_COLOURS[name] or Color3.fromRGB(255, 160, 80)
	local parts: { Instance } = {}
	local highlight = Instance.new("Highlight")
	highlight.FillColor = colour
	highlight.OutlineColor = colour
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = fxFolder
	table.insert(parts, highlight)
	local anchor = model:FindFirstChild("Head") or rootOf(model)
	local light: PointLight? = nil
	if anchor and anchor:IsA("BasePart") then
		local made = Instance.new("PointLight")
		made.Color = colour
		made.Range = 10 + (if typeof(radius) == "number" then math.min(radius, 30) * 0.4 else 0)
		made.Brightness = 2.5
		made.Shadows = false
		made.Parent = anchor
		table.insert(parts, made)
		light = made
	end
	local info: { [string]: any } = {
		Name = name,
		Ends = if typeof(ends) == "number" then ends else now() + 1,
		Colour = colour,
		Highlight = highlight,
		Light = light,
	}
	info.Duration = math.max(0.05, info.Ends - now())
	local root = rootOf(model)
	if RINGED[name] and typeof(radius) == "number" and root then
		local scale = model:GetScale()
		local center = groundAt(root.Position - Vector3.new(0, 1.5 * scale, 0))
		local outline = makeRing(colour, math.clamp(math.floor(radius * 2.5), 24, 64), 0.35, 0.25, 0.2)
		placeRing(outline, center, radius)
		local fill = disc(center, 0.1, colour, 0.7)
		table.insert(parts, outline.Model)
		table.insert(parts, fill)
		info.Fill = fill
		info.Center = center
		info.Radius = radius
	end
	w.Tele = parts
	w.TeleInfo = info
end

local function updateTelegraph(w: Watch, t: number)
	local info = w.TeleInfo
	if not info then
		return
	end
	local remaining = info.Ends - now()
	if remaining < -1 then
		clearTelegraph(w)
		return
	end
	local progress = math.clamp(1 - remaining / info.Duration, 0, 1)
	local pulse = 0.5 + 0.5 * math.sin(t * (6 + 14 * progress))
	if info.Name == "Lunge" then
		-- The red flash: a hard flicker.
		pulse = if math.sin(t * 40) > 0 then 1 else 0.2
	end
	info.Highlight.FillTransparency = 0.8 - 0.55 * pulse * (0.4 + 0.6 * progress)
	if info.Light then
		info.Light.Brightness = 1.5 + 3 * pulse * progress
	end
	if info.Fill then
		setDisc(info.Fill, info.Center, info.Radius * progress)
		info.Fill.Transparency = 0.75 - 0.25 * progress
	end
end

local function characterNamed(name: string): Model?
	local player = Players:FindFirstChild(name)
	if player and player:IsA("Player") and player.Character then
		return player.Character
	end
	for _, child in workspace:GetChildren() do
		if child.Name == name and child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
			return child
		end
		if child:IsA("Folder") and child.Name ~= "Infected" then
			local found = child:FindFirstChild(name)
			if found and found:IsA("Model") and found:FindFirstChildOfClass("Humanoid") then
				return found
			end
		end
	end
	return nil
end

local function beamBetween(fromPart: BasePart, toPart: BasePart, colour: Color3, width: number, transparency: number): { Instance }
	local a0 = Instance.new("Attachment")
	a0.Name = "InfectedFxBeam"
	a0.Parent = fromPart
	local a1 = Instance.new("Attachment")
	a1.Name = "InfectedFxBeam"
	a1.Parent = toPart
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(colour)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = width
	beam.Width1 = width * 0.6
	beam.Segments = 12
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new(transparency)
	beam.Parent = a0
	return { beam, a0, a1 }
end

local tintedByTether = false

local function clearTether(w: Watch)
	destroyAll(w.TetherParts)
	w.TetherParts = nil
	if w.TetherTarget and w.TetherTarget == LocalPlayer.Character and tintedByTether then
		tintedByTether = false
		TweenService:Create(tint, TweenInfo.new(0.3), { TintColor = Color3.new(1, 1, 1) }):Play()
	end
	w.TetherTarget = nil
end

local function showTether(w: Watch)
	clearTether(w)
	local name = w.Model:GetAttribute("Tether")
	if typeof(name) ~= "string" or w.Dead then
		return
	end
	local target = characterNamed(name)
	if not target then
		return
	end
	local fromPart = w.Model:FindFirstChild("RightHand") or w.Model:FindFirstChild("UpperTorso") or rootOf(w.Model)
	local toPart = target:FindFirstChild("UpperTorso") or target:FindFirstChild("Torso") or rootOf(target)
	if not (fromPart and fromPart:IsA("BasePart") and toPart and toPart:IsA("BasePart")) then
		return
	end
	local parts = beamBetween(fromPart, toPart, TETHER, 0.4, 0.05)
	local beam = parts[1] :: Beam
	beam.CurveSize0 = 1.5
	beam.CurveSize1 = -1.5
	w.TetherParts = parts
	w.TetherTarget = target
	if target == LocalPlayer.Character then
		tintedByTether = true
		TweenService:Create(tint, TweenInfo.new(0.3), { TintColor = Color3.fromRGB(235, 215, 255) }):Play()
	end
	addUpdater(function(_dt, t)
		if w.TetherParts ~= parts or not beam.Parent then
			return false
		end
		local pulse = 0.5 + 0.5 * math.sin(t * 16)
		beam.Width0 = 0.3 + 0.25 * pulse
		beam.Width1 = 0.2 + 0.15 * pulse
		return true
	end)
end

local function clearLink(w: Watch)
	destroyAll(w.LinkParts)
	w.LinkParts = nil
end

local function showLink(w: Watch)
	clearLink(w)
	local id = w.Model:GetAttribute("LinkedBy")
	if typeof(id) ~= "number" or w.Dead then
		return
	end
	local leech = byId[id]
	if not leech or not leech.Parent then
		return
	end
	local fromPart = leech:FindFirstChild("UpperTorso") or rootOf(leech)
	local toPart = w.Model:FindFirstChild("UpperTorso") or rootOf(w.Model)
	if not (fromPart and fromPart:IsA("BasePart") and toPart and toPart:IsA("BasePart")) then
		return
	end
	local parts = beamBetween(fromPart, toPart, LINK, 0.18, 0.35)
	local beam = parts[1] :: Beam
	beam.CurveSize0 = 2
	beam.CurveSize1 = 2
	w.LinkParts = parts
end

local function refreshLinksTo(id: number)
	for _, w in watched do
		if w.Model:GetAttribute("LinkedBy") == id then
			showLink(w)
		end
	end
end

-- Roblox draws at most 31 Highlights at once, and wind-ups, shrouds and pustules need theirs: marks
-- (a Scout's flare can mark a whole crowd) get at most this many; the rest show as slots free up.
local MAX_MARKS = 14
local markCount = 0

local function dropMark(w: Watch)
	if w.MarkHighlight then
		w.MarkHighlight:Destroy()
		w.MarkHighlight = nil
		markCount = math.max(0, markCount - 1)
	end
end

local function showMark(w: Watch)
	local untilTime = w.Model:GetAttribute("Marked")
	if typeof(untilTime) ~= "number" or untilTime <= now() or w.Dead then
		dropMark(w)
		return
	end
	if not w.MarkHighlight and markCount < MAX_MARKS then
		markCount += 1
		local highlight = Instance.new("Highlight")
		highlight.FillTransparency = 1
		highlight.OutlineColor = MARK
		highlight.OutlineTransparency = 0
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Adornee = w.Model
		highlight.Parent = fxFolder
		w.MarkHighlight = highlight
	end
end

local function clearShroud(w: Watch)
	destroyAll(w.ShroudParts)
	w.ShroudParts = nil
end

local function showShroud(w: Watch)
	clearShroud(w)
	if not w.Model:GetAttribute("Shroud") or w.Dead then
		return
	end
	local root = rootOf(w.Model)
	if not root then
		return
	end
	local cfg = w.Cfg
	local colour = (cfg and cfg.Glow) or Color3.fromRGB(200, 255, 160)
	if cfg and cfg.Dragon then
		-- Cindermaw's shroud is height: it climbs out of reach. Only an ember outline marks it.
		local outline = Instance.new("Highlight")
		outline.FillTransparency = 1
		outline.OutlineColor = colour
		outline.OutlineTransparency = 0.35
		outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		outline.Adornee = w.Model
		outline.Parent = fxFolder
		w.ShroudParts = { outline }
		return
	end
	local _, size = w.Model:GetBoundingBox()
	local diameter = math.max(size.X, size.Y, size.Z) * 1.15
	local sphere = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * diameter,
		Material = Enum.Material.ForceField,
		Color = colour,
		Transparency = 0,
		CFrame = root.CFrame,
	})
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(20, 20, 26)
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = colour
	highlight.OutlineTransparency = 0.2
	highlight.Adornee = w.Model
	highlight.Parent = fxFolder
	local parts: { Instance } = { sphere, highlight }
	w.ShroudParts = parts
	addUpdater(function(_dt, t)
		if w.ShroudParts ~= parts or not sphere.Parent or not root.Parent then
			return false
		end
		sphere.CFrame = root.CFrame * CFrame.Angles(0, t * 0.6, 0)
		highlight.OutlineTransparency = 0.2 + 0.25 * math.sin(t * 3)
		return true
	end)
end

local function showPustule(w: Watch)
	destroyAll(w.PustuleParts)
	w.PustuleParts = nil
	if not w.Model:GetAttribute("Pustule") or w.Dead then
		return
	end
	local root = rootOf(w.Model)
	local glowColour = Color3.fromRGB(225, 255, 140)
	for _, part in w.Model:GetDescendants() do
		if part:IsA("BasePart") and string.find(part.Name, "Glow") then
			glowColour = part.Color
			break
		end
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = glowColour
	highlight.OutlineColor = glowColour
	highlight.FillTransparency = 0.7
	highlight.OutlineTransparency = 0.3
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = w.Model
	highlight.Parent = fxFolder
	local parts: { Instance } = { highlight }
	local base = groundAt(if root then root.Position else w.Model:GetPivot().Position)
	local ring = makeRing(glowColour, 20, 0.25, 0.15, 0.4)
	placeRing(ring, base, 3.2)
	table.insert(parts, ring.Model)
	w.PustuleParts = parts
	local light = root and root:FindFirstChildOfClass("PointLight")
	addUpdater(function(_dt, t)
		if w.PustuleParts ~= parts or not highlight.Parent then
			return false
		end
		local pulse = 0.5 + 0.5 * math.sin(t * 4)
		highlight.FillTransparency = 0.8 - 0.35 * pulse
		if light then
			light.Brightness = 1 + 1.5 * pulse
		end
		return true
	end)
end

local function setFade(w: Watch, alpha: number)
	if math.abs(alpha - w.FadeAlpha) < 0.02 then
		return
	end
	w.FadeAlpha = alpha
	for _, inst in w.Model:GetDescendants() do
		if inst:IsA("BasePart") or inst:IsA("Decal") then
			inst.LocalTransparencyModifier = alpha
		elseif inst:IsA("SurfaceGui") then
			-- The eyes show up first as it closes in.
			inst.Enabled = alpha < 0.75
		end
	end
end

local function cleanup(model: Model)
	local w = watched[model]
	if not w then
		return
	end
	watched[model] = nil
	for _, connection in w.Connections do
		connection:Disconnect()
	end
	clearTelegraph(w)
	clearTether(w)
	clearLink(w)
	clearShroud(w)
	destroyAll(w.PustuleParts)
	w.PustuleParts = nil
	dropMark(w)
	if w.Loop then
		w.Loop:Destroy()
	end
	if w.Id and byId[w.Id] == model then
		byId[w.Id] = nil
	end
end

-- The fall, drawn here every frame where the server stepping it was choppy: the body tips over round
-- its feet (fast at the end, like a weight going), lies a moment, then crumbles to ash and sinks. The
-- server sets DeathSide, DeathTilt and DeathFeet before Dead and removes the body 1.6 s after; bodies
-- with their own end (the dragon, bursting kinds) have no DeathTilt and are left alone.
local FALL_TIME = 0.34
local SINK_START = 0.8
local SINK_TIME = 0.55

local function topple(w: Watch)
	local model = w.Model
	local tilt = model:GetAttribute("DeathTilt")
	local root = rootOf(model)
	if typeof(tilt) ~= "number" or not root then
		return
	end
	local sideValue = model:GetAttribute("DeathSide")
	local side = if typeof(sideValue) == "number" then sideValue else 1
	local feetValue = model:GetAttribute("DeathFeet")
	local start = model:GetPivot()
	local _, size = model:GetBoundingBox()
	local standing = if typeof(feetValue) == "number" then feetValue else size.Y * 0.5
	local feet = CFrame.new(start.Position - Vector3.new(0, standing, 0)) * start.Rotation
	local offset = feet:ToObjectSpace(start)
	local sink = math.clamp(size.Y * 0.22, 0.6, 2.5)
	local fades: { any } = {}
	for _, inst in model:GetDescendants() do
		if (inst:IsA("BasePart") and inst.Name ~= "HumanoidRootPart") or inst:IsA("Decal") then
			table.insert(fades, inst)
		end
	end
	EffectsController.burst("Essence", root.Position, 8)
	local began = os.clock()
	local landed = false
	addUpdater(function()
		if not model.Parent then
			return false
		end
		local age = os.clock() - began
		local fall = math.min(1, age / FALL_TIME)
		fall *= fall
		local down = math.clamp((age - SINK_START) / SINK_TIME, 0, 1)
		model:PivotTo(feet * CFrame.Angles(tilt * fall, 0, side * 0.15 * fall) * offset - Vector3.new(0, sink * down, 0))
		if not landed and fall >= 1 then
			-- It hits the ground: a puff of ash where it lands.
			landed = true
			local body = feet * CFrame.Angles(tilt, 0, side * 0.15) * offset
			EffectsController.burst("Essence", body.Position - Vector3.new(0, standing * 0.5, 0), 6)
		end
		if down > 0 then
			if not w.Ashed then
				-- It crumbles: ash and a few embers going up out of it.
				w.Ashed = true
				local body = model:GetPivot().Position
				EffectsController.burst("Essence", body, 12, Vector3.yAxis)
				EffectsController.burst("Embers", body, 5, Vector3.yAxis)
			end
			for _, inst in fades do
				inst.LocalTransparencyModifier = down
			end
		end
		return age < SINK_START + SINK_TIME + 0.1
	end)
end

local function onDead(w: Watch)
	if w.Dead then
		return
	end
	w.Dead = true
	clearTelegraph(w)
	clearTether(w)
	clearLink(w)
	clearShroud(w)
	dropMark(w)
	if w.Loop then
		w.Loop:Destroy()
		w.Loop = nil
	end
	local cfg = w.Cfg
	local root = rootOf(w.Model)
	if cfg and root and not cfg.Burst and not w.Model:GetAttribute("Pustule") then
		playCue(cfg.Sounds and cfg.Sounds.Death, root.Position, 1, cfg.Pitch)
	end
	if w.Shrouded then
		setFade(w, 0)
	end
	topple(w)
end

local function onAttribute(w: Watch, attribute: string)
	local model = w.Model
	if attribute == "Telegraph" or attribute == "TelegraphEnds" or attribute == "TelegraphRadius" then
		local current = w.TeleInfo
		local name = model:GetAttribute("Telegraph")
		if attribute == "Telegraph" or not current or current.Name ~= name then
			showTelegraph(w)
		else
			local ends = model:GetAttribute("TelegraphEnds")
			if typeof(ends) == "number" then
				current.Ends = ends
				current.Duration = math.max(0.05, ends - now())
			end
		end
	elseif attribute == "Tether" then
		showTether(w)
	elseif attribute == "LinkedBy" or attribute == "Linked" then
		showLink(w)
	elseif attribute == "Marked" then
		showMark(w)
	elseif attribute == "Shroud" then
		showShroud(w)
	elseif attribute == "Pustule" then
		showPustule(w)
	elseif attribute == "Shrouded" then
		w.Shrouded = model:GetAttribute("Shrouded") == true
		if not w.Shrouded then
			setFade(w, 0)
		end
	elseif attribute == "Dead" then
		if model:GetAttribute("Dead") then
			onDead(w)
		end
	elseif attribute == "Id" then
		local id = model:GetAttribute("Id")
		if typeof(id) == "number" then
			w.Id = id
			byId[id] = model
			refreshLinksTo(id)
		end
	elseif attribute == "Kind" then
		w.Cfg = kindCfg(model)
	end
end

local function watch(model: Instance)
	if not model:IsA("Model") or watched[model] or not model.Parent then
		return
	end
	local w: Watch = {
		Model = model,
		Cfg = kindCfg(model),
		Connections = {},
		Shrouded = model:GetAttribute("Shrouded") == true,
		FadeAlpha = 0,
		Dead = false,
	}
	watched[model] = w
	table.insert(
		w.Connections,
		model.AttributeChanged:Connect(function(attribute)
			onAttribute(w, attribute)
		end)
	)
	table.insert(
		w.Connections,
		model.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				cleanup(model)
			end
		end)
	)
	for _, attribute in { "Id", "Telegraph", "Tether", "LinkedBy", "Marked", "Shroud", "Pustule", "Dead" } do
		if model:GetAttribute(attribute) ~= nil then
			onAttribute(w, attribute)
		end
	end
	-- Loops (the Stalker's drone, the Leech's hum).
	local cfg = w.Cfg
	local root = rootOf(model)
	if cfg and root and cfg.Sounds and cfg.Sounds.Loop and not w.Dead then
		w.Loop = loopCue(cfg.Sounds.Loop, root, 1, if cfg.Unkillable then 160 else 90)
	end
end

---------------------------------------------------------------------------------------------------
-- Zones in workspace.InfectedZones

local function zoneTimes(marker: Instance): (number, number)
	local ends = marker:GetAttribute("Ends")
	local startedAt = marker:GetAttribute("Started")
	local t = now()
	return if typeof(startedAt) == "number" then startedAt else t, if typeof(ends) == "number" then ends else t + 5
end

local function softEmitter(parent: Instance, colour: Color3, rate: number, size: number, lifetime: number, speed: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SMOKE_TEXTURE
	emitter.Color = ColorSequence.new(colour)
	emitter.LightEmission = 0.2
	emitter.LightInfluence = 0.6
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.6), NumberSequenceKeypoint.new(1, size) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.55), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(lifetime * 0.7, lifetime)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.RotSpeed = NumberRange.new(-30, 30)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Parent = parent
	return emitter
end

-- Burning ground (the dragon's breath and fireballs): flames, smoke, embers and a flickering light.
local function fireZone(marker: BasePart)
	local radius = marker:GetAttribute("Radius") or 4.5
	local _, ends = zoneTimes(marker)
	local center = groundAt(marker.Position)
	local scorch = disc(center, radius * 0.9, Color3.fromRGB(34, 26, 22), 0.25, 0.08)
	scorch.Material = Enum.Material.Basalt
	local holder = effectPart({ Size = Vector3.new(radius * 1.4, 0.4, radius * 1.4), CFrame = CFrame.new(center + Vector3.new(0, 0.4, 0)), Transparency = 1 })
	local flames = Instance.new("ParticleEmitter")
	flames.Texture = FIRE_TEXTURE
	flames.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 226, 150)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 50)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 50, 30)),
	})
	flames.LightEmission = 1
	flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0.2) })
	flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	flames.Lifetime = NumberRange.new(0.5, 0.9)
	flames.Rate = 14 + radius * 5
	flames.Speed = NumberRange.new(3, 7)
	flames.SpreadAngle = Vector2.new(10, 10)
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Acceleration = Vector3.new(0, 4, 0)
	flames.Parent = holder
	local smoke = softEmitter(holder, Color3.fromRGB(58, 50, 46), 4 + radius, radius * 0.9, 2.2, 3)
	smoke.EmissionDirection = Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = radius * 3
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = holder
	local sound = loopCue("Fire_Loop", holder, 0.7, 60)
	addUpdater(function(_dt, t)
		if now() < ends - 0.5 and marker.Parent then
			light.Brightness = 1.3 + 0.5 * math.noise(t * 4, center.X)
			return true
		end
		flames.Enabled = false
		smoke.Enabled = false
		if sound then
			sound:Destroy()
		end
		fadeOut(light, 0.6, { Brightness = 0 })
		fadeOut(scorch, 2.5)
		Debris:AddItem(holder, 2.5)
		return false
	end)
end

local function acidZone(marker: BasePart)
	if marker:GetAttribute("Flavour") == "Fire" then
		fireZone(marker)
		return
	end
	local radius = marker:GetAttribute("Radius") or 7
	local _, ends = zoneTimes(marker)
	local center = groundAt(marker.Position)
	local pool = disc(center, 0.5, ACID, 0.45, 0.15)
	TweenService:Create(pool, TweenInfo.new(0.3), { Size = Vector3.new(0.15, radius * 2, radius * 2) }):Play()
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(ACID)
	emitter.LightEmission = 0.7
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Rate = 18 + radius * 3
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.EmissionDirection = Enum.NormalId.Right -- the cylinder's axis points up
	emitter.Parent = pool
	local light = Instance.new("PointLight")
	light.Color = ACID
	light.Range = radius * 2
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = pool
	local sound = loopCue("Acid_Loop", pool, 0.9, 70)
	addUpdater(function()
		if now() < ends - 0.6 and marker.Parent then
			return true
		end
		emitter.Enabled = false
		if sound then
			sound:Destroy()
		end
		fadeOut(pool, 0.6)
		return false
	end)
end

local function gasZone(marker: BasePart)
	local radius = marker:GetAttribute("Radius") or 8
	local height = marker:GetAttribute("Height") or 6
	local colour = colourOf(marker:GetAttribute("Flavour"), GAS)
	local _, ends = zoneTimes(marker)
	local center = groundAt(marker.Position)
	local box = effectPart({
		Size = Vector3.new(radius * 1.6, height * 0.6, radius * 1.6),
		CFrame = CFrame.new(center + Vector3.new(0, height * 0.35, 0)),
		Transparency = 1,
	})
	local emitter = softEmitter(box, colour, 10 + radius * 1.5, radius * 0.9, 2.6, 1.2)
	local floor = disc(center, radius, colour, 0.85, 0.08)
	floor.Material = Enum.Material.SmoothPlastic
	local sound = loopCue("Gas_Loop", box, 0.8, 70)
	addUpdater(function()
		if now() < ends - 0.8 and marker.Parent then
			return true
		end
		emitter.Enabled = false
		if sound then
			sound:Destroy()
		end
		fadeOut(floor, 0.8)
		Debris:AddItem(box, 3)
		return false
	end)
end

-- Where the dragon will land: its shadow growing on the ground, a ring that pulses faster as it comes.
local function diveZone(marker: BasePart)
	local radius = marker:GetAttribute("Radius") or 8
	local landAt = marker:GetAttribute("EruptAt")
	if typeof(landAt) ~= "number" then
		landAt = now() + 2
	end
	local center = groundAt(marker.Position)
	local ring = makeRing(FIRE, 36, 0.35, 0.25, 0.2)
	placeRing(ring, center, radius)
	local shadow = disc(center, 0.5, Color3.fromRGB(12, 10, 10), 0.75, 0.06)
	shadow.Material = Enum.Material.SmoothPlastic
	local startTime = now()
	local total = math.max(0.1, landAt - startTime)
	addUpdater(function(_dt, t)
		local serverNow = now()
		if serverNow >= landAt or not marker.Parent then
			ring.Model:Destroy()
			fadeOut(shadow, 0.3)
			return false
		end
		local progress = math.clamp((serverNow - startTime) / total, 0, 1)
		setDisc(shadow, center, radius * (0.4 + 0.9 * progress))
		shadow.Transparency = 0.75 - 0.35 * progress
		setRingTransparency(ring, 0.15 + 0.45 * (0.5 + 0.5 * math.sin(t * (6 + 24 * progress))))
		return true
	end)
end

local function geyserZone(marker: BasePart)
	if marker:GetAttribute("Flavour") == "Dive" then
		diveZone(marker)
		return
	end
	local radius = marker:GetAttribute("Radius") or 5
	local colour = colourOf(marker:GetAttribute("Flavour"), Color3.fromRGB(130, 220, 255))
	local eruptAt = marker:GetAttribute("EruptAt")
	if typeof(eruptAt) ~= "number" then
		eruptAt = now() + 1.5
	end
	local center = groundAt(marker.Position)
	local ring = makeRing(colour, 28, 0.3, 0.2, 0.2)
	placeRing(ring, center, radius)
	local fill = disc(center, 0.1, colour, 0.7)
	local startTime = now()
	local total = math.max(0.1, eruptAt - startTime)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(colour)
	bubbles.LightEmission = 0.6
	bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	bubbles.Lifetime = NumberRange.new(0.3, 0.6)
	bubbles.Rate = 20
	bubbles.Speed = NumberRange.new(2, 6)
	bubbles.SpreadAngle = Vector2.new(25, 25)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.Parent = fill
	addUpdater(function(_dt, t)
		local serverNow = now()
		if serverNow < eruptAt then
			if not marker.Parent then
				ring.Model:Destroy()
				fill:Destroy()
				return false
			end
			local progress = math.clamp((serverNow - startTime) / total, 0, 1)
			setDisc(fill, center, radius * progress)
			bubbles.Rate = 20 + 80 * progress
			setRingTransparency(ring, 0.2 + 0.3 * (0.5 + 0.5 * math.sin(t * (8 + 20 * progress))))
			return true
		end
		ring.Model:Destroy()
		fill:Destroy()
		-- The column.
		local column = effectPart({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2, radius * 1.6, radius * 1.6),
			CFrame = CFrame.new(center + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = colour,
			Transparency = 0.35,
		})
		TweenService:Create(column, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(26, radius * 1.2, radius * 1.2),
			CFrame = CFrame.new(center + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}):Play()
		task.delay(0.25, function()
			fadeOut(column, 0.5)
		end)
		burstParticles(center + Vector3.new(0, 1, 0), colour, 30, 30, 0.6)
		playCue("Geyser", center, 1)
		shakeFrom(center, 0.5, 30)
		return false
	end)
end

local function trapZone(marker: BasePart)
	local radius = marker:GetAttribute("Radius") or 3.5
	local burstRadius = marker:GetAttribute("BurstRadius") or 5.5
	local colour = colourOf(marker:GetAttribute("Flavour"), Color3.fromRGB(205, 160, 255))
	local center = groundAt(marker.Position)
	local ring = makeRing(colour, 24, 0.3, 0.25, 0.6)
	placeRing(ring, center, radius)
	local core = disc(center, radius * 0.35, colour, 0.6, 0.1)
	local outer: Ring? = nil
	local function tidy()
		ring.Model:Destroy()
		core:Destroy()
		if outer then
			outer.Model:Destroy()
		end
	end
	addUpdater(function(_dt, t)
		local burstAt = marker:GetAttribute("BurstAt")
		if typeof(burstAt) == "number" then
			if not outer then
				local made = makeRing(colour, 32, 0.25, 0.2, 0.3)
				placeRing(made, center, burstRadius)
				outer = made
			end
			setRingTransparency(ring, 0.1 + 0.4 * (0.5 + 0.5 * math.sin(t * 30)))
			if now() >= burstAt then
				tidy()
				local wave = disc(center, 0.5, colour, 0.3, 0.3)
				TweenService:Create(wave, TweenInfo.new(0.25), { Size = Vector3.new(0.3, burstRadius * 2, burstRadius * 2) }):Play()
				fadeOut(wave, 0.4)
				burstParticles(center + Vector3.new(0, 0.5, 0), colour, 25, 20, 0.5)
				playCue("Trap_Burst", center, 1)
				shakeFrom(center, 0.35, 20)
				return false
			end
		elseif marker:GetAttribute("Armed") == true then
			setRingTransparency(ring, 0.15 + 0.2 * (0.5 + 0.5 * math.sin(t * 5)))
			core.Transparency = 0.35
		end
		if not marker.Parent then
			tidy()
			return false
		end
		return true
	end)
end

local function stompZone(marker: BasePart)
	local maxRadius = marker:GetAttribute("Radius") or 48
	local speed = marker:GetAttribute("Speed") or 34
	local colour = colourOf(marker:GetAttribute("Flavour"), Color3.fromRGB(255, 210, 150))
	local startedAt = zoneTimes(marker)
	local center = groundAt(marker.Position)
	local wall = makeRing(colour, 56, 0.5, 1.6, 0.25)
	local dust = makeRing(Color3.fromRGB(120, 110, 100), 28, 1.2, 0.5, 0.5)
	local passed = false
	addUpdater(function()
		local radius = (now() - startedAt) * speed
		if radius >= maxRadius then
			wall.Model:Destroy()
			dust.Model:Destroy()
			return false
		end
		placeRing(wall, center, math.max(0.5, radius))
		placeRing(dust, center, math.max(0.3, radius - 1))
		setRingTransparency(wall, 0.2 + 0.6 * radius / maxRadius)
		local mine = myRoot()
		if not passed and mine and Vector3.new(mine.Position.X - center.X, 0, mine.Position.Z - center.Z).Magnitude <= radius then
			passed = true
			shake(0.35)
		end
		return true
	end)
	shakeFrom(center, 0.8, 50)
end

local function orbVisual(orb: BasePart)
	local colour = orb.Color
	if orb:GetAttribute("Flavour") == "Fire" then
		-- A fireball: a roiling flame round the core and a smoke trail.
		local flames = Instance.new("ParticleEmitter")
		flames.Texture = FIRE_TEXTURE
		flames.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 170)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 130, 46)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 46, 30)),
		})
		flames.LightEmission = 1
		flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6), NumberSequenceKeypoint.new(1, 0.8) })
		flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		flames.Lifetime = NumberRange.new(0.25, 0.45)
		flames.Rate = 70
		flames.Speed = NumberRange.new(0.5, 2)
		flames.SpreadAngle = Vector2.new(180, 180)
		flames.RotSpeed = NumberRange.new(-200, 200)
		flames.Parent = orb
		softEmitter(orb, Color3.fromRGB(70, 60, 54), 18, 2.2, 1.2, 1)
		local light = orb:FindFirstChildOfClass("PointLight")
		if light then
			light.Range = 18
			light.Brightness = 3
		end
	end
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.5, 0)
	a0.Parent = orb
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.5, 0)
	a1.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(colour)
	trail.LightEmission = 1
	trail.Lifetime = 0.45
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	trail.FaceCamera = true
	trail.Parent = orb
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = ColorSequence.new(colour)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.3, 0.5)
	sparks.Rate = 25
	sparks.Speed = NumberRange.new(0.5, 2)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Parent = orb
end

local function watchZone(marker: Instance)
	if not marker:IsA("BasePart") then
		return
	end
	if marker:GetAttribute("Orb") then
		orbVisual(marker)
		return
	end
	local kind = marker:GetAttribute("Zone")
	if kind == "Acid" then
		acidZone(marker)
	elseif kind == "Gas" then
		gasZone(marker)
	elseif kind == "Geyser" then
		geyserZone(marker)
	elseif kind == "Trap" then
		trapZone(marker)
	elseif kind == "Stomp" then
		stompZone(marker)
	end
end

---------------------------------------------------------------------------------------------------
-- One-shot effects from the InfectedFx remote

local Effects: { [string]: (data: { [string]: any }) -> () } = {}

local function modelRoot(data: { [string]: any }): (Model?, BasePart?)
	local model = data.M
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil, nil
	end
	return model, rootOf(model)
end

function Effects.Sfx(data)
	local model, root = modelRoot(data)
	if not model or not root or typeof(data.C) ~= "string" then
		return
	end
	if (root.Position - cameraPosition()).Magnitude > 220 then
		return
	end
	local cfg = kindCfg(model)
	playCue(data.C, root, 1, cfg and cfg.Pitch or 1)
end

function Effects.Spit(data)
	local origin, velocity, gravity, maxTime = data.O, data.V, data.G, data.T
	if typeof(origin) ~= "Vector3" or typeof(velocity) ~= "Vector3" then
		return
	end
	local g = if typeof(gravity) == "number" then gravity else 70
	local limit = if typeof(maxTime) == "number" then maxTime else 3
	local glob = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, Color = ACID, CFrame = CFrame.new(origin) })
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.3, 0)
	a0.Parent = glob
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.3, 0)
	a1.Parent = glob
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(ACID)
	trail.Lifetime = 0.25
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Parent = glob
	local startClock = os.clock()
	local last = origin
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { fxFolder }
	for _, name in { "Infected", "InfectedZones" } do
		local found = workspace:FindFirstChild(name)
		if found then
			table.insert(exclude, found)
		end
	end
	params.FilterDescendantsInstances = exclude
	addUpdater(function()
		local t = os.clock() - startClock
		local position = origin + velocity * t + Vector3.new(0, -0.5 * g * t * t, 0)
		local hit = workspace:Raycast(last, position - last, params)
		if hit or t > limit then
			local at = if hit then hit.Position else position
			glob:Destroy()
			burstParticles(at, ACID, 14, 12, 0.4)
			local splat = disc(groundAt(at), 1.5, ACID, 0.4)
			fadeOut(splat, 0.8)
			return false
		end
		glob.CFrame = CFrame.new(position)
		last = position
		return true
	end)
end

function Effects.Burst(data)
	local position, radius = data.P, data.R
	if typeof(position) ~= "Vector3" then
		return
	end
	local r = if typeof(radius) == "number" then radius else 7
	local bubble = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Color = ACID, Transparency = 0.3, CFrame = CFrame.new(position + Vector3.new(0, 1.5, 0)) })
	TweenService:Create(bubble, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * r * 2 }):Play()
	fadeOut(bubble, 0.45)
	burstParticles(position + Vector3.new(0, 1.5, 0), ACID, 40, 28, 0.6)
	flash(position + Vector3.new(0, 2, 0), ACID, r * 3, 4, 0.6)
	playCue("Bloater_Burst", position, 1)
	shakeFrom(position, 0.6, r * 3)
end

function Effects.Scream(data)
	local position, radius = data.P, data.R
	if typeof(position) ~= "Vector3" then
		return
	end
	local r = if typeof(radius) == "number" then radius else 22
	local wave = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 2,
		Color = Color3.fromRGB(255, 225, 200),
		Material = Enum.Material.ForceField,
		Transparency = 0,
		CFrame = CFrame.new(position),
	})
	TweenService:Create(wave, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * r * 2 }):Play()
	fadeOut(wave, 0.6)
	local ground = groundAt(position)
	local ring = makeRing(Color3.fromRGB(255, 215, 170), 40, 0.3, 0.3, 0.3)
	local startClock = os.clock()
	addUpdater(function()
		local a = (os.clock() - startClock) / 0.45
		if a >= 1 then
			ring.Model:Destroy()
			return false
		end
		placeRing(ring, ground, math.max(0.5, r * a))
		setRingTransparency(ring, 0.3 + 0.7 * a)
		return true
	end)
	shakeFrom(position, 0.4, r * 1.6)
end

function Effects.ScreamHit(data)
	local strength = if typeof(data.S) == "number" then data.S else 0.7
	local duration = if typeof(data.T) == "number" then data.T else 4
	screamHit(strength, duration)
end

function Effects.Slam(data)
	local position, radius = data.P, data.R
	if typeof(position) ~= "Vector3" then
		return
	end
	local r = if typeof(radius) == "number" then radius else 14
	local ground = groundAt(position + Vector3.new(0, 1, 0))
	local crack = disc(ground, r * 0.4, Color3.fromRGB(255, 150, 60), 0.2, 0.12)
	TweenService:Create(crack, TweenInfo.new(0.2), { Size = Vector3.new(0.12, r * 2, r * 2) }):Play()
	fadeOut(crack, 0.5)
	local ring = makeRing(Color3.fromRGB(140, 120, 100), 40, 1.2, 1, 0.3)
	local startClock = os.clock()
	addUpdater(function()
		local a = (os.clock() - startClock) / 0.35
		if a >= 1 then
			ring.Model:Destroy()
			return false
		end
		placeRing(ring, ground, math.max(0.5, r * a))
		setRingTransparency(ring, 0.3 + 0.7 * a)
		return true
	end)
	burstParticles(ground + Vector3.new(0, 0.5, 0), Color3.fromRGB(130, 115, 100), 40, 30, 0.8, SMOKE_TEXTURE)
	flash(ground + Vector3.new(0, 2, 0), Color3.fromRGB(255, 150, 60), r * 2, 3, 0.4)
	shakeFrom(ground, 1.1, r * 3)
end

function Effects.TetherSnap(data)
	local model, root = modelRoot(data)
	local to = data.P
	if not model or not root or typeof(to) ~= "Vector3" then
		return
	end
	local from = root.Position + Vector3.new(0, 1, 0)
	for i = 1, 6 do
		burstParticles(from:Lerp(to, i / 7), TETHER, 4, 10, 0.3)
	end
end

function Effects.Fling(data)
	local position = data.P
	if typeof(position) == "Vector3" then
		burstParticles(position, Color3.fromRGB(120, 110, 100), 20, 18, 0.7, SMOKE_TEXTURE)
		if (cameraPosition() - position).Magnitude < 8 then
			shake(0.8)
		end
	end
end

function Effects.Cancel(data)
	local model = modelRoot(data)
	if model then
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			burstParticles(head.Position, Color3.fromRGB(255, 220, 180), 12, 12, 0.3, SPARK_TEXTURE)
		end
	end
end

function Effects.StalkerAppear(data)
	local _, root = modelRoot(data)
	if root then
		burstParticles(root.Position, Color3.fromRGB(20, 20, 26), 40, 8, 3, SMOKE_TEXTURE)
		flash(root.Position, Color3.fromRGB(160, 180, 255), 30, 2, 1.2)
	end
end

function Effects.StalkerBlink(data)
	local _, root = modelRoot(data)
	if root then
		burstParticles(root.Position, Color3.fromRGB(20, 20, 26), 30, 6, 3, SMOKE_TEXTURE)
	end
end

function Effects.StalkerBurn(data)
	local position = data.P
	if typeof(position) == "Vector3" then
		flash(position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 230, 180), 45, 8, 1.5)
		burstParticles(position + Vector3.new(0, 3, 0), Color3.fromRGB(255, 160, 70), 60, 14, 0.4, SPARK_TEXTURE)
	end
end

-- The boss's name across the screen as it arrives (its DisplayName and a short epithet).
local function titleCard(name: string, epithet: string?, colour: Color3)
	local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local old = playerGui:FindFirstChild("HollowTitle")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "HollowTitle"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 8
	gui.Parent = playerGui
	local fonts = UIKit and UIKit.Fonts
	local function label(text: string, y: number, size: number, font: Enum.Font, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, y)
		l.Size = UDim2.new(0.8, 0, 0, size + 8)
		l.BackgroundTransparency = 1
		l.Font = font
		l.TextSize = size
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.55
		l.TextStrokeColor3 = Color3.new(0, 0, 0)
		l.Text = text
		l.TextTransparency = 1
		l.Parent = gui
		return l
	end
	local title = label(string.upper(name), 0.2, 58, fonts and fonts.Title or Enum.Font.Oswald, Color3.fromRGB(240, 228, 206))
	local sub = if epithet then label(string.upper(epithet), 0.2 + 0.062, 20, fonts and fonts.Body or Enum.Font.GothamMedium, colour) else nil
	local rule = Instance.new("Frame")
	rule.AnchorPoint = Vector2.new(0.5, 0.5)
	rule.Position = UDim2.fromScale(0.5, 0.2 + 0.038)
	rule.Size = UDim2.fromOffset(0, 2)
	rule.BackgroundColor3 = colour
	rule.BorderSizePixel = 0
	rule.Parent = gui
	local inInfo = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(title, inInfo, { TextTransparency = 0 }):Play()
	TweenService:Create(rule, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(360, 2) }):Play()
	if sub then
		TweenService:Create(sub, inInfo, { TextTransparency = 0.1 }):Play()
	end
	task.delay(3.6, function()
		if not gui.Parent then
			return
		end
		local outInfo = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(title, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(rule, outInfo, { BackgroundTransparency = 1 }):Play()
		if sub then
			TweenService:Create(sub, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		Debris:AddItem(gui, 1)
	end)
end

function Effects.BossIntro(data)
	local model, root = modelRoot(data)
	if root then
		shakeFrom(root.Position, 1.2, 220)
		flash(root.Position + Vector3.new(0, 8, 0), Color3.fromRGB(255, 120, 90), 60, 3, 1.5)
	end
	local cfg = model and kindCfg(model)
	local name = if typeof(data.N) == "string" then data.N elseif model then Enemies.titleName(model:GetAttribute("Kind")) else nil
	if name then
		titleCard(name, if typeof(data.E) == "string" then data.E else (cfg and cfg.Epithet), (cfg and cfg.Glow) or Color3.fromRGB(232, 178, 82))
	end
end

function Effects.BossDeath(data)
	local position = data.P
	if typeof(position) == "Vector3" then
		shakeFrom(position, 1.5, 220)
		flash(position + Vector3.new(0, 8, 0), Color3.fromRGB(255, 240, 200), 80, 6, 2.5)
		burstParticles(position + Vector3.new(0, 6, 0), Color3.fromRGB(200, 200, 180), 60, 30, 1.2, SMOKE_TEXTURE)
		local model = data.M
		local cfg = if typeof(model) == "Instance" then kindCfg(model) else nil
		playCue(cfg and cfg.Sounds and cfg.Sounds.Roar, position, 1.2, 0.7)
	end
end

function Effects.BossCone(data)
	local model = modelRoot(data)
	local center, direction = data.P, data.D
	if typeof(center) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local angle = math.rad(if typeof(data.A) == "number" then data.A else 55)
	local range = if typeof(data.R) == "number" then data.R else 30
	local windup = if typeof(data.W) == "number" then data.W else 1.2
	local active = if typeof(data.L) == "number" then data.L else 0.9
	local colour = colourOf(data.F, TELEGRAPH_COLOURS.Cone)
	local ground = groundAt(center + Vector3.new(0, 1, 0))
	local flatDirection = Vector3.new(direction.X, 0, direction.Z)
	flatDirection = if flatDirection.Magnitude > 0.01 then flatDirection.Unit else Vector3.new(0, 0, -1)
	-- Outline: the two edges and the far arc; a second arc sweeps out as the wind-up runs.
	local parts: { Instance } = {}
	for _, side in { -1, 1 } do
		local a = math.atan2(flatDirection.Z, flatDirection.X) + side * angle / 2
		local edge = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = ground + Vector3.new(0, 0.15, 0)
		local to = from + edge * range
		table.insert(parts, effectPart({ Size = Vector3.new(0.3, 0.2, range), CFrame = CFrame.lookAt((from + to) / 2, to), Color = colour, Transparency = 0.2 }))
	end
	local arc = makeRing(colour, 24, 0.3, 0.2, 0.2)
	placeRing(arc, ground, range, flatDirection, angle)
	table.insert(parts, arc.Model)
	local sweep = makeRing(colour, 18, 0.5, 0.15, 0.5)
	table.insert(parts, sweep.Model)
	local startClock = os.clock()
	addUpdater(function(_dt, t)
		local elapsed = os.clock() - startClock
		if elapsed < windup then
			placeRing(sweep, ground, math.max(0.5, range * elapsed / windup), flatDirection, angle)
			setRingTransparency(arc, 0.1 + 0.3 * (0.5 + 0.5 * math.sin(t * 12)))
			return true
		end
		destroyAll(parts)
		return false
	end)
	-- The spew itself.
	task.delay(windup, function()
		local head = model and model:FindFirstChild("Head")
		local mouth = if head and head:IsA("BasePart") then head.Position else ground + Vector3.new(0, 8, 0)
		local holder = effectPart({ Size = Vector3.one * 0.5, Transparency = 1, CFrame = CFrame.lookAt(mouth, mouth + flatDirection) })
		local emitter = softEmitter(holder, colour, 90, 3.5, 0.9, range / 0.8)
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.SpreadAngle = Vector2.new(math.deg(angle) / 2, 8)
		emitter.LightEmission = 0.5
		local light = Instance.new("PointLight")
		light.Color = colour
		light.Range = 20
		light.Brightness = 2
		light.Parent = holder
		task.delay(active, function()
			emitter.Enabled = false
			Debris:AddItem(holder, 1.5)
		end)
	end)
end

function Effects.HomingBurst(data)
	local position = data.P
	if typeof(position) == "Vector3" and data.F == "Fire" then
		-- A fireball bursting.
		local radius = if typeof(data.R) == "number" then data.R else 5
		local ball = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Color = FIRE, Transparency = 0.15, CFrame = CFrame.new(position) })
		TweenService:Create(ball, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 2.2 }):Play()
		fadeOut(ball, 0.4)
		burstParticles(position, Color3.fromRGB(255, 170, 70), 30, 26, 0.7, FIRE_TEXTURE)
		burstParticles(position, Color3.fromRGB(70, 60, 54), 16, 10, 2.4, SMOKE_TEXTURE)
		flash(position + Vector3.new(0, 2, 0), FIRE, radius * 5, 5, 0.6)
		playCue("Explosion", position, 0.8, 0.8)
		shakeFrom(position, 0.5, radius * 5)
	elseif typeof(position) == "Vector3" then
		local colour = colourOf(data.F, Color3.fromRGB(180, 255, 200))
		local radius = if typeof(data.R) == "number" then data.R else 4
		local ball = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.5, Color = colour, Transparency = 0.2, CFrame = CFrame.new(position) })
		TweenService:Create(ball, TweenInfo.new(0.2), { Size = Vector3.one * radius * 2 }):Play()
		fadeOut(ball, 0.35)
		burstParticles(position, colour, 16, 16, 0.4, SPARK_TEXTURE)
		playCue("Trap_Burst", position, 0.6, 1.2)
		shakeFrom(position, 0.3, 15)
	end
end

function Effects.ShroudUp(data)
	local model, root = modelRoot(data)
	if model and root then
		local cfg = kindCfg(model)
		flash(root.Position, (cfg and cfg.Glow) or Color3.fromRGB(200, 255, 160), 50, 5, 1)
		shakeFrom(root.Position, 0.5, 120)
	end
end

function Effects.ShroudBreak(data)
	local model, root = modelRoot(data)
	if model and root then
		local cfg = kindCfg(model)
		local colour = (cfg and cfg.Glow) or Color3.fromRGB(200, 255, 160)
		burstParticles(root.Position + Vector3.new(0, 3, 0), colour, 60, 35, 0.8, SPARK_TEXTURE)
		flash(root.Position, colour, 60, 6, 1)
		shakeFrom(root.Position, 0.7, 120)
	end
end

-- The dragon's breath: the swept arc outlined on the ground during the wind-up, then a scorch line
-- that follows the fire across it (the flames themselves come from the mouth, DragonFx).
function Effects.DragonBreath(data)
	local apex, from, to = data.P, data.From, data.To
	if typeof(apex) ~= "Vector3" or typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
		return
	end
	local range = if typeof(data.R) == "number" then data.R else 40
	local nearRange = if typeof(data.Near) == "number" then data.Near else 0
	local startsAt = if typeof(data.S) == "number" then data.S else now() + 1
	local endsAt = if typeof(data.E) == "number" then data.E else startsAt + 1.5
	local ground = groundAt(apex + Vector3.new(0, 2, 0))
	local yawFrom = math.atan2(from.Z, from.X)
	local yawTo = math.atan2(to.Z, to.X)
	local turn = (yawTo - yawFrom + math.pi) % (2 * math.pi) - math.pi
	local width = math.rad(if typeof(data.W) == "number" then data.W else 26)
	local mid = yawFrom + turn / 2
	local span = math.abs(turn) + width
	local centre = Vector3.new(math.cos(mid), 0, math.sin(mid))
	local parts: { Instance } = {}
	for _, side in { -1, 1 } do
		local a = mid + side * span / 2
		local edge = Vector3.new(math.cos(a), 0, math.sin(a))
		local p0 = ground + edge * nearRange + Vector3.new(0, 0.15, 0)
		local p1 = ground + edge * range + Vector3.new(0, 0.15, 0)
		table.insert(parts, effectPart({ Size = Vector3.new(0.35, 0.2, (p1 - p0).Magnitude), CFrame = CFrame.lookAt((p0 + p1) / 2, p1), Color = FIRE, Transparency = 0.2 }))
	end
	local arc = makeRing(FIRE, 30, 0.35, 0.2, 0.2)
	placeRing(arc, ground, range, centre, span)
	table.insert(parts, arc.Model)
	local sweep = makeRing(Color3.fromRGB(255, 200, 120), 6, 1.6, 0.3, 0.15)
	table.insert(parts, sweep.Model)
	local scorched = 0
	addUpdater(function(_dt, t)
		local serverNow = now()
		if serverNow < startsAt then
			setRingTransparency(arc, 0.1 + 0.35 * (0.5 + 0.5 * math.sin(t * 14)))
			setRingTransparency(sweep, 1)
			return true
		end
		if serverNow > endsAt + 0.3 then
			destroyAll(parts)
			return false
		end
		-- The fire's line across the ground.
		local u = math.clamp((serverNow - startsAt) / math.max(0.05, endsAt - startsAt), 0, 1)
		local yaw = yawFrom + turn * u
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		setRingTransparency(arc, 0.6)
		for i, part in sweep.Parts do
			local d = nearRange + (range - nearRange) * (i - 0.5) / #sweep.Parts
			part.Transparency = 0.15
			part.Size = Vector3.new((range - nearRange) / #sweep.Parts, 0.3, 1.6)
			part.CFrame = CFrame.lookAt(ground + dir * d + Vector3.new(0, 0.2, 0), ground + dir * (d + 1) + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.rad(90), 0)
		end
		if t - scorched > 0.1 then
			scorched = t
			burstParticles(ground + dir * (nearRange + (range - nearRange) * math.random()), FIRE, 6, 10, 0.9, FIRE_TEXTURE)
		end
		return true
	end)
end

-- The dragon lands (or crashes): a burst of dust and grit, a flash of its embers, a heavy shake.
function Effects.DragonLand(data)
	local position = data.P
	if typeof(position) ~= "Vector3" then
		return
	end
	local ground = groundAt(position + Vector3.new(0, 2, 0))
	local dust = Color3.fromRGB(116, 104, 92)
	burstParticles(ground + Vector3.new(0, 1, 0), dust, 60, 34, 3, SMOKE_TEXTURE)
	burstParticles(ground + Vector3.new(0, 0.5, 0), Color3.fromRGB(80, 70, 62), 30, 24, 0.6)
	local ring = makeRing(dust, 36, 1.4, 1.2, 0.35)
	local startClock = os.clock()
	addUpdater(function()
		local a = (os.clock() - startClock) / 0.5
		if a >= 1 then
			ring.Model:Destroy()
			return false
		end
		placeRing(ring, ground, math.max(0.5, 16 * a), nil, nil)
		setRingTransparency(ring, 0.35 + 0.65 * a)
		return true
	end)
	if data.Crash then
		flash(ground + Vector3.new(0, 4, 0), FIRE, 50, 4, 1)
	end
	shakeFrom(ground, if data.Crash then 1.6 else 1.2, 120)
end

-- Wings beating hard against the ground (take-off): a ring of dust thrown out.
function Effects.DragonGust(data)
	local position = data.P
	if typeof(position) ~= "Vector3" then
		return
	end
	local radius = if typeof(data.R) == "number" then data.R else 18
	local ground = groundAt(position + Vector3.new(0, 2, 0))
	local ring = makeRing(Color3.fromRGB(130, 118, 104), 40, 2, 0.8, 0.45)
	local startClock = os.clock()
	addUpdater(function()
		local a = (os.clock() - startClock) / 0.9
		if a >= 1 then
			ring.Model:Destroy()
			return false
		end
		placeRing(ring, ground, math.max(1, radius * a), nil, nil)
		setRingTransparency(ring, 0.45 + 0.55 * a)
		return true
	end)
	burstParticles(ground + Vector3.new(0, 1, 0), Color3.fromRGB(120, 108, 96), 40, 30, 2.6, SMOKE_TEXTURE)
	playCue("Wind_Gust", ground, 1, 0.6)
	shakeFrom(ground, 0.4, 70)
end

function Effects.DragonRoar(data)
	local position = data.P
	if typeof(position) == "Vector3" then
		shakeFrom(position, 0.9, 140)
	end
end

function Effects.PustuleBurst(data)
	local position = data.P
	if typeof(position) == "Vector3" then
		burstParticles(position, Color3.fromRGB(220, 255, 140), 35, 22, 0.5)
		flash(position, Color3.fromRGB(220, 255, 140), 20, 4, 0.6)
		playCue("Bloater_Burst", position, 0.9, 1.15)
	end
end

---------------------------------------------------------------------------------------------------
-- Groans round the camera

local function groan()
	local from = cameraPosition()
	local near = {}
	for model, w in watched do
		if not w.Dead and w.Cfg and not w.Cfg.Boss and not w.Cfg.Unkillable and not model:GetAttribute("Pustule") then
			local root = rootOf(model)
			if root and (root.Position - from).Magnitude < 80 then
				table.insert(near, w)
			end
		end
	end
	if #near == 0 then
		return
	end
	local w = near[rng:NextInteger(1, #near)]
	local root = rootOf(w.Model)
	if root then
		playCue(w.Cfg.Sounds and w.Cfg.Sounds.Groan, root, 0.9, w.Cfg.Pitch or 1)
	end
end

---------------------------------------------------------------------------------------------------

function InfectedFx.init()
	if started then
		return
	end
	started = true
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "InfectedFxClient"
	fxFolder.Parent = workspace
	refreshParams()

	local effectsModule = script.Parent:FindFirstChild("EffectsController")
	if effectsModule and effectsModule:IsA("ModuleScript") then
		local ok, effects = pcall(require, effectsModule)
		if ok and typeof(effects) == "table" and typeof(effects.shake) == "function" then
			externalShake = effects.shake
		end
	end

	blur = Instance.new("BlurEffect")
	blur.Name = "InfectedFxBlur"
	blur.Size = 0
	blur.Parent = Lighting
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "InfectedFxTint"
	tint.Parent = Lighting

	-- The infected and their attributes.
	task.spawn(function()
		local infected = workspace:WaitForChild("Infected")
		refreshParams()
		infected.ChildAdded:Connect(function(child)
			task.defer(watch, child)
		end)
		for _, child in infected:GetChildren() do
			watch(child)
		end
	end)
	task.spawn(function()
		local zones = workspace:WaitForChild("InfectedZones")
		refreshParams()
		zones.ChildAdded:Connect(function(child)
			task.defer(function()
				local ok, err = pcall(watchZone, child)
				if not ok then
					warn("[InfectedFx] zone: " .. tostring(err))
				end
			end)
		end)
		for _, child in zones:GetChildren() do
			pcall(watchZone, child)
		end
	end)
	local function onCharacters(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(refreshParams)
		end)
	end
	Players.PlayerAdded:Connect(onCharacters)
	for _, player in Players:GetPlayers() do
		onCharacters(player)
	end

	-- One-shot effects.
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("InfectedFx")
		remote.OnClientEvent:Connect(function(kind, data)
			local handler = if typeof(kind) == "string" then Effects[kind] else nil
			if handler and typeof(data) == "table" then
				local ok, err = pcall(handler, data)
				if not ok then
					warn("[InfectedFx] " .. kind .. ": " .. tostring(err))
				end
			end
		end)
	end)

	-- Every frame: wind-ups, marks, shrouded fading, updaters.
	local fadeClock = 0
	local markClock = 0
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		fadeClock += dt
		local doFade = fadeClock >= 0.05
		if doFade then
			fadeClock = 0
		end
		markClock += dt
		local doMarks = markClock >= 0.5
		if doMarks then
			markClock = 0
		end
		local camera = cameraPosition()
		local serverNow = now()
		for model, w in watched do
			if w.TeleInfo then
				updateTelegraph(w, t)
			end
			if w.MarkHighlight then
				local untilTime = model:GetAttribute("Marked")
				if typeof(untilTime) ~= "number" or untilTime <= serverNow then
					dropMark(w)
				end
			elseif doMarks and markCount < MAX_MARKS and not w.Dead and model:GetAttribute("Marked") then
				-- A mark that found no free slot when it came.
				showMark(w)
			end
			if doFade and w.Shrouded and not w.Dead then
				local root = rootOf(model)
				local alpha = 0
				if root and not w.TeleInfo and not w.MarkHighlight then
					-- Nearly invisible beyond 30 studs, solid within 12; wind-ups and marks show them.
					local d = (root.Position - camera).Magnitude
					alpha = 0.93 * math.clamp((d - 12) / 18, 0, 1)
				end
				setFade(w, alpha)
			end
		end
		for i = #updaters, 1, -1 do
			local ok, keep = pcall(updaters[i], dt, t)
			if not ok or not keep then
				table.remove(updaters, i)
				if not ok then
					warn("[InfectedFx] " .. tostring(keep))
				end
			end
		end
	end)

	-- Cindermaw's posing and flight (DragonFx).
	local dragonModule = script.Parent:FindFirstChild("DragonFx")
	if dragonModule and dragonModule:IsA("ModuleScript") then
		local ok, dragonFx = pcall(require, dragonModule)
		if ok and typeof(dragonFx) == "table" and typeof(dragonFx.init) == "function" then
			local okInit, err = pcall(dragonFx.init)
			if not okInit then
				warn("[InfectedFx] DragonFx: " .. tostring(err))
			end
		end
	end

	-- Our own camera shake (only when the core's isn't there), after the match camera.
	RunService:BindToRenderStep("InfectedFxShake", Enum.RenderPriority.Camera.Value + 3, function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		if shakeAmount <= 0.001 then
			shakeAmount = 0
			return
		end
		local t = os.clock() * 22
		local pitch = math.noise(t, 0.3) * shakeAmount * 0.03
		local yaw = math.noise(0.7, t) * shakeAmount * 0.03
		camera.CFrame *= CFrame.Angles(pitch, yaw, 0)
		shakeAmount = math.max(0, shakeAmount - dt * 2.2)
	end)

	-- The horde groans.
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(0.9, 2.2))
			pcall(groan)
		end
	end)
end

return InfectedFx
