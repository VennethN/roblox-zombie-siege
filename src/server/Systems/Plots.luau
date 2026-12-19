-- PLACEHOLDER (the Core part replaces this file): restaurant lots.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)
local Handles = require(ServerScriptService.Server.World.Handles)

local Plots = {}

Plots.Assigned = Signal.new() -- (player: Player, plot: Handles.PlotHandles)
Plots.Released = Signal.new() -- (player: Player, plot: Handles.PlotHandles)

function Plots.of(player: Player): Handles.PlotHandles?
	return nil
end

function Plots.ownerOf(index: number): Player?
	return nil
end

function Plots.refresh(player: Player) end

function Plots.tables(player: Player): number
	return 0
end

function Plots.beds(player: Player): number
	return 0
end

function Plots.hasStation(player: Player, stationId: string): boolean
	return false
end

function Plots.ambiance(player: Player): number
	return 0
end

function Plots.inKitchen(player: Player): boolean
	return false
end

return Plots
