-- Client entry point.
local Controllers = script.Parent:WaitForChild("Controllers")

local order = {
	"AnimationController",
	"EffectsController",
	"AudioController",
	"CameraController",
	"MovementController",
	"HUD",
	"HeroSelect",
	"BuildMenu",
	"CardPicker",
	"InputController",
}

for _, name in order do
	local module = require(Controllers:WaitForChild(name)) :: any
	local ok, err = pcall(module.init)
	if not ok then
		warn(string.format("[Client] %s failed to start: %s", name, tostring(err)))
	end
end
