-- Helpers that build the game's UI in code with one consistent style.
local Players = game:GetService("Players")

local UIKit = {}

UIKit.Colors = {
	Panel = Color3.fromRGB(18, 20, 26),
	PanelLight = Color3.fromRGB(34, 38, 48),
	Text = Color3.fromRGB(240, 242, 248),
	Muted = Color3.fromRGB(160, 168, 182),
	Accent = Color3.fromRGB(90, 200, 255),
	Good = Color3.fromRGB(110, 230, 140),
	Bad = Color3.fromRGB(255, 95, 80),
	Gold = Color3.fromRGB(255, 205, 70),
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
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = inst
end

function UIKit.stroke(inst: GuiObject, color: Color3?, thickness: number?, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.new(1, 1, 1)
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0.8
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
	frame.BackgroundTransparency = 0.15
	frame.BorderSizePixel = 0
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	frame.Parent = parent
	return frame
end

function UIKit.label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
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
	button.Font = Enum.Font.GothamBlack
	button.TextColor3 = Color3.fromRGB(15, 18, 24)
	button.TextSize = 18
	button.Text = text
	for key, value in props or {} do
		(button :: any)[key] = value
	end
	UIKit.corner(button, 8)
	button.Parent = parent
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

export type Bar = { Frame: Frame, Fill: Frame, Label: TextLabel, set: (fraction: number, text: string?) -> () }

function UIKit.bar(parent: Instance, size: UDim2, color: Color3, props: { [string]: any }?): Bar
	local frame = UIKit.frame(parent, { Size = size, BackgroundColor3 = Color3.fromRGB(10, 10, 14), BackgroundTransparency = 0.25 })
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	UIKit.corner(frame, 6)
	local fill = UIKit.frame(frame, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0 })
	UIKit.corner(fill, 6)
	local label = UIKit.label(frame, "", { Size = UDim2.fromScale(1, 1), TextSize = 14, ZIndex = 2, TextStrokeTransparency = 0.5 })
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

return UIKit
