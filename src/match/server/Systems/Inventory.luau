-- What each squad member carries besides guns: medical items and throwables, as counts. Players get
-- them as attributes "Item_<Id>" (the HUD reads them); bots keep them in a table.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)

local Inventory = {}

local counts: { [any]: { [string]: number } } = {}
local ctx: any

function Inventory.init(context: any)
	ctx = context
end

local function publish(owner: any, id: string)
	if typeof(owner) == "Instance" and owner:IsA("Player") then
		owner:SetAttribute("Item_" .. id, (counts[owner] or {})[id] or 0)
	end
end

function Inventory.count(owner: any, id: string): number
	local c = counts[owner]
	return if c then c[id] or 0 else 0
end

-- The most of an item the owner may carry (throwables grow with the Grenadier upgrade).
function Inventory.capacity(owner: any, id: string): number
	local item = Items.get(id)
	local max = if item and item.Max then item.Max else 99
	if item and item.Kind == "Throwable" and ctx and ctx.Stats then
		max += ctx.Stats.get(owner, "ThrowableCapacity")
	end
	return max
end

-- Adds up to `amount` (capped). Returns how many were added.
function Inventory.add(owner: any, id: string, amount: number): number
	if not Items.get(id) then
		return 0
	end
	local c = counts[owner]
	if not c then
		c = {}
		counts[owner] = c
	end
	local have = c[id] or 0
	local room = math.max(0, Inventory.capacity(owner, id) - have)
	local added = math.min(room, amount)
	c[id] = have + added
	publish(owner, id)
	return added
end

-- Removes one; false if there was none.
function Inventory.take(owner: any, id: string): boolean
	local c = counts[owner]
	if not c or (c[id] or 0) <= 0 then
		return false
	end
	c[id] -= 1
	publish(owner, id)
	return true
end

function Inventory.clear(owner: any)
	local c = counts[owner]
	counts[owner] = {}
	if c then
		for id in c do
			publish(owner, id)
		end
	end
end

function Inventory.remove(owner: any)
	counts[owner] = nil
end

return Inventory
