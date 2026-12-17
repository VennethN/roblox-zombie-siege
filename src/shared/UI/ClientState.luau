-- Small shared state between client controllers.
local ClientState = {}

ClientState.MenuOpen = false -- a menu that needs the mouse is open
ClientState.FreeMouse = false -- the player turned shift lock off (Shift or Ctrl)
ClientState.Attacking = false -- the attack button is held
ClientState.ADS = false -- aiming down sights (gun heroes; the Marksman's scope, the Juggernaut's brace)
ClientState.Sprinting = false -- sprinting
ClientState.Spinning = false -- the Juggernaut's barrels are spinning
-- Fires { Kill: boolean, Headshot: boolean } when one of your hits lands (the HUD shows a hit marker).
ClientState.HitMarker = Instance.new("BindableEvent")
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
