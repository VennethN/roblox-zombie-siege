-- The first-person view model: your weapon (cloned from ReplicatedStorage.Assets) and your arms (copies of
-- your character's own R15 upper arms, lower arms and hands, wearing your shirt and the hero kit's
-- sleeves), drawn in front of the camera every frame. Aiming lines the weapon's own Sight marker up with
-- the centre of the screen; the palms reach the Grip and Support markers with two-bone IK (the hand runs on
-- straight from the forearm, and a shoulder reaches forward rather than overstretch the arm). Everything
-- moves procedurally: mouse sway, walk bob, the sprint pose, recoil springs, equip, reloads, melee swings,
-- blocking, medical items and throws, and the weapon's moving parts.
--
-- The heroes' weapons (docs/FANTASY.md) have poses of their own: the buster sword rests on the right
-- shoulder in both hands (Grip and Support) and sweeps wide or comes down overhead; the longbow sits in the
-- LEFT hand at its grip while the right hand draws the string (the String part gives way to two strands
-- pulled to the nock) with an arrow nocked, coming up to the eye as it is drawn; the rune staff is held in
-- both hands, its crystal brightening as a heavy bolt charges; the arming sword is in the right hand and the
-- kite shield on the left forearm, raised in front while blocking and thrust out for the bash; the twin
-- flintlocks are one per hand, fired hand over hand; the hand crossbow is in the right hand with the left
-- under its fore-stock, its string snapping forward when it shoots and spanned again on the reload. In
-- third person only the flashlight is used (from your head).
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
	Sword = Vector3.new(0.68, -0.8, -1.2),
	Mace = Vector3.new(0.68, -0.8, -1.2),
	Crossbow = Vector3.new(0.4, -0.56, -1.5),
	Twin = Vector3.new(0.42, -0.58, -1.5),
}
local DEFAULT_RELIEF: { [string]: number } = {
	Pistol = 1.55,
	SMG = 1.25,
	Rifle = 1.35,
	Shotgun = 1.3,
	Bolt = 0.45,
	DMR = 0.45,
	LMG = 1.3,
	Crossbow = 1.45,
	Twin = 1.6,
	Bow = 0.45,
}

type Motor = { Motor: Motor6D, Base: CFrame, Rot: CFrame }
type Action = { Kind: string, Start: number, Duration: number, Data: { [string]: any } }

-- Pose helpers for the heroes' weapons: a weapon frame in camera space whose forward is `forward` and whose
-- up is `up` (orthogonalised), at `position`.
local function pose(position: Vector3, forward: Vector3, up: Vector3): CFrame
	return CFrame.new(position) * CFrame.lookAt(Vector3.zero, forward, up).Rotation
end

-- The buster sword: resting on the right shoulder, the light swings sweeping wide (right to left, then
-- back), the overhead heavy, and a guard across the body.
local GS_IDLE = pose(Vector3.new(0.6, -0.78, -0.95), Vector3.new(0.15, 0.8, 0.55), Vector3.new(-0.1, -0.55, 0.8))
local GS_SPRINT = pose(Vector3.new(0.55, -0.95, -0.8), Vector3.new(0.25, 0.75, 0.6), Vector3.new(-0.1, -0.6, 0.8))
local GS_GUARD = pose(Vector3.new(0.2, -0.38, -1.2), Vector3.new(-1, 0.25, -0.1), Vector3.new(0, 0, 1))
local GS_LIGHT = {
	{ pose(Vector3.new(0.85, -0.5, -0.75), Vector3.new(0.9, 0.3, 0.3), Vector3.new(0, 0.1, 1)),
		pose(Vector3.new(0.2, -0.5, -1.3), Vector3.new(0.15, 0.1, -1), Vector3.new(1, 0, 0.15)),
		pose(Vector3.new(-0.45, -0.6, -1.0), Vector3.new(-0.95, -0.05, -0.2), Vector3.new(0.2, 0, -1)) },
	{ pose(Vector3.new(-0.5, -0.45, -0.8), Vector3.new(-0.9, 0.3, 0.3), Vector3.new(0, 0.1, 1)),
		pose(Vector3.new(0.1, -0.5, -1.3), Vector3.new(-0.15, 0.1, -1), Vector3.new(-1, 0, 0.15)),
		pose(Vector3.new(0.8, -0.6, -0.95), Vector3.new(0.95, -0.05, -0.2), Vector3.new(-0.2, 0, -1)) },
}
local GS_HEAVY = {
	pose(Vector3.new(0.25, 0.05, -0.55), Vector3.new(0.05, 0.65, 0.75), Vector3.new(0, -0.75, 0.65)),
	pose(Vector3.new(0.15, -0.35, -1.25), Vector3.new(0, -0.34, -0.94), Vector3.new(0, 0.94, -0.34)),
	pose(Vector3.new(0.15, -0.75, -1.1), Vector3.new(0, -0.87, -0.5), Vector3.new(0, 0.5, -0.87)),
}
-- The kite shield on the left forearm: carried low at the left, raised in front, thrust out.
local SHIELD_LOW = pose(Vector3.new(-0.45, -1.4, -1.35), Vector3.new(0.85, 0.2, -0.45), Vector3.new(0, 1, 0))
local SHIELD_UP = pose(Vector3.new(-0.05, -1.15, -1.45), Vector3.new(1, 0.12, 0.2), Vector3.new(0, 1, 0))
local SHIELD_BASH = pose(Vector3.new(0.0, -1.05, -2.1), Vector3.new(1, 0.12, 0.1), Vector3.new(0, 1, 0))
-- The longbow in the left hand, canted a little, and the rune staff in both hands.
local BOW_HIP = pose(Vector3.new(-0.32, -0.5, -2.0), Vector3.new(0.08, 0.06, -1), Vector3.new(-0.22, 1, 0))
local BOW_NOCK_HAND = Vector3.new(0.55, -1.0, -0.7) -- where the right hand fetches the next arrow
local STAFF_HIP = pose(Vector3.new(0.45, -0.95, -1.1), Vector3.new(-0.25, 0.75, -0.6), Vector3.new(0, 0, 1))
local STAFF_FOCUS = pose(Vector3.new(0.22, -0.85, -1.3), Vector3.new(-0.1, 0.8, -0.58), Vector3.new(0, 0, 1))
-- The second flintlock of the pair, mirrored at the left.
local TWIN_LEFT_HIP = Vector3.new(-0.42, -0.58, -1.5)
local TWIN_LEFT_ADS = Vector3.new(-0.2, -0.44, -1.42)
local TWIN_RIGHT_ADS = Vector3.new(0.2, -0.44, -1.42)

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
-- A second model in the left hand (the kite shield, the left flintlock), with its own moving parts.
local offGun: Model? = nil
local offMain: BasePart? = nil
local offMainOffset = CFrame.identity
local offMuzzle: Attachment? = nil
local offMotors: { [string]: Motor } = {}
-- The bow: the arrow on the string, the string's two strands while drawn, the String part they replace,
-- the string's ends and the nock at brace (template space).
local arrowModel: Model? = nil
local arrowMain: BasePart? = nil
local arrowOffset = CFrame.identity
local strands: { Part } = {}
local stringPart: BasePart? = nil
local stringEnds: { Vector3 } = {}
local braceNock = Vector3.zero
local glowLight: PointLight? = nil
-- Driven by WeaponController each frame.
local drawShare = 0 -- the bow's draw, 0-1
local nocked = true -- an arrow is on the string
local chargeShare = 0 -- the staff's heavy bolt charging, 0-1
local nextHand = "Right" -- the pistol of the pair that fires next
local rounds = 1 -- rounds loaded (the crossbow's bolt, the flintlocks' charges)
local kickLeft = Spring.new(Vector3.zero, 220, 0.6)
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
local freezeUntil = 0 -- hit-stop: the action holds still until then
local swingTrail: Trail? = nil -- a melee weapon's blade trail, lit through the swing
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

-- Piecewise poses: { {time 0-1, CFrame}, ... } → eased pose at t.
local function keyedPose(keys: { any }, t: number): CFrame
	if t <= keys[1][1] then
		return keys[1][2]
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b[1] then
			local u = ease((t - a[1]) / math.max(1e-3, b[1] - a[1]))
			return (a[2] :: CFrame):Lerp(b[2], u)
		end
	end
	return keys[#keys][2]
end

local function setModelHidden(model: Model?, hidden: boolean)
	if model then
		local value = if hidden then 1 else 0
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = value
			end
		end
	end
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
	swingTrail = nil
	if offGun then
		offGun:Destroy()
	end
	if arrowModel then
		arrowModel:Destroy()
	end
	for _, strand in strands do
		strand:Destroy()
	end
	gun, main, muzzle, eject, supportInGun = nil, nil, nil, nil, nil
	offGun, offMain, offMuzzle, arrowModel, arrowMain, stringPart, glowLight = nil, nil, nil, nil, nil, nil, nil
	motors = {}
	offMotors = {}
	hiddenParts = {}
	strands = {}
	stringEnds = {}
	drawShare, chargeShare = 0, 0
	nextHand = "Right"
end

-- Clones a weapon template into the view model: its main part (anchored, moved every frame), the offset of
-- that part from the grip, its point markers and its moving parts' motors.
local function cloneWeapon(name: string): (Model?, BasePart?, CFrame, { [string]: Attachment }, { [string]: Motor })
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local template = assets and assets:FindFirstChild(name)
	if not template then
		return nil, nil, CFrame.identity, {}, {}
	end
	local model = (template :: Model):Clone()
	local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if not primary then
		model:Destroy()
		return nil, nil, CFrame.identity, {}, {}
	end
	local markers: { [string]: Attachment } = {}
	local found: { [string]: Motor } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.CastShadow = false
			inst.Massless = true
			inst.Anchored = inst == primary
		elseif inst:IsA("Attachment") then
			markers[inst.Name] = inst
		elseif inst:IsA("Motor6D") then
			found[inst.Name] = { Motor = inst, Base = inst.C0, Rot = inst.C0 - inst.C0.Position }
		end
	end
	return model, primary, primary.CFrame, markers, found
end

-- The template-space end points of a straight part along the template's up axis (a bow's string).
local function endsAlongUp(part: BasePart): { Vector3 }
	local axis = Vector3.new(0, 0, -1)
	local cf = part.CFrame
	local extent = math.abs(cf.RightVector:Dot(axis)) * part.Size.X / 2 + math.abs(cf.UpVector:Dot(axis)) * part.Size.Y / 2 + math.abs(cf.LookVector:Dot(axis)) * part.Size.Z / 2
	extent = math.max(0.5, extent - 0.06)
	return { cf.Position + axis * extent, cf.Position - axis * extent }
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
	-- A melee weapon's trail: from a third of the way up the blade to its tip (the template points the
	-- blade along -Y from the grip, and still sits where the template does).
	if weapon.Kind == "Melee" then
		local tip = 0
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				local half = part.Size / 2
				for _, sx in { -1, 1 } do
					for _, sy in { -1, 1 } do
						for _, sz in { -1, 1 } do
							tip = math.min(tip, (part.CFrame * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)).Y)
						end
					end
				end
			end
		end
		if tip < -0.6 then
			local a0 = Instance.new("Attachment")
			a0.Name = "TrailBase"
			a0.Position = primary.CFrame:PointToObjectSpace(Vector3.new(0, tip * 0.3, 0))
			a0.Parent = primary
			local a1 = Instance.new("Attachment")
			a1.Name = "TrailTip"
			a1.Position = primary.CFrame:PointToObjectSpace(Vector3.new(0, tip * 0.98, 0))
			a1.Parent = primary
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Lifetime = 0.14
			trail.MinLength = 0.02
			trail.LightEmission = 0.5
			trail.Color = ColorSequence.new(Color3.fromRGB(255, 250, 235), Color3.fromRGB(255, 214, 150))
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
			trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
			trail.Enabled = false
			trail.Parent = primary
			swingTrail = trail
		end
	end
	-- The left hand's model: the kite shield, the second flintlock.
	if weapon.OffHand then
		local off, offPrimary, offset, markers, offFound = cloneWeapon(weapon.OffHand)
		if off and offPrimary then
			off.Name = "OffHand"
			off.Parent = container
			offGun, offMain, offMainOffset, offMotors = off, offPrimary, offset, offFound
			offMuzzle = markers.Muzzle
		end
	end
	-- The bow: the arrow on the string, the string strands, the String part they replace while drawn.
	if weapon.Kind == "Bow" then
		local string = motors.String and motors.String.Motor.Part1
		if string and string:IsA("BasePart") then
			stringPart = string
			stringEnds = endsAlongUp(string)
		end
		braceNock = supportInGun or Vector3.new(0, 0.5, -0.33)
		if weapon.Arrow then
			local arrow, arrowPrimary, offset = cloneWeapon(weapon.Arrow)
			if arrow and arrowPrimary then
				arrow.Name = "Arrow"
				arrow.Parent = container
				arrowModel, arrowMain, arrowOffset = arrow, arrowPrimary, offset
			end
		end
		for i = 1, 2 do
			local strand = Instance.new("Part")
			strand.Name = "Strand"
			strand.Anchored = true
			strand.CanCollide = false
			strand.CanQuery = false
			strand.CanTouch = false
			strand.CastShadow = false
			strand.Material = Enum.Material.Fabric
			strand.Color = if stringPart then stringPart.Color else Color3.fromRGB(214, 204, 174)
			strand.Size = Vector3.new(0.025, 0.025, 1)
			strand.Transparency = 1
			strand.Parent = container
			strands[i] = strand
		end
	end
	-- The staff's crystal brightens as a heavy bolt charges.
	if weapon.Kind == "Staff" then
		local glow = model:FindFirstChild("Glow", true)
		if glow and glow:IsA("BasePart") then
			local light = Instance.new("PointLight")
			light.Color = glow.Color
			light.Range = 8
			light.Brightness = 0.6
			light.Shadows = false
			light.Parent = glow
			glowLight = light
		end
	end
	ViewModel.updateMagVisibility()
end

-- Hero weapon state, from WeaponController each frame: the bow's draw (0-1) and whether an arrow is on the
-- string; the staff's charge (0-1); which pistol of a pair fires next; whether a single-shot weapon is
-- loaded.
function ViewModel.setDraw(share: number, arrowOn: boolean)
	drawShare = math.clamp(share, 0, 1)
	nocked = arrowOn
end

function ViewModel.setCharge(share: number)
	chargeShare = math.clamp(share, 0, 1)
end

function ViewModel.setNextHand(hand: string)
	nextHand = if hand == "Left" then "Left" else "Right"
end

function ViewModel.setRounds(count: number)
	rounds = count
end

---------------------------------------------------------------------------------------------------
-- Actions

function ViewModel.fire(recoil: any, adsScale: number)
	local r = recoil or { Up = 1, Side = 0.3, Kick = 0.1, Roll = 1 }
	local s = adsScale
	local left = weapon ~= nil and weapon.Type == "Twin" and nextHand == "Left"
	if left then
		-- The left pistol of the pair kicks on its own.
		kickLeft:impulse(Vector3.new(0, math.rad(r.Up or 1) * 1.2 * s, (r.Kick or 0.1) * 60 * s))
	else
		kickPos:impulse(Vector3.new(0, 0, (r.Kick or 0.1) * 60 * s))
		kickRot:impulse(Vector3.new(math.rad(r.Up or 1) * 26 * s, math.rad((math.random() - 0.5) * 2 * (r.Side or 0.3)) * 22, math.rad((math.random() - 0.5) * 2 * (r.Roll or 1)) * 18))
	end
	fireAnim = os.clock()
	if weapon and weapon.Cycle then
		cycleUntil = os.clock() + weapon.Cycle
	end
	-- Muzzle flash (at your character's own weapon in third person): powder flashes warm, a staff's
	-- crystal flares cyan, a string or a crossbow's prod doesn't flash at all.
	local flashAt = ViewModel.muzzlePosition()
	local projectile = weapon and weapon.Projectile
	local arcane = projectile == "Arcane"
	if projectile == "Arrow" or projectile == "Bolt" then
		flashAt = nil
	end
	if flashAt and container then
		local flash = Instance.new("Part")
		flash.Name = "Flash"
		flash.Shape = Enum.PartType.Ball
		flash.Size = Vector3.new(0.35, 0.35, 0.35)
		flash.Material = Enum.Material.Neon
		flash.Color = if arcane then Color3.fromRGB(120, 214, 255) else Color3.fromRGB(255, 200, 120)
		flash.Anchored = true
		flash.CanCollide = false
		flash.CanQuery = false
		flash.CastShadow = false
		flash.Transparency = 0.15
		flash.CFrame = CFrame.new(flashAt)
		local light = Instance.new("PointLight")
		light.Color = if arcane then Color3.fromRGB(120, 214, 255) else Color3.fromRGB(255, 190, 120)
		light.Range = 14
		light.Brightness = if arcane then 2 else 4
		light.Parent = flash
		flash.Parent = container
		Debris:AddItem(flash, if arcane then 0.08 else 0.045)
	end
	-- A casing flies out of the port (lead balls, bolts and arrows leave none).
	if eject and weapon and weapon.Type ~= "Shotgun" and weapon.Type ~= "Bolt" and not weapon.Projectile and not ClientState.ThirdPerson then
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

-- Hit-stop: the swing (or whatever is playing) holds still for `duration` and the weapon jolts, so a blow
-- lands with weight. Overlapping calls only extend the hold.
function ViewModel.hitStop(duration: number)
	freezeUntil = math.max(freezeUntil, os.clock() + duration)
	kickRot:impulse(Vector3.new(math.rad(7), math.rad((math.random() - 0.5) * 6), math.rad(5)))
	kickPos:impulse(Vector3.new(0, 0, 0.6))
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
	local twinLeft = weapon ~= nil and weapon.Type == "Twin" and nextHand == "Left"
	if ClientState.ThirdPerson then
		local character = LocalPlayer.Character
		if not character then
			return nil
		end
		-- The weapon in the hand that shoots (the left pistol of a pair when it is its turn).
		for _, child in character:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("Weapon") and (child:GetAttribute("OffHand") == true) == twinLeft then
				local found = child:FindFirstChild("Muzzle", true)
				if found and found:IsA("Attachment") then
					return found.WorldPosition
				end
			end
		end
		local head = character:FindFirstChild("Head")
		return if head and head:IsA("BasePart") then head.Position else nil
	end
	if twinLeft and offMuzzle then
		return offMuzzle.WorldPosition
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
	for _, m in offMotors do
		m.Motor.C0 = m.Base
	end
end

-- The same for the left hand's model.
local function moveOffMotor(name: string, offset: Vector3, rotation: CFrame?)
	local m = offMotors[name]
	if not m then
		return
	end
	local localOffset = offMainOffset.Rotation:VectorToObjectSpace(offset)
	m.Motor.C0 = (m.Base + localOffset) * (rotation or CFrame.identity)
end

local function makeItem(kind: string): Model
	local model = Instance.new("Model")
	model.Name = "Item"
	local function p(size: Vector3, color: Color3, cf: CFrame, shape: Enum.PartType?, material: Enum.Material?, transparency: number?)
		local part = Instance.new("Part")
		part.Size = size
		part.Color = color
		part.Shape = shape or Enum.PartType.Block
		part.CFrame = cf
		part.Material = material or Enum.Material.Fabric
		part.Transparency = transparency or 0
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = model
	end
	-- The remedies (docs/FANTASY.md): a linen roll, a herb poultice, splint sticks with a cord, a healing
	-- draught in a round flask, a tonic in a slim vial.
	local glass, cork = Enum.Material.Glass, Enum.Material.Wood
	if kind == "Bandage" then
		p(Vector3.new(0.5, 0.36, 0.36), Color3.fromRGB(226, 218, 196), CFrame.identity, Enum.PartType.Cylinder)
	elseif kind == "TraumaPad" then
		p(Vector3.new(0.55, 0.12, 0.42), Color3.fromRGB(214, 204, 172), CFrame.identity)
		p(Vector3.new(0.4, 0.06, 0.3), Color3.fromRGB(96, 118, 64), CFrame.new(0, 0.07, 0), nil, Enum.Material.Grass)
		p(Vector3.new(0.06, 0.14, 0.44), Color3.fromRGB(120, 92, 60), CFrame.new(0.12, 0, 0), nil, Enum.Material.Leather)
	elseif kind == "Splint" then
		p(Vector3.new(0.12, 0.12, 1.4), Color3.fromRGB(150, 110, 70), CFrame.new(-0.15, 0, 0), nil, Enum.Material.Wood)
		p(Vector3.new(0.12, 0.12, 1.4), Color3.fromRGB(150, 110, 70), CFrame.new(0.15, 0, 0), nil, Enum.Material.Wood)
		p(Vector3.new(0.44, 0.16, 0.08), Color3.fromRGB(176, 150, 110), CFrame.new(0, 0, 0.3))
	elseif kind == "Medkit" then
		p(Vector3.new(0.62, 0.62, 0.62), Color3.fromRGB(170, 40, 46), CFrame.identity, Enum.PartType.Ball, glass, 0.25)
		p(Vector3.new(0.3, 0.16, 0.16), Color3.fromRGB(200, 214, 210), CFrame.new(0, 0.38, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder, glass, 0.4)
		p(Vector3.new(0.12, 0.18, 0.18), Color3.fromRGB(130, 98, 62), CFrame.new(0, 0.54, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder, cork)
	elseif kind == "Adrenaline" then
		p(Vector3.new(0.62, 0.14, 0.14), Color3.fromRGB(70, 150, 96), CFrame.identity, Enum.PartType.Cylinder, glass, 0.3)
		p(Vector3.new(0.1, 0.12, 0.12), Color3.fromRGB(130, 98, 62), CFrame.new(0.35, 0, 0), Enum.PartType.Cylinder, cork)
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
		setModelHidden(offGun, true)
		setModelHidden(arrowModel, true)
		for _, strand in strands do
			strand.Transparency = 1
		end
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
	-- The heroes' weapons pose by whole frames (see the constants at the top).
	local framed = false -- sprint and guard are part of the frame
	local twinLeft: CFrame? = nil -- the left pistol of a pair (camera space)
	local shieldPose: CFrame? = nil -- the kite shield's grip frame (camera space)
	if wtype == "Greatsword" then
		local base = GS_IDLE:Lerp(GS_SPRINT, sprint):Lerp(GS_GUARD, block)
		pos, rot = base.Position, base.Rotation
		framed = true
	elseif wtype == "Bow" then
		-- Drawing brings the bow up to the eye: the arrow on the sight line, just under the crosshair.
		local aim = CFrame.new(adsPos + Vector3.new(0, -0.06, 0)) * CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1), Vector3.new(-0.08, 1, 0)).Rotation
		local raise = math.max(adsA, ease(drawShare) * 0.92)
		local base = BOW_HIP:Lerp(aim, raise)
		pos, rot = base.Position, base.Rotation
	elseif wtype == "Staff" then
		local base = STAFF_HIP:Lerp(STAFF_FOCUS, adsA)
		pos = base.Position + Vector3.new(0.02, -0.06, 0.2) * ease(chargeShare)
		rot = base.Rotation * rotDeg(Vector3.new(-8 * chargeShare, 0, 0))
	elseif wtype == "Twin" then
		pos = hip:Lerp(TWIN_RIGHT_ADS, adsA)
		twinLeft = CFrame.new(TWIN_LEFT_HIP:Lerp(TWIN_LEFT_ADS, adsA)) * rotDeg(Vector3.new(0, -2.5, 2)):Lerp(CFrame.identity, adsA)
	end
	if weapon and weapon.Shield then
		shieldPose = SHIELD_LOW:Lerp(SHIELD_UP, ease(block))
	end
	-- Sprint: muzzle down and across
	if sprint > 0.001 and not framed then
		local sprintPos = if isMelee then Vector3.new(0.05, -0.1, 0.15) elseif wtype == "Pistol" or wtype == "Twin" or wtype == "Crossbow" then Vector3.new(-0.1, -0.25, 0.25) elseif wtype == "Bow" or wtype == "Staff" then Vector3.new(0.05, -0.3, 0.25) else Vector3.new(-0.2, -0.12, 0.25)
		local sprintRot = if isMelee then Vector3.new(-25, 10, 10) elseif wtype == "Pistol" or wtype == "Twin" or wtype == "Crossbow" then Vector3.new(-45, 10, 0) elseif wtype == "Bow" or wtype == "Staff" then Vector3.new(-15, 10, 8) else Vector3.new(-18, 40, 18)
		pos += sprintPos * sprint
		rot = rot * rotDeg(sprintRot * sprint)
		if twinLeft then
			twinLeft = CFrame.new(Vector3.new(0.1, -0.25, 0.25) * sprint) * twinLeft * rotDeg(Vector3.new(-45, -10, 0) * sprint)
		end
	end
	-- Block: weapon across the face (with a shield up, the sword drops back out of its way)
	if block > 0.001 and not framed then
		if shieldPose then
			pos += Vector3.new(0.15, -0.3, 0.3) * block
			rot = rot * rotDeg(Vector3.new(-25, 0, 10) * block)
		else
			pos += Vector3.new(-0.35, 0.35, 0.25) * block
			rot = rot * rotDeg(Vector3.new(10, 20, -70) * block)
		end
	end
	-- Downed: low and canted
	if downed then
		pos += Vector3.new(0.05, -0.2, 0.1)
		rot = rot * rotDeg(Vector3.new(-5, 0, -25))
		if twinLeft then
			twinLeft = CFrame.new(-0.05, -0.2, 0.1) * twinLeft * rotDeg(Vector3.new(-5, 0, 25))
		end
	end
	-- Equip: rise from below
	pos += Vector3.new(0, -0.9 * (1 - equip), 0.2 * (1 - equip))
	rot = rot * rotDeg(Vector3.new(-55 * (1 - equip), 0, 15 * (1 - equip)))
	local equipDrop = CFrame.new(0, -0.9 * (1 - equip), 0.2 * (1 - equip))
	if twinLeft then
		twinLeft = equipDrop * twinLeft * rotDeg(Vector3.new(-55 * (1 - equip), 0, -15 * (1 - equip)))
	end
	if shieldPose then
		shieldPose = equipDrop * shieldPose
	end
	local fetchBlend = 0 -- the bow's right hand: 0 on the string, 1 at the quiver fetching an arrow
	local arrowShown = nocked
	-- Actions
	local leftOverride: CFrame? = nil
	local rightHidden = false
	local gunHidden = false
	resetMotors()
	-- Loaded or not: a spent crossbow has its string forward and no bolt; a fired flintlock its hammer down
	-- (the pair: the right pistol fires first).
	if weapon and weapon.Type == "Crossbow" and rounds <= 0 then
		moveMotor("String", Vector3.new(0, -0.5, 0))
		setPartTransparency("Bolt", 1)
	elseif weapon and weapon.Type == "Crossbow" then
		setPartTransparency("Bolt", 0)
	end
	local hammerDown = CFrame.Angles(math.rad(-45), 0, 0)
	if motors.Hammer and weapon and weapon.Type == "Pistol" and rounds <= 0 then
		moveMotor("Hammer", Vector3.zero, hammerDown)
	elseif weapon and weapon.Type == "Twin" then
		if rounds < 2 then
			moveMotor("Hammer", Vector3.zero, hammerDown)
		end
		if rounds < 1 then
			moveOffMotor("Hammer", Vector3.zero, hammerDown)
		end
	end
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
	if action and t < freezeUntil then
		action.Start += dt -- held by a hit-stop: the action's clock doesn't move
	end
	local a = action
	if swingTrail then
		local lit = false
		if a and (a.Kind == "MeleeLight" or a.Kind == "MeleeLight2" or a.Kind == "MeleeHeavy") then
			local u = (t - a.Start) / a.Duration
			local impact = a.Data.Impact or 0.4
			lit = u > impact - 0.22 and u < impact + 0.16
		end
		if swingTrail.Enabled ~= lit then
			swingTrail.Enabled = lit
		end
	end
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
			elseif (kind == "MeleeLight" or kind == "MeleeLight2" or kind == "MeleeHeavy") and wtype == "Greatsword" then
				-- The buster sword: wide sweeps from the shoulder, the overhead coming down through the middle.
				local impact = a.Data.Impact or 0.4
				local base = CFrame.new(pos) * rot
				local frames = if kind == "MeleeHeavy" then GS_HEAVY elseif kind == "MeleeLight2" then GS_LIGHT[2] else GS_LIGHT[1]
				local cf = keyedPose({
					{ 0, base },
					{ impact * (if kind == "MeleeHeavy" then 0.7 else 0.55), frames[1] },
					{ impact, frames[2] },
					{ math.min(0.92, impact + 0.22), frames[3] },
					{ 1, base },
				}, u)
				pos, rot = cf.Position, cf.Rotation
			elseif kind == "MeleeHeavy" and shieldPose then
				-- The shield bash: the shield goes out in front and comes back; the sword stays down.
				local impact = a.Data.Impact or 0.3
				shieldPose = keyedPose({
					{ 0, shieldPose :: CFrame },
					{ impact * 0.6, SHIELD_UP },
					{ impact, SHIELD_BASH },
					{ math.min(0.9, impact + 0.3), SHIELD_UP },
					{ 1, shieldPose :: CFrame },
				}, u)
				local p = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ impact, Vector3.new(0.1, -0.2, 0.2), Vector3.new(-15, 0, 5) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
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
			elseif kind == "Nock" then
				-- The right hand fetches the next arrow from the quiver and sets it on the string.
				fetchBlend = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.45, Vector3.new(1, 0, 0), Vector3.zero },
					{ 1, Vector3.zero, Vector3.zero },
				}, u).X
				arrowShown = nocked and u > 0.6
				rot = rot * rotDeg(Vector3.new(0, 0, -4 * math.sin(u * math.pi)))
			elseif kind == "StaffHeavy" or kind == "Cast" then
				-- A thrust of the staff: the charged bolt, or a spell.
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.25, Vector3.new(-0.05, 0.08, -0.45), Vector3.new(-12, 0, 0) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
			elseif kind == "ReloadCrossbow" then
				-- Muzzle up, the left hand spans the string back to the nut, a bolt goes in the groove.
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.15, Vector3.new(-0.05, 0.12, 0.15), Vector3.new(35, 0, 15) },
					{ 0.85, Vector3.new(-0.05, 0.12, 0.15), Vector3.new(35, 0, 15) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
				local span = math.clamp((u - 0.2) / 0.35, 0, 1)
				moveMotor("String", Vector3.new(0, -0.5 * (1 - ease(span)), 0))
				setPartTransparency("Bolt", if u < 0.62 then 1 else 0)
				if main and u > 0.15 and u < 0.85 then
					local stringAt = motors.String and motors.String.Motor.Part1
					leftOverride = if u < 0.6 and stringAt then (stringAt :: BasePart).CFrame * CFrame.new(0, 0, 0.1) else main.CFrame * CFrame.new(0.05, 0, -0.9)
				end
			elseif kind == "ReloadPowder" or kind == "ReloadPair" then
				-- Muzzles up: powder, ball and the rammer, then the hammers back to full cock.
				local p, r = keyed({
					{ 0, Vector3.zero, Vector3.zero },
					{ 0.15, Vector3.new(0, 0.15, 0.2), Vector3.new(50, 0, 10) },
					{ 0.85, Vector3.new(0, 0.15, 0.2), Vector3.new(50, 0, 10) },
					{ 1, Vector3.zero, Vector3.zero },
				}, u)
				pos += p
				rot = rot * rotDeg(r)
				if twinLeft then
					twinLeft = CFrame.new(Vector3.new(0, 0.15, 0.2) * (p.Y / 0.15)) * twinLeft * rotDeg(Vector3.new(r.X, 0, -r.Z))
				elseif main and u > 0.25 and u < 0.8 then
					-- One hand rams the charge home in the lone pistol.
					local ram = math.abs(math.sin((u - 0.25) / 0.55 * math.pi * 2))
					leftOverride = main.CFrame * CFrame.new(0.05, -1.3 - 0.25 * ram, -0.35)
				end
				if u > 0.88 then
					rounds = math.max(rounds, if weapon and weapon.Type == "Twin" then 2 else 1)
				end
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
	-- The left hand's model: the kite shield on the forearm, the left pistol of a pair (it kicks on its
	-- own spring, and sways and bobs with the right).
	local swayRot = CFrame.Angles(swayV.X * 0.06 + math.rad(drift.Y), swayV.Y * 0.06 + math.rad(drift.X), swayV.Z * 0.05 + math.rad(bobRoll))
	local kl = kickLeft:step(dt)
	local offWorld: CFrame? = nil
	if offMain and offGun then
		local offFinal: CFrame? = nil
		if shieldPose then
			offFinal = CFrame.new(bob + breath) * shieldPose
		elseif twinLeft then
			offFinal = CFrame.new(bob + breath + Vector3.new(0, 0, kl.Z * 0.02)) * twinLeft * CFrame.Angles(kl.Y * 0.6, 0, 0) * swayRot
		end
		if offFinal then
			offWorld = camera * offFinal * GUN_ROT
			offMain.CFrame = (offWorld :: CFrame) * offMainOffset
		end
		setModelHidden(offGun, gunHidden or offFinal == nil)
	end
	-- The bow: the nock point follows the draw, the string's two strands run to it from the limbs' tips
	-- (the straight String part hides meanwhile), and the arrow sits on it.
	local nockWorld: CFrame? = nil
	if weapon and weapon.Kind == "Bow" then
		local drawLength = math.max(0.5, sightInGun.Y - braceNock.Y)
		local nock = braceNock + Vector3.new(0, drawLength * ease(drawShare), 0)
		nockWorld = gunWorld * CFrame.new(nock)
		local drawn = drawShare > 0.02 and not gunHidden and #stringEnds == 2
		if stringPart then
			stringPart.LocalTransparencyModifier = if drawn or gunHidden then 1 else 0
		end
		for i, strand in strands do
			if drawn then
				local from = gunWorld:PointToWorldSpace(stringEnds[i])
				local to = (nockWorld :: CFrame).Position
				strand.Size = Vector3.new(0.025, 0.025, math.max(0.05, (to - from).Magnitude))
				strand.CFrame = CFrame.lookAt((from + to) / 2, to)
				strand.Transparency = 0
			else
				strand.Transparency = 1
			end
		end
		if arrowMain and arrowModel then
			arrowMain.CFrame = (nockWorld :: CFrame) * arrowOffset
			setModelHidden(arrowModel, gunHidden or not arrowShown)
		end
	end
	-- The staff's crystal brightens as the heavy bolt charges.
	if glowLight then
		glowLight.Brightness = 0.6 + 4 * chargeShare
		glowLight.Range = 8 + 8 * chargeShare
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
	if weapon and weapon.Kind == "Bow" and not gunHidden and nockWorld then
		-- The bow's grip is the left hand's; the right draws the string (or fetches the next arrow).
		leftHand = gunWorld * CFrame.new(0, 0.02, 0)
		local fetch = camera * CFrame.new(BOW_NOCK_HAND) * rotDeg(Vector3.new(-30, 10, 0))
		rightHand = (nockWorld :: CFrame):Lerp(fetch, ease(fetchBlend))
	elseif wtype == "Greatsword" and not gunHidden then
		-- Both hands on the long grip.
		rightHand = gunWorld * CFrame.new(0, 0, 0.04)
		leftHand = leftOverride or gunWorld * CFrame.new(supportInGun or Vector3.new(0, 0.62, 0)) * CFrame.new(0, 0, 0.04)
	elseif offWorld and not gunHidden then
		-- The shield's handle, or the left pistol's grip.
		leftHand = leftOverride or (offWorld :: CFrame) * CFrame.new(if shieldPose then Vector3.zero else Vector3.new(-0.02, 0.08, 0.12))
	elseif leftOverride then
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
