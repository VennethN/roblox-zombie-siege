-- Checks the built lobby place contains what the lobby needs. Run from the repository root:
--   rojo build lobby.project.json -o lobby.rbxl && lune run tests/validate_lobby.luau lobby.rbxl
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local path = process.args[1]
if not path or not fs.isFile(path) then
	print("usage: lune run tests/validate_lobby.luau <lobby.rbxl>")
	process.exit(2)
end

local game = roblox.deserializePlace(fs.readFile(path))
local failures = 0
local function check(condition: boolean, message: string)
	if not condition then
		failures += 1
		print("FAIL " .. message)
	end
end
local function find(names: { string }): any
	local current = game
	for _, name in names do
		current = current and current:FindFirstChild(name)
	end
	return current
end

check(find({ "ServerScriptService", "Server", "Main" }) ~= nil, "no lobby server Main script")
for _, name in { "LobbyMap", "SquadService", "Mannequins" } do
	check(find({ "ServerScriptService", "Server", "Systems", name }) ~= nil, "no Systems." .. name)
end
for _, name in { "AssetLoader", "NpcFactory" } do
	check(find({ "ServerScriptService", "MatchModules", name }) ~= nil, "MatchModules." .. name .. " is not mapped")
end
check(find({ "StarterPlayer", "StarterPlayerScripts", "Client", "Main" }) ~= nil, "no lobby client Main script")
check(find({ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "LobbyUI" }) ~= nil, "no LobbyUI")
for _, name in { "MatchLaunch", "Remotes", "AnimLibrary" } do
	check(find({ "ReplicatedStorage", "Shared", name }) ~= nil, "no Shared." .. name)
end
check(find({ "ReplicatedStorage", "Shared", "Config", "Places" }) ~= nil, "no Config.Places")
check(find({ "ReplicatedStorage", "Shared", "UI", "ClassCards" }) ~= nil, "no UI.ClassCards")
for _, name in { "Classes", "Campaigns", "Difficulties", "Weapons" } do
	check(find({ "ReplicatedStorage", "Shared", "Config", name }) ~= nil, "no Config." .. name)
end
check(find({ "ServerScriptService", "MatchModules", "DataService" }) ~= nil, "MatchModules.DataService is not mapped")
check(game:GetService("StarterPlayer").GameSettingsAvatar == roblox.Enum.GameAvatarType.R15, "lobby is not set to R15 avatars")
-- The lobby must not run the match game loop.
check(find({ "ServerScriptService", "Server", "Systems", "GameLoop" }) == nil, "lobby contains the match GameLoop")

print(string.format("checked lobby place %s: %d failures", path, failures))
if failures > 0 then
	process.exit(1)
end
