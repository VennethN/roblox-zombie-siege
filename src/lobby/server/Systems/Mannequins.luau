-- Hero statues on the pedestals: R15 figures in each hero's kit (once it is uploaded) holding the hero's
-- weapon (the bow in the left hand; the Knight's shield and the Gunslinger's second pistol in the left),
-- posed with the first frame of the weapon's hold animation (or its stand-in clip, Shared/AnimFallbacks).
-- Reuses the match place's AssetLoader and NpcFactory, which lobby.project.json maps into
-- ServerScriptService.MatchModules.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local AnimLibrary = require(Shared.AnimLibrary)
local Classes = require(Shared.Config.Classes)
local Weapons = require(Shared.Config.Weapons)

local MatchModules = ServerScriptService:WaitForChild("MatchModules")
local AssetLoader = require(MatchModules:WaitForChild("AssetLoader") :: ModuleScript)
local NpcFactory = require(MatchModules:WaitForChild("NpcFactory") :: ModuleScript)

local Mannequins = {}

local SKIN = Color3.fromRGB(196, 160, 128)
local PANTS = Color3.fromRGB(46, 46, 42)

-- Bakes the hold pose into the joints (C0 replicates; Transform doesn't), so every client sees it.
local function pose(model: Model, animationName: string)
	local clip = AnimLibrary.getClip(animationName)
	if not clip then
		return
	end
	for _, motor in model:GetDescendants() do
		if motor:IsA("Motor6D") and motor.Part1 then
			local track = clip.Joints[motor.Part1.Name]
			if track then
				motor.C0 = motor.C0 * AnimLibrary.sample(track, 0)
			end
		end
	end
end

local function label(model: Model, title: string, subtitle: string, color: Color3)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	gui.Parent = head
	for index, spec in { { title, 0, 0.6, Enum.Font.GothamBlack, color }, { subtitle, 0.6, 0.4, Enum.Font.GothamBold, Color3.new(1, 1, 1) } } do
		local text = Instance.new("TextLabel")
		text.Name = if index == 1 then "Title" else "Subtitle"
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale(0, spec[2])
		text.Size = UDim2.fromScale(1, spec[3])
		text.Font = spec[4]
		text.TextScaled = true
		text.TextColor3 = spec[5]
		text.TextStrokeTransparency = 0.4
		text.Text = spec[1]
		text.Parent = gui
	end
end

function Mannequins.build(map: any)
	AssetLoader.init()
	AssetLoader.waitForUploads(15)
	for index, classId in Classes.Order do
		local class = Classes.get(classId)
		local pedestal = map.Pedestals[index]
		if not class or not pedestal then
			break
		end
		local weapon = Weapons.get(class.Primary)
		local model = NpcFactory.create(classId, { Skin = SKIN, Shirt = class.Color, Pants = PANTS }, { CollisionGroup = "Default" })
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		root.Anchored = true
		model:PivotTo(pedestal + Vector3.new(0, NpcFactory.standingHeight(model), 0))
		model.Parent = map.Folder
		if weapon then
			pose(model, weapon.Anims.Hold)
		end
		-- Let the joints move the hands into the pose before welding the weapon to them.
		RunService.Heartbeat:Wait()
		if weapon then
			AssetLoader.mountWeaponSet(model, weapon)
		end
		AssetLoader.mountKit(model, class.Kit)
		label(model, string.upper(class.Name), class.Role, class.Color)
	end
end

return Mannequins
