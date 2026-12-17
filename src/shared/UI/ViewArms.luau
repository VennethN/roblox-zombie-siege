-- First-person arms for the view model: copies of a character's own R15 upper arm, lower arm and hand
-- (whatever avatar it wears) with the class kit's pieces welded to them (sleeves, patches), stretched along
-- the bone to the view model's arm lengths and thinned to ARM_WIDTH, so the hands reach guns of every size.
-- Without a character (or before its appearance loads): blocky R15-shaped stand-ins in the given colours.
-- Shared so that the server checks can build and pose them on a real rig (tests/check_viewarms.luau).
local ViewArms = {}

-- One segment: the body part plus the kit pieces riding on it. Top and Bottom are its joints
-- (shoulder/elbow, elbow/wrist, wrist/grip) in the part's own space, after scaling.
export type Segment = { Root: BasePart, Top: Vector3, Bottom: Vector3, Pieces: { { Part: BasePart, Offset: CFrame } } }

ViewArms.ARM_WIDTH = 0.5 -- first-person arm thickness (an R15 avatar's arm is about 1 stud)
local ARM_WIDTH = ViewArms.ARM_WIDTH
local SEGMENTS = {
	{ Key = "Upper", Part = "UpperArm", Top = "ShoulderRigAttachment", Bottom = "ElbowRigAttachment" },
	{ Key = "Lower", Part = "LowerArm", Top = "ElbowRigAttachment", Bottom = "WristRigAttachment" },
	{ Key = "Hand", Part = "Hand", Top = "WristRigAttachment", Bottom = "GripAttachment" },
}
local KEEP_IN_CLONE = { SpecialMesh = true, SurfaceAppearance = true, Decal = true, Texture = true }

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

local function jointOf(part: BasePart, name: string, fallback: Vector3): Vector3
	local attachment = part:FindFirstChild(name)
	return if attachment and attachment:IsA("Attachment") then attachment.Position else fallback
end

local function copySegment(character: Model, kit: Instance?, side: string, spec: any, parent: Instance, length: number?, width: number?): (Segment?, number?)
	local source = character:FindFirstChild(side .. spec.Part)
	if not (source and source:IsA("BasePart")) then
		return nil, nil
	end
	local half = source.Size.Y / 2
	-- Joints on the part's long axis: an R15 upper arm's shoulder joint sits at its inner edge (where it
	-- meets the torso), which would tilt the copy.
	local top = Vector3.new(0, jointOf(source, side .. spec.Top, Vector3.new(0, half, 0)).Y, 0)
	local bottom = Vector3.new(0, jointOf(source, side .. spec.Bottom, Vector3.new(0, -half, 0)).Y, 0)
	local bone = (top - bottom).Magnitude
	if bone < 0.05 then
		top, bottom, bone = Vector3.new(0, half, 0), Vector3.new(0, -half, 0), source.Size.Y
	end
	local w = width or ARM_WIDTH / math.max(0.05, math.max(source.Size.X, source.Size.Z))
	local l = if length then length / bone else w
	local scale = Vector3.new(w, l, w)
	local root = source:Clone()
	if not root then
		return nil, nil
	end
	prepareClone(root, parent)
	scaleAlong(root, scale, CFrame.identity)
	local segment: Segment = { Root = root, Top = top * scale, Bottom = bottom * scale, Pieces = {} }
	-- The kit's pieces on this part (only the kit's: the third-person gun is welded to the hand too).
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
	return segment, w
end

local function blockSegment(key: string, length: number, color: Color3, parent: Instance): Segment
	local part = Instance.new("Part")
	part.Name = key
	part.Size = if key == "Hand" then Vector3.new(ARM_WIDTH, ARM_WIDTH * 0.3, ARM_WIDTH) else Vector3.new(ARM_WIDTH, length, ARM_WIDTH)
	part.Color = color
	part.Material = if key == "Hand" then Enum.Material.Plastic else Enum.Material.Fabric
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	prepareClone(part, parent)
	local half = part.Size.Y / 2
	return { Root = part, Top = Vector3.new(0, half, 0), Bottom = Vector3.new(0, -half, 0), Pieces = {} }
end

-- Builds both arms under `parent`: keys "RUpper", "RLower", "RHand", "LUpper", ... `upper` and `lower` are
-- the bone lengths; `sleeve` and `skin` colour the stand-ins.
function ViewArms.build(character: Model?, parent: Instance, upper: number, lower: number, sleeve: Color3, skin: Color3?): { [string]: Segment }
	local segments: { [string]: Segment } = {}
	local kit = character and character:FindFirstChild("Kit")
	local skinPart = character and character:FindFirstChild("RightHand")
	local skinColor = skin or (if skinPart and skinPart:IsA("BasePart") then skinPart.Color else Color3.fromRGB(234, 184, 146))
	for _, side in { "Right", "Left" } do
		local short = string.sub(side, 1, 1)
		local width: number? = nil
		for _, spec in SEGMENTS do
			local length = if spec.Key == "Upper" then upper elseif spec.Key == "Lower" then lower else nil
			local segment: Segment? = nil
			if character then
				local w
				segment, w = copySegment(character, kit, side, spec, parent, length, if spec.Key == "Hand" then width else nil)
				if spec.Key == "Lower" then
					width = w
				end
			end
			if not segment then
				segment = blockSegment(spec.Key, length or ARM_WIDTH * 0.3, if spec.Key == "Hand" then skinColor else sleeve, parent)
			end
			segments[short .. spec.Key] = segment :: Segment
		end
	end
	return segments
end

function ViewArms.clear(segments: { [string]: Segment })
	for _, segment in segments do
		segment.Root:Destroy()
		for _, piece in segment.Pieces do
			piece.Part:Destroy()
		end
	end
end

-- Puts a segment so its Top joint sits on `top` and its bone points at `bottom`; `right` sets the roll.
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
		x = Vector3.new(1, 0, 0) - y * y.X
	end
	x = x.Unit
	local rotation = CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
	local cf = rotation + (top - rotation:VectorToWorldSpace(segment.Top))
	segment.Root.CFrame = cf
	for _, piece in segment.Pieces do
		piece.Part.CFrame = cf * piece.Offset
	end
end

function ViewArms.length(segment: Segment?): number
	return if segment then (segment.Top - segment.Bottom).Magnitude else 0.15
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
