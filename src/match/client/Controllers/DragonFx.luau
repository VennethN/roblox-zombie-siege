-- Cindermaw on this client (started by InfectedFx): poses every dragon in workspace.Infected each frame
-- from the attributes DragonBoss sets, with DragonRig's procedural animation (wing beats, neck and tail
-- sway, the jaw, the head following its breath), and smooths its flight: the server moves the anchored
-- root every frame, replication delivers those moves in bursts, so the body is drawn a tenth of a second
-- behind on a path interpolated between the CFrames that arrived (through the root joint's Transform:
-- the root itself is left to replication). Also the breath (fire, smoke and embers from the mouth while
-- BreathStart..BreathEnd runs, and its light), the ember glow in the chest and throat, and the wing beats.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DragonRig = require(script.Parent:WaitForChild("DragonRig"))

local Sounds: any = nil
do
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local module = shared and shared:FindFirstChild("Sounds")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			Sounds = result
		end
	end
end

local DragonFx = {}

local DELAY = 0.1 -- draw this far behind the newest root CFrame
local SAMPLES = 16
local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = Color3.fromRGB(255, 140, 50)

type Sample = { T: number, CF: CFrame }
type State = {
	Model: Model,
	Root: BasePart,
	Motors: { [string]: Motor6D },
	Samples: { Sample },
	Last: CFrame?,
	Seed: number,
	Mouth: Attachment?,
	Breath: { ParticleEmitter },
	BreathLight: PointLight?,
	Glows: { PointLight },
	FlapSign: number,
	NextFlapSound: number,
	Connections: { RBXScriptConnection },
}

local tracked: { [Model]: State } = {}
local started = false

local function now(): number
	return workspace:GetServerTimeNow()
end

local function cameraPosition(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function playCue(cue: string?, at: BasePart, volume: number, pitch: number)
	if not cue or not Sounds or not Sounds.has or not Sounds.has(cue) then
		return
	end
	local sound = Instance.new("Sound")
	if not Sounds.apply(sound, cue, volume) then
		sound:Destroy()
		return
	end
	sound.PlaybackSpeed *= pitch
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 20
	sound.RollOffMaxDistance = 320
	sound.Parent = at
	sound:Play()
	task.delay(4, function()
		sound:Destroy()
	end)
end

-- The motors by segment (they can replicate after the model).
local function findMotors(state: State)
	for _, inst in state.Model:GetDescendants() do
		if inst:IsA("Motor6D") and inst.Part1 and DragonRig.ByName[inst.Part1.Name] then
			state.Motors[inst.Part1.Name] = inst
		end
	end
end

-- Where the snout tip is on the head part, measured from the joints in the rest pose.
local function mouthOffset(state: State): CFrame?
	local chain = { "Torso", "Neck1", "Neck2", "Neck3", "Head" }
	local cf = CFrame.new(DragonRig.RootCenter)
	for _, name in chain do
		local motor = state.Motors[name]
		if not motor then
			return nil
		end
		cf *= motor.C0 * motor.C1:Inverse()
	end
	return CFrame.new(cf:PointToObjectSpace(DragonRig.Mouth))
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Front
	e.LockedToPart = false
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local function setUpEffects(state: State)
	local head = state.Model:FindFirstChild("Head", true)
	local offset = mouthOffset(state)
	if head and head:IsA("BasePart") and offset and not state.Mouth then
		local mouth = Instance.new("Attachment")
		mouth.Name = "DragonMouth"
		mouth.CFrame = offset
		mouth.Parent = head
		state.Mouth = mouth
		state.Breath = {
			emitter(mouth, {
				Texture = FIRE_TEXTURE,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 200)),
					ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 176, 70)),
					ColorSequenceKeypoint.new(0.6, Color3.fromRGB(226, 84, 30)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 40, 30)),
				}),
				LightEmission = 1,
				LightInfluence = 0,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(0.5, 4.5), NumberSequenceKeypoint.new(1, 7) }),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.35), NumberSequenceKeypoint.new(1, 1) }),
				Lifetime = NumberRange.new(0.45, 0.7),
				Speed = NumberRange.new(62, 84),
				SpreadAngle = Vector2.new(7, 7),
				Rate = 160,
				Drag = 1.6,
				Acceleration = Vector3.new(0, 8, 0),
				RotSpeed = NumberRange.new(-120, 120),
				Rotation = NumberRange.new(0, 360),
				ZOffset = 1,
			}),
			emitter(mouth, {
				Texture = SMOKE_TEXTURE,
				Color = ColorSequence.new(Color3.fromRGB(60, 52, 48)),
				LightEmission = 0,
				LightInfluence = 0.6,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 11) }),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(1, 1) }),
				Lifetime = NumberRange.new(0.9, 1.4),
				Speed = NumberRange.new(36, 50),
				SpreadAngle = Vector2.new(12, 12),
				Rate = 40,
				Drag = 1.2,
				Acceleration = Vector3.new(0, 10, 0),
				RotSpeed = NumberRange.new(-40, 40),
				Rotation = NumberRange.new(0, 360),
			}),
			emitter(mouth, {
				Texture = SPARK_TEXTURE,
				Color = ColorSequence.new(Color3.fromRGB(255, 190, 110)),
				LightEmission = 1,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
				Lifetime = NumberRange.new(0.6, 1.1),
				Speed = NumberRange.new(50, 80),
				SpreadAngle = Vector2.new(14, 14),
				Rate = 60,
				Acceleration = Vector3.new(0, -30, 0),
			}),
		}
		local light = Instance.new("PointLight")
		light.Color = FIRE
		light.Range = 36
		light.Brightness = 0
		light.Shadows = false
		light.Parent = mouth
		state.BreathLight = light
	end
	-- Ember light in the chest and the throat.
	for _, name in { "Glow_Torso", "Glow_Jaw" } do
		local part = state.Model:FindFirstChild(name, true)
		if part and part:IsA("BasePart") and not part:FindFirstChild("DragonGlow") then
			local light = Instance.new("PointLight")
			light.Name = "DragonGlow"
			light.Color = part.Color
			light.Range = if name == "Glow_Torso" then 14 else 10
			light.Brightness = 0.8
			light.Shadows = false
			light.Parent = part
			table.insert(state.Glows, light)
		end
	end
end

local function cleanup(model: Model)
	local state = tracked[model]
	if not state then
		return
	end
	tracked[model] = nil
	for _, connection in state.Connections do
		connection:Disconnect()
	end
	if state.Mouth then
		state.Mouth:Destroy()
	end
end

local function isDragon(model: Instance): boolean
	return model:IsA("Model") and (model:GetAttribute("Dragon") == true or model:GetAttribute("Kind") == "Dragon")
end

local function track(model: Instance)
	if tracked[model :: Model] or not isDragon(model) then
		return
	end
	local m = model :: Model
	local root = m:WaitForChild("HumanoidRootPart", 10)
	if not (root and root:IsA("BasePart")) or not m.Parent then
		return
	end
	local state: State = {
		Model = m,
		Root = root,
		Motors = {},
		Samples = {},
		Last = nil,
		Seed = 0,
		Mouth = nil,
		Breath = {},
		BreathLight = nil,
		Glows = {},
		FlapSign = 0,
		NextFlapSound = 0,
		Connections = {},
	}
	tracked[m] = state
	findMotors(state)
	table.insert(
		state.Connections,
		m.DescendantAdded:Connect(function(inst)
			if inst:IsA("Motor6D") then
				task.defer(function()
					findMotors(state)
					setUpEffects(state)
				end)
			end
		end)
	)
	table.insert(
		state.Connections,
		m.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				cleanup(m)
			end
		end)
	)
	setUpEffects(state)
end

-- The root's CFrame `DELAY` seconds ago, interpolated between the ones that arrived.
local function smoothed(state: State, clock: number): CFrame
	local samples = state.Samples
	local current = state.Root.CFrame
	if state.Last ~= current then
		state.Last = current
		table.insert(samples, { T = clock, CF = current })
		if #samples > SAMPLES then
			table.remove(samples, 1)
		end
	end
	local n = #samples
	if n == 0 then
		return current
	end
	local at = clock - DELAY
	if at <= samples[1].T then
		return samples[1].CF
	end
	for i = n - 1, 1, -1 do
		local a, b = samples[i], samples[i + 1]
		if at >= a.T then
			local span = b.T - a.T
			if at >= b.T or span <= 1e-4 then
				-- Past the newest sample: hold it (the server sends a new one every frame it moves).
				return b.CF
			end
			-- A gap of more than a third of a second is a jump (a teleport): don't sweep across it.
			if span > 0.35 then
				return b.CF
			end
			return a.CF:Lerp(b.CF, (at - a.T) / span)
		end
	end
	return samples[n].CF
end

local function update(state: State, dt: number, clock: number, serverNow: number)
	local model = state.Model
	local motors = state.Motors
	local torso = motors.Torso
	if not torso or not torso.Parent then
		findMotors(state)
		return
	end
	local smooth = smoothed(state, clock)
	local pose = model:GetAttribute("Pose")
	local poseAt = model:GetAttribute("PoseAt")
	local prev = model:GetAttribute("PrevPose")
	-- Where the head looks: along the breath while it sweeps, else the server's LookAt.
	local lookWorld: Vector3? = nil
	local breathStart, breathEnd = model:GetAttribute("BreathStart"), model:GetAttribute("BreathEnd")
	local from, to = model:GetAttribute("BreathFrom"), model:GetAttribute("BreathTo")
	local breathing = false
	if typeof(breathStart) == "number" and typeof(breathEnd) == "number" and typeof(from) == "Vector3" and typeof(to) == "Vector3" then
		local windingUp = serverNow >= breathStart - 1.2 and serverNow < breathStart and model:GetAttribute("Telegraph") == "Cone"
		if windingUp or (serverNow >= breathStart and serverNow <= breathEnd + 0.15) then
			local u = math.clamp((serverNow - breathStart) / math.max(0.05, breathEnd - breathStart), 0, 1)
			local yawFrom = math.atan2(-from.X, -from.Z)
			local yawTo = math.atan2(-to.X, -to.Z)
			local turn = (yawTo - yawFrom + math.pi) % (2 * math.pi) - math.pi
			local yaw = yawFrom + turn * u
			local dir = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
			local lookAt = model:GetAttribute("LookAt")
			local groundY = if typeof(lookAt) == "Vector3" then lookAt.Y else smooth.Position.Y - DragonRig.StandHeight
			lookWorld = Vector3.new(smooth.Position.X, groundY, smooth.Position.Z) + dir * 26
			breathing = serverNow >= breathStart and serverNow <= breathEnd
		end
	end
	if not lookWorld then
		local lookAt = model:GetAttribute("LookAt")
		if typeof(lookAt) == "Vector3" then
			lookWorld = lookAt
		end
	end
	local look = if lookWorld then smooth:VectorToObjectSpace((lookWorld :: Vector3) - smooth.Position) else nil
	local speed = 0
	local samples = state.Samples
	if #samples >= 2 then
		local a, b = samples[#samples - 1], samples[#samples]
		local span = math.max(1e-3, b.T - a.T)
		local v = (b.CF.Position - a.CF.Position) / span
		speed = Vector3.new(v.X, 0, v.Z).Magnitude
	end
	local okPose, transforms = pcall(DragonRig.transforms, {
		Pose = if typeof(pose) == "string" then pose else "Fly",
		Previous = if typeof(prev) == "string" then prev else nil,
		Since = if typeof(poseAt) == "number" then serverNow - poseAt else 10,
		Time = serverNow,
		Look = look,
		Stride = speed,
		Seed = state.Seed,
	})
	if not okPose then
		return
	end
	-- The root joint carries the smoothing: the body is drawn on the interpolated path.
	local correction = (state.Root.CFrame * torso.C0):Inverse() * smooth * torso.C0
	torso.Transform = correction * transforms.Torso
	for name, motor in motors do
		if name ~= "Torso" then
			local transform = transforms[name]
			if transform then
				motor.Transform = transform
			end
		end
	end
	-- The breath and its light.
	for _, e in state.Breath do
		if e.Enabled ~= breathing then
			e.Enabled = breathing
		end
	end
	if state.BreathLight then
		local target = if breathing then 4 + 1.5 * math.sin(clock * 23) else 0
		state.BreathLight.Brightness += (target - state.BreathLight.Brightness) * math.min(1, dt * 12)
	end
	-- Embers glow brighter as it roars or breathes.
	local hot = breathing or pose == "Roar" or pose == "Flame" or pose == "Breath"
	for _, light in state.Glows do
		local target = (if hot then 2.6 else 0.8) * (0.85 + 0.15 * math.noise(clock * 3, state.Seed))
		light.Brightness += (target - light.Brightness) * math.min(1, dt * 6)
	end
	-- Wing beats: a gust on each downstroke, near enough to hear.
	local def = DragonRig.Poses[pose or "Fly"]
	local flap = def and def.Anim and def.Anim.Flap
	if flap and flap[2] > 10 then
		local s = math.sin((serverNow + state.Seed) * flap[1] * math.pi * 2)
		local sign = if s >= 0 then 1 else -1
		if sign > 0 and state.FlapSign < 0 and clock >= state.NextFlapSound then
			state.NextFlapSound = clock + 0.3
			if (smooth.Position - cameraPosition()).Magnitude < 260 then
				playCue("Dragon_Wing", state.Root, 0.9, 0.9 + 0.15 * math.random())
			end
		end
		state.FlapSign = sign
	end
end

function DragonFx.init()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local folder = workspace:WaitForChild("Infected")
		folder.ChildAdded:Connect(function(child)
			task.defer(track, child)
		end)
		for _, child in folder:GetChildren() do
			task.spawn(track, child)
		end
	end)
	RunService:BindToRenderStep("DragonFx", Enum.RenderPriority.Camera.Value - 2, function(dt)
		local clock = os.clock()
		local serverNow = now()
		for model, state in tracked do
			if not model.Parent then
				cleanup(model)
			else
				local ok, err = pcall(update, state, dt, clock, serverNow)
				if not ok then
					warn("[DragonFx] " .. tostring(err))
				end
			end
		end
	end)
end

-- Tests and tools: the dragons this client poses.
function DragonFx.tracked(): { [Model]: any }
	return tracked
end

return DragonFx
