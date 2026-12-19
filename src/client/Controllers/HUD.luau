--!strict
-- The heads-up display (docs/CONTRACT.md, "UI": top left and the top-right buttons).
--   Top left: your diner's name, your coins (counting up or down to a new total, with a little "+N" that
--     floats away), your rank and the XP bar to the next rank.
--   Top right: a column of round buttons. Controllers add theirs with HUD.addButton (Core adds the Shop,
--     the Customer Book and Goals) and may badge them with HUD.setBadge (beyond the contract).
--   While you work a station the card shrinks and the buttons fold into a small row at the top right, out
--     of the way of the station's tickets and panel.
--   A rank-up pops up a card in the centre with what the new rank brings (menu items, customer kinds,
--     regulars, upgrades in the shop).
--   Escape closes whatever window is open (Kit.closeWindows), and so does opening the Roblox menu.
--   Until the profile arrives a cover says your diner is being opened.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Customers = require(Config:WaitForChild("Customers"))
local Economy = require(Config:WaitForChild("Economy"))
local Menu = require(Config:WaitForChild("Menu"))
local Regulars = require(Config:WaitForChild("Regulars"))
local Upgrades = require(Config:WaitForChild("Upgrades"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))
local UI = Shared:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local State = require(script.Parent.Parent.State)

local HUD = {}

local C = Theme.Colors
local F = Theme.Fonts

local CARD_WIDTH = 284
local BUTTON_SIZE = 52
local BUTTON_GAP = 10
local COMPACT_CARD = 0.74 -- the card's scale while you work a station
local COMPACT_BUTTONS = 0.72 -- the buttons' scale while you work a station
local COIN_TEXT = C.Gold:Lerp(C.Ink, 0.22)
local POPUP_SECONDS = 14 -- how long the rank-up card stays if not closed

-- Emoji for customer kinds (Config.Customers has none).
local KIND_EMOJI: { [string]: string } = {
	walkin = "🙂",
	kid = "🧒",
	rusher = "⏱️",
	picky = "🧐",
	hungry = "🍔",
	grill_fan = "🔥",
	healthy = "🥗",
	critic = "📝",
	celebrity = "🕶️",
}

type ButtonEntry = { Holder: Frame, Button: TextButton, Badge: TextLabel, Tip: Frame }

local gui: ScreenGui? = nil
local column: Frame? = nil
local columnLayout: UIListLayout? = nil
local columnScale: UIScale? = nil
local buttons: { [string]: ButtonEntry } = {}
local compact = false

-- The card's parts (made by build()).
local card: Frame
local cardScale: UIScale
local nameLabel: TextLabel
local coinsLabel: TextLabel
local coinsScale: UIScale
local rankLabel: TextLabel
local rankScale: UIScale
local xpBar: Kit.Bar
local caption: TextLabel
local coinValue: NumberValue

local shownCoins: number? = nil
local shownRank: number? = nil
local built = false
local started = false

-- The rank-up card.
local popupGui: ScreenGui? = nil
local popup: Frame? = nil
local popupSerial = 0

local function ensureGui(): ScreenGui
	local existing = gui
	if existing then
		return existing
	end
	local screen = Kit.screen("HUD", 6)
	screen.IgnoreGuiInset = false -- keep below Roblox's top bar
	gui = screen
	return screen
end

local function placeTip(tip: Frame)
	if compact then
		tip.AnchorPoint = Vector2.new(1, 0)
		tip.Position = UDim2.new(1, 0, 1, 8)
	else
		tip.AnchorPoint = Vector2.new(1, 0.5)
		tip.Position = UDim2.new(0, -10, 0.5, 0)
	end
end

local function layoutColumn()
	local frame, layout, scale = column, columnLayout, columnScale
	if not frame or not layout or not scale then
		return
	end
	if compact then
		layout.FillDirection = Enum.FillDirection.Horizontal
		frame.Size = UDim2.fromOffset(12 * (BUTTON_SIZE + BUTTON_GAP), BUTTON_SIZE)
	else
		layout.FillDirection = Enum.FillDirection.Vertical
		frame.Size = UDim2.new(0, BUTTON_SIZE, 1, -20)
	end
	for _, entry in buttons do
		placeTip(entry.Tip)
	end
	Kit.tween(scale, 0.25, { Scale = if compact then COMPACT_BUTTONS else 1 })
end

local function ensureColumn(): Frame
	local existing = column
	if existing then
		return existing
	end
	local frame = Kit.frame(ensureGui(), {
		Name = "Buttons",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.new(0, BUTTON_SIZE, 1, -20),
	})
	columnLayout = Kit.list(frame, Enum.FillDirection.Vertical, BUTTON_GAP, Enum.HorizontalAlignment.Right)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	columnScale = scale
	column = frame
	layoutColumn()
	return frame
end

local function pop(scale: UIScale, amount: number)
	scale.Scale = amount
	Kit.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- A "+45" / "-120" that floats up from the coins and fades.
local function floatDelta(delta: number)
	local text = (if delta > 0 then "+" else "-") .. Util.commas(math.abs(delta))
	local label = Kit.label(card, text, {
		Name = "CoinDelta",
		Font = F.Title,
		TextSize = 20,
		TextColor3 = if delta > 0 then C.Olive else C.Berry,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(40 + coinsLabel.TextBounds.X + 8, 32),
		Size = UDim2.fromOffset(120, 24),
		ZIndex = 5,
	})
	Kit.tween(label, 1.1, { Position = label.Position - UDim2.fromOffset(0, 22), TextTransparency = 1 })
	task.delay(1.2, function()
		label:Destroy()
	end)
end

local function setCoins(coins: number, animate: boolean)
	local before = shownCoins
	shownCoins = coins
	if not animate or before == nil then
		coinValue.Value = coins
		coinsLabel.Text = Util.commas(coins)
		return
	end
	local delta = coins - before
	if delta == 0 then
		return
	end
	Kit.tween(coinValue, if math.abs(delta) > 500 then 1.0 else 0.6, { Value = coins })
	floatDelta(delta)
	if delta > 0 then
		pop(coinsScale, 1.18)
	end
end

-------------------------------------------------------------------------------------------------
-- The rank-up card

local function closePopup(serial: number?)
	local current = popup
	if not current or (serial and serial ~= popupSerial) then
		return
	end
	popup = nil
	local scale = current:FindFirstChild("Pop", true)
	if scale and scale:IsA("UIScale") then
		Kit.tween(scale, 0.2, { Scale = 0 })
	end
	task.delay(0.22, function()
		current:Destroy()
	end)
end

local function section(parent: Frame, order: number, title: string): Frame
	local frame = Kit.frame(parent, {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	Kit.list(frame, Enum.FillDirection.Vertical, 6)
	Kit.label(frame, title, {
		Font = F.Title,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 0,
	})
	return frame
end

local function line(parent: Frame, order: number, text: string)
	Kit.label(parent, text, {
		Font = F.Body,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
end

-- Shows what ranks above `from` up to `to` bring.
local function showRankUp(from: number, to: number)
	local screen = popupGui
	if not screen then
		screen = Kit.screen("RankUp", 30)
		popupGui = screen
	end
	if popup then
		popup:Destroy()
		popup = nil
	end
	popupSerial += 1
	local serial = popupSerial

	local items: { Menu.Item } = {}
	local kinds: { Customers.Kind } = {}
	local regulars: { Regulars.Regular } = {}
	local upgrades: { Upgrades.Upgrade } = {}
	for rank = from + 1, to do
		for _, item in Menu.newAt(rank) do
			table.insert(items, item)
		end
		for _, kind in Customers.Kinds do
			if kind.Rank == rank then
				table.insert(kinds, kind)
			end
		end
		for _, regular in Regulars.List do
			if regular.Rank == rank then
				table.insert(regulars, regular)
			end
		end
		for _, upgrade in Upgrades.List do
			if upgrade.Rank == rank then
				table.insert(upgrades, upgrade)
			end
		end
	end

	local holder = Kit.frame(screen, {
		Name = "RankUpCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromOffset(480, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.fit(holder, Vector2.new(480, 560))
	local panel = Kit.panel(holder, {
		Name = "Card",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true,
	})
	local stroke = panel:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = C.Gold
		stroke.Thickness = 4
	end
	local scale = Instance.new("UIScale")
	scale.Name = "Pop"
	scale.Scale = 0.5
	scale.Parent = panel
	Kit.padding(panel, 18)
	Kit.list(panel, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center)

	Kit.label(panel, string.format("⭐ Rank %d!", to), {
		Font = F.Title,
		TextSize = 42,
		TextColor3 = C.Terracotta,
		Size = UDim2.new(1, 0, 0, 48),
		LayoutOrder = 1,
	})
	local profile = State.Profile
	local subtitle = if to >= Economy.MaxRank
		then "The top rank on Maple Street. Nobody flips a better burger!"
		else string.format("%s is moving up.", if profile then profile.Name else "Your diner")
	Kit.label(panel, subtitle, {
		Font = F.Body,
		TextSize = 16,
		TextColor3 = C.Muted,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	})

	if #items > 0 then
		local frame = section(panel, 10, "🍽️ New on the menu")
		local grid = Kit.frame(frame, {
			Name = "Items",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
		})
		Kit.grid(grid, Vector2.new(144, 38), 6)
		for index, item in items do
			local chip = Kit.frame(grid, { Name = "Item", LayoutOrder = index })
			Kit.icon(chip, item.Id, 34, nil, { Position = UDim2.fromOffset(0, 2) })
			Kit.label(chip, item.Name, {
				Font = F.Body,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextWrapped = false,
				Position = UDim2.fromOffset(40, 0),
				Size = UDim2.new(1, -40, 1, 0),
			})
		end
	end
	if #kinds > 0 then
		local frame = section(panel, 20, "🚪 New customers")
		for index, kind in kinds do
			line(frame, index, string.format("%s %s: %s", KIND_EMOJI[kind.Id] or "🙂", kind.Name, kind.Blurb))
		end
	end
	if #regulars > 0 then
		local frame = section(panel, 30, "⭐ Regulars coming in")
		for index, regular in regulars do
			line(frame, index, string.format("%s, %s. Meet them in your Customer Book (C).", regular.Name, string.lower(regular.Job)))
		end
	end
	if #upgrades > 0 then
		local frame = section(panel, 40, "🛒 New in the shop (B)")
		local names: { string } = {}
		for _, upgrade in upgrades do
			table.insert(names, upgrade.Emoji .. " " .. upgrade.Name)
		end
		line(frame, 1, table.concat(names, " · "))
	end

	Kit.button(panel, "Let's cook!", {
		Size = UDim2.fromOffset(200, 44),
		TextSize = 20,
		LayoutOrder = 99,
	}, function()
		closePopup(serial)
	end, "primary")

	popup = holder
	Kit.tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(POPUP_SECONDS, function()
		closePopup(serial)
	end)
end

-------------------------------------------------------------------------------------------------
-- The card

local function update(profile: Types.Profile, previous: Types.Profile?)
	if not built then
		return
	end
	nameLabel.Text = profile.Name
	setCoins(profile.Coins, previous ~= nil)

	local rank = Economy.rank(profile.XP)
	rankLabel.Text = "Rank " .. rank
	if shownRank ~= nil and rank > shownRank then
		pop(rankScale, 1.4)
	end
	shownRank = rank

	local from, to = Economy.rankRange(profile.XP)
	local fraction = if to then (profile.XP - from) / math.max(1, to - from) else 1
	Kit.tween(xpBar.Fill, if previous then 0.45 else 0, { Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1) })
	if to then
		caption.Text = string.format("%s / %s XP to rank %d", Util.commas(profile.XP - from), Util.commas(to - from), rank + 1)
	else
		caption.Text = Util.commas(profile.XP) .. " XP · the top rank on Maple Street"
	end

	if previous then
		local before = Economy.rank(previous.XP)
		if rank > before then
			showRankUp(before, rank)
		end
	end
end

local function build()
	if built then
		return
	end
	built = true
	local screen = ensureGui()
	card = Kit.panel(screen, {
		Name = "DinerCard",
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.fromOffset(CARD_WIDTH, 124),
		BackgroundTransparency = 0.04,
	})
	Kit.padding(card, 12)
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card
	nameLabel = Kit.label(card, "Flip & Stack", {
		Name = "DinerName",
		Font = F.Title,
		TextSize = 22,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 26),
	})
	Kit.label(card, "🪙", {
		Name = "CoinIcon",
		TextScaled = true,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.fromOffset(28, 28),
	})
	coinsLabel = Kit.label(card, "0", {
		Name = "Coins",
		Font = F.Title,
		TextSize = 24,
		TextColor3 = COIN_TEXT,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(34, 32),
		Size = UDim2.fromOffset(130, 28),
	})
	coinsScale = Instance.new("UIScale")
	coinsScale.Parent = coinsLabel
	rankLabel = Kit.label(card, "Rank 1", {
		Name = "Rank",
		Font = F.Title,
		TextSize = 18,
		TextColor3 = C.White,
		TextWrapped = false,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Terracotta,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 33),
		Size = UDim2.fromOffset(92, 26),
	})
	Kit.corner(rankLabel, 13)
	rankScale = Instance.new("UIScale")
	rankScale.Parent = rankLabel
	xpBar = Kit.bar(card, C.Gold, {
		Name = "XP",
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 10),
	})
	caption = Kit.label(card, "", {
		Name = "Caption",
		Font = F.Light,
		TextSize = 12,
		TextColor3 = C.Muted,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 82),
		Size = UDim2.new(1, 0, 0, 16),
	})
	coinValue = Instance.new("NumberValue")
	coinValue.Changed:Connect(function(value: number)
		coinsLabel.Text = Util.commas(value)
	end)
end

-- Shrinks the card and folds the buttons into a row while you work a station.
local function setCompact(on: boolean)
	if on == compact then
		return
	end
	compact = on
	if built then
		Kit.tween(cardScale, 0.25, { Scale = if on then COMPACT_CARD else 1 })
		Kit.tween(card, 0.25, { BackgroundTransparency = if on then 0.15 else 0.04 })
	end
	layoutColumn()
end

-- A soft cover over the screen until the profile has arrived (at most 30 s).
local function showLoadingCover()
	if State.isLoaded() then
		return
	end
	local screen = Kit.screen("LoadingCover", 100)
	local cover = Kit.frame(screen, {
		Name = "Cover",
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Cream,
		Active = true,
	})
	local title = Kit.label(cover, "Flip & Stack", {
		Font = F.Title,
		TextSize = 58,
		TextColor3 = C.Terracotta,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.44),
		Size = UDim2.fromOffset(600, 70),
	})
	local subtitle = Kit.label(cover, "🍔 Opening your diner on Maple Street…", {
		Font = F.Body,
		TextSize = 20,
		TextColor3 = C.Muted,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(600, 30),
	})
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		Kit.tween(cover, 0.6, { BackgroundTransparency = 1 })
		Kit.tween(title, 0.4, { TextTransparency = 1 })
		Kit.tween(subtitle, 0.4, { TextTransparency = 1 })
		task.delay(0.7, function()
			screen:Destroy()
		end)
	end
	State.Loaded:Once(close)
	task.delay(30, close)
	task.spawn(function()
		while not closed do
			Kit.tween(subtitle, 0.9, { TextTransparency = 0.45 }, Enum.EasingStyle.Sine)
			task.wait(0.9)
			if closed then
				break
			end
			Kit.tween(subtitle, 0.9, { TextTransparency = 0 }, Enum.EasingStyle.Sine)
			task.wait(0.9)
		end
	end)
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

-- Adds a round button to the top-right column (or replaces the one with this id). `label` shows beside it
-- on hover, e.g. "Customer Book (C)"; lower `order` comes first.
function HUD.addButton(id: string, emoji: string, label: string, order: number, onClick: () -> ())
	local old = buttons[id]
	if old then
		old.Holder:Destroy()
		buttons[id] = nil
	end
	local holder = Kit.frame(ensureColumn(), {
		Name = "Button_" .. id,
		Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE),
		LayoutOrder = order,
	})
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.AutoButtonColor = true
	button.BackgroundColor3 = C.Cream
	button.BorderSizePixel = 0
	button.Size = UDim2.fromScale(1, 1)
	button.Font = F.Body
	button.TextScaled = true
	button.Text = emoji
	button.TextColor3 = C.Ink
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = button
	Kit.stroke(button, C.Linen, 2)
	local inset = Instance.new("UIPadding")
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0.2, 0), UDim.new(0.2, 0)
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0.2, 0), UDim.new(0.2, 0)
	inset.Parent = button
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.Parent = holder

	local badge = Kit.label(holder, "", {
		Name = "Badge",
		Font = F.Bold,
		TextSize = 11,
		TextColor3 = C.White,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Terracotta,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(18, 18),
		TextWrapped = false,
		Visible = false,
		ZIndex = 3,
	})
	Kit.corner(badge, 9)

	local tip = Kit.panel(holder, {
		Name = "Tip",
		BackgroundColor3 = C.Ink,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		ZIndex = 4,
	})
	placeTip(tip)
	local stroke = tip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = C.Ink
	end
	local tipPadding = Instance.new("UIPadding")
	tipPadding.PaddingLeft, tipPadding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	tipPadding.Parent = tip
	Kit.label(tip, label, {
		Font = F.Bold,
		TextSize = 14,
		TextColor3 = C.Cream,
		TextWrapped = false,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 4,
	})

	button.MouseEnter:Connect(function()
		tip.Visible = true
		Kit.tween(scale, 0.15, { Scale = 1.08 })
	end)
	button.MouseLeave:Connect(function()
		tip.Visible = false
		Kit.tween(scale, 0.15, { Scale = 1 })
	end)
	button.Activated:Connect(function()
		tip.Visible = false
		pop(scale, 0.9)
		local ok, err = pcall(onClick)
		if not ok then
			warn("[HUD] button " .. id .. " failed: " .. tostring(err))
		end
	end)
	buttons[id] = { Holder = holder, Button = button, Badge = badge, Tip = tip }
end

-- Puts a small badge on a button ("!", a number), or clears it with nil or "".
function HUD.setBadge(id: string, text: string?)
	local entry = buttons[id]
	if not entry then
		return
	end
	local value = text or ""
	entry.Badge.Text = value
	entry.Badge.Visible = value ~= ""
	entry.Badge.Size = UDim2.fromOffset(math.max(18, 10 + 7 * #value), 18)
end

function HUD.init()
	build()
	showLoadingCover()
end

function HUD.start()
	if started then
		return
	end
	started = true
	State.ProfileChanged:Connect(function(profile: Types.Profile, previous: Types.Profile?)
		update(profile, previous)
	end)
	local profile = State.Profile
	if profile then
		update(profile, nil)
	end
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Escape then
			Kit.closeWindows()
		end
	end)
	GuiService.MenuOpened:Connect(function()
		Kit.closeWindows()
	end)

	-- Make room while you work a station.
	local StationUI = stationUI()
	if StationUI then
		StationUI.Changed:Connect(function(station: string?)
			setCompact(station ~= nil)
		end)
		setCompact(StationUI.current() ~= nil)
	end
end

return HUD
