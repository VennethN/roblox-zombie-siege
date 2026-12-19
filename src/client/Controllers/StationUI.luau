-- The frame every station works in (docs/CONTRACT.md, "Stations"). When the server puts you at a station
-- (your "Station" attribute), this module:
--   * moves the camera to the station's close-up view (the diner's Cameras folder) and hides your character,
--   * shows the station tabs along the bottom (keys 1-5, Q to step away) with how many tickets need each,
--   * shows the open tickets along the top; you pick the one you're working on for this station,
--   * shows the picked ticket's order on the left, and gives each station a panel on the right,
--   * passes your clicks and holds on the 3D equipment to the station's controller (StationUI.onInput).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local Orders = require(Shared.Orders)
local Menu = require(Shared.Config.Menu)
local Customers = require(Shared.Config.Customers)
local StationsConfig = require(Shared.Config.Stations)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local Types = require(Shared.Types)
local State = require(script.Parent.Parent.State)

local StationUI = {}
local C = Theme.Colors
local F = Theme.Fonts

StationUI.Changed = Signal.new() -- (station: string?) you started or stopped working a station
StationUI.Selected = Signal.new() -- (station: string, ticketId: number?) the ticket picked for a station changed

export type Phase = "Down" | "Up"
export type InputHandler = (phase: Phase, part: BasePart?, position: Vector3?, source: "Pointer" | "Key") -> ()

local LocalPlayer = Players.LocalPlayer
local current: string? = nil
local selected: { [string]: number } = {}
local handlers: { [string]: InputHandler } = {}
local panels: { [string]: Frame } = {}

local gui: ScreenGui
local tabs: { [string]: TextButton } = {}
local badges: { [string]: TextLabel } = {}
local strip: Frame
local orderCard: Frame
local orderTitle: TextLabel
local orderLines: TextLabel
local stackList: Frame
local hintLabel: TextLabel
local root: Frame

local savedCamera: { Type: Enum.CameraType, Fov: number }? = nil
local cameraTween: Tween? = nil

-- The part each station needs a ticket for ("Register" has no part).
local PART_OF = { Grill = "Grill", Fryer = "Fryer", Build = "Build", Drinks = "Drinks" }

-------------------------------------------------------------------------------------------------
-- Public API

-- The station you're working at, or nil.
function StationUI.current(): string?
	return current
end

-- Ask the server to put you at `station` (it checks the diner is yours).
function StationUI.enter(station: string)
	Remotes.get("Station"):FireServer("Enter", { Station = station })
end

function StationUI.exit()
	Remotes.get("Station"):FireServer("Exit")
end

-- The ticket picked for `station`, or nil.
function StationUI.selected(station: string): number?
	local id = selected[station]
	if id and State.ticket(id) then
		return id
	end
	return nil
end

function StationUI.select(station: string, ticketId: number?)
	if selected[station] == ticketId then
		return
	end
	selected[station] = ticketId
	StationUI.Selected:Fire(station, ticketId)
	StationUI.refresh()
end

-- The right-hand panel for `station` (made on first use; shown only while you work there).
function StationUI.panel(station: string): Frame
	local panel = panels[station]
	if panel then
		return panel
	end
	panel = Kit.panel(root, {
		Name = "Panel_" .. station,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 10),
		Size = UDim2.fromOffset(300, 360),
		Visible = false,
	})
	panels[station] = panel
	return panel
end

-- Your handler for clicks and holds while you work at `station`. Phase "Down"/"Up" for the left mouse
-- button or a touch (with the 3D part and point under it) and for Space (source "Key", no part).
function StationUI.onInput(station: string, handler: InputHandler)
	handlers[station] = handler
end

-- A line of help along the bottom (nil to clear).
function StationUI.hint(text: string?)
	hintLabel.Text = text or ""
	hintLabel.Visible = text ~= nil and text ~= ""
end

-- The 3D part and point under the mouse (or a screen point), ignoring characters.
function StationUI.pointer(screen: Vector2?): (BasePart?, Vector3?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil, nil
	end
	local point = screen or UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 80, params)
	if hit and hit.Instance:IsA("BasePart") then
		return hit.Instance, hit.Position
	end
	return nil, nil
end

-- The synchronised clock timing actions are measured on (send it as `At`).
function StationUI.now(): number
	return Workspace:GetServerTimeNow()
end

-- Your diner's Model.
function StationUI.diner(): Model?
	return State.diner()
end

-- The camera view of `station` in your diner (the Cameras folder part), or nil.
function StationUI.cameraFor(station: string): CFrame?
	local diner = State.diner()
	local cameras = diner and diner:FindFirstChild("Cameras")
	local part = cameras and cameras:FindFirstChild(station)
	return if part and part:IsA("BasePart") then part.CFrame else nil
end

-------------------------------------------------------------------------------------------------
-- Tickets: which ones need a station, the strip and the order card

local function needs(ticket: Types.Ticket, station: string): boolean
	local part = PART_OF[station]
	if not part then
		return ticket.State == "Waiting" or ticket.State == "Ready"
	end
	local stations = Orders.stations(ticket.Order)
	return stations[part] == true and not (ticket.Done :: any)[part]
end

local function openTickets(): { Types.Ticket }
	local out = {}
	for _, ticket in State.Tickets do
		if ticket.State ~= "Served" then
			table.insert(out, ticket)
		end
	end
	table.sort(out, function(a, b)
		return a.TakenAt < b.TakenAt
	end)
	return out
end

-- Picks a sensible ticket for `station` when none (or a finished one) is picked.
local function autoSelect(station: string)
	local id = selected[station]
	local ticket = State.ticket(id)
	if ticket and ticket.State ~= "Served" and (needs(ticket, station) or station == "Register") then
		return
	end
	for _, candidate in openTickets() do
		if needs(candidate, station) then
			StationUI.select(station, candidate.Id)
			return
		end
	end
	if ticket == nil or ticket.State == "Served" then
		StationUI.select(station, nil)
	end
end

local stripCards: { Frame } = {}

local function emojiFor(ticket: Types.Ticket): string
	if ticket.Regular then
		return "⭐"
	end
	local kind = Customers.get(ticket.Kind)
	return if kind and kind.Id == "critic" then "📝" elseif kind and kind.Id == "celebrity" then "🕶️" else "🙂"
end

local function drawStrip()
	for _, card in stripCards do
		card:Destroy()
	end
	table.clear(stripCards)
	local station = current
	for index, ticket in openTickets() do
		local isPicked = station ~= nil and selected[station] == ticket.Id
		local card = Kit.panel(strip, {
			Name = "Ticket" .. ticket.Id,
			LayoutOrder = index,
			Size = UDim2.fromOffset(150, 78),
			BackgroundColor3 = if isPicked then C.Parchment else C.Cream,
		})
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isPicked then C.Terracotta else C.Linen
			stroke.Thickness = if isPicked then 3 else 2
		end
		Kit.label(card, string.format("%s #%d %s", emojiFor(ticket), ticket.Id, ticket.Name), {
			Position = UDim2.fromOffset(8, 4),
			Size = UDim2.new(1, -16, 0, 20),
			Font = F.Bold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local parts = {}
		local stations = Orders.stations(ticket.Order)
		for _, part in { "Grill", "Fryer", "Build", "Drinks" } do
			if stations[part] then
				local done = (ticket.Done :: any)[part]
				table.insert(parts, (if done then "✓ " else "") .. (StationsConfig.Emoji[part] or part))
			end
		end
		Kit.label(card, if ticket.State == "Ready" then "READY TO SERVE" else table.concat(parts, "  "), {
			Position = UDim2.fromOffset(8, 26),
			Size = UDim2.new(1, -16, 0, 22),
			Font = if ticket.State == "Ready" then F.Title else F.Body,
			TextSize = if ticket.State == "Ready" then 15 else 14,
			TextColor3 = if ticket.State == "Ready" then C.Olive else C.Ink,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local bar = Kit.bar(card, C.Olive, { Position = UDim2.new(0, 8, 1, -16), Size = UDim2.new(1, -16, 0, 8) })
		card:SetAttribute("TakenAt", ticket.TakenAt)
		card:SetAttribute("Patience", ticket.Patience)
		bar.Frame.Name = "Patience"
		local button = Instance.new("TextButton")
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Size = UDim2.fromScale(1, 1)
		button.ZIndex = 5
		button.Parent = card
		button.Activated:Connect(function()
			if current then
				StationUI.select(current, ticket.Id)
			end
		end)
		table.insert(stripCards, card)
	end
end

local function drawOrder()
	for _, child in stackList:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	local station = current
	local ticket = if station then State.ticket(StationUI.selected(station)) else nil
	orderCard.Visible = station ~= nil
	if not ticket then
		orderTitle.Text = "No ticket picked"
		orderLines.Text = if #State.Tickets == 0 then "Take an order at the register." else "Pick a ticket along the top."
		return
	end
	orderTitle.Text = string.format("#%d  %s", ticket.Id, ticket.Name)
	orderLines.Text = table.concat(Orders.describe(ticket.Order), "\n")
	-- The burger from the top bun down, so it reads like the real thing.
	local sequence = Orders.buildSequence(ticket.Order.Burger)
	for index = #sequence, 1, -1 do
		local item = Menu.get(sequence[index])
		local row = Kit.frame(stackList, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = #sequence - index + 1 })
		Kit.icon(row, sequence[index], 20, nil, { Position = UDim2.fromOffset(0, 1) })
		local name = if item then item.Name else sequence[index]
		if item and item.Category == "Patty" then
			name ..= " · " .. ticket.Order.Burger.Doneness
		end
		Kit.label(row, name, {
			Position = UDim2.fromOffset(26, 0),
			Size = UDim2.new(1, -26, 1, 0),
			TextSize = 13,
			Font = F.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
	end
end

local function drawTabs()
	local open = openTickets()
	for station, button in tabs do
		local count = 0
		for _, ticket in open do
			if station == "Register" then
				if ticket.State == "Ready" then
					count += 1
				end
			elseif needs(ticket, station) then
				count += 1
			end
		end
		local day = State.Day
		if station == "Register" and day then
			count += day.Queue
		end
		local badge = badges[station]
		badge.Text = tostring(count)
		badge.Visible = count > 0
		Kit.restyle(button, if current == station then "primary" else "secondary")
	end
end

-- Redraws the tabs, the ticket strip and the order card.
function StationUI.refresh()
	if not gui then
		return
	end
	if current then
		autoSelect(current)
	end
	drawTabs()
	drawStrip()
	drawOrder()
end

-------------------------------------------------------------------------------------------------
-- Camera and character

local function setCharacterHidden(hidden: boolean)
	local character = LocalPlayer.Character
	if not character then
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") or part:IsA("Decal") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function focusCamera(station: string?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	if station then
		local view = StationUI.cameraFor(station)
		if not view then
			return
		end
		if not savedCamera then
			savedCamera = { Type = camera.CameraType, Fov = camera.FieldOfView }
		end
		camera.CameraType = Enum.CameraType.Scriptable
		cameraTween = Kit.tween(camera, 0.35, { CFrame = view, FieldOfView = 50 }) :: any
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	elseif savedCamera then
		camera.CameraType = savedCamera.Type
		camera.FieldOfView = savedCamera.Fov
		savedCamera = nil
		local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function onStationAttribute()
	local station = LocalPlayer:GetAttribute("Station")
	local nextStation = if typeof(station) == "string" then station else nil
	if nextStation == current then
		return
	end
	current = nextStation
	root.Visible = current ~= nil
	for id, panel in panels do
		panel.Visible = id == current
	end
	setCharacterHidden(current ~= nil)
	focusCamera(current)
	StationUI.hint(nil)
	StationUI.refresh()
	StationUI.Changed:Fire(current)
end

-------------------------------------------------------------------------------------------------
-- Building the frame

local function build()
	gui = Kit.screen("StationUI", 5)
	root = Kit.frame(gui, { Name = "Root", Visible = false })

	-- Tabs along the bottom
	local bar = Kit.frame(root, {
		Name = "Tabs",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(6 * 112 + 5 * 8, 52),
	})
	Kit.list(bar, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for index, station in StationsConfig.Order do
		local button = Kit.button(bar, string.format("%d  %s %s", index, StationsConfig.Emoji[station] or "", StationsConfig.Names[station] or station), {
			Size = UDim2.fromOffset(112, 48),
			TextSize = 16,
			LayoutOrder = index,
		}, function()
			StationUI.enter(station)
		end, "secondary")
		local badge = Kit.label(button, "0", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 0,
			BackgroundColor3 = C.Terracotta,
			TextColor3 = C.White,
			Font = F.Bold,
			TextSize = 13,
			Visible = false,
			ZIndex = 3,
		})
		Kit.corner(badge, 12)
		tabs[station] = button
		badges[station] = badge
	end
	Kit.button(bar, "Q  Step away", { Size = UDim2.fromOffset(112, 48), TextSize = 15, LayoutOrder = 99 }, function()
		StationUI.exit()
	end, "ghost")

	-- Tickets along the top
	strip = Kit.frame(root, {
		Name = "Tickets",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.new(1, -440, 0, 82),
	})
	Kit.list(strip, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)

	-- The picked ticket's order on the left
	orderCard = Kit.panel(root, {
		Name = "Order",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 10),
		Size = UDim2.fromOffset(250, 380),
	})
	orderTitle = Kit.label(orderCard, "", {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 26),
		Font = F.Title,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	orderLines = Kit.label(orderCard, "", {
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.new(1, -24, 0, 92),
		Font = F.Hand,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	stackList = Kit.frame(orderCard, { Position = UDim2.fromOffset(12, 134), Size = UDim2.new(1, -24, 1, -146) })
	Kit.list(stackList, Enum.FillDirection.Vertical, 2)

	hintLabel = Kit.label(root, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -74),
		Size = UDim2.fromOffset(640, 28),
		Font = F.Bold,
		TextSize = 17,
		TextColor3 = C.White,
		TextStrokeTransparency = 0.35,
		Visible = false,
	})
end

-------------------------------------------------------------------------------------------------
-- Input

local function isPrimary(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function dispatch(phase: Phase, input: InputObject)
	local station = current
	local handler = station and handlers[station]
	if not handler then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space then
		task.spawn(handler, phase, nil, nil, "Key")
		return
	end
	local screen = if input.UserInputType == Enum.UserInputType.Touch then Vector2.new(input.Position.X, input.Position.Y) else nil
	local part, position = StationUI.pointer(screen)
	task.spawn(handler, phase, part, position, "Pointer")
end

local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }

function StationUI.init()
	build()
end

function StationUI.start()
	LocalPlayer:GetAttributeChangedSignal("Station"):Connect(onStationAttribute)
	LocalPlayer.CharacterAdded:Connect(function()
		task.defer(onStationAttribute)
	end)
	State.TicketsChanged:Connect(function()
		StationUI.refresh()
	end)
	State.DayChanged:Connect(function()
		drawTabs()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not current then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q and not processed then
			StationUI.exit()
			return
		end
		for index, key in KEYS do
			if input.KeyCode == key and not processed then
				StationUI.enter(StationsConfig.Order[index])
				return
			end
		end
		if processed then
			return
		end
		if isPrimary(input) or input.KeyCode == Enum.KeyCode.Space then
			dispatch("Down", input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if current and (isPrimary(input) or input.KeyCode == Enum.KeyCode.Space) then
			dispatch("Up", input)
		end
	end)
	-- Patience bars on the ticket strip.
	RunService.RenderStepped:Connect(function()
		if not current then
			return
		end
		local now = StationUI.now()
		for _, card in stripCards do
			local takenAt = card:GetAttribute("TakenAt")
			local patience = card:GetAttribute("Patience")
			local bar = card:FindFirstChild("Patience")
			local fill = bar and bar:FindFirstChild("Fill")
			if typeof(takenAt) == "number" and typeof(patience) == "number" and fill and fill:IsA("Frame") then
				local left = 1 - math.clamp((now - takenAt) / math.max(1, patience), 0, 1)
				fill.Size = UDim2.fromScale(left, 1)
				fill.BackgroundColor3 = if left > 0.5 then C.Olive elseif left > 0.2 then C.Gold else C.Berry
			end
		end
	end)
	onStationAttribute()
end

return StationUI
