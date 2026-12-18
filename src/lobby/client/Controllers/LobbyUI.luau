-- Lobby UI: the hero menu (H), the hero tree (T: each hero's saved, permanent bonuses, a point per hero
-- level), the map menu (M: a card per campaign plus Random, with its region, boss, weather and your
-- progress), the SET OUT card (with the map and difficulty you'd like), the squad panel (the host picks the
-- map, difficulty, modifiers and bots, and can start now), a help line and notification banners.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Game)
local Difficulties = require(Shared.Config.Difficulties)
local Classes = require(Shared.Config.Classes)
local Campaigns = require(Shared.Config.Campaigns)
local Talents = require(Shared.Config.Talents)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(Shared.UI.ClientState)
local ClassCards = require(Shared.UI.ClassCards)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer

local LobbyUI = {}

local gui: ScreenGui
local heroMenu: Frame
local cards: ClassCards.Cards
local heroButton: TextButton
local treeButton: TextButton
local heroLabel: TextLabel
local squadPanel: Frame
local squadTitle: TextLabel
local squadStatus: TextLabel
local slotLabels: { TextLabel } = {}
local botsButton: TextButton
local stageButton: TextButton
local stageDescription: TextLabel
local modifierButtons: { [string]: TextButton } = {}
local difficultyButton: TextButton
local startButton: TextButton
local deployCard: Frame
local quickButton: TextButton
local quickHint: TextLabel
local preferenceRow: Frame
local prefStageButton: TextButton
local prefDifficultyButton: TextButton
local leaveButton: TextButton
local banner: TextLabel
local bannerToken: {}? = nil
local mapMenu: Frame
local mapHint: TextLabel
type MapCard = { Button: TextButton, Stroke: UIStroke, Tag: TextLabel, Progress: TextLabel }
local mapCards: { [string]: MapCard } = {}
local setMapMenu: (boolean) -> ()
local treeMenu: Frame
local treeHero: string? = nil -- the hero whose tree is shown (defaults to the one you play)
local treeTitle: TextLabel
local treeInfo: TextLabel
local treeReset: TextButton
local treeResetArmed = 0
type TreeNodeView = { Button: TextButton, Stroke: UIStroke, Rank: TextLabel, State: TextLabel, Name: TextLabel }
local treeNodes: { [number]: { [number]: TreeNodeView } } = {}
local treeBranchNames: { TextLabel } = {}
local treeBranchBlurbs: { TextLabel } = {}
local treeTabs: { [string]: TextButton } = {}
local setTreeMenu: (boolean) -> ()

local function setHeroMenu(open: boolean)
	heroMenu.Visible = open
	ClientState.setMenu("HeroMenu", open)
	if open and mapMenu and mapMenu.Visible then
		setMapMenu(false)
	end
	if open and treeMenu and treeMenu.Visible then
		setTreeMenu(false)
	end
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
	local class = Classes.get(player:GetAttribute("Class"))
	return if class then class.Name else "choosing…"
end

-- The entry after `current` in `list`, wrapping round.
local function nextIn(list: { string }, current: any): string
	local index = table.find(list, current) or 0
	return list[index % #list + 1]
end

local function stageText(campaignId: any, canChange: boolean?): string
	local name = string.upper(Campaigns.displayName(if typeof(campaignId) == "string" then campaignId else Campaigns.Default))
	return "MAP: " .. name .. (if canChange == false then "" else "  ▾  (M)")
end

-- The campaign's blurb plus your progress in it (journal notes found, best clear).
local function stageBlurb(campaignId: any): string
	local campaign = if typeof(campaignId) == "string" then Campaigns.get(campaignId) else nil
	if campaign then
		local notes = LocalPlayer:GetAttribute("NotesFound_" .. campaignId) or 0
		local best = LocalPlayer:GetAttribute("BestClear_" .. campaignId)
		return string.format("%s  Notes %d/10%s", campaign.Description, notes, if best then " · cleared on " .. best else "")
	end
	return "A random campaign: Low Tide, Cold Iron or Green Silence."
end

local function paintDifficulty(button: TextButton, name: any, enabled: boolean)
	local difficulty = Difficulties.get(if typeof(name) == "string" then name else nil)
	button.Text = "DIFFICULTY: " .. string.upper(difficulty.DisplayName) .. "  ▸"
	button.BackgroundColor3 = difficulty.Color
	button.TextColor3 = Color3.fromRGB(15, 18, 24)
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.BackgroundTransparency = if enabled then 0 else 0.5
end

-- The squad folder the local player is in, if any.
local function squadFolder(): Instance?
	local squadId = LocalPlayer:GetAttribute("Squad")
	local squads = ReplicatedStorage:FindFirstChild("Squads")
	return if typeof(squadId) == "number" and squadId > 0 and squads then squads:FindFirstChild("Squad" .. squadId) else nil
end

local function buildHeroMenu()
	-- Active: the menu takes the clicks that land on it, so none fall through to the lobby buttons behind
	-- it (QUICK DEPLOY sits under it).
	heroMenu = UIKit.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 8, 12), BackgroundTransparency = 0.25, Visible = false, ZIndex = 5, Active = true })
	UIKit.label(heroMenu, "CHOOSE YOUR HERO", {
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
	UIKit.label(heroMenu, "Your hero comes with you into the run. Levels unlock a second weapon and more power card capacity.", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(700, 22),
		TextSize = 15,
		TextColor3 = UIKit.Colors.Muted,
		Font = UIKit.Fonts.Light,
	})
	cards = ClassCards.build(heroMenu, function(classId, primary)
		Remotes.get("SelectClass"):FireServer(classId, primary)
		LocalPlayer:SetAttribute("Class", classId)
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
	local choicesTop = 70 + Config.MaxPlayers * 40 + 6
	stageButton = UIKit.button(squadPanel, "", {
		Position = UDim2.fromOffset(14, choicesTop),
		Size = UDim2.new(1, -28, 0, 36),
		TextSize = 15,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, function()
		setMapMenu(not mapMenu.Visible)
	end)
	stageDescription = UIKit.label(squadPanel, "", {
		Position = UDim2.fromOffset(16, choicesTop + 38),
		Size = UDim2.new(1, -32, 0, 30),
		TextSize = 12,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	difficultyButton = UIKit.button(squadPanel, "", {
		Position = UDim2.fromOffset(14, choicesTop + 70),
		Size = UDim2.new(1, -28, 0, 36),
		TextSize = 15,
	}, function()
		local folder = squadFolder()
		if folder then
			Remotes.get("SquadAction"):FireServer("SetDifficulty", nextIn(Difficulties.Order, folder:GetAttribute("Difficulty")))
		end
	end)
	-- Modifiers: small toggles under the difficulty.
	local modRow = UIKit.frame(squadPanel, {
		Position = UDim2.fromOffset(14, choicesTop + 112),
		Size = UDim2.new(1, -28, 0, 26),
		BackgroundTransparency = 1,
	})
	UIKit.list(modRow, Enum.FillDirection.Horizontal, 4)
	for i, id in Difficulties.Modifiers.Order do
		local info = Difficulties.Modifiers[id]
		modifierButtons[id] = UIKit.button(modRow, info.Name, {
			Size = UDim2.fromOffset(52, 26),
			TextSize = 9,
			TextWrapped = true,
			LayoutOrder = i,
			BackgroundColor3 = UIKit.Colors.PanelLight,
			TextColor3 = UIKit.Colors.Muted,
		}, function()
			Remotes.get("SquadAction"):FireServer("ToggleModifier", id)
		end)
	end
	local buttonsTop = choicesTop + 146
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

-- QUICK DEPLOY: the big button bottom-centre, with the stage and difficulty you'd like underneath.
local function buildDeployCard()
	deployCard = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(440, 156),
	}, UIKit.Colors.Good)
	quickButton = UIKit.button(deployCard, "SET OUT", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.new(1, -28, 0, 58),
		BackgroundColor3 = UIKit.Colors.Good,
		TextColor3 = Color3.fromRGB(10, 20, 14),
		TextSize = 28,
		Font = UIKit.Fonts.Title,
	}, function()
		Remotes.get("SquadAction"):FireServer("QuickDeploy")
	end)
	quickHint = UIKit.label(deployCard, "", {
		Position = UDim2.fromOffset(14, 74),
		Size = UDim2.new(1, -28, 0, 20),
		TextSize = 13,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
	})
	preferenceRow = UIKit.frame(deployCard, {
		Position = UDim2.fromOffset(14, 102),
		Size = UDim2.new(1, -28, 0, 40),
		BackgroundTransparency = 1,
	})
	prefStageButton = UIKit.button(preferenceRow, "", {
		Size = UDim2.new(0.5, -4, 1, 0),
		TextSize = 13,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, function()
		setMapMenu(not mapMenu.Visible)
	end)
	prefDifficultyButton = UIKit.button(preferenceRow, "", {
		Position = UDim2.new(0.5, 4, 0, 0),
		Size = UDim2.new(0.5, -4, 1, 0),
		TextSize = 13,
	}, function()
		Remotes.get("SquadAction"):FireServer("SetDifficulty", nextIn(Difficulties.Order, LocalPlayer:GetAttribute("PreferredDifficulty")))
	end)
end

local function updateDeployCard(folder: Instance?)
	if not folder then
		quickButton.Text = "SET OUT"
		quickButton.Active = true
		quickButton.AutoButtonColor = true
		quickButton.BackgroundTransparency = 0
		quickHint.Text = "Joins an open squad, or starts right away with bots in the empty slots."
		preferenceRow.Visible = true
		prefStageButton.Text = stageText(LocalPlayer:GetAttribute("PreferredCampaign"), true)
		paintDifficulty(prefDifficultyButton, LocalPlayer:GetAttribute("PreferredDifficulty"), true)
		deployCard.Size = UDim2.fromOffset(440, 156)
		return
	end
	local status = folder:GetAttribute("Status")
	local isHost = folder:GetAttribute("Host") == LocalPlayer.UserId
	preferenceRow.Visible = false
	deployCard.Size = UDim2.fromOffset(440, 104)
	local ready = isHost and status ~= "Deploying"
	quickButton.Text = if status == "Deploying" then "SETTING OUT…" elseif isHost then "SET OUT NOW" else "WAITING FOR THE SQUAD"
	quickButton.Active = ready
	quickButton.AutoButtonColor = ready
	quickButton.BackgroundTransparency = if ready then 0 else 0.5
	quickHint.Text = if isHost then "You're the host: set the campaign, difficulty and modifiers on the right." else "The squad host picks the campaign and difficulty."
end

---------------------------------------------------------------------------------------------------
-- The map menu

-- The map you'd play now, and whether you may change it: the squad's (only its host changes it), or the one
-- you'd like when you set out or start a squad.
local function mapChoice(): (string, boolean)
	local folder = squadFolder()
	if folder then
		local choice = folder:GetAttribute("Campaign")
		local canChange = folder:GetAttribute("Host") == LocalPlayer.UserId and folder:GetAttribute("Status") ~= "Deploying"
		return if Campaigns.isChoice(choice) then choice else Campaigns.Default, canChange
	end
	local preferred = LocalPlayer:GetAttribute("PreferredCampaign")
	return if Campaigns.isChoice(preferred) then preferred else Campaigns.Default, true
end

-- The campaign's boss, from its story (Shared.Story.<Id>).
local function bossOf(id: string): string?
	local stories = Shared:FindFirstChild("Story")
	local module = stories and stories:FindFirstChild(id)
	if not (module and module:IsA("ModuleScript")) then
		return nil
	end
	local ok, story = pcall(require, module)
	if ok and typeof(story) == "table" and typeof(story.Boss) == "table" and typeof(story.Boss.Name) == "string" then
		return story.Boss.Name
	end
	return nil
end

local WEATHER = { Rain = "Rain and sea fog", Snow = "Snow and ice", Spores = "Spore haze" }

local function progressText(id: string): (string, boolean)
	if not Campaigns.isCampaign(id) then
		return "", false
	end
	local notes = LocalPlayer:GetAttribute("NotesFound_" .. id) or 0
	local best = LocalPlayer:GetAttribute("BestClear_" .. id)
	return string.format("Notes %d/10%s", notes, if best then "   ·   cleared on " .. string.lower(tostring(best)) else ""), best ~= nil
end

local function refreshMapMenu()
	local choice, canChange = mapChoice()
	for id, card in mapCards do
		local selected = id == choice
		card.Stroke.Color = if selected then UIKit.Colors.Gold else UIKit.Colors.Bone
		card.Stroke.Thickness = if selected then 3 else 1
		card.Stroke.Transparency = if selected then 0 else 0.7
		card.Tag.Text = if selected then "SELECTED" elseif canChange then "CHOOSE" else ""
		card.Tag.TextColor3 = if selected then UIKit.Colors.Gold else UIKit.Colors.Muted
		local text, cleared = progressText(id)
		card.Progress.Text = text
		card.Progress.TextColor3 = if cleared then UIKit.Colors.Gold else UIKit.Colors.Muted
		card.Button.AutoButtonColor = canChange
	end
	mapHint.Text = if squadFolder() and not canChange
		then "The squad's host picks the map."
		elseif squadFolder() then "You're the host: the whole squad plays the map you pick."
		else "The map you'll play when you SET OUT or start a squad on a pad."
end

local function buildMapMenu()
	local choices = Campaigns.choices()
	local cardWidth, gap = 214, 10
	local width = #choices * cardWidth + (#choices - 1) * gap + 32
	mapMenu = UIKit.panel(gui, {
		Name = "MapMenu",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromOffset(width, 392),
		Visible = false,
		ZIndex = 5,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = mapMenu
	local function fit()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((viewport.X - 24) / width, (viewport.Y - 24) / 392), 0.45, 1)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	UIKit.label(mapMenu, "CHOOSE A MAP", {
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -140, 0, 30),
		TextSize = 22,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	mapHint = UIKit.label(mapMenu, "", {
		Position = UDim2.fromOffset(16, 40),
		Size = UDim2.new(1, -140, 0, 18),
		TextSize = 13,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.button(mapMenu, "CLOSE (M)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 12),
		Size = UDim2.fromOffset(110, 32),
		TextSize = 14,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, function()
		setMapMenu(false)
	end)
	for i, id in choices do
		local campaign = Campaigns.get(id)
		local color = if campaign then campaign.Color else UIKit.Colors.Muted
		local card = UIKit.button(mapMenu, "", {
			Name = "Map_" .. id,
			Position = UDim2.fromOffset(16 + (i - 1) * (cardWidth + gap), 70),
			Size = UDim2.fromOffset(cardWidth, 306),
			BackgroundColor3 = UIKit.Colors.PanelLight,
			LayoutOrder = i,
		}, function()
			local _, canChange = mapChoice()
			if not canChange then
				showBanner("The squad's host picks the map", UIKit.Colors.Muted, 2)
				return
			end
			Remotes.get("SquadAction"):FireServer("SetCampaign", id)
			task.delay(0.35, function()
				if mapMenu.Visible then
					setMapMenu(false)
				end
			end)
		end)
		local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
		local band = UIKit.frame(card, {
			Size = UDim2.new(1, 0, 0, 64),
			BackgroundColor3 = color,
			BackgroundTransparency = 0.15,
		})
		UIKit.corner(band, 3)
		UIKit.label(band, string.upper(Campaigns.displayName(id)), {
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(1, -24, 0, 32),
			TextSize = 24,
			Font = UIKit.Fonts.Title,
			TextColor3 = Color3.fromRGB(16, 18, 20),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		UIKit.label(band, if campaign then campaign.Region else "Any of the three", {
			Position = UDim2.fromOffset(12, 38),
			Size = UDim2.new(1, -24, 0, 18),
			TextSize = 13,
			Font = UIKit.Fonts.Body,
			TextColor3 = Color3.fromRGB(30, 32, 34),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		UIKit.label(card, if campaign then campaign.Description else "One of Low Tide, Cold Iron or Green Silence, picked when you set out.", {
			Position = UDim2.fromOffset(12, 74),
			Size = UDim2.new(1, -24, 0, 96),
			TextSize = 13,
			Font = UIKit.Fonts.Light,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local boss = if campaign then bossOf(id) else nil
		UIKit.label(card, if boss then "BOSS: " .. string.upper(boss) else (if campaign then "" else "BOSS: ?"), {
			Position = UDim2.fromOffset(12, 176),
			Size = UDim2.new(1, -24, 0, 18),
			TextSize = 13,
			Font = UIKit.Fonts.Heading,
			TextColor3 = UIKit.Colors.Orange,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		UIKit.label(card, if campaign then "WEATHER: " .. string.upper(WEATHER[campaign.Weather] or campaign.Weather) else "", {
			Position = UDim2.fromOffset(12, 198),
			Size = UDim2.new(1, -24, 0, 18),
			TextSize = 12,
			Font = UIKit.Fonts.Heading,
			TextColor3 = UIKit.Colors.Shield,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local progress = UIKit.label(card, "", {
			Position = UDim2.fromOffset(12, 222),
			Size = UDim2.new(1, -24, 0, 36),
			TextSize = 12,
			Font = UIKit.Fonts.Light,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local tag = UIKit.label(card, "", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -24, 0, 24),
			TextSize = 16,
			Font = UIKit.Fonts.Title,
		})
		mapCards[id] = { Button = card, Stroke = stroke, Tag = tag, Progress = progress }
	end
end

setMapMenu = function(open: boolean)
	mapMenu.Visible = open
	ClientState.setMenu("MapMenu", open)
	if open then
		if heroMenu.Visible then
			setHeroMenu(false)
		end
		if treeMenu.Visible then
			setTreeMenu(false)
		end
		refreshMapMenu()
		UIKit.focusFirst(mapMenu)
	else
		UIKit.releaseFocus(mapMenu)
	end
end

---------------------------------------------------------------------------------------------------
-- The hero tree

local TREE_COLUMN, TREE_NODE_H, TREE_GAP = 292, 86, 20

local function shownHero(): string
	local hero = treeHero or Classes.resolve(LocalPlayer:GetAttribute("Class")) or Classes.Order[1]
	return hero
end

local function treeState(heroId: string): ({ [string]: number }, number, number)
	local ranks = Talents.decode(LocalPlayer:GetAttribute("Talents_" .. heroId))
	local level = LocalPlayer:GetAttribute("ClassLevel_" .. heroId) or 1
	local left = LocalPlayer:GetAttribute("TalentPoints_" .. heroId)
	if typeof(left) ~= "number" then
		left = Talents.points(level) - Talents.spent(ranks)
	end
	return ranks, level, left
end

local function refreshTree()
	local heroId = shownHero()
	local class = Classes.get(heroId)
	local tree = Talents.tree(heroId)
	if not class or not tree then
		return
	end
	local ranks, level, left = treeState(heroId)
	treeTitle.Text = string.upper(class.Name) .. "  ·  HERO TREE"
	treeTitle.TextColor3 = class.Color
	treeInfo.Text = string.format(
		"Level %d  ·  %d of %d points to spend  ·  a point every level (hero XP from every run, won or lost). The bonuses apply to every run as the %s.",
		level,
		left,
		Talents.points(level),
		class.Name
	)
	for id, tab in treeTabs do
		local other = Classes.get(id)
		local _, _, otherLeft = treeState(id)
		tab.Text = string.upper(other and other.Name or id) .. (if otherLeft > 0 then string.format(" (%d)", otherLeft) else "")
		tab.BackgroundColor3 = if id == heroId then (other and other.Color or UIKit.Colors.Accent) else UIKit.Colors.PanelLight
		tab.TextColor3 = if id == heroId then Color3.fromRGB(16, 18, 20) else UIKit.Colors.Text
	end
	for b, branch in tree.Branches do
		treeBranchNames[b].Text = string.upper(branch.Name)
		treeBranchBlurbs[b].Text = branch.Blurb
		for tier, node in branch.Nodes do
			local view = treeNodes[b][tier]
			local rank = ranks[node.Id] or 0
			local canBuy, why = Talents.canBuy(heroId, ranks, node.Id, Talents.spent(ranks) + left)
			view.Name.Text = node.Name
			view.Rank.Text = string.rep("■", rank) .. string.rep("□", node.MaxRank - rank)
			view.Button:SetAttribute("Node", node.Id)
			local text = node.Text
			if rank >= node.MaxRank then
				view.State.Text = text
				view.Stroke.Color = UIKit.Colors.Gold
				view.Stroke.Transparency = 0
				view.Stroke.Thickness = 2
				view.Rank.TextColor3 = UIKit.Colors.Gold
				view.Button.BackgroundTransparency = 0.05
			elseif canBuy then
				view.State.Text = text .. "  —  click to take"
				view.Stroke.Color = UIKit.Colors.Good
				view.Stroke.Transparency = 0
				view.Stroke.Thickness = 2
				view.Rank.TextColor3 = UIKit.Colors.Good
				view.Button.BackgroundTransparency = 0.05
			else
				local locked = tier > 1 and (ranks[branch.Nodes[tier - 1].Id] or 0) < 1
				view.State.Text = text .. (if locked then "  —  " .. (why or "locked") else "")
				view.Stroke.Color = if rank > 0 then UIKit.Colors.Accent else UIKit.Colors.Bone
				view.Stroke.Transparency = if rank > 0 then 0.1 else 0.75
				view.Stroke.Thickness = 1
				view.Rank.TextColor3 = if rank > 0 then UIKit.Colors.Accent else UIKit.Colors.Muted
				view.Button.BackgroundTransparency = if locked then 0.55 else 0.2
			end
		end
	end
	if os.clock() > treeResetArmed then
		treeReset.Text = "RESET TREE (free)"
	end
end

local function buildTreeMenu()
	local width = 3 * TREE_COLUMN + 2 * 16 + 32
	local height = 120 + 52 + 4 * TREE_NODE_H + 3 * TREE_GAP + 64
	treeMenu = UIKit.panel(gui, {
		Name = "TreeMenu",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		Visible = false,
		ZIndex = 6,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = treeMenu
	local function fit()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((viewport.X - 24) / width, (viewport.Y - 24) / height), 0.45, 1)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	treeTitle = UIKit.label(treeMenu, "", {
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -150, 0, 30),
		TextSize = 24,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	treeInfo = UIKit.label(treeMenu, "", {
		Position = UDim2.fromOffset(16, 42),
		Size = UDim2.new(1, -32, 0, 34),
		TextSize = 13,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	UIKit.button(treeMenu, "CLOSE (T)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 12),
		Size = UDim2.fromOffset(110, 32),
		TextSize = 14,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, function()
		setTreeMenu(false)
	end)
	-- One tab per hero: every hero has its own tree and points.
	local tabs = UIKit.frame(treeMenu, {
		Position = UDim2.fromOffset(16, 80),
		Size = UDim2.new(1, -32, 0, 30),
		BackgroundTransparency = 1,
	})
	UIKit.list(tabs, Enum.FillDirection.Horizontal, 6)
	for i, id in Classes.Order do
		treeTabs[id] = UIKit.button(tabs, id, {
			Size = UDim2.fromOffset(math.floor((width - 32 - 5 * 6) / 6), 30),
			TextSize = 13,
			LayoutOrder = i,
		}, function()
			treeHero = id
			refreshTree()
		end)
	end
	for b = 1, 3 do
		local x = 16 + (b - 1) * (TREE_COLUMN + 16)
		treeBranchNames[b] = UIKit.label(treeMenu, "", {
			Position = UDim2.fromOffset(x, 120),
			Size = UDim2.fromOffset(TREE_COLUMN, 26),
			TextSize = 20,
			Font = UIKit.Fonts.Title,
			TextColor3 = UIKit.Colors.Accent,
		})
		treeBranchBlurbs[b] = UIKit.label(treeMenu, "", {
			Position = UDim2.fromOffset(x, 146),
			Size = UDim2.fromOffset(TREE_COLUMN, 18),
			TextSize = 12,
			Font = UIKit.Fonts.Light,
			TextColor3 = UIKit.Colors.Muted,
		})
		treeNodes[b] = {}
		for tier = 1, 4 do
			local y = 172 + (tier - 1) * (TREE_NODE_H + TREE_GAP)
			if tier > 1 then
				-- the line from the node above
				UIKit.frame(treeMenu, {
					Position = UDim2.fromOffset(x + TREE_COLUMN / 2 - 1, y - TREE_GAP),
					Size = UDim2.fromOffset(2, TREE_GAP),
					BackgroundColor3 = UIKit.Colors.Bone,
					BackgroundTransparency = 0.6,
				})
			end
			local button = UIKit.button(treeMenu, "", {
				Name = string.format("Node_%d_%d", b, tier),
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(TREE_COLUMN, TREE_NODE_H),
				BackgroundColor3 = UIKit.Colors.PanelLight,
				AutoButtonColor = true,
			}, function()
				local heroId = shownHero()
				local nodeId = (treeNodes[b][tier].Button):GetAttribute("Node")
				if typeof(nodeId) == "string" then
					Remotes.get("Talent"):FireServer("Spend", heroId, nodeId)
				end
			end)
			local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
			local name = UIKit.label(button, "", {
				Position = UDim2.fromOffset(10, 6),
				Size = UDim2.new(1, -80, 0, 22),
				TextSize = 17,
				Font = UIKit.Fonts.Heading,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			local rank = UIKit.label(button, "", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 6),
				Size = UDim2.fromOffset(70, 22),
				TextSize = 16,
				Font = UIKit.Fonts.Mono,
				TextXAlignment = Enum.TextXAlignment.Right,
			})
			local state = UIKit.label(button, "", {
				Position = UDim2.fromOffset(10, 30),
				Size = UDim2.new(1, -20, 0, 50),
				TextSize = 12,
				Font = UIKit.Fonts.Light,
				TextColor3 = UIKit.Colors.Bone,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
			treeNodes[b][tier] = { Button = button, Stroke = stroke, Rank = rank, State = state, Name = name }
		end
	end
	treeReset = UIKit.button(treeMenu, "RESET TREE (free)", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -14),
		Size = UDim2.fromOffset(220, 34),
		TextSize = 14,
		BackgroundColor3 = UIKit.Colors.PanelLight,
		TextColor3 = UIKit.Colors.Text,
	}, function()
		if os.clock() <= treeResetArmed then
			treeResetArmed = 0
			Remotes.get("Talent"):FireServer("Reset", shownHero())
			treeReset.Text = "RESET TREE (free)"
		else
			treeResetArmed = os.clock() + 3
			treeReset.Text = "CLICK AGAIN TO RESET"
		end
	end)
	UIKit.label(treeMenu, "Each node needs a rank in the one above it. A full tree costs 24 points; a top-level hero has 19, so choose.", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 252, 1, -14),
		Size = UDim2.new(1, -268, 0, 34),
		TextSize = 12,
		Font = UIKit.Fonts.Light,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

setTreeMenu = function(open: boolean)
	treeMenu.Visible = open
	ClientState.setMenu("TreeMenu", open)
	if open then
		treeHero = nil
		if heroMenu.Visible then
			setHeroMenu(false)
		end
		if mapMenu.Visible then
			setMapMenu(false)
		end
		refreshTree()
		UIKit.focusFirst(treeMenu)
	else
		UIKit.releaseFocus(treeMenu)
	end
end

local function updateSquad()
	local folder = squadFolder()
	squadPanel.Visible = folder ~= nil
	updateDeployCard(folder)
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
		squadStatus.Text = "Heading out…"
		squadStatus.TextColor3 = UIKit.Colors.Gold
	elseif status == "WaitingForHost" then
		squadStatus.Text = if isHost then "Press Start when you're ready" else "Waiting for the host to start"
		squadStatus.TextColor3 = UIKit.Colors.Muted
	elseif endsAt > 0 then
		squadStatus.Text = "Setting out in " .. Util.formatTime(endsAt - ClientState.serverNow())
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
	local stageId = folder:GetAttribute("Campaign")
	local active = string.split(folder:GetAttribute("Modifiers") or "", ",")
	for id, button in modifierButtons do
		local on = table.find(active, id) ~= nil
		button.BackgroundColor3 = if on then UIKit.Colors.Orange else UIKit.Colors.PanelLight
		button.TextColor3 = if on then Color3.fromRGB(20, 16, 12) else UIKit.Colors.Muted
		button.Active = canHost
		button.AutoButtonColor = canHost
	end
	stageButton.Text = stageText(stageId, canHost) .. (if canHost then "" else "  ·  host decides")
	stageButton.BackgroundTransparency = if canHost then 0 else 0.5
	stageDescription.Text = stageBlurb(stageId)
	paintDifficulty(difficultyButton, folder:GetAttribute("Difficulty"), canHost)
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
	buildDeployCard()
	buildMapMenu()
	buildTreeMenu()

	local header = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(620, 58),
	})
	UIKit.label(header, "ZOMBIE SIEGE  ·  THE KILN WAYSTATION", {
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 16,
		Font = UIKit.Fonts.Title,
	})
	UIKit.label(header, "1 · Hero (H)    2 · Hero tree (T)    3 · Map (M)    4 · SET OUT    — or step onto a squad pad with friends.", {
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
	treeButton = UIKit.button(gui, "HERO TREE (T)", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 56),
		Size = UDim2.fromOffset(140, 34),
		TextSize = 12,
		Font = UIKit.Fonts.Title,
		BackgroundColor3 = UIKit.Colors.Gold,
	}, function()
		setTreeMenu(not treeMenu.Visible)
	end)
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

	-- When a part of the lobby's start-up failed, the server says what (ReplicatedStorage's LobbyNotice).
	local notice = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -48),
		Size = UDim2.fromOffset(720, 36),
		TextSize = 13,
		Font = UIKit.Fonts.Mono,
		TextColor3 = UIKit.Colors.Bad,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeTransparency = 0.5,
	})
	local function showNotice()
		local text = ReplicatedStorage:GetAttribute("LobbyNotice")
		notice.Text = if typeof(text) == "string" then "Lobby problem: " .. text else ""
	end
	ReplicatedStorage:GetAttributeChangedSignal("LobbyNotice"):Connect(showNotice)
	showNotice()

	Remotes.get("Notify").OnClientEvent:Connect(function(text, color, duration)
		if typeof(text) == "string" then
			showBanner(text, if typeof(color) == "Color3" then color else nil, if typeof(duration) == "number" then duration else nil)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			setHeroMenu(not heroMenu.Visible)
		elseif not processed and input.KeyCode == Enum.KeyCode.M then
			setMapMenu(not mapMenu.Visible)
		elseif not processed and input.KeyCode == Enum.KeyCode.T then
			setTreeMenu(not treeMenu.Visible)
		end
	end)

	-- The class menu stays closed until asked for (H or CLASSES); arriving shows the safehouse and a hint.
	task.delay(1.5, function()
		if not heroMenu.Visible then
			showBanner("H: choose your hero  ·  T: its hero tree  ·  M: the map  ·  then SET OUT or step onto a squad pad", UIKit.Colors.Text, 6)
		end
	end)

	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock < 0.15 then
			return
		end
		clock = 0
		local classId = LocalPlayer:GetAttribute("Class")
		local class = Classes.get(classId)
		cards.setSelected(if class then classId else nil)
		cards.refresh()
		local points = if class then LocalPlayer:GetAttribute("TalentPoints_" .. class.Id) else nil
		heroLabel.Text = if class
			then string.format(
				"HERO: %s  ·  LEVEL %d%s",
				string.upper(class.Name),
				LocalPlayer:GetAttribute("ClassLevel_" .. classId) or 1,
				if typeof(points) == "number" and points > 0 then string.format("  ·  %d TREE POINT%s (T)", points, if points == 1 then "" else "S") else ""
			)
			else "HERO: NONE"
		heroLabel.TextColor3 = if class then class.Color else UIKit.Colors.Muted
		heroButton.Visible = not heroMenu.Visible
		updateSquad()
		if mapMenu.Visible then
			refreshMapMenu()
		end
		if treeMenu.Visible then
			refreshTree()
		end
		treeButton.Visible = not treeMenu.Visible
	end)
end

return LobbyUI
