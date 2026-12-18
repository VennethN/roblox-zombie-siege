-- Client entry point for the match place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent:WaitForChild("Controllers")
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local order = {
	"AnimationController",
	"EffectsController",
	"AudioController",
	"FPSCamera",
	"ViewModel",
	"MovementController",
	"WeaponController",
	"CombatFx",
	"HUD",
	"Menus",
	"StoryUI",
	"ClassPicker",
	"Spectate",
	"InfectedFx",
	"WeatherFx",
	"Objective",
}

local modules: { [string]: any } = {}
for _, name in order do
	local instance = Controllers:FindFirstChild(name) or Controllers:WaitForChild(name, 5)
	if not instance then
		warn(string.format("[Client] %s is missing", name))
		continue
	end
	local ok, module = pcall(require, instance)
	if not ok then
		warn(string.format("[Client] %s failed to load: %s", name, tostring(module)))
		continue
	end
	modules[name] = module
	local started, err = pcall(module.init)
	if not started then
		warn(string.format("[Client] %s failed to start: %s", name, tostring(err)))
	end
end

-- Wire the camera, view model and effects together.
local camera, viewModel, effects = modules.FPSCamera, modules.ViewModel, modules.EffectsController
if camera and viewModel then
	camera.setUpdater(viewModel.update)
	camera.setHider(viewModel.hide)
end
if camera and effects then
	effects.onShake(camera.shake)
	Remotes.get("Flinch").OnClientEvent:Connect(function(strength)
		if typeof(strength) == "number" then
			camera.flinch(math.clamp(strength, 0, 1))
		end
	end)
end
