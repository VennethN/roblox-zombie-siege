-- Supply drops (docs/DESIGN.md "Supply round"): a cache lands at one of the map's supply sites. Standing
-- near it, players buy with scrip (Buy remote) and can vote to skip. GameState: SupplyPos, SupplyEnds,
-- SupplyVotes, SupplyOpen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local AssetLoader = require(script.Parent.AssetLoader)
local GameState = require(script.Parent.GameState)

local SupplyService = {}

local ctx: any
local cache: Model? = nil
local position: Vector3? = nil
local votes: { [Player]: boolean } = {}
local onAllSkipped: (() -> ())? = nil
local lastSite = 0

local BUY_RANGE = 16

local function act(): number
	return if ctx and ctx.Run then ctx.Run.act() else 1
end

local function deny(player: Player, text: string)
	Remotes.get("Notify"):FireClient(player, text, Color3.fromRGB(255, 120, 90), 2)
	Remotes.get("Fx"):FireClient(player, "Deny", {})
end

-- The price of an item id or "Weapon_<id>" in this act.
function SupplyService.price(id: string): number?
	local weaponId = string.match(id, "^Weapon_(.+)$")
	if weaponId then
		local base = Items.WeaponPrices[weaponId]
		return if base then Items.price(base, act()) else nil
	end
	local item = Items.get(id)
	return if item and item.Price then Items.price(item.Price, act()) else nil
end

local function buy(player: Player, id: any)
	if typeof(id) ~= "string" or not position then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root or character:GetAttribute("Downed") then
		return
	end
	if (root.Position - position).Magnitude > BUY_RANGE then
		deny(player, "Get closer to the wayfarer's cache")
		return
	end
	local price = SupplyService.price(id)
	if not price then
		return
	end
	if ctx.Scrip.get(player) < price then
		deny(player, "Not enough embers")
		return
	end
	local weaponId = string.match(id, "^Weapon_(.+)$")
	local ok = false
	if weaponId then
		if Weapons.get(weaponId) and ctx.Weapons.primaryOf(player) ~= weaponId then
			ok = true
			ctx.Scrip.spend(player, price)
			ctx.Weapons.setPrimary(player, weaponId)
		else
			deny(player, "You already carry that")
			return
		end
	else
		local item = Items.get(id) :: any
		if item.Kind == "Medical" or item.Kind == "Throwable" then
			if ctx.Inventory.count(player, id) >= ctx.Inventory.capacity(player, id) then
				deny(player, "You can't carry more")
				return
			end
			ok = ctx.Scrip.spend(player, price)
			if ok then
				ctx.Inventory.add(player, id, 1)
			end
		elseif item.Kind == "Armor" then
			ok = ctx.Scrip.spend(player, price)
			if ok then
				ctx.Health.equipArmor(character, id)
			end
		elseif item.Kind == "Mask" then
			ok = ctx.Scrip.spend(player, price)
			if ok then
				ctx.Health.equipMask(character)
			end
		elseif item.Kind == "Perk" then
			if character:GetAttribute("Lifeline") then
				deny(player, "You already have a Second Wind")
				return
			end
			ok = ctx.Scrip.spend(player, price)
			if ok then
				ctx.Health.giveLifeline(character)
			end
		elseif item.Kind == "Ammo" then
			ok = ctx.Scrip.spend(player, price)
			if ok then
				ctx.Weapons.refill(player, 1)
			end
		end
	end
	if ok then
		Remotes.get("Fx"):FireClient(player, "Bought", { Id = id })
	end
end

-- Opens a supply drop for `duration` seconds at a random supply site (not the last one used).
function SupplyService.open(map: any, duration: number, allSkipped: () -> ())
	SupplyService.close()
	local sites = map.SupplySites or {}
	if #sites == 0 then
		return
	end
	local index = math.random(1, #sites)
	if #sites > 1 and index == lastSite then
		index = index % #sites + 1
	end
	lastSite = index
	local cf = sites[index]
	local folder = workspace:FindFirstChild("Supply") or Instance.new("Folder")
	folder.Name = "Supply"
	folder.Parent = workspace
	cache = AssetLoader.placeProp(if AssetLoader.has("WayfarerCache") then "WayfarerCache" else "SupplyCache", cf, folder, true)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 205, 150)
	glow.Range = 18
	glow.Brightness = 1.6
	glow.Parent = (cache :: Model).PrimaryPart or (cache :: Model):FindFirstChildWhichIsA("BasePart")
	local part = (cache :: Model).PrimaryPart or (cache :: Model):FindFirstChildWhichIsA("BasePart")
	if part then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Open the cache"
		prompt.ObjectText = "Wayfarer's cache"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.Parent = part
		prompt.Triggered:Connect(function(player)
			Remotes.get("Fx"):FireClient(player, "OpenSupply", {})
		end)
	end
	position = cf.Position
	votes = {}
	onAllSkipped = allSkipped
	GameState.set("SupplyPos", cf.Position)
	GameState.set("SupplyEnds", workspace:GetServerTimeNow() + duration)
	GameState.set("SupplyVotes", 0)
	GameState.set("SupplyOpen", true)
	ctx.Fx("SupplyArrive", { Position = cf.Position })
end

function SupplyService.close()
	if cache then
		cache:Destroy()
		cache = nil
	end
	position = nil
	votes = {}
	onAllSkipped = nil
	GameState.set("SupplyOpen", false)
	GameState.set("SupplyPos", nil)
end

function SupplyService.isOpen(): boolean
	return position ~= nil
end

function SupplyService.position(): Vector3?
	return position
end

local function countVotes()
	local total, yes = 0, 0
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InRun") then
			total += 1
			if votes[player] then
				yes += 1
			end
		end
	end
	GameState.set("SupplyVotes", yes)
	if total > 0 and yes >= total and onAllSkipped then
		local callback = onAllSkipped
		onAllSkipped = nil
		task.spawn(callback)
	end
end

function SupplyService.init(context: any)
	ctx = context
	Remotes.get("Buy").OnServerEvent:Connect(buy)
	Remotes.get("SkipSupply").OnServerEvent:Connect(function(player)
		if position then
			votes[player] = not votes[player]
			countVotes()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		votes[player] = nil
		if position then
			task.defer(countVotes)
		end
	end)
end

return SupplyService
