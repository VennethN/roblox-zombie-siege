-- The hire menu that opens from a defence pad's prompt (G). One card per defender in Config.Defenders.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defenders = require(Shared.Config.Defenders)
local Remotes = require(Shared.Remotes)
local ClientState = require(Shared.UI.ClientState)
local Images = require(Shared.UI.Images)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer
local C = UIKit.Colors

local BuildMenu = {}

local CARD_WIDTH, CARD_HEIGHT, GAP = 190, 236, 12

local gui: ScreenGui
local panel: Frame
local coinsLabel: TextLabel
local buttons: { [string]: TextButton } = {}
local currentPad: number? = nil
local currentPadPart: BasePart? = nil

local function close()
	currentPad = nil
	currentPadPart = nil
	panel.Visible = false
	ClientState.setMenu("BuildMenu", false)
end

local function open(padId: number, padPart: BasePart)
	currentPad = padId
	currentPadPart = padPart
	panel.Visible = true
	ClientState.setMenu("BuildMenu", true)
end

local function buildCard(parent: Instance, typeName: string, order: number)
	local cfg = Defenders[typeName]
	local card = UIKit.panel(parent, { Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), BackgroundColor3 = C.PanelLight, LayoutOrder = order })
	local image = Images.get("Icon_" .. typeName)
	if image then
		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.fromOffset(48, 48)
		icon.Position = UDim2.fromOffset(10, 10)
		icon.BackgroundTransparency = 1
		icon.Image = image
		icon.Parent = card
	else
		UIKit.badge(card, string.sub(cfg.DisplayName, 1, 1), C.Accent, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(10, 10) })
	end
	UIKit.label(card, string.upper(cfg.DisplayName), {
		Position = UDim2.fromOffset(66, 12),
		Size = UDim2.new(1, -74, 0, 26),
		TextSize = 13,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	})
	UIKit.label(card, string.format("%d HP", cfg.Health), {
		Position = UDim2.fromOffset(66, 38),
		Size = UDim2.new(1, -74, 0, 16),
		TextSize = 12,
		Font = UIKit.Fonts.Body,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(card, cfg.Description, {
		Position = UDim2.fromOffset(10, 68),
		Size = UDim2.new(1, -20, 0, 100),
		TextSize = 13,
		Font = UIKit.Fonts.Light,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	buttons[typeName] = UIKit.button(card, string.format("HIRE · %d", cfg.Cost), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 38),
		BackgroundColor3 = C.Orange,
		Font = UIKit.Fonts.Title,
		TextSize = 13,
	}, function()
		if currentPad then
			Remotes.get("HireDefender"):FireServer(currentPad, typeName)
			close()
		end
	end)
end

function BuildMenu.init()
	gui = UIKit.screen("BuildMenu", 6)
	local count = #Defenders.Order
	local rowWidth = count * CARD_WIDTH + (count - 1) * GAP
	panel = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(rowWidth + 32, CARD_HEIGHT + 96),
		Visible = false,
	})
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = panel
	local camera = workspace.CurrentCamera
	local function fit()
		local viewport = camera.ViewportSize
		fitScale.Scale = math.clamp(math.min(viewport.X / (rowWidth + 80), (viewport.Y - 80) / (CARD_HEIGHT + 140)), 0.45, 1)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	UIKit.label(panel, "DEPLOY DEFENDER", {
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -140, 0, 30),
		TextSize = 20,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	coinsLabel = UIKit.label(panel, "", {
		Position = UDim2.fromOffset(16, 44),
		Size = UDim2.new(1, -32, 0, 18),
		TextSize = 13,
		TextColor3 = C.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.button(panel, "✕", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = C.PanelLight,
		TextColor3 = C.Text,
	}, close)
	local row = UIKit.frame(panel, { Position = UDim2.fromOffset(16, 76), Size = UDim2.new(1, -32, 0, CARD_HEIGHT), BackgroundTransparency = 1 })
	UIKit.list(row, Enum.FillDirection.Horizontal, GAP)
	for index, typeName in Defenders.Order do
		buildCard(row, typeName, index)
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local padId = prompt:GetAttribute("PadId")
		local padPart = prompt.Parent
		if typeof(padId) == "number" and padPart and padPart:IsA("BasePart") then
			open(padId, padPart)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not panel.Visible then
			return
		end
		local coins = LocalPlayer:GetAttribute("Coins") or 0
		coinsLabel.Text = string.format("● %d CREDITS  ·  Defenders hold this pad until they fall", coins)
		local discount = LocalPlayer:GetAttribute("Stat_DefenderCost") or 1
		for typeName, button in buttons do
			local cost = math.floor(Defenders[typeName].Cost * discount + 0.5)
			button.Text = string.format("HIRE · %d", cost)
			local affordable = coins >= cost
			button.AutoButtonColor = affordable
			button.BackgroundTransparency = if affordable then 0 else 0.6
		end
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local padPart = currentPadPart
		if not (root and root:IsA("BasePart") and padPart) or (root.Position - padPart.Position).Magnitude > 18 then
			close()
		end
	end)
end

return BuildMenu
