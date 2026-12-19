-- PLACEHOLDER (the Core part replaces this file): coins.
local Wallet = {}

function Wallet.balance(player: Player): number
	return 0
end

function Wallet.add(player: Player, amount: number, reason: string, quiet: boolean?) end

function Wallet.spend(player: Player, amount: number, reason: string): boolean
	return false
end

return Wallet
