-- Offline check of a built place file: every server system and client controller that the start-up
-- scripts list exists as a ModuleScript where Main expects it, the shared modules and configs are there,
-- no folder holds two children with the same name (Roblox would pick one at random), and no script text
-- uses an uploaded asset id or a deprecated global. Build first, then run from the repository root:
--   rojo build default.project.json -o build/WildTable.rbxl
--   lune run tests/validate_place.luau build/WildTable.rbxl
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local path = process.args[1] or "build/WildTable.rbxl"
if not fs.isFile(path) then
	print("No place file at " .. path .. " (build it with rojo first)")
	process.exit(1)
end
local game = roblox.deserializePlace(fs.readFile(path))

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

local function child(parent: any, name: string): any
	return parent and parent:FindFirstChild(name)
end

local function orderOf(source: string): { string }
	local block = string.match(source, "local ORDER = (%b{})")
	local names = {}
	for name in string.gmatch(block or "", '"([%w_]+)"') do
		table.insert(names, name)
	end
	return names
end

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

-- Server
local server = child(ServerScriptService, "Server")
check(server, "ServerScriptService.Server is missing")
local main = child(server, "Main")
check(main and main.ClassName == "Script", "Server.Main is not a Script")
local systems = child(server, "Systems")
check(systems, "Server.Systems is missing")
check(child(child(server, "World"), "World"), "Server.World.World is missing")
if main and systems then
	local order = orderOf(main.Source)
	check(#order >= 10, "couldn't read the server ORDER list")
	for _, name in order do
		local module = child(systems, name)
		check(module and module.ClassName == "ModuleScript", "server system " .. name .. " is missing")
	end
end

-- Client
local client = child(child(StarterPlayer, "StarterPlayerScripts"), "Client")
check(client, "StarterPlayerScripts.Client is missing")
local clientMain = child(client, "Main")
check(clientMain and clientMain.ClassName == "LocalScript", "Client.Main is not a LocalScript")
check(child(client, "State"), "Client.State is missing")
local controllers = child(client, "Controllers")
if clientMain and controllers then
	local order = orderOf(clientMain.Source)
	check(#order >= 10, "couldn't read the client ORDER list")
	for _, name in order do
		local module = child(controllers, name)
		check(module and module.ClassName == "ModuleScript", "client controller " .. name .. " is missing")
	end
end

-- Shared
local shared = child(ReplicatedStorage, "Shared")
check(shared, "ReplicatedStorage.Shared is missing")
for _, name in { "Types", "Remotes", "Signal", "Util", "Quality", "PantryMath" } do
	check(child(shared, name), "Shared." .. name .. " is missing")
end
for _, name in { "Items", "Recipes", "Stations", "Zones", "Animals", "Crops", "Tools", "Upgrades", "Customers", "Economy", "Goals", "Shops" } do
	check(child(child(shared, "Config"), name), "Shared.Config." .. name .. " is missing")
end
check(child(child(shared, "UI"), "Kit") and child(child(shared, "UI"), "Theme"), "Shared.UI.Kit or Theme is missing")

-- Every script: unique sibling names, no uploaded asset ids, no deprecated globals
local scripts = 0
local function walk(instance: any)
	local names = {}
	for _, kid in instance:GetChildren() do
		if names[kid.Name] then
			table.insert(failures, string.format("%s has two children named %s", instance:GetFullName(), kid.Name))
		end
		names[kid.Name] = true
		if kid.ClassName == "Script" or kid.ClassName == "LocalScript" or kid.ClassName == "ModuleScript" then
			scripts += 1
			local source = kid.Source
			check(not string.find(source, "rbxassetid://", 1, true), kid:GetFullName() .. " uses an uploaded asset id")
			for _, bad in { "%f[%w_]wait%(", "%f[%w_]spawn%(", "%f[%w_]delay%(" } do
				-- task.wait / task.spawn / task.delay are fine: only bare calls are flagged
				for position in string.gmatch(source, "()" .. bad) do
					local before = string.sub(source, math.max(1, position - 5), position - 1)
					if not string.find(before, "task%.$") and not string.find(before, "[%.:]$") then
						table.insert(failures, kid:GetFullName() .. " calls a deprecated global (" .. string.gsub(bad, "%%[%w%[%]_]+", "") .. ")")
						break
					end
				end
			end
		end
		walk(kid)
	end
end
for _, service in { ServerScriptService, ReplicatedStorage, StarterPlayer } do
	walk(service)
end

if #failures > 0 then
	print(string.format("%d problem(s):", #failures))
	for _, message in failures do
		print("  - " .. message)
	end
	process.exit(1)
end
print(string.format("Place checks passed: %d scripts", scripts))
