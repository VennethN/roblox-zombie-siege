-- Builds R15 characters for zombies and defenders from a HumanoidDescription (body colours only, so no
-- marketplace assets are needed). If that fails, it builds a blocky R15 rig out of parts with the same
-- joints, so animations still work.
local Players = game:GetService("Players")

local NpcFactory = {}

export type Colors = { Skin: Color3, Shirt: Color3, Pants: Color3 }

-- Part sizes and joint pivots of the stand-in rig (docs/ASSET_CONTRACT.md).
local PARTS = {
	HumanoidRootPart = { Size = Vector3.new(2, 2, 1), Center = Vector3.new(0, 3, 0) },
	LowerTorso = { Size = Vector3.new(2, 0.4, 1), Center = Vector3.new(0, 2.2, 0), Color = "Shirt" },
	UpperTorso = { Size = Vector3.new(2, 1.6, 1), Center = Vector3.new(0, 3.2, 0), Color = "Shirt" },
	Head = { Size = Vector3.new(1.2, 1.2, 1.2), Center = Vector3.new(0, 4.6, 0), Color = "Skin" },
	RightUpperArm = { Size = Vector3.new(1, 1.15, 1), Center = Vector3.new(1.5, 3.425, 0), Color = "Shirt" },
	RightLowerArm = { Size = Vector3.new(1, 0.8, 1), Center = Vector3.new(1.5, 2.45, 0), Color = "Skin" },
	RightHand = { Size = Vector3.new(1, 0.3, 1), Center = Vector3.new(1.5, 1.9, 0), Color = "Skin" },
	LeftUpperArm = { Size = Vector3.new(1, 1.15, 1), Center = Vector3.new(-1.5, 3.425, 0), Color = "Shirt" },
	LeftLowerArm = { Size = Vector3.new(1, 0.8, 1), Center = Vector3.new(-1.5, 2.45, 0), Color = "Skin" },
	LeftHand = { Size = Vector3.new(1, 0.3, 1), Center = Vector3.new(-1.5, 1.9, 0), Color = "Skin" },
	RightUpperLeg = { Size = Vector3.new(1, 0.85, 1), Center = Vector3.new(0.5, 1.575, 0), Color = "Pants" },
	RightLowerLeg = { Size = Vector3.new(1, 0.85, 1), Center = Vector3.new(0.5, 0.725, 0), Color = "Pants" },
	RightFoot = { Size = Vector3.new(1, 0.3, 1), Center = Vector3.new(0.5, 0.15, 0), Color = "Pants" },
	LeftUpperLeg = { Size = Vector3.new(1, 0.85, 1), Center = Vector3.new(-0.5, 1.575, 0), Color = "Pants" },
	LeftLowerLeg = { Size = Vector3.new(1, 0.85, 1), Center = Vector3.new(-0.5, 0.725, 0), Color = "Pants" },
	LeftFoot = { Size = Vector3.new(1, 0.3, 1), Center = Vector3.new(-0.5, 0.15, 0), Color = "Pants" },
}

local JOINTS = {
	{ "Root", "HumanoidRootPart", "LowerTorso", Vector3.new(0, 2.2, 0) },
	{ "Waist", "LowerTorso", "UpperTorso", Vector3.new(0, 2.4, 0) },
	{ "Neck", "UpperTorso", "Head", Vector3.new(0, 4.0, 0) },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", Vector3.new(1.5, 3.75, 0) },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", Vector3.new(1.5, 2.85, 0) },
	{ "RightWrist", "RightLowerArm", "RightHand", Vector3.new(1.5, 2.05, 0) },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm", Vector3.new(-1.5, 3.75, 0) },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm", Vector3.new(-1.5, 2.85, 0) },
	{ "LeftWrist", "LeftLowerArm", "LeftHand", Vector3.new(-1.5, 2.05, 0) },
	{ "RightHip", "LowerTorso", "RightUpperLeg", Vector3.new(0.5, 2.0, 0) },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg", Vector3.new(0.5, 1.15, 0) },
	{ "RightAnkle", "RightLowerLeg", "RightFoot", Vector3.new(0.5, 0.3, 0) },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg", Vector3.new(-0.5, 2.0, 0) },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg", Vector3.new(-0.5, 1.15, 0) },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot", Vector3.new(-0.5, 0.3, 0) },
}

-- Part sizes and centres of the blocky R15 rest pose (used to fit armour to any avatar).
NpcFactory.RestParts = PARTS

local function buildBlockRig(colors: Colors): Model
	local model = Instance.new("Model")
	local parts: { [string]: BasePart } = {}
	for name, spec in PARTS do
		local part = Instance.new("Part")
		part.Name = name
		part.Size = spec.Size
		part.CFrame = CFrame.new(spec.Center)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Color = if spec.Color then (colors :: any)[spec.Color] else Color3.new(1, 1, 1)
		part.Transparency = if name == "HumanoidRootPart" then 1 else 0
		part.CanCollide = name == "HumanoidRootPart"
		part.Parent = model
		parts[name] = part
	end
	for _, joint in JOINTS do
		local name, part0Name, part1Name, pivot = joint[1], joint[2], joint[3], joint[4]
		local part0, part1 = parts[part0Name], parts[part1Name]
		local motor = Instance.new("Motor6D")
		motor.Name = name
		motor.Part0 = part0
		motor.Part1 = part1
		motor.C0 = part0.CFrame:ToObjectSpace(CFrame.new(pivot))
		motor.C1 = part1.CFrame:ToObjectSpace(CFrame.new(pivot))
		motor.Parent = part1
	end
	for _, hand in { "RightHand", "LeftHand" } do
		local grip = Instance.new("Attachment")
		grip.Name = if hand == "RightHand" then "RightGripAttachment" else "LeftGripAttachment"
		grip.Position = Vector3.new(0, -0.1, 0)
		grip.Parent = parts[hand]
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.Parent = model
	Instance.new("Animator").Parent = humanoid
	model.PrimaryPart = parts.HumanoidRootPart
	return model
end

local function buildFromDescription(colors: Colors): Model?
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = colors.Skin
	description.LeftArmColor = colors.Skin
	description.RightArmColor = colors.Skin
	description.TorsoColor = colors.Shirt
	description.LeftLegColor = colors.Pants
	description.RightLegColor = colors.Pants
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if ok and result then
		return result
	end
	warn("[NpcFactory] CreateHumanoidModelFromDescription failed, using the block rig: " .. tostring(result))
	return nil
end

-- Glowing eyes and a mouth on the head, for zombies.
local function addZombieFace(head: BasePart, eyeColor: Color3)
	for _, child in head:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy()
		end
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ZombieFace"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.CanvasSize = Vector2.new(100, 100)
	gui.Parent = head
	local function frame(position: UDim2, size: UDim2, color: Color3, round: boolean)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = position
		f.Size = size
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.Parent = gui
		if round then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = f
		end
	end
	frame(UDim2.fromScale(0.32, 0.4), UDim2.fromScale(0.16, 0.13), eyeColor, true)
	frame(UDim2.fromScale(0.68, 0.42), UDim2.fromScale(0.14, 0.11), eyeColor, true)
	frame(UDim2.fromScale(0.5, 0.72), UDim2.fromScale(0.38, 0.07), Color3.fromRGB(35, 25, 25), false)
end

export type Options = { CollisionGroup: string, ZombieEyes: Color3?, Scale: number? }

-- Body colours are stored as bytes, so compare them in 0-255 steps.
local function sameColor(a: Color3, b: Color3): boolean
	return math.abs(a.R - b.R) < 0.006 and math.abs(a.G - b.G) < 0.006 and math.abs(a.B - b.B) < 0.006
end

function NpcFactory.create(name: string, colors: Colors, options: Options): Model
	local model = buildFromDescription(colors) or buildBlockRig(colors)
	model.Name = name
	for _, inst in model:GetDescendants() do
		if inst:IsA("Script") or inst:IsA("LocalScript") then
			inst:Destroy()
		elseif inst:IsA("Accessory") then
			inst:Destroy()
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end
	humanoid.DisplayName = ""
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	humanoid.HealthDisplayDistance = 70
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	local head = model:FindFirstChild("Head")
	if options.ZombieEyes and head and head:IsA("BasePart") then
		addZombieFace(head, options.ZombieEyes)
	end
	if options.Scale and options.Scale ~= 1 then
		model:ScaleTo(options.Scale)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = options.CollisionGroup
			-- Shirt and trousers are cloth; skin keeps the avatar's matte Plastic (never SmoothPlastic, which
			-- reads as a toy under Future lighting).
			if part.Name ~= "HumanoidRootPart" then
				if sameColor(part.Color, colors.Shirt) or sameColor(part.Color, colors.Pants) then
					part.Material = Enum.Material.Fabric
				elseif part.Material == Enum.Material.SmoothPlastic then
					part.Material = Enum.Material.Plastic
				end
			end
		end
	end
	return model
end

-- Height of the root part above the ground when standing.
function NpcFactory.standingHeight(model: Model): number
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return 3
end

return NpcFactory
