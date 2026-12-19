--!strict
-- The upgrade shop (docs/CONTRACT.md, "Core APIs": Shop; the upgrades are Config.Upgrades). Purchases come
-- through the "Shop" remote as ("Buy", { Id = upgradeId }) from anywhere (the HUD's Shop button opens the
-- shop on the client). Each is checked in turn: the rank the upgrade needs, the upgrade it Requires, that
-- it isn't owned yet, and the coins (Wallet.spend). Then it goes into the profile, the diner shows it
-- (Plots.refresh), "UpgradesBought" is bumped and a toast says what it does. Every refusal is toasted too.
-- The supply store's counter on the street (WorldHandles.ShopCounter, if the world has one) gets a prompt
-- that opens the shop on the player's screen (the "OpenShop" remote).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local Upgrades = require(Shared.Config.Upgrades)
local Util = require(Shared.Util)
local Handles = require(script.Parent.Parent.World.Handles)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)
local Wallet = require(script.Parent.Wallet)
local Progression = require(script.Parent.Progression)
local Plots = require(script.Parent.Plots)

local Shop = {}

local BURST = 6 -- requests a player may send at once...
local RATE = 3 -- ...and per second after that
local OPEN_GAP = 0.5 -- seconds between two shop openings by one player at the counter

local buckets: { [Player]: { Tokens: number, At: number } } = {}
local lastOpen: { [Player]: number } = {}
local openShopRemote = Remotes.get("OpenShop")
local shopRemote = Remotes.get("Shop")

-- Whether the player may make another request now (a small token bucket per player).
local function allow(player: Player): boolean
	local now = os.clock()
	local bucket = buckets[player]
	if not bucket then
		bucket = { Tokens = BURST, At = now }
		buckets[player] = bucket
	end
	bucket.Tokens = math.min(BURST, bucket.Tokens + (now - bucket.At) * RATE)
	bucket.At = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

-- Buys upgrade `id` for the player, or toasts why not. Returns whether it was bought.
function Shop.buy(player: Player, id: string): boolean
	local profile = Data.get(player)
	local upgrade = Upgrades.get(if typeof(id) == "string" then id else nil)
	if not profile or not upgrade then
		return false
	end
	if Progression.rank(player) < upgrade.Rank then
		Notify.toast(player, string.format("🔒 The %s unlocks at rank %d.", upgrade.Name, upgrade.Rank), "bad")
		return false
	end
	local required = Upgrades.get(upgrade.Requires)
	if required and not profile.Upgrades[required.Id] then
		Notify.toast(player, string.format("The %s needs the %s first.", upgrade.Name, required.Name), "bad")
		return false
	end
	if profile.Upgrades[upgrade.Id] then
		Notify.toast(player, string.format("Your diner already has the %s.", upgrade.Name), "info")
		return false
	end
	if not Wallet.spend(player, upgrade.Price, "Upgrade") then
		Notify.toast(player, string.format("You need %s 🪙 for the %s (you have %s).", Util.commas(upgrade.Price), upgrade.Name, Util.commas(Wallet.balance(player))), "bad")
		return false
	end
	profile.Upgrades[upgrade.Id] = true
	Data.changed(player)
	Plots.refresh(player)
	Progression.bump(player, "UpgradesBought")
	local comfort = if upgrade.Comfort then string.format(" +%d comfort.", upgrade.Comfort) else ""
	Notify.toast(player, string.format("%s %s added to %s! %s%s", upgrade.Emoji, upgrade.Name, profile.Name, upgrade.Blurb, comfort), "good")
	return true
end

local function onRequest(player: Player, action: any, data: any)
	if action ~= "Buy" or typeof(data) ~= "table" or typeof(data.Id) ~= "string" or #data.Id > 64 then
		return
	end
	if not allow(player) then
		return
	end
	local ok, err = pcall(Shop.buy, player, data.Id)
	if not ok then
		warn(string.format("[Shop] buying %s for %s failed: %s", tostring(data.Id), player.Name, tostring(err)))
	end
end

-- The counter's prompt was used: open the shop on the player's screen.
local function open(player: Player)
	if not Data.get(player) then
		return
	end
	local now = os.clock()
	if now - (lastOpen[player] or 0) < OPEN_GAP then
		return
	end
	lastOpen[player] = now
	openShopRemote:FireClient(player)
end

function Shop.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	local world = ctx.World
	local counter = if world then world.ShopCounter else nil
	if not counter then
		return -- the HUD's Shop button still opens the shop
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ObjectText = "Supply Store"
	prompt.ActionText = "Browse upgrades"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = counter
	prompt.Triggered:Connect(open)
end

function Shop.start()
	shopRemote.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		buckets[player] = nil
		lastOpen[player] = nil
	end)
end

return Shop
