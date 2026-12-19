--!strict
-- Toasts for players (docs/CONTRACT.md, "Core APIs": Notify): short messages sent with the "Notify" remote
-- and shown bottom right by Controllers/Toasts. The kind sets the colour: "info" (the default), "good",
-- "bad", "money" or "rank" (bigger, for rank-ups). Anything sent to a player who has left, or to something
-- that isn't a player, is quietly dropped. Notify.others (beyond the contract) tells everyone else.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)

local Notify = {}

local KINDS = { info = true, good = true, bad = true, money = true, rank = true }
local MAX_LENGTH = 600 -- characters a toast may carry (a rank-up that jumps several ranks lists a lot)

local notifyRemote = Remotes.get("Notify")

local function isPlayer(value: any): boolean
	if typeof(value) ~= "Instance" then
		return false
	end
	local instance = value :: Instance
	return instance:IsA("Player") and instance.Parent == Players
end

local function clip(text: any): string
	local message = if typeof(text) == "string" then text else tostring(text)
	local length = utf8.len(message)
	if length and length > MAX_LENGTH then
		local cut = utf8.offset(message, MAX_LENGTH)
		if cut then
			message = string.sub(message, 1, cut - 1) .. "…"
		end
	elseif not length then
		message = "…" -- not valid UTF-8: nothing sensible to show
	end
	return message
end

-- A toast for one player. `kind`: "info" (default), "good", "bad", "money" or "rank".
function Notify.toast(player: Player, text: string, kind: string?)
	if not isPlayer(player) then
		return
	end
	notifyRemote:FireClient(player, clip(text), if kind and KINDS[kind] then kind else "info")
end

-- A toast for every player in the server except `except` (e.g. "Ada's Diner reached rank 5!").
function Notify.others(except: Player?, text: string, kind: string?)
	for _, player in Players:GetPlayers() do
		if player ~= except then
			Notify.toast(player, text, kind)
		end
	end
end

return Notify
