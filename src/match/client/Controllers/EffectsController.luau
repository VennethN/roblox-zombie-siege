-- Sounds and visual effects on this client: your own sounds (2D) and positional ones, other players' and
-- bots' shots (ShotFx: tracers, muzzle flashes, gunshots that turn into distant thumps far away; arrows,
-- crossbow bolts and arcane bolts fly and fall along their path), bullet impacts by material, explosions,
-- flashbangs, fire, the heroes' skills (shockwave, volley, frost nova, snare, shield charge, banner,
-- sanctuary, arcane burst), beacon, supply and evac effects (Fx), and screen effects (damage flash, low
-- health, concussion blur, the dark outside the light, gas).
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local Sounds = require(Shared.Sounds)
local Ballistics = require(Shared.Combat.Ballistics)
local ClientState = require(Shared.UI.ClientState)
local AnimationController = require(script.Parent.AnimationController)

local LocalPlayer = Players.LocalPlayer

local EffectsController = {}
local _ = ClientState

local folder = workspace:FindFirstChild("ClientEffects") or Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace

local soundHolder = Instance.new("Folder")
soundHolder.Name = "ClientSounds"
soundHolder.Parent = workspace

local notifyCallback: ((string, Color3?) -> ())? = nil
local shakeCallback: ((number) -> ())? = nil

local correction = Instance.new("ColorCorrectionEffect")
correction.Name = "SiegeGrade"
correction.Parent = Lighting
local blur = Instance.new("BlurEffect")
blur.Name = "SiegeBlur"
blur.Size = 0
blur.Parent = Lighting
local damageFlash = 0

local function volumeSetting(): number
	local value = LocalPlayer:GetAttribute("Settings_Volume")
	return if typeof(value) == "number" then value else 1
end

local function effectPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = folder
	return part
end

-- Particle bursts from pooled emitters (one invisible part per kind, moved to the spot and emitted at once;
-- emitted particles stay in the world). Essence: the dark ash a Hollow sheds when struck (no blood);
-- Embers: hot sparks in it; Sparks: steel meeting steel or stone.
type BurstKind = "Essence" | "Embers" | "Sparks"
local BURSTS: { [string]: { [string]: any } } = {
	Essence = {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(58, 44, 66), Color3.fromRGB(20, 18, 24)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.15) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.45, 0.85),
		Speed = NumberRange.new(5, 11),
		Drag = 4,
		Acceleration = Vector3.new(0, 2.5, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		LightEmission = 0,
	},
	Embers = {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 180, 90), Color3.fromRGB(255, 90, 40)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0),
		Lifetime = NumberRange.new(0.25, 0.6),
		Speed = NumberRange.new(9, 19),
		Drag = 3,
		Acceleration = Vector3.new(0, -12, 0),
		LightEmission = 1,
	},
	Sparks = {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 244, 210), Color3.fromRGB(255, 196, 120)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0),
		Lifetime = NumberRange.new(0.12, 0.32),
		Speed = NumberRange.new(16, 30),
		Drag = 6,
		Acceleration = Vector3.new(0, -20, 0),
		LightEmission = 1,
	},
}
local burstEmitters: { [string]: ParticleEmitter } = {}

local function emitterFor(kind: string): ParticleEmitter?
	local existing = burstEmitters[kind]
	if existing and existing.Parent and existing.Parent.Parent then
		return existing
	end
	local spec = BURSTS[kind]
	if not spec then
		return nil
	end
	local part = Instance.new("Part")
	part.Name = "Burst_" .. kind
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.EmissionDirection = Enum.NormalId.Top
	for key, value in spec do
		(emitter :: any)[key] = value
	end
	emitter.Parent = part
	burstEmitters[kind] = emitter
	return emitter
end

-- Throws `count` particles of `kind` from `position`: all round, or in a cone along `direction`.
function EffectsController.burst(kind: BurstKind, position: Vector3, count: number, direction: Vector3?)
	local emitter = emitterFor(kind)
	if not emitter or count <= 0 then
		return
	end
	local part = emitter.Parent :: BasePart
	if direction and direction.Magnitude > 1e-3 then
		-- The part's top face (the emission direction) along `direction`.
		local up = direction.Unit
		local other = if math.abs(up.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
		local right = up:Cross(other).Unit
		part.CFrame = CFrame.fromMatrix(position, right, up)
		emitter.SpreadAngle = Vector2.new(55, 55)
	else
		part.CFrame = CFrame.new(position)
		emitter.SpreadAngle = Vector2.new(180, 180)
	end
	emitter:Emit(math.floor(count))
end

-- A short burst of light (a kill, a heavy blow).
function EffectsController.lightFlash(position: Vector3, color: Color3, range: number, brightness: number, duration: number)
	local part = Instance.new("Part")
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = CFrame.new(position)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
	part.Parent = folder
	TweenService:Create(light, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(part, duration + 0.05)
end

local function fadeOut(part: BasePart, duration: number, grow: Vector3?)
	local goal: { [string]: any } = { Transparency = 1 }
	if grow then
		goal.Size = grow
	end
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(part, duration + 0.05)
end

-- Plays a cue: 2D (no position) or at a point/part. Returns the Sound.
-- Plays a cue once (cleaned up when it ends), or starts a looping cue, which plays until the caller stops
-- it; a stopped loop is cleaned up then.
function EffectsController.playSound(name: string, at: (Vector3 | BasePart)?, volumeScale: number?): Sound?
	local sound = Instance.new("Sound")
	if not Sounds.apply(sound, name, (volumeScale or 1) * volumeSetting()) then
		sound:Destroy()
		return nil
	end
	local looped = sound.Looped
	local lifetime = Sounds.duration(name) + 0.3
	local cleanup: Instance = sound
	if typeof(at) == "Vector3" then
		local holder = Instance.new("Attachment")
		holder.WorldPosition = at
		holder.Parent = workspace.Terrain
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = 260
		sound.Parent = holder
		cleanup = holder
	elseif typeof(at) == "Instance" then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = 260
		sound.Parent = at
	else
		sound.Parent = soundHolder
	end
	if looped then
		sound.Stopped:Once(function()
			cleanup:Destroy()
		end)
	else
		Debris:AddItem(cleanup, lifetime)
	end
	sound:Play()
	return sound
end

function EffectsController.onNotify(callback: (string, Color3?) -> ())
	notifyCallback = callback
end

function EffectsController.notify(text: string, color: Color3?)
	if notifyCallback then
		notifyCallback(text, color)
	end
end

function EffectsController.onShake(callback: (number) -> ())
	shakeCallback = callback
end

function EffectsController.shake(amount: number)
	if shakeCallback then
		shakeCallback(amount)
	end
end

local function distanceToMe(position: Vector3): number
	return (workspace.CurrentCamera.CFrame.Position - position).Magnitude
end

-- Reload sounds timed to the view model's choreography.
function EffectsController.reloadSounds(style: string, duration: number, empty: boolean)
	local function at(share: number, cue: string)
		task.delay(duration * share, function()
			EffectsController.playSound(cue, nil, 1)
		end)
	end
	if style == "Crossbow" or style == "Powder" or style == "Pair" then
		-- One cue for the whole job (span the string and seat a bolt; powder, ball and hammer for a
		-- flintlock or the pair at once), hurried a little to fit a quick reload.
		local sound = if style == "Crossbow"
			then EffectsController.playSound("Crossbow_Reload", nil, 1)
			else EffectsController.playSound("Flintlock_Reload", nil, 1)
		if sound and duration > 0 then
			local length = Sounds.duration(if style == "Crossbow" then "Crossbow_Reload" else "Flintlock_Reload")
			sound.PlaybackSpeed *= math.clamp(length / duration, 1, 1.25)
		end
		return
	end
	if style == "Box" then
		at(0.08, "Cover_Open")
		at(0.25, "Mag_Out")
		at(0.6, "Mag_In")
		at(0.68, "Belt_Feed")
		at(0.85, "Cover_Close")
	elseif style == "Bolt" then
		at(0.12, "Bolt_Back")
		at(0.4, "Shell_Insert")
		at(0.55, "Shell_Insert")
		at(0.85, "Bolt_Forward")
	else
		at(0.22, "Mag_Out")
		at(0.62, "Mag_In")
		if empty then
			at(0.82, "Bolt_Back")
			at(0.88, "Bolt_Forward")
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Impacts and world effects

local IMPACT_SOUND: { [string]: string } = {
	Concrete = "Impact_Concrete",
	Brick = "Impact_Concrete",
	Cobblestone = "Impact_Concrete",
	Slate = "Impact_Concrete",
	Rock = "Impact_Concrete",
	Basalt = "Impact_Concrete",
	Asphalt = "Impact_Concrete",
	Pavement = "Impact_Concrete",
	Metal = "Impact_Metal",
	DiamondPlate = "Impact_Metal",
	CorrodedMetal = "Impact_Metal",
	Wood = "Impact_Wood",
	WoodPlanks = "Impact_Wood",
	Flesh = "Impact_Flesh",
}

function EffectsController.impact(position: Vector3, normal: Vector3, materialName: string)
	local flesh = materialName == "Flesh"
	local metal = IMPACT_SOUND[materialName] == "Impact_Metal"
	if flesh then
		-- A Hollow struck: a spurt of dark essence with a few embers, back the way the shot came.
		EffectsController.burst("Essence", position + normal * 0.15, 6, normal)
		EffectsController.burst("Embers", position + normal * 0.1, 3, normal)
		if distanceToMe(position) < 140 then
			EffectsController.playSound("Impact_Flesh", position, 0.8)
		end
		return
	end
	if metal then
		EffectsController.burst("Sparks", position + normal * 0.05, 5, normal)
	end
	local color = if flesh then Color3.fromRGB(70, 55, 50) elseif metal then Color3.fromRGB(255, 210, 140) else Color3.fromRGB(150, 140, 125)
	local puff = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.35, 0.35, 0.35),
		CFrame = CFrame.new(position + normal * 0.1),
		Color = color,
		Material = if metal then Enum.Material.Neon else Enum.Material.Fabric,
		Transparency = if metal then 0.2 else 0.45,
	})
	fadeOut(puff, if metal then 0.12 else 0.35, Vector3.new(1.1, 1.1, 1.1))
	if not flesh and not metal then
		local mark = effectPart({
			Size = Vector3.new(0.18, 0.18, 0.02),
			CFrame = CFrame.lookAt(position + normal * 0.02, position + normal),
			Color = Color3.fromRGB(25, 25, 25),
			Material = Enum.Material.Asphalt,
			Transparency = 0.1,
		})
		Debris:AddItem(mark, 8)
	end
	if distanceToMe(position) < 140 then
		EffectsController.playSound(IMPACT_SOUND[materialName] or "Impact_Dirt", position, 0.8)
	end
end

-- Where an arcane bolt (a staff's) strikes: a blue spark and its own sound instead of a bullet's.
function EffectsController.spellImpact(position: Vector3)
	local spark = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.5, 0.5, 0.5),
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(140, 220, 255),
		Transparency = 0.15,
	})
	fadeOut(spark, 0.18, Vector3.new(1.6, 1.6, 1.6))
	if distanceToMe(position) < 140 then
		EffectsController.playSound("Spell_Impact", position, 0.8)
	end
end

local function ring(position: Vector3, radius: number, color: Color3, duration: number)
	local part = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 1, 1),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Transparency = 0.35,
	})
	fadeOut(part, duration, Vector3.new(0.2, radius * 2, radius * 2))
end

local function explosion(position: Vector3, radius: number)
	local flash = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(255, 180, 90),
		Transparency = 0.1,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = radius * 2.5
	light.Brightness = 6
	light.Parent = flash
	fadeOut(flash, 0.35, Vector3.new(radius, radius, radius))
	local smoke = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(radius * 0.6, radius * 0.6, radius * 0.6),
		CFrame = CFrame.new(position + Vector3.new(0, 1, 0)),
		Color = Color3.fromRGB(55, 52, 50),
		Material = Enum.Material.Fabric,
		Transparency = 0.45,
	})
	fadeOut(smoke, 2.2, Vector3.new(radius * 1.4, radius * 1.1, radius * 1.4))
	EffectsController.playSound("Explosion", position, 1)
	local d = distanceToMe(position)
	if d < radius * 3 then
		EffectsController.shake(math.clamp(1 - d / (radius * 3), 0.1, 1) * 0.08)
	end
end

local function flashbang(position: Vector3, radius: number)
	local flash = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(position),
		Color = Color3.new(1, 1, 1),
	})
	fadeOut(flash, 0.2, Vector3.new(7, 7, 7))
	EffectsController.playSound("Flashbang", position, 1)
	local camera = workspace.CurrentCamera
	local d = distanceToMe(position)
	local facing = (position - camera.CFrame.Position).Unit:Dot(camera.CFrame.LookVector)
	if d < radius * 1.3 and facing > 0.2 then
		local whiteout = Instance.new("ColorCorrectionEffect")
		whiteout.Brightness = 0.8
		whiteout.Contrast = -0.6
		whiteout.Parent = Lighting
		TweenService:Create(whiteout, TweenInfo.new(2.2), { Brightness = 0, Contrast = 0 }):Play()
		Debris:AddItem(whiteout, 2.4)
		EffectsController.playSound("Tinnitus", nil, 0.7)
	end
end

local function fire(position: Vector3, radius: number, duration: number)
	local base = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, radius * 2, radius * 2),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 120, 40),
		Transparency = 0.55,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = radius * 2
	light.Brightness = 3
	light.Parent = base
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 170, 70), Color3.fromRGB(200, 60, 20))
	emitter.Size = NumberSequence.new(1.6, 0.2)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Rate = 60
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.LightEmission = 1
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.EmissionDirection = Enum.NormalId.Right
	emitter.Parent = base
	local sound = EffectsController.playSound("Fire_Loop", base, 0.8)
	task.delay(duration, function()
		emitter.Enabled = false
		if sound then
			sound:Stop()
		end
		fadeOut(base, 0.8)
	end)
end

-- An arrow, a crossbow bolt or an arcane bolt someone else loosed: it flies along its path (falling for
-- arrows and bolts) until it meets something.
local function flyProjectile(weapon: any, shooter: Instance?, from: Vector3, direction: Vector3, speed: number)
	local kind = weapon.Projectile
	local visual: Instance
	if kind == "Arrow" and weapon.Arrow and ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild(weapon.Arrow) then
		local arrow = (ReplicatedStorage.Assets :: any)[weapon.Arrow]:Clone() :: Model
		for _, part in arrow:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
			end
		end
		arrow.Parent = folder
		visual = arrow
	elseif kind == "Arcane" then
		local part = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.45, 0.45), CFrame = CFrame.new(from), Color = Color3.fromRGB(120, 214, 255) })
		local light = Instance.new("PointLight")
		light.Color = part.Color
		light.Range = 10
		light.Brightness = 1.5
		light.Parent = part
		visual = part
	elseif kind == "Bolt" or kind == "Arrow" then
		visual = effectPart({ Size = Vector3.new(0.06, 0.06, 1.1), CFrame = CFrame.new(from), Color = Color3.fromRGB(184, 150, 102), Material = Enum.Material.Wood })
	else
		visual = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.14, 0.14, 0.14), CFrame = CFrame.new(from), Color = Color3.fromRGB(60, 60, 64), Material = Enum.Material.Metal })
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { folder, workspace.CurrentCamera }
	if shooter then
		table.insert(exclude, shooter)
	end
	params.FilterDescendantsInstances = exclude
	local drop = if kind == "Arcane" then 0 else (weapon.Drop or 0)
	local velocity = direction.Unit * speed
	task.spawn(function()
		local t, position = 0, from
		while t < 2.5 and visual.Parent do
			local dt = RunService.Heartbeat:Wait()
			t += dt
			local nextPosition, nextVelocity = Ballistics.at(from, velocity, drop, t)
			local result = workspace:Raycast(position, nextPosition - position, params)
			local stop = result ~= nil
			if result then
				nextPosition = result.Position
			end
			local dir = if nextVelocity.Magnitude > 1e-3 then nextVelocity.Unit else direction.Unit
			if visual:IsA("Model") then
				local nock = nextPosition - dir * 2.4
				visual:PivotTo(CFrame.lookAt(nock, nock + dir) * CFrame.Angles(math.pi / 2, 0, 0))
			elseif visual:IsA("BasePart") then
				visual.CFrame = CFrame.lookAt(nextPosition - dir * (visual.Size.Z / 2), nextPosition)
			end
			position = nextPosition
			if stop then
				if kind == "Arcane" then
					EffectsController.spellImpact(position)
				end
				break
			end
		end
		Debris:AddItem(visual, if kind == "Arrow" or kind == "Bolt" then 2.5 else 0)
	end)
end

-- Weapon effects for someone else's shot (or a bot's). `extra`: { Speed, Hand ("Left" for the left pistol
-- of a pair), Heavy (a charged staff bolt, which the server flies itself) }.
local function shotFx(shooter: Instance?, weaponId: string, origin: Vector3, direction: Vector3, seed: number, extra: { [string]: any }?)
	if shooter == LocalPlayer.Character then
		return
	end
	local weapon = Weapons.get(weaponId)
	if not weapon then
		return
	end
	local info = extra or {}
	local left = info.Hand == "Left"
	local muzzlePosition = origin
	if shooter and shooter:IsA("Model") then
		for _, child in shooter:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("Weapon") and (child:GetAttribute("OffHand") == true) == left then
				local muzzle = child:FindFirstChild("Muzzle", true)
				if muzzle and muzzle:IsA("Attachment") then
					muzzlePosition = muzzle.WorldPosition
				end
			end
		end
	end
	local d = distanceToMe(muzzlePosition)
	if weapon.Projectile then
		-- Strings and prods don't flash; a staff's crystal flares; flintlocks flash like any powder.
		if weapon.Projectile == "Arcane" and d < 300 then
			local flare = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(muzzlePosition), Color = Color3.fromRGB(120, 214, 255), Transparency = 0.2 })
			Debris:AddItem(flare, 0.08)
		elseif weapon.Projectile == "Ball" and d < 400 then
			local flash = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(muzzlePosition), Color = Color3.fromRGB(255, 200, 120), Transparency = 0.15 })
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 190, 120)
			light.Range = 16
			light.Brightness = 3
			light.Parent = flash
			Debris:AddItem(flash, 0.06)
			-- A puff of powder smoke.
			local smoke = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(muzzlePosition + direction * 0.5), Color = Color3.fromRGB(190, 186, 176), Material = Enum.Material.Fabric, Transparency = 0.55 })
			fadeOut(smoke, 0.9, Vector3.new(2.2, 2.2, 2.2))
		end
		if not info.Heavy and d < 300 then
			flyProjectile(weapon, shooter, muzzlePosition, direction, if typeof(info.Speed) == "number" then info.Speed else (weapon.Velocity or 600))
		end
		EffectsController.playSound(weapon.Sound or "Shot_Pistol", muzzlePosition, if d < 220 then 0.8 else 0.4)
		if shooter and shooter:IsA("Model") then
			local anims = weapon.Anims
			local fire = if info.Heavy then anims.Heavy elseif left then anims.FireLeft else anims.Fire
			if fire then
				AnimationController.play(shooter, fire, { FadeTime = 0.02 })
			end
		end
		return
	end
	if d < 400 then
		local flash = effectPart({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.5, 0.5, 0.5),
			CFrame = CFrame.new(muzzlePosition),
			Color = Color3.fromRGB(255, 200, 120),
			Transparency = 0.15,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 120)
		light.Range = 16
		light.Brightness = 3
		light.Parent = flash
		Debris:AddItem(flash, 0.05)
		local pellets = Ballistics.pellets(direction, 0, weapon.Pellets or 1, weapon.PelletSpread or 0, seed)
		for i = 1, math.min(3, #pellets) do
			local endPoint = muzzlePosition + pellets[i] * 160
			local length = 160
			local tracer = effectPart({
				Size = Vector3.new(0.05, 0.05, length),
				CFrame = CFrame.lookAt((muzzlePosition + endPoint) / 2, endPoint),
				Color = Color3.fromRGB(255, 214, 150),
				Transparency = 0.55,
			})
			fadeOut(tracer, 0.06)
		end
	end
	if d < 220 then
		EffectsController.playSound(weapon.Sound or "Shot_Rifle", muzzlePosition, 0.8)
	else
		EffectsController.playSound("Shot_Distant", muzzlePosition, 1)
	end
	-- A bullet passing close cracks by your head.
	local camera = workspace.CurrentCamera.CFrame.Position
	local along, off = Ballistics.offLine(origin, direction, camera)
	if along > 4 and off < 4 and d > 8 then
		EffectsController.playSound("Whiz", camera + direction * 2, 0.8)
	end
	if shooter and shooter:IsA("Model") then
		local anims = weapon.Anims
		if anims and anims.Fire then
			AnimationController.play(shooter, anims.Fire, { FadeTime = 0.02 })
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Screen effects

local function updateScreen(dt: number)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health = if humanoid and humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
	local downed = character and character:GetAttribute("Downed")
	local dark = character and character:GetAttribute("InDark")
	local concussed = character and character:GetAttribute("Concussed")
	local gas = character and character:GetAttribute("Gas")
	local low = math.clamp((0.45 - health) / 0.45, 0, 1)
	if downed then
		low = 1
	end
	damageFlash = math.max(0, damageFlash - dt * 2.5)
	local wantSat = -0.15 - low * 0.65 - (if dark then 0.4 else 0)
	local wantContrast = 0.08 + low * 0.1
	local wantTint = Color3.new(1, 1, 1)
	if damageFlash > 0 then
		wantTint = Color3.new(1, 1 - damageFlash * 0.45, 1 - damageFlash * 0.45)
	elseif gas then
		wantTint = Color3.fromRGB(225, 245, 200)
	elseif dark then
		wantTint = Color3.fromRGB(200, 205, 225)
	end
	local k = math.clamp(dt * 6, 0, 1)
	correction.Saturation += (wantSat - correction.Saturation) * k
	correction.Contrast += (wantContrast - correction.Contrast) * k
	correction.Brightness += ((if dark then -0.08 else 0) - correction.Brightness) * k
	correction.TintColor = correction.TintColor:Lerp(wantTint, k)
	local wantBlur = (if concussed then 6 else 0) + (if downed then 4 else 0) + low * 2
	blur.Size += (wantBlur - blur.Size) * k
end

function EffectsController.damageFlash(strength: number)
	damageFlash = math.clamp(damageFlash + strength, 0, 1)
end

---------------------------------------------------------------------------------------------------

local alarmSound: Sound? = nil

-- Snow blind during the Cold Iron storm: a pale, washed-out picture on top of the server's thick air.
local whiteoutEffect: ColorCorrectionEffect? = nil
local function whiteout(on: boolean)
	if on and not whiteoutEffect then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "Whiteout"
		effect.Parent = Lighting
		whiteoutEffect = effect
		TweenService:Create(effect, TweenInfo.new(6), {
			Brightness = 0.06,
			Contrast = -0.12,
			Saturation = -0.35,
			TintColor = Color3.fromRGB(232, 240, 255),
		}):Play()
	elseif not on and whiteoutEffect then
		local effect = whiteoutEffect
		whiteoutEffect = nil
		TweenService:Create(effect, TweenInfo.new(6), {
			Brightness = 0,
			Contrast = 0,
			Saturation = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
		task.delay(6.2, function()
			effect:Destroy()
		end)
	end
end

-- A healing post's area (the trauma station, the sanctuary) or the rally banner's, drawn on the ground
-- while it stands.
local function stationZone(model: Instance, radius: number, duration: number, color: Color3?)
	local base = if model:IsA("Model") then model:GetPivot().Position elseif model:IsA("BasePart") then model.Position else nil
	if not base then
		return
	end
	local ring = Instance.new("Part")
	ring.Name = "StationZone"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.ForceField
	ring.Color = color or Color3.fromRGB(150, 230, 170)
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.2, radius * 2, radius * 2)
	ring.CFrame = CFrame.new(base + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace.CurrentCamera
	task.delay(math.max(0, duration - 1), function()
		if ring.Parent then
			TweenService:Create(ring, TweenInfo.new(1), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(ring, duration + 0.2)
end

-- The heroes' skills.
local heroFx = {}

function heroFx.arcaneBurst(position: Vector3, radius: number)
	local flash = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.5, 1.5, 1.5), CFrame = CFrame.new(position), Color = Color3.fromRGB(140, 220, 255), Transparency = 0.1 })
	local light = Instance.new("PointLight")
	light.Color = flash.Color
	light.Range = radius * 2.5
	light.Brightness = 5
	light.Parent = flash
	fadeOut(flash, 0.35, Vector3.new(radius, radius, radius))
	ring(position, radius, Color3.fromRGB(120, 214, 255), 0.5)
	EffectsController.playSound("Spell_Impact", position, 1.2)
	local d = distanceToMe(position)
	if d < radius * 3 then
		EffectsController.shake(math.clamp(1 - d / (radius * 3), 0.1, 1) * 0.05)
	end
end

-- Earthsplitter: the ground breaks open along the line ahead, rocks thrown up as it goes.
function heroFx.earthsplitter(position: Vector3, direction: Vector3, range: number, width: number)
	local look = Vector3.new(direction.X, 0, direction.Z)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local ground = position - Vector3.new(0, 2.8, 0)
	EffectsController.playSound("Tremor", position, 1)
	EffectsController.playSound("Brute_Slam", position, 0.8)
	local d = distanceToMe(position)
	if d < 40 then
		EffectsController.shake(math.clamp(1 - d / 40, 0.1, 1) * 0.12)
	end
	local steps = math.max(4, math.floor(range / 3))
	for i = 1, steps do
		task.delay(i * 0.03, function()
			local at = ground + look * (i / steps * range)
			local crack = effectPart({
				Size = Vector3.new(width * 0.5, 0.3, 3.2),
				CFrame = CFrame.lookAt(at, at + look) * CFrame.Angles(0, math.rad((i % 2) * 12 - 6), 0),
				Color = Color3.fromRGB(70, 58, 46),
				Material = Enum.Material.Slate,
				Transparency = 0.05,
			})
			fadeOut(crack, 2.5)
			local rock = effectPart({
				Size = Vector3.new(0.7, 0.7, 0.7),
				CFrame = CFrame.new(at + Vector3.new(0, 1.2, 0)) * CFrame.Angles(i, i * 2, 0),
				Color = Color3.fromRGB(92, 84, 74),
				Material = Enum.Material.Rock,
			})
			fadeOut(rock, 0.6, Vector3.new(0.2, 0.2, 0.2))
			local dust = effectPart({
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(width * 0.6, width * 0.6, width * 0.6),
				CFrame = CFrame.new(at + Vector3.new(0, 0.8, 0)),
				Color = Color3.fromRGB(120, 108, 92),
				Material = Enum.Material.Fabric,
				Transparency = 0.6,
			})
			fadeOut(dust, 1.1, Vector3.new(width * 1.1, width * 0.9, width * 1.1))
		end)
	end
end

function heroFx.charge(position: Vector3, direction: Vector3, distance: number)
	EffectsController.playSound("Melee_Hit_Hard", position, 1)
	local look = Vector3.new(direction.X, 0, direction.Z)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	for i = 1, 5 do
		task.delay(i * 0.06, function()
			local at = position - Vector3.new(0, 2.6, 0) + look * (i / 5 * distance)
			local dust = effectPart({
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(2, 2, 2),
				CFrame = CFrame.new(at),
				Color = Color3.fromRGB(130, 118, 100),
				Material = Enum.Material.Fabric,
				Transparency = 0.6,
			})
			fadeOut(dust, 0.8, Vector3.new(4, 3, 4))
		end)
	end
end

-- Volley: the marked spot on the ground, then arrows falling into it.
function heroFx.volley(position: Vector3, radius: number, duration: number, delay: number)
	local mark = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(240, 196, 110),
		Material = Enum.Material.ForceField,
		Transparency = 0.3,
	})
	Debris:AddItem(mark, delay + duration + 0.2)
	EffectsController.playSound("Swing_Heavy", position, 0.7)
	task.delay(delay, function()
		local rng = Random.new()
		local ends = os.clock() + duration
		while os.clock() < ends do
			local angle = rng:NextNumber(0, math.pi * 2)
			local r = radius * math.sqrt(rng:NextNumber())
			local landing = position + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
			local fallFrom = landing + Vector3.new(rng:NextNumber(-4, 4), 34, rng:NextNumber(-4, 4))
			local arrow = effectPart({
				Size = Vector3.new(0.06, 0.06, 2.2),
				CFrame = CFrame.lookAt(fallFrom, landing),
				Color = Color3.fromRGB(184, 150, 102),
				Material = Enum.Material.Wood,
			})
			TweenService:Create(arrow, TweenInfo.new(0.3, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(landing + (fallFrom - landing).Unit * 1, landing - (fallFrom - landing).Unit) }):Play()
			Debris:AddItem(arrow, 1.6)
			if rng:NextNumber() < 0.3 then
				EffectsController.playSound("Whiz", landing, 0.6)
			end
			task.wait(0.06)
		end
	end)
end

function heroFx.frostNova(position: Vector3, radius: number)
	local ground = position - Vector3.new(0, 2.6, 0)
	ring(ground, radius, Color3.fromRGB(170, 226, 255), 0.6)
	local frost = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 2, 2),
		CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(210, 240, 255),
		Material = Enum.Material.Ice,
		Transparency = 0.2,
	})
	TweenService:Create(frost, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = Vector3.new(0.2, radius * 2, radius * 2) }):Play()
	task.delay(1.5, function()
		fadeOut(frost, 1.5)
	end)
	for i = 1, 10 do
		local angle = i / 10 * math.pi * 2
		local at = ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.7
		local shard = effectPart({
			Size = Vector3.new(0.5, 1.6, 0.5),
			CFrame = CFrame.new(at + Vector3.new(0, 0.6, 0)) * CFrame.Angles(math.rad(15), angle, 0),
			Color = Color3.fromRGB(190, 230, 255),
			Material = Enum.Material.Glass,
			Transparency = 0.3,
		})
		fadeOut(shard, 1.8)
	end
	EffectsController.playSound("Frost_Nova", position, 1)
end

-- A buff on someone: Unbreakable glows ember-orange round them, Quickdraw clicks.
function heroFx.selfBuff(character: Instance, id: any, duration: number)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	if id == "Unbreakable" then
		EffectsController.playSound("Tremor", torso.Position, 0.7)
		local light = Instance.new("PointLight")
		light.Name = "UnbreakableGlow"
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Range = 10
		light.Brightness = 1.2
		light.Parent = torso
		Debris:AddItem(light, duration)
	elseif id == "Quickdraw" then
		EffectsController.playSound("Slide_Rack", torso.Position, 1)
	end
end

function EffectsController.init()
	Remotes.get("ShotFx").OnClientEvent:Connect(function(shooter, weaponId, origin, direction, seed, extra)
		if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and typeof(seed) == "number" and typeof(weaponId) == "string" then
			shotFx(shooter, weaponId, origin, direction, seed, if typeof(extra) == "table" then extra else nil)
		end
	end)
	-- The final-surge siren belongs to the evac: whatever happens, it stops when that part of the run ends.
	local gameState = ReplicatedStorage:WaitForChild("GameState")
	gameState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = gameState:GetAttribute("Phase")
		if alarmSound and phase ~= "Surge" and phase ~= "Boarding" then
			alarmSound:Stop()
			alarmSound = nil
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind, data)
		data = if typeof(data) == "table" then data else {}
		if kind == "Explosion" and typeof(data.Position) == "Vector3" then
			explosion(data.Position, data.Radius or 15)
		elseif kind == "Flashbang" and typeof(data.Position) == "Vector3" then
			flashbang(data.Position, data.Radius or 20)
		elseif kind == "Fire" and typeof(data.Position) == "Vector3" then
			fire(data.Position, data.Radius or 10, data.Duration or 6)
		elseif kind == "HealBurst" and typeof(data.Position) == "Vector3" then
			-- Mending light breaking over the squad, or a healing bolt striking a squadmate.
			ring(data.Position, data.Radius or 12, Color3.fromRGB(120, 230, 150), 0.8)
			EffectsController.playSound("Spell_Heal", data.Position, if (data.Radius or 12) < 4 then 0.5 else 0.9)
		elseif kind == "Rally" and typeof(data.Position) == "Vector3" then
			ring(data.Position, data.Radius or 25, Color3.fromRGB(240, 200, 90), 0.9)
		elseif kind == "Shove" and typeof(data.Position) == "Vector3" then
			ring(data.Position, 6, Color3.fromRGB(230, 230, 220), 0.3)
			EffectsController.playSound("Melee_Hit", data.Position, 1)
		elseif kind == "Flare" and typeof(data.Position) == "Vector3" then
			local spark = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.4, 0.4), CFrame = CFrame.new(data.Position), Color = Color3.fromRGB(255, 80, 60) })
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 90, 70)
			light.Range = (data.Radius or 25) * 1.2
			light.Brightness = 2.5
			light.Shadows = true
			light.Parent = spark
			Debris:AddItem(spark, data.Duration or 10)
		elseif kind == "MeleeHit" and typeof(data.Position) == "Vector3" then
			-- Your own swings sound (and spark) the moment they land, from CombatFx.
			if data.Attacker == nil or data.Attacker ~= LocalPlayer.Character then
				EffectsController.playSound(if data.Shield then "Melee_Hit_Hard" else "Melee_Hit", data.Position, if data.Heavy then 1.2 else 0.9)
				EffectsController.burst("Essence", data.Position, if data.Heavy then 10 else 6)
			end
		elseif kind == "Parry" then
			EffectsController.playSound("Parry", nil, 1)
			EffectsController.shake(0.03)
		elseif kind == "ShieldBlock" and typeof(data.Position) == "Vector3" then
			-- A blow taken on a raised shield.
			EffectsController.playSound("Shield_Block", data.Position, 1)
		elseif kind == "BowDraw" and typeof(data.Character) == "Instance" and data.Character ~= LocalPlayer.Character then
			-- Someone else drawing a bow (your own draw plays as you press).
			local root = data.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and distanceToMe(root.Position) < 120 then
				EffectsController.playSound("Bow_Draw", root, 0.8)
			end
		elseif kind == "Fireball" and typeof(data.Position) == "Vector3" then
			EffectsController.playSound("Fireball", data.Position, 1)
		elseif kind == "MineClick" and typeof(data.Position) == "Vector3" then
			EffectsController.playSound("Mine_Click", data.Position, 1)
		elseif kind == "BeaconOn" and typeof(data.Position) == "Vector3" then
			EffectsController.playSound("Beacon_On", data.Position, 1)
			ring(data.Position, data.Radius or 50, Color3.fromRGB(255, 226, 178), 1.6)
		elseif kind == "BeaconOff" and typeof(data.Position) == "Vector3" then
			EffectsController.playSound("Beacon_Off", data.Position, 1)
		elseif kind == "Whiteout" then
			whiteout(data.On == true)
		elseif kind == "Station" and typeof(data.Model) == "Instance" and typeof(data.Radius) == "number" then
			stationZone(data.Model, data.Radius, if typeof(data.Duration) == "number" then data.Duration else 20, if typeof(data.Color) == "Color3" then data.Color else nil)
			if data.Sanctuary then
				EffectsController.playSound("Spell_Heal", data.Model:GetPivot().Position, 1)
			else
				EffectsController.playSound("Revived", data.Model:GetPivot().Position, 0.6)
			end
		elseif kind == "Banner" and typeof(data.Model) == "Instance" and typeof(data.Radius) == "number" then
			stationZone(data.Model, data.Radius, if typeof(data.Duration) == "number" then data.Duration else 20, Color3.fromRGB(240, 196, 110))
			EffectsController.playSound("Perk_Pick", data.Model:GetPivot().Position, 1)
		elseif kind == "ArcaneBurst" and typeof(data.Position) == "Vector3" then
			heroFx.arcaneBurst(data.Position, data.Radius or 9)
		elseif kind == "Earthsplitter" and typeof(data.Position) == "Vector3" and typeof(data.Direction) == "Vector3" then
			heroFx.earthsplitter(data.Position, data.Direction, data.Range or 24, data.Width or 6)
		elseif kind == "ShieldCharge" and typeof(data.Position) == "Vector3" and typeof(data.Direction) == "Vector3" then
			heroFx.charge(data.Position, data.Direction, data.Distance or 16)
		elseif kind == "Volley" and typeof(data.Position) == "Vector3" then
			heroFx.volley(data.Position, data.Radius or 10, data.Duration or 3, data.Delay or 0.5)
		elseif kind == "FrostNova" and typeof(data.Position) == "Vector3" then
			heroFx.frostNova(data.Position, data.Radius or 16)
		elseif kind == "Snare" and typeof(data.Position) == "Vector3" then
			ring(data.Position + Vector3.new(0, 0.2, 0), 3, Color3.fromRGB(120, 100, 80), 0.4)
			EffectsController.playSound("Trap_Burst", data.Position, 1)
		elseif kind == "SelfBuff" and typeof(data.Character) == "Instance" then
			heroFx.selfBuff(data.Character, data.Id, if typeof(data.Duration) == "number" then data.Duration else 6)
		elseif kind == "WaveStart" then
			-- The ground rumbles as the next wave comes.
			EffectsController.playSound("Tremor", nil, 0.55)
			EffectsController.shake(0.12)
		elseif kind == "PowerFail" then
			EffectsController.playSound("Power_Fail", nil, 1)
		elseif kind == "SupplyArrive" and typeof(data.Position) == "Vector3" then
			EffectsController.playSound("Supply_Arrive", data.Position, 1)
		elseif kind == "Alarm" then
			if data.On and not alarmSound then
				alarmSound = EffectsController.playSound("Alarm", nil, 0.6)
			elseif not data.On and alarmSound then
				alarmSound:Stop()
				alarmSound = nil
			end
		elseif kind == "Fracture" and data.Character == LocalPlayer.Character then
			EffectsController.playSound("Splint", nil, 0.6)
			EffectsController.shake(0.05)
		elseif kind == "Scrip" and typeof(data.Amount) == "number" then
			EffectsController.playSound("Scrip", nil, 1)
		elseif kind == "Deny" then
			EffectsController.playSound("UI_Error", nil, 1)
		elseif kind == "Bought" then
			EffectsController.playSound("Supply_Buy", nil, 1)
		elseif kind == "PerkTaken" then
			EffectsController.playSound("Perk_Pick", nil, 1)
		elseif kind == "DarkWarning" then
			EffectsController.playSound("Dark_Warning", nil, 1)
		elseif kind == "Phoenix" and data.Character == LocalPlayer.Character then
			EffectsController.playSound("Revived", nil, 1)
		end
	end)
	Remotes.get("Damaged").OnClientEvent:Connect(function(amount, _from, _limb, kind)
		if typeof(amount) == "number" then
			EffectsController.damageFlash(math.clamp(amount / 30, 0.15, 0.8))
			if kind ~= "Gas" then
				EffectsController.playSound("Hurt", nil, math.clamp(amount / 25, 0.4, 1))
			end
		end
	end)
	RunService.RenderStepped:Connect(updateScreen)
end

return EffectsController
