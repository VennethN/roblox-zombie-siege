-- PLACEHOLDER (the Service part replaces this file): the diner's open tickets on the server. Signatures are
-- fixed by docs/CONTRACT.md, "Tickets".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)
local Orders = require(ReplicatedStorage.Shared.Orders)

local Tickets = {}

export type Part = "Grill" | "Fryer" | "Build" | "Drinks"
export type ServerTicket = {
	Id: number,
	Name: string,
	Kind: string,
	Regular: string?,
	Order: Orders.Order,
	ArrivedAt: number,
	TakenAt: number,
	Parts: { [string]: { Result: any, Score: number } },
	State: "Waiting" | "Ready" | "Served",
}

Tickets.Changed = Signal.new() -- (player: Player)

function Tickets.get(player: Player, id: number): ServerTicket?
	return nil
end

function Tickets.list(player: Player): { ServerTicket }
	return {}
end

function Tickets.needs(player: Player, id: number, part: Part): boolean
	return false
end

function Tickets.setPart(player: Player, id: number, part: Part, result: any, score: number, model: Model?): boolean
	return false
end

return Tickets
