-- Attack and ability input. Animations start immediately on this client; the server checks the
-- request and applies the damage. Keyboard/mouse, gamepad and touch buttons are all bound.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local AnimationController = require(script.Parent.AnimationController)
local CameraController = require(script.Parent.CameraController)
local ClientState = require(Shared.UI.ClientState)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local InputController = {}

local firing = false
local comboIndex = 0
local lastPrimary = 0
local nextPrimary = 0
local lastShot = 0
local fireRight = false
local busyUntil = 0
local spinUntil = 0

local function now(): number
	return ClientState.serverNow()
end

local function currentHero(): any
	local name = LocalPlayer:GetAttribute("Hero")
	return if name and name ~= "" then Heroes[name] else nil
end

local function canAct(): boolean
	local character = LocalPlayer.Character
	if not character or not Util.isAlive(character) or LocalPlayer:GetAttribute("Downed") then
		return false
	end
	if ClientState.MenuOpen then
		return false
	end
	local phase = GameState:GetAttribute("Phase")
	return phase ~= "Loading" and phase ~= "Victory" and phase ~= "Defeat"
end

local function handPosition(handName: string): Vector3?
	local character = LocalPlayer.Character
	local hand = character and character:FindFirstChild(handName)
	return if hand and hand:IsA("BasePart") then hand.Position else nil
end

local function tryPrimary()
	local hero = currentHero()
	if not hero or not canAct() then
		return
	end
	local t = now()
	if t < busyUntil or t < spinUntil then
		return
	end
	local primary = hero.Primary
	local aim = CameraController.aimPoint()
	if primary.Type == "Melee" then
		if t < nextPrimary then
			return
		end
		if t - lastPrimary > primary.ComboReset then
			comboIndex = 1
		else
			comboIndex = comboIndex % #primary.Combo + 1
		end
		local step = primary.Combo[comboIndex]
		CameraController.faceAim(aim)
		lastPrimary = t
		nextPrimary = t + step.Recover / (LocalPlayer:GetAttribute("Stat_AttackSpeed") or 1)
		AnimationController.playOwn(step.Anim, { FadeTime = 0.05 })
		Remotes.get("Primary"):FireServer(aim, comboIndex)
		task.delay(step.Impact * 0.8, function()
			EffectsController.playSound("Slash", handPosition("RightHand"), 0.8)
		end)
	elseif primary.Type == "Gun" then
		local overdrive = (LocalPlayer:GetAttribute("OverdriveUntil") or 0) > t
		local rate = primary.FireRate * (LocalPlayer:GetAttribute("Stat_AttackSpeed") or 1) * (if overdrive then hero.Abilities.F.FireRateMultiplier else 1)
		if t - lastShot < 1 / rate then
			return
		end
		if not overdrive then
			if LocalPlayer:GetAttribute("Reloading") then
				return
			end
			if (LocalPlayer:GetAttribute("Ammo") or 0) <= 0 then
				Remotes.get("Reload"):FireServer()
				return
			end
		end
		lastShot = t
		CameraController.faceAim(aim)
		fireRight = not fireRight
		AnimationController.playOwn(if fireRight then primary.FireAnims[1] else primary.FireAnims[2], { FadeTime = 0.02 })
		Remotes.get("Primary"):FireServer(aim, nil)
		local muzzle = handPosition(if fireRight then "RightHand" else "LeftHand")
		if muzzle then
			EffectsController.tracer(muzzle, aim)
		end
		EffectsController.playSound("Shot", nil, 0.5)
	end
end

local function roll(ability: any)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		return
	end
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = Util.flatUnit(workspace.CurrentCamera.CFrame.LookVector)
	else
		direction = Util.flatUnit(direction)
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * (ability.Distance / ability.Duration)
	velocity.MaxForce = 1e6
	velocity.Parent = root
	task.delay(ability.Duration, function()
		velocity:Destroy()
		attachment:Destroy()
	end)
end

local function tryAbility(slot: string)
	local hero = currentHero()
	if not hero or not canAct() then
		return
	end
	local ability = hero.Abilities[slot]
	local t = now()
	if t < (LocalPlayer:GetAttribute("CD_" .. slot) or 0) or t < busyUntil or t < spinUntil then
		return
	end
	local aim = CameraController.aimPoint()
	CameraController.faceAim(aim)
	Remotes.get("Ability"):FireServer(slot, aim)
	local kind = ability.Kind
	if kind == "Spin" then
		spinUntil = t + ability.Duration
		AnimationController.playOwn(ability.Anim, { Looped = true, FadeTime = 0.1 })
		task.delay(ability.Duration, function()
			AnimationController.stopOwn(ability.Anim, 0.2)
		end)
	elseif kind == "Guard" then
		busyUntil = t + ability.Duration
		AnimationController.playOwn(ability.Anim, { Looped = true, FadeTime = 0.1 })
		task.delay(ability.Duration, function()
			AnimationController.stopOwn(ability.Anim, 0.2)
		end)
	elseif kind == "Roll" then
		busyUntil = t + ability.Duration
		AnimationController.playOwn(ability.Anim, { FadeTime = 0.05 })
		roll(ability)
	else
		busyUntil = t + (ability.Lock or 0.3)
		if ability.Anim then
			AnimationController.playOwn(ability.Anim, { FadeTime = 0.05 })
		end
	end
	if kind == "Slam" then
		task.delay(ability.Impact, function()
			EffectsController.addShake(0.5)
		end)
	end
end

local function bindAction(name: string, keys: { Enum.KeyCode | Enum.UserInputType }, title: string, position: UDim2, handler: (Enum.UserInputState) -> ())
	ContextActionService:BindAction(name, function(_, state)
		handler(state)
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(keys))
	ContextActionService:SetTitle(name, title)
	ContextActionService:SetPosition(name, position)
end

function InputController.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
			firing = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			firing = false
		end
	end)

	bindAction("ZSAttack", { Enum.KeyCode.ButtonR2 }, "Attack", UDim2.new(1, -110, 1, -150), function(state)
		firing = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	end)
	bindAction("ZSAbilityQ", { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 }, "Q", UDim2.new(1, -190, 1, -110), function(state)
		if state == Enum.UserInputState.Begin then
			tryAbility("Q")
		end
	end)
	bindAction("ZSAbilityE", { Enum.KeyCode.E, Enum.KeyCode.ButtonR1 }, "E", UDim2.new(1, -170, 1, -190), function(state)
		if state == Enum.UserInputState.Begin then
			tryAbility("E")
		end
	end)
	bindAction("ZSAbilityF", { Enum.KeyCode.F, Enum.KeyCode.ButtonY }, "F", UDim2.new(1, -95, 1, -230), function(state)
		if state == Enum.UserInputState.Begin then
			tryAbility("F")
		end
	end)
	bindAction("ZSReload", { Enum.KeyCode.R, Enum.KeyCode.ButtonX }, "R", UDim2.new(1, -250, 1, -170), function(state)
		local hero = currentHero()
		if state == Enum.UserInputState.Begin and hero and hero.Primary.Type == "Gun" and canAct() then
			Remotes.get("Reload"):FireServer()
		end
	end)

	-- Play the reload animation whenever the server starts a reload.
	LocalPlayer:GetAttributeChangedSignal("Reloading"):Connect(function()
		local hero = currentHero()
		if LocalPlayer:GetAttribute("Reloading") and hero and hero.Primary.ReloadAnim then
			AnimationController.playOwn(hero.Primary.ReloadAnim, { FadeTime = 0.1 })
		end
	end)

	-- Your own revive prompt is for your teammates, not you.
	workspace.DescendantAdded:Connect(function(inst)
		if inst:IsA("ProximityPrompt") and inst:GetAttribute("RevivePlayer") == LocalPlayer.UserId then
			inst.Enabled = false
		end
	end)

	LocalPlayer.CharacterAdded:Connect(function()
		firing = false
		busyUntil = 0
		spinUntil = 0
		comboIndex = 0
	end)

	RunService.RenderStepped:Connect(function()
		ClientState.Attacking = firing and canAct()
		if firing then
			tryPrimary()
		end
	end)
end

return InputController
