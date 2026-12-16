-- Lobby client entry point.
local Controllers = script.Parent:WaitForChild("Controllers")

local LobbyUI = require(Controllers:WaitForChild("LobbyUI") :: ModuleScript)
local ok, err = pcall(LobbyUI.init)
if not ok then
	warn("[Lobby] UI failed to start: " .. tostring(err))
end
