-- Sounds and visual effects on this client: your own sounds (2D) and positional ones, other players' and
-- bots' shots (ShotFx: tracers, muzzle flashes, gunshots that turn into distant thumps far away),
-- bullet impacts by material, explosions, flashbangs, fire, beacon, supply and evac effects (Fx), and
-- screen effects (damage flash, low health, concussion blur, the dark outside the light, gas).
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

-- Gun effects for someone else's shot (or a bot's).
local function shotFx(shooter: Instance?, weaponId: string, origin: Vector3, direction: Vector3, seed: number)
	if shooter == LocalPlayer.Character then
		return
	end
	local weapon = Weapons.get(weaponId)
	if not weapon then
		return
	end
	local muzzlePosition = origin
	if shooter and shooter:IsA("Model") then
		for _, child in shooter:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("Weapon") then
				local muzzle = child:FindFirstChild("Muzzle", true)
				if muzzle and muzzle:IsA("Attachment") then
					muzzlePosition = muzzle.WorldPosition
				end
			end
		end
	end
	local d = distanceToMe(muzzlePosition)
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

-- The trauma station's healing area, drawn on the ground while it runs.
local function stationZone(model: Instance, radius: number, duration: number)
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
	ring.Color = Color3.fromRGB(150, 230, 170)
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

function EffectsController.init()
	Remotes.get("ShotFx").OnClientEvent:Connect(function(shooter, weaponId, origin, direction, seed)
		if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and typeof(seed) == "number" and typeof(weaponId) == "string" then
			shotFx(shooter, weaponId, origin, direction, seed)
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
			ring(data.Position, data.Radius or 12, Color3.fromRGB(120, 230, 150), 0.8)
			EffectsController.playSound("Syringe", data.Position, 0.8)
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
			EffectsController.playSound("Melee_Hit", data.Position, if data.Heavy then 1.2 else 0.9)
		elseif kind == "Parry" then
			EffectsController.playSound("Parry", nil, 1)
			EffectsController.shake(0.03)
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
			stationZone(data.Model, data.Radius, if typeof(data.Duration) == "number" then data.Duration else 20)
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
