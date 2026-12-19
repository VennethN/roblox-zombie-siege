-- The client's copy of what the server knows about you: your saved profile (sent whole by the "Profile"
-- remote after it loads and after each change) and your restaurant's current orders ("Orders"). Controllers
-- read it and listen to its signals; nothing here talks back to the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))
local Economy = require(Shared.Config.Economy)
local PantryMath = require(Shared:WaitForChild("PantryMath"))

local State = {}

State.Player = Players.LocalPlayer
State.Profile = nil :: Types.Profile?
State.Orders = {} :: { Types.Order }
State.Carrying = nil :: Types.Dish? -- the dish in your hands (set by the kitchen controller)

State.ProfileChanged = Signal.new() -- (profile: Types.Profile, previous: Types.Profile?)
State.OrdersChanged = Signal.new() -- (orders: { Types.Order })
State.CarryingChanged = Signal.new() -- (dish: Types.Dish?)
State.Loaded = Signal.new() -- () once, when the first profile arrives

local started = false
local loaded = false

function State.start()
	if started then
		return
	end
	started = true
	Remotes.get("Profile").OnClientEvent:Connect(function(profile)
		if typeof(profile) ~= "table" then
			return
		end
		local previous = State.Profile
		State.Profile = profile
		State.ProfileChanged:Fire(profile, previous)
		if not loaded then
			loaded = true
			State.Loaded:Fire()
		end
	end)
	Remotes.get("Orders").OnClientEvent:Connect(function(orders)
		if typeof(orders) ~= "table" then
			return
		end
		State.Orders = orders
		State.OrdersChanged:Fire(orders)
	end)
end

-- Waits (yields) until the profile has arrived; returns it (nil after `timeout` seconds).
function State.waitForProfile(timeout: number?): Types.Profile?
	local deadline = os.clock() + (timeout or 30)
	while not State.Profile and os.clock() < deadline do
		task.wait(0.1)
	end
	return State.Profile
end

function State.isLoaded(): boolean
	return loaded
end

function State.setCarrying(dish: Types.Dish?)
	State.Carrying = dish
	State.CarryingChanged:Fire(dish)
end

function State.coins(): number
	return if State.Profile then State.Profile.Coins else 0
end

function State.stars(): number
	return if State.Profile then Economy.stars(State.Profile.XP) else 0
end

function State.count(itemId: string): number
	return if State.Profile then PantryMath.count(State.Profile.Pantry, itemId) else 0
end

function State.canMake(recipeId: string): boolean
	return if State.Profile then PantryMath.canMake(State.Profile.Pantry, recipeId) else false
end

function State.knows(recipeId: string): boolean
	return State.Profile ~= nil and State.Profile.Recipes[recipeId] == true
end

-- The server's clock (for order deadlines).
function State.now(): number
	return Workspace:GetServerTimeNow()
end

return State
