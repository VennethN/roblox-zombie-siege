--!strict
-- How a diner customer looks and moves (used by Systems/Service, which decides where they go and when). Not a
-- system of its own: Main doesn't start it.
--
-- A customer is a blocky R15-shaped figure built from parts: skin, hair, a shirt and trousers in their own
-- colours, shoes and the built-in smiling face, plus a hat (Config.Customers and Config.Regulars name one:
-- caps, fedoras, a chef's hat ...) and a touch by kind (a critic's notebook, a lunch rusher's phone, a
-- celebrity's gold bow tie). Kids are smaller; big appetites are broader. Regulars always look the same:
-- their colours come from Config.Regulars and their hair style from their id. Above the head a tag shows
-- their name and a line under it, and a speech bubble shows what they say, with a patience bar while they
-- wait (everyone can see it).
--
-- Customers are moved by the server, never by physics: the root is anchored and glides along floor points,
-- and every part has collisions, touches and queries off and sits in its own collision group, so players
-- walk straight through customers and station clicks pass through them. They walk, idle and sit with
-- Roblox's built-in R15 animations, played by an Animator (under an AnimationController) on the server, so
-- every player sees them. To collect their order they hold the serve tray in front of them, arms forward.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Customers = require(Shared.Config.Customers)
local Regulars = require(Shared.Config.Regulars)
local Theme = require(Shared.UI.Theme)

local CustomerNPC = {}

CustomerNPC.Group = "DinerGuests" -- the collision group (collides with nothing)
CustomerNPC.StandHeight = 3 -- a full-size customer's root centre above the floor when standing
CustomerNPC.SitHeight = 0.85 -- a full-size customer's root centre above the seat's surface when sitting

local TURN_RATE = 9 -- how fast a walking customer turns to face their way (higher is snappier)
local KID_SCALE = 0.78
local KID_HEAD = 1.15 -- kids' heads are a little bigger for their size
local BROAD = 1.18 -- big appetites' torso width

-- Roblox's built-in R15 animations (usable in any experience; docs/CONTRACT.md, "Building things").
local ANIMATIONS: { [string]: string } = {
	Walk = "http://www.roblox.com/asset/?id=507777826",
	Idle = "http://www.roblox.com/asset/?id=507766388",
	Sit = "http://www.roblox.com/asset/?id=2506281703",
}

-- Arms forward to carry a tray: extra turn on these joints' C0 (about X: positive brings a hanging arm forward).
local HOLD: { [string]: number } = {
	RightShoulder = math.rad(30),
	LeftShoulder = math.rad(30),
	RightElbow = math.rad(45),
	LeftElbow = math.rad(45),
}

export type Base = "Idle" | "Walk" | "Sit"

-- Everything about how a customer looks.
export type Look = {
	Skin: Color3,
	Shirt: Color3,
	Pants: Color3,
	Hair: Color3,
	Shoes: Color3,
	HairStyle: number, -- 1 short, 2 long, 3 bob, 4 bun, 5 spiky, 6 bald
	Hat: string?, -- a hat id from the configs ("Cap", "Fedora", "ChefHat" ...); nil or "None" for none
	HatColor: Color3,
	Scale: number, -- 1 for grown-ups, smaller for kids
	Broad: number, -- torso width (1 normal)
	Extra: string?, -- "Notebook", "Phone" or "BowTie"
}

export type NPC = {
	Model: Model,
	Root: BasePart,
	Head: BasePart,
	Torso: BasePart,
	Animator: Animator,
	Tracks: { [string]: AnimationTrack },
	Base: string?,
	Facing: Vector3,
	Height: number, -- the root's centre above the floor when standing
	Scale: number,
	Tag: BillboardGui,
	Bubble: Frame,
	Line: TextLabel,
	Bar: Frame,
	Fill: Frame,
	NameLabel: TextLabel,
	SubLabel: TextLabel,
	Shown: number, -- the patience fraction last drawn
	Pose: { [Motor6D]: CFrame }, -- joints turned for holding, with their resting C0
	Fades: { [Instance]: number }, -- each visible part's and decal's own transparency
}

local SKIN = {
	Color3.fromRGB(255, 224, 189),
	Color3.fromRGB(241, 194, 150),
	Color3.fromRGB(224, 172, 105),
	Color3.fromRGB(198, 134, 66),
	Color3.fromRGB(141, 85, 36),
	Color3.fromRGB(95, 60, 38),
}
local HAIR = {
	Color3.fromRGB(40, 30, 22),
	Color3.fromRGB(92, 58, 32),
	Color3.fromRGB(150, 98, 52),
	Color3.fromRGB(214, 176, 104),
	Color3.fromRGB(160, 72, 40),
	Color3.fromRGB(176, 176, 170),
}
local SHOES = {
	Color3.fromRGB(42, 34, 30),
	Color3.fromRGB(84, 56, 40),
	Color3.fromRGB(30, 30, 34),
	Color3.fromRGB(236, 236, 230),
}
local BLACK = Color3.fromRGB(28, 26, 30)
local WHITE = Color3.fromRGB(246, 244, 238)
local GOLD = Theme.Colors.Gold

type Paint = "Skin" | "Shirt" | "Pants" | "Shoes" | "None"
type BodySpec = { Name: string, Size: Vector3, At: Vector3, Paint: Paint }
type JointSpec = { Name: string, Part0: string, Part1: string, At: Vector3 }

-- The body in its rest pose, relative to the root's centre (the floor is 3 studs below), at full size.
local BODY: { BodySpec } = {
	{ Name = "HumanoidRootPart", Size = Vector3.new(2, 2, 1), At = Vector3.new(0, 0, 0), Paint = "None" },
	{ Name = "LowerTorso", Size = Vector3.new(2, 0.4, 1), At = Vector3.new(0, -0.1, 0), Paint = "Pants" },
	{ Name = "UpperTorso", Size = Vector3.new(2, 1.6, 1), At = Vector3.new(0, 0.9, 0), Paint = "Shirt" },
	{ Name = "Head", Size = Vector3.new(1.15, 1.15, 1.15), At = Vector3.new(0, 2.3, 0), Paint = "Skin" },
	{ Name = "RightUpperArm", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(1.5, 1.0, 0), Paint = "Shirt" },
	{ Name = "RightLowerArm", Size = Vector3.new(1, 1.05, 1), At = Vector3.new(1.5, -0.075, 0), Paint = "Skin" },
	{ Name = "RightHand", Size = Vector3.new(1, 0.3, 1), At = Vector3.new(1.5, -0.7, 0), Paint = "Skin" },
	{ Name = "LeftUpperArm", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(-1.5, 1.0, 0), Paint = "Shirt" },
	{ Name = "LeftLowerArm", Size = Vector3.new(1, 1.05, 1), At = Vector3.new(-1.5, -0.075, 0), Paint = "Skin" },
	{ Name = "LeftHand", Size = Vector3.new(1, 0.3, 1), At = Vector3.new(-1.5, -0.7, 0), Paint = "Skin" },
	{ Name = "RightUpperLeg", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(0.5, -0.9, 0), Paint = "Pants" },
	{ Name = "RightLowerLeg", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(0.5, -2.1, 0), Paint = "Pants" },
	{ Name = "RightFoot", Size = Vector3.new(1, 0.3, 1), At = Vector3.new(0.5, -2.85, 0), Paint = "Shoes" },
	{ Name = "LeftUpperLeg", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(-0.5, -0.9, 0), Paint = "Pants" },
	{ Name = "LeftLowerLeg", Size = Vector3.new(1, 1.2, 1), At = Vector3.new(-0.5, -2.1, 0), Paint = "Pants" },
	{ Name = "LeftFoot", Size = Vector3.new(1, 0.3, 1), At = Vector3.new(-0.5, -2.85, 0), Paint = "Shoes" },
}

-- The R15 joints (the names the built-in animations drive), with each joint's position in the rest pose.
local JOINTS: { JointSpec } = {
	{ Name = "Root", Part0 = "HumanoidRootPart", Part1 = "LowerTorso", At = Vector3.new(0, -0.1, 0) },
	{ Name = "Waist", Part0 = "LowerTorso", Part1 = "UpperTorso", At = Vector3.new(0, 0.1, 0) },
	{ Name = "Neck", Part0 = "UpperTorso", Part1 = "Head", At = Vector3.new(0, 1.7, 0) },
	{ Name = "RightShoulder", Part0 = "UpperTorso", Part1 = "RightUpperArm", At = Vector3.new(1, 1.45, 0) },
	{ Name = "RightElbow", Part0 = "RightUpperArm", Part1 = "RightLowerArm", At = Vector3.new(1.5, 0.45, 0) },
	{ Name = "RightWrist", Part0 = "RightLowerArm", Part1 = "RightHand", At = Vector3.new(1.5, -0.6, 0) },
	{ Name = "LeftShoulder", Part0 = "UpperTorso", Part1 = "LeftUpperArm", At = Vector3.new(-1, 1.45, 0) },
	{ Name = "LeftElbow", Part0 = "LeftUpperArm", Part1 = "LeftLowerArm", At = Vector3.new(-1.5, 0.45, 0) },
	{ Name = "LeftWrist", Part0 = "LeftLowerArm", Part1 = "LeftHand", At = Vector3.new(-1.5, -0.6, 0) },
	{ Name = "RightHip", Part0 = "LowerTorso", Part1 = "RightUpperLeg", At = Vector3.new(0.5, -0.3, 0) },
	{ Name = "RightKnee", Part0 = "RightUpperLeg", Part1 = "RightLowerLeg", At = Vector3.new(0.5, -1.5, 0) },
	{ Name = "RightAnkle", Part0 = "RightLowerLeg", Part1 = "RightFoot", At = Vector3.new(0.5, -2.7, 0) },
	{ Name = "LeftHip", Part0 = "LowerTorso", Part1 = "LeftUpperLeg", At = Vector3.new(-0.5, -0.3, 0) },
	{ Name = "LeftKnee", Part0 = "LeftUpperLeg", Part1 = "LeftLowerLeg", At = Vector3.new(-0.5, -1.5, 0) },
	{ Name = "LeftAnkle", Part0 = "LeftLowerLeg", Part1 = "LeftFoot", At = Vector3.new(-0.5, -2.7, 0) },
}

-- Which side each arm part and arm joint is on (broad customers' arms sit further out).
local ARM_SIDE: { [string]: number } = {
	RightUpperArm = 1,
	RightLowerArm = 1,
	RightHand = 1,
	LeftUpperArm = -1,
	LeftLowerArm = -1,
	LeftHand = -1,
	RightShoulder = 1,
	RightElbow = 1,
	RightWrist = 1,
	LeftShoulder = -1,
	LeftElbow = -1,
	LeftWrist = -1,
}
local WIDE: { [string]: boolean } = { UpperTorso = true, LowerTorso = true }

-- Hats that cover the top of the head (the hair on top is left off under them).
local CROWNED: { [string]: boolean } = {
	Cap = true,
	Trucker = true,
	Beret = true,
	Cowboy = true,
	Fedora = true,
	Captain = true,
	Sunhat = true,
	Flatcap = true,
	ChefHat = true,
}

local folder: Folder? = nil
local groupReady = false

local function guestFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local made = Instance.new("Folder")
	made.Name = "DinerGuests"
	made.Parent = Workspace
	folder = made
	return made
end

-- The customers' collision group collides with nothing (not even the floor: customers are anchored). Re-run
-- before each customer appears, so groups other systems registered later are covered too.
local function ensureGroup()
	if not groupReady then
		groupReady = pcall(function()
			if not PhysicsService:IsCollisionGroupRegistered(CustomerNPC.Group) then
				PhysicsService:RegisterCollisionGroup(CustomerNPC.Group)
			end
		end)
	end
	if groupReady then
		pcall(function()
			for _, info in PhysicsService:GetRegisteredCollisionGroups() do
				local name = if typeof(info) == "table" then (info :: any).name else nil
				if typeof(name) == "string" then
					PhysicsService:CollisionGroupSetCollidable(CustomerNPC.Group, name, false)
				end
			end
		end)
	end
end

local function pick<T>(rng: Random, list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-- A small stable number from a string (so a regular's hair style is the same every visit).
local function hash(text: string): number
	local h = 7
	for index = 1, #text do
		h = (h * 31 + string.byte(text, index)) % 1000003
	end
	return h
end

-------------------------------------------------------------------------------------------------
-- Looks

-- How a regular looks (Config.Regulars Look), always the same.
function CustomerNPC.lookOfRegular(regular: Regulars.Regular): Look
	local kind = Customers.get(regular.Kind)
	local look = regular.Look
	local seed = hash(regular.Id)
	return {
		Skin = look.Skin,
		Shirt = look.Shirt,
		Pants = look.Pants,
		Hair = look.Hair,
		Shoes = SHOES[seed % #SHOES + 1],
		HairStyle = seed % 5 + 1,
		Hat = look.Hat,
		HatColor = look.Shirt:Lerp(BLACK, 0.3),
		Scale = if kind and kind.Id == "kid" then KID_SCALE else 1,
		Broad = if kind and kind.Id == "hungry" then BROAD else 1,
		Extra = if kind and kind.Id == "rusher" then "Phone" else nil,
	}
end

-- How a passer-by of `kind` looks: the kind's clothes, a random face and hair.
function CustomerNPC.lookOfKind(kind: Customers.Kind, rng: Random): Look
	local look = kind.Look
	local shirt = look.Shirt:Lerp(if rng:NextNumber() < 0.5 then WHITE else BLACK, rng:NextNumber(0, 0.12))
	return {
		Skin = pick(rng, SKIN),
		Shirt = shirt,
		Pants = look.Pants,
		Hair = pick(rng, HAIR),
		Shoes = pick(rng, SHOES),
		HairStyle = if rng:NextNumber() < 0.08 then 6 else rng:NextInteger(1, 5),
		Hat = look.Hat,
		HatColor = shirt:Lerp(BLACK, 0.3),
		Scale = if kind.Id == "kid" then KID_SCALE else 1,
		Broad = if kind.Id == "hungry" then BROAD else 1,
		Extra = if kind.Id == "critic" then "Notebook" elseif kind.Id == "rusher" then "Phone" elseif kind.Id == "celebrity" then "BowTie" else nil,
	}
end

-------------------------------------------------------------------------------------------------
-- Building

local function newPart(name: string, size: Vector3, color: Color3, cframe: CFrame, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = cframe
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = true
	if groupReady then
		part.CollisionGroup = CustomerNPC.Group
	end
	return part
end

-- Fixes an extra part (hair, hat, bag) to a body part where it stands now.
local function attach(body: BasePart, part: BasePart, model: Model)
	local weld = Instance.new("Weld")
	weld.Part0 = body
	weld.Part1 = part
	weld.C0 = body.CFrame:ToObjectSpace(part.CFrame)
	weld.Parent = part
	part.Parent = model
end

type Dresser = {
	Model: Model,
	Head: BasePart,
	H: number, -- the head's size
	U: number, -- head scale (1 for a full-size head)
}

-- A piece fixed to the head at `at` (head space: -Z is the face).
local function onHead(d: Dresser, name: string, size: Vector3, color: Color3, at: CFrame, shape: Enum.PartType?): Part
	local part = newPart(name, size * d.U, color, d.Head.CFrame * at, shape)
	attach(d.Head, part, d.Model)
	return part
end

-- An upright cylinder (Roblox cylinders lie along X) of `height` and `diameter` (both before head scale).
local function disc(d: Dresser, name: string, height: number, diameter: number, color: Color3, y: number, x: number?, z: number?): Part
	return onHead(d, name, Vector3.new(height, diameter, diameter), color, CFrame.new((x or 0) * d.U, y, (z or 0) * d.U) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
end

-- An ellipsoid (a block with a sphere mesh, so its three sizes can differ).
local function dome(d: Dresser, name: string, size: Vector3, color: Color3, at: CFrame): Part
	local part = onHead(d, name, size, color, at)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function hairOn(d: Dresser, style: number, color: Color3, hatted: boolean)
	if style >= 6 then
		return
	end
	local top = d.H / 2
	if not hatted then
		onHead(d, "Hair", Vector3.new(1.25, 0.3, 1.25), color, CFrame.new(0, top + 0.1 * d.U, 0.02 * d.U))
	end
	if style == 5 and not hatted then
		onHead(d, "Spikes", Vector3.new(0.34, 0.4, 1.1), color, CFrame.new(0, top + 0.38 * d.U, 0.05 * d.U))
	end
	local back = if style == 2 then 0.95 elseif style == 3 then 0.7 else 0.5
	onHead(d, "HairBack", Vector3.new(1.25, back, 0.3), color, CFrame.new(0, top + 0.15 * d.U - back * d.U / 2, 0.5 * d.U))
	if style == 3 then
		for _, side in { -1, 1 } do
			onHead(d, "HairSide", Vector3.new(0.18, 0.6, 1.05), color, CFrame.new(side * 0.62 * d.U, top - 0.2 * d.U, 0.05 * d.U))
		end
	elseif style == 4 and not hatted then
		dome(d, "Bun", Vector3.new(0.5, 0.5, 0.5), color, CFrame.new(0, top + 0.25 * d.U, 0.45 * d.U))
	end
end

-- The hats named in Config.Customers and Config.Regulars, built on the head.
local HATS: { [string]: (d: Dresser, color: Color3) -> () } = {
	Cap = function(d, color)
		local top = d.H / 2
		dome(d, "Crown", Vector3.new(1.24, 0.66, 1.24), color, CFrame.new(0, top + 0.04 * d.U, 0.02 * d.U))
		onHead(d, "Bill", Vector3.new(0.98, 0.08, 0.62), color:Lerp(BLACK, 0.15), CFrame.new(0, top - 0.02 * d.U, -0.84 * d.U) * CFrame.Angles(math.rad(-6), 0, 0))
	end,
	Trucker = function(d, color)
		local top = d.H / 2
		dome(d, "Crown", Vector3.new(1.24, 0.7, 1.24), color, CFrame.new(0, top + 0.04 * d.U, 0.02 * d.U))
		onHead(d, "Panel", Vector3.new(0.86, 0.36, 0.1), WHITE, CFrame.new(0, top + 0.12 * d.U, -0.55 * d.U) * CFrame.Angles(math.rad(-18), 0, 0))
		onHead(d, "Bill", Vector3.new(0.98, 0.08, 0.62), color, CFrame.new(0, top - 0.02 * d.U, -0.84 * d.U))
	end,
	Beret = function(d, color)
		dome(d, "Beret", Vector3.new(1.4, 0.38, 1.4), color, CFrame.new(0.1 * d.U, d.H / 2 + 0.1 * d.U, 0.04 * d.U) * CFrame.Angles(0, 0, math.rad(-10)))
	end,
	Cowboy = function(d, _color)
		local felt = Color3.fromRGB(150, 102, 60)
		local top = d.H / 2
		disc(d, "Brim", 0.08, 2.1, felt, top + 0.02 * d.U)
		disc(d, "Crown", 0.62, 1.12, felt, top + 0.33 * d.U)
		disc(d, "Band", 0.14, 1.15, felt:Lerp(BLACK, 0.55), top + 0.1 * d.U)
	end,
	Fedora = function(d, _color)
		local felt = Color3.fromRGB(52, 50, 58)
		local top = d.H / 2
		disc(d, "Brim", 0.07, 1.75, felt, top + 0.03 * d.U)
		disc(d, "Crown", 0.5, 1.1, felt, top + 0.28 * d.U)
		disc(d, "Band", 0.12, 1.13, BLACK, top + 0.1 * d.U)
	end,
	Captain = function(d, _color)
		local top = d.H / 2
		disc(d, "Crown", 0.42, 1.32, WHITE, top + 0.24 * d.U)
		disc(d, "Band", 0.18, 1.24, Color3.fromRGB(34, 44, 80), top + 0.06 * d.U)
		onHead(d, "Visor", Vector3.new(0.9, 0.06, 0.46), BLACK, CFrame.new(0, top - 0.02 * d.U, -0.74 * d.U) * CFrame.Angles(math.rad(-10), 0, 0))
		onHead(d, "Badge", Vector3.new(0.3, 0.18, 0.05), GOLD, CFrame.new(0, top + 0.2 * d.U, -0.67 * d.U))
	end,
	Sunhat = function(d, _color)
		local straw = Color3.fromRGB(232, 204, 136)
		local top = d.H / 2
		disc(d, "Brim", 0.06, 2.5, straw, top + 0.04 * d.U)
		dome(d, "Crown", Vector3.new(1.22, 0.72, 1.22), straw, CFrame.new(0, top + 0.1 * d.U, 0))
		disc(d, "Ribbon", 0.12, 1.24, Color3.fromRGB(232, 120, 150), top + 0.14 * d.U)
	end,
	Visor = function(d, color)
		local top = d.H / 2
		onHead(d, "Band", Vector3.new(1.21, 0.2, 1.21), color, CFrame.new(0, top - 0.16 * d.U, 0))
		onHead(d, "Bill", Vector3.new(1.0, 0.06, 0.55), color, CFrame.new(0, top - 0.12 * d.U, -0.82 * d.U) * CFrame.Angles(math.rad(-8), 0, 0))
	end,
	Headband = function(d, color)
		onHead(d, "Headband", Vector3.new(1.21, 0.17, 1.21), color:Lerp(WHITE, 0.25), CFrame.new(0, d.H / 2 - 0.2 * d.U, 0))
	end,
	Flatcap = function(d, _color)
		local tweed = Color3.fromRGB(122, 102, 80)
		local top = d.H / 2
		dome(d, "Cap", Vector3.new(1.3, 0.4, 1.34), tweed, CFrame.new(0, top + 0.06 * d.U, 0.02 * d.U) * CFrame.Angles(math.rad(-8), 0, 0))
		onHead(d, "Bill", Vector3.new(0.95, 0.07, 0.36), tweed:Lerp(BLACK, 0.2), CFrame.new(0, top - 0.02 * d.U, -0.72 * d.U))
	end,
	Flower = function(d, _color)
		local at = CFrame.new(0.6 * d.U, d.H / 2 - 0.12 * d.U, -0.15 * d.U)
		dome(d, "Middle", Vector3.new(0.12, 0.2, 0.2), Color3.fromRGB(250, 210, 60), at)
		for index = 0, 4 do
			local angle = index * math.pi * 2 / 5
			dome(d, "Petal", Vector3.new(0.1, 0.22, 0.22), Color3.fromRGB(240, 130, 170), at * CFrame.new(0, math.cos(angle) * 0.17 * d.U, math.sin(angle) * 0.17 * d.U))
		end
	end,
	Headphones = function(d, color)
		local top = d.H / 2
		onHead(d, "Band", Vector3.new(1.42, 0.12, 0.22), BLACK, CFrame.new(0, top + 0.07 * d.U, 0))
		for _, side in { -1, 1 } do
			onHead(d, "Strap", Vector3.new(0.1, 0.5, 0.2), BLACK, CFrame.new(side * 0.66 * d.U, top - 0.18 * d.U, 0))
			onHead(d, "Cup", Vector3.new(0.2, 0.56, 0.56), color:Lerp(WHITE, 0.2), CFrame.new(side * 0.68 * d.U, 0, 0), Enum.PartType.Cylinder)
		end
	end,
	ChefHat = function(d, _color)
		local top = d.H / 2
		disc(d, "Band", 0.36, 1.2, WHITE, top + 0.16 * d.U)
		dome(d, "Puff", Vector3.new(1.5, 0.9, 1.5), WHITE, CFrame.new(0, top + 0.66 * d.U, 0))
	end,
	Shades = function(d, _color)
		local glasses = onHead(d, "Shades", Vector3.new(1.06, 0.24, 0.08), BLACK, CFrame.new(0, 0.12 * d.U, -d.H / 2 - 0.04 * d.U))
		glasses.Reflectance = 0.35
		onHead(d, "Bridge", Vector3.new(1.2, 0.06, 0.06), GOLD, CFrame.new(0, 0.2 * d.U, -d.H / 2 - 0.06 * d.U))
	end,
}

-- The name tag and speech bubble above a customer's head.
local function buildTag(head: BasePart, title: string, subtitle: string): (BillboardGui, Frame, TextLabel, Frame, Frame, TextLabel, TextLabel)
	local C = Theme.Colors
	local gui = Instance.new("BillboardGui")
	gui.Name = "CustomerTag"
	gui.Adornee = head
	gui.Size = UDim2.new(7, 0, 3.6, 0)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false

	local bubble = Instance.new("Frame")
	bubble.Name = "Bubble"
	bubble.AnchorPoint = Vector2.new(0.5, 0)
	bubble.Position = UDim2.fromScale(0.5, 0)
	bubble.Size = UDim2.fromScale(0.96, 0.6)
	bubble.BackgroundColor3 = C.Cream
	bubble.BorderSizePixel = 0
	bubble.Visible = false
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.25, 0)
	round.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.Linen
	stroke.Thickness = 2
	stroke.Parent = bubble
	bubble.Parent = gui

	local function text(parent: Instance, name: string, font: Enum.Font, color: Color3, maxSize: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Font = font
		label.TextColor3 = color
		label.TextScaled = true
		label.TextWrapped = true
		label.Text = ""
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = maxSize
		limit.MinTextSize = 6
		limit.Parent = label
		label.Parent = parent
		return label
	end

	local line = text(bubble, "Line", Theme.Fonts.Bold, C.Ink, 26)
	line.Position = UDim2.fromScale(0.05, 0.08)
	line.Size = UDim2.fromScale(0.9, 0.56)

	local bar = Instance.new("Frame")
	bar.Name = "Patience"
	bar.Position = UDim2.fromScale(0.08, 0.72)
	bar.Size = UDim2.fromScale(0.84, 0.14)
	bar.BackgroundColor3 = C.Linen
	bar.BorderSizePixel = 0
	local barRound = Instance.new("UICorner")
	barRound.CornerRadius = UDim.new(0.5, 0)
	barRound.Parent = bar
	bar.Parent = bubble
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = C.Olive
	fill.BorderSizePixel = 0
	local fillRound = Instance.new("UICorner")
	fillRound.CornerRadius = UDim.new(0.5, 0)
	fillRound.Parent = fill
	fill.Parent = bar

	local name = text(gui, "Name", Theme.Fonts.Title, C.White, 22)
	name.Position = UDim2.fromScale(0, 0.64)
	name.Size = UDim2.fromScale(1, 0.2)
	name.TextStrokeColor3 = C.Ink
	name.TextStrokeTransparency = 0.35
	name.Text = title

	local sub = text(gui, "Sub", Theme.Fonts.Bold, C.Cream, 14)
	sub.Position = UDim2.fromScale(0, 0.84)
	sub.Size = UDim2.fromScale(1, 0.14)
	sub.TextStrokeColor3 = C.Ink
	sub.TextStrokeTransparency = 0.45
	sub.Text = subtitle

	gui.Parent = head
	return gui, bubble, line, bar, fill, name, sub
end

-- The root's CFrame for a standing customer whose feet are at `floor`, facing `facing`.
function CustomerNPC.standCFrame(npc: NPC, floor: Vector3, facing: Vector3): CFrame
	local position = floor + Vector3.new(0, npc.Height, 0)
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-3 then
		flat = npc.Facing
	end
	return CFrame.lookAt(position, position + flat.Unit)
end

-- The floor point under the customer's feet (when standing).
function CustomerNPC.feet(npc: NPC): Vector3
	return npc.Root.Position - Vector3.new(0, npc.Height, 0)
end

-- A new customer standing with their feet at `feet` (a floor CFrame facing their way), in the customers'
-- folder. With `fadeIn` they appear gradually instead of at once.
function CustomerNPC.new(look: Look, title: string, subtitle: string, feet: CFrame, fadeIn: boolean?): NPC
	ensureGroup()
	local s = math.clamp(look.Scale, 0.5, 1.5)
	local broad = math.clamp(look.Broad, 0.8, 1.4)
	local headScale = if s < 0.95 then KID_HEAD else 1
	local height = CustomerNPC.StandHeight * s
	local flatLook = Vector3.new(feet.LookVector.X, 0, feet.LookVector.Z)
	local facing = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.new(0, 0, -1)
	local rootAt = CFrame.lookAt(feet.Position + Vector3.new(0, height, 0), feet.Position + Vector3.new(0, height, 0) + facing)

	local model = Instance.new("Model")
	model.Name = "Customer"
	local paints: { [string]: Color3 } = {
		Skin = look.Skin,
		Shirt = look.Shirt,
		Pants = look.Pants,
		Shoes = look.Shoes,
		None = Color3.new(1, 1, 1),
	}

	-- Each part's and joint's position at this customer's size.
	local function placeOf(name: string, at: Vector3): Vector3
		local side = ARM_SIDE[name]
		local x = at.X + (if side then side * (broad - 1) else 0)
		local y = at.Y
		if name == "Head" then
			y = 1.7 + 0.6 * headScale
		end
		return Vector3.new(x, y, at.Z) * s
	end
	local rest: { [string]: Vector3 } = {}
	local parts: { [string]: Part } = {}
	for _, spec in BODY do
		local size = spec.Size
		if WIDE[spec.Name] then
			size = Vector3.new(size.X * broad, size.Y, size.Z)
		elseif spec.Name == "Head" then
			size *= headScale
		end
		local at = placeOf(spec.Name, spec.At)
		rest[spec.Name] = at
		local part = newPart(spec.Name, size * s, paints[spec.Paint], rootAt * CFrame.new(at))
		if spec.Name == "HumanoidRootPart" then
			part.Transparency = 1
			part.Anchored = true
			part.Massless = false
			part.CastShadow = false
		end
		part.Parent = model
		parts[spec.Name] = part
	end
	for _, joint in JOINTS do
		local at = placeOf(joint.Name, joint.At)
		local motor = Instance.new("Motor6D")
		motor.Name = joint.Name
		motor.Part0 = parts[joint.Part0]
		motor.Part1 = parts[joint.Part1]
		motor.C0 = CFrame.new(at - rest[joint.Part0])
		motor.C1 = CFrame.new(at - rest[joint.Part1])
		motor.Parent = parts[joint.Part1]
	end
	local root, head, torso = parts.HumanoidRootPart, parts.Head, parts.UpperTorso
	model.PrimaryPart = root

	local face = Instance.new("Decal")
	face.Name = "face"
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head

	local dresser: Dresser = { Model = model, Head = head, H = head.Size.Y, U = head.Size.Y / 1.15 }
	local hat = if look.Hat and look.Hat ~= "None" and HATS[look.Hat] then look.Hat else nil
	hairOn(dresser, look.HairStyle, look.Hair, hat ~= nil and CROWNED[hat :: string] == true)
	if hat then
		HATS[hat](dresser, look.HatColor)
	end

	-- A touch by kind.
	if look.Extra == "Notebook" then
		local hand = parts.RightHand
		attach(hand, newPart("Notebook", Vector3.new(0.16, 0.7, 0.52) * s, Color3.fromRGB(236, 228, 206), hand.CFrame * CFrame.new(0.2 * s, -0.25 * s, -0.2 * s)), model)
		attach(hand, newPart("Pen", Vector3.new(0.08, 0.5, 0.08) * s, BLACK, hand.CFrame * CFrame.new(-0.05 * s, -0.2 * s, -0.4 * s) * CFrame.Angles(math.rad(30), 0, 0)), model)
	elseif look.Extra == "Phone" then
		local hand = parts.LeftHand
		local phone = newPart("Phone", Vector3.new(0.12, 0.62, 0.36) * s, BLACK, hand.CFrame * CFrame.new(-0.12 * s, -0.25 * s, -0.25 * s))
		phone.Reflectance = 0.2
		attach(hand, phone, model)
	elseif look.Extra == "BowTie" then
		for _, side in { -1, 1 } do
			attach(torso, newPart("BowTie", Vector3.new(0.34, 0.26, 0.12) * s, GOLD, torso.CFrame * CFrame.new(side * 0.17 * s, 0.62 * s, -0.53 * s) * CFrame.Angles(0, 0, side * math.rad(12))), model)
		end
	end

	local controller = Instance.new("AnimationController")
	local animator = Instance.new("Animator")
	animator.Parent = controller
	controller.Parent = model

	local tag, bubble, line, bar, fill, nameLabel, subLabel = buildTag(head, title, subtitle)
	tag.StudsOffset = Vector3.new(0, 2.5 * s + (if hat == "ChefHat" or hat == "Cowboy" then 0.4 else 0), 0)

	local fades: { [Instance]: number } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root then
			fades[descendant] = descendant.Transparency
		elseif descendant:IsA("Decal") then
			fades[descendant] = descendant.Transparency
		end
	end
	if fadeIn then
		for instance in fades do
			(instance :: any).Transparency = 1
		end
		tag.Enabled = false
	end

	model.Parent = guestFolder()
	local npc: NPC = {
		Model = model,
		Root = root,
		Head = head,
		Torso = torso,
		Animator = animator,
		Tracks = {},
		Base = nil,
		Facing = facing,
		Height = height,
		Scale = s,
		Tag = tag,
		Bubble = bubble,
		Line = line,
		Bar = bar,
		Fill = fill,
		NameLabel = nameLabel,
		SubLabel = subLabel,
		Shown = -1,
		Pose = {},
		Fades = fades,
	}
	if fadeIn then
		local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for instance, transparency in fades do
			TweenService:Create(instance, info, { Transparency = transparency }):Play()
		end
		task.delay(0.35, function()
			if model.Parent then
				tag.Enabled = true
			end
		end)
	end
	CustomerNPC.setBase(npc, "Idle")
	return npc
end

-------------------------------------------------------------------------------------------------
-- Animation and movement

local function track(npc: NPC, which: string): AnimationTrack?
	local existing = npc.Tracks[which]
	if existing then
		return existing
	end
	if not npc.Model.Parent then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = ANIMATIONS[which]
	local ok, loaded = pcall(function(): AnimationTrack
		return npc.Animator:LoadAnimation(animation)
	end)
	if not ok or not loaded then
		return nil
	end
	loaded.Looped = true
	loaded.Priority = if which == "Walk" then Enum.AnimationPriority.Movement elseif which == "Sit" then Enum.AnimationPriority.Action else Enum.AnimationPriority.Idle
	npc.Tracks[which] = loaded
	return loaded
end

-- Plays one of the base animations (idle, walk or sit), fading out the others.
function CustomerNPC.setBase(npc: NPC, which: Base, speed: number?)
	if npc.Base == which then
		local current = npc.Tracks[which]
		if current and speed then
			current:AdjustSpeed(speed)
		end
		return
	end
	npc.Base = which
	for name, other in npc.Tracks do
		if name ~= which then
			other:Stop(0.25)
		end
	end
	local chosen = track(npc, which)
	if chosen then
		chosen:Play(0.25, 1, speed or 1)
	end
end

-- Walks through floor points in order at `speed` studs a second (yields). Returns true when they got to the
-- last point, false as soon as `stop()` says so or the customer is gone.
function CustomerNPC.walk(npc: NPC, points: { Vector3 }, speed: number, stop: () -> boolean): boolean
	if stop() or not npc.Root.Parent then
		return false
	end
	if #points == 0 then
		return true
	end
	CustomerNPC.setBase(npc, "Walk", math.clamp(speed / (12 * npc.Scale), 0.5, 1.4))
	local position = CustomerNPC.feet(npc)
	for _, target in points do
		while true do
			local dt: number = RunService.Heartbeat:Wait()
			if stop() or not npc.Root.Parent then
				CustomerNPC.setBase(npc, "Idle")
				return false
			end
			local delta = target - position
			local distance = delta.Magnitude
			local stride = speed * math.min(dt, 0.1)
			local flat = Vector3.new(delta.X, 0, delta.Z)
			if flat.Magnitude > 0.05 then
				local blend = math.min(1, dt * TURN_RATE)
				local turned = npc.Facing:Lerp(flat.Unit, blend)
				npc.Facing = if turned.Magnitude > 1e-3 then turned.Unit else flat.Unit
			end
			if distance <= stride then
				position = target
				npc.Root.CFrame = CustomerNPC.standCFrame(npc, position, npc.Facing)
				break
			end
			position += delta.Unit * stride
			npc.Root.CFrame = CustomerNPC.standCFrame(npc, position, npc.Facing)
		end
	end
	CustomerNPC.setBase(npc, "Idle")
	return true
end

-- Turns on the spot to face `direction` over a moment (yields). False if stopped or gone.
function CustomerNPC.face(npc: NPC, direction: Vector3, stop: () -> boolean): boolean
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return not stop()
	end
	local goal = flat.Unit
	local feet = CustomerNPC.feet(npc)
	for _ = 1, 40 do
		local dt: number = RunService.Heartbeat:Wait()
		if stop() or not npc.Root.Parent then
			return false
		end
		local turned = npc.Facing:Lerp(goal, math.min(1, dt * TURN_RATE * 1.2))
		npc.Facing = if turned.Magnitude > 1e-3 then turned.Unit else goal
		npc.Root.CFrame = CustomerNPC.standCFrame(npc, feet, npc.Facing)
		if npc.Facing:Dot(goal) > 0.999 then
			break
		end
	end
	npc.Facing = goal
	npc.Root.CFrame = CustomerNPC.standCFrame(npc, feet, goal)
	return not stop()
end

-- Moves the customer's root smoothly to `target` over `seconds` (sitting down, standing up), playing `base`.
-- False if stopped or gone.
function CustomerNPC.glide(npc: NPC, target: CFrame, seconds: number, base: Base, stop: () -> boolean): boolean
	CustomerNPC.setBase(npc, base)
	local from = npc.Root.CFrame
	local elapsed = 0
	while elapsed < seconds do
		local dt: number = RunService.Heartbeat:Wait()
		if stop() or not npc.Root.Parent then
			return false
		end
		elapsed += dt
		local alpha = TweenService:GetValue(math.clamp(elapsed / seconds, 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		npc.Root.CFrame = from:Lerp(target, alpha)
	end
	npc.Root.CFrame = target
	local look = Vector3.new(target.LookVector.X, 0, target.LookVector.Z)
	if look.Magnitude > 1e-3 then
		npc.Facing = look.Unit
	end
	return not stop()
end

-------------------------------------------------------------------------------------------------
-- Speech bubble and tag

-- Says something: the bubble shows `text` without the patience bar.
function CustomerNPC.say(npc: NPC, text: string)
	npc.Line.Text = text
	npc.Line.Size = UDim2.fromScale(0.9, 0.84)
	npc.Bar.Visible = false
	npc.Bubble.Visible = true
	npc.Shown = -1
end

-- Waits: the bubble shows `text` (short: their order's emoji) and the patience bar.
function CustomerNPC.showWait(npc: NPC, text: string)
	npc.Line.Text = text
	npc.Line.Size = UDim2.fromScale(0.9, 0.56)
	npc.Bar.Visible = true
	npc.Bubble.Visible = true
	npc.Shown = -1
end

-- Sets the patience bar: `fraction` of it left (1 full, 0 empty), in `color`.
function CustomerNPC.setPatience(npc: NPC, fraction: number, color: Color3)
	fraction = math.clamp(fraction, 0, 1)
	if math.abs(fraction - npc.Shown) < 0.01 and npc.Fill.BackgroundColor3 == color then
		return
	end
	npc.Shown = fraction
	npc.Fill.Size = UDim2.fromScale(fraction, 1)
	npc.Fill.BackgroundColor3 = color
end

function CustomerNPC.hideBubble(npc: NPC)
	npc.Bubble.Visible = false
end

-- Changes the name and the line under it.
function CustomerNPC.setTitle(npc: NPC, title: string, subtitle: string)
	npc.NameLabel.Text = title
	npc.SubLabel.Text = subtitle
end

-------------------------------------------------------------------------------------------------
-- Holding the tray

-- Where a held tray's middle goes: in front of the chest, at the height of the hands (upright).
local function holdFrame(npc: NPC): CFrame
	local s = npc.Scale
	local torso = npc.Torso.CFrame
	local flatLook = Vector3.new(torso.LookVector.X, 0, torso.LookVector.Z)
	local look = if flatLook.Magnitude > 1e-3 then flatLook.Unit else npc.Facing
	local at = torso.Position + Vector3.new(0, -0.62 * s, 0) + look * (1.9 * s)
	return CFrame.lookAt(at, at + look)
end

-- Takes `model` (the serve tray, pivoted at the middle of its base) into the customer's hands: the arms come
-- forward and the tray slides over from where it is, then stays welded in front of them. Yields a moment.
function CustomerNPC.hold(npc: NPC, model: Model)
	for name, angle in HOLD do
		local joint = npc.Model:FindFirstChild(name, true)
		if joint and joint:IsA("Motor6D") then
			local resting = npc.Pose[joint] or joint.C0
			npc.Pose[joint] = resting
			joint.C0 = resting * CFrame.Angles(angle, 0, 0)
		end
	end
	local parts: { BasePart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
			if groupReady then
				descendant.CollisionGroup = CustomerNPC.Group
			end
			table.insert(parts, descendant)
		end
	end
	model.Parent = npc.Model
	-- Slide it over (anchored), then weld it on.
	local from = model:GetPivot()
	local elapsed = 0
	local seconds = 0.35
	while elapsed < seconds and npc.Root.Parent and model.Parent do
		local dt: number = RunService.Heartbeat:Wait()
		elapsed += dt
		local alpha = TweenService:GetValue(math.clamp(elapsed / seconds, 0, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		model:PivotTo(from:Lerp(holdFrame(npc), alpha))
	end
	if not npc.Root.Parent or not model.Parent then
		return
	end
	model:PivotTo(holdFrame(npc))
	for _, part in parts do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = npc.Torso
		weld.Part1 = part
		weld.Parent = part
	end
	for _, part in parts do
		part.Anchored = false
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			npc.Fades[descendant] = descendant.Transparency
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Leaving

-- Removes the customer, fading them out first when `fade` is true (doesn't yield).
function CustomerNPC.destroy(npc: NPC, fade: boolean)
	local model = npc.Model
	npc.Tag.Enabled = false
	for _, playing in npc.Tracks do
		pcall(function()
			playing:Stop(0.1)
		end)
	end
	if not fade or not model.Parent then
		model:Destroy()
		return
	end
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, descendant in model:GetDescendants() do
		if (descendant:IsA("BasePart") and descendant ~= npc.Root) or descendant:IsA("Decal") then
			TweenService:Create(descendant, info, { Transparency = 1 }):Play()
		end
	end
	task.delay(0.5, function()
		model:Destroy()
	end)
end

return CustomerNPC
