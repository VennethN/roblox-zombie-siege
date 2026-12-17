-- Small shared state between client controllers.
local ClientState = {}

ClientState.MenuOpen = false -- a menu that needs the mouse is open
ClientState.ADS = false -- aiming down sights
ClientState.AdsAlpha = 0 -- 0 hip … 1 fully aimed (eased)
ClientState.Sprinting = false
ClientState.Crouching = false
ClientState.Sliding = false
ClientState.Firing = false -- trigger held
ClientState.Blocking = false
ClientState.Slot = 1 -- equipped slot (1 primary, 2 sidearm, 3 melee, 4 medical, 5 throwable)
ClientState.Reloading = false
ClientState.Stamina = 100
ClientState.MaxStamina = 100
ClientState.HoldBreath = false
ClientState.Spectating = nil :: Model?
ClientState.Scope = false -- the equipped weapon has a scope (it aims in first person even in third person)
ClientState.ThirdPerson = false -- the camera is behind you (no arms or weapon in front of it)
ClientState.FreeMouse = false -- third person with shift lock off: you aim with the mouse cursor
ClientState.AimPitch = 0 -- your camera's pitch (radians), for your own character's upper body
ClientState.Draw = 0 -- the bow's draw, 0-1 (the HUD's draw meter)
ClientState.Charge = 0 -- the staff's heavy bolt charging, 0-1
ClientState.Mana = nil :: number? -- the staff's mana as this client predicts it (nil without a staff)
ClientState.ManaMax = nil :: number?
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

function ClientState.isMenuOpen(name: string): boolean
	return openMenus[name] == true
end

function ClientState.serverNow(): number
	return workspace:GetServerTimeNow()
end

return ClientState
