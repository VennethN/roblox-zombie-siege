-- Rechargeable energy shields for players and bots. Damage hits the shield first; after a few seconds
-- without damage it recharges. Values live in "Shield" / "MaxShield" attributes on the player or bot model.
local RunService = game:GetService("RunService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Game)
local GameState = require(script.Parent.GameState)

local Shields = {}

type Entry = { Holder: Instance, LastHit: number }
local entries: { [any]: Entry } = {}

function Shields.setup(holder: Instance, key: any, max: number?)
	local maximum = max or 0
	holder:SetAttribute("MaxShield", maximum)
	holder:SetAttribute("Shield", maximum)
	entries[key] = { Holder = holder, LastHit = 0 }
end

function Shields.remove(key: any)
	entries[key] = nil
end

-- Takes `amount` damage on the shield and returns what is left over for health.
function Shields.absorb(key: any, amount: number): number
	local entry = entries[key]
	if not entry or entry.Holder.Parent == nil then
		return amount
	end
	entry.LastHit = GameState.now()
	local shield = entry.Holder:GetAttribute("Shield") or 0
	if shield <= 0 then
		return amount
	end
	local absorbed = math.min(shield, amount)
	entry.Holder:SetAttribute("Shield", shield - absorbed)
	return amount - absorbed
end

function Shields.refill(key: any)
	local entry = entries[key]
	if entry then
		entry.Holder:SetAttribute("Shield", entry.Holder:GetAttribute("MaxShield") or 0)
	end
end

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 then
		return
	end
	local step = accumulator
	accumulator = 0
	local t = GameState.now()
	for key, entry in entries do
		if entry.Holder.Parent == nil then
			entries[key] = nil
		elseif t - entry.LastHit >= Config.Shield.RegenDelay then
			local shield = entry.Holder:GetAttribute("Shield") or 0
			local max = entry.Holder:GetAttribute("MaxShield") or 0
			if shield < max then
				entry.Holder:SetAttribute("Shield", math.min(max, shield + Config.Shield.RegenPerSecond * step))
			end
		end
	end
end)

return Shields
