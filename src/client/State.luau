-- The client's copy of what the server knows about you: your saved profile ("Profile"), your diner's open
-- tickets ("Tickets") and its day ("Day"). Controllers read it and listen to its signals; nothing here talks
-- back to the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))
local Economy = require(Shared.Config.Economy)
local Menu = require(Shared.Config.Menu)
local Upgrades = require(Shared.Config.Upgrades)

local State = {}

State.Player = Players.LocalPlayer
State.Profile = nil :: Types.Profile?
State.Tickets = {} :: { Types.Ticket }
State.Day = nil :: Types.DayState?

State.ProfileChanged = Signal.new() -- (profile: Types.Profile, previous: Types.Profile?)
State.TicketsChanged = Signal.new() -- (tickets: { Types.Ticket })
State.DayChanged = Signal.new() -- (day: Types.DayState)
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
	Remotes.get("Tickets").OnClientEvent:Connect(function(tickets)
		if typeof(tickets) ~= "table" then
			return
		end
		State.Tickets = tickets
		State.TicketsChanged:Fire(tickets)
	end)
	Remotes.get("Day").OnClientEvent:Connect(function(day)
		if typeof(day) ~= "table" then
			return
		end
		State.Day = day
		State.DayChanged:Fire(day)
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

function State.coins(): number
	return if State.Profile then State.Profile.Coins else 0
end

function State.rank(): number
	return if State.Profile then Economy.rank(State.Profile.XP) else 1
end

-- Whether your diner owns an upgrade (Config.Upgrades id).
function State.owns(upgradeId: string): boolean
	return State.Profile ~= nil and State.Profile.Upgrades[upgradeId] == true
end

-- Menu items unlocked at your rank.
function State.unlocked(): { [string]: boolean }
	return Menu.unlocked(State.rank())
end

function State.grillSlots(): number
	return Upgrades.grillSlots(if State.Profile then State.Profile.Upgrades else {})
end

function State.baskets(): number
	return Upgrades.baskets(if State.Profile then State.Profile.Upgrades else {})
end

function State.ticket(id: number?): Types.Ticket?
	if not id then
		return nil
	end
	for _, ticket in State.Tickets do
		if ticket.Id == id then
			return ticket
		end
	end
	return nil
end

-- Your diner's Model (workspace.World.Diners["Diner" .. your Plot attribute]), or nil.
function State.diner(): Model?
	local index = State.Player:GetAttribute("Plot")
	local world = Workspace:FindFirstChild("World")
	local diners = world and world:FindFirstChild("Diners")
	local diner = if typeof(index) == "number" and diners then diners:FindFirstChild("Diner" .. index) else nil
	return if diner and diner:IsA("Model") then diner else nil
end

-- The server's clock (the same one timing actions are measured on).
function State.now(): number
	return Workspace:GetServerTimeNow()
end

return State
