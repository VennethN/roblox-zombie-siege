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
local difficultyButton: TextButton
local startButton: TextButton
local isOpen = false

local deployButton: TextButton
local closeButton: TextButton

-- Alive in the match. Until then the deploy screen stays open.
local function isDeployed(): boolean
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return LocalPlayer:GetAttribute("Deployed") == true and humanoid ~= nil and humanoid.Health > 0
end

local function setOpen(open: boolean)
	isOpen = open
	root.Visible = open
	ClientState.setMenu("HeroSelect", open)
end

function HeroSelect.toggle()
	if isOpen and not isDeployed() then
		return
	end
	local phase = GameState:GetAttribute("Phase")
	if phase == "Waiting" or phase == "Prep" or not isOpen then
		setOpen(not isOpen)
	end
end

local function update()
	local deployed = isDeployed()
	local phaseNow = GameState:GetAttribute("Phase")
	local resultsShowing = phaseNow == "Victory" or phaseNow == "Defeat" or phaseNow == "Loading"
	if not deployed and not resultsShowing and not isOpen then
		setOpen(true)
	end
	closeButton.Visible = deployed
	deployButton.Visible = not deployed and not resultsShowing
	local wait = (LocalPlayer:GetAttribute("RespawnAt") or 0) - workspace:GetServerTimeNow()
	if wait > 0 then
		deployButton.Text = string.format("DEPLOY IN %d", math.ceil(wait))
		deployButton.BackgroundTransparency = 0.5
	else
		deployButton.Text = "DEPLOY"
		deployButton.BackgroundTransparency = 0
	end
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
	difficultyButton.Visible = standalone
	difficultyButton.Text = "DIFFICULTY: " .. string.upper(tostring(GameState:GetAttribute("Difficulty") or "Normal"))
	difficultyButton.Active = isHost
	difficultyButton.AutoButtonColor = isHost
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
	playersLabel.Text = string.format("SQUAD  ·  %d/%d READY\n", readyCount, #all) .. table.concat(lines, "\n")
	openButton.Visible = not isOpen and (phase == "Waiting" or phase == "Prep")
end

function HeroSelect.init()
	gui = UIKit.screen("HeroSelect", 5)
	root = UIKit.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 8, 12), BackgroundTransparency = 0.25, Visible = false })
	UIKit.label(root, "SELECT OPERATIVE", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.fromOffset(800, 44),
		TextSize = 34,
		Font = UIKit.Fonts.Title,
		TextColor3 = UIKit.Colors.Text,
	})
	UIKit.frame(root, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 80),
		Size = UDim2.fromOffset(360, 2),
		BackgroundColor3 = UIKit.Colors.Accent,
		BackgroundTransparency = 0.2,
	})
	UIKit.label(root, "Hold the reactor for 10 waves, then reach the extraction chopper.", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Muted,
		Font = UIKit.Fonts.Light,
	})
	cards = HeroCards.build(root, function(heroName)
		Remotes.get("SelectHero"):FireServer(heroName)
	end)
	readyButton = UIKit.button(root, "READY", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -62),
		Size = UDim2.fromOffset(240, 48),
		TextSize = 18,
		Font = UIKit.Fonts.Title,
	}, function()
		local ready = LocalPlayer:GetAttribute("Ready") == true
		Remotes.get("SetReady"):FireServer(not ready)
		if not ready and GameState:GetAttribute("Phase") == "Prep" then
			setOpen(false)
		end
	end)
	deployButton = UIKit.button(root, "DEPLOY", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -118),
		Size = UDim2.fromOffset(320, 60),
		TextSize = 26,
		Font = UIKit.Fonts.Title,
		BackgroundColor3 = UIKit.Colors.Orange,
	}, function()
		Remotes.get("Deploy"):FireServer(LocalPlayer:GetAttribute("Hero"))
	end)
	closeButton = UIKit.button(root, "CLOSE", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(110, 38),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 14,
		Font = UIKit.Fonts.Title,
	}, function()
		if isDeployed() then
			setOpen(false)
		end
	end)
	botsButton = UIKit.button(root, "FILL EMPTY SLOTS WITH BOTS", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -132, 1, -62),
		Size = UDim2.fromOffset(330, 48),
		TextSize = 13,
		Font = UIKit.Fonts.Title,
		Visible = false,
	}, function()
		Remotes.get("SquadAction"):FireServer("ToggleBots")
	end)
	difficultyButton = UIKit.button(root, "DIFFICULTY: NORMAL", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -132, 1, -14),
		Size = UDim2.fromOffset(330, 40),
		TextSize = 13,
		Font = UIKit.Fonts.Title,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
		Visible = false,
	}, function()
		Remotes.get("SquadAction"):FireServer("CycleDifficulty")
	end)
	startButton = UIKit.button(root, "START MISSION", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 132, 1, -62),
		Size = UDim2.fromOffset(240, 48),
		TextSize = 15,
		Font = UIKit.Fonts.Title,
		BackgroundColor3 = UIKit.Colors.Orange,
		Visible = false,
	}, function()
		Remotes.get("SquadAction"):FireServer("Start")
	end)
	statusLabel = UIKit.label(root, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(760, 24),
		TextSize = 14,
		TextColor3 = UIKit.Colors.Muted,
		Font = UIKit.Fonts.Light,
	})
	local roster = UIKit.panel(root, {
		Position = UDim2.fromOffset(24, 24),
		Size = UDim2.fromOffset(270, 150),
	})
	playersLabel = UIKit.label(roster, "", {
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.new(1, -24, 1, -20),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = UIKit.Fonts.Light,
	})
	openButton = UIKit.button(gui, "HEROES (H)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(140, 34),
		TextSize = 12,
		Font = UIKit.Fonts.Title,
	}, function()
		setOpen(true)
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.H then
			HeroSelect.toggle()
		elseif (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA) and isOpen and not isDeployed() then
			Remotes.get("Deploy"):FireServer(LocalPlayer:GetAttribute("Hero"))
		end
	end)

	local lastPhase = nil
	local function onPhase()
		local phase = GameState:GetAttribute("Phase")
		if phase == "Waiting" and lastPhase ~= "Waiting" then
			setOpen(true)
		elseif (phase == "Wave" or phase == "Extraction") and isDeployed() then
			setOpen(false)
		elseif phase == "Victory" or phase == "Defeat" then
			setOpen(false)
		elseif phase == "Prep" and lastPhase == "Waiting" and isDeployed() then
			setOpen(false)
		end
		lastPhase = phase
	end
	GameState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	LocalPlayer:GetAttributeChangedSignal("Deployed"):Connect(function()
		if isDeployed() then
			setOpen(false)
		end
	end)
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
