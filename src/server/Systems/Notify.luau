-- PLACEHOLDER (the Core part replaces this file): toasts and the catch popup.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Shared.Types)

local Notify = {}

function Notify.toast(player: Player, text: string, kind: string?) end

function Notify.catch(player: Player, payload: Types.CatchPayload) end

return Notify
