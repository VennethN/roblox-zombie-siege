-- Hero picker and Ready button. Opens in the lobby; during the prep phase press H to swap heroes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(script.Parent.ClientState)
local UIKit = require(script.Parent.UIKit)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local HeroSelect = {}

local gui: ScreenGui
local root: Frame
local cards: { [string]: { Frame: Frame, Stroke: UIStroke } } = {}
local readyButton: TextButton
local statusLabel: TextLabel
local playersLabel: TextLabel
local openButton: TextButton
local isOpen = false

local function setOpen(open: boolean)
	isOpen = open
	root.Visible = open
	ClientState.setMenu("HeroSelect", open)
end

function HeroSelect.toggle()
	local phase = GameState:GetAttribute("Phase")
	if phase == "Lobby" or phase == "Prep" or not isOpen then
		setOpen(not isOpen)
	end
end

local function abilityLine(parent: Instance, key: string, name: string, description: string, order: number)
	local row = UIKit.frame(parent, { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = order })
	UIKit.label(row, key, {
		Size = UDim2.fromOffset(34, 20),
		TextColor3 = UIKit.Colors.Accent,
		TextSize = 13,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(row, name, { Size = UDim2.new(1, -36, 0, 18), Position = UDim2.fromOffset(36, 0), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.label(row, description, {
		Size = UDim2.new(1, -36, 0, 28),
		Position = UDim2.fromOffset(36, 17),
		TextSize = 12,
		Font = Enum.Font.GothamMedium,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

local function buildCard(parent: Instance, heroName: string, order: number)
	local hero = Heroes[heroName]
	local card = UIKit.frame(parent, { Size = UDim2.fromOffset(300, 430), BackgroundColor3 = UIKit.Colors.PanelLight, LayoutOrder = order })
	UIKit.corner(card, 12)
	local stroke = UIKit.stroke(card, hero.Color, 3, 1)
	local stripe = UIKit.frame(card, { Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = hero.Color, BackgroundTransparency = 0 })
	UIKit.corner(stripe, 4)
	local body = UIKit.frame(card, { Size = UDim2.new(1, -24, 1, -70), Position = UDim2.fromOffset(12, 16), BackgroundTransparency = 1 })
	UIKit.list(body, Enum.FillDirection.Vertical, 4)
	UIKit.label(body, hero.DisplayName, { Size = UDim2.new(1, 0, 0, 30), TextSize = 26, Font = Enum.Font.GothamBlack, TextColor3 = hero.Color, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 })
	UIKit.label(body, hero.Role .. string.format("  ·  %d HP  ·  speed %d", hero.MaxHealth, hero.WalkSpeed), {
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 13,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
	})
	UIKit.label(body, hero.Description, {
		Size = UDim2.new(1, 0, 0, 52),
		TextSize = 13,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 3,
	})
	abilityLine(body, "LMB", hero.Primary.Label, if hero.Primary.Type == "Gun" then "Hold to fire. R to reload." else "Hold to swing a combo.", 4)
	for index, key in { "Q", "E", "F" } do
		local ability = hero.Abilities[key]
		abilityLine(body, key, ability.Name, ability.Description, 4 + index)
	end
	UIKit.button(card, "PICK " .. string.upper(hero.DisplayName), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 40),
		BackgroundColor3 = hero.Color,
	}, function()
		Remotes.get("SelectHero"):FireServer(heroName)
	end)
	cards[heroName] = { Frame = card, Stroke = stroke }
end

local function update()
	local phase = GameState:GetAttribute("Phase")
	local selected = LocalPlayer:GetAttribute("Hero")
	for heroName, card in cards do
		card.Stroke.Transparency = if heroName == selected then 0 else 1
	end
	local ready = LocalPlayer:GetAttribute("Ready") == true
	readyButton.Text = if ready then "READY ✓" else "READY"
	readyButton.BackgroundColor3 = if ready then UIKit.Colors.Good else UIKit.Colors.Accent
	readyButton.Visible = phase == "Lobby" or phase == "Prep"
	local endsAt = GameState:GetAttribute("PhaseEndsAt") or 0
	if phase == "Lobby" then
		statusLabel.Text = if endsAt > 0 then "Match starts in " .. Util.formatTime(endsAt - workspace:GetServerTimeNow()) else "Press Ready when you're set. The match starts once someone is ready."
	elseif phase == "Prep" then
		statusLabel.Text = "Swap heroes now, or close this and get ready for the next wave."
	else
		statusLabel.Text = "You can swap heroes in the lobby or between waves."
	end
	local lines = {}
	local readyCount = 0
	local all = Players:GetPlayers()
	for _, player in all do
		local playerReady = player:GetAttribute("Ready") == true
		if playerReady then
			readyCount += 1
		end
		local heroName = player:GetAttribute("Hero")
		table.insert(lines, string.format("%s%s — %s", if playerReady then "✓ " else "", player.DisplayName, if heroName and heroName ~= "" then heroName else "choosing…"))
	end
	playersLabel.Text = string.format("Squad (%d/%d ready)\n", readyCount, #all) .. table.concat(lines, "\n")
	openButton.Visible = not isOpen and (phase == "Lobby" or phase == "Prep")
end

function HeroSelect.init()
	gui = UIKit.screen("HeroSelect", 5)
	root = UIKit.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Visible = false })
	UIKit.label(root, "CHOOSE YOUR HERO", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.fromOffset(700, 46),
		TextSize = 40,
		Font = Enum.Font.GothamBlack,
	})
	UIKit.label(root, "Defend the core for 10 waves, then make it to the extraction chopper.", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 16,
		TextColor3 = UIKit.Colors.Muted,
		Font = Enum.Font.GothamMedium,
	})
	local row = UIKit.frame(root, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3 * 300 + 2 * 18, 430),
		BackgroundTransparency = 1,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, 18, Enum.HorizontalAlignment.Center)
	local scale = Instance.new("UIScale")
	scale.Parent = row
	for index, heroName in Heroes.Order do
		buildCard(row, heroName, index)
	end
	readyButton = UIKit.button(root, "READY", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromOffset(260, 52),
		TextSize = 24,
	}, function()
		local ready = LocalPlayer:GetAttribute("Ready") == true
		Remotes.get("SetReady"):FireServer(not ready)
		if not ready and GameState:GetAttribute("Phase") == "Prep" then
			setOpen(false)
		end
	end)
	UIKit.button(root, "CLOSE", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(110, 38),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 16,
	}, function()
		setOpen(false)
	end)
	statusLabel = UIKit.label(root, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -36),
		Size = UDim2.fromOffset(700, 24),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Muted,
	})
	playersLabel = UIKit.label(root, "", {
		Position = UDim2.fromOffset(24, 24),
		Size = UDim2.fromOffset(260, 140),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = Enum.Font.GothamMedium,
	})
	openButton = UIKit.button(gui, "HEROES (H)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 60),
		Size = UDim2.fromOffset(130, 36),
		TextSize = 15,
	}, function()
		setOpen(true)
	end)

	-- Shrink the cards on small screens.
	local function fit()
		local viewport = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / 1000, (viewport.Y - 200) / 460), 0.45, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			HeroSelect.toggle()
		end
	end)

	local lastPhase = nil
	local function onPhase()
		local phase = GameState:GetAttribute("Phase")
		if phase == "Lobby" and lastPhase ~= "Lobby" then
			setOpen(true)
		elseif phase == "Wave" or phase == "Extraction" or phase == "Victory" or phase == "Defeat" then
			setOpen(false)
		elseif phase == "Prep" and lastPhase == "Lobby" then
			setOpen(false)
		end
		lastPhase = phase
	end
	GameState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()
	-- Joined mid-match without a hero: pick one now.
	local hero = LocalPlayer:GetAttribute("Hero")
	if not isOpen and (hero == nil or hero == "") then
		setOpen(true)
	end

	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock > 0.2 then
			clock = 0
			update()
		end
	end)
end

return HeroSelect
