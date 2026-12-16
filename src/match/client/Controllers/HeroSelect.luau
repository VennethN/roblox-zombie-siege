-- Hero picker and Ready button. Opens in the lobby; during the prep phase press H to swap heroes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(Shared.UI.ClientState)
local HeroCards = require(Shared.UI.HeroCards)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local HeroSelect = {}

local gui: ScreenGui
local root: Frame
local cards: HeroCards.Cards
local readyButton: TextButton
local statusLabel: TextLabel
local playersLabel: TextLabel
local openButton: TextButton
local botsButton: TextButton
local startButton: TextButton
local isOpen = false

local function setOpen(open: boolean)
	isOpen = open
	root.Visible = open
	ClientState.setMenu("HeroSelect", open)
end

function HeroSelect.toggle()
	local phase = GameState:GetAttribute("Phase")
	if phase == "Waiting" or phase == "Prep" or not isOpen then
		setOpen(not isOpen)
	end
end

local function update()
	local phase = GameState:GetAttribute("Phase")
	local selected = LocalPlayer:GetAttribute("Hero")
	cards.setSelected(if typeof(selected) == "string" then selected else nil)
	local ready = LocalPlayer:GetAttribute("Ready") == true
	readyButton.Text = if ready then "READY ✓" else "READY"
	readyButton.BackgroundColor3 = if ready then UIKit.Colors.Good else UIKit.Colors.Accent
	readyButton.Visible = phase == "Waiting" or phase == "Prep"
	local standalone = phase == "Waiting" and GameState:GetAttribute("Standalone") == true
	local isHost = GameState:GetAttribute("HostUserId") == LocalPlayer.UserId
	local fill = GameState:GetAttribute("FillBots") == true
	botsButton.Visible = standalone
	startButton.Visible = standalone and isHost
	botsButton.Text = string.format("FILL EMPTY SLOTS WITH BOTS: %s", if fill then "ON" else "OFF")
	botsButton.BackgroundColor3 = if fill then UIKit.Colors.Good else UIKit.Colors.PanelLight
	botsButton.TextColor3 = if fill then Color3.fromRGB(15, 18, 24) else UIKit.Colors.Text
	botsButton.Active = isHost
	botsButton.AutoButtonColor = isHost
	local endsAt = GameState:GetAttribute("PhaseEndsAt") or 0
	if phase == "Waiting" then
		if standalone then
			statusLabel.Text = if isHost then "You're the host: choose bots, then start the mission (or everyone presses Ready)." else "Waiting for the host to start the mission."
		else
			statusLabel.Text = "Your squad is arriving. Starting in " .. Util.formatTime(endsAt - workspace:GetServerTimeNow())
		end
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
	openButton.Visible = not isOpen and (phase == "Waiting" or phase == "Prep")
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
	cards = HeroCards.build(root, function(heroName)
		Remotes.get("SelectHero"):FireServer(heroName)
	end)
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
	botsButton = UIKit.button(root, "FILL EMPTY SLOTS WITH BOTS", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -140, 1, -70),
		Size = UDim2.fromOffset(330, 52),
		TextSize = 16,
		Visible = false,
	}, function()
		Remotes.get("SquadAction"):FireServer("ToggleBots")
	end)
	startButton = UIKit.button(root, "START MISSION", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 140, 1, -70),
		Size = UDim2.fromOffset(220, 52),
		TextSize = 20,
		BackgroundColor3 = UIKit.Colors.Gold,
		Visible = false,
	}, function()
		Remotes.get("SquadAction"):FireServer("Start")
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

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			HeroSelect.toggle()
		end
	end)

	local lastPhase = nil
	local function onPhase()
		local phase = GameState:GetAttribute("Phase")
		if phase == "Waiting" and lastPhase ~= "Waiting" then
			setOpen(true)
		elseif phase == "Wave" or phase == "Extraction" or phase == "Victory" or phase == "Defeat" then
			setOpen(false)
		elseif phase == "Prep" and lastPhase == "Waiting" then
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
