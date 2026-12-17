-- While you're dead (or waiting to spawn) the camera follows a living teammate from behind; click to
-- switch who you watch. Also keeps revive prompts meant for other teammates hidden on this client.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local Spectate = {}

local index = 1
local orbit = 0

local function candidates(): { Model }
	local out = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if player ~= LocalPlayer and character and humanoid and humanoid.Health > 0 then
			table.insert(out, character)
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		for _, bot in bots:GetChildren() do
			local humanoid = bot:FindFirstChildOfClass("Humanoid")
			if bot:IsA("Model") and humanoid and humanoid.Health > 0 then
				table.insert(out, bot)
			end
		end
	end
	return out
end

local function iAmAlive(): boolean
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character ~= nil and humanoid ~= nil and humanoid.Health > 0 and not character:GetAttribute("Dead")
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if iAmAlive() then
		ClientState.Spectating = nil
		return
	end
	local list = candidates()
	local phase = GameState:GetAttribute("Phase")
	if #list == 0 then
		ClientState.Spectating = nil
		-- Nobody to watch: a slow look over the beacon (or the map's centre).
		local focus = GameState:GetAttribute("BeaconPos")
		local center = if typeof(focus) == "Vector3" then focus else Vector3.new(0, 10, 0)
		orbit += dt * 0.08
		camera.CameraType = Enum.CameraType.Scriptable
		local eye = center + Vector3.new(math.cos(orbit) * 90, 55, math.sin(orbit) * 90)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, center), math.clamp(dt * 2, 0, 1))
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		return
	end
	index = ((index - 1) % #list) + 1
	local target = list[index]
	ClientState.Spectating = target
	local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local behind = root.CFrame * CFrame.new(1.8, 3.2, 9)
	camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(behind.Position, root.Position + root.CFrame.LookVector * 20 + Vector3.new(0, 2, 0)), math.clamp(dt * 6, 0, 1))
	camera.FieldOfView = 70
	if phase ~= "Results" then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function Spectate.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or iAmAlive() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR1 then
			index += 1
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL1 then
			index -= 1
		end
	end)
	-- Revive prompts are per teammate: only show the one meant for you. The server switches a prompt off
	-- and on again to cancel a hold, which would show it again here, so keep it off.
	local function filter(inst: Instance)
		if inst:IsA("ProximityPrompt") and inst:GetAttribute("RevivePrompt") then
			local forUser = inst:GetAttribute("For")
			if forUser ~= nil and forUser ~= LocalPlayer.UserId then
				inst.Enabled = false
				inst:GetPropertyChangedSignal("Enabled"):Connect(function()
					if inst.Enabled then
						inst.Enabled = false
					end
				end)
			end
		end
	end
	workspace.DescendantAdded:Connect(filter)
	for _, inst in workspace:GetDescendants() do
		filter(inst)
	end
	RunService:BindToRenderStep("SiegeSpectate", Enum.RenderPriority.Camera.Value + 3, step)
end

return Spectate
