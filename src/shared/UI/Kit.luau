-- Builders for Wild Table's interface, so every screen looks the same (docs/CONTRACT.md, "UI"). Client only.
-- Every builder takes a parent, then a table of properties that are set on the made instance last (so they
-- override the defaults).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)
local Items = require(script.Parent.Parent.Config.Items)

local Kit = {}
local C = Theme.Colors
local F = Theme.Fonts

local function apply(instance: Instance, props: { [string]: any }?)
	for key, value in props or {} do
		(instance :: any)[key] = value
	end
end

-- A ScreenGui in the player's PlayerGui.
function Kit.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 0
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function Kit.corner(instance: GuiObject, radius: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or Theme.Corner)
	corner.Parent = instance
	return corner
end

function Kit.stroke(instance: GuiObject, color: Color3?, thickness: number?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or C.Linen
	stroke.Thickness = thickness or 2
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = instance
	return stroke
end

function Kit.padding(instance: GuiObject, pixels: number?)
	local padding = Instance.new("UIPadding")
	local p = UDim.new(0, pixels or Theme.Padding)
	padding.PaddingTop, padding.PaddingBottom, padding.PaddingLeft, padding.PaddingRight = p, p, p, p
	padding.Parent = instance
	return padding
end

-- A list layout. `align` centres or ends the items across the direction of the list.
function Kit.list(instance: GuiObject, direction: Enum.FillDirection?, spacing: number?, align: Enum.HorizontalAlignment?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction or Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, spacing or 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if align then
		layout.HorizontalAlignment = align
	end
	layout.Parent = instance
	return layout
end

function Kit.grid(instance: GuiObject, cell: Vector2, spacing: number?): UIGridLayout
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(cell.X, cell.Y)
	layout.CellPadding = UDim2.fromOffset(spacing or 8, spacing or 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = instance
	return layout
end

-- A plain frame with no background.
function Kit.frame(parent: Instance?, props: { [string]: any }?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	apply(frame, props)
	frame.Parent = parent
	return frame
end

-- A cream card with rounded corners and a soft border.
function Kit.panel(parent: Instance?, props: { [string]: any }?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = C.Cream
	frame.BorderSizePixel = 0
	Kit.corner(frame)
	Kit.stroke(frame, C.Linen, 2)
	apply(frame, props)
	frame.Parent = parent
	return frame
end

function Kit.label(parent: Instance?, text: string, props: { [string]: any }?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = F.Body
	label.TextColor3 = C.Ink
	label.TextSize = 16
	label.TextWrapped = true
	label.Text = text
	label.Size = UDim2.new(1, 0, 0, 22)
	apply(label, props)
	label.Parent = parent
	return label
end

export type ButtonStyle = "primary" | "secondary" | "good" | "danger" | "ghost"
local STYLES: { [string]: { Back: Color3, Text: Color3, Stroke: Color3 } } = {
	primary = { Back = C.Terracotta, Text = C.White, Stroke = Color3.fromRGB(160, 76, 42) },
	secondary = { Back = C.Parchment, Text = C.Ink, Stroke = C.Linen },
	good = { Back = C.Olive, Text = C.White, Stroke = Color3.fromRGB(84, 98, 42) },
	danger = { Back = C.Berry, Text = C.White, Stroke = Color3.fromRGB(122, 40, 60) },
	ghost = { Back = C.Cream, Text = C.Muted, Stroke = C.Linen },
}

-- A rounded button. `onClick` runs on Activated.
function Kit.button(parent: Instance?, text: string, props: { [string]: any }?, onClick: (() -> ())?, style: ButtonStyle?): TextButton
	local look = STYLES[style or "primary"]
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = look.Back
	button.BorderSizePixel = 0
	button.Font = F.Title
	button.TextColor3 = look.Text
	button.TextSize = 18
	button.Text = text
	button.Size = UDim2.fromOffset(160, 40)
	Kit.corner(button, 8)
	Kit.stroke(button, look.Stroke, 2)
	apply(button, props)
	button.Parent = parent
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

-- Repaints a button made with Kit.button in another style (e.g. selected / not).
function Kit.restyle(button: TextButton, style: ButtonStyle)
	local look = STYLES[style]
	button.BackgroundColor3 = look.Back
	button.TextColor3 = look.Text
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = look.Stroke
	end
end

-- An ingredient's icon: a coloured rounded tile with its emoji, and its quality stars underneath when
-- `stars` is given. Size is the tile's side in pixels.
function Kit.icon(parent: Instance?, itemId: string, size: number, stars: number?, props: { [string]: any }?): Frame
	local item = Items.get(itemId)
	local tile = Instance.new("Frame")
	tile.Name = "Icon_" .. itemId
	tile.Size = UDim2.fromOffset(size, size)
	tile.BackgroundColor3 = if item then item.Color:Lerp(C.Cream, 0.45) else C.Parchment
	tile.BorderSizePixel = 0
	Kit.corner(tile, math.floor(size * 0.22))
	Kit.stroke(tile, if item then item.Color:Lerp(C.Ink, 0.25) else C.Linen, math.max(1, math.floor(size / 28)))
	local emoji = Instance.new("TextLabel")
	emoji.Name = "Emoji"
	emoji.BackgroundTransparency = 1
	emoji.Size = UDim2.fromScale(1, 1)
	emoji.Position = UDim2.fromScale(0, if stars then -0.08 else 0)
	emoji.Font = F.Body
	emoji.TextScaled = true
	emoji.Text = if item then item.Emoji else "?"
	emoji.TextColor3 = C.Ink
	local pad = Instance.new("UIPadding")
	local inset = UDim.new(0.16, 0)
	pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = inset, inset, inset, inset
	pad.Parent = emoji
	emoji.Parent = tile
	if stars then
		local row = Instance.new("TextLabel")
		row.Name = "Stars"
		row.BackgroundTransparency = 1
		row.AnchorPoint = Vector2.new(0.5, 1)
		row.Position = UDim2.new(0.5, 0, 1, -1)
		row.Size = UDim2.new(1, 0, 0.26, 0)
		row.Font = F.Bold
		row.TextScaled = true
		row.Text = string.rep("★", math.clamp(stars, 1, 3))
		row.TextColor3 = Theme.QualityColors[math.clamp(stars, 1, 3)]
		row.TextStrokeColor3 = C.Ink
		row.TextStrokeTransparency = 0.6
		row.Parent = tile
	end
	apply(tile, props)
	tile.Parent = parent
	return tile
end

-- A row of rating stars (★★★☆☆) in gold.
function Kit.stars(parent: Instance?, n: number, max: number?, props: { [string]: any }?): TextLabel
	local total = max or 5
	local filled = math.clamp(math.floor(n + 0.5), 0, total)
	local label = Kit.label(parent, string.rep("★", filled) .. string.rep("☆", total - filled), {
		Font = F.Bold,
		TextColor3 = C.Gold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(110, 22),
	})
	apply(label, props)
	return label
end

export type Bar = { Frame: Frame, Fill: Frame, set: (fraction: number, color: Color3?) -> () }

-- A rounded progress bar.
function Kit.bar(parent: Instance?, color: Color3?, props: { [string]: any }?): Bar
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = C.Linen
	frame.BorderSizePixel = 0
	frame.Size = UDim2.new(1, 0, 0, 10)
	Kit.corner(frame, 6)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = color or C.Olive
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	Kit.corner(fill, 6)
	fill.Parent = frame
	apply(frame, props)
	frame.Parent = parent
	return {
		Frame = frame,
		Fill = fill,
		set = function(fraction: number, newColor: Color3?)
			fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
			if newColor then
				fill.BackgroundColor3 = newColor
			end
		end,
	}
end

-- A scrolling area that grows its canvas to fit what is inside it.
function Kit.scroll(parent: Instance?, props: { [string]: any }?): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = C.Linen
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	apply(scroll, props)
	scroll.Parent = parent
	return scroll
end

-- Shrinks `frame` to fit the screen (a UIScale), keeping its design size `size` at most at scale 1.
function Kit.fit(frame: GuiObject, size: Vector2, margin: number?)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function update()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local m = margin or 24
		scale.Scale = math.clamp(math.min((viewport.X - m) / size.X, (viewport.Y - m) / size.Y), 0.45, 1)
	end
	update()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return scale
end

export type Window = { Frame: Frame, Body: Frame, Title: TextLabel, open: () -> (), close: () -> (), toggle: () -> (), isOpen: () -> boolean }

local openWindows: { [Frame]: Window } = {}

-- A centred window with a title bar and a close button, hidden until opened. Opening one window closes
-- the others (one window at a time). The body is where the caller builds its contents.
function Kit.window(gui: ScreenGui, title: string, size: Vector2, onOpen: (() -> ())?, onClose: (() -> ())?): Window
	local frame = Kit.panel(gui, {
		Name = "Window_" .. string.gsub(title, "%W", ""),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		Visible = false,
		ZIndex = 10,
		Active = true,
	})
	Kit.fit(frame, size)
	local header = Kit.frame(frame, { Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.Parchment, BackgroundTransparency = 0, ZIndex = 10 })
	Kit.corner(header)
	local titleLabel = Kit.label(header, title, {
		Font = F.Title,
		TextSize = 26,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 11,
	})
	local body = Kit.frame(frame, { Name = "Body", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), ZIndex = 10 })
	Kit.padding(body, 14)
	local window: Window
	local function close()
		if not frame.Visible then
			return
		end
		frame.Visible = false
		openWindows[frame] = nil
		if onClose then
			onClose()
		end
	end
	local function open()
		for other, w in openWindows do
			if other ~= frame then
				w.close()
			end
		end
		frame.Visible = true
		openWindows[frame] = window
		if onOpen then
			onOpen()
		end
	end
	window = {
		Frame = frame,
		Body = body,
		Title = titleLabel,
		open = open,
		close = close,
		toggle = function()
			if frame.Visible then
				close()
			else
				open()
			end
		end,
		isOpen = function()
			return frame.Visible
		end,
	}
	Kit.button(header, "×", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		TextSize = 18,
		Font = F.Bold,
		ZIndex = 11,
	}, close, "ghost")
	return window
end

-- Closes whatever window is open (Escape, or another UI taking over). Returns true if one was open.
function Kit.closeWindows(): boolean
	local any = false
	for _, window in openWindows do
		window.close()
		any = true
	end
	return any
end

function Kit.anyWindowOpen(): boolean
	return next(openWindows) ~= nil
end

function Kit.tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?): Tween
	local tween = TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	tween:Play()
	return tween
end

return Kit
