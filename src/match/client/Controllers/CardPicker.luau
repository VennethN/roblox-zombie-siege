-- The upgrade card pick: three cards, click one, or reroll for coins. Closes when the server says so.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cards = require(Shared.Config.Cards)
local Remotes = require(Shared.Remotes)
local ClientState = require(Shared.UI.ClientState)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer

local CardPicker = {}

local gui: ScreenGui
local root: Frame
local row: Frame
local timerLabel: TextLabel
local rerollButton: TextButton
local deadline = 0
local rerollCost = 0

local function clearCards()
	for _, child in row:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function buildCard(index: number, cardId: string)
	local card = Cards.ById[cardId]
	if not card then
		return
	end
	local rarity = Cards.Rarities[card.Rarity]
	local frame = UIKit.panel(row, { Size = UDim2.fromOffset(230, 300), BackgroundColor3 = UIKit.Colors.PanelLight, LayoutOrder = index }, rarity.Color)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Thickness = 2
		stroke.Transparency = 0.1
	end
	local glow = UIKit.frame(frame, { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = rarity.Color, BackgroundTransparency = 0 })
	glow.ZIndex = 2
	UIKit.padding(frame, 14)
	UIKit.label(frame, string.upper(card.Rarity), {
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 11,
		Font = UIKit.Fonts.Title,
		TextColor3 = rarity.Color,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(frame, card.Name, {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 56),
		TextSize = 17,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	UIKit.label(frame, card.Text, {
		Position = UDim2.fromOffset(0, 88),
		Size = UDim2.new(1, 0, 0, 120),
		TextSize = 16,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	UIKit.button(frame, "INSTALL", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundColor3 = rarity.Color,
		Font = UIKit.Fonts.Title,
		TextSize = 14,
	}, function()
		Remotes.get("PickCard"):FireServer(index)
	end)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.85
	scale.Parent = frame
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function show(offer: any)
	if offer == nil then
		root.Visible = false
		ClientState.setMenu("Cards", false)
		return
	end
	clearCards()
	for index, cardId in offer.Cards do
		buildCard(index, cardId)
	end
	deadline = if typeof(offer.Deadline) == "number" then offer.Deadline else 0
	rerollCost = if typeof(offer.RerollCost) == "number" then offer.RerollCost else 0
	root.Visible = true
	ClientState.setMenu("Cards", true)
end

function CardPicker.init()
	gui = UIKit.screen("CardPicker", 8)
	root = UIKit.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 8, 12), BackgroundTransparency = 0.3, Visible = false })
	UIKit.label(root, "UPGRADE AVAILABLE", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, -250),
		Size = UDim2.fromOffset(700, 44),
		TextSize = 28,
		Font = UIKit.Fonts.Title,
	})
	timerLabel = UIKit.label(root, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, -206),
		Size = UDim2.fromOffset(600, 22),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Muted,
	})
	row = UIKit.frame(root, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3 * 230 + 2 * 16, 300),
		BackgroundTransparency = 1,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = row
	local function fit()
		local viewport = workspace.CurrentCamera.ViewportSize
		fitScale.Scale = math.clamp(math.min(viewport.X / 780, (viewport.Y - 160) / 420), 0.5, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	rerollButton = UIKit.button(root, "REROLL", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 170),
		Size = UDim2.fromOffset(220, 42),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Gold,
		Font = UIKit.Fonts.Title,
		TextSize = 13,
	}, function()
		Remotes.get("PickCard"):FireServer("Reroll")
	end)

	Remotes.get("CardOffer").OnClientEvent:Connect(show)

	RunService.RenderStepped:Connect(function()
		if not root.Visible then
			return
		end
		local left = math.max(0, deadline - workspace:GetServerTimeNow())
		timerLabel.Text = string.format("%d s left — a random card is taken when time runs out", math.ceil(left))
		local coins = LocalPlayer:GetAttribute("Coins") or 0
		rerollButton.Text = string.format("REROLL · %d coins", rerollCost)
		rerollButton.BackgroundTransparency = if coins >= rerollCost then 0 else 0.6
	end)
end

return CardPicker
