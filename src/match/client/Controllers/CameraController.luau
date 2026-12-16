-- The match's shift lock. Roblox's built-in shift lock is turned off in this place
-- (StarterPlayer.EnableMouseLockOption = false) so that only this one runs.
--
-- Shift lock on (the default for heroes; Shift or Ctrl toggles it): over-the-shoulder camera, mouse locked
-- to the centre, the character faces where the camera looks and attacks aim at the crosshair.
-- Shift lock off: a normal Roblox camera with a free mouse; attacks aim at the mouse cursor and the
-- character turns to face it while attacking. Menus and being downed free the mouse too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer

local CameraController = {}

local SHOULDER = Vector3.new(1.8, 0.6, 0)
local TOGGLE_KEYS = {
	[Enum.KeyCode.LeftShift] = true,
	[Enum.KeyCode.RightShift] = true,
	[Enum.KeyCode.LeftControl] = true,
	[Enum.KeyCode.RightControl] = true,
}

local currentOffset = Vector3.zero
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude

local function playingHero(): (Model?, Humanoid?)
	local character = LocalPlayer.Character
	if not character or not character:GetAttribute("Hero") or character:GetAttribute("Downed") then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return character, humanoid
end

-- True while the shift-lock camera is in control (locked mouse, crosshair aiming).
function CameraController.isLocked(): boolean
	local character = playingHero()
	return character ~= nil and not ClientState.MenuOpen and not ClientState.FreeMouse
end

local function aimRay(): Ray
	local camera = workspace.CurrentCamera
	local viewport = camera.ViewportSize
	if CameraController.isLocked() or not UserInputService.MouseEnabled then
		return camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	end
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

-- The world point under the crosshair (shift lock on) or under the mouse cursor (shift lock off).
function CameraController.aimPoint(): Vector3
	local ray = aimRay()
	local exclude: { Instance } = {}
	for _, name in { "ClientEffects", "Projectiles", "Defenders", "Bots" } do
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

local function faceYaw(root: BasePart, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	end
end

-- Turns the character towards a point (used before an attack when the mouse is free).
function CameraController.faceAim(point: Vector3)
	local character = playingHero()
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not CameraController.isLocked() then
		faceYaw(root, point - root.Position)
	end
end

function CameraController.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and TOGGLE_KEYS[input.KeyCode] and playingHero() then
			ClientState.setFreeMouse(not ClientState.FreeMouse)
		end
	end)

	local wasLocked = false
	RunService:BindToRenderStep("ZombieSiegeShiftLock", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local character, humanoid = playingHero()
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local locked = CameraController.isLocked()
		currentOffset = currentOffset:Lerp(if locked then SHOULDER else Vector3.zero, math.clamp(dt * 10, 0, 1))
		local anyHumanoid = humanoid or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid"))
		if anyHumanoid then
			anyHumanoid.CameraOffset = currentOffset
			-- Face the camera when locked, or the mouse while attacking with a free mouse.
			anyHumanoid.AutoRotate = not (locked or (humanoid ~= nil and ClientState.Attacking))
		end
		if root and root:IsA("BasePart") then
			if locked then
				faceYaw(root, workspace.CurrentCamera.CFrame.LookVector)
			elseif ClientState.Attacking then
				faceYaw(root, CameraController.aimPoint() - root.Position)
			end
		end
		if locked then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		elseif wasLocked then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		UserInputService.MouseIconEnabled = not locked
		wasLocked = locked
	end)
end

return CameraController
