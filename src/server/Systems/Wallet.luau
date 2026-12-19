--!strict
-- Coins (docs/CONTRACT.md, "Core APIs": Wallet). Coins are whole numbers kept in the profile. Adding toasts
-- "+N 🪙" (unless quiet) and counts the coins in the "Earned" stat, except goal rewards and refunds (reasons
-- "Goal" and "Refund"), which aren't takings from the diner. Progression comes after Wallet in the start
-- order, so Wallet reaches it through ctx.Systems when coins arrive instead of requiring it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Util = require(Shared.Util)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)

local Wallet = {}

local MAX_COINS = 1e12
local NOT_EARNED: { [string]: boolean } = { Goal = true, Refund = true }

local systems: { [string]: any } = {}

-- A whole, finite amount of coins, or nil.
local function amountOf(value: any): number?
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return math.floor(value + 0.5)
end

-- The player's coins (0 for a player who isn't loaded).
function Wallet.balance(player: Player): number
	local profile = Data.get(player)
	return if profile then profile.Coins else 0
end

-- Adds coins. `reason` says where they came from ("Tip", "Wage", "Goal", ...); `quiet` skips the "+N" toast.
function Wallet.add(player: Player, amount: number, reason: string, quiet: boolean?)
	local profile = Data.get(player)
	local coins = amountOf(amount)
	if not profile or not coins or coins <= 0 then
		return
	end
	profile.Coins = math.min(profile.Coins + coins, MAX_COINS)
	Data.changed(player)
	if not quiet then
		Notify.toast(player, "+" .. Util.commas(coins) .. " 🪙", "money")
	end
	if not (typeof(reason) == "string" and NOT_EARNED[reason]) then
		local Progression = systems.Progression
		if Progression then
			Progression.bump(player, "Earned", coins)
		end
	end
end

-- Takes coins if the player has enough: true and spent, or false and nothing spent.
function Wallet.spend(player: Player, amount: number, reason: string): boolean
	local profile = Data.get(player)
	local coins = amountOf(amount)
	if not profile or not coins or coins < 0 then
		return false
	end
	if profile.Coins < coins then
		return false
	end
	if coins > 0 then
		profile.Coins -= coins
		Data.changed(player)
	end
	return true
end

function Wallet.init(ctx: { Systems: { [string]: any } })
	systems = ctx.Systems
end

return Wallet
