-- Attack, ability and movement input. Animations start immediately on this client; the server checks
-- every request and applies the damage.
--
--   LMB       attack (melee combo / fire; hold for automatic fire)
--   RMB       heavy attack (melee heroes) / aim down sights (Commando, hold)
--   Space     tap: dodge roll · hold: sprint
--   Q E F     abilities          R  reload          V  fire mode (auto / semi)
-- Gamepad and touch buttons are bound too.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(Shared.UI.ClientState)
local AnimationController = require(script.Parent.AnimationController)
local CameraController = require(script.Parent.CameraController)
local EffectsController = require(script.Parent.EffectsController)
local MovementController = require(script.Parent.MovementController)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local InputController = {}

local firing = false
local triggerReleased = true
local comboIndex = 0
local lastPrimary = 0
local nextPrimary = 0
local lastShot = 0
local busyUntil = 0
local spinUntil = 0
local fireMode = "Auto"
local spinStartedAt: number? = nil -- Juggernaut: when the barrels started spinning
local triggerLetGoAt = 0
local adsAnimPlaying: string? = nil
local rng = Random.new()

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
	if ClientState.MenuOpen or MovementController.isDodging() then
		return false
	end
	local phase = GameState:GetAttribute("Phase")
	return phase ~= "Loading" and phase ~= "Victory" and phase ~= "Defeat"
end

local function hasStamina(): boolean
	return (LocalPlayer:GetAttribute("Stamina") or 0) > 0
end

-- The muzzle of your gun (its Muzzle attachment), or your right hand.
local function muzzlePosition(): Vector3?
	local character = LocalPlayer.Character
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Weapon") then
			local muzzle = child:FindFirstChild("Muzzle", true)
			if muzzle and muzzle:IsA("Attachment") then
				return muzzle.WorldPosition
			end
		end
	end
	local hand = character:FindFirstChild("RightHand")
	return if hand and hand:IsA("BasePart") then hand.Position else nil
end

local function spreadDirection(direction: Vector3, degrees: number): Vector3
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	return (cf * CFrame.Angles(0, 0, rng:NextNumber(0, math.pi * 2)) * CFrame.Angles(angle, 0, 0)).LookVector
end

---------------------------------------------------------------------------------------------------
-- Aim down sights

local function setAds(on: boolean)
	local hero = currentHero()
	local anim = hero and hero.Primary.AdsAnim
	if on and not (hero and hero.Primary.Type == "Gun" and canAct()) then
		on = false
	end
	if on and LocalPlayer:GetAttribute("Reloading") then
		on = false
	end
	if ClientState.ADS == on then
		return
	end
	ClientState.ADS = on
	if on then
		MovementController.setSprintRequested(false)
		if anim then
			AnimationController.playOwn(anim, { Looped = true, FadeTime = 0.12 })
			adsAnimPlaying = anim
		end
	elseif adsAnimPlaying then
		AnimationController.stopOwn(adsAnimPlaying, 0.12)
		adsAnimPlaying = nil
	end
end

---------------------------------------------------------------------------------------------------
-- Attacks

local function fireGun(hero: any)
	local primary = hero.Primary
	local t = now()
	if ClientState.Sprinting then
		MovementController.setSprintRequested(false)
		return
	end
	if (fireMode == "Semi" or primary.Semi) and not triggerReleased then
		return
	end
	-- The rotary cannon only fires once its barrels are up to speed.
	if primary.SpinUp and (spinStartedAt == nil or t - spinStartedAt < primary.SpinUp) then
		return
	end
	local overdrive = (LocalPlayer:GetAttribute("OverdriveUntil") or 0) > t
	local rate = primary.FireRate * (LocalPlayer:GetAttribute("Stat_AttackSpeed") or 1) * (if overdrive then hero.Abilities.F.FireRateMultiplier or 1 else 1)
	if t - lastShot < 1 / rate then
		return
	end
	if not overdrive then
		if LocalPlayer:GetAttribute("Reloading") then
			return
		end
		if (LocalPlayer:GetAttribute("Ammo") or 0) <= 0 then
			if triggerReleased or t - lastShot > 0.35 then
				EffectsController.playSound("EmptyClick", nil, 1, 0.02)
				lastShot = t
			end
			triggerReleased = false
			if (LocalPlayer:GetAttribute("ReserveAmmo") or 1) > 0 then
				Remotes.get("Reload"):FireServer()
			end
			return
		end
	end
	triggerReleased = false
	lastShot = t
	local aim = CameraController.aimPoint()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local moving = humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
	local ads = ClientState.ADS
	AnimationController.playOwn(primary.FireAnims[1], { FadeTime = 0.02 })
	Remotes.get("Primary"):FireServer(aim, nil, { Ads = ads, Moving = moving })

	-- Local tracer with the same spread the server uses, muzzle flash and recoil.
	local muzzle = muzzlePosition()
	if muzzle then
		local spread = if ads then (primary.AdsSpread or 0.3) else (primary.HipSpread or primary.Spread or 2)
		if moving and not ads then
			spread += primary.MoveSpread or 0
		end
		local direction = spreadDirection((aim - muzzle).Unit, spread)
		EffectsController.tracer(muzzle, muzzle + direction * (aim - muzzle).Magnitude)
		EffectsController.muzzleFlash(muzzle)
	end
	EffectsController.playSound(primary.FireSound or "Shot", nil, 0.6, 0.04)
	local recoil = primary.Recoil
	if recoil and not overdrive then
		local scale = if ads then recoil.AdsMultiplier else 1
		CameraController.kick(recoil.Vertical * scale * rng:NextNumber(0.85, 1.15), rng:NextNumber(-recoil.Horizontal, recoil.Horizontal) * scale, recoil.Recovery)
	end
end

-- Turns the rotary cannon's barrels while they spin, winding up and down smoothly.
local barrelAngle, barrelSpeed = 0, 0
local function spinBarrels(dt: number)
	local target = if ClientState.Spinning then 28 else 0
	barrelSpeed += (target - barrelSpeed) * math.clamp(dt * 4, 0, 1)
	if barrelSpeed < 0.05 then
		return
	end
	barrelAngle = (barrelAngle + barrelSpeed * dt) % (2 * math.pi)
	local character = LocalPlayer.Character
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Weapon") then
			local motor = child:FindFirstChild("BarrelSpin", true)
			if motor and motor:IsA("Motor6D") then
				motor.Transform = CFrame.Angles(0, 0, barrelAngle)
			end
		end
	end
end

local function swingMelee(hero: any)
	local primary = hero.Primary
	local t = now()
	if t < nextPrimary or not hasStamina() then
		return
	end
	if t - lastPrimary > primary.ComboReset then
		comboIndex = 1
	else
		comboIndex = comboIndex % #primary.Combo + 1
	end
	local step = primary.Combo[comboIndex]
	local aim = CameraController.aimPoint()
	CameraController.faceAim(aim)
	lastPrimary = t
	local recover = step.Recover / (LocalPlayer:GetAttribute("Stat_AttackSpeed") or 1)
	nextPrimary = t + recover
	MovementController.setSprintRequested(false)
	MovementController.slowFor(recover * 0.85)
	AnimationController.playOwn(step.Anim, { FadeTime = 0.05 })
	Remotes.get("Primary"):FireServer(aim, comboIndex)
	MovementController.commit(step.Impact)
	task.delay(step.Impact * 0.8, function()
		local character = LocalPlayer.Character
		local hand = character and character:FindFirstChild("RightHand")
		EffectsController.playSound(primary.SwingSound or "Slash", if hand and hand:IsA("BasePart") then hand.Position else nil, 0.9)
	end)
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
	if hero.Primary.Type == "Gun" then
		fireGun(hero)
	else
		swingMelee(hero)
	end
end

local function tryHeavy()
	local hero = currentHero()
	local heavy = hero and hero.Heavy
	if not heavy or not canAct() or not hasStamina() then
		return
	end
	local t = now()
	if t < busyUntil or t < spinUntil or t < nextPrimary then
		return
	end
	local recover = heavy.Recover / (LocalPlayer:GetAttribute("Stat_AttackSpeed") or 1)
	nextPrimary = t + recover
	busyUntil = t + recover * 0.8
	lastPrimary = t
	comboIndex = 0
	MovementController.setSprintRequested(false)
	MovementController.slowFor(recover, 0.15)
	AnimationController.playOwn(heavy.Anim, { FadeTime = 0.05 })
	Remotes.get("Heavy"):FireServer()
	MovementController.commit(heavy.Impact)
	task.delay(heavy.Impact * 0.75, function()
		-- The heavy swing uses the hero's swing sound, pitched down so it feels weightier.
		local sound = EffectsController.playSound(hero.Primary.SwingSound or "Slash", nil, 1.1, 0)
		if sound then
			sound.PlaybackSpeed = 0.8
		end
	end)
	task.delay(heavy.Impact, function()
		EffectsController.addShake(0.45)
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
	MovementController.commit(ability.Impact or ability.Release or 0)
	setAds(false)
	local kind = ability.Kind
	if kind == "Spin" then
		spinUntil = t + ability.Duration
		AnimationController.playOwn(ability.Anim, { Looped = true, FadeTime = 0.1 })
		task.delay(ability.Duration, function()
			AnimationController.stopOwn(ability.Anim, 0.2)
		end)
	elseif kind == "Guard" then
		busyUntil = t + ability.Duration
		MovementController.slowFor(ability.Duration, 0.4)
		AnimationController.playOwn(ability.Anim, { Looped = true, FadeTime = 0.1 })
		task.delay(ability.Duration, function()
			AnimationController.stopOwn(ability.Anim, 0.2)
		end)
	else
		busyUntil = t + (ability.Lock or 0.3)
		if ability.Anim then
			AnimationController.playOwn(ability.Anim, { FadeTime = 0.05 })
		end
		if kind == "Slam" then
			MovementController.slowFor(ability.Lock or 0.8, 0.1)
		end
	end
	if kind == "Slam" then
		task.delay(ability.Impact, function()
			EffectsController.addShake(0.5)
		end)
	end
end

---------------------------------------------------------------------------------------------------

local function bindAction(name: string, keys: { Enum.KeyCode | Enum.UserInputType }, title: string, position: UDim2, handler: (Enum.UserInputState) -> ())
	ContextActionService:BindAction(name, function(_, state)
		handler(state)
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(keys))
	ContextActionService:SetTitle(name, title)
	ContextActionService:SetPosition(name, position)
end

-- Right mouse / L2 / touch: heavy attack for melee heroes, aim down sights for guns.
local function secondary(pressed: boolean)
	local hero = currentHero()
	if not hero then
		return
	end
	if hero.Primary.Type == "Gun" then
		setAds(pressed)
	elseif pressed then
		tryHeavy()
	end
end

function InputController.init()
	LocalPlayer:SetAttribute("FireMode", fireMode)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			firing = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			secondary(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			firing = false
			triggerReleased = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			secondary(false)
		end
	end)

	bindAction("ZSAttack", { Enum.KeyCode.ButtonR2 }, "Attack", UDim2.new(1, -110, 1, -150), function(state)
		firing = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
		if not firing then
			triggerReleased = true
		end
	end)
	-- Analog triggers send Change events while held, so only a real press or release counts.
	local secondaryHeld = false
	bindAction("ZSSecondary", { Enum.KeyCode.ButtonL2 }, "Aim", UDim2.new(1, -200, 1, -60), function(state)
		local held = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
		if held ~= secondaryHeld then
			secondaryHeld = held
			secondary(held)
		end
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
			setAds(false)
			Remotes.get("Reload"):FireServer()
		end
	end)
	bindAction("ZSFireMode", { Enum.KeyCode.V, Enum.KeyCode.DPadLeft }, "Mode", UDim2.new(1, -280, 1, -100), function(state)
		local hero = currentHero()
		if state == Enum.UserInputState.Begin and hero and hero.Primary.Type == "Gun" and not hero.Primary.Semi then
			fireMode = if fireMode == "Auto" then "Semi" else "Auto"
			LocalPlayer:SetAttribute("FireMode", fireMode)
			EffectsController.playSound("Ping", nil, 0.4)
		end
	end)

	-- Dodge key: tap to roll, hold to sprint (like Dark Souls).
	local pressedAt: number? = nil
	bindAction("ZSDodge", { Enum.KeyCode.Space, Enum.KeyCode.ButtonB }, "Roll", UDim2.new(1, -60, 1, -60), function(state)
		if state == Enum.UserInputState.Begin then
			local stamp = os.clock()
			pressedAt = stamp
			task.delay(Config.Movement.SprintHoldTime, function()
				if pressedAt == stamp then
					MovementController.setSprintRequested(true)
				end
			end)
		elseif state == Enum.UserInputState.End then
			local held = if pressedAt then os.clock() - pressedAt else math.huge
			pressedAt = nil
			MovementController.setSprintRequested(false)
			if held < Config.Movement.SprintHoldTime and canAct() then
				setAds(false)
				if MovementController.dodge() then
					busyUntil = now() + Config.Movement.DodgeDuration * 0.85
				end
			end
		end
	end)

	-- Reloading drops the sights and plays the reload.
	LocalPlayer:GetAttributeChangedSignal("Reloading"):Connect(function()
		local hero = currentHero()
		if LocalPlayer:GetAttribute("Reloading") and hero and hero.Primary.ReloadAnim then
			setAds(false)
			AnimationController.playOwn(hero.Primary.ReloadAnim, { FadeTime = 0.1 })
			EffectsController.playSound("Reload", nil, 1, 0)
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
		triggerReleased = true
		busyUntil = 0
		spinUntil = 0
		comboIndex = 0
		adsAnimPlaying = nil
		ClientState.ADS = false
	end)

	RunService.RenderStepped:Connect(function(dt)
		ClientState.Attacking = firing and canAct()
		if ClientState.ADS and not canAct() then
			setAds(false)
		end
		-- Spin-up: the barrels keep turning for a moment after the trigger is let go.
		local hero = currentHero()
		local t = now()
		if hero and hero.Primary.SpinUp and firing and canAct() and not LocalPlayer:GetAttribute("Reloading") then
			if spinStartedAt == nil then
				spinStartedAt = t
				EffectsController.playSound("Dodge", nil, 0.6, 0)
			end
			triggerLetGoAt = t
		elseif spinStartedAt and t - triggerLetGoAt > 0.35 then
			spinStartedAt = nil
		end
		ClientState.Spinning = spinStartedAt ~= nil
		spinBarrels(dt)
		if firing then
			tryPrimary()
		end
	end)
end

return InputController
