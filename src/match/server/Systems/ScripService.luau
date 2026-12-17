-- Scrip, the run's money (docs/DESIGN.md "Scrip"). Players carry it as the attribute "Scrip"; bots keep
-- theirs here. Kills, assists, revives and cleared rounds pay; beacons, the evac, supply drops and draft
-- rerolls cost.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local PlayerStats = require(script.Parent.PlayerStats)

local ScripService = {}

local balances: { [any]: number } = {}
local ctx: any

local function isPlayer(owner: any): boolean
	return typeof(owner) == "Instance" and owner:IsA("Player")
end

local function publish(owner: any)
	if isPlayer(owner) then
		owner:SetAttribute("Scrip", math.floor(balances[owner] or 0))
	end
end

function ScripService.get(owner: any): number
	return math.floor(balances[owner] or 0)
end

function ScripService.add(owner: any, amount: number, reason: string?)
	if amount <= 0 or owner == nil then
		return
	end
	balances[owner] = (balances[owner] or 0) + amount
	publish(owner)
	if isPlayer(owner) and reason then
		Remotes.get("Fx"):FireClient(owner, "Scrip", { Amount = math.floor(amount), Reason = reason })
	end
end

function ScripService.spend(owner: any, amount: number): boolean
	amount = math.floor(amount)
	if (balances[owner] or 0) < amount then
		return false
	end
	balances[owner] -= amount
	publish(owner)
	return true
end

-- Pays `amount` from `first` and then from the others (in order) as far as needed. Returns true when the
-- whole amount was paid, and how much each one paid.
function ScripService.pool(first: any, others: { any }, amount: number): (boolean, { [any]: number })
	amount = math.floor(amount)
	local payers = { first }
	for _, owner in others do
		if owner ~= first then
			table.insert(payers, owner)
		end
	end
	local total = 0
	for _, owner in payers do
		total += math.floor(balances[owner] or 0)
	end
	if total < amount then
		return false, {}
	end
	local paid: { [any]: number } = {}
	local left = amount
	for _, owner in payers do
		if left <= 0 then
			break
		end
		local take = math.min(left, math.floor(balances[owner] or 0))
		if take > 0 then
			balances[owner] -= take
			paid[owner] = take
			left -= take
			publish(owner)
		end
	end
	return true, paid
end

function ScripService.reset(owner: any)
	balances[owner] = 0
	publish(owner)
end

function ScripService.remove(owner: any)
	balances[owner] = nil
end

function ScripService.init(context: any)
	ctx = context
	ctx.Infected.Killed.Event:Connect(function(_model, kind, killer, assisters)
		local enemy = ctx.Enemies and ctx.Enemies[kind]
		local value = if enemy and enemy.Scrip then enemy.Scrip else 15
		if enemy and enemy.Boss then
			-- The boss pays its bounty to everyone in the squad, bots included.
			local everyone: { any } = {}
			for _, player in ctx.Squad.players() do
				table.insert(everyone, player)
			end
			for _, bot in ctx.Squad.bots() do
				table.insert(everyone, bot)
			end
			for _, owner in everyone do
				ScripService.add(owner, value * PlayerStats.get(owner, "ScripGain"), "Boss bounty")
			end
			return
		end
		if killer then
			ScripService.add(killer, value * PlayerStats.get(killer, "ScripGain"), nil)
		end
		if typeof(assisters) == "table" then
			for _, player in assisters do
				if player ~= killer then
					ScripService.add(player, value * 0.5 * PlayerStats.get(player, "ScripGain"), nil)
				end
			end
		end
	end)
	ctx.Health.Revived.Event:Connect(function(_character, reviver)
		local owner = reviver and PlayerStats.ownerOf(reviver)
		if owner then
			ScripService.add(owner, ctx.RunConfig.ScripPerRevive, "Revive")
		end
	end)
end

return ScripService
