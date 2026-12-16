-- Heavy, Dark Souls-like movement for your hero: you build up speed instead of starting at full speed,
-- the body turns at a limited rate, attacks and aiming slow you down, hits make you stagger, and the
-- dodge key rolls (tap) or sprints (hold). Stamina comes from the server ("Stamina" attribute); the
-- server also checks every roll and sprint.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local ClientState = require(Shared.UI.ClientState)
local AnimationController = require(script.Parent.AnimationController)
local CameraController = require(script.Parent.CameraController)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local Movement = Config.Movement

local MovementController = {}

local speedFactor = 0
local sprintRequested = false
local sprintAnimPlaying: string? = nil
local dodgeUntil = 0
local committedUntil = 0
local dodgeDirection = Vector3.new(0, 0, -1)
local flinchUntil = 0
local slowUntil = 0
local slowMultiplier = 1

local function now(): number
	return os.clock()
end

local function heroState(): (Model?, Humanoid?, BasePart?, any)
	local character = LocalPlayer.Character
	local heroName = character and character:GetAttribute("Hero")
	if not character or not heroName then
		return nil, nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not (root and root:IsA("BasePart")) then
		return nil, nil, nil, nil
	end
	return character, humanoid, root, Heroes[heroName]
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Slows you to `multiplier` of your speed for `seconds` (used while swinging a weapon).
function MovementController.slowFor(seconds: number, multiplier: number?)
	slowUntil = math.max(slowUntil, now() + seconds)
	slowMultiplier = multiplier or Movement.AttackSlow
end

function MovementController.isDodging(): boolean
	return now() < dodgeUntil
end

function MovementController.setSprintRequested(requested: boolean)
	sprintRequested = requested
end

-- An attack or ability is about to land; like the server, refuse to roll until it does.
function MovementController.commit(duration: number)
	committedUntil = math.max(committedUntil, now() + duration)
end

-- Dodge roll in the direction you're moving (or forward). Returns true if it started.
function MovementController.dodge(): boolean
	local character, humanoid, root = heroState()
	if not (character and humanoid and root) or character:GetAttribute("Downed") or ClientState.MenuOpen then
		return false
	end
	local t = now()
	if t < dodgeUntil or t < committedUntil or (LocalPlayer:GetAttribute("Stamina") or 0) <= 0 then
		return false
	end
	local direction = flat(humanoid.MoveDirection)
	if direction.Magnitude < 0.1 then
		direction = flat(root.CFrame.LookVector)
	end
	if direction.Magnitude < 0.01 then
		return false
	end
	dodgeDirection = direction.Unit
	dodgeUntil = t + Movement.DodgeDuration
	ClientState.ADS = false
	sprintRequested = false
	root.CFrame = CFrame.lookAt(root.Position, root.Position + dodgeDirection)
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.PlaneVelocity = Vector2.new(dodgeDirection.X, dodgeDirection.Z) * (Movement.DodgeDistance / Movement.DodgeDuration)
	velocity.MaxForce = 1e6
	velocity.Parent = root
	task.delay(Movement.DodgeDuration * 0.85, function()
		velocity:Destroy()
		attachment:Destroy()
	end)
	AnimationController.playOwn("Dodge_Roll", { FadeTime = 0.05 })
	EffectsController.playSound("Dodge", nil, 1)
	Remotes.get("Dodge"):FireServer()
	return true
end

-- A hard hit: stagger briefly.
function MovementController.flinch()
	local character = heroState()
	if not character or now() < dodgeUntil then
		return
	end
	flinchUntil = now() + Movement.FlinchDuration
	AnimationController.playOwn("Hit_Flinch", { FadeTime = 0.05 })
end

local function turnTowards(root: BasePart, direction: Vector3, degreesPerSecond: number, dt: number)
	local target = flat(direction)
	if target.Magnitude < 0.01 then
		return
	end
	local look = flat(root.CFrame.LookVector)
	local current = math.atan2(-look.X, -look.Z)
	local desired = math.atan2(-target.X, -target.Z)
	local delta = (desired - current + math.pi) % (2 * math.pi) - math.pi
	local step = math.rad(degreesPerSecond) * dt
	local yaw = current + math.clamp(delta, -step, step)
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
end

local function setSprintAnim(hero: any, sprinting: boolean)
	local anim = hero and hero.Primary.SprintAnim
	local wanted = if sprinting then anim else nil
	if sprintAnimPlaying == wanted then
		return
	end
	if sprintAnimPlaying then
		AnimationController.stopOwn(sprintAnimPlaying, 0.15)
	end
	sprintAnimPlaying = wanted
	if wanted then
		AnimationController.playOwn(wanted, { Looped = true, FadeTime = 0.15 })
	end
end

function MovementController.init()
	RunService:BindToRenderStep("ZombieSiegeMovement", Enum.RenderPriority.Input.Value + 1, function(dt)
		local character, humanoid, root, hero = heroState()
		if not (character and humanoid and root and hero) then
			local anyHumanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if anyHumanoid then
				anyHumanoid.AutoRotate = true
			end
			if ClientState.Sprinting then
				ClientState.Sprinting = false
			end
			return
		end
		local t = now()
		local downed = character:GetAttribute("Downed") == true
		local base = humanoid:GetAttribute("BaseWalkSpeed")
		if typeof(base) ~= "number" then
			base = hero.WalkSpeed
		end
		local move = flat(humanoid.MoveDirection)
		local moving = move.Magnitude > 0.1
		local dodging = t < dodgeUntil

		-- Speed: build up from StartSpeed to full over Acceleration seconds.
		if moving then
			speedFactor = math.min(1, speedFactor + dt / Movement.Acceleration)
		else
			speedFactor = 0
		end
		local multiplier = Movement.StartSpeed + (1 - Movement.StartSpeed) * speedFactor
		local stamina = LocalPlayer:GetAttribute("Stamina") or 0
		local sprinting = sprintRequested and moving and stamina > 0 and not ClientState.ADS and not dodging and not downed and not ClientState.Attacking
		if sprinting ~= ClientState.Sprinting then
			ClientState.Sprinting = sprinting
			Remotes.get("Sprint"):FireServer(sprinting)
		end
		setSprintAnim(hero, sprinting)
		if sprinting then
			multiplier *= Movement.SprintMultiplier
		end
		if ClientState.ADS then
			multiplier *= hero.Primary.AdsSpeedMultiplier or Movement.AdsSlow
		end
		local attacking = t < slowUntil
		if attacking then
			multiplier *= slowMultiplier
		end
		if t < flinchUntil then
			multiplier *= Movement.FlinchSlow
		end
		if dodging then
			multiplier = 0 -- the roll's own velocity moves you
		end
		humanoid.WalkSpeed = base * multiplier

		-- Turning: limited rate, faster when the camera is locked so aiming stays responsive.
		humanoid.AutoRotate = false
		if dodging then
			turnTowards(root, dodgeDirection, 2000, dt)
		elseif CameraController.isLocked() then
			turnTowards(root, workspace.CurrentCamera.CFrame.LookVector, if attacking then 300 else 900, dt)
		elseif ClientState.Attacking or ClientState.ADS then
			turnTowards(root, CameraController.aimPoint() - root.Position, if attacking then 300 else Movement.TurnRate, dt)
		elseif moving then
			turnTowards(root, move, if attacking then 200 else Movement.TurnRate, dt)
		end
	end)

	Remotes.get("Flinch").OnClientEvent:Connect(function()
		MovementController.flinch()
		EffectsController.addShake(0.35)
	end)

	LocalPlayer.CharacterAdded:Connect(function()
		speedFactor = 0
		sprintRequested = false
		sprintAnimPlaying = nil
		dodgeUntil = 0
		flinchUntil = 0
		slowUntil = 0
		ClientState.Sprinting = false
		ClientState.ADS = false
	end)
end

return MovementController
