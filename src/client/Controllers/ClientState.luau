-- Small shared state between client controllers.
local ClientState = {}

ClientState.MenuOpen = false -- a menu that needs the mouse is open
ClientState.FreeMouse = false -- the player toggled the mouse free (Left Ctrl)
ClientState.Changed = Instance.new("BindableEvent")

local openMenus: { [string]: boolean } = {}

function ClientState.setMenu(name: string, open: boolean)
	openMenus[name] = open or nil
	local any = next(openMenus) ~= nil
	if any ~= ClientState.MenuOpen then
		ClientState.MenuOpen = any
		ClientState.Changed:Fire()
	end
end

function ClientState.setFreeMouse(free: boolean)
	ClientState.FreeMouse = free
	ClientState.Changed:Fire()
end

function ClientState.serverNow(): number
	return workspace:GetServerTimeNow()
end

return ClientState
