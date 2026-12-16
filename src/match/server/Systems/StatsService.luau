-- Card-driven stats for players and bots. An "actor key" is a Player or a bot entry.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Config.Cards)

local StatsService = {}

local ctx: any
local stats: { [any]: { [string]: number } } = {}
local owned: { [any]: { string } } = {}
local selfRevivesUsed: { [any]: number } = {}

-- Stats the client needs for its own timers and HUD.
local PUBLISHED = { "AttackSpeed", "Cooldown", "MeleeReach", "MagSize", "ReloadSpeed", "MaxHealth", "Damage", "DefenderCost" }

local function publish(key: any)
	if typeof(key) == "Instance" and key:IsA("Player") then
		for _, name in PUBLISHED do
			key:SetAttribute("Stat_" .. name, StatsService.get(key, name))
		end
		key:SetAttribute("Cards", table.concat(owned[key] or {}, ","))
	end
end

function StatsService.get(key: any, name: string): number
	local values = stats[key]
	local value = if values and values[name] ~= nil then values[name] else (Cards.Stats[name] or 0)
	local floor = Cards.Floors[name]
	if floor then
		value = math.max(floor, value)
	end
	return value
end

function StatsService.cardsOf(key: any): { string }
	return owned[key] or {}
end

function StatsService.addCard(key: any, card: Cards.Card)
	local values = stats[key]
	if not values then
		values = {}
		stats[key] = values
	end
	for _, effect in card.Effects do
		if effect.Stat and effect.Add then
			local current = if values[effect.Stat] ~= nil then values[effect.Stat] else (Cards.Stats[effect.Stat] or 0)
			values[effect.Stat] = current + effect.Add
		end
	end
	local list = owned[key] or {}
	table.insert(list, card.Id)
	owned[key] = list
	publish(key)
end

function StatsService.reset(key: any)
	stats[key] = nil
	owned[key] = nil
	selfRevivesUsed[key] = nil
	publish(key)
end

function StatsService.resetAll()
	for key in table.clone(stats) do
		StatsService.reset(key)
	end
	for _, player in Players:GetPlayers() do
		StatsService.reset(player)
	end
end

-- Second Wind: returns true (and uses one) if the actor may get back up on their own this wave.
function StatsService.useSelfRevive(key: any): boolean
	local used = selfRevivesUsed[key] or 0
	if used < StatsService.get(key, "SelfRevive") then
		selfRevivesUsed[key] = used + 1
		return true
	end
	return false
end

function StatsService.resetWave()
	table.clear(selfRevivesUsed)
end

function StatsService.init(context)
	ctx = context
	Players.PlayerAdded:Connect(publish)
	Players.PlayerRemoving:Connect(function(player)
		stats[player] = nil
		owned[player] = nil
		selfRevivesUsed[player] = nil
	end)
	-- Regeneration.
	task.spawn(function()
		while true do
			task.wait(1)
			for key, values in stats do
				local regen = values.Regen
				if regen and regen > 0 then
					if typeof(key) == "Instance" then
						if key.Parent then
							ctx.Players.heal(key, regen)
						end
					else
						ctx.Bots.heal(key, regen)
					end
				end
			end
		end
	end)
end

return StatsService
