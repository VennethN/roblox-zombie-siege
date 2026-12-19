-- Server entry point. Builds the street and its diners, then starts every system in a fixed order: each system module
-- may have init(ctx) (set up; may use systems earlier in the list) and start() (connect players, begin
-- loops). A system file that is missing is skipped with a warning, so a partial build still runs.
--
-- Order matters: lower systems never require higher ones (docs/CONTRACT.md, "Server systems").
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")

local ORDER = {
	-- core (docs/CONTRACT.md: Core)
	"Data",
	"Notify",
	"Wallet",
	"Progression",
	"Goals",
	"Plots",
	"Shop",
	-- tickets and stations
	"Tickets",
	"Stations",
	"Grill",
	"Fryer",
	"Build",
	"Drinks",
	-- customers and the day
	"Service",
}

local World = require(Server:WaitForChild("World"):WaitForChild("World"))
local okWorld, world = pcall(World.build)
if not okWorld then
	warn("[Main] the world failed to build: " .. tostring(world))
	world = nil
end

local ctx = { World = world, Systems = {} :: { [string]: any } }
local loaded: { { Name: string, Module: any } } = {}
for _, name in ORDER do
	local file = Systems:FindFirstChild(name)
	if not file then
		warn("[Main] system " .. name .. " is missing; skipped")
		continue
	end
	local ok, module = pcall(require, file)
	if not ok then
		warn("[Main] system " .. name .. " failed to load: " .. tostring(module))
		continue
	end
	ctx.Systems[name] = module
	table.insert(loaded, { Name = name, Module = module })
end

for _, entry in loaded do
	if typeof(entry.Module) == "table" and typeof(entry.Module.init) == "function" then
		local ok, err = pcall(entry.Module.init, ctx)
		if not ok then
			warn("[Main] " .. entry.Name .. ".init failed: " .. tostring(err))
		end
	end
end
for _, entry in loaded do
	if typeof(entry.Module) == "table" and typeof(entry.Module.start) == "function" then
		local ok, err = pcall(entry.Module.start)
		if not ok then
			warn("[Main] " .. entry.Name .. ".start failed: " .. tostring(err))
		end
	end
end

workspace:SetAttribute("ServerReady", true)
