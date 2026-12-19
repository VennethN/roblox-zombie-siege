-- Client entry point. Starts State (the mirror of your profile), then every controller in a fixed order:
-- each may have init() and start(). A missing controller is skipped with a warning.
local Client = script.Parent
local Controllers = Client:WaitForChild("Controllers")

local State = require(Client:WaitForChild("State"))
State.start()

local ORDER = {
	-- core interface (docs/CONTRACT.md: Core)
	"Toasts",
	"HUD",
	"GoalsUI",
	"ShopUI",
	"CustomerBook",
	-- stations: the shared frame first
	"StationUI",
	"GrillController",
	"FryerController",
	"BuildController",
	"DrinksController",
	-- customers, the register, serving and the day
	"ServiceUI",
	-- the street
	"Ambience",
}

local loaded = {}
for _, name in ORDER do
	local file = Controllers:FindFirstChild(name) or Controllers:WaitForChild(name, 3)
	if not file then
		warn("[Client] controller " .. name .. " is missing; skipped")
		continue
	end
	local ok, module = pcall(require, file)
	if not ok then
		warn("[Client] controller " .. name .. " failed to load: " .. tostring(module))
		continue
	end
	table.insert(loaded, { Name = name, Module = module })
end

for _, phase in { "init", "start" } do
	for _, entry in loaded do
		local fn = typeof(entry.Module) == "table" and entry.Module[phase]
		if typeof(fn) == "function" then
			local ok, err = pcall(fn)
			if not ok then
				warn(string.format("[Client] %s.%s failed: %s", entry.Name, phase, tostring(err)))
			end
		end
	end
end
