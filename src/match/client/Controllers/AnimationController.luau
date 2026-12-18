-- Plays every custom animation on this client.
--
-- Two ways to play an animation (docs/ASSET_CONTRACT.md):
-- * Uploaded: an Animation asset played through the model's Animator. Tracks on your own character
--   replicate to everyone, so other players' characters are left to replication.
-- * Fallback: the keyframes exported from Blender (Shared/Generated/AnimationData), applied to the
--   Motor6D transforms every frame. Used when an upload is missing or cannot play in this experience.
--   Nothing replicates, so every client plays fallback animations for every character.
--
-- Looping animations follow attributes the server sets: HoldAnim (weapon hold), AnimState (Downed,
-- Revive, Victory). Zombie walking and idling is worked out here from each zombie's velocity.
--
-- Joints are Motor6Ds on the rigs the game builds (bots, the Hollow) and AnimationConstraints on player
-- avatars (Roblox's newer avatar joints); both have a Transform, and their fixed frame is the Motor6D's C0
-- or the constraint's Attachment0. Player bodies also aim here every frame: the hips turn towards where
-- the body is moving (so a strafe with shift lock doesn't slide on forward-walking legs) while the chest
-- stays on the aim, and the chest tilts with the aim's pitch (less for melee weapons).
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimLibrary = require(Shared.AnimLibrary)
local Remotes = require(Shared.Remotes)
local Weapons = require(Shared.Config.Weapons)
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer

local AnimationController = {}

-- HoldEnd: a clip that doesn't loop stays on its last key until it is stopped (Bow_Draw ends at full draw,
-- Shield_Block with the shield up); a looping clip (such as a stand-in) just loops.
export type PlayOptions = { Speed: number?, Looped: boolean?, FadeTime: number?, Weight: number?, HoldEnd: boolean? }

type Record = {
	Clip: AnimLibrary.Clip,
	Time: number,
	Speed: number,
	Weight: number,
	TargetWeight: number,
	FadeTime: number,
	Looped: boolean,
	HoldEnd: boolean,
	Stopping: boolean,
	Order: number,
}

-- A Motor6D or an AnimationConstraint (see the header).
type Joint = any

type ModelState = {
	Model: Model,
	IsNpc: boolean,
	IsZombie: boolean,
	IsBot: boolean,
	Tracks: { [string]: AnimationTrack },
	HeldTracks: { [AnimationTrack]: boolean },
	Records: { [string]: Record },
	Motors: { [string]: Joint }?,
	Touched: { [Joint]: boolean },
	Hold: string?,
	State: string?,
	Stance: string?,
	Locomotion: string?,
	Connections: { RBXScriptConnection },
	Body: { Root: Joint?, Waist: Joint?, RootBase: CFrame?, WaistBase: CFrame? }?,
	HipYaw: number,
	Pitch: number,
}

local states: { [Model]: ModelState } = {}
local order = 0

local function isOtherPlayersCharacter(model: Model): boolean
	local player = Players:GetPlayerFromCharacter(model)
	return player ~= nil and player ~= LocalPlayer
end

-- Whether this client should play `name` on `model` (uploaded tracks on other players replicate).
local function shouldPlay(model: Model, name: string): boolean
	if isOtherPlayersCharacter(model) then
		return not AnimLibrary.useUploaded(name)
	end
	return true
end

local function cleanup(model: Model)
	local state = states[model]
	if not state then
		return
	end
	for _, connection in state.Connections do
		connection:Disconnect()
	end
	states[model] = nil
end

local function getState(model: Model): ModelState
	local state = states[model]
	if state then
		return state
	end
	local infectedFolder = workspace:FindFirstChild("Infected")
	local botsFolder = workspace:FindFirstChild("Bots")
	local isZombie = infectedFolder ~= nil and model.Parent == infectedFolder
	local isBot = botsFolder ~= nil and model.Parent == botsFolder
	state = {
		Model = model,
		IsNpc = isZombie or isBot,
		IsZombie = isZombie,
		IsBot = isBot,
		Tracks = {},
		HeldTracks = {},
		Records = {},
		Motors = nil,
		Touched = {},
		Hold = nil,
		State = nil,
		Stance = nil,
		Locomotion = nil,
		Connections = {},
		Body = nil,
		HipYaw = 0,
		Pitch = 0,
	}
	states[model] = state
	table.insert(
		state.Connections,
		model.DescendantAdded:Connect(function(inst)
			if inst:IsA("Motor6D") or inst:IsA("AnimationConstraint") then
				state.Motors = nil
				state.Body = nil
			end
		end)
	)
	table.insert(
		state.Connections,
		model.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				cleanup(model)
			end
		end)
	)
	return state
end

-- The part a joint moves.
local function part1Of(joint: Joint): Instance?
	if joint:IsA("Motor6D") then
		return joint.Part1
	end
	local attachment = joint.Attachment1
	return if attachment then attachment.Parent else nil
end

-- A joint's fixed frame on its first part, and setting it.
local function frameOf(joint: Joint): CFrame
	if joint:IsA("Motor6D") then
		return joint.C0
	end
	local attachment = joint.Attachment0
	return if attachment then attachment.CFrame else CFrame.identity
end

local function setFrame(joint: Joint, frame: CFrame)
	if joint:IsA("Motor6D") then
		joint.C0 = frame
	else
		local attachment = joint.Attachment0
		if attachment then
			attachment.CFrame = frame
		end
	end
end

-- The model's joints by the name of the part each moves.
local function motorsOf(state: ModelState): { [string]: Joint }
	local motors = state.Motors
	if motors then
		return motors
	end
	local found: { [string]: Joint } = {}
	for _, inst in state.Model:GetDescendants() do
		if inst:IsA("Motor6D") or inst:IsA("AnimationConstraint") then
			local part1 = part1Of(inst)
			if part1 then
				found[part1.Name] = inst
			end
		end
	end
	state.Motors = found
	return found
end

local function animatorOf(model: Model): Animator?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	return animator
end

local function loadTrack(state: ModelState, name: string): AnimationTrack?
	local track = state.Tracks[name]
	if track then
		return track
	end
	local animation = AnimLibrary.getAnimation(name)
	local animator = animatorOf(state.Model)
	if not (animation and animator) then
		return nil
	end
	local ok, result = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not result then
		AnimLibrary.markFailed(name)
		return nil
	end
	state.Tracks[name] = result
	-- An animation this experience is not allowed to use loads with no length; switch to the fallback.
	task.delay(4, function()
		if result.Length == 0 then
			AnimLibrary.markFailed(name)
		end
	end)
	return result
end

function AnimationController.play(model: Model, requested: string, options: PlayOptions?)
	-- Hero clips not uploaded yet play their stand-ins (Shared/AnimFallbacks).
	local name = AnimLibrary.resolve(requested)
	if not model or not model.Parent or not shouldPlay(model, name) then
		return
	end
	local opts = options or {}
	local state = getState(model)
	local speed = opts.Speed or 1
	local fade = opts.FadeTime or 0.1
	if AnimLibrary.useUploaded(name) then
		local track = loadTrack(state, name)
		if track then
			if opts.Looped ~= nil then
				track.Looped = opts.Looped
			end
			track:Play(fade, opts.Weight or 1, speed)
			state.HeldTracks[track] = if opts.HoldEnd and not track.Looped then true else nil
			return
		end
	end
	local clip = AnimLibrary.getClip(name)
	if not clip then
		return
	end
	order += 1
	local looped = if opts.Looped ~= nil then opts.Looped else clip.Looped
	state.Records[name] = {
		Clip = clip,
		Time = 0,
		Speed = speed,
		Weight = if fade > 0 then 0 else 1,
		TargetWeight = opts.Weight or 1,
		FadeTime = fade,
		Looped = looped,
		HoldEnd = opts.HoldEnd == true and not looped,
		Stopping = false,
		Order = order,
	}
end

function AnimationController.stop(model: Model, requested: string, fadeTime: number?)
	local name = AnimLibrary.resolve(requested)
	local state = states[model]
	if not state then
		return
	end
	local track = state.Tracks[name]
	if track and track.IsPlaying then
		track:Stop(fadeTime or 0.15)
	end
	local record = state.Records[name]
	if record then
		record.Stopping = true
		record.FadeTime = fadeTime or 0.15
	end
end

function AnimationController.isPlaying(model: Model, requested: string): boolean
	local name = AnimLibrary.resolve(requested)
	local state = states[model]
	if not state then
		return false
	end
	local track = state.Tracks[name]
	return (track ~= nil and track.IsPlaying) or (state.Records[name] ~= nil and not state.Records[name].Stopping)
end

function AnimationController.adjustSpeed(model: Model, requested: string, speed: number)
	local name = AnimLibrary.resolve(requested)
	local state = states[model]
	if not state then
		return
	end
	local track = state.Tracks[name]
	if track then
		track:AdjustSpeed(speed)
	end
	local record = state.Records[name]
	if record then
		record.Speed = speed
	end
end

-- Freezes a model's animations for a moment (the "hit-stop" that makes melee hits feel heavy).
-- One swing can hit several zombies in the same frame: later calls only extend the freeze,
-- so the speeds saved by the first call are the ones restored.
local hitStops: { [Model]: { Until: number, Tracks: { [AnimationTrack]: number }, Records: { [any]: number } } } = {}

function AnimationController.hitStop(model: Model, duration: number)
	local state = states[model]
	if not state then
		return
	end
	local active = hitStops[model]
	if active then
		active.Until = math.max(active.Until, os.clock() + duration)
		return
	end
	local stop = { Until = os.clock() + duration, Tracks = {}, Records = {} }
	hitStops[model] = stop
	for _, track in state.Tracks do
		if track.IsPlaying then
			stop.Tracks[track] = track.Speed
			track:AdjustSpeed(0.03)
		end
	end
	for _, record in state.Records do
		stop.Records[record] = record.Speed
		record.Speed *= 0.03
	end
	task.spawn(function()
		while os.clock() < stop.Until do
			task.wait(stop.Until - os.clock())
		end
		hitStops[model] = nil
		for track, speed in stop.Tracks do
			track:AdjustSpeed(speed)
		end
		for record, speed in stop.Records do
			record.Speed = speed
		end
	end)
end

-- Plays on your own character, and asks the server to pass fallback animations on to other clients.
function AnimationController.playOwn(requested: string, options: PlayOptions?)
	local character = LocalPlayer.Character
	if not character then
		return
	end
	local name = AnimLibrary.resolve(requested)
	AnimationController.play(character, name, options)
	if not AnimLibrary.useUploaded(name) then
		Remotes.get("PlayAnim"):FireServer(name, options and options.Speed or 1, false, options and options.Looped)
	end
end

function AnimationController.stopOwn(requested: string, fadeTime: number?)
	local character = LocalPlayer.Character
	if not character then
		return
	end
	local name = AnimLibrary.resolve(requested)
	AnimationController.stop(character, name, fadeTime)
	if not AnimLibrary.useUploaded(name) then
		Remotes.get("PlayAnim"):FireServer(name, 1, true)
	end
end

---------------------------------------------------------------------------------------------------
-- Attribute-driven loops

-- holdEnd: play the clip as authored and keep a one-shot on its last key (drawing a bow, raising a shield).
local function setLoop(state: ModelState, slot: "Hold" | "State" | "Stance" | "Locomotion", name: string?, holdEnd: boolean?)
	local current = state[slot]
	if current == name then
		return
	end
	if current then
		AnimationController.stop(state.Model, current, 0.2)
	end
	state[slot] = name
	if name then
		AnimationController.play(state.Model, name, { Looped = if holdEnd then nil else true, HoldEnd = holdEnd, FadeTime = 0.2 })
	end
end

local function refreshAttributes(model: Model)
	local state = getState(model)
	local hold = model:GetAttribute("HoldAnim")
	local animState = model:GetAttribute("AnimState")
	setLoop(state, "Hold", if typeof(hold) == "string" then hold else nil)
	setLoop(state, "State", if typeof(animState) == "string" then animState else nil)
	-- Aiming or sprinting with the weapon in hand (others see your stance).
	local weapon = Weapons.get(model:GetAttribute("WeaponId"))
	local stance: string? = nil
	local holdEnd = false
	if weapon and weapon.Anims and not animState then
		if model:GetAttribute("Blocking") and weapon.Anims.Block then
			stance = weapon.Anims.Block
			holdEnd = true
		elseif model:GetAttribute("Drawing") and weapon.Anims.Draw then
			stance = weapon.Anims.Draw
			holdEnd = true
		elseif model:GetAttribute("Sprinting") and weapon.Anims.Sprint then
			stance = weapon.Anims.Sprint
		elseif model:GetAttribute("Aiming") and weapon.Anims.Ads and weapon.Anims.Ads ~= weapon.Anims.Hold then
			stance = weapon.Anims.Ads
		end
	end
	setLoop(state, "Stance", stance, holdEnd)
end

local function watch(model: Model)
	if states[model] then
		return
	end
	local state = getState(model)
	table.insert(
		state.Connections,
		model.AttributeChanged:Connect(function(attribute)
			if attribute == "HoldAnim" or attribute == "AnimState" or attribute == "WeaponId" or attribute == "Aiming" or attribute == "Sprinting" or attribute == "Blocking" or attribute == "Drawing" then
				refreshAttributes(model)
			end
		end)
	)
	refreshAttributes(model)
end

local function watchFolder(folderName: string)
	task.spawn(function()
		local folder = workspace:WaitForChild(folderName)
		folder.ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				watch(child)
			end
		end)
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				watch(child)
			end
		end
	end)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.wait()
		watch(character)
	end)
	if player.Character then
		watch(player.Character)
	end
end

---------------------------------------------------------------------------------------------------
-- Fallback playback, applied after the Animator each frame

local function updateWeight(record: Record, dt: number)
	local target = if record.Stopping then 0 else record.TargetWeight
	if record.FadeTime <= 0 then
		record.Weight = target
		return
	end
	local step = dt / record.FadeTime
	if record.Weight < target then
		record.Weight = math.min(target, record.Weight + step)
	else
		record.Weight = math.max(target, record.Weight - step)
	end
end

local function stepFallback(state: ModelState, dt: number)
	local records = state.Records
	if next(records) == nil and next(state.Touched) == nil then
		return
	end
	local active: { Record } = {}
	for name, record in records do
		record.Time += dt * record.Speed
		local length = record.Clip.Length
		if record.Looped and length > 0 then
			record.Time %= length
		elseif record.Time >= length and not record.Stopping then
			record.Time = length
			if not record.HoldEnd then
				record.Stopping = true
				record.FadeTime = 0.15
			end
		end
		updateWeight(record, dt)
		if record.Stopping and record.Weight <= 0 then
			records[name] = nil
		else
			table.insert(active, record)
		end
	end
	table.sort(active, function(a, b)
		if a.Clip.Priority ~= b.Clip.Priority then
			return a.Clip.Priority < b.Clip.Priority
		end
		return a.Order < b.Order
	end)
	local motors = motorsOf(state)
	local touched: { [Joint]: boolean } = {}
	for jointName, motor in motors do
		local pose: CFrame? = nil
		for _, record in active do
			local track = record.Clip.Joints[jointName]
			if track then
				local base = pose or (if state.IsNpc then CFrame.identity else motor.Transform)
				pose = base:Lerp(AnimLibrary.sample(track, record.Time), record.Weight)
			end
		end
		if pose then
			motor.Transform = pose
			touched[motor] = true
		end
	end
	-- Joints no animation drives any more go back to rest (the Animator resets player joints itself).
	if state.IsNpc then
		for motor in state.Touched do
			if not touched[motor] and motor.Parent then
				motor.Transform = CFrame.identity
			end
		end
	end
	state.Touched = touched
end

local function stepLocomotion(state: ModelState)
	if not (state.IsZombie or state.IsBot) then
		-- Players: crouching legs (the default Animate script walks them otherwise).
		local model = state.Model
		local root = model:FindFirstChild("HumanoidRootPart")
		if model:GetAttribute("Crouching") and root and root:IsA("BasePart") and not model:GetAttribute("Downed") then
			local v = root.AssemblyLinearVelocity
			setLoop(state, "Locomotion", if Vector3.new(v.X, 0, v.Z).Magnitude > 1 then "Crouch_Walk" else "Crouch_Idle")
		else
			setLoop(state, "Locomotion", nil)
		end
		return
	end
	local root = state.Model:FindFirstChild("HumanoidRootPart")
	local humanoid = state.Model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) or humanoid.Health <= 0 then
		setLoop(state, "Locomotion", nil)
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local walkAttr = state.Model:GetAttribute("WalkAnim")
	local walk = if state.IsBot then "Bot_Run" elseif typeof(walkAttr) == "string" then walkAttr else "Zombie_Walk"
	if speed > 1.2 then
		setLoop(state, "Locomotion", walk)
		-- WalkAnimSpeed: the ground speed (studs/s) at which the infected's own walk clip plays at 1x.
		local clipSpeed = state.Model:GetAttribute("WalkAnimSpeed")
		local baseSpeed = if state.IsBot
			then 16
			elseif typeof(clipSpeed) == "number" and clipSpeed > 0 then clipSpeed
			else 7 * state.Model:GetScale()
		AnimationController.adjustSpeed(state.Model, walk, math.clamp(speed / baseSpeed, 0.6, 2.2))
	else
		local idleAttr = state.Model:GetAttribute("IdleAnim")
		setLoop(state, "Locomotion", if state.IsBot then "Bot_Idle" elseif typeof(idleAttr) == "string" then idleAttr else "Zombie_Idle")
	end
end

-- Body aim for player characters, every frame (see the header). Your own pitch is your camera's; other
-- players' comes from their AimPitch attribute. Both angles ease in and out.
local MAX_HIP_YAW = math.rad(60)
local MELEE_PITCH, RANGED_PITCH = 0.25, 0.55
local QUIET_STATES = {
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
}

-- How far the hips turn (radians, + = left, as CFrame.Angles about Y) for a body moving at `velocity`
-- (in the root's space): towards the move up to MAX_HIP_YAW for forward and sideways moves, easing back
-- to straight for backward moves (the walk can't play backwards, so turned hips would only skate).
function AnimationController.hipYawFor(velocity: Vector3): number
	local right, ahead = velocity.X, -velocity.Z
	if right * right + ahead * ahead < 4 then
		return 0
	end
	local theta = math.atan2(right, ahead) -- 0 ahead, + to the right
	local off = math.abs(theta)
	local turn = if off <= math.pi / 2 then math.min(off, MAX_HIP_YAW) else MAX_HIP_YAW * (math.pi - off) / (math.pi / 2)
	return -math.sign(theta) * turn
end

local function stepBody(state: ModelState, dt: number)
	local model = state.Model
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local body = state.Body
	if not body then
		local lower = model:FindFirstChild("LowerTorso")
		local upper = model:FindFirstChild("UpperTorso")
		local rootJoint = lower and lower:FindFirstChild("Root")
		local waist = upper and upper:FindFirstChild("Waist")
		body = {
			Root = if rootJoint and (rootJoint:IsA("Motor6D") or rootJoint:IsA("AnimationConstraint")) then rootJoint else nil,
			Waist = if waist and (waist:IsA("Motor6D") or waist:IsA("AnimationConstraint")) then waist else nil,
		}
		body.RootBase = if body.Root then frameOf(body.Root) else nil
		body.WaistBase = if body.Waist then frameOf(body.Waist) else nil
		state.Body = body
	end
	local b = body :: { Root: Joint?, Waist: Joint?, RootBase: CFrame?, WaistBase: CFrame? }
	local quiet = humanoid.Health <= 0
		or QUIET_STATES[humanoid:GetState()] == true
		or model:GetAttribute("Downed") == true
		or model:GetAttribute("AnimState") ~= nil
	local own = model == LocalPlayer.Character
	local yaw, pitch = 0, 0
	if not quiet then
		-- In the air (a jump, a fall) the legs hang straight. Other players' floor isn't known here, so
		-- their vertical speed decides.
		local velocity = root.AssemblyLinearVelocity
		local airborne = math.abs(velocity.Y) > 4 or (own and humanoid.FloorMaterial == Enum.Material.Air)
		if not airborne then
			yaw = AnimationController.hipYawFor(root.CFrame:VectorToObjectSpace(velocity))
		end
		local aim = if own then ClientState.AimPitch else model:GetAttribute("AimPitch")
		local weapon = Weapons.get(model:GetAttribute("WeaponId"))
		pitch = (if typeof(aim) == "number" then aim else 0) * (if weapon and weapon.Kind == "Melee" then MELEE_PITCH else RANGED_PITCH)
	end
	local blend = math.min(1, dt * 10)
	state.HipYaw += (yaw - state.HipYaw) * blend
	state.Pitch += (pitch - state.Pitch) * math.min(1, dt * (if own then 30 else 12))
	if b.Root and b.RootBase then
		setFrame(b.Root, (b.RootBase :: CFrame) * CFrame.Angles(0, state.HipYaw, 0))
	end
	if b.Waist and b.WaistBase then
		setFrame(b.Waist, (b.WaistBase :: CFrame) * CFrame.Angles(0, -state.HipYaw, 0) * CFrame.Angles(state.Pitch, 0, 0))
	end
end

-- Uploaded one-shots played with HoldEnd stop just short of their end, so they stay on the last key
-- instead of ending and fading out (the fallback records do this in stepFallback).
local function stepHeldTracks(state: ModelState, dt: number)
	for track in state.HeldTracks do
		if not track.IsPlaying then
			state.HeldTracks[track] = nil
		elseif track.Speed > 0 and track.Length > 0 and track.TimePosition >= track.Length - (dt * track.Speed * 2 + 0.02) then
			track:AdjustSpeed(0)
			track.TimePosition = math.max(0, track.Length - 0.001)
		end
	end
end

local locomotionClock = 0

function AnimationController.init()
	-- Check once that the uploaded animations can be used here; any that fail use the fallback.
	task.spawn(function()
		local animations = AnimLibrary.allAnimations()
		if #animations == 0 then
			return
		end
		pcall(function()
			ContentProvider:PreloadAsync(animations, function(contentId, status)
				if status == Enum.AssetFetchStatus.Failure then
					for _, animation in animations do
						if animation.AnimationId == contentId then
							AnimLibrary.markFailed(animation.Name)
						end
					end
				end
			end)
		end)
	end)

	watchFolder("Infected")
	watchFolder("Bots")
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	Remotes.get("PlayAnim").OnClientEvent:Connect(function(model, name, speed, stopIt, looped)
		if typeof(model) ~= "Instance" or not model:IsA("Model") or typeof(name) ~= "string" then
			return
		end
		if stopIt then
			AnimationController.stop(model, name, 0.15)
		else
			AnimationController.play(model, name, { Speed = if typeof(speed) == "number" then speed else 1, Looped = looped })
		end
	end)

	RunService.PreSimulation:Connect(function(dt)
		locomotionClock += dt
		local doLocomotion = locomotionClock >= 0.1
		if doLocomotion then
			locomotionClock = 0
		end
		for model, state in states do
			if model.Parent == nil then
				cleanup(model)
			else
				if doLocomotion then
					stepLocomotion(state)
				end
				stepFallback(state, dt)
				if next(state.HeldTracks) ~= nil then
					stepHeldTracks(state, dt)
				end
				if not state.IsNpc and Players:GetPlayerFromCharacter(model) then
					stepBody(state, dt)
				end
			end
		end
	end)
end

return AnimationController
