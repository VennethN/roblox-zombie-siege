-- Your movement (docs/DESIGN.md "Movement"): walk, sprint (Shift), crouch (C), slide (C while
-- sprinting), jump (Space) with one stamina bar, speed limits from aiming, reloading, medical items,
-- injuries and armour (the server's SpeedMult/CanSprint/CanJump/Rooted attributes), fall damage with a
-- landing roll (C just before you land), footsteps and landing dips. The Knight's shield charge is a short
-- rush the server starts (the Dash effect); holding a guard up costs stamina (BlockCost).
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local Stats = require(Shared.Combat.Stats)
local ClientState = require(Shared.UI.ClientState)
local FPSCamera = require(script.Parent.FPSCamera)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local MOVE = Config.Movement
local STAMINA = Config.Stamina

local MovementController = {}

local sprintHeld = false
local stamina = STAMINA.Max
local lastDrain = 0
local jumpCooldownUntil = 0
local jumpStack = 0
local slideUntil = 0
local slideDir = Vector3.zero
local slideCooldownUntil = 0
local slowUntil = 0
local fallStartY: number? = nil
local crouchPressedAt = -10
local stepTimer = 0
local currentSpeed = 0
-- A rush (the shield charge): direction, speed and when it ends.
local dash: { Direction: Vector3, Speed: number, Ends: number }? = nil

local function stat(name: string): number
	local value = LocalPlayer:GetAttribute("Stat_" .. name)
	return if typeof(value) == "number" then value else Stats.get(nil, name)
end

local function maxStamina(): number
	return STAMINA.Max + stat("MaxStamina")
end

local function humanoidAndRoot(): (Model?, Humanoid?, BasePart?)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, root
end

function MovementController.spendStamina(amount: number): boolean
	if stamina < amount * 0.5 then
		return false
	end
	stamina = math.max(0, stamina - amount)
	lastDrain = os.clock()
	return true
end

function MovementController.restoreStamina(amount: number)
	stamina = math.min(maxStamina(), stamina + amount)
end

function MovementController.stopSprint()
	sprintHeld = false
	ClientState.Sprinting = false
end

function MovementController.slowFor(seconds: number)
	slowUntil = math.max(slowUntil, os.clock() + seconds)
end

function MovementController.onFired()
	if ClientState.Sprinting then
		MovementController.stopSprint()
	end
end

local function currentWeapon(): any
	local id = LocalPlayer:GetAttribute("Weapon_" .. ClientState.Slot)
	return if typeof(id) == "string" then Weapons.get(id) else nil
end

local function startSlide(humanoid: Humanoid, root: BasePart)
	if os.clock() < slideCooldownUntil then
		return false
	end
	local direction = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z)
	if direction.Magnitude < 0.2 then
		return false
	end
	if not MovementController.spendStamina(STAMINA.SlideCost * stat("SlideCost")) then
		return false
	end
	slideDir = direction.Unit
	slideUntil = os.clock() + MOVE.SlideDuration
	slideCooldownUntil = slideUntil + MOVE.SlideCooldown
	ClientState.Sliding = true
	ClientState.Crouching = true
	MovementController.stopSprint()
	EffectsController.playSound("Slide", nil, 1)
	return true
end

local function material(humanoid: Humanoid): string
	local floor = humanoid.FloorMaterial
	if floor == Enum.Material.Snow or floor == Enum.Material.Glacier or floor == Enum.Material.Ice then
		return "Step_Snow"
	elseif floor == Enum.Material.Water then
		return "Step_Water"
	elseif floor == Enum.Material.Metal or floor == Enum.Material.DiamondPlate or floor == Enum.Material.CorrodedMetal then
		return "Step_Metal"
	elseif floor == Enum.Material.Wood or floor == Enum.Material.WoodPlanks then
		return "Step_Wood"
	elseif floor == Enum.Material.Grass or floor == Enum.Material.Ground or floor == Enum.Material.Mud or floor == Enum.Material.Sand or floor == Enum.Material.LeafyGrass then
		return "Step_Dirt"
	end
	return "Step_Concrete"
end

local function step(dt: number)
	local character, humanoid, root = humanoidAndRoot()
	ClientState.MaxStamina = maxStamina()
	if not character or not humanoid or not root then
		ClientState.Sprinting = false
		ClientState.Sliding = false
		stamina = maxStamina()
		ClientState.Stamina = stamina
		return
	end
	local t = os.clock()
	local downed = character:GetAttribute("Downed") == true
	local rooted = character:GetAttribute("Rooted") == true
	local canSprint = character:GetAttribute("CanSprint") ~= false
	local canJump = character:GetAttribute("CanJump") ~= false
	local using = character:GetAttribute("Using") ~= nil
	local moveDir = humanoid.MoveDirection
	local moving = moveDir.Magnitude > 0.1
	-- Sprint: forward-ish movement only, not while aiming, crouched, using items or blocking.
	local forward = moving and moveDir:Dot(root.CFrame.LookVector) > 0.3
	local sprinting = sprintHeld and forward and canSprint and not downed and not rooted and not ClientState.ADS and not using
		and not ClientState.Blocking and stamina > 1 and not ClientState.Sliding
	if sprinting and ClientState.Crouching then
		ClientState.Crouching = false
	end
	ClientState.Sprinting = sprinting
	-- Stamina
	if sprinting then
		stamina = math.max(0, stamina - STAMINA.SprintPerSecond * stat("SprintCost") * dt)
		lastDrain = t
	elseif ClientState.Blocking then
		stamina = math.max(0, stamina - STAMINA.BlockPerSecond * stat("BlockCost") * dt)
		lastDrain = t
	elseif t - lastDrain > STAMINA.RegenDelay then
		stamina = math.min(maxStamina(), stamina + STAMINA.RegenPerSecond * dt)
	end
	ClientState.Stamina = stamina
	-- Speed
	local weapon = currentWeapon()
	local speed = MOVE.WalkSpeed
	if downed then
		speed = MOVE.DownedSpeed
	elseif ClientState.Sliding then
		local a = math.clamp((slideUntil - t) / MOVE.SlideDuration, 0, 1)
		speed = MOVE.CrouchSpeed + (MOVE.SlideSpeed - MOVE.CrouchSpeed) * a
		humanoid:Move(slideDir, false)
		if t >= slideUntil then
			ClientState.Sliding = false
		end
	elseif sprinting then
		speed = MOVE.SprintSpeed
	elseif ClientState.Crouching then
		speed = MOVE.CrouchSpeed
	end
	if not downed then
		if ClientState.AdsAlpha > 0.05 and weapon and weapon.AdsWalk and stat("FireWalk") < 1 then
			speed *= 1 + (weapon.AdsWalk - 1) * ClientState.AdsAlpha
		end
		if ClientState.Reloading and weapon and weapon.ReloadWalk then
			speed *= weapon.ReloadWalk
		end
		if using then
			speed *= 0.5
		end
		if t < slowUntil then
			speed *= 0.6
		end
		if ClientState.Blocking then
			speed *= 0.6
		end
	end
	speed *= character:GetAttribute("SpeedMult") or 1
	if rooted then
		speed = 0
	end
	-- The shield charge carries you along at its own speed.
	if dash and t < dash.Ends and not downed and not rooted then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(dash.Direction.X * dash.Speed, math.min(v.Y, 0), dash.Direction.Z * dash.Speed)
		humanoid:Move(dash.Direction, false)
		speed = dash.Speed
	elseif dash then
		dash = nil
	end
	-- Ease into speed changes so movement has weight.
	local rate = math.clamp(dt / MOVE.AccelTime, 0, 1)
	currentSpeed += (speed - currentSpeed) * rate
	humanoid.WalkSpeed = currentSpeed
	-- Jumping
	local jumpReady = canJump and not downed and not rooted and t >= jumpCooldownUntil and stamina >= STAMINA.JumpCost and not ClientState.Crouching
	humanoid.UseJumpPower = true
	humanoid.JumpPower = if jumpReady then MOVE.JumpPower else 0
	-- Footsteps
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	if grounded and moving and currentSpeed > 4 and not ClientState.Sliding and not downed then
		local interval = if sprinting then 0.3 elseif ClientState.Crouching then 0.62 else 0.44
		stepTimer += dt
		if stepTimer >= interval then
			stepTimer = 0
			EffectsController.playSound(material(humanoid), nil, if ClientState.Crouching then 0.45 elseif sprinting then 1.2 else 0.8)
		end
	else
		stepTimer = 0.3
	end
	-- Falling
	if not grounded then
		fallStartY = math.max(fallStartY or root.Position.Y, root.Position.Y)
	elseif fallStartY then
		local height = fallStartY - root.Position.Y
		fallStartY = nil
		if height > 3 then
			FPSCamera.land(math.clamp(height / 30, 0.05, 0.6))
			EffectsController.playSound(if height > 10 then "Land_Hard" else "Land_Soft", nil, 1)
		end
		if height > MOVE.FallDamageHeight then
			local rolled = t - crouchPressedAt <= MOVE.RollWindow + 0.1
			Remotes.get("Stance"):FireServer({ Fall = height, Roll = rolled, Ads = ClientState.ADS, Sprint = false, Crouch = ClientState.Crouching })
			if rolled then
				EffectsController.notify("Rolled the landing", Color3.fromRGB(200, 220, 170))
			end
		end
	end
end

function MovementController.init()
	ContextActionService:BindAction("SiegeSprint", function(_, state)
		if state == Enum.UserInputState.Begin then
			sprintHeld = true
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			sprintHeld = false
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)
	ContextActionService:BindAction("SiegeSprintPad", function(_, state)
		if state == Enum.UserInputState.Begin then
			sprintHeld = not sprintHeld
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonL3)
	ContextActionService:BindAction("SiegeCrouch", function(_, state)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		crouchPressedAt = os.clock()
		local character, humanoid, root = humanoidAndRoot()
		if not character or not humanoid or not root or character:GetAttribute("Downed") then
			return Enum.ContextActionResult.Sink
		end
		if ClientState.Sprinting and startSlide(humanoid, root) then
			return Enum.ContextActionResult.Sink
		end
		ClientState.Crouching = not ClientState.Crouching
		EffectsController.playSound("Crouch", nil, 1)
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
	LocalPlayer.CharacterAdded:Connect(function(character)
		stamina = maxStamina()
		ClientState.Crouching = false
		ClientState.Sliding = false
		ClientState.Sprinting = false
		currentSpeed = 0
		fallStartY = nil
		local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
		if humanoid then
			humanoid.StateChanged:Connect(function(_, new)
				if new == Enum.HumanoidStateType.Jumping then
					local t = os.clock()
					stamina = math.max(0, stamina - STAMINA.JumpCost)
					lastDrain = t
					jumpStack = if t - jumpCooldownUntil < 1.2 then jumpStack + 1 else 0
					jumpCooldownUntil = t + MOVE.JumpCooldown + MOVE.JumpCooldownStack * jumpStack
					EffectsController.playSound("Jump", nil, 1)
				end
			end)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind, data)
		if kind == "Stamina" and typeof(data) == "table" and typeof(data.Amount) == "number" then
			MovementController.restoreStamina(data.Amount)
		elseif kind == "Dash" and typeof(data) == "table" and typeof(data.Direction) == "Vector3" and typeof(data.Distance) == "number" then
			local time = if typeof(data.Time) == "number" then math.max(0.1, data.Time) else 0.35
			local flat = Vector3.new(data.Direction.X, 0, data.Direction.Z)
			if flat.Magnitude > 0.1 and data.Distance > 0 then
				dash = { Direction = flat.Unit, Speed = data.Distance / time, Ends = os.clock() + time }
				MovementController.stopSprint()
				FPSCamera.shake(0.05)
			end
		end
	end)
	Remotes.get("Knockback").OnClientEvent:Connect(function(velocity)
		local _, _, root = humanoidAndRoot()
		if root and typeof(velocity) == "Vector3" then
			root.AssemblyLinearVelocity += velocity
		end
	end)
	RunService:BindToRenderStep("SiegeMovement", Enum.RenderPriority.Input.Value + 1, step)
end

return MovementController
