-- The hire menu that opens from a defence pad's prompt (G).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defenders = require(Shared.Config.Defenders)
local Remotes = require(Shared.Remotes)
local ClientState = require(Shared.UI.ClientState)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer

local BuildMenu = {}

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
	local card = UIKit.frame(parent, { Size = UDim2.fromOffset(190, 200), BackgroundColor3 = UIKit.Colors.PanelLight, LayoutOrder = order })
	UIKit.corner(card, 10)
	UIKit.padding(card, 10)
	UIKit.label(card, cfg.DisplayName, { Size = UDim2.new(1, 0, 0, 26), TextSize = 22, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.label(card, string.format("%d HP", cfg.Health), {
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, 28),
		TextSize = 13,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(card, cfg.Description, {
		Size = UDim2.new(1, 0, 0, 70),
		Position = UDim2.fromOffset(0, 48),
		TextSize = 13,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	buttons[typeName] = UIKit.button(card, string.format("HIRE · %d", cfg.Cost), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = UIKit.Colors.Gold,
	}, function()
		if currentPad then
			Remotes.get("HireDefender"):FireServer(currentPad, typeName)
			close()
		end
	end)
end

function BuildMenu.init()
	gui = UIKit.screen("BuildMenu", 6)
	panel = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(3 * 190 + 2 * 12 + 32, 290),
		Visible = false,
	})
	UIKit.corner(panel, 14)
	UIKit.stroke(panel, UIKit.Colors.Accent, 2, 0.4)
	UIKit.label(panel, "HIRE A DEFENDER", { Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -140, 0, 30), TextSize = 24, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left })
	coinsLabel = UIKit.label(panel, "", { Position = UDim2.fromOffset(16, 42), Size = UDim2.new(1, -32, 0, 18), TextSize = 14, TextColor3 = UIKit.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.button(panel, "✕", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, close)
	local row = UIKit.frame(panel, { Position = UDim2.fromOffset(16, 72), Size = UDim2.new(1, -32, 0, 200), BackgroundTransparency = 1 })
	UIKit.list(row, Enum.FillDirection.Horizontal, 12)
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
		coinsLabel.Text = string.format("You have %d coins. Defenders stay on this pad until they fall.", coins)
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
