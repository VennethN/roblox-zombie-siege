--!strict
-- Customers, the register, serving and the day, on your screen (docs/DESIGN.md, "A day" and "Order"):
--   * The Register station's panel (on the right while you work the register): who is at the front of the
--     line (their name, kind and, for regulars, their loyalty badge) with a big "Take order" button (Space,
--     or a click on the counter, does it too); the order on a ticket card, line by line as they say it;
--     and the tickets that are Ready, each with a "Serve" button.
--   * Away from the stations, a small bar at the top centre: the day number, customers served, the line
--     and today's tips, with an "Open" button when the diner is closed, and a pencil that opens a window to
--     rename your diner (or go back to it).
--   * When a customer collects their tray, a card with how they rated each station (bars coloured by
--     score), their total, tip, rank XP, what they said, and a loyalty badge if they earned one. A food
--     critic's review follows as a newspaper clipping.
--   * A notice when someone gives up and walks out, and at the end of the day a summary window: served,
--     average score, tips, wage, XP, rank, the best station and anything new on the menu, with a button to
--     open the next day.
-- It reads the "Day", "Rated", "Summary", "Review" remotes and the "StationFx" events Systems/Service sends
-- for the register ("Front", "Said", "Walkout"), and sends "Register" "Take" and "Service" actions.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Customers = require(Shared.Config.Customers)
local Menu = require(Shared.Config.Menu)
local Regulars = require(Shared.Config.Regulars)
local Reviews = require(Shared.Config.Reviews)
local StationsConfig = require(Shared.Config.Stations)
local Orders = require(Shared.Orders)
local Remotes = require(Shared.Remotes)
local Types = require(Shared.Types)
local Util = require(Shared.Util)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local State = require(script.Parent.Parent.State)
local StationUI = require(script.Parent.StationUI)

local ServiceUI = {}

local C = Theme.Colors
local F = Theme.Fonts

local PANEL_SIZE = Vector2.new(300, 470)
local RATED_TIME = 4.5 -- seconds a rating card stays up (less when more are waiting)
local REVIEW_TIME = 16
local NOTICE_TIME = 4.5
local LINE_REVEAL = 0.45 -- seconds between the lines of an order appearing on the ticket card

-- Who is at the front of the line ("StationFx" "Register" "Front").
type Front = { Present: boolean, Ready: boolean, Name: string?, Kind: string?, Regular: string?, Badge: string?, Line: number }
type Review = { Name: string, Paper: string, Total: number, Text: string }
type Popup = { Rated: Types.Rated?, Review: Review? }

local KIND_EMOJI: { [string]: string } = {
	walkin = "🙂",
	kid = "🧒",
	rusher = "⏱️",
	picky = "🧐",
	hungry = "🍖",
	grill_fan = "🔥",
	healthy = "🥗",
	critic = "📝",
	celebrity = "🕶️",
}
local SCORE_ROWS: { string } = { "Waiting", "Grill", "Fryer", "Build", "Drinks" }
local SCORE_NAMES: { [string]: string } = {
	Waiting = "⏱️ Waiting",
	Grill = (StationsConfig.Emoji.Grill or "") .. " Grill",
	Fryer = (StationsConfig.Emoji.Fryer or "") .. " Fryer",
	Build = (StationsConfig.Emoji.Build or "") .. " Build",
	Drinks = (StationsConfig.Emoji.Drinks or "") .. " Drinks",
}

local gui: ScreenGui
local front: Front = { Present = false, Ready = false, Line = 0 }

-- The register panel
local panel: Frame
local panelDay: TextLabel
local counterEmoji: TextLabel
local counterName: TextLabel
local counterSub: TextLabel
local counterStatus: TextLabel
local takeButton: TextButton
local ticketTitle: TextLabel
local ticketQuote: TextLabel
local ticketLines: Frame
local readyTitle: TextLabel
local readyList: ScrollingFrame
local revealToken = 0

-- The day bar, notices and pop-ups
local dayBar: Frame
local dayTitle: TextLabel
local dayStatus: TextLabel
local openButton: TextButton
local noticeHolder: Frame
local popupHolder: Frame
local summaryWindow: Kit.Window
local renameWindow: Kit.Window
local renameBox: TextBox

local popups: { Popup } = {}
local showingPopup = false

-------------------------------------------------------------------------------------------------
-- Helpers

local function badgeEmoji(name: string?): string
	return if name == "Gold" then "🥇" elseif name == "Silver" then "🥈" elseif name == "Bronze" then "🥉" else ""
end

local function whoEmoji(kind: string?, regular: string?): string
	if regular then
		return "⭐"
	end
	return if kind then KIND_EMOJI[kind] or "🙂" else "🙂"
end

-- "Mail carrier 🥉" for a regular, "Lunch Rusher" for a passer-by.
local function whoLine(kind: string?, regular: string?, badge: string?): string
	local reg = Regulars.get(regular)
	if reg then
		local b = badgeEmoji(badge)
		return reg.Job .. (if b ~= "" then " " .. b else "")
	end
	local info = Customers.get(kind)
	return if info then info.Name else "Customer"
end

local function orderEmoji(order: Orders.Order): string
	return "🍔" .. (if order.Fries then "🍟" else "") .. (if order.Drink then "🥤" else "")
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function take()
	if front.Present and front.Ready and StationUI.current() == "Register" then
		Remotes.get("Register"):FireServer("Take")
	end
end

-------------------------------------------------------------------------------------------------
-- The register panel

local function drawCounter()
	if not panel then
		return
	end
	local day = State.Day
	local closed = day == nil or day.Phase == "Closed"
	if front.Present then
		counterEmoji.Text = whoEmoji(front.Kind, front.Regular)
		counterName.Text = front.Name or "Customer"
		counterSub.Text = whoLine(front.Kind, front.Regular, front.Badge)
		counterStatus.Text = if front.Ready then "Ready to order!" else "Walking up to the counter…"
		counterStatus.TextColor3 = if front.Ready then C.Olive else C.Muted
	elseif closed then
		counterEmoji.Text = "🔒"
		counterName.Text = "Closed"
		counterSub.Text = "Open for the day to get customers."
		counterStatus.Text = ""
	else
		counterEmoji.Text = "🕐"
		counterName.Text = "Nobody in line"
		counterSub.Text = if day and day.Phase == "Closing" then "That's everyone for today." else "More customers are on their way."
		counterStatus.Text = ""
	end
	local more = math.max(0, front.Line - 1)
	if more > 0 then
		counterStatus.Text ..= string.format("  ·  🧍 %d more in line", more)
	end
	local ready = front.Present and front.Ready
	Kit.restyle(takeButton, if ready then "primary" else "ghost")
	takeButton.AutoButtonColor = ready
	if StationUI.current() == "Register" then
		StationUI.hint(if ready then "Space or click: take the order" else nil)
	end
end

local function drawPanelDay()
	if not panel then
		return
	end
	local day = State.Day
	panelDay.Text = if day then string.format("Day %d · %d/%d served", day.Day, day.Served, day.Expected) else ""
end

local function readyTickets(): { Types.Ticket }
	local out: { Types.Ticket } = {}
	for _, ticket in State.Tickets do
		if ticket.State == "Ready" then
			table.insert(out, ticket)
		end
	end
	table.sort(out, function(a: Types.Ticket, b: Types.Ticket): boolean
		return a.TakenAt < b.TakenAt
	end)
	return out
end

local function drawReady()
	if not panel then
		return
	end
	clear(readyList)
	local list = readyTickets()
	readyTitle.Text = if #list > 0 then string.format("Ready to serve (%d)", #list) else "Ready to serve"
	if #list == 0 then
		Kit.label(readyList, "Finished orders show up here.", {
			Size = UDim2.new(1, 0, 0, 30),
			Font = F.Body,
			TextSize = 13,
			TextColor3 = C.Muted,
			LayoutOrder = 1,
		})
		return
	end
	for index, ticket in list do
		local row = Kit.panel(readyList, {
			Name = "Ready" .. ticket.Id,
			Size = UDim2.new(1, -8, 0, 40),
			BackgroundColor3 = C.Parchment,
			LayoutOrder = index,
		})
		Kit.label(row, string.format("%s #%d %s", whoEmoji(ticket.Kind, ticket.Regular), ticket.Id, ticket.Name), {
			Position = UDim2.fromOffset(10, 3),
			Size = UDim2.new(1, -100, 0, 18),
			Font = F.Bold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		Kit.label(row, orderEmoji(ticket.Order), {
			Position = UDim2.fromOffset(10, 20),
			Size = UDim2.new(1, -100, 0, 16),
			Font = F.Body,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local button: TextButton
		button = Kit.button(row, "Serve", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(78, 30),
			TextSize = 16,
		}, function()
			if button.Text ~= "Serve" then
				return
			end
			button.Text = "…"
			Remotes.get("Service"):FireServer("Serve", { Ticket = ticket.Id })
			task.delay(2, function()
				if button.Parent then
					button.Text = "Serve"
				end
			end)
		end, "good")
	end
end

-- Shows an order just taken on the ticket card, one line at a time as the customer says it.
local function showSaid(data: { [string]: any })
	if not panel then
		return
	end
	local order = data.Order
	if typeof(order) ~= "table" or typeof(order.Burger) ~= "table" then
		return
	end
	revealToken += 1
	local token = revealToken
	local id = if typeof(data.Ticket) == "number" then data.Ticket else 0
	local name = if typeof(data.Name) == "string" then data.Name else "Customer"
	ticketTitle.Text = string.format("#%d  %s %s", id, whoEmoji(data.Kind, data.Regular), name)
	ticketQuote.Text = if typeof(data.Line) == "string" then '"' .. data.Line .. '"' else ""
	clear(ticketLines)
	local lines = Orders.describe(order :: Orders.Order)
	task.spawn(function()
		for index, line in lines do
			task.wait(LINE_REVEAL)
			if token ~= revealToken then
				return
			end
			local label = Kit.label(ticketLines, line, {
				Size = UDim2.new(1, 0, 0, 19),
				Font = F.Hand,
				TextSize = 19,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextTransparency = 1,
				LayoutOrder = index,
			})
			Kit.tween(label, 0.25, { TextTransparency = 0 })
		end
	end)
end

local function buildPanel()
	panel = StationUI.panel("Register")
	panel.Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y)

	Kit.label(panel, (StationsConfig.Emoji.Register or "") .. " Register", {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 26),
		Font = F.Title,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	panelDay = Kit.label(panel, "", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -24, 0, 20),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	-- Who is at the counter
	local counter = Kit.panel(panel, {
		Name = "Counter",
		Position = UDim2.fromOffset(12, 40),
		Size = UDim2.new(1, -24, 0, 86),
		BackgroundColor3 = C.Parchment,
	})
	counterEmoji = Kit.label(counter, "🕐", {
		Position = UDim2.fromOffset(8, 10),
		Size = UDim2.fromOffset(46, 46),
		Font = F.Body,
		TextScaled = true,
	})
	counterName = Kit.label(counter, "", {
		Position = UDim2.fromOffset(62, 8),
		Size = UDim2.new(1, -70, 0, 22),
		Font = F.Title,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	counterSub = Kit.label(counter, "", {
		Position = UDim2.fromOffset(62, 31),
		Size = UDim2.new(1, -70, 0, 18),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	counterStatus = Kit.label(counter, "", {
		Position = UDim2.fromOffset(10, 60),
		Size = UDim2.new(1, -20, 0, 18),
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	takeButton = Kit.button(panel, "Take order  ·  Space", {
		Position = UDim2.fromOffset(12, 132),
		Size = UDim2.new(1, -24, 0, 46),
		TextSize = 20,
	}, take, "ghost")

	-- The ticket card: the last order taken
	local card = Kit.panel(panel, {
		Name = "TicketCard",
		Position = UDim2.fromOffset(12, 186),
		Size = UDim2.new(1, -24, 0, 128),
		BackgroundColor3 = C.White,
	})
	ticketTitle = Kit.label(card, "No order yet", {
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 20),
		Font = F.Title,
		TextSize = 17,
		TextColor3 = C.Terracotta,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	ticketQuote = Kit.label(card, "Take an order: the ticket prints here.", {
		Position = UDim2.fromOffset(10, 26),
		Size = UDim2.new(1, -20, 0, 18),
		Font = F.Hand,
		TextSize = 17,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	ticketLines = Kit.frame(card, { Position = UDim2.fromOffset(10, 46), Size = UDim2.new(1, -20, 1, -50) })
	Kit.list(ticketLines, Enum.FillDirection.Vertical, 0)

	-- Ready tickets
	readyTitle = Kit.label(panel, "Ready to serve", {
		Position = UDim2.fromOffset(12, 320),
		Size = UDim2.new(1, -24, 0, 20),
		Font = F.Bold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	readyList = Kit.scroll(panel, { Position = UDim2.fromOffset(12, 342), Size = UDim2.new(1, -16, 1, -352) })
	Kit.list(readyList, Enum.FillDirection.Vertical, 6)

	drawCounter()
	drawPanelDay()
	drawReady()
end

-------------------------------------------------------------------------------------------------
-- The day bar, the rename window and notices

local function placeOverlays()
	local atStation = StationUI.current() ~= nil
	dayBar.Visible = State.Day ~= nil and not atStation
	popupHolder.Position = UDim2.new(0.5, 0, 0, if atStation then 102 else 68)
end

local function drawDayBar()
	local day = State.Day
	if not day then
		placeOverlays()
		return
	end
	dayTitle.Text = string.format("📅 Day %d", day.Day)
	if day.Phase == "Closed" then
		dayStatus.Text = string.format("Closed · %d customers today", day.Expected)
	else
		local parts = { string.format("🍔 %d/%d served", day.Served, day.Expected) }
		if day.Queue > 0 then
			table.insert(parts, string.format("🧍 %d in line", day.Queue))
		end
		local ready = #readyTickets()
		if ready > 0 then
			table.insert(parts, string.format("🛎️ %d ready", ready))
		end
		table.insert(parts, "🪙 +" .. Util.commas(day.Tips))
		if day.Phase == "Closing" then
			table.insert(parts, "last orders")
		end
		dayStatus.Text = table.concat(parts, "  ·  ")
	end
	openButton.Visible = day.Phase == "Closed"
	placeOverlays()
end

local function openDay()
	Remotes.get("Service"):FireServer("Open")
end

local function buildDayBar()
	dayBar = Kit.panel(gui, {
		Name = "DayBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
	})
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = dayBar
	local row = Kit.list(dayBar, Enum.FillDirection.Horizontal, 10)
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	dayTitle = Kit.label(dayBar, "", {
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = F.Title,
		TextSize = 20,
		TextWrapped = false,
		LayoutOrder = 1,
	})
	dayStatus = Kit.label(dayBar, "", {
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = F.Body,
		TextSize = 15,
		TextWrapped = false,
		TextColor3 = C.Ink,
		LayoutOrder = 2,
	})
	openButton = Kit.button(dayBar, "🔔 Open for the day", {
		Size = UDim2.fromOffset(172, 32),
		TextSize = 17,
		LayoutOrder = 3,
		Visible = false,
	}, openDay, "primary")
	Kit.button(dayBar, "✏️", {
		Size = UDim2.fromOffset(34, 32),
		TextSize = 16,
		Font = F.Body,
		LayoutOrder = 4,
	}, function()
		renameWindow.toggle()
	end, "ghost")
end

local function buildRenameWindow()
	renameWindow = Kit.window(gui, "Your diner", Vector2.new(420, 270), function()
		local profile = State.Profile
		renameBox.Text = if profile then profile.Name else ""
	end)
	local body = renameWindow.Body
	Kit.label(body, "Name your diner (3 to 24 letters). Everyone on the street sees it over your door.", {
		Size = UDim2.new(1, 0, 0, 40),
		Font = F.Body,
		TextSize = 14,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 11,
	})
	renameBox = Instance.new("TextBox")
	renameBox.Name = "NameBox"
	renameBox.Position = UDim2.fromOffset(0, 46)
	renameBox.Size = UDim2.new(1, 0, 0, 40)
	renameBox.BackgroundColor3 = C.Parchment
	renameBox.BorderSizePixel = 0
	renameBox.Font = F.Bold
	renameBox.TextSize = 18
	renameBox.TextColor3 = C.Ink
	renameBox.PlaceholderText = "My Diner"
	renameBox.PlaceholderColor3 = C.Muted
	renameBox.ClearTextOnFocus = false
	renameBox.Text = ""
	renameBox.ZIndex = 11
	Kit.corner(renameBox, 8)
	Kit.stroke(renameBox, C.Linen, 2)
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft = UDim.new(0, 10)
	inset.PaddingRight = UDim.new(0, 10)
	inset.Parent = renameBox
	renameBox.Parent = body
	Kit.button(body, "✏️ Rename", {
		Position = UDim2.fromOffset(0, 98),
		Size = UDim2.fromOffset(170, 42),
		ZIndex = 11,
	}, function()
		local text = renameBox.Text
		if #text > 0 then
			Remotes.get("Service"):FireServer("Rename", { Name = text })
			renameWindow.close()
		end
	end, "primary")
	Kit.button(body, "🏠 Back to my diner", {
		Position = UDim2.new(1, -200, 0, 98),
		Size = UDim2.fromOffset(200, 42),
		TextSize = 16,
		ZIndex = 11,
	}, function()
		Remotes.get("Service"):FireServer("GoHome")
		renameWindow.close()
	end, "secondary")
end

local function notice(text: string, color: Color3)
	local pill = Kit.panel(noticeHolder, {
		Size = UDim2.fromOffset(0, 38),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = color,
		LayoutOrder = os.clock() * 100 // 1,
	})
	local stroke = pill:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color:Lerp(C.Ink, 0.3)
	end
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = pill
	local label = Kit.label(pill, text, {
		Size = UDim2.fromOffset(0, 38),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = F.Bold,
		TextSize = 16,
		TextColor3 = C.White,
		TextWrapped = false,
	})
	task.delay(NOTICE_TIME, function()
		if not pill.Parent then
			return
		end
		Kit.tween(pill, 0.3, { BackgroundTransparency = 1 })
		Kit.tween(label, 0.3, { TextTransparency = 1 })
		if stroke then
			Kit.tween(stroke, 0.3, { Transparency = 1 })
		end
		task.wait(0.35)
		pill:Destroy()
	end)
end

-------------------------------------------------------------------------------------------------
-- Pop-ups: ratings and reviews, one at a time

local function verdict(total: number): string
	return if total >= 95 then "Perfect!" elseif total >= 90 then "Excellent!" elseif total >= 80 then "Great" elseif total >= 60 then "Good" elseif total >= 40 then "Okay" else "Poor"
end

local function popIn(card: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = card
	Kit.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	return scale
end

local function popOut(card: GuiObject, scale: UIScale)
	Kit.tween(scale, 0.2, { Scale = 0.85 })
	for _, descendant in card:GetDescendants() do
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			Kit.tween(descendant, 0.2, { TextTransparency = 1 })
		end
		if descendant:IsA("Frame") then
			Kit.tween(descendant, 0.2, { BackgroundTransparency = 1 })
		end
	end
	if card:IsA("Frame") then
		Kit.tween(card, 0.2, { BackgroundTransparency = 1 })
	end
	task.wait(0.22)
	card:Destroy()
end

local function showRated(rated: Types.Rated)
	local rows: { string } = {}
	for _, station in SCORE_ROWS do
		if rated.Scores[station] then
			table.insert(rows, station)
		end
	end
	local height = 112 + #rows * 24 + 70 + (if rated.Badge then 24 else 0)
	local card = Kit.panel(popupHolder, {
		Name = "Rated",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(360, height),
	})
	local perfect = rated.Total >= 95
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if perfect then C.Gold else Theme.scoreColor(rated.Total)
		stroke.Thickness = if perfect then 4 else 3
	end
	local scale = popIn(card)

	Kit.label(card, whoEmoji(rated.Kind, rated.Regular), {
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.fromOffset(40, 40),
		TextScaled = true,
	})
	Kit.label(card, rated.Name, {
		Position = UDim2.fromOffset(60, 8),
		Size = UDim2.new(1, -150, 0, 24),
		Font = F.Title,
		TextSize = 21,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Kit.label(card, whoLine(rated.Kind, rated.Regular, nil), {
		Position = UDim2.fromOffset(60, 31),
		Size = UDim2.new(1, -150, 0, 18),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local totalLabel = Kit.label(card, "0", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 2),
		Size = UDim2.fromOffset(84, 44),
		Font = F.Title,
		TextSize = 42,
		TextColor3 = Theme.scoreColor(rated.Total),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	Kit.label(card, verdict(rated.Total), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 44),
		Size = UDim2.fromOffset(110, 16),
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = if perfect then C.Gold else C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local y = 66
	for index, station in rows do
		local score = rated.Scores[station] or 0
		Kit.label(card, SCORE_NAMES[station] or station, {
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.fromOffset(104, 20),
			Font = F.Body,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local bar = Kit.bar(card, Theme.scoreColor(score), {
			Position = UDim2.fromOffset(122, y + 5),
			Size = UDim2.new(1, -184, 0, 10),
		})
		task.delay(0.15 + index * 0.08, function()
			Kit.tween(bar.Fill, 0.45, { Size = UDim2.fromScale(math.clamp(score / 100, 0, 1), 1) })
		end)
		Kit.label(card, tostring(score), {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, y),
			Size = UDim2.fromOffset(44, 20),
			Font = F.Bold,
			TextSize = 14,
			TextColor3 = Theme.scoreColor(score),
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		y += 24
	end

	y += 6
	Kit.label(card, string.format("🪙 +%s tip", Util.commas(rated.Tip)), {
		Position = UDim2.fromOffset(14, y),
		Size = UDim2.new(0.5, -14, 0, 22),
		Font = F.Bold,
		TextSize = 16,
		TextColor3 = C.Gold:Lerp(C.Ink, 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.label(card, string.format("+%s XP", Util.commas(rated.XP)), {
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.new(0.5, -14, 0, 22),
		Font = F.Bold,
		TextSize = 16,
		TextColor3 = C.Olive,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	y += 26
	Kit.label(card, '"' .. rated.Line .. '"', {
		Position = UDim2.fromOffset(14, y),
		Size = UDim2.new(1, -28, 0, 40),
		Font = F.Hand,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	y += 40
	if rated.Badge then
		Kit.label(card, string.format("%s New loyalty badge: %s!", badgeEmoji(rated.Badge), rated.Badge), {
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.new(1, -28, 0, 22),
			Font = F.Bold,
			TextSize = 15,
			TextColor3 = C.Gold:Lerp(C.Ink, 0.2),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
	end

	-- Count the total up.
	local counter = Instance.new("NumberValue")
	counter.Value = 0
	counter.Changed:Connect(function(value: number)
		totalLabel.Text = tostring(math.floor(value + 0.5))
	end)
	Kit.tween(counter, 0.6, { Value = rated.Total })
	if perfect then
		task.delay(0.6, function()
			if card.Parent then
				scale.Scale = 1.08
				Kit.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end)
	end

	local started = os.clock()
	while card.Parent and os.clock() - started < RATED_TIME do
		if #popups > 0 and os.clock() - started > 2.5 then
			break
		end
		task.wait(0.1)
	end
	counter:Destroy()
	if card.Parent then
		popOut(card, scale)
	end
end

local function showReview(review: Review)
	local card = Kit.panel(popupHolder, {
		Name = "Review",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(420, 330),
		BackgroundColor3 = Color3.fromRGB(250, 246, 236),
		Active = true,
	})
	local scale = popIn(card)
	local closed = false
	Kit.label(card, review.Paper, {
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -70, 0, 30),
		Font = F.Title,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Kit.button(card, "×", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(32, 32),
		Font = F.Bold,
	}, function()
		closed = true
	end, "ghost")
	local rule = Instance.new("Frame")
	rule.BackgroundColor3 = C.Ink
	rule.BorderSizePixel = 0
	rule.Position = UDim2.fromOffset(16, 46)
	rule.Size = UDim2.new(1, -32, 0, 2)
	rule.Parent = card
	Kit.label(card, "FOOD · DINER REVIEW", {
		Position = UDim2.fromOffset(16, 52),
		Size = UDim2.new(1, -32, 0, 16),
		Font = F.Bold,
		TextSize = 12,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local profile = State.Profile
	Kit.label(card, string.format("%s visits %s", review.Name, if profile then profile.Name else "your diner"), {
		Position = UDim2.fromOffset(16, 70),
		Size = UDim2.new(1, -32, 0, 26),
		Font = F.Title,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Kit.stars(card, Reviews.stars(review.Total), 5, {
		Position = UDim2.fromOffset(16, 100),
		Size = UDim2.fromOffset(140, 24),
		TextSize = 22,
	})
	Kit.label(card, string.format("Score %d", review.Total), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 102),
		Size = UDim2.fromOffset(120, 20),
		Font = F.Bold,
		TextSize = 14,
		TextColor3 = Theme.scoreColor(review.Total),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	Kit.label(card, review.Text, {
		Position = UDim2.fromOffset(16, 132),
		Size = UDim2.new(1, -32, 1, -146),
		Font = F.Body,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local started = os.clock()
	while card.Parent and not closed and os.clock() - started < REVIEW_TIME do
		task.wait(0.1)
	end
	if card.Parent then
		popOut(card, scale)
	end
end

local function pump()
	if showingPopup then
		return
	end
	local item = table.remove(popups, 1)
	if not item then
		return
	end
	showingPopup = true
	task.spawn(function()
		local ok, err = pcall(function()
			local rated, review = item.Rated, item.Review
			if rated then
				showRated(rated)
			elseif review then
				showReview(review)
			end
		end)
		if not ok then
			warn("[ServiceUI] a pop-up failed: " .. tostring(err))
		end
		showingPopup = false
		pump()
	end)
end

-------------------------------------------------------------------------------------------------
-- The end of the day

local function summaryRow(body: Instance, y: number, left: string, right: string, color: Color3?)
	Kit.label(body, left, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(0.6, 0, 0, 24),
		Font = F.Body,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 11,
	})
	Kit.label(body, right, {
		Position = UDim2.new(0.4, 0, 0, y),
		Size = UDim2.new(0.6, 0, 0, 24),
		Font = F.Bold,
		TextSize = 15,
		TextColor3 = color or C.Ink,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 11,
	})
end

local function tile(body: Instance, x: number, title: string, value: string, sub: string, color: Color3?): Frame
	local frame = Kit.panel(body, {
		Position = UDim2.new(x, if x > 0 then 4 else 0, 0, 0),
		Size = UDim2.new(1 / 3, -6, 0, 96),
		BackgroundColor3 = C.Parchment,
		ZIndex = 11,
	})
	Kit.label(frame, title, {
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 16),
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = C.Muted,
		ZIndex = 11,
	})
	Kit.label(frame, value, {
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 40),
		Font = F.Title,
		TextSize = 34,
		TextColor3 = color or C.Ink,
		ZIndex = 11,
	})
	Kit.label(frame, sub, {
		Position = UDim2.fromOffset(4, 66),
		Size = UDim2.new(1, -8, 0, 22),
		Font = F.Body,
		TextSize = 12,
		TextColor3 = C.Muted,
		ZIndex = 11,
	})
	return frame
end

local function showSummary(summary: Types.Summary)
	local body = summaryWindow.Body
	clear(body)
	summaryWindow.Title.Text = string.format("Day %d is done!", summary.Day)

	tile(body, 0, "Served", tostring(summary.Served), if summary.Walkouts > 0 then string.format("%d walked out", summary.Walkouts) else "nobody walked out")
	local average = tile(body, 1 / 3, "Average score", tostring(summary.Average), "", if summary.Served > 0 then Theme.scoreColor(summary.Average) else C.Muted)
	Kit.stars(average, summary.Average / 20, 5, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 66),
		Size = UDim2.fromOffset(110, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 11,
	})
	tile(body, 2 / 3, "Tips", "🪙 " .. Util.commas(summary.Tips), "from your customers", C.Gold:Lerp(C.Ink, 0.25))

	local y = 108
	summaryRow(body, y, "💼 Day's wage", "🪙 +" .. Util.commas(summary.Wage))
	y += 26
	summaryRow(body, y, "💰 Earned today", "🪙 +" .. Util.commas(summary.Tips + summary.Wage), C.Gold:Lerp(C.Ink, 0.25))
	y += 26
	summaryRow(body, y, "⭐ Rank XP", (if summary.XP >= 0 then "+" else "") .. Util.commas(summary.XP), C.Olive)
	y += 26
	local rankText = if summary.RankAfter > summary.RankBefore
		then string.format("%d, up from %d! 🎉", summary.RankAfter, summary.RankBefore)
		else tostring(summary.RankAfter)
	summaryRow(body, y, "🏅 Rank", rankText)
	y += 26
	local best = summary.Best
	if best then
		summaryRow(body, y, "🏆 Best station", string.format("%s · %d", SCORE_NAMES[best.Station] or best.Station, best.Score), Theme.scoreColor(best.Score))
		y += 26
	end
	if #summary.Unlocked > 0 then
		y += 4
		Kit.label(body, "🍽️ New on the menu", {
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 20),
			Font = F.Bold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 11,
		})
		y += 22
		local strip = Kit.frame(body, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 38), ZIndex = 11 })
		Kit.list(strip, Enum.FillDirection.Horizontal, 10)
		for index, id in summary.Unlocked do
			local item = Menu.get(id)
			local chip = Kit.frame(strip, { Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = index, ZIndex = 11 })
			Kit.icon(chip, id, 34, nil, { ZIndex = 11 })
			Kit.label(chip, if item then item.Name else id, {
				Position = UDim2.fromOffset(40, 0),
				Size = UDim2.fromOffset(0, 36),
				AutomaticSize = Enum.AutomaticSize.X,
				Font = F.Body,
				TextSize = 14,
				TextWrapped = false,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 11,
			})
		end
		y += 42
	end

	Kit.label(body, "Spend your coins on upgrades in the 🛒 shop, then open the next day.", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -52),
		Size = UDim2.new(1, 0, 0, 20),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 11,
	})
	Kit.button(body, string.format("🔔 Open day %d", summary.Day + 1), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(210, 44),
		ZIndex = 11,
	}, function()
		openDay()
		summaryWindow.close()
	end, "primary")
	Kit.button(body, "Later", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(120, 44),
		ZIndex = 11,
	}, function()
		summaryWindow.close()
	end, "ghost")
	summaryWindow.open()
end

-------------------------------------------------------------------------------------------------
-- Events from the server

local function onFront(data: { [string]: any })
	front = {
		Present = data.Present == true,
		Ready = data.Ready == true,
		Name = if typeof(data.Name) == "string" then data.Name else nil,
		Kind = if typeof(data.Kind) == "string" then data.Kind else nil,
		Regular = if typeof(data.Regular) == "string" then data.Regular else nil,
		Badge = if typeof(data.Badge) == "string" then data.Badge else nil,
		Line = if typeof(data.Line) == "number" then data.Line else 0,
	}
	drawCounter()
end

local function onWalkout(data: { [string]: any })
	local name = if typeof(data.Name) == "string" then data.Name else "A customer"
	local ticket = if typeof(data.Ticket) == "number" then string.format(" · ticket #%d thrown away", data.Ticket) else ""
	notice(string.format("😠 %s got tired of waiting and walked out%s", name, ticket), C.Berry)
end

function ServiceUI.init()
	gui = Kit.screen("ServiceUI", 4)
	buildDayBar()
	noticeHolder = Kit.frame(gui, {
		Name = "Notices",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -124),
		Size = UDim2.fromOffset(700, 130),
	})
	local stack = Kit.list(noticeHolder, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
	stack.VerticalAlignment = Enum.VerticalAlignment.Bottom
	popupHolder = Kit.frame(gui, {
		Name = "Popups",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 68),
		Size = UDim2.fromOffset(440, 420),
	})
	Kit.fit(popupHolder, Vector2.new(440, 520))
	summaryWindow = Kit.window(gui, "Day done!", Vector2.new(480, 480))
	buildRenameWindow()
	buildPanel()
end

function ServiceUI.start()
	State.DayChanged:Connect(function()
		drawDayBar()
		drawPanelDay()
		drawCounter()
	end)
	State.TicketsChanged:Connect(function()
		drawReady()
		drawDayBar()
	end)
	StationUI.Changed:Connect(function(station: string?)
		placeOverlays()
		if station == "Register" then
			drawCounter()
			drawReady()
		end
	end)
	StationUI.onInput("Register", function(phase: StationUI.Phase)
		if phase == "Down" then
			take()
		end
	end)

	Remotes.get("StationFx").OnClientEvent:Connect(function(station: any, event: any, data: any)
		if station ~= "Register" or typeof(data) ~= "table" then
			return
		end
		if event == "Front" then
			onFront(data)
		elseif event == "Said" then
			showSaid(data)
		elseif event == "Walkout" then
			onWalkout(data)
		end
	end)
	Remotes.get("Rated").OnClientEvent:Connect(function(rated: any)
		if typeof(rated) == "table" and typeof(rated.Total) == "number" and typeof(rated.Scores) == "table" then
			table.insert(popups, { Rated = rated :: Types.Rated })
			pump()
		end
	end)
	Remotes.get("Review").OnClientEvent:Connect(function(review: any)
		if typeof(review) == "table" and typeof(review.Text) == "string" and typeof(review.Paper) == "string" then
			table.insert(popups, {
				Review = {
					Name = if typeof(review.Name) == "string" then review.Name else "A critic",
					Paper = review.Paper,
					Total = if typeof(review.Total) == "number" then review.Total else 0,
					Text = review.Text,
				},
			})
			pump()
		end
	end)
	Remotes.get("Summary").OnClientEvent:Connect(function(summary: any)
		if typeof(summary) == "table" and typeof(summary.Day) == "number" then
			-- Let the last rating card finish first.
			task.spawn(function()
				local deadline = os.clock() + 6
				while (showingPopup or #popups > 0) and os.clock() < deadline do
					task.wait(0.2)
				end
				showSummary(summary :: Types.Summary)
			end)
		end
	end)

	-- Back to your diner from anywhere (a HUD button, when the HUD is there).
	local hudModule = script.Parent:FindFirstChild("HUD")
	if hudModule and hudModule:IsA("ModuleScript") then
		local ok, HUD = pcall(require, hudModule)
		if ok and typeof(HUD) == "table" and typeof((HUD :: any).addButton) == "function" then
			(HUD :: any).addButton("GoHome", "🏠", "Back to my diner", 90, function()
				Remotes.get("Service"):FireServer("GoHome")
			end)
		end
	end

	-- Enter in the rename box renames.
	renameBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed and #renameBox.Text > 0 and renameWindow.isOpen() then
			Remotes.get("Service"):FireServer("Rename", { Name = renameBox.Text })
			renameWindow.close()
		end
	end)

	drawDayBar()
	drawPanelDay()
	drawReady()
end

return ServiceUI
