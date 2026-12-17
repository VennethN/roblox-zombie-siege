-- The match camera and shift lock. Roblox's built-in shift lock is turned off in this place
-- (StarterPlayer.EnableMouseLockOption = false) so that only this one runs.
--
-- Shift lock on (the default for heroes; Shift or Ctrl toggles it): over-the-shoulder camera, mouse locked
-- to the centre and attacks aim at the crosshair. Shift lock off: a free mouse and attacks aim at the
-- cursor. Menus and being downed free the mouse too. Aiming down sights (ClientState.ADS) zooms in,
-- tightens the shoulder offset and slows the mouse. Gun recoil kicks the view and springs back.
-- Turning the character is MovementController's job.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer

local CameraController = {}

local SHOULDER = Vector3.new(1.8, 0.6, 0)
local ADS_SHOULDER = Vector3.new(1.25, 0.45, 0)
local DEFAULT_FOV = 70
local TOGGLE_KEYS = {
	[Enum.KeyCode.LeftShift] = true,
	[Enum.KeyCode.RightShift] = true,
	[Enum.KeyCode.LeftControl] = true,
	[Enum.KeyCode.RightControl] = true,
}

local currentOffset = Vector3.zero
local recoilPitch, recoilYaw = 0, 0 -- degrees
local recoilRecovery = 9
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude

local function playingHero(): (Model?, any)
	local character = LocalPlayer.Character
	local heroName = character and character:GetAttribute("Hero")
	if not character or not heroName or character:GetAttribute("Downed") then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return character, Heroes[heroName]
end

-- True while the shift-lock camera is in control (locked mouse, crosshair aiming).
function CameraController.isLocked(): boolean
	local character = playingHero()
	return character ~= nil and not ClientState.MenuOpen and not ClientState.FreeMouse
end

local function aimRay(): Ray
	local camera = workspace.CurrentCamera
	local viewport = camera.ViewportSize
	if CameraController.isLocked() or ClientState.ADS or not UserInputService.MouseEnabled then
		return camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	end
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

-- The world point under the crosshair (shift lock on or aiming) or under the mouse cursor.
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

-- Turns the character to face a point straight away (at the start of an attack with a free mouse).
function CameraController.faceAim(point: Vector3)
	local character = playingHero()
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not CameraController.isLocked() then
		local direction = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z)
		if direction.Magnitude > 0.01 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
		end
	end
end

-- Gun recoil: kick the view up (and a little sideways) in degrees; it springs back over time.
function CameraController.kick(vertical: number, horizontal: number, recovery: number?)
	recoilPitch += vertical
	recoilYaw += horizontal
	recoilRecovery = recovery or recoilRecovery
end

function CameraController.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and TOGGLE_KEYS[input.KeyCode] and playingHero() then
			ClientState.setFreeMouse(not ClientState.FreeMouse)
		end
	end)

	local wasLocked = false
	local orbitAngle = 0
	local orbiting = false
	RunService:BindToRenderStep("ZombieSiegeCamera", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local character, hero = playingHero()
		local camera = workspace.CurrentCamera
		-- Not deployed yet (or dead): slow orbit over the base behind the deploy screen.
		-- Downed players, and players whose hero is still being set up, keep the normal
		-- camera so they can crawl and see what is hitting them.
		local body = LocalPlayer.Character
		local bodyHumanoid = body and body:FindFirstChildOfClass("Humanoid")
		local deployed = LocalPlayer:GetAttribute("Deployed") == true and bodyHumanoid ~= nil and bodyHumanoid.Health > 0
		if not deployed then
			local center = ReplicatedStorage:FindFirstChild("GameState") and ReplicatedStorage.GameState:GetAttribute("CorePosition")
			local focus = if typeof(center) == "Vector3" then center else Vector3.zero
			orbitAngle += dt * 0.05
			camera.CameraType = Enum.CameraType.Scriptable
			local eye = focus + Vector3.new(math.cos(orbitAngle) * 140, 70, math.sin(orbitAngle) * 140)
			camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus + Vector3.new(0, 8, 0)), math.clamp(dt * 2, 0, 1))
			camera.FieldOfView = DEFAULT_FOV
			orbiting = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
			wasLocked = false
			return
		elseif orbiting or camera.CameraSubject ~= bodyHumanoid then
			orbiting = false
			camera.CameraType = Enum.CameraType.Custom
			camera.CameraSubject = bodyHumanoid
		end
		local locked = CameraController.isLocked()
		local ads = ClientState.ADS and hero ~= nil
		local wantOffset = if ads then ADS_SHOULDER elseif locked then SHOULDER else Vector3.zero
		currentOffset = currentOffset:Lerp(wantOffset, math.clamp(dt * 12, 0, 1))
		local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = currentOffset
		end
		local wantFov = if ads and hero and hero.Primary.AdsFov then hero.Primary.AdsFov else DEFAULT_FOV
		camera.FieldOfView += (wantFov - camera.FieldOfView) * math.clamp(dt * 14, 0, 1)
		-- Slower mouse the more the sights zoom in (about 0.55 for the rifle, 0.27 in the scope).
		UserInputService.MouseDeltaSensitivity = if ads then math.clamp(wantFov / DEFAULT_FOV * 0.85, 0.2, 1) else 1

		if locked or ads then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		elseif wasLocked then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		UserInputService.MouseIconEnabled = not (locked or ads)
		wasLocked = locked or ads

		-- Recoil: rotate the view by the current kick, then let it spring back.
		if math.abs(recoilPitch) > 0.001 or math.abs(recoilYaw) > 0.001 then
			camera.CFrame *= CFrame.Angles(math.rad(recoilPitch), math.rad(recoilYaw), 0)
			local decay = math.exp(-recoilRecovery * dt)
			recoilPitch *= decay
			recoilYaw *= decay
		end
		if not character then
			ClientState.ADS = false
		end
	end)
end

return CameraController
