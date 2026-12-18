-- The player camera, fully scripted, in two views.
--
-- First person (the default): mouse (and gamepad, touch) look, recoil that climbs the aim and partly
-- recovers, crouch and slide height, head bob, landing dips, flinches and shakes, concussion sway,
-- aim-down-sights and sprint field of view. ViewModel draws the arms and weapon from this camera every
-- frame (FPSCamera calls it).
--
-- Third person (B or the right stick switches; the choice is saved): an over-the-shoulder camera that
-- keeps out of walls, with shift lock (Ctrl turns it on and off). Shift lock on: the mouse stays locked
-- to the crosshair and the character faces where the camera looks. Shift lock off: the mouse is free,
-- attacks go at the cursor and the character turns to face them, and holding the right mouse button
-- turns the camera. I and O zoom. A scoped weapon goes back to first person while aimed.
--
-- The character turns with Roblox's own camera-relative rotation (what Roblox's shift lock uses) or an
-- AlignOrientation, never by writing the root part's CFrame every frame: that fought the physics and
-- shook the view.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Remotes = require(Shared.Remotes)
local Spring = require(Shared.Combat.Spring)
local ClientState = require(Shared.UI.ClientState)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local FPSCamera = {}

local MAX_PITCH = math.rad(82)
local MIN_ZOOM, MAX_ZOOM = 4, 16
local DEFAULT_ZOOM = 9
-- Third-person camera offset from the head with shift lock on (right, up), as Roblox's shift lock.
local SHOULDER = Vector3.new(1.75, 0.4, 0)
local GUN_CURSOR = "rbxasset://textures/GunCursor.png"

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
local viewBlend = Spring.new(0, 140, 1) -- 0 first person … 1 third person (eases the switch)
local bobPhase = 0
local eyeHeight = 1.5
local lastAimSent = 0
local onUpdate: ((number, CFrame, boolean) -> ())? = nil
local onHide: (() -> ())? = nil
local gamepadLook = Vector2.zero
local touchLook = Vector2.zero
local touchId: InputObject? = nil
local fovMultiplier = 1
local sensitivityScale = 1

-- Third person
local thirdPerson = false
local shiftLock = true
local zoom = DEFAULT_ZOOM
local cameraDistance = 0 -- the third-person distance after walls
local eyePosition = Vector3.zero -- the head the camera (and every third-person shot) starts from
-- Your own character's look: every part, decal and effect of it (avatar accessories included), kept
-- at `bodyModifier` (1 = hidden in first person). Enforced every few frames, not only when the view
-- changes, so nothing that resets them (Roblox's own camera scripts, parts that arrive late) can leave
-- your hat or hood in front of the camera.
local bodyItems: { Instance } = {}
local bodyIndex: { [Instance]: number } = {}
local bodyConnections: { RBXScriptConnection } = {}
local bodyModifier = 1
local nextBodyCheck = 0
-- Squadmates (players and bots pass through each other) whose body the camera is inside: faded out on
-- your screen until they move off. Model → the modifier applied.
local fadedNear: { [Model]: number } = {}
local FADE_CLASSES = { "BasePart", "Decal", "ParticleEmitter", "Beam", "Trail", "Fire", "Smoke", "Sparkles" }
local mouseIcon = ""
local faceAlign: AlignOrientation? = nil
local faceUntil = 0
local faceDirection: Vector3? = nil
local nextBlockerRefresh = 0
local cameraParams = RaycastParams.new()
cameraParams.FilterType = Enum.RaycastFilterType.Exclude
cameraParams.IgnoreWater = true
cameraParams.RespectCanCollide = true
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.IgnoreWater = true

local function setting(name: string, default: number): number
	local value = LocalPlayer:GetAttribute("Settings_" .. name)
	return if typeof(value) == "number" then value else default
end

-- Called each frame while you are dead or spectating (the view model hides itself).
function FPSCamera.setHider(callback: () -> ())
	onHide = callback
end

-- Called each frame with the camera; the last argument is true in third person (no arms or weapon).
function FPSCamera.setUpdater(callback: (number, CFrame, boolean) -> ())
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

-- Whether the third-person view is chosen (a scoped weapon still aims in first person).
function FPSCamera.isThirdPerson(): boolean
	return thirdPerson
end

local function save()
	LocalPlayer:SetAttribute("Settings_View", if thirdPerson then 1 else 0)
	LocalPlayer:SetAttribute("Settings_ShiftLock", if shiftLock then 1 else 0)
	Remotes.get("Settings"):FireServer({ View = if thirdPerson then 1 else 0, ShiftLock = if shiftLock then 1 else 0 })
end

function FPSCamera.setThirdPerson(on: boolean)
	if on == thirdPerson then
		return
	end
	thirdPerson = on
	if on then
		cameraDistance = 0.5
	end
	save()
	EffectsController.notify(if on then "Third person  (B: first person, Ctrl: shift lock, I/O: zoom)" else "First person  (B: third person)", Color3.fromRGB(235, 225, 200))
end

function FPSCamera.toggleView()
	FPSCamera.setThirdPerson(not thirdPerson)
end

function FPSCamera.toggleShiftLock()
	if not thirdPerson then
		return
	end
	shiftLock = not shiftLock
	save()
	EffectsController.notify(if shiftLock then "Shift lock on" else "Shift lock off: aim with the cursor, hold right mouse to turn", Color3.fromRGB(235, 225, 200))
end

-- The character turns towards `direction` for a moment (third person with a free mouse).
local function faceToward(direction: Vector3)
	faceDirection = direction
	faceUntil = os.clock() + 0.8
end

-- Everything a third-person ray should not stop on: you, the camera's own parts, effects, and (for the
-- camera, so it doesn't jump about) people and the infected.
local function blockers(forCamera: boolean): { Instance }
	local list: { Instance } = { workspace.CurrentCamera }
	if LocalPlayer.Character then
		table.insert(list, LocalPlayer.Character)
	end
	local effects = workspace:FindFirstChild("ClientEffects")
	if effects then
		table.insert(list, effects)
	end
	if forCamera then
		for _, name in { "Infected", "Bots", "Projectiles", "Deployables" } do
			local folder = workspace:FindFirstChild(name)
			if folder then
				table.insert(list, folder)
			end
		end
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(list, player.Character)
			end
		end
	end
	return list
end

-- The ray shots, melee, throws and abilities use: from the eye along the view in first person; in third
-- person from your head towards whatever is under the crosshair (or under the cursor with shift lock
-- off), so the server sees the shot leave your head.
function FPSCamera.aim(): (Vector3, Vector3)
	local camera = workspace.CurrentCamera
	if not ClientState.ThirdPerson then
		return camera.CFrame.Position, camera.CFrame.LookVector
	end
	local ray: Ray
	if ClientState.FreeMouse then
		local mouse = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	else
		local size = camera.ViewportSize
		ray = camera:ViewportPointToRay(size.X / 2, size.Y / 2)
	end
	local origin = eyePosition
	-- Skip the stretch between the camera and you: nothing behind your back is a target.
	local skip = math.max(0, (origin - ray.Origin):Dot(ray.Direction))
	local start = ray.Origin + ray.Direction * skip
	aimParams.FilterDescendantsInstances = blockers(false)
	local hit = workspace:Raycast(start, ray.Direction * 1000, aimParams)
	local point = if hit then hit.Position else start + ray.Direction * 1000
	local direction = point - origin
	if direction.Magnitude < 1 or direction.Unit:Dot(ray.Direction) < 0 then
		direction = ray.Direction
	end
	if ClientState.FreeMouse then
		faceToward(direction)
	end
	return origin, direction.Unit
end

-- Whether `inst` has a LocalTransparencyModifier that hides what it draws.
local function fades(inst: Instance): boolean
	for _, class in FADE_CLASSES do
		if inst:IsA(class) then
			return true
		end
	end
	return false
end

local function setModifier(inst: Instance, modifier: number)
	local item = inst :: any
	if item.LocalTransparencyModifier ~= modifier then
		item.LocalTransparencyModifier = modifier
	end
end

-- Starts tracking everything visible in your character, now and whatever is added to it later.
local function trackBody(character: Model)
	for _, connection in bodyConnections do
		connection:Disconnect()
	end
	bodyConnections, bodyItems, bodyIndex = {}, {}, {}
	local function add(inst: Instance)
		if not bodyIndex[inst] and fades(inst) then
			table.insert(bodyItems, inst)
			bodyIndex[inst] = #bodyItems
			setModifier(inst, bodyModifier)
		end
	end
	for _, inst in character:GetDescendants() do
		add(inst)
	end
	table.insert(bodyConnections, character.DescendantAdded:Connect(add))
	table.insert(bodyConnections, character.DescendantRemoving:Connect(function(inst)
		local i = bodyIndex[inst]
		if not i then
			return
		end
		local last = bodyItems[#bodyItems]
		bodyItems[i] = last
		bodyIndex[last] = i
		bodyItems[#bodyItems] = nil
		bodyIndex[inst] = nil
	end))
end

-- Shows or hides your own character: hidden in first person; in third person faded only when the camera
-- is pushed up against you (`alpha` 1 = fully shown).
local function setBodyAlpha(alpha: number)
	local modifier = 1 - math.floor(alpha * 10 + 0.5) / 10
	local now = os.clock()
	if modifier == bodyModifier and now < nextBodyCheck then
		return
	end
	bodyModifier = modifier
	nextBodyCheck = now + 0.1
	for _, inst in bodyItems do
		setModifier(inst, modifier)
	end
end

-- Fades out any squadmate whose body the camera is inside (players and bots pass through each other and
-- through you), and brings them back once they move off. Only on your screen.
local function fadeSquadAtCamera(position: Vector3?)
	local near: { [Model]: number } = {}
	if position then
		local candidates: { Model } = {}
		for _, player in Players:GetPlayers() do
			if player ~= LocalPlayer and player.Character then
				table.insert(candidates, player.Character)
			end
		end
		local bots = workspace:FindFirstChild("Bots")
		if bots then
			for _, model in bots:GetChildren() do
				if model:IsA("Model") then
					table.insert(candidates, model)
				end
			end
		end
		for _, model in candidates do
			local root = model:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local offset = position - root.Position
				local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
				if flat < 2.6 and offset.Y > -3.5 and offset.Y < 3.5 then
					-- fully gone within a stud of its middle, back by 2.6 studs
					near[model] = 1 - math.floor(math.clamp((flat - 1) / 1.6, 0, 1) * 10 + 0.5) / 10
				end
			end
		end
	end
	for model, modifier in near do
		if fadedNear[model] ~= modifier then
			fadedNear[model] = modifier
			for _, inst in model:GetDescendants() do
				if fades(inst) then
					setModifier(inst, modifier)
				end
			end
		end
	end
	for model in fadedNear do
		if near[model] == nil then
			fadedNear[model] = nil
			if model.Parent then
				for _, inst in model:GetDescendants() do
					if fades(inst) then
						setModifier(inst, 0)
					end
				end
			end
		end
	end
end

local function setupCharacter(character: Model)
	-- Track (and hide) the character at once, before anything below can yield.
	bodyModifier = 1
	nextBodyCheck = 0
	trackBody(character)
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local head = character:WaitForChild("Head", 5) :: BasePart?
	if root and head then
		eyeHeight = math.clamp(head.Position.Y - root.Position.Y + 0.15, 1.1, 2.4)
		local _, y, _ = root.CFrame:ToOrientation()
		yaw = y
		pitch = 0
	end
	climb, climbYaw = 0, 0
	faceAlign = nil
end

-- Turns the character: camera-relative (it faces where the camera looks), movement-relative (it faces
-- where it walks), or held towards `face` by an AlignOrientation.
local function turnCharacter(humanoid: Humanoid, root: BasePart, cameraRelative: boolean, face: Vector3?)
	local wanted = if cameraRelative then Enum.RotationType.CameraRelative else Enum.RotationType.MovementRelative
	if UserGameSettings.RotationType ~= wanted then
		UserGameSettings.RotationType = wanted
	end
	local flat = face and Vector3.new(face.X, 0, face.Z)
	if flat and flat.Magnitude > 1e-3 then
		local align = faceAlign
		if not align or align.Parent ~= root then
			local attachment = Instance.new("Attachment")
			attachment.Name = "SiegeFace"
			attachment.Parent = root
			local made = Instance.new("AlignOrientation")
			made.Name = "SiegeFace"
			made.Mode = Enum.OrientationAlignmentMode.OneAttachment
			made.Attachment0 = attachment
			made.Responsiveness = 45
			made.MaxTorque = math.huge
			made.Parent = root
			align = made
			faceAlign = made
		end
		local a = align :: AlignOrientation
		a.CFrame = CFrame.lookAlong(Vector3.zero, flat.Unit)
		a.Enabled = true
		humanoid.AutoRotate = false
		return
	end
	if faceAlign then
		faceAlign.Enabled = false
	end
	humanoid.AutoRotate = true
end

local function lookInput(dt: number, mouseTurns: boolean): (number, number)
	local dx, dy = 0, 0
	if mouseTurns then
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

local function setMouseIcon(icon: string)
	if icon ~= mouseIcon then
		mouseIcon = icon
		UserInputService.MouseIcon = icon
	end
end

-- Where the third-person camera can sit: the shoulder offset and then the distance back are both cut
-- short by walls.
local function placeThirdPerson(dt: number, eye: Vector3, rotation: CFrame, shoulder: Vector3, want: number): CFrame
	if os.clock() >= nextBlockerRefresh then
		nextBlockerRefresh = os.clock() + 0.5
		cameraParams.FilterDescendantsInstances = blockers(true)
	end
	local side = rotation:VectorToWorldSpace(shoulder)
	if side.Magnitude > 1e-3 then
		local sideHit = workspace:Raycast(eye, side.Unit * (side.Magnitude + 0.4), cameraParams)
		if sideHit then
			side = side.Unit * math.max(0, sideHit.Distance - 0.4)
		end
	end
	local base = eye + side
	local back = -rotation.LookVector
	local hit = workspace:Raycast(base, back * (want + 0.4), cameraParams)
	local allowed = if hit then math.max(0, hit.Distance - 0.4) else want
	if allowed < cameraDistance then
		cameraDistance = allowed -- walls pull the camera in at once…
	else
		cameraDistance += (allowed - cameraDistance) * math.min(1, dt * 7) -- …and let it out gently
	end
	return CFrame.new(base + back * cameraDistance) * rotation
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local alive = humanoid ~= nil and humanoid.Health > 0 and root ~= nil and not (character :: Model):GetAttribute("Dead")
	if ClientState.Spectating or not alive then
		-- Spectate drives the camera; your own arms, weapon and flashlight go away.
		ClientState.ThirdPerson = false
		ClientState.FreeMouse = false
		setMouseIcon("")
		fadeSquadAtCamera(nil)
		if onHide then
			onHide()
		end
		return
	end
	local c = character :: Model
	local r = root :: BasePart
	local h = humanoid :: Humanoid
	camera.CameraType = Enum.CameraType.Scriptable
	-- Which view: a scoped weapon always aims in first person (its scope picture is a first-person one).
	local scopedAim = ClientState.Scope and ClientState.ADS
	viewBlend.Target = if thirdPerson and not scopedAim then 1 else 0
	local blend = math.clamp(viewBlend:step(dt), 0, 1)
	local third = blend > 0.02
	local free = third and thirdPerson and not shiftLock and UserInputService.MouseEnabled
	ClientState.ThirdPerson = third
	ClientState.FreeMouse = free and not ClientState.MenuOpen
	local turningCamera = free and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if ClientState.MenuOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		setMouseIcon("")
	elseif free then
		UserInputService.MouseBehavior = if turningCamera then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		setMouseIcon(GUN_CURSOR)
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
		setMouseIcon("")
	end
	if not ClientState.MenuOpen then
		local mouseTurns = UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default
		local dx, dy = lookInput(dt, mouseTurns)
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
	-- Concussion and a fractured skull make the view sway.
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
	-- Head bob from walking (first person only).
	local velocity = r.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local grounded = h.FloorMaterial ~= Enum.Material.Air
	if speed > 1 then
		bobPhase += dt * speed * 0.62
	end
	local bobScale = math.clamp(speed / 16, 0, 1.4) * (1 - ClientState.AdsAlpha * 0.8) * (if grounded then 1 else 0) * (1 - blend)
	local bobY = math.abs(math.sin(bobPhase)) * 0.09 * bobScale
	local bobX = math.cos(bobPhase) * 0.05 * bobScale
	-- Slide tilt
	roll.Target = if ClientState.Sliding and not third then math.rad(-6) else 0
	roll:step(dt)
	local k = kick:step(dt)
	local shake = shakeSpring:step(dt)
	local rotation = CFrame.fromOrientation(pitch + k.X + shake.X + swayPitch, yaw + k.Y + shake.Y + swayYaw, k.Z + shake.Z + roll.Value)
	local eye = r.Position + Vector3.new(0, eyeHeight + height.Value + dip.Value, 0)
	eyePosition = eye
	local cf: CFrame
	if third then
		local shoulder = if free then Vector3.new(0, 0.6, 0) else SHOULDER
		local want = zoom * (1 - 0.4 * ClientState.AdsAlpha)
		cf = placeThirdPerson(dt, eye, rotation, shoulder * blend, math.max(0.5, want * blend))
		setBodyAlpha(math.clamp((cameraDistance - 1) / 1.5, 0, 1))
	else
		cameraDistance = 0
		cf = CFrame.new(eye - Vector3.new(0, bobY, 0)) * rotation * CFrame.new(bobX, 0, 0)
		setBodyAlpha(0)
	end
	camera.CFrame = cf
	fadeSquadAtCamera(cf.Position)
	-- The character faces where you look; with a free mouse it faces where it walks, and turns to face
	-- an attack (or the camera, while you hold the right mouse button).
	local face: Vector3? = nil
	if free then
		if turningCamera or ClientState.ADS then
			face = cf.LookVector
		elseif os.clock() < faceUntil then
			face = faceDirection
		end
	end
	turnCharacter(h, r, not free, face)
	-- Field of view
	local base = setting("Fov", 72)
	local want = base * fovMultiplier
	if ClientState.Sprinting then
		want += 4
	end
	fov.Target = want
	camera.FieldOfView = math.clamp(fov:step(dt), 8, 110)
	-- Others see where you aim (upper body pitch); so do you in third person.
	ClientState.AimPitch = pitch
	if os.clock() - lastAimSent > 0.1 then
		lastAimSent = os.clock()
		Remotes.get("Aim"):FireServer(pitch)
	end
	if onUpdate then
		onUpdate(dt, cf, third)
	end
end

local function zoomBy(amount: number)
	if thirdPerson then
		zoom = math.clamp(zoom + amount, MIN_ZOOM, MAX_ZOOM)
	end
end

function FPSCamera.init()
	LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	LocalPlayer.CharacterAdded:Connect(setupCharacter)
	if LocalPlayer.Character then
		task.spawn(setupCharacter, LocalPlayer.Character)
	end
	-- The saved view (the profile loads a moment after you join).
	local function loadSaved()
		local view = LocalPlayer:GetAttribute("Settings_View")
		local lock = LocalPlayer:GetAttribute("Settings_ShiftLock")
		if typeof(view) == "number" then
			thirdPerson = view >= 0.5
		end
		if typeof(lock) == "number" then
			shiftLock = lock >= 0.5
		end
	end
	loadSaved()
	LocalPlayer:GetAttributeChangedSignal("ProfileLoaded"):Connect(loadSaved)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.B or key == Enum.KeyCode.ButtonR3 then
			FPSCamera.toggleView()
		elseif key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.RightControl then
			FPSCamera.toggleShiftLock()
		elseif key == Enum.KeyCode.I then
			zoomBy(-2)
		elseif key == Enum.KeyCode.O then
			zoomBy(2)
		end
	end)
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
