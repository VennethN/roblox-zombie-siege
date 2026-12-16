-- Over-the-shoulder camera while playing a hero: the mouse is locked to the centre, the character faces
-- where the camera looks, and attacks aim at the crosshair. Left Ctrl frees the mouse; menus free it too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer

local CameraController = {}

local SHOULDER = Vector3.new(1.8, 0.6, 0)
local currentOffset = Vector3.zero
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude

local function shoulderActive(): boolean
	local character = LocalPlayer.Character
	if not character or not character:GetAttribute("Hero") then
		return false
	end
	if character:GetAttribute("Downed") or ClientState.MenuOpen or ClientState.FreeMouse then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function CameraController.isAiming(): boolean
	return shoulderActive()
end

-- The world point under the crosshair (screen centre).
function CameraController.aimPoint(): Vector3
	local camera = workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	local exclude: { Instance } = {}
	for _, name in { "ClientEffects", "Projectiles", "Defenders" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	aimParams.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	return if result then result.Position else ray.Origin + ray.Direction * 500
end

function CameraController.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl) then
			ClientState.setFreeMouse(not ClientState.FreeMouse)
		end
	end)

	RunService:BindToRenderStep("ZombieSiegeShoulder", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local active = shoulderActive()
		local target = if active then SHOULDER else Vector3.zero
		currentOffset = currentOffset:Lerp(target, math.clamp(dt * 10, 0, 1))
		if humanoid then
			humanoid.CameraOffset = currentOffset
			humanoid.AutoRotate = not active
		end
		if active then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			if root and root:IsA("BasePart") then
				local look = workspace.CurrentCamera.CFrame.LookVector
				local yaw = math.atan2(-look.X, -look.Z)
				root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
			end
		elseif UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		UserInputService.MouseIconEnabled = not active
	end)
end

return CameraController
