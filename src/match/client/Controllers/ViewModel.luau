-- The first-person view model: your gun (cloned from ReplicatedStorage.Assets) and your arms (copies of
-- your character's own R15 upper arms, lower arms and hands, wearing your shirt and the class kit's
-- sleeves), drawn in front of the camera every frame. Aiming lines the gun's own Sight marker up with the
-- centre of the screen; the palms reach the Grip and Support markers with two-bone IK (the hand runs on
-- straight from the forearm, and a shoulder reaches forward rather than overstretch the arm). Everything
-- moves procedurally: mouse sway, walk bob, the sprint pose, recoil springs, equip, reloads (magazine,
-- shell by shell, bolt, belt box), melee swings, blocking, medical items and throws, and the gun's moving
-- parts (slide, bolt, pump, magazine, cover). In third person only the flashlight is used (from your head).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared.Config.Weapons)
local Classes = require(Shared.Config.Classes)
local Spring = require(Shared.Combat.Spring)
local ClientState = require(Shared.UI.ClientState)
local ViewArms = require(Shared.UI.ViewArms)

local LocalPlayer = Players.LocalPlayer

local ViewModel = {}

-- Template space (grip at the origin, forward -Y, up -Z) → camera-aligned (forward -Z, up +Y).
local GUN_ROT = CFrame.Angles(math.pi / 2, 0, 0)
local UPPER_ARM = 1.55
local FOREARM = 1.45
-- Shoulders in camera space (below the bottom of the screen). An arm reaches at most REACH of its length;
-- further than that the shoulder moves forward instead (a straight arm makes the elbow jump about).
local SHOULDER_R = Vector3.new(0.85, -1.3, 0.3)
local SHOULDER_L = Vector3.new(-0.8, -1.3, 0.3)
local REACH = 0.95

-- Where the grip sits in front of the camera at the hip, per weapon type (camera space: x right, y up,
-- -z forward), and how far behind the Sight marker the eye sits when aiming. Checked with
-- tools/viewmodel_preview.py (Blender renders of these exact poses).
local DEFAULT_HIP: { [string]: Vector3 } = {
	Pistol = Vector3.new(0.38, -0.55, -1.55),
	SMG = Vector3.new(0.45, -0.62, -1.5),
	Rifle = Vector3.new(0.48, -0.64, -1.5),
	Shotgun = Vector3.new(0.48, -0.66, -1.45),
	Bolt = Vector3.new(0.48, -0.66, -1.45),
	DMR = Vector3.new(0.48, -0.66, -1.45),
	LMG = Vector3.new(0.52, -0.74, -1.4),
	Knife = Vector3.new(0.7, -0.75, -1.25),
	Blade = Vector3.new(0.7, -0.78, -1.2),
	Axe = Vector3.new(0.55, -1.05, -1.05),
}
local DEFAULT_RELIEF: { [string]: number } = {
	Pistol = 1.55,
	SMG = 1.25,
	Rifle = 1.35,
	Shotgun = 1.3,
	Bolt = 0.45,
	DMR = 0.45,
	LMG = 1.3,
}

type Motor = { Motor: Motor6D, Base: CFrame, Rot: CFrame }
type Action = { Kind: string, Start: number, Duration: number, Data: { [string]: any } }

local container: Model? = nil
local gun: Model? = nil
local main: BasePart? = nil
local mainOffset = CFrame.identity
local weapon: any = nil
local sightInGun = Vector3.zero
local supportInGun: Vector3? = nil
local muzzle: Attachment? = nil
local eject: Attachment? = nil
local motors: { [string]: Motor } = {}
local hiddenParts: { [BasePart]: number } = {}
-- First-person arms (see Shared.UI.ViewArms): per side the upper arm, lower arm and hand.
local segments: { [string]: ViewArms.Segment } = {}
local itemModel: Model? = nil

local sway = Spring.new(Vector3.zero, 90, 0.65)
local kickPos = Spring.new(Vector3.zero, 220, 0.6)
local kickRot = Spring.new(Vector3.zero, 200, 0.55)
local sprintAlpha = Spring.new(0, 70, 1)
local equipAlpha = Spring.new(0, 90, 1)
local blockAlpha = Spring.new(0, 120, 1)
local wallPush = Spring.new(0, 140, 1)
local action: Action? = nil
local fireAnim = 0 -- time of the last shot
local cycleUntil = 0
local slideLocked = false
local lastYaw, lastPitch = 0, 0
local bobPhase = 0
local smoothSpeed = 0 -- walking speed, smoothed so the bob doesn't flicker
local torch: Part? = nil
local torchOn = true
local updateTorch: (CFrame, Model) -> ()
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
local nextWallCheck = 0
local wallDistance = math.huge

local function ease(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

-- Piecewise keyframes: { {time 0-1, Vector3 pos, Vector3 rot-degrees}, ... } → eased pose at t.
local function keyed(keys: { any }, t: number): (Vector3, Vector3)
	if t <= keys[1][1] then
		return keys[1][2], keys[1][3]
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b[1] then
			local u = ease((t - a[1]) / math.max(1e-3, b[1] - a[1]))
			return a[2]:Lerp(b[2], u), a[3]:Lerp(b[3], u)
		end
	end
	local last = keys[#keys]
	return last[2], last[3]
end

local function rotDeg(v: Vector3): CFrame
	return CFrame.Angles(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
end

---------------------------------------------------------------------------------------------------
-- Building

local function buildArms()
	if not container then
		return
	end
	ViewArms.clear(segments)
	local class = Classes.get(LocalPlayer:GetAttribute("Class"))
	local sleeve = if class then class.Color:Lerp(Color3.fromRGB(40, 42, 40), 0.45) else Color3.fromRGB(70, 75, 65)
	segments = ViewArms.build(LocalPlayer.Character, container, UPPER_ARM, FOREARM, sleeve)
	ViewArms.dress(LocalPlayer.Character, container)
end

local function ensureContainer(): Model
	if container and container.Parent then
		return container
	end
	local model = Instance.new("Model")
	model.Name = "ViewModel"
	model.Parent = workspace.CurrentCamera
	container = model
	buildArms()
	return model
end

local function clearGun()
	if gun then
		gun:Destroy()
	end
	gun, main, muzzle, eject, supportInGun = nil, nil, nil, nil, nil
	motors = {}
	hiddenParts = {}
end

-- Shows `weaponId` in your hands (nil for empty hands).
function ViewModel.setWeapon(weaponId: string?)
	ensureContainer()
	clearGun()
	weapon = weaponId and Weapons.get(weaponId)
	slideLocked = false
	equipAlpha:reset(0)
	if not weapon then
		return
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local template = assets and assets:FindFirstChild(weapon.Model)
	if not template then
		return
	end
	local model = (template :: Model):Clone()
	model.Name = "Gun"
	-- The template sits at identity, so world positions are template positions.
	local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if not primary then
		model:Destroy()
		return
	end
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.CastShadow = false
			inst.Massless = true
			inst.Anchored = inst == primary
		elseif inst:IsA("Attachment") then
			if inst.Name == "Sight" then
				sightInGun = inst.WorldPosition
			elseif inst.Name == "Support" then
				supportInGun = inst.WorldPosition
			elseif inst.Name == "Muzzle" then
				muzzle = inst
			elseif inst.Name == "Eject" then
				eject = inst
			end
		elseif inst:IsA("Motor6D") then
			motors[inst.Name] = { Motor = inst, Base = inst.C0, Rot = inst.C0 - inst.C0.Position }
		end
	end
	if not model:FindFirstChild("Sight", true) then
		sightInGun = Vector3.new(0, 0, -0.5)
	end
	mainOffset = primary.CFrame
	main = primary
	model.Parent = container
	gun = model
	ViewModel.updateMagVisibility()
end

---------------------------------------------------------------------------------------------------
-- Actions

function ViewModel.fire(recoil: any, adsScale: number)
	local r = recoil or { Up = 1, Side = 0.3, Kick = 0.1, Roll = 1 }
	local s = adsScale
	kickPos:impulse(Vector3.new(0, 0, (r.Kick or 0.1) * 60 * s))
	kickRot:impulse(Vector3.new(math.rad(r.Up or 1) * 26 * s, math.rad((math.random() - 0.5) * 2 * (r.Side or 0.3)) * 22, math.rad((math.random() - 0.5) * 2 * (r.Roll or 1)) * 18))
	fireAnim = os.clock()
	if weapon and weapon.Cycle then
		cycleUntil = os.clock() + weapon.Cycle
	end
	-- Muzzle flash (at your character's own weapon in third person)
	local flashAt = ViewModel.muzzlePosition()
	if flashAt and container then
		local flash = Instance.new("Part")
		flash.Name = "Flash"
		flash.Shape = Enum.PartType.Ball
		flash.Size = Vector3.new(0.35, 0.35, 0.35)
		flash.Material = Enum.Material.Neon
		flash.Color = Color3.fromRGB(255, 200, 120)
		flash.Anchored = true
		flash.CanCollide = false
		flash.CanQuery = false
		flash.CastShadow = false
		flash.Transparency = 0.15
		flash.CFrame = CFrame.new(flashAt)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 120)
		light.Range = 14
		light.Brightness = 4
		light.Parent = flash
		flash.Parent = container
		Debris:AddItem(flash, 0.045)
	end
	-- A casing flies out of the port.
	if eject and weapon and weapon.Type ~= "Shotgun" and weapon.Type ~= "Bolt" and not ClientState.ThirdPerson then
		ViewModel.casing()
	end
end

function ViewModel.casing()
	if not eject then
		return
	end
	local camera = workspace.CurrentCamera
	local casing = Instance.new("Part")
	casing.Name = "Casing"
	casing.Shape = Enum.PartType.Cylinder
	casing.Size = Vector3.new(0.18, 0.06, 0.06)
	casing.Color = Color3.fromRGB(190, 150, 70)
	casing.Material = Enum.Material.Metal
	casing.CanQuery = false
	casing.CanTouch = false
	casing.CastShadow = false
	casing.CollisionGroup = "Deployables"
	casing.CFrame = CFrame.new(eject.WorldPosition) * camera.CFrame.Rotation
	casing.AssemblyLinearVelocity = camera.CFrame.RightVector * math.random(14, 20) + camera.CFrame.UpVector * math.random(8, 13) - camera.CFrame.LookVector * 2
	casing.AssemblyAngularVelocity = Vector3.new(math.random(-30, 30), math.random(-30, 30), math.random(-30, 30))
	casing.Parent = workspace:FindFirstChild("ClientEffects") or workspace
	Debris:AddItem(casing, 1.6)
end

function ViewModel.play(kind: string, duration: number, data: { [string]: any }?)
	action = { Kind = kind, Start = os.clock(), Duration = math.max(0.05, duration), Data = data or {} }
	if kind == "ReloadMag" or kind == "ReloadBox" or kind == "ReloadBolt" or kind == "ReloadShell" then
		if action.Data.Empty == false then
			slideLocked = false
		end
	end
end

function ViewModel.stopAction()
	action = nil
	if itemModel then
		itemModel:Destroy()
		itemModel = nil
	end
	ViewModel.updateMagVisibility()
end

function ViewModel.equip()
	equipAlpha:reset(0)
	equipAlpha.Target = 1
end

function ViewModel.setSlideLocked(locked: boolean)
	slideLocked = locked
end

-- Where shots leave the weapon: the view model's muzzle, or in third person the Muzzle of the weapon your
-- character holds (its head without one).
function ViewModel.muzzlePosition(): Vector3?
	if ClientState.ThirdPerson then
		local character = LocalPlayer.Character
		if not character then
			return nil
		end
		for _, child in character:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("Weapon") then
				local found = child:FindFirstChild("Muzzle", true)
				if found and found:IsA("Attachment") then
					return found.WorldPosition
				end
			end
		end
		local head = character:FindFirstChild("Head")
		return if head and head:IsA("BasePart") then head.Position else nil
	end
	return muzzle and muzzle.WorldPosition
end

function ViewModel.updateMagVisibility()
	for part in hiddenParts do
		if part.Parent then
			part.Transparency = 0
		end
	end
	hiddenParts = {}
end

local function setPartTransparency(name: string, value: number)
	local m = motors[name]
	if m and m.Motor.Part1 then
		local part = m.Motor.Part1 :: BasePart
		part.Transparency = value
		hiddenParts[part] = value
	end
end

-- Moves a moving part by a template-space offset (and an optional rotation about its own frame).
local function moveMotor(name: string, offset: Vector3, rotation: CFrame?)
	local m = motors[name]
	if not m then
		return
	end
	local mainRot = mainOffset.Rotation
	local localOffset = mainRot:VectorToObjectSpace(offset)
	m.Motor.C0 = (m.Base + localOffset) * (rotation or CFrame.identity)
end

local function resetMotors()
	for _, m in motors do
		m.Motor.C0 = m.Base
	end
end

local function makeItem(kind: string): Model
	local model = Instance.new("Model")
	model.Name = "Item"
	local function p(size: Vector3, color: Color3, cf: CFrame, shape: Enum.PartType?)
		local part = Instance.new("Part")
		part.Size = size
		part.Color = color
		part.Shape = shape or Enum.PartType.Block
		part.CFrame = cf
		part.Material = Enum.Material.Plastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = model
	end
	if kind == "Bandage" or kind == "TraumaPad" then
		p(Vector3.new(0.5, 0.36, 0.36), Color3.fromRGB(235, 232, 220), CFrame.identity, Enum.PartType.Cylinder)
	elseif kind == "Splint" then
		p(Vector3.new(0.12, 0.12, 1.4), Color3.fromRGB(150, 110, 70), CFrame.new(-0.15, 0, 0))
		p(Vector3.new(0.12, 0.12, 1.4), Color3.fromRGB(150, 110, 70), CFrame.new(0.15, 0, 0))
	elseif kind == "Medkit" then
		p(Vector3.new(1.0, 0.7, 0.45), Color3.fromRGB(70, 110, 70), CFrame.identity)
		p(Vector3.new(0.4, 0.12, 0.47), Color3.fromRGB(235, 235, 230), CFrame.identity)
		p(Vector3.new(0.12, 0.4, 0.47), Color3.fromRGB(235, 235, 230), CFrame.identity)
	elseif kind == "Adrenaline" then
		p(Vector3.new(0.7, 0.1, 0.1), Color3.fromRGB(230, 200, 60), CFrame.identity, Enum.PartType.Cylinder)
	else
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local template = assets and assets:FindFirstChild(kind)
		if template then
			local clone = (template :: Model):Clone()
			for _, part in clone:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CastShadow = false
					part.Parent = model
				end
			end
			clone:Destroy()
		else
			p(Vector3.new(0.4, 0.4, 0.4), Color3.fromRGB(70, 80, 60), CFrame.identity, Enum.PartType.Ball)
		end
	end
	model.WorldPivot = CFrame.identity
	model.Parent = container
	return model
end

---------------------------------------------------------------------------------------------------
-- Per frame

-- Two-bone IK: the elbow for an upper arm `a` and lower arm `b` from `shoulder` to `target`, bent towards
-- `pole` (all in world space).
local function solveArm(shoulder: Vector3, target: Vector3, pole: Vector3, a: number, b: number): Vector3
	local toTarget = target - shoulder
	local dir = if toTarget.Magnitude > 1e-4 then toTarget.Unit else Vector3.new(0, 0, -1)
	local distance = math.clamp(toTarget.Magnitude, math.abs(a - b) + 0.01, a + b - 0.01)
	local cosA = (a * a + distance * distance - b * b) / (2 * a * distance)
	local angle = math.acos(math.clamp(cosA, -1, 1))
	local poleDir = pole - dir * pole:Dot(dir)
	if poleDir.Magnitude < 1e-3 then
		poleDir = Vector3.new(0, -1, 0) + dir * dir.Y
	end
	poleDir = poleDir.Unit
	return shoulder + (dir * math.cos(angle) + poleDir * math.sin(angle)) * a
end

-- One arm: the palm's centre goes to `hand` and the hand runs on straight from the forearm; the two-bone
-- IK (upper arm, then forearm plus half a hand) finds the elbow. A target further than REACH of the arm
-- moves the shoulder forward instead, so the arm never snaps straight and the elbow stays still.
local function drawArm(side: string, shoulder: Vector3, hand: CFrame, pole: Vector3, right: Vector3)
	local handSegment = segments[side .. "Hand"]
	local palm = hand.Position
	local handLength = ViewArms.length(handSegment)
	local lower = FOREARM + handLength / 2
	local reach = (UPPER_ARM + lower) * REACH
	local toPalm = palm - shoulder
	if toPalm.Magnitude > reach then
		shoulder += toPalm.Unit * (toPalm.Magnitude - reach)
	end
	local elbow = solveArm(shoulder, palm, pole, UPPER_ARM, lower)
	local along = palm - elbow
	local dir = if along.Magnitude > 1e-3 then along.Unit else Vector3.new(0, 0, -1)
	local wrist = palm - dir * (handLength / 2)
	ViewArms.place(segments[side .. "Upper"], shoulder, elbow, right)
	ViewArms.place(segments[side .. "Lower"], elbow, wrist, hand.RightVector)
	ViewArms.place(handSegment, wrist, palm + dir * (handLength / 2), hand.RightVector)
end

local function setArmsVisible(visible: boolean)
	for _, segment in segments do
		ViewArms.setVisible(segment, visible)
	end
end

local function setGunHidden(hidden: boolean)
	if main and gun then
		local value = if hidden then 1 else 0
		for _, part in gun:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = value
			end
		end
	end
end

-- `third`: the camera is behind you, so only the flashlight is used (your character holds its own weapon).
function ViewModel.update(dt: number, camera: CFrame, third: boolean?)
	local model = ensureContainer()
	local character = LocalPlayer.Character
	local downed = character and character:GetAttribute("Downed")
	if not character or character:GetAttribute("Dead") or ClientState.Spectating then
		model.Parent = nil
		return
	end
	model.Parent = workspace.CurrentCamera
	updateTorch(camera, character, third == true)
	local t = os.clock()
	if third then
		setGunHidden(true)
		setArmsVisible(false)
		if itemModel then
			for _, part in itemModel:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 1
				end
			end
		end
		if action and t - action.Start >= action.Duration then
			ViewModel.stopAction()
		end
		lastYaw, lastPitch = camera:ToOrientation()
		return
	end
	-- Mouse sway: the gun lags behind turns.
	local rx, ry = camera:ToOrientation()
	local dYaw = (ry - lastYaw + math.pi) % (2 * math.pi) - math.pi
	local dPitch = rx - lastPitch
	lastYaw, lastPitch = ry, rx
	local adsA = ease(ClientState.AdsAlpha)
	local swayScale = 1 - adsA * 0.75
	sway:impulse(Vector3.new(-dPitch * 6, -dYaw * 6, -dYaw * 4) * swayScale)
	local swayV = sway:step(dt)
	-- Sprinting pose
	sprintAlpha.Target = if ClientState.Sprinting and not ClientState.ADS then 1 else 0
	local sprint = sprintAlpha:step(dt)
	local equip = equipAlpha:step(dt)
	blockAlpha.Target = if ClientState.Blocking then 1 else 0
	local block = blockAlpha:step(dt)
	local kp = kickPos:step(dt)
	local kr = kickRot:step(dt)
	-- Walk bob
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local speed = 0
	if root then
		local v = root.AssemblyLinearVelocity
		speed = Vector3.new(v.X, 0, v.Z).Magnitude
	end
	smoothSpeed += (speed - smoothSpeed) * math.min(1, dt * 8)
	bobPhase += dt * smoothSpeed * 0.62
	local bobScale = math.clamp(smoothSpeed / 14, 0, 1.4) * (1 - adsA * 0.85)
	local bob = Vector3.new(math.cos(bobPhase) * 0.035, -math.abs(math.sin(bobPhase)) * 0.03, 0) * bobScale
	local bobRoll = math.sin(bobPhase) * 1.2 * bobScale
	-- Breathing (and scope drift unless holding breath)
	local breath = Vector3.new(math.sin(t * 0.8) * 0.004, math.sin(t * 1.6) * 0.006, 0)
	local drift = Vector3.zero
	if weapon and weapon.Scope and adsA > 0.5 and not ClientState.HoldBreath then
		drift = Vector3.new(math.sin(t * 0.7) * 0.25, math.sin(t * 1.1 + 0.6) * 0.18, 0)
	end
	-- Pose
	local wtype = weapon and weapon.Type or "Rifle"
	local view = weapon and weapon.View or {}
	local hip = view.Hip or DEFAULT_HIP[wtype] or DEFAULT_HIP.Rifle
	local isMelee = weapon and weapon.Kind == "Melee"
	local hipRot = if isMelee
		then (if wtype == "Axe" then rotDeg(Vector3.new(68, -8, -38)) else rotDeg(Vector3.new(62, -14, -18)))
		else rotDeg(Vector3.new(0, 2.5, -2))
	local relief = view.EyeRelief or DEFAULT_RELIEF[wtype] or 1
	local sightCam = GUN_ROT:PointToWorldSpace(sightInGun)
	local adsPos = Vector3.new(0, 0, -relief) - sightCam
	local pos = if isMelee then hip else hip:Lerp(adsPos, adsA)
	local rot = if isMelee then hipRot else hipRot:Lerp(CFrame.identity, adsA)
	-- Sprint: muzzle down and across
	if sprint > 0.001 then
		local sprintPos = if isMelee then Vector3.new(0.05, -0.1, 0.15) elseif wtype == "Pistol" then Vector3.new(-0.1, -0.25, 0.25) else Vector3.new(-0.2, -0.12, 0.25)
		local sprintRot = if isMelee then Vector3.new(-25, 10, 10) elseif wtype == "Pistol" then Vector3.new(-45, 10, 0) else Vector3.new(-18, 40, 18)
		pos += sprintPos * sprint
		rot = rot * rotDeg(sprintRot * sprint)
	end
	-- Block: weapon across the face
	if block > 0.001 then
		pos += Vector3.new(-0.35, 0.35, 0.25) * block
		rot = rot * rotDeg(Vector3.new(10, 20, -70) * block)
	end
	-- Downed: low and canted
	if downed then
		pos += Vector3.new(0.05, -0.2, 0.1)
		rot = rot * rotDeg(Vector3.new(-5, 0, -25))
	end
	-- Equip: rise from below
	pos += Vector3.new(0, -0.9 * (1 - equip), 0.2 * (1 - equip))
	rot = rot * rotDeg(Vector3.new(-55 * (1 - equip), 0, 15 * (1 - equip)))
	-- Actions
	local leftOverride: CFrame? = nil
	local rightHidden = false
	local gunHidden = false
	resetMotors()
	-- Moving parts after shots
	local sinceShot = t - fireAnim
	if motors.Slide then
		if slideLocked then
			moveMotor("Slide", Vector3.new(0, 0.18, 0))
		elseif sinceShot < 0.09 then
			local k = if sinceShot < 0.03 then sinceShot / 0.03 else 1 - (sinceShot - 0.03) / 0.06
			moveMotor("Slide", Vector3.new(0, 0.18 * k, 0))
		end
	end
	if motors.Bolt and weapon and weapon.Type ~= "Bolt" and sinceShot < 0.08 then
		local k = if sinceShot < 0.025 then sinceShot / 0.025 else 1 - (sinceShot - 0.025) / 0.055
		moveMotor("Bolt", Vector3.new(0, 0.12 * k, 0))
	end
	if weapon and weapon.Cycle and t < cycleUntil and not action then
		local c = 1 - (cycleUntil - t) / weapon.Cycle
		if weapon.Type == "Shotgun" and motors.Pump then
			local k = if c < 0.35 then 0 elseif c < 0.6 then (c - 0.35) / 0.25 elseif c < 0.85 then 1 - (c - 0.6) / 0.25 else 0
			moveMotor("Pump", Vector3.new(0, 0.38 * ease(k), 0))
			rot = rot * rotDeg(Vector3.new(4 * ease(k), 0, 0))
			if supportInGun then
				leftOverride = nil
			end
		elseif weapon.Type == "Bolt" and motors.Bolt then
			local lift = if c < 0.25 then c / 0.25 elseif c < 0.75 then 1 else 1 - (c - 0.75) / 0.25
			local back = if c < 0.25 then 0 elseif c < 0.5 then (c - 0.25) / 0.25 elseif c < 0.75 then 1 - (c - 0.5) / 0.25 else 0
			moveMotor("Bolt", Vector3.new(0, 0.38 * ease(back), 0), CFrame.Angles(0, math.rad(-65 * ease(lift)), 0))
			rot = rot * rotDeg(Vector3.new(3, 0, 6 * ease(lift)))
		end
	end
	local a = action
	if a then
		local u = (t - a.Start) / a.Duration
		if u >= 1 then
			ViewModel.stopAction()
			a = nil
		else
			local kind = a.Kind
			if kind == "ReloadMag" or kind == "ReloadBox" then
				local empty = a.Data.Empty == true
				local keys = {
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.15, Vector3.new(-0.05, 0.05, 0.1), Vector3.new(12, 0, 28) },
					{ 0.75, Vector3.new(-0.05, 0.05, 0.1), Vector3.new(12, 0, 28) },
					{ 0.88, if empty then Vector3.new(0, 0.02, 0.05) else Vector3.zero, if empty then Vector3.new(6, 8, 10) else Vector3.zero },
					{ 1, Vector3.zero, Vector3.zero },
				}
				local p, r = keyed(keys, u)
				pos += p
				rot = rot * rotDeg(r)
				local part = if kind == "ReloadBox" then "Magazine" else "Magazine"
				-- Old mag out (0.2-0.4), new one in (0.5-0.72), charging handle on an empty reload.
				if u < 0.2 then
					moveMotor(part, Vector3.zero)
				elseif u < 0.42 then
					local k = (u - 0.2) / 0.22
					moveMotor(part, Vector3.new(0, 0.2 * k, 1.6 * ease(k)))
					setPartTransparency(part, if k > 0.8 then 1 else 0)
				elseif u < 0.5 then
					moveMotor(part, Vector3.new(0, 0, 1.6))
					setPartTransparency(part, 1)
				elseif u < 0.72 then
					local k = (u - 0.5) / 0.22
					moveMotor(part, Vector3.new(0, 0.1 * (1 - k), 1.4 * (1 - ease(k))))
					setPartTransparency(part, 0)
				else
					moveMotor(part, Vector3.zero)
					setPartTransparency(part, 0)
				end
				if kind == "ReloadBox" and motors.Cover then
					local open = if u < 0.12 then u / 0.12 elseif u < 0.8 then 1 elseif u < 0.9 then 1 - (u - 0.8) / 0.1 else 0
					moveMotor("Cover", Vector3.zero, CFrame.Angles(math.rad(70 * ease(open)), 0, 0))
				end
				if empty and u > 0.78 and u < 0.92 and motors.Bolt then
					local k = (u - 0.78) / 0.14
					moveMotor("Bolt", Vector3.new(0, 0.22 * math.sin(k * math.pi), 0))
				end
				if empty and u > 0.8 and motors.Slide then
					slideLocked = false
				end
				-- The left hand follows the magazine to the pouch and back.
				if main and motors[part] and motors[part].Motor.Part1 then
					local magPart = motors[part].Motor.Part1 :: BasePart
					if u > 0.18 and u < 0.74 then
						leftOverride = magPart.CFrame * CFrame.new(0, 0, 0)
					end
				end
			elseif kind == "ReloadShell" then
				-- One shell per PerRound: the left hand pushes shells into the tube.
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.08, Vector3.new(0.05, 0.08, 0.05), Vector3.new(8, 0, -30) },
					{ 0.92, Vector3.new(0.05, 0.08, 0.05), Vector3.new(8, 0, -30) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
				local per = a.Data.PerRound or 0.5
				local elapsed = t - a.Start - (a.Data.Opening or 0.3)
				if elapsed > 0 and main then
					local phase = (elapsed % per) / per
					local push = math.sin(phase * math.pi)
					leftOverride = main.CFrame * CFrame.new(0.05, -0.6 - 0.25 * push, 0.35)
				end
			elseif kind == "ReloadBolt" then
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.12, Vector3.new(0, 0.05, 0.1), Vector3.new(10, 0, 22) },
					{ 0.85, Vector3.new(0, 0.05, 0.1), Vector3.new(10, 0, 22) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
				if motors.Bolt then
					local open = if u < 0.18 then u / 0.18 elseif u < 0.8 then 1 elseif u < 0.92 then 1 - (u - 0.8) / 0.12 else 0
					moveMotor("Bolt", Vector3.new(0, 0.38 * ease(open), 0), CFrame.Angles(0, math.rad(-65 * ease(math.min(1, open * 1.5))), 0))
				end
				if main and u > 0.2 and u < 0.78 then
					local phase = ((u - 0.2) / 0.58 * 5) % 1
					leftOverride = main.CFrame * CFrame.new(0.05, -0.35 - 0.1 * math.sin(phase * math.pi), -0.45)
				end
			elseif kind == "MeleeLight" or kind == "MeleeLight2" then
				local mirror = if kind == "MeleeLight2" then -1 else 1
				local impact = a.Data.Impact or 0.4
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ impact * 0.6, Vector3.new(0.35 * mirror, 0.3, 0.15), Vector3.new(15, -40 * mirror, 30 * mirror) },
					{ impact, Vector3.new(-0.25 * mirror, -0.05, -0.35), Vector3.new(-20, 35 * mirror, -45 * mirror) },
					{ impact + 0.25, Vector3.new(-0.5 * mirror, -0.35, -0.1), Vector3.new(-30, 60 * mirror, -60 * mirror) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
			elseif kind == "MeleeHeavy" then
				local impact = a.Data.Impact or 0.5
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ impact * 0.75, Vector3.new(0.05, 0.55, 0.35), Vector3.new(60, -5, -10) },
					{ impact, Vector3.new(-0.05, -0.25, -0.45), Vector3.new(-55, 5, 5) },
					{ impact + 0.2, Vector3.new(-0.1, -0.45, -0.25), Vector3.new(-70, 10, 10) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
			elseif kind == "UseItem" then
				gunHidden = true
				rightHidden = false
				if not itemModel then
					itemModel = makeItem(a.Data.Item or "Bandage")
				end
				local wobble = math.sin(u * math.pi * 6) * 0.06
				local itemCam = CFrame.new(0.05 + wobble, -0.55 - 0.1 * math.sin(u * math.pi), -1.25) * rotDeg(Vector3.new(-15, 20 + wobble * 120, 10))
				local itemWorld = camera * itemCam
				if itemModel then
					itemModel:PivotTo(itemWorld)
				end
				leftOverride = itemWorld * CFrame.new(-0.25, -0.05, 0)
			elseif kind == "Throw" then
				gunHidden = true
				if not itemModel then
					itemModel = makeItem(a.Data.Item or "Frag")
				end
				local p, r = keyed({
					{ 0, Vector3.new(0.45, -0.6, -1.1), Vector3.zero },
					{ 0.4, Vector3.new(0.6, 0.15, 0.1), Vector3.new(40, 0, -10) },
					{ 0.55, Vector3.new(0.2, -0.1, -1.6), Vector3.new(-40, 0, 0) },
					{ 1, Vector3.new(0.45, -1.2, -1.0), Vector3.new(-30, 0, 0) },
				}, u)
				local handCam = CFrame.new(p) * rotDeg(r)
				if itemModel then
					itemModel:PivotTo(camera * handCam)
					for _, part in itemModel:GetDescendants() do
						if part:IsA("BasePart") then
							part.Transparency = if u > 0.55 then 1 else 0
						end
					end
				end
			end
		end
	end
	-- Keep the gun out of walls.
	if t >= nextWallCheck then
		nextWallCheck = t + 0.05
		local exclude: { Instance } = { model }
		if character then
			table.insert(exclude, character)
		end
		local folder = workspace:FindFirstChild("ClientEffects")
		if folder then
			table.insert(exclude, folder)
		end
		local infected = workspace:FindFirstChild("Infected")
		if infected then
			table.insert(exclude, infected)
		end
		wallParams.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(camera.Position, camera.LookVector * 2.6, wallParams)
		wallDistance = if hit then hit.Distance else math.huge
	end
	wallPush.Target = if wallDistance < 2.6 then (2.6 - wallDistance) else 0
	local push = wallPush:step(dt)
	pos += Vector3.new(0, -0.15 * push, 0.55 * push)
	rot = rot * rotDeg(Vector3.new(-25 * math.min(1, push), 15 * math.min(1, push), 0))
	-- Final: sway, bob, breath, recoil
	local final = CFrame.new(pos + bob + breath + kp * Vector3.new(1, 1, 1) * 0.02)
		* rot
		* CFrame.Angles(swayV.X * 0.06 + kr.X * 0.02 + math.rad(drift.Y), swayV.Y * 0.06 + kr.Y * 0.02 + math.rad(drift.X), swayV.Z * 0.05 + kr.Z * 0.02 + math.rad(bobRoll))
	local gunWorld = camera * final * GUN_ROT
	-- Behind a scope the HUD draws the scope picture; the gun and arms would only block it.
	local scopedIn = weapon ~= nil and weapon.Scope == true and ClientState.AdsAlpha > 0.92
	if scopedIn then
		gunHidden = true
	end
	if main and gun then
		main.CFrame = gunWorld * mainOffset
		setGunHidden(gunHidden)
	end
	-- Arms
	if scopedIn or (not weapon and not (a and a.Kind == "UseItem")) then
		setArmsVisible(false)
		return
	end
	setArmsVisible(true)
	local shoulderR = camera:PointToWorldSpace(SHOULDER_R)
	local shoulderL = camera:PointToWorldSpace(SHOULDER_L)
	local down = camera:VectorToWorldSpace(Vector3.new(0.35, -1, 0.3))
	local downL = camera:VectorToWorldSpace(Vector3.new(-0.5, -1, 0.3))
	-- Right hand wraps the grip: palm centre a little below and behind the grip point.
	local rightHand = gunWorld * CFrame.new(0.02, 0.08, 0.12)
	if gunHidden and a and a.Kind == "Throw" and itemModel then
		rightHand = itemModel:GetPivot()
	elseif gunHidden then
		rightHand = camera * CFrame.new(0.5, -0.95, -1.0)
	end
	local leftHand: CFrame
	if leftOverride then
		leftHand = leftOverride
	elseif supportInGun and not gunHidden then
		leftHand = gunWorld * CFrame.new(supportInGun) * CFrame.new(0, 0, 0.12)
	elseif weapon and weapon.Kind == "Melee" and wtype ~= "Axe" then
		leftHand = camera * CFrame.new(-0.55, -1.05, -0.9) * rotDeg(Vector3.new(20, 0, 30))
	else
		leftHand = gunWorld * CFrame.new(-0.12, 0.1, 0.18)
	end
	drawArm("R", shoulderR, rightHand, down, camera.RightVector)
	drawArm("L", shoulderL, leftHand, downL, camera.RightVector)
	if rightHidden then
		ViewArms.setVisible(segments.RHand, false)
	end
end

-- Your own flashlight hangs off the camera so it points where you look (L toggles it); in third person it
-- shines from your head where the camera looks. The one the server puts on your head (for everyone else
-- to see) is turned off on your screen.
updateTorch = function(camera: CFrame, character: Model, third: boolean)
	if not torch then
		local part = Instance.new("Part")
		part.Name = "Torch"
		part.Size = Vector3.new(0.1, 0.1, 0.1)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		local light = Instance.new("SpotLight")
		light.Name = "Beam"
		light.Face = Enum.NormalId.Front
		light.Angle = 52
		light.Range = 70
		light.Brightness = 2.6
		light.Color = Color3.fromRGB(255, 240, 215)
		light.Shadows = true
		light.Parent = part
		local spill = Instance.new("PointLight")
		spill.Range = 8
		spill.Brightness = 0.5
		spill.Color = Color3.fromRGB(255, 235, 210)
		spill.Parent = part
		part.Parent = container
		torch = part
	end
	local t = torch :: Part
	local head = character:FindFirstChild("Head")
	if third and head and head:IsA("BasePart") then
		t.CFrame = CFrame.new(head.Position) * camera.Rotation * CFrame.new(0.25, 0.1, -0.9)
	else
		t.CFrame = camera * CFrame.new(0.35, -0.25, -0.6)
	end
	for _, light in t:GetChildren() do
		if light:IsA("Light") then
			light.Enabled = torchOn
		end
	end
	local headLight = head and head:FindFirstChild("Flashlight")
	if headLight then
		for _, light in headLight:GetChildren() do
			if light:IsA("Light") and light.Enabled then
				light.Enabled = false
			end
		end
	end
end

-- Takes the arms, gun and camera flashlight out of the world (dead or spectating).
function ViewModel.hide()
	if container and container.Parent then
		container.Parent = nil
	end
end

function ViewModel.toggleTorch()
	torchOn = not torchOn
end

function ViewModel.init()
	ensureContainer()
	local folder = workspace:FindFirstChild("ClientEffects") or Instance.new("Folder")
	folder.Name = "ClientEffects"
	folder.Parent = workspace
	LocalPlayer:GetAttributeChangedSignal("Class"):Connect(function()
		if container then
			buildArms()
		end
	end)
	local rebuildQueued = false
	local function rebuildSoon()
		if rebuildQueued then
			return
		end
		rebuildQueued = true
		task.delay(0.3, function()
			rebuildQueued = false
			buildArms()
		end)
	end
	local function watchCharacter(character: Model)
		character.ChildAdded:Connect(function(child)
			if child.Name == "Kit" or string.find(child.Name, "Arm") or string.find(child.Name, "Hand") then
				rebuildSoon()
			end
		end)
		rebuildSoon()
	end
	LocalPlayer.CharacterAdded:Connect(function(character)
		action = nil
		if itemModel then
			itemModel:Destroy()
			itemModel = nil
		end
		watchCharacter(character)
	end)
	LocalPlayer.CharacterAppearanceLoaded:Connect(rebuildSoon)
	if LocalPlayer.Character then
		watchCharacter(LocalPlayer.Character)
	end
end

return ViewModel
