--!strict
-- The upgrade shop window. It opens with the 🛒 button at the top right or B, and when you use the supply
-- store's counter on the street (the server sends "OpenShop"). One tab per Config.Upgrades group (Grill,
-- Fryer, Build, Drinks, Lobby, Decor); each upgrade shows its emoji, name and blurb, its price, the comfort
-- it adds, and whether you own it, need a higher rank, or need another upgrade first; otherwise a Buy
-- button (greyed out while you can't afford it). Purchases go to the server through the "Shop" remote
-- (Systems/Shop checks and toasts them); the window redraws when your profile changes. The 🛒 button
-- carries a badge with how many upgrades you could buy right now.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Upgrades = require(Config:WaitForChild("Upgrades"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Scoring = require(Shared:WaitForChild("Scoring"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))
local UI = Shared:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local State = require(script.Parent.Parent.State)
local HUD = require(script.Parent.HUD)
local Toasts = require(script.Parent.Toasts)

local ShopUI = {}

local C = Theme.Colors
local F = Theme.Fonts

local WINDOW_SIZE = Vector2.new(820, 580)
local ROW_HEIGHT = 88

local GROUP_EMOJI: { [string]: string } = {
	Grill = "🔥",
	Fryer = "🍟",
	Build = "🍔",
	Drinks = "🥤",
	Lobby = "🪑",
	Decor = "🖼️",
}
local GROUP_TINT: { [string]: Color3 } = {
	Grill = C.Terracotta,
	Fryer = C.Gold,
	Build = Color3.fromRGB(222, 160, 82),
	Drinks = C.Sky,
	Lobby = C.Olive,
	Decor = C.Sage,
}

type Status = "Owned" | "Rank" | "Requires" | "Buy"

local gui: ScreenGui
local window: Kit.Window
local coinsLabel: TextLabel
local rankLabel: TextLabel
local comfortLabel: TextLabel
local tabs: { [string]: TextButton } = {}
local scroll: ScrollingFrame

local group = Upgrades.Groups[1]
local chosen = false -- a tab was picked by the player (otherwise the first one with something to buy)
local redrawQueued = false
local wasAtStation = false
local built = false
local started = false

local shopRemote = Remotes.get("Shop")

-- Where an upgrade stands for this profile.
local function statusOf(upgrade: Upgrades.Upgrade, profile: Types.Profile?): Status
	local owned = if profile then profile.Upgrades else {}
	if owned[upgrade.Id] then
		return "Owned"
	end
	if State.rank() < upgrade.Rank then
		return "Rank"
	end
	if upgrade.Requires and not owned[upgrade.Requires] then
		return "Requires"
	end
	return "Buy"
end

-- How many upgrades the player could buy right now.
local function buyableCount(profile: Types.Profile?): number
	if not profile then
		return 0
	end
	local n = 0
	for _, upgrade in Upgrades.List do
		if statusOf(upgrade, profile) == "Buy" and profile.Coins >= upgrade.Price then
			n += 1
		end
	end
	return n
end

local function updateBadge()
	local n = buyableCount(State.Profile)
	HUD.setBadge("Shop", if n > 0 then tostring(n) else nil)
end

local function clearPage()
	for _, child in scroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function emojiTile(parent: Instance, emoji: string, tint: Color3, size: number, props: { [string]: any }?): Frame
	local tile = Kit.frame(parent, {
		Name = "Tile",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 0,
		BackgroundColor3 = tint:Lerp(C.Cream, 0.55),
	})
	Kit.corner(tile, math.floor(size * 0.22))
	Kit.stroke(tile, tint:Lerp(C.Ink, 0.2), 2)
	local label = Kit.label(tile, emoji, { Name = "Emoji", TextScaled = true, Size = UDim2.fromScale(1, 1) })
	local inset = Instance.new("UIPadding")
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0.17, 0), UDim.new(0.17, 0)
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0.17, 0), UDim.new(0.17, 0)
	inset.Parent = label
	for key, value in props or {} do
		(tile :: any)[key] = value
	end
	return tile
end

-- A state shown instead of the Buy button ("✓ Owned", "🔒 Rank 7"): Gotham, so ✓ is safe.
local function chip(parent: Instance, text: string, color: Color3)
	Kit.label(parent, text, {
		Name = "State",
		Font = F.Bold,
		TextSize = 15,
		TextColor3 = color,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
	})
end

local function row(order: number, upgrade: Upgrades.Upgrade, profile: Types.Profile?)
	local status = statusOf(upgrade, profile)
	local frame = Kit.panel(scroll, {
		Name = "Upgrade_" .. upgrade.Id,
		BackgroundColor3 = if status == "Owned" then C.Sage:Lerp(C.Cream, 0.6) else C.Parchment,
		Size = UDim2.new(1, -12, 0, ROW_HEIGHT),
		LayoutOrder = order,
	})
	emojiTile(frame, upgrade.Emoji, GROUP_TINT[upgrade.Group] or C.Linen, 62, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
	})
	local left = 12 + 62 + 14
	local actionWidth = 190
	local width = UDim2.new(1, -(left + actionWidth + 20), 0, 0)
	Kit.label(frame, upgrade.Name, {
		Name = "Title",
		Font = F.Title,
		TextSize = 19,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(left, 10),
		Size = width + UDim2.fromOffset(0, 24),
	})
	Kit.label(frame, upgrade.Blurb, {
		Name = "Blurb",
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(left, 36),
		Size = width + UDim2.fromOffset(0, 18),
	})
	local details: { string } = { "🪙 " .. Util.commas(upgrade.Price) }
	if upgrade.Comfort then
		table.insert(details, string.format("🛋️ +%d comfort", upgrade.Comfort))
	end
	if status ~= "Owned" then
		table.insert(details, "Rank " .. upgrade.Rank)
	end
	local required = Upgrades.get(upgrade.Requires)
	if required and status ~= "Owned" then
		table.insert(details, "after " .. required.Name)
	end
	Kit.label(frame, table.concat(details, "  ·  "), {
		Name = "Detail",
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = C.Ink,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(left, 60),
		Size = width + UDim2.fromOffset(0, 18),
	})

	local actions = Kit.frame(frame, {
		Name = "Actions",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(actionWidth, 44),
	})
	local layout = Kit.list(actions, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	if status == "Owned" then
		chip(actions, "✓ Owned", C.Olive)
	elseif status == "Rank" then
		chip(actions, "🔒 Rank " .. upgrade.Rank, C.Muted)
	elseif status == "Requires" then
		chip(actions, "Needs " .. (if required then required.Name else "another upgrade"), C.Muted)
	else
		local affordable = State.coins() >= upgrade.Price
		Kit.button(actions, "Buy · " .. Util.commas(upgrade.Price) .. " 🪙", {
			Name = "Buy",
			Size = UDim2.fromOffset(170, 40),
			TextSize = 16,
			AutoButtonColor = affordable,
		}, function()
			if State.coins() < upgrade.Price then
				Toasts.show(string.format("You need %s 🪙 for the %s (you have %s).", Util.commas(upgrade.Price), upgrade.Name, Util.commas(State.coins())), "bad")
				return
			end
			shopRemote:FireServer("Buy", { Id = upgrade.Id })
		end, if affordable then "primary" else "ghost")
	end
end

local function comfortText(profile: Types.Profile?): string
	local comfort = Upgrades.comfort(if profile then profile.Upgrades else {})
	local patience = math.floor((Scoring.comfortPatience(comfort) - 1) * 100 + 0.5)
	local tips = math.floor(Scoring.comfortTip(comfort) * 100 + 0.5)
	return string.format("🛋️ Comfort %d: customers wait %d%% longer and tip %d%% more", comfort, patience, tips)
end

-- The first group with something to buy now, else the current one.
local function suggestedGroup(profile: Types.Profile?): string
	for _, id in Upgrades.Groups do
		for _, upgrade in Upgrades.List do
			if upgrade.Group == id and statusOf(upgrade, profile) == "Buy" then
				return id
			end
		end
	end
	return group
end

local function redraw()
	redrawQueued = false
	if not built or not window.isOpen() then
		return
	end
	local profile = State.Profile
	coinsLabel.Text = "🪙 " .. Util.commas(State.coins())
	rankLabel.Text = "Rank " .. State.rank()
	comfortLabel.Text = comfortText(profile)
	for id, button in tabs do
		Kit.restyle(button, if id == group then "primary" else "secondary")
	end
	clearPage()
	local order = 0
	for _, upgrade in Upgrades.List do
		if upgrade.Group == group then
			order += 1
			row(order, upgrade, profile)
		end
	end
end

-- Redraws once, at the end of this frame (many profile changes can arrive together).
local function queueRedraw()
	if redrawQueued then
		return
	end
	redrawQueued = true
	task.defer(redraw)
end

local function build()
	if built then
		return
	end
	built = true
	gui = Kit.screen("ShopUI", 20)
	window = Kit.window(gui, "🛒 Upgrade Shop", WINDOW_SIZE, function()
		if not chosen then
			group = suggestedGroup(State.Profile)
		end
		redraw()
	end)
	local body = window.Body

	local top = Kit.frame(body, { Name = "Top", Size = UDim2.new(1, 0, 0, 30) })
	coinsLabel = Kit.label(top, "", {
		Name = "Coins",
		Font = F.Title,
		TextSize = 22,
		TextColor3 = C.Gold:Lerp(C.Ink, 0.22),
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(160, 30),
	})
	rankLabel = Kit.label(top, "", {
		Name = "Rank",
		Font = F.Title,
		TextSize = 18,
		TextColor3 = C.Terracotta,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(164, 0),
		Size = UDim2.fromOffset(90, 30),
	})
	comfortLabel = Kit.label(top, "", {
		Name = "Comfort",
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(1, -260, 0, 30),
	})

	local tabRow = Kit.frame(body, { Name = "Tabs", Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 40) })
	Kit.list(tabRow, Enum.FillDirection.Horizontal, 8)
	for index, id in Upgrades.Groups do
		tabs[id] = Kit.button(tabRow, (GROUP_EMOJI[id] or "") .. " " .. id, {
			Name = "Tab_" .. id,
			Size = UDim2.fromOffset(118, 38),
			TextSize = 16,
			LayoutOrder = index,
		}, function()
			group = id
			chosen = true
			scroll.CanvasPosition = Vector2.zero
			redraw()
		end, "secondary")
	end

	scroll = Kit.scroll(body, { Name = "List", Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, 0, 1, -88) })
	local list = Kit.list(scroll, Enum.FillDirection.Vertical, 8)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Left
end

-- StationUI (the stations' shared frame), if it loads; nil otherwise (this controller still works).
local function stationUI(): any
	local module = script.Parent:FindFirstChild("StationUI")
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok and typeof(result) == "table" then result else nil
end

function ShopUI.open()
	build()
	if not window.isOpen() then
		window.open()
	end
end

function ShopUI.close()
	if built then
		window.close()
	end
end

function ShopUI.toggle()
	build()
	window.toggle()
end

function ShopUI.init()
	build()
end

function ShopUI.start()
	if started then
		return
	end
	started = true
	HUD.addButton("Shop", "🛒", "Upgrade shop (B)", 10, ShopUI.toggle)
	Remotes.get("OpenShop").OnClientEvent:Connect(function()
		ShopUI.open()
	end)
	State.ProfileChanged:Connect(function()
		updateBadge()
		if window.isOpen() then
			queueRedraw()
		end
	end)
	updateBadge()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			ShopUI.toggle()
		end
	end)

	-- Stepping up to a station closes the shop (the station's view takes the screen).
	local StationUI = stationUI()
	if StationUI then
		wasAtStation = StationUI.current() ~= nil
		StationUI.Changed:Connect(function(station: string?)
			local atStation = station ~= nil
			if atStation and not wasAtStation then
				ShopUI.close()
			end
			wasAtStation = atStation
		end)
	end
end

return ShopUI
