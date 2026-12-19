--!strict
-- The Customer Book (C, or the 📖 button at the top right): who comes to your diner.
--   Regulars: every named regular in Config.Regulars. One you have served shows their portrait, name, job
--     and kind, their favourite order as it stands at your rank (Shared.Orders), how often they've visited
--     and their best score, and their loyalty badge with the points still needed for the next one. One you
--     haven't met yet is a dark silhouette, with the rank they start visiting at.
--   Customer kinds: every kind of customer that comes in at your rank so far, what they're like (patience,
--     tips, XP, what they judge hardest, how they order), and when the next kinds arrive.
-- The book redraws when your rank or your regulars change while it is open.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Customers = require(Config:WaitForChild("Customers"))
local Menu = require(Config:WaitForChild("Menu"))
local Regulars = require(Config:WaitForChild("Regulars"))
local Orders = require(Shared:WaitForChild("Orders"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))
local UI = Shared:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local State = require(script.Parent.Parent.State)
local HUD = require(script.Parent.HUD)

local CustomerBook = {}

local C = Theme.Colors
local F = Theme.Fonts

local WINDOW_SIZE = Vector2.new(840, 600)
local PORTRAIT = 92
local SILHOUETTE = C.Night:Lerp(C.Muted, 0.25)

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
local HAT_EMOJI: { [string]: string } = {
	Cap = "🧢",
	Captain = "⚓",
	Sunhat = "👒",
	Visor = "🧢",
	Flower = "🌸",
	Flatcap = "🧢",
	Trucker = "🧢",
	Headphones = "🎧",
	ChefHat = "🍳",
}
local BADGE_EMOJI: { [string]: string } = { Bronze = "🥉", Silver = "🥈", Gold = "🥇" }
local SIZE_NAMES: { [string]: string } = Menu.SizeNames :: any
local STATION_NAMES: { [string]: string } = { Grill = "the grill", Fryer = "the fries", Build = "the build", Drinks = "the drinks" }

local gui: ScreenGui
local window: Kit.Window
local regularsTab: TextButton
local kindsTab: TextButton
local summary: TextLabel
local scroll: ScrollingFrame

local page = "Regulars" -- or "Kinds"
local shownKey: string? = nil -- what the window shows now (it redraws only when this changes)
local wasAtStation = false
local built = false
local started = false

-- "a", "a and b", "a, b and c"
local function listText(names: { string }): string
	if #names <= 1 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- "1 patty", "0–1 toppings", "2–3 patties"
local function amount(pair: { number }, one: string, many: string): string
	local low, high = pair[1], pair[2] or pair[1]
	if low == high then
		return string.format("%d %s", low, if low == 1 then one else many)
	end
	return string.format("%d–%d %s", low, high, many)
end

local function plural(n: number, word: string): string
	return string.format("%d %s%s", n, word, if n == 1 then "" else "s")
end

local function clearPage()
	for _, child in scroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function round(frame: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
end

-- A round blob of colour inside a portrait: its centre (`x`, `y`) and size (`w`, `h`) are fractions of the portrait.
local function blob(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number): Frame
	local frame = Kit.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		BackgroundTransparency = 0,
		BackgroundColor3 = color,
		ZIndex = z,
	})
	round(frame)
	return frame
end

-- A regular's portrait drawn from shapes in their colours (no images), or a dark silhouette until met.
local function portrait(parent: Instance, regular: Regulars.Regular, met: boolean, props: { [string]: any }?): Frame
	local look = regular.Look
	local tile = Kit.frame(parent, {
		Name = "Portrait",
		Size = UDim2.fromOffset(PORTRAIT, PORTRAIT),
		BackgroundTransparency = 0,
		BackgroundColor3 = if met then look.Shirt:Lerp(C.Cream, 0.72) else C.Linen,
		ClipsDescendants = true,
	})
	Kit.corner(tile, 16)
	Kit.stroke(tile, if met then look.Shirt:Lerp(C.Ink, 0.25) else C.Muted, 2)
	blob(tile, 0.5, 1.04, 0.7, 0.62, if met then look.Shirt else SILHOUETTE, 2) -- shoulders
	blob(tile, 0.5, 0.4, 0.5, 0.48, if met then look.Hair else SILHOUETTE, 3) -- hair, behind the head
	blob(tile, 0.5, 0.47, 0.44, 0.46, if met then look.Skin else SILHOUETTE, 4) -- head
	if met then
		blob(tile, 0.42, 0.47, 0.06, 0.07, C.Ink, 5)
		blob(tile, 0.58, 0.47, 0.06, 0.07, C.Ink, 5)
		blob(tile, 0.5, 0.58, 0.14, 0.04, look.Skin:Lerp(C.Terracotta, 0.55), 5) -- a smile
		local hat = look.Hat and HAT_EMOJI[look.Hat]
		if hat then
			Kit.label(tile, hat, {
				Name = "Hat",
				TextScaled = true,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -3, 0, 3),
				Size = UDim2.fromOffset(26, 26),
				ZIndex = 6,
			})
		end
	else
		Kit.label(tile, "?", {
			Name = "Unknown",
			Font = F.Title,
			TextSize = 30,
			TextColor3 = C.Cream,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.44, 0.46),
			ZIndex = 6,
		})
	end
	for key, value in props or {} do
		(tile :: any)[key] = value
	end
	return tile
end

local function text(parent: Instance, value: string, order: number, props: { [string]: any }?): TextLabel
	local label = Kit.label(parent, value, {
		Font = F.Body,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	for key, v in props or {} do
		(label :: any)[key] = v
	end
	return label
end

-- A row card in the list that grows to fit what's in it (at least `minHeight` tall).
local function rowCard(order: number, tint: Color3?, minHeight: number): Frame
	return Kit.panel(scroll, {
		Name = "Row",
		BackgroundColor3 = tint or C.Parchment,
		Size = UDim2.new(1, -12, 0, minHeight),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
end

-------------------------------------------------------------------------------------------------
-- Regulars

local function loyaltyLines(points: number): (string, string, number)
	local badge = Regulars.badge(points)
	local nextBadge: { Name: string, Points: number, TipBonus: number }? = nil
	for _, candidate in Regulars.Loyalty do
		if candidate.Points > points then
			nextBadge = candidate
			break
		end
	end
	local title = if badge
		then string.format("%s %s badge · +%d%% tips", BADGE_EMOJI[badge.Name] or "🏅", badge.Name, math.floor(badge.TipBonus * 100 + 0.5))
		else "No badge yet"
	if not nextBadge then
		return title, string.format("%s points · the top badge!", Util.commas(points)), 1
	end
	local from = if badge then badge.Points else 0
	local fraction = (points - from) / math.max(1, nextBadge.Points - from)
	return title, string.format("%s / %s points to %s", Util.commas(points), Util.commas(nextBadge.Points), nextBadge.Name), fraction
end

local function regularRow(order: number, regular: Regulars.Regular, record: Types.RegularRecord?, rank: number)
	local met = record ~= nil
	local frame = rowCard(order, if met then C.Parchment else C.Cream, PORTRAIT + 24)
	portrait(frame, regular, met, { Position = UDim2.fromOffset(12, 12) })

	local column = Kit.frame(frame, {
		Name = "Text",
		Position = UDim2.fromOffset(12 + PORTRAIT + 14, 10),
		Size = UDim2.new(1, -(12 + PORTRAIT + 14 + 250), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.list(column, Enum.FillDirection.Vertical, 3)
	local padBottom = Instance.new("UIPadding")
	padBottom.PaddingBottom = UDim.new(0, 12)
	padBottom.Parent = column
	local kind = Customers.get(regular.Kind)
	local kindName = if kind then kind.Name else regular.Kind
	text(column, if met then regular.Name else "???", 1, {
		Font = F.Title,
		TextSize = 20,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.new(1, 0, 0, 24),
	})
	text(column, string.format("%s · %s %s", regular.Job, KIND_EMOJI[regular.Kind] or "🙂", kindName), 2, { TextColor3 = C.Muted })

	local side = Kit.frame(frame, {
		Name = "Loyalty",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 12),
		Size = UDim2.fromOffset(230, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.list(side, Enum.FillDirection.Vertical, 5)

	if not record then
		local when = if rank >= regular.Rank
			then "Visits your diner now. Serve them to fill in this page."
			else "🔒 Starts visiting at rank " .. regular.Rank .. "."
		text(column, when, 3, { Font = F.Bold, TextColor3 = if rank >= regular.Rank then C.Olive else C.Muted })
		text(side, "Not met yet", 1, { Font = F.Bold, TextSize = 14, TextColor3 = C.Muted })
		return
	end

	text(column, string.format("\"%s\"", regular.Hello), 3, { Font = F.Hand, TextSize = 16, TextColor3 = C.Ink:Lerp(C.Muted, 0.4) })
	local favorite = Orders.favorite(regular.Id, rank)
	if favorite then
		text(column, "Usually orders:", 4, { Font = F.Bold, TextSize = 12, TextColor3 = C.Muted })
		text(column, table.concat(Orders.describe(favorite), "\n"), 5, { Font = F.Hand, TextSize = 17 })
	end

	text(side, string.format("🍔 %s · best %d", plural(record.Visits, "visit"), math.floor(record.Best + 0.5)), 1, { Font = F.Bold, TextSize = 14 })
	local title, progress, fraction = loyaltyLines(record.Points)
	text(side, title, 2, { Font = F.Bold, TextSize = 14, TextColor3 = C.Ink })
	local bar = Kit.bar(side, C.Gold, { Name = "Loyalty", Size = UDim2.new(1, 0, 0, 10), LayoutOrder = 3 })
	bar.set(fraction)
	text(side, progress, 4, { Font = F.Light, TextSize = 12, TextColor3 = C.Muted })
end

local function regularsPage(profile: Types.Profile?)
	local rank = State.rank()
	local records = if profile then profile.Regulars else {}
	local list = table.clone(Regulars.List)
	table.sort(list, function(a: Regulars.Regular, b: Regulars.Regular): boolean
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return (table.find(Regulars.List, a) or 0) < (table.find(Regulars.List, b) or 0)
	end)
	local met = 0
	for index, regular in list do
		local record: Types.RegularRecord? = records[regular.Id]
		if record then
			met += 1
		end
		regularRow(index, regular, record, rank)
	end
	summary.Text = string.format("Met %d of %d regulars · rank %d", met, #Regulars.List, rank)
end

-------------------------------------------------------------------------------------------------
-- Customer kinds

local function judges(kind: Customers.Kind): string?
	local strict = kind.Strict
	if not strict then
		return nil
	end
	local names: { string } = {}
	for _, station in { "Grill", "Fryer", "Build", "Drinks" } do
		if strict[station] then
			table.insert(names, STATION_NAMES[station])
		end
	end
	if #names == 0 then
		return nil
	end
	if #names >= 4 then
		return "👀 Judges every station extra hard"
	end
	return "👀 Judges " .. listText(names) .. " extra hard"
end

local function habits(kind: Customers.Kind): string
	local parts: { string } = {
		amount(kind.Patties, "patty", "patties"),
		amount(kind.Toppings, "topping", "toppings"),
		amount(kind.Sauces, "sauce", "sauces"),
		string.format("fries %d%% of the time", math.floor(kind.FriesChance * 100 + 0.5)),
		string.format("a drink %d%%", math.floor(kind.DrinkChance * 100 + 0.5)),
	}
	local sizes: { string } = {}
	for _, size in kind.Sizes do
		table.insert(sizes, string.lower(SIZE_NAMES[size] or size))
	end
	table.insert(parts, (if #sizes == 1 then "size " else "sizes ") .. table.concat(sizes, ", "))
	return "🧾 Orders " .. table.concat(parts, " · ")
end

local function itemNames(ids: { string }?): string?
	if not ids or #ids == 0 then
		return nil
	end
	local names: { string } = {}
	for _, id in ids do
		local item = Menu.get(id)
		table.insert(names, if item then item.Name else id)
	end
	return table.concat(names, ", ")
end

local function kindRow(order: number, kind: Customers.Kind)
	local frame = rowCard(order, C.Parchment, 96)
	local tile = Kit.frame(frame, {
		Name = "Tile",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(66, 66),
		BackgroundTransparency = 0,
		BackgroundColor3 = kind.Look.Shirt:Lerp(C.Cream, 0.6),
	})
	Kit.corner(tile, 16)
	Kit.stroke(tile, kind.Look.Shirt:Lerp(C.Ink, 0.25), 2)
	local emoji = Kit.label(tile, KIND_EMOJI[kind.Id] or "🙂", { TextScaled = true, Size = UDim2.fromScale(1, 1) })
	local inset = Instance.new("UIPadding")
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0.17, 0), UDim.new(0.17, 0)
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0.17, 0), UDim.new(0.17, 0)
	inset.Parent = emoji

	local column = Kit.frame(frame, {
		Name = "Text",
		Position = UDim2.fromOffset(12 + 66 + 14, 10),
		Size = UDim2.new(1, -(12 + 66 + 14 + 14), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.list(column, Enum.FillDirection.Vertical, 3)
	local padBottom = Instance.new("UIPadding")
	padBottom.PaddingBottom = UDim.new(0, 12)
	padBottom.Parent = column
	text(column, kind.Name, 1, {
		Font = F.Title,
		TextSize = 19,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.new(1, 0, 0, 24),
	})
	text(column, kind.Blurb, 2, { TextSize = 14 })
	text(column, string.format("Patience ×%s · Tips ×%s · XP ×%s · from rank %d", tostring(kind.Patience), tostring(kind.Tip), tostring(kind.XP), kind.Rank), 3, {
		Font = F.Bold,
		TextSize = 12,
	})
	local notes: { string } = {}
	local judge = judges(kind)
	if judge then
		table.insert(notes, judge)
	end
	if kind.Harsh then
		table.insert(notes, if kind.Harsh >= 2 then "low scores count double" else "low scores count extra")
	end
	if kind.Day then
		table.insert(notes, if kind.Day == 1 then "at most one a day" else string.format("at most %d a day", kind.Day))
	end
	if #notes > 0 then
		local line = table.concat(notes, " · ")
		text(column, string.upper(string.sub(line, 1, 1)) .. string.sub(line, 2), 4, { TextSize = 12, TextColor3 = C.Terracotta })
	end
	text(column, habits(kind), 5, { TextSize = 12, TextColor3 = C.Muted })
	local likes = itemNames(kind.Prefers)
	if likes then
		text(column, "💛 Likes " .. likes, 6, { TextSize = 12, TextColor3 = C.Muted })
	end
	local avoids = itemNames(kind.Avoids)
	if avoids then
		text(column, "🚫 Never orders " .. avoids, 7, { TextSize = 12, TextColor3 = C.Muted })
	end
end

local function kindsPage()
	local rank = State.rank()
	local shown, later = 0, {} :: { number }
	for _, kind in Customers.Kinds do
		if kind.Rank <= rank then
			shown += 1
			kindRow(shown, kind)
		else
			table.insert(later, kind.Rank)
		end
	end
	if #later > 0 then
		table.sort(later)
		local ranks: { string } = {}
		for _, r in later do
			table.insert(ranks, tostring(r))
		end
		local frame = rowCard(1000, C.Cream, 54)
		Kit.label(frame, string.format("🔒 %s still to meet: new kinds come in at rank %s.", plural(#later, "kind of customer"), listText(ranks)), {
			Font = F.Bold,
			TextSize = 14,
			TextColor3 = C.Muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(16, 0),
			Size = UDim2.new(1, -32, 0, 54),
		})
	end
	summary.Text = string.format("%d of %d kinds of customer so far · rank %d", shown, #Customers.Kinds, rank)
end

-------------------------------------------------------------------------------------------------

-- What the window would show now, as a string (redraw only when it changes).
local function keyOf(profile: Types.Profile?): string
	local parts: { string } = { page, tostring(State.rank()) }
	if page == "Regulars" and profile then
		local ids: { string } = {}
		for id, record in profile.Regulars do
			table.insert(ids, string.format("%s:%d:%d:%d", id, record.Visits, record.Points, math.floor(record.Best)))
		end
		table.sort(ids)
		table.insert(parts, table.concat(ids, ","))
	end
	return table.concat(parts, "|")
end

local function redraw(force: boolean?)
	if not built or not window.isOpen() then
		return
	end
	local profile = State.Profile
	local key = keyOf(profile)
	if not force and key == shownKey then
		return
	end
	shownKey = key
	Kit.restyle(regularsTab, if page == "Regulars" then "primary" else "secondary")
	Kit.restyle(kindsTab, if page == "Kinds" then "primary" else "secondary")
	clearPage()
	if page == "Regulars" then
		regularsPage(profile)
	else
		kindsPage()
	end
end

local function setPage(name: string)
	if page == name then
		return
	end
	page = name
	scroll.CanvasPosition = Vector2.zero
	redraw(true)
end

local function build()
	if built then
		return
	end
	built = true
	gui = Kit.screen("CustomerBook", 20)
	window = Kit.window(gui, "📖 Customer Book", WINDOW_SIZE, function()
		redraw(true)
	end)
	local body = window.Body
	local top = Kit.frame(body, { Name = "Top", Size = UDim2.new(1, 0, 0, 40) })
	Kit.list(top, Enum.FillDirection.Horizontal, 8)
	regularsTab = Kit.button(top, "⭐ Regulars", { Size = UDim2.fromOffset(150, 38), TextSize = 16, LayoutOrder = 1 }, function()
		setPage("Regulars")
	end, "primary")
	kindsTab = Kit.button(top, "🚪 Customer kinds", { Size = UDim2.fromOffset(190, 38), TextSize = 16, LayoutOrder = 2 }, function()
		setPage("Kinds")
	end, "secondary")
	summary = Kit.label(body, "", {
		Name = "Summary",
		Font = F.Bold,
		TextSize = 14,
		TextColor3 = C.Muted,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(1, -360, 0, 38),
	})
	scroll = Kit.scroll(body, { Name = "List", Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50) })
	Kit.list(scroll, Enum.FillDirection.Vertical, 8)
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

function CustomerBook.open()
	build()
	if not window.isOpen() then
		window.open()
	end
end

function CustomerBook.toggle()
	build()
	window.toggle()
end

function CustomerBook.init()
	build()
end

function CustomerBook.start()
	if started then
		return
	end
	started = true
	HUD.addButton("CustomerBook", "📖", "Customer Book (C)", 20, CustomerBook.toggle)
	State.ProfileChanged:Connect(function()
		if window.isOpen() then
			redraw(false)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.C then
			CustomerBook.toggle()
		end
	end)

	-- Stepping up to a station closes the book (the station's view takes the screen).
	local StationUI = stationUI()
	if StationUI then
		wasAtStation = StationUI.current() ~= nil
		StationUI.Changed:Connect(function(station: string?)
			local atStation = station ~= nil
			if atStation and not wasAtStation and window.isOpen() then
				window.close()
			end
			wasAtStation = atStation
		end)
	end
end

return CustomerBook
