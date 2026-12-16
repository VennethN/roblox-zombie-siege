-- Lobby UI: hero menu (H), the squad panel with the host's bot toggle and Start button, a help line and
-- notification banners.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(Shared.UI.ClientState)
local HeroCards = require(Shared.UI.HeroCards)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer

local LobbyUI = {}

local gui: ScreenGui
local heroMenu: Frame
local cards: HeroCards.Cards
local heroButton: TextButton
local heroLabel: TextLabel
local squadPanel: Frame
local squadTitle: TextLabel
local squadStatus: TextLabel
local slotLabels: { TextLabel } = {}
local botsButton: TextButton
local startButton: TextButton
local leaveButton: TextButton
local banner: TextLabel
local bannerToken: {}? = nil

local function setHeroMenu(open: boolean)
	heroMenu.Visible = open
	ClientState.setMenu("HeroMenu", open)
end

local function showBanner(text: string, color: Color3?, duration: number?)
	banner.Text = text
	banner.TextColor3 = color or UIKit.Colors.Text
	banner.TextTransparency = 0
	banner.TextStrokeTransparency = 0.4
	local token = {}
	bannerToken = token
	task.delay(duration or 3, function()
		if bannerToken == token then
			TweenService:Create(banner, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local function heroName(player: Player): string
	local name = player:GetAttribute("Hero")
	local hero = if typeof(name) == "string" then Heroes[name] else nil
	return if hero then hero.DisplayName else "choosing…"
end

local function buildHeroMenu()
	heroMenu = UIKit.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 8, 12), BackgroundTransparency = 0.25, Visible = false, ZIndex = 5 })
	UIKit.label(heroMenu, "SELECT OPERATIVE", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.fromOffset(800, 44),
		TextSize = 34,
		Font = UIKit.Fonts.Title,
	})
	UIKit.frame(heroMenu, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 80),
		Size = UDim2.fromOffset(360, 2),
		BackgroundColor3 = UIKit.Colors.Accent,
		BackgroundTransparency = 0.2,
	})
	UIKit.label(heroMenu, "Your pick comes with you into the match. You can still swap between waves.", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Muted,
		Font = UIKit.Fonts.Light,
	})
	cards = HeroCards.build(heroMenu, function(name)
		Remotes.get("SelectHero"):FireServer(name)
		task.delay(0.15, function()
			setHeroMenu(false)
		end)
	end)
	UIKit.button(heroMenu, "CLOSE", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(110, 38),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 14,
		Font = UIKit.Fonts.Title,
	}, function()
		setHeroMenu(false)
	end)
end

local function buildSquadPanel()
	squadPanel = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(310, 360),
		Visible = false,
	})
	squadTitle = UIKit.label(squadPanel, "SQUAD", {
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 0, 30),
		TextSize = 20,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	squadStatus = UIKit.label(squadPanel, "", {
		Position = UDim2.fromOffset(14, 42),
		Size = UDim2.new(1, -28, 0, 20),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Good,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	for index = 1, Config.MaxPlayers do
		local row = UIKit.frame(squadPanel, {
			Position = UDim2.fromOffset(14, 70 + (index - 1) * 40),
			Size = UDim2.new(1, -28, 0, 34),
			BackgroundColor3 = UIKit.Colors.PanelLight,
		})
		UIKit.corner(row, 3)
		UIKit.stroke(row, UIKit.Colors.Accent, 1, 0.75)
		slotLabels[index] = UIKit.label(row, "", {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 1, 0),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end
	local buttonsTop = 70 + Config.MaxPlayers * 40 + 6
	botsButton = UIKit.button(squadPanel, "", {
		Position = UDim2.fromOffset(14, buttonsTop),
		Size = UDim2.new(1, -28, 0, 36),
		TextSize = 16,
	}, function()
		Remotes.get("SquadAction"):FireServer("ToggleBots")
	end)
	startButton = UIKit.button(squadPanel, "START NOW", {
		Position = UDim2.fromOffset(14, buttonsTop + 42),
		Size = UDim2.new(0.5, -18, 0, 36),
		BackgroundColor3 = UIKit.Colors.Good,
		TextSize = 16,
	}, function()
		Remotes.get("SquadAction"):FireServer("Start")
	end)
	leaveButton = UIKit.button(squadPanel, "LEAVE", {
		Position = UDim2.new(0.5, 4, 0, buttonsTop + 42),
		Size = UDim2.new(0.5, -18, 0, 36),
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 16,
	}, function()
		Remotes.get("SquadAction"):FireServer("Leave")
	end)
	squadPanel.Size = UDim2.fromOffset(310, buttonsTop + 92)
end

local function updateSquad()
	local squadId = LocalPlayer:GetAttribute("Squad")
	local squads = ReplicatedStorage:FindFirstChild("Squads")
	local folder = if typeof(squadId) == "number" and squadId > 0 and squads then squads:FindFirstChild("Squad" .. squadId) else nil
	squadPanel.Visible = folder ~= nil
	if not folder then
		return
	end
	local memberIds = {}
	for id in string.gmatch(folder:GetAttribute("Members") or "", "%d+") do
		table.insert(memberIds, tonumber(id))
	end
	local hostId = folder:GetAttribute("Host") or 0
	local fillBots = folder:GetAttribute("FillBots") == true
	local status = folder:GetAttribute("Status")
	local isHost = hostId == LocalPlayer.UserId
	squadTitle.Text = tostring(folder:GetAttribute("Name") or "SQUAD")
	local endsAt = folder:GetAttribute("CountdownEndsAt") or 0
	if status == "Deploying" then
		squadStatus.Text = "Deploying to the base…"
		squadStatus.TextColor3 = UIKit.Colors.Gold
	elseif status == "WaitingForHost" then
		squadStatus.Text = if isHost then "Press Start when you're ready" else "Waiting for the host to start"
		squadStatus.TextColor3 = UIKit.Colors.Muted
	elseif endsAt > 0 then
		squadStatus.Text = "Deploying in " .. Util.formatTime(endsAt - ClientState.serverNow())
		squadStatus.TextColor3 = UIKit.Colors.Good
	else
		squadStatus.Text = ""
	end
	for index, slot in slotLabels do
		local userId = memberIds[index]
		if userId then
			local player = Players:GetPlayerByUserId(userId)
			local name = if player then player.DisplayName else "Player"
			local hero = if player then heroName(player) else ""
			slot.Text = string.format("%s%s  ·  %s", if userId == hostId then "★ " else "", name, hero)
			slot.TextColor3 = if userId == LocalPlayer.UserId then UIKit.Colors.Accent else UIKit.Colors.Text
		else
			slot.Text = if fillBots then "Bot (fills this slot)" else "Empty"
			slot.TextColor3 = UIKit.Colors.Muted
		end
	end
	local openSlots = Config.MaxPlayers - #memberIds
	botsButton.Text = string.format("FILL WITH BOTS: %s%s", if fillBots then "ON" else "OFF", if openSlots > 0 then string.format(" (%d)", openSlots) else "")
	botsButton.BackgroundColor3 = if fillBots then UIKit.Colors.Accent else UIKit.Colors.PanelLight
	botsButton.TextColor3 = if fillBots then Color3.fromRGB(15, 18, 24) else UIKit.Colors.Text
	local canHost = isHost and status ~= "Deploying"
	botsButton.Active = canHost
	botsButton.AutoButtonColor = canHost
	botsButton.BackgroundTransparency = if canHost then 0 else 0.5
	startButton.Visible = isHost
	startButton.Active = canHost
	startButton.BackgroundTransparency = if canHost then 0 else 0.5
	leaveButton.Visible = status ~= "Deploying"
	if not isHost then
		botsButton.Text ..= "  · host decides"
	end
end

function LobbyUI.init()
	gui = UIKit.screen("LobbyUI", 1)
	buildHeroMenu()
	buildSquadPanel()

	local header = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(620, 58),
	})
	UIKit.label(header, "ZOMBIE SIEGE  ·  MISSION BRIEFING", {
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 16,
		Font = UIKit.Fonts.Title,
	})
	UIKit.label(header, "Pick a hero (H), then step onto a squad pad. The host can fill empty slots with bots.", {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 13,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
	})
	heroLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(420, 28),
		TextSize = 16,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.5,
	})
	heroButton = UIKit.button(gui, "HEROES (H)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(140, 34),
		TextSize = 12,
		Font = UIKit.Fonts.Title,
	}, function()
		setHeroMenu(not heroMenu.Visible)
	end)
	banner = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromOffset(900, 60),
		TextSize = 24,
		Font = UIKit.Fonts.Title,
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		ZIndex = 10,
	})

	Remotes.get("Notify").OnClientEvent:Connect(function(text, color, duration)
		if typeof(text) == "string" then
			showBanner(text, if typeof(color) == "Color3" then color else nil, if typeof(duration) == "number" then duration else nil)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			setHeroMenu(not heroMenu.Visible)
		end
	end)

	-- Show the hero menu once when you arrive.
	setHeroMenu(true)

	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock < 0.15 then
			return
		end
		clock = 0
		local name = LocalPlayer:GetAttribute("Hero")
		local hero = if typeof(name) == "string" then Heroes[name] else nil
		cards.setSelected(if hero then name else nil)
		heroLabel.Text = if hero then "OPERATIVE: " .. string.upper(hero.DisplayName) else "OPERATIVE: NONE"
		heroLabel.TextColor3 = if hero then hero.Color else UIKit.Colors.Muted
		heroButton.Visible = not heroMenu.Visible
		updateSquad()
	end)
end

return LobbyUI
