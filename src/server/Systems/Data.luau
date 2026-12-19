-- PLACEHOLDER (the Core part replaces this file): saved profiles. Signatures are fixed by docs/CONTRACT.md,
-- "Server systems: Core".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Signal = require(Shared.Signal)
local Types = require(Shared.Types)

local Data = {}

Data.Loaded = Signal.new() -- (player: Player, profile: Types.Profile)
Data.Releasing = Signal.new() -- (player: Player, profile: Types.Profile)

function Data.get(player: Player): Types.Profile?
	return nil
end

function Data.waitFor(player: Player, timeout: number?): Types.Profile?
	return nil
end

function Data.changed(player: Player) end

return Data
