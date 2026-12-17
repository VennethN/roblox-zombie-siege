-- The first-person camera, fully scripted: mouse (and gamepad, touch) look, recoil that climbs the aim
-- and partly recovers, crouch and slide height, head bob, landing dips, flinches and shakes, concussion
-- sway, aim-down-sights and sprint field of view. The character turns to face where the camera looks.
-- ViewModel draws the arms and gun from this camera every frame (FPSCamera calls it).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Remotes = require(Shared.Remotes)
local Spring = require(Shared.Combat.Spring)
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer

local FPSCamera = {}

local yaw, pitch = 0, 0
local climb = 0 -- recoil climb still to recover (radians)
local climbYaw = 0
local lastKick = 0
local recover = 0.6
local kick = Spring.new(Vector3.zero, 160, 0.55) -- visual kick (pitch, yaw, roll), radians
local shakeSpring = Spring.new(Vector3.zero, 120, 0.35)
local dip = Spring.new(0, 90, 0.7)
local height = Spring.new(0, 60, 1)
local roll = Spring.new(0, 50, 0.9)
local fov = Spring.new(72, 120, 1)
local bobPhase = 0
local eyeHeight = 1.5
local lastAimSent = 0
local hidden: { [Instance]: boolean } = {}
local onUpdate: ((number, CFrame) -> ())? = nil
local onHide: (() -> ())? = nil
local gamepadLook = Vector2.zero
local touchLook = Vector2.zero
local touchId: InputObject? = nil
local fovMultiplier = 1
local sensitivityScale = 1

local MAX_PITCH = math.rad(82)

local function setting(name: string, default: number): number
	local value = LocalPlayer:GetAttribute("Settings_" .. name)
	return if typeof(value) == "number" then value else default
end

-- Called each frame while you are dead or spectating (the view model hides itself).
function FPSCamera.setHider(callback: () -> ())
	onHide = callback
end

function FPSCamera.setUpdater(callback: (number, CFrame) -> ())
	onUpdate = callback
end

-- Recoil: climbs the aim by `up` degrees (and `side` sideways); `recoverShare` of it returns later.
function FPSCamera.kick(up: number, side: number, recoverShare: number?)
	local up_ = math.rad(up)
	local side_ = math.rad(side)
	pitch = math.clamp(pitch + up_ * 0.75, -MAX_PITCH, MAX_PITCH)
	yaw += side_ * 0.75
	climb += up_ * 0.75
	climbYaw += side_ * 0.75
	kick:impulse(Vector3.new(up_ * 9, side_ * 9, side_ * 6))
	lastKick = os.clock()
	recover = recoverShare or 0.6
end

function FPSCamera.shake(amount: number)
	shakeSpring:impulse(Vector3.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount, (math.random() - 0.5) * amount * 0.6))
end

function FPSCamera.flinch(strength: number)
	kick:impulse(Vector3.new(math.rad(4) * strength * 9, math.rad((math.random() - 0.5) * 6) * strength * 9, math.rad((math.random() - 0.5) * 8) * strength * 9))
end

function FPSCamera.land(strength: number)
	dip:impulse(-strength * 6)
end

function FPSCamera.setFovMultiplier(multiplier: number)
	fovMultiplier = multiplier
end

function FPSCamera.setSensitivityScale(scale: number)
	sensitivityScale = scale
end

function FPSCamera.yawPitch(): (number, number)
	return yaw, pitch
end

-- The ray from the centre of the screen (where bullets go before spread).
function FPSCamera.aim(): (Vector3, Vector3)
	local camera = workspace.CurrentCamera
	return camera.CFrame.Position, camera.CFrame.LookVector
end

local function hideCharacter(character: Model)
	for _, inst in character:GetDescendants() do
		if inst:IsA("BasePart") or inst:IsA("Decal") then
			(inst :: any).LocalTransparencyModifier = 1
			hidden[inst] = true
		end
	end
end

local function setupCharacter(character: Model)
	hidden = {}
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local head = character:WaitForChild("Head", 5) :: BasePart?
	if root and head then
		eyeHeight = math.clamp(head.Position.Y - root.Position.Y + 0.15, 1.1, 2.4)
		local _, y, _ = root.CFrame:ToOrientation()
		yaw = y
		pitch = 0
	end
	climb, climbYaw = 0, 0
	character.DescendantAdded:Connect(function(inst)
		if inst:IsA("BasePart") or inst:IsA("Decal") then
			task.defer(function()
				(inst :: any).LocalTransparencyModifier = 1
			end)
		end
	end)
	hideCharacter(character)
end

local function lookInput(dt: number): (number, number)
	local dx, dy = 0, 0
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		local delta = UserInputService:GetMouseDelta()
		local sens = setting("Sens", 1) * 0.0042 * sensitivityScale
		dx, dy = delta.X * sens, delta.Y * sens
	end
	if gamepadLook.Magnitude > 0.15 then
		local rate = 3.2 * setting("Sens", 1) * sensitivityScale
		dx += gamepadLook.X * rate * dt
		dy -= gamepadLook.Y * rate * dt
	end
	if touchLook.Magnitude > 0 then
		local sens = 0.006 * setting("Sens", 1) * sensitivityScale
		dx += touchLook.X * sens
		dy += touchLook.Y * sens
		touchLook = Vector2.zero
	end
	return dx, dy
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local alive = humanoid ~= nil and humanoid.Health > 0 and root ~= nil and not (character :: Model):GetAttribute("Dead")
	if ClientState.Spectating or not alive then
		-- Spectate drives the camera; your own arms, gun and flashlight go away.
		if onHide then
			onHide()
		end
		return
	end
	local c = character :: Model
	local r = root :: BasePart
	camera.CameraType = Enum.CameraType.Scriptable
	if ClientState.MenuOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
		local dx, dy = lookInput(dt)
		yaw -= dx
		pitch = math.clamp(pitch - dy, -MAX_PITCH, MAX_PITCH)
		-- Pulling down against the climb pays off the recovery debt.
		if dy > 0 and climb > 0 then
			climb = math.max(0, climb - dy)
		end
	end
	-- Recoil recovery after a short pause in fire.
	if os.clock() - lastKick > 0.12 and (climb > 0 or math.abs(climbYaw) > 0) then
		local rate = math.min(1, dt * 7)
		local back = climb * recover * rate
		pitch -= back
		climb -= climb * rate
		local backYaw = climbYaw * recover * rate
		yaw -= backYaw
		climbYaw -= climbYaw * rate
		if climb < 1e-4 then
			climb = 0
		end
	end
	-- Concussion and fractured arms make the view sway.
	local t = os.clock()
	local swayAmount = 0
	if c:GetAttribute("Concussed") then
		swayAmount += 0.025
	end
	if c:GetAttribute("Frac_Head") then
		swayAmount += 0.012
	end
	local swayPitch = math.sin(t * 1.3) * swayAmount
	local swayYaw = math.sin(t * 0.9 + 1) * swayAmount
	-- Height: standing, crouched, sliding, downed.
	local wantHeight = 0
	if c:GetAttribute("Downed") then
		wantHeight = -eyeHeight - 0.6
	elseif ClientState.Sliding then
		wantHeight = -1.6
	elseif ClientState.Crouching then
		wantHeight = -Config.Movement.CrouchHipHeight
	end
	height.Target = wantHeight
	height:step(dt)
	dip:step(dt)
	-- Head bob from walking.
	local velocity = r.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local grounded = humanoid and humanoid.FloorMaterial ~= Enum.Material.Air
	if grounded and speed > 1 then
		bobPhase += dt * speed * 0.62
	end
	local bobScale = math.clamp(speed / 16, 0, 1.4) * (1 - ClientState.AdsAlpha * 0.8) * (if grounded then 1 else 0)
	local bobY = math.abs(math.sin(bobPhase)) * 0.09 * bobScale
	local bobX = math.cos(bobPhase) * 0.05 * bobScale
	-- Slide tilt
	roll.Target = if ClientState.Sliding then math.rad(-6) else 0
	roll:step(dt)
	local k = kick:step(dt)
	local shake = shakeSpring:step(dt)
	-- Character faces the camera.
	if humanoid then
		humanoid.AutoRotate = false
	end
	r.CFrame = CFrame.new(r.Position) * CFrame.Angles(0, yaw, 0)
	local eye = r.Position + Vector3.new(0, eyeHeight + height.Value + dip.Value - bobY, 0)
	local rotation = CFrame.fromOrientation(pitch + k.X + shake.X + swayPitch, yaw + k.Y + shake.Y + swayYaw, k.Z + shake.Z + roll.Value)
	local cf = CFrame.new(eye) * rotation * CFrame.new(bobX, 0, 0)
	camera.CFrame = cf
	-- Field of view
	local base = setting("Fov", 72)
	local want = base * fovMultiplier
	if ClientState.Sprinting then
		want += 4
	end
	fov.Target = want
	camera.FieldOfView = math.clamp(fov:step(dt), 8, 110)
	-- Others see where you aim (upper body pitch).
	if os.clock() - lastAimSent > 0.1 then
		lastAimSent = os.clock()
		Remotes.get("Aim"):FireServer(pitch)
	end
	if onUpdate then
		onUpdate(dt, cf)
	end
end

function FPSCamera.init()
	LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	LocalPlayer.CharacterAdded:Connect(setupCharacter)
	if LocalPlayer.Character then
		task.spawn(setupCharacter, LocalPlayer.Character)
	end
	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadLook = Vector2.new(input.Position.X, input.Position.Y)
		elseif input == touchId and input.UserInputType == Enum.UserInputType.Touch then
			touchLook += Vector2.new(input.Delta.X, input.Delta.Y)
		end
	end)
	UserInputService.TouchStarted:Connect(function(input, processed)
		if not processed and input.Position.X > workspace.CurrentCamera.ViewportSize.X * 0.4 and not touchId then
			touchId = input
		end
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if input == touchId then
			touchId = nil
		end
	end)
	RunService:BindToRenderStep("SiegeCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

return FPSCamera
