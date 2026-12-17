-- Helpers that build the game's UI in code with one grounded style: dark charcoal panels with a thin
-- bone-white outline and small amber corner marks, condensed headings, a typewriter face for found notes.
local Players = game:GetService("Players")

local UIKit = {}

UIKit.Colors = {
	Panel = Color3.fromRGB(14, 15, 14),
	PanelLight = Color3.fromRGB(30, 31, 29),
	Text = Color3.fromRGB(232, 226, 210),
	Muted = Color3.fromRGB(150, 146, 132),
	Accent = Color3.fromRGB(232, 178, 82),
	Orange = Color3.fromRGB(226, 128, 60),
	Good = Color3.fromRGB(132, 196, 120),
	Shield = Color3.fromRGB(150, 180, 200),
	Stamina = Color3.fromRGB(214, 196, 120),
	Bad = Color3.fromRGB(214, 84, 64),
	Gold = Color3.fromRGB(238, 196, 96),
	Bone = Color3.fromRGB(214, 206, 186),
}

UIKit.Fonts = {
	Title = Enum.Font.Oswald,
	Heading = Enum.Font.Oswald,
	Body = Enum.Font.GothamMedium,
	Light = Enum.Font.Gotham,
	Mono = Enum.Font.RobotoMono,
	Note = Enum.Font.SpecialElite,
}

function UIKit.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 0
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function UIKit.corner(inst: GuiObject, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 4)
	corner.Parent = inst
end

function UIKit.stroke(inst: GuiObject, color: Color3?, thickness: number?, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UIKit.Colors.Accent
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0.55
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = inst
	return stroke
end

function UIKit.padding(inst: GuiObject, pixels: number)
	local padding = Instance.new("UIPadding")
	local p = UDim.new(0, pixels)
	padding.PaddingTop, padding.PaddingBottom, padding.PaddingLeft, padding.PaddingRight = p, p, p, p
	padding.Parent = inst
end

function UIKit.list(inst: GuiObject, direction: Enum.FillDirection, spacing: number, align: Enum.HorizontalAlignment?)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.Padding = UDim.new(0, spacing)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = align or Enum.HorizontalAlignment.Left
	layout.Parent = inst
	return layout
end

function UIKit.frame(parent: Instance, props: { [string]: any }?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = UIKit.Colors.Panel
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	frame.Parent = parent
	return frame
end

-- Controllers: a menu that opens while the player last used a gamepad selects its first button, so the
-- stick can move between buttons and A presses them; closing the menu lets go of the selection.
local function usingGamepad(): boolean
	local last = game:GetService("UserInputService"):GetLastInputType()
	return last == Enum.UserInputType.Gamepad1
		or last == Enum.UserInputType.Gamepad2
		or last == Enum.UserInputType.Gamepad3
		or last == Enum.UserInputType.Gamepad4
end

function UIKit.focusFirst(menu: GuiObject)
	if not usingGamepad() then
		return
	end
	local best: GuiButton? = nil
	for _, d in menu:GetDescendants() do
		if d:IsA("GuiButton") and d.Visible and d.Selectable then
			-- Top-left first, so the selection starts where the eye does.
			if not best or d.AbsolutePosition.Y < best.AbsolutePosition.Y - 4 or (math.abs(d.AbsolutePosition.Y - best.AbsolutePosition.Y) <= 4 and d.AbsolutePosition.X < best.AbsolutePosition.X) then
				best = d
			end
		end
	end
	if best then
		game:GetService("GuiService").SelectedObject = best
	end
end

function UIKit.releaseFocus(menu: GuiObject)
	local GuiService = game:GetService("GuiService")
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(menu) then
		GuiService.SelectedObject = nil
	end
end

-- L-shaped accent brackets in the four corners of a frame.
function UIKit.brackets(inst: GuiObject, color: Color3?, length: number?, thickness: number?)
	local c = color or UIKit.Colors.Accent
	local l = length or 10
	local t = thickness or 2
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		for _, horizontal in { true, false } do
			local piece = Instance.new("Frame")
			piece.Name = "Bracket"
			piece.BorderSizePixel = 0
			piece.BackgroundColor3 = c
			piece.AnchorPoint = corner
			piece.Position = UDim2.fromScale(corner.X, corner.Y)
			piece.Size = if horizontal then UDim2.fromOffset(l, t) else UDim2.fromOffset(t, l)
			piece.ZIndex = (inst.ZIndex or 1) + 2
			piece.Parent = inst
		end
	end
end

-- The standard panel: dark charcoal with a faint top-down fade, a thin bone outline and small amber
-- corner marks.
function UIKit.panel(parent: Instance, props: { [string]: any }?, accent: Color3?): Frame
	local frame = UIKit.frame(parent, props)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 0.18),
	})
	gradient.Color = ColorSequence.new(Color3.fromRGB(44, 44, 40), Color3.fromRGB(255, 255, 255))
	gradient.Parent = frame
	UIKit.stroke(frame, UIKit.Colors.Bone, 1, 0.78)
	UIKit.brackets(frame, accent or UIKit.Colors.Accent, 8, 2)
	return frame
end

function UIKit.label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = UIKit.Fonts.Body
	label.TextColor3 = UIKit.Colors.Text
	label.TextSize = 16
	label.Text = text
	label.TextWrapped = true
	for key, value in props or {} do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

function UIKit.button(parent: Instance, text: string, props: { [string]: any }?, onClick: (() -> ())?): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = UIKit.Colors.Accent
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = UIKit.Fonts.Heading
	button.TextColor3 = Color3.fromRGB(18, 16, 12)
	button.TextSize = 18
	button.Text = text
	for key, value in props or {} do
		(button :: any)[key] = value
	end
	UIKit.corner(button, 3)
	local stroke = UIKit.stroke(button, Color3.new(1, 1, 1), 1, 0.75)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	button.Parent = parent
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

export type Bar = { Frame: Frame, Fill: Frame, Label: TextLabel, set: (fraction: number, text: string?) -> () }

-- A bar with an optional number of segments (thin dividers over the fill).
function UIKit.bar(parent: Instance, size: UDim2, color: Color3, props: { [string]: any }?, segments: number?): Bar
	local frame = UIKit.frame(parent, { Size = size, BackgroundColor3 = Color3.fromRGB(6, 10, 14), BackgroundTransparency = 0.15 })
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	UIKit.corner(frame, 2)
	UIKit.stroke(frame, color, 1, 0.65)
	local fill = UIKit.frame(frame, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0, ZIndex = (frame.ZIndex or 1) + 1 })
	UIKit.corner(fill, 2)
	local sheen = Instance.new("UIGradient")
	sheen.Rotation = 90
	sheen.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170))
	sheen.Parent = fill
	if segments and segments > 1 then
		for i = 1, segments - 1 do
			UIKit.frame(frame, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(i / segments, 0),
				Size = UDim2.new(0, 2, 1, 0),
				BackgroundColor3 = Color3.fromRGB(6, 10, 14),
				BackgroundTransparency = 0.1,
				ZIndex = (frame.ZIndex or 1) + 2,
			})
		end
	end
	local label = UIKit.label(frame, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = 13,
		ZIndex = (frame.ZIndex or 1) + 3,
		TextStrokeTransparency = 0.4,
		Font = UIKit.Fonts.Body,
	})
	local bar: Bar
	bar = {
		Frame = frame,
		Fill = fill,
		Label = label,
		set = function(fraction: number, text: string?)
			fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
			if text then
				label.Text = text
			end
		end,
	}
	return bar
end

-- A coloured square with the class's initial, used when a portrait image isn't uploaded.
function UIKit.badge(parent: Instance, text: string, color: Color3, props: { [string]: any }?): TextLabel
	local badge = UIKit.label(parent, text, {
		BackgroundTransparency = 0.1,
		BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.45),
		TextColor3 = color,
		Font = UIKit.Fonts.Title,
		TextScaled = true,
	})
	for key, value in props or {} do
		(badge :: any)[key] = value
	end
	UIKit.corner(badge, 3)
	UIKit.stroke(badge, color, 1, 0.3)
	return badge
end

return UIKit
