-- First-person arms for the view model: copies of a character's own R15 upper arms, lower arms and hands
-- (whatever avatar it wears) with the class kit's pieces welded to them, plus the character's shirt and an
-- inert Humanoid beside them (ViewArms.dress), so the copies wear the same shirt as the avatar.
--
-- Each upper and lower arm is stretched so it runs from joint to joint with OVERLAP more at each end (a
-- bent elbow then has no gap, and nothing sticks out past it) and thinned to ARM_WIDTH; the hand keeps
-- its avatar shape, scaled to the same width, and continues straight on from the forearm.
-- Without a character (or before its appearance loads): blocky R15-shaped stand-ins in the given colours.
-- Shared so that the server checks can build and pose them on a real rig (tests/check_viewarms.luau).
local ViewArms = {}

-- One segment: the body part plus the kit pieces riding on it. Bone is the joint-to-joint length (the
-- whole hand for hands); the part is Bone + 2 * Overlap long.
export type Segment = { Root: BasePart, Bone: number, Overlap: number, Pieces: { { Part: BasePart, Offset: CFrame } } }

ViewArms.ARM_WIDTH = 0.6 -- first-person arm thickness (an R15 avatar's arm is about 1 stud)
ViewArms.OVERLAP = 0.12
local ARM_WIDTH = ViewArms.ARM_WIDTH
local OVERLAP = ViewArms.OVERLAP
local SEGMENTS = {
	{ Key = "Upper", Part = "UpperArm" },
	{ Key = "Lower", Part = "LowerArm" },
	{ Key = "Hand", Part = "Hand" },
}
local KEEP_IN_CLONE = { SpecialMesh = true, SurfaceAppearance = true, Decal = true, Texture = true }
local DRESS_NAME = "ViewArmsHumanoid"

local function prepareClone(part: BasePart, parent: Instance)
	for _, d in part:GetDescendants() do
		if not KEEP_IN_CLONE[d.ClassName] then
			d:Destroy()
		end
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.LocalTransparencyModifier = 0
	part.Parent = parent
end

-- Scales a part by `scale` given along the axes of `frame` (a rotation relative to the part).
local function scaleAlong(part: BasePart, scale: Vector3, frame: CFrame)
	local axes = { frame.RightVector, frame.UpVector, frame.LookVector }
	local s = {}
	for i, axis in axes do
		s[i] = (axis * scale).Magnitude
	end
	local factor = Vector3.new(s[1], s[2], s[3])
	part.Size *= factor
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh then
		mesh.Scale *= factor
		mesh.Offset *= factor
	end
end

-- `bone`: the joint-to-joint length to stretch to (nil for hands, which keep their shape).
local function copySegment(character: Model, kit: Instance?, side: string, spec: any, parent: Instance, bone: number?): Segment?
	local source = character:FindFirstChild(side .. spec.Part)
	if not (source and source:IsA("BasePart")) then
		return nil
	end
	local thickness = math.max(0.05, source.Size.X, source.Size.Z)
	local w = ARM_WIDTH / thickness
	local overlap = if bone then OVERLAP else 0
	local length = if bone then bone + 2 * overlap else source.Size.Y * w
	local scale = Vector3.new(w, length / math.max(0.05, source.Size.Y), w)
	local root = source:Clone()
	if not root then
		return nil
	end
	prepareClone(root, parent)
	scaleAlong(root, scale, CFrame.identity)
	local segment: Segment = { Root = root, Bone = if bone then bone else root.Size.Y, Overlap = overlap, Pieces = {} }
	-- The kit's pieces on this part (only the kit's: the third-person weapon is welded to the hand too).
	if kit then
		for _, d in kit:GetDescendants() do
			if d:IsA("WeldConstraint") and d.Part0 == source and d.Part1 and d.Part1:IsA("BasePart") then
				local piece = d.Part1:Clone()
				if not piece then
					continue
				end
				prepareClone(piece, parent)
				local offset = source.CFrame:ToObjectSpace(d.Part1.CFrame)
				scaleAlong(piece, scale, offset.Rotation)
				table.insert(segment.Pieces, { Part = piece, Offset = CFrame.new(offset.Position * scale) * offset.Rotation })
			end
		end
	end
	return segment
end

local function blockSegment(name: string, key: string, bone: number?, color: Color3, parent: Instance): Segment
	local part = Instance.new("Part")
	part.Name = name
	local overlap = if bone then OVERLAP else 0
	part.Size = if bone then Vector3.new(ARM_WIDTH, bone + 2 * overlap, ARM_WIDTH) else Vector3.new(ARM_WIDTH, ARM_WIDTH * 0.3, ARM_WIDTH)
	part.Color = color
	part.Material = if key == "Hand" then Enum.Material.SmoothPlastic else Enum.Material.Fabric
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	prepareClone(part, parent)
	return { Root = part, Bone = bone or part.Size.Y, Overlap = overlap, Pieces = {} }
end

-- Builds both arms under `parent`: keys "RUpper", "RLower", "RHand", "LUpper", ... `upper` and `lower` are
-- the bone lengths; `sleeve` and `skin` colour the stand-ins. The copies keep the avatar's part names
-- (RightUpperArm, ...) so a shirt put beside them (ViewArms.dress) shows on them.
function ViewArms.build(character: Model?, parent: Instance, upper: number, lower: number, sleeve: Color3, skin: Color3?): { [string]: Segment }
	local segments: { [string]: Segment } = {}
	local kit = character and character:FindFirstChild("Kit")
	local skinPart = character and character:FindFirstChild("RightHand")
	local skinColor = skin or (if skinPart and skinPart:IsA("BasePart") then skinPart.Color else Color3.fromRGB(234, 184, 146))
	for _, side in { "Right", "Left" } do
		local short = string.sub(side, 1, 1)
		for _, spec in SEGMENTS do
			local bone = if spec.Key == "Upper" then upper elseif spec.Key == "Lower" then lower else nil
			local segment: Segment? = nil
			if character then
				segment = copySegment(character, kit, side, spec, parent, bone)
			end
			if not segment then
				segment = blockSegment(side .. spec.Part, spec.Key, bone, if spec.Key == "Hand" then skinColor else sleeve, parent)
			end
			segments[short .. spec.Key] = segment :: Segment
		end
	end
	return segments
end

-- Puts the character's shirt (and an inert R15 Humanoid, which is what makes Roblox draw a shirt on the
-- parts named RightUpperArm, ...) into the model holding the arm copies; replaces any from before.
function ViewArms.dress(character: Model?, model: Model)
	for _, child in model:GetChildren() do
		if child.Name == DRESS_NAME or child:IsA("Shirt") then
			child:Destroy()
		end
	end
	local shirt = character and character:FindFirstChildOfClass("Shirt")
	if not shirt then
		return
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.Name = DRESS_NAME
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = model
	local copy = shirt:Clone()
	copy.Parent = model
end

function ViewArms.clear(segments: { [string]: Segment })
	for _, segment in segments do
		segment.Root:Destroy()
		for _, piece in segment.Pieces do
			piece.Part:Destroy()
		end
	end
end

-- Puts a segment between two joints: centred between them, its length along the bone from `top` to
-- `bottom`; `right` sets the roll.
function ViewArms.place(segment: Segment?, top: Vector3, bottom: Vector3, right: Vector3)
	if not segment then
		return
	end
	local bone = top - bottom
	if bone.Magnitude < 1e-4 then
		return
	end
	local y = bone.Unit
	local x = right - y * right:Dot(y)
	if x.Magnitude < 1e-3 then
		x = Vector3.xAxis - y * y.X
		if x.Magnitude < 1e-3 then
			x = Vector3.zAxis - y * y.Z
		end
	end
	x = x.Unit
	local cf = CFrame.fromMatrix((top + bottom) / 2, x, y, x:Cross(y))
	segment.Root.CFrame = cf
	for _, piece in segment.Pieces do
		piece.Part.CFrame = cf * piece.Offset
	end
end

-- The segment's joint-to-joint length (the whole hand for hands).
function ViewArms.length(segment: Segment?): number
	return if segment then segment.Bone else 0.18
end

function ViewArms.setVisible(segment: Segment?, visible: boolean)
	if not segment then
		return
	end
	local value = if visible then 0 else 1
	segment.Root.LocalTransparencyModifier = value
	for _, piece in segment.Pieces do
		piece.Part.LocalTransparencyModifier = value
	end
end

return ViewArms
