--!strict
-- Small touches that make Maple Street feel alive (client only, nothing here affects play or the server):
--   * neon tubes on the diners' signs flicker now and then (parts tagged "FlipNeon" by World/*),
--   * the Neon Sign decor shows its diner's name (labels tagged "FlipNeonName" copy the nameplate's text),
--   * jukebox lights slowly cycle through colours ("FlipJukebox"),
--   * fish swim back and forth in the fish tanks ("FlipFish", with attributes SwimA, SwimB and Phase),
--   * a few birds circle high over the street, and leaves drift down onto the sidewalks near you.
-- Everything is cheap: updates run a few times a second (30 for things that move), only near the camera,
-- and the parts made here are local, anchored and invisible to clicks (CanQuery off). No sounds.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ambience = {}

local TAG_NEON = "FlipNeon"
local TAG_NAME = "FlipNeonName"
local TAG_JUKEBOX = "FlipJukebox"
local TAG_FISH = "FlipFish"

local NEAR = 160 -- studs from the camera within which things animate
local MOVE_STEP = 1 / 30
local SLOW_STEP = 1 / 10

local rng = Random.new()

type Flicker = { Part: BasePart, Material: Enum.Material, Ends: number, Next: number, Dim: boolean }

local neons: { [BasePart]: Enum.Material } = {}
local names: { [TextLabel]: boolean } = {}
local jukebox: { [BasePart]: number } = {}
local fish: { [BasePart]: boolean } = {}
local flicker: Flicker? = nil

local folder: Folder? = nil
type Bird = { Model: Model, Body: BasePart, Left: BasePart, Right: BasePart, Centre: Vector3, Radius: number, Speed: number, Phase: number }
type Leaf = { Part: BasePart, From: Vector3, Born: number, Life: number, Spin: number, Sway: number }
local birds: { Bird } = {}
local leaves: { Leaf } = {}

local function cameraPosition(): Vector3
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function near(part: BasePart, from: Vector3): boolean
	return (part.Position - from).Magnitude < NEAR
end

-------------------------------------------------------------------------------------------------
-- Tagged things come and go (decor is hidden and shown by the server, diners stream in)

local function watch(tag: string, added: (Instance) -> (), removed: (Instance) -> ())
	for _, instance in CollectionService:GetTagged(tag) do
		added(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
end

local function onNeon(instance: Instance)
	if instance:IsA("BasePart") then
		neons[instance] = instance.Material
	end
end

local function offNeon(instance: Instance)
	if instance:IsA("BasePart") then
		neons[instance] = nil
		local current = flicker
		if current and current.Part == instance then
			flicker = nil
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Neon: now and then one tube near you stutters off and on for a moment

local function stepNeon(now: number, from: Vector3)
	local current = flicker
	if current then
		if not current.Part.Parent or now >= current.Ends then
			current.Part.Material = current.Material
			flicker = nil
		elseif now >= current.Next then
			current.Dim = not current.Dim
			current.Part.Material = if current.Dim then Enum.Material.SmoothPlastic else current.Material
			current.Next = now + rng:NextNumber(0.04, 0.14)
		end
		return
	end
	if rng:NextNumber() > 0.06 then
		return
	end
	local candidates: { BasePart } = {}
	for part in neons do
		if part.Parent and near(part, from) then
			table.insert(candidates, part)
		end
	end
	if #candidates == 0 then
		return
	end
	local part = candidates[rng:NextInteger(1, #candidates)]
	flicker = { Part = part, Material = neons[part] or part.Material, Ends = now + rng:NextNumber(0.3, 0.8), Next = now, Dim = false }
end

-------------------------------------------------------------------------------------------------
-- The neon sign shows its diner's name

local function nameplateText(label: TextLabel): string?
	local model = label:FindFirstAncestorWhichIsA("Model")
	while model and model:GetAttribute("Index") == nil do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	if not model then
		return nil
	end
	local plate = model:FindFirstChild("Nameplate", true)
	local gui = plate and plate:FindFirstChild("NameGui")
	local text = gui and gui:FindFirstChild("Text")
	if text and text:IsA("TextLabel") and text.Text ~= "" then
		return text.Text
	end
	return nil
end

local function stepNames()
	for label in names do
		if label.Parent then
			local text = nameplateText(label)
			if text and label.Text ~= text then
				label.Text = text
			end
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Jukebox lights and fish

local function stepJukebox(now: number, from: Vector3)
	for part, offset in jukebox do
		if part.Parent and near(part, from) then
			local hue = (now * 0.07 + offset) % 1
			part.Color = Color3.fromHSV(hue, 0.65, 1)
			local light = part:FindFirstChildWhichIsA("PointLight")
			if light then
				light.Color = part.Color
			end
		end
	end
end

local function stepFish(now: number, from: Vector3)
	for part in fish do
		if part.Parent and near(part, from) then
			local a, b, phase = part:GetAttribute("SwimA"), part:GetAttribute("SwimB"), part:GetAttribute("Phase")
			if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
				local p = if typeof(phase) == "number" then phase else 0
				local s = math.sin(now * 0.45 + p)
				local t = (s + 1) / 2
				local heading = if math.cos(now * 0.45 + p) >= 0 then (b - a) else (a - b)
				local at = a:Lerp(b, t) + Vector3.new(0, math.sin(now * 1.3 + p * 2) * 0.12, 0)
				if heading.Magnitude > 1e-3 then
					part.CFrame = CFrame.lookAt(at, at + heading.Unit)
				end
			end
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Birds and leaves (made here, seen only by you)

local function localPart(parent: Instance, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeBirds(parent: Instance)
	local centres = { Vector3.new(-150, 46, -6), Vector3.new(-40, 52, -12), Vector3.new(60, 48, -4), Vector3.new(160, 55, -10) }
	for index, centre in centres do
		local model = Instance.new("Model")
		model.Name = "Bird"
		local body = localPart(model, Vector3.new(0.5, 0.45, 1.3), Color3.fromRGB(70, 70, 82))
		local left = localPart(model, Vector3.new(1.6, 0.08, 0.6), Color3.fromRGB(56, 56, 66))
		local right = localPart(model, Vector3.new(1.6, 0.08, 0.6), Color3.fromRGB(56, 56, 66))
		model.Parent = parent
		table.insert(birds, {
			Model = model,
			Body = body,
			Left = left,
			Right = right,
			Centre = centre,
			Radius = 28 + index * 7,
			Speed = 0.12 + index * 0.02,
			Phase = index * 1.7,
		})
	end
end

local function stepBirds(now: number)
	for _, bird in birds do
		local angle = now * bird.Speed + bird.Phase
		local at = bird.Centre + Vector3.new(math.cos(angle) * bird.Radius, math.sin(now * 0.4 + bird.Phase) * 2, math.sin(angle) * bird.Radius * 0.5)
		local ahead = bird.Centre + Vector3.new(math.cos(angle + 0.05) * bird.Radius, 0, math.sin(angle + 0.05) * bird.Radius * 0.5)
		local frame = CFrame.lookAt(at, Vector3.new(ahead.X, at.Y, ahead.Z))
		local flap = math.sin(now * 9 + bird.Phase) * 0.6
		bird.Body.CFrame = frame
		bird.Left.CFrame = frame * CFrame.new(-0.25, 0.1, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(-0.75, 0, 0)
		bird.Right.CFrame = frame * CFrame.new(0.25, 0.1, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(0.75, 0, 0)
	end
end

local LEAF_COLORS = { Color3.fromRGB(120, 170, 70), Color3.fromRGB(196, 170, 70), Color3.fromRGB(214, 120, 60) }
local LEAVES = 10

-- A new leaf above the street near the camera (between the shop fronts and the diner fronts).
local function spawnLeaf(leaf: Leaf, now: number, from: Vector3)
	local x = from.X + rng:NextNumber(-40, 40)
	local z = rng:NextNumber(-36, 14)
	leaf.From = Vector3.new(x, rng:NextNumber(10, 16), z)
	leaf.Born = now + rng:NextNumber(0, 6)
	leaf.Life = rng:NextNumber(7, 11)
	leaf.Spin = rng:NextNumber(1, 3)
	leaf.Sway = rng:NextNumber(0, math.pi * 2)
	leaf.Part.Color = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)]
	leaf.Part.Transparency = 1
end

local function makeLeaves(parent: Instance)
	for _ = 1, LEAVES do
		local part = localPart(parent, Vector3.new(0.5, 0.05, 0.35), LEAF_COLORS[1])
		part.Name = "Leaf"
		part.Transparency = 1
		local leaf: Leaf = { Part = part, From = Vector3.zero, Born = 0, Life = 1, Spin = 1, Sway = 0 }
		table.insert(leaves, leaf)
	end
end

local function stepLeaves(now: number, from: Vector3)
	for _, leaf in leaves do
		local age = now - leaf.Born
		if age > leaf.Life or leaf.Life <= 1 then
			spawnLeaf(leaf, now, from)
		elseif age < 0 then
			leaf.Part.Transparency = 1
		else
			local fall = math.clamp(age / leaf.Life, 0, 1)
			local floor = if leaf.From.Z < 4 and leaf.From.Z > -26 then -0.45 else 0.05
			local y = leaf.From.Y + (floor - leaf.From.Y) * math.min(1, fall * 1.25)
			local drift = Vector3.new(math.sin(age * 1.2 + leaf.Sway) * 1.4 + age * 0.6, 0, math.cos(age * 0.9 + leaf.Sway) * 0.8)
			local at = Vector3.new(leaf.From.X, y, leaf.From.Z) + drift * (if y <= floor + 0.01 then 0.6 else 1)
			leaf.Part.CFrame = CFrame.new(at) * CFrame.Angles(math.sin(age * leaf.Spin) * 0.8, age * leaf.Spin, math.cos(age * leaf.Spin) * 0.5)
			leaf.Part.Transparency = if fall > 0.85 then (fall - 0.85) / 0.15 else 0
		end
	end
end

-------------------------------------------------------------------------------------------------

function Ambience.init()
	local made = Instance.new("Folder")
	made.Name = "Ambience"
	made.Parent = Workspace
	folder = made
	makeBirds(made)
	makeLeaves(made)
end

function Ambience.start()
	watch(TAG_NEON, onNeon, offNeon)
	watch(TAG_NAME, function(instance)
		if instance:IsA("TextLabel") then
			names[instance] = true
		end
	end, function(instance)
		if instance:IsA("TextLabel") then
			names[instance] = nil
		end
	end)
	watch(TAG_JUKEBOX, function(instance)
		if instance:IsA("BasePart") then
			jukebox[instance] = rng:NextNumber()
		end
	end, function(instance)
		if instance:IsA("BasePart") then
			jukebox[instance] = nil
		end
	end)
	watch(TAG_FISH, function(instance)
		if instance:IsA("BasePart") then
			fish[instance] = true
		end
	end, function(instance)
		if instance:IsA("BasePart") then
			fish[instance] = nil
		end
	end)

	local moveClock, slowClock, nameClock = 0, 0, 0
	RunService.Heartbeat:Connect(function(dt: number)
		moveClock += dt
		slowClock += dt
		nameClock += dt
		local now = os.clock()
		local from = cameraPosition()
		if moveClock >= MOVE_STEP then
			moveClock = 0
			stepNeon(now, from)
			stepFish(now, from)
			if folder and folder.Parent then
				stepBirds(now)
				stepLeaves(now, from)
			end
		end
		if slowClock >= SLOW_STEP then
			slowClock = 0
			stepJukebox(now, from)
		end
		if nameClock >= 1 then
			nameClock = 0
			stepNames()
		end
	end)
end

return Ambience
