-- In-match HUD, laid out like the concept art:
--   top left     squad list (every player and bot: portrait, name, health, shield, downed)
--   top centre   ZOMBIE SIEGE title, wave line, core health, boss bar
--   bottom left  your portrait, HP, shield and stamina, coins and cards
--   bottom right abilities (icons, names, cooldowns), ammo and fire mode for the Commando
--   centre       crosshair (red dot while aiming down sights), hit markers, banners, downed overlay
-- plus the end-of-match results. Attributes it reads are listed in docs/SCIFI_CONTRACT.md; any that
-- aren't set yet just hide their element.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cards = require(Shared.Config.Cards)
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local ClientState = require(Shared.UI.ClientState)
local Images = require(Shared.UI.Images)
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local C = UIKit.Colors

local HUD = {}

type SquadRow = {
	Frame: Frame,
	Portrait: ImageLabel,
	Badge: TextLabel,
	Name: TextLabel,
	Health: UIKit.Bar,
	Shield: UIKit.Bar,
	Down: TextLabel,
}
type Slot = { Frame: Frame, Icon: ImageLabel, Key: TextLabel, Glyph: TextLabel, Name: TextLabel, Shade: Frame, Time: TextLabel, Stroke: UIStroke }

local gui: ScreenGui
local waveLabel: TextLabel
local subLabel: TextLabel
local coreBar: UIKit.Bar
local bossFrame: Frame
local bossBar: UIKit.Bar
local bossName: TextLabel
local squadList: Frame
local squadRows: { SquadRow } = {}
local selfPortrait: ImageLabel
local selfBadge: TextLabel
local heroLabel: TextLabel
local hpLabel: TextLabel
local healthBar: UIKit.Bar
local shieldBar: UIKit.Bar
local shieldLabel: TextLabel
local staminaBar: UIKit.Bar
local staminaLabel: TextLabel
local coinsLabel: TextLabel
local cardsLabel: TextLabel
local slots: { [string]: Slot } = {}
local abilityRow: Frame
local ammoPanel: Frame
local ammoLabel: TextLabel
local reserveLabel: TextLabel
local fireModeLabel: TextLabel
local crosshair: Frame
local redDot: Frame
local scope: Frame
local hitMarker: Frame
local banner: TextLabel
local downedLabel: TextLabel
local resultsFrame: Frame?
local helpLabel: TextLabel

local SLOT_KEYS = { "Primary", "Heavy", "Q", "E", "F" }
local SLOT_INPUT = { Primary = "LMB", Heavy = "RMB", Q = "Q", E = "E", F = "F" }
local MAX_SQUAD_ROWS = 6
local bannerToken: {}? = nil
local hitToken: {}? = nil

local function heroOf(name: any): any
	return if typeof(name) == "string" and name ~= "" then Heroes[name] else nil
end

local function slotName(hero: any, key: string): string
	if key == "Primary" then
		return hero.Primary.Label
	elseif key == "Heavy" then
		return if hero.Primary.Type == "Gun" then "Aim Down Sights" else "Heavy Attack"
	end
	return hero.Abilities[key].Name
end

local function iconName(heroName: string, key: string): string
	return string.format("Icon_%s_%s", heroName, key)
end

---------------------------------------------------------------------------------------------------
-- Building

local function buildTop()
	local top = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(470, 104),
	})
	-- Title plate.
	local plate = UIKit.frame(top, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(260, 30),
		BackgroundColor3 = Color3.fromRGB(12, 26, 32),
		BackgroundTransparency = 0.05,
		ZIndex = 3,
	})
	UIKit.stroke(plate, C.Accent, 1.5, 0.2)
	UIKit.label(plate, "ZOMBIE SIEGE", {
		Size = UDim2.fromScale(1, 1),
		Font = UIKit.Fonts.Title,
		TextSize = 18,
		TextColor3 = C.Text,
		ZIndex = 4,
	})
	waveLabel = UIKit.label(top, "", {
		Position = UDim2.fromOffset(10, 22),
		Size = UDim2.new(1, -20, 0, 28),
		Font = UIKit.Fonts.Title,
		TextSize = 17,
		TextColor3 = C.Text,
	})
	coreBar = UIKit.bar(top, UDim2.new(1, -32, 0, 14), C.Good, { Position = UDim2.fromOffset(16, 54) }, 20)
	coreBar.Label.Text = ""
	subLabel = UIKit.label(top, "", {
		Position = UDim2.fromOffset(10, 72),
		Size = UDim2.new(1, -20, 0, 26),
		TextSize = 13,
		Font = UIKit.Fonts.Body,
		TextColor3 = C.Muted,
	})

	bossFrame = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 124),
		Size = UDim2.fromOffset(560, 46),
		Visible = false,
	}, C.Bad)
	bossName = UIKit.label(bossFrame, "", {
		Position = UDim2.fromOffset(12, 3),
		Size = UDim2.new(1, -24, 0, 18),
		Font = UIKit.Fonts.Title,
		TextSize = 13,
		TextColor3 = C.Bad,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	bossBar = UIKit.bar(bossFrame, UDim2.new(1, -24, 0, 14), C.Bad, { Position = UDim2.fromOffset(12, 24) }, 10)
end

local function buildSquadList()
	squadList = UIKit.frame(gui, {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(250, 60 * MAX_SQUAD_ROWS),
		BackgroundTransparency = 1,
	})
	UIKit.list(squadList, Enum.FillDirection.Vertical, 6)
	for index = 1, MAX_SQUAD_ROWS do
		local row = UIKit.panel(squadList, { Size = UDim2.fromOffset(250, 54), LayoutOrder = index, Visible = false })
		local portrait = Instance.new("ImageLabel")
		portrait.Size = UDim2.fromOffset(44, 44)
		portrait.Position = UDim2.fromOffset(5, 5)
		portrait.BackgroundColor3 = Color3.fromRGB(16, 24, 32)
		portrait.BorderSizePixel = 0
		portrait.ScaleType = Enum.ScaleType.Crop
		portrait.Parent = row
		UIKit.corner(portrait, 3)
		UIKit.stroke(portrait, C.Accent, 1, 0.5)
		local badge = UIKit.badge(row, "?", C.Accent, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(5, 5), Visible = false })
		local name = UIKit.label(row, "", {
			Position = UDim2.fromOffset(56, 4),
			Size = UDim2.new(1, -62, 0, 18),
			Font = UIKit.Fonts.Title,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local health = UIKit.bar(row, UDim2.new(1, -64, 0, 10), C.Good, { Position = UDim2.fromOffset(56, 25) }, 5)
		local shield = UIKit.bar(row, UDim2.new(1, -64, 0, 6), C.Shield, { Position = UDim2.fromOffset(56, 39) })
		local down = UIKit.label(row, "DOWN", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.fromOffset(60, 16),
			Font = UIKit.Fonts.Heading,
			TextSize = 12,
			TextColor3 = C.Bad,
			TextXAlignment = Enum.TextXAlignment.Right,
			Visible = false,
		})
		squadRows[index] = { Frame = row, Portrait = portrait, Badge = badge, Name = name, Health = health, Shield = shield, Down = down }
	end
end

local playerPanel: Frame

local function buildPlayerPanel()
	local panel = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.fromOffset(360, 120),
	})
	playerPanel = panel
	selfPortrait = Instance.new("ImageLabel")
	selfPortrait.Size = UDim2.fromOffset(92, 92)
	selfPortrait.Position = UDim2.fromOffset(12, 14)
	selfPortrait.BackgroundColor3 = Color3.fromRGB(16, 24, 32)
	selfPortrait.BorderSizePixel = 0
	selfPortrait.ScaleType = Enum.ScaleType.Crop
	selfPortrait.Parent = panel
	UIKit.corner(selfPortrait, 4)
	UIKit.stroke(selfPortrait, C.Accent, 1.5, 0.3)
	selfBadge = UIKit.badge(panel, "?", C.Accent, { Size = UDim2.fromOffset(92, 92), Position = UDim2.fromOffset(12, 14), Visible = false })
	heroLabel = UIKit.label(panel, "", {
		Position = UDim2.fromOffset(116, 8),
		Size = UDim2.new(1, -128, 0, 16),
		Font = UIKit.Fonts.Title,
		TextSize = 11,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	hpLabel = UIKit.label(panel, "", {
		Position = UDim2.fromOffset(116, 22),
		Size = UDim2.new(1, -128, 0, 30),
		Font = UIKit.Fonts.Title,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
	})
	healthBar = UIKit.bar(panel, UDim2.new(1, -128, 0, 14), C.Good, { Position = UDim2.fromOffset(116, 54) }, 8)
	healthBar.Label.Text = ""
	shieldBar = UIKit.bar(panel, UDim2.new(1, -128, 0, 8), C.Shield, { Position = UDim2.fromOffset(116, 74) })
	shieldLabel = UIKit.label(panel, "", {
		Position = UDim2.fromOffset(116, 82),
		Size = UDim2.new(0.5, -64, 0, 14),
		Font = UIKit.Fonts.Body,
		TextSize = 11,
		TextColor3 = C.Shield,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	staminaBar = UIKit.bar(panel, UDim2.new(1, -128, 0, 6), C.Stamina, { Position = UDim2.fromOffset(116, 98) })
	staminaLabel = UIKit.label(panel, "STAMINA", {
		Position = UDim2.fromOffset(116, 104),
		Size = UDim2.new(1, -128, 0, 14),
		Font = UIKit.Fonts.Body,
		TextSize = 10,
		TextColor3 = C.Stamina,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	coinsLabel = UIKit.label(panel, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 82),
		Size = UDim2.fromOffset(120, 14),
		Font = UIKit.Fonts.Heading,
		TextSize = 13,
		TextColor3 = C.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	cardsLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -142),
		Size = UDim2.fromOffset(420, 40),
		TextSize = 12,
		Font = UIKit.Fonts.Light,
		TextColor3 = Color3.fromRGB(215, 180, 255),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeTransparency = 0.5,
		Visible = false,
	})
end

local function buildAbilities()
	abilityRow = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -14),
		Size = UDim2.fromOffset(#SLOT_KEYS * 82 + (#SLOT_KEYS - 1) * 8, 104),
		BackgroundTransparency = 1,
	})
	UIKit.list(abilityRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right)
	for index, key in SLOT_KEYS do
		local holder = UIKit.frame(abilityRow, { Size = UDim2.fromOffset(82, 104), BackgroundTransparency = 1, LayoutOrder = index })
		local frame = UIKit.panel(holder, { Size = UDim2.fromOffset(82, 74) })
		local stroke = frame:FindFirstChildOfClass("UIStroke") :: UIStroke
		local icon = Instance.new("ImageLabel")
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromOffset(56, 56)
		icon.BackgroundTransparency = 1
		icon.Parent = frame
		local glyph = UIKit.label(frame, "", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(60, 34),
			Font = UIKit.Fonts.Title,
			TextSize = 22,
			TextColor3 = C.Accent,
		})
		local shade = UIKit.frame(frame, { Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, ZIndex = 4 })
		local time = UIKit.label(frame, "", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 0.5),
			Font = UIKit.Fonts.Title,
			TextSize = 20,
			ZIndex = 5,
			TextStrokeTransparency = 0.3,
		})
		local keyLabel = UIKit.label(frame, SLOT_INPUT[key], {
			Position = UDim2.fromOffset(5, 3),
			Size = UDim2.fromOffset(40, 14),
			Font = UIKit.Fonts.Heading,
			TextSize = 11,
			TextColor3 = C.Orange,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 5,
		})
		local name = UIKit.label(holder, "", {
			Position = UDim2.fromOffset(-6, 76),
			Size = UDim2.new(1, 12, 0, 28),
			Font = UIKit.Fonts.Body,
			TextSize = 11,
			TextColor3 = C.Text,
			TextStrokeTransparency = 0.5,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		slots[key] = { Frame = frame, Icon = icon, Key = keyLabel, Glyph = glyph, Name = name, Shade = shade, Time = time, Stroke = stroke }
	end

	ammoPanel = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -126),
		Size = UDim2.fromOffset(190, 58),
		Visible = false,
	}, C.Orange)
	ammoLabel = UIKit.label(ammoPanel, "", {
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(0.55, -10, 1, -8),
		Font = UIKit.Fonts.Title,
		TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	reserveLabel = UIKit.label(ammoPanel, "", {
		Position = UDim2.new(0.55, 4, 0, 8),
		Size = UDim2.new(0.45, -14, 0, 22),
		Font = UIKit.Fonts.Title,
		TextSize = 15,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	fireModeLabel = UIKit.label(ammoPanel, "", {
		Position = UDim2.new(0.55, 4, 0, 32),
		Size = UDim2.new(0.45, -14, 0, 16),
		Font = UIKit.Fonts.Heading,
		TextSize = 12,
		TextColor3 = C.Orange,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

local function buildCenter()
	crosshair = UIKit.frame(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1 })
	local ring = UIKit.frame(crosshair, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1 })
	UIKit.corner(ring, 13)
	UIKit.stroke(ring, Color3.new(1, 1, 1), 1.5, 0.35)
	for _, spec in { { 0, -15, 2, 8 }, { 0, 15, 2, 8 }, { -15, 0, 8, 2 }, { 15, 0, 8, 2 } } do
		UIKit.frame(crosshair, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, spec[1], 0.5, spec[2]),
			Size = UDim2.fromOffset(spec[3], spec[4]),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.1,
		})
	end
	local dot = UIKit.frame(crosshair, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, 3), BackgroundColor3 = C.Accent, BackgroundTransparency = 0 })
	UIKit.corner(dot, 2)

	redDot = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Color3.fromRGB(255, 50, 40),
		BackgroundTransparency = 0,
		Visible = false,
	})
	UIKit.corner(redDot, 3)
	UIKit.stroke(redDot, Color3.fromRGB(255, 120, 100), 2, 0.6)

	-- The Marksman's scope: a round window whose very thick black outline covers the rest of the
	-- screen, with fine cross hairs and a violet centre dot.
	scope = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.86),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 0,
	})
	local window = Instance.new("UICorner")
	window.CornerRadius = UDim.new(0.5, 0)
	window.Parent = scope
	local blackout = Instance.new("UIStroke")
	blackout.Color = Color3.new(0, 0, 0)
	blackout.Thickness = 2500
	blackout.Transparency = 0.02
	blackout.Parent = scope
	for _, spec in { { UDim2.new(1, 0, 0, 1) }, { UDim2.new(0, 1, 1, 0) } } do
		UIKit.frame(scope, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = spec[1],
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.2,
			ZIndex = 0,
		})
	end
	local scopeDot = UIKit.frame(scope, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Color3.fromRGB(190, 140, 255),
		BackgroundTransparency = 0,
		ZIndex = 0,
	})
	UIKit.corner(scopeDot, 2)

	hitMarker = UIKit.frame(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Visible = false })
	for _, spec in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		UIKit.frame(hitMarker, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, spec[1] * 9, 0.5, spec[2] * 9),
			Size = UDim2.fromOffset(9, 2),
			Rotation = if spec[1] * spec[2] > 0 then 45 else -45,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0,
		})
	end

	banner = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(900, 60),
		TextSize = 28,
		Font = UIKit.Fonts.Title,
		TextStrokeTransparency = 0.4,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.new(0, 0, 0),
	})
	downedLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(760, 60),
		TextSize = 20,
		Font = UIKit.Fonts.Title,
		TextColor3 = C.Gold,
		TextStrokeTransparency = 0.4,
		Visible = false,
	})
	helpLabel = UIKit.label(gui, "LMB attack · RMB heavy / aim · Space roll (hold: sprint) · Q E F abilities · R reload · V fire mode · G interact · H heroes · Shift shift lock", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(760, 16),
		TextSize = 11,
		TextColor3 = C.Muted,
		Font = UIKit.Fonts.Light,
		TextStrokeTransparency = 0.6,
	})
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		helpLabel.Visible = false
	end
end

---------------------------------------------------------------------------------------------------
-- Banners, hit markers, results

function HUD.showBanner(text: string, color: Color3?, duration: number?)
	banner.Text = string.upper(text)
	banner.TextColor3 = color or C.Text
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

local function showHitMarker(info: any)
	local kill = typeof(info) == "table" and info.Kill == true
	local headshot = typeof(info) == "table" and info.Headshot == true
	local color = if kill then C.Bad elseif headshot then C.Gold else Color3.new(1, 1, 1)
	for _, piece in hitMarker:GetChildren() do
		if piece:IsA("Frame") then
			piece.BackgroundColor3 = color
			piece.BackgroundTransparency = 0
		end
	end
	hitMarker.Size = UDim2.fromOffset(if kill then 40 else 30, if kill then 40 else 30)
	hitMarker.Visible = true
	local token = {}
	hitToken = token
	task.delay(if kill then 0.3 else 0.15, function()
		if hitToken == token then
			hitMarker.Visible = false
		end
	end)
end

local function showResults(data: any)
	if resultsFrame then
		resultsFrame:Destroy()
	end
	local accent = if data.Victory then C.Good else C.Bad
	local frame = UIKit.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 380),
		ZIndex = 20,
	}, accent)
	resultsFrame = frame
	UIKit.padding(frame, 18)
	UIKit.list(frame, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)
	UIKit.label(frame, if data.Victory then "EXTRACTED" else "BASE LOST", {
		Size = UDim2.new(1, 0, 0, 44),
		TextSize = 34,
		Font = UIKit.Fonts.Title,
		TextColor3 = accent,
		ZIndex = 21,
		LayoutOrder = 1,
	})
	UIKit.label(frame, tostring(data.Reason or ""), { Size = UDim2.new(1, 0, 0, 22), TextColor3 = C.Muted, ZIndex = 21, LayoutOrder = 2 })
	UIKit.label(frame, string.format("REACHED WAVE %d", data.Wave or 0), { Size = UDim2.new(1, 0, 0, 22), Font = UIKit.Fonts.Title, TextSize = 14, ZIndex = 21, LayoutOrder = 3 })
	for index, stat in data.Stats or {} do
		if index > 6 then
			break
		end
		UIKit.label(frame, string.format("%s — %d kills · %d damage", stat.Name, stat.Kills, stat.Damage), {
			Size = UDim2.new(1, 0, 0, 22),
			TextSize = 15,
			Font = UIKit.Fonts.Light,
			ZIndex = 21,
			LayoutOrder = 3 + index,
		})
	end
	UIKit.label(frame, "Returning to the lobby shortly…", { Size = UDim2.new(1, 0, 0, 20), TextSize = 13, TextColor3 = C.Muted, ZIndex = 21, LayoutOrder = 20 })
end

---------------------------------------------------------------------------------------------------
-- Updating

local function phaseText(phase: string?, wave: number, total: number, remaining: number): (string, string)
	local endsAt = GameState:GetAttribute("PhaseEndsAt") or 0
	local timer = if endsAt > 0 then Util.formatTime(endsAt - ClientState.serverNow()) else ""
	local boss = GameState:GetAttribute("BossWave") == true
	if phase == "Loading" then
		return "BOOTING DEFENCES", "Building the battlefield…"
	elseif phase == "Waiting" then
		local bots = if GameState:GetAttribute("FillBots") then "bots fill empty slots" else "no bots"
		local difficulty = GameState:GetAttribute("Difficulty")
		if typeof(difficulty) == "string" then
			bots ..= " · " .. difficulty
		end
		local stage = GameState:GetAttribute("Stage")
		if typeof(stage) == "string" then
			bots = stage .. " · " .. bots
		end
		if GameState:GetAttribute("Standalone") then
			return "STANDBY", "Pick a hero · the host starts the mission · " .. bots
		end
		return "SQUAD INBOUND " .. timer, "Pick a hero · " .. bots
	elseif phase == "Prep" then
		local title = if boss then string.format("BOSS WAVE %d IN %s", wave, timer) else string.format("WAVE %d IN %s", wave, timer)
		local difficulty = GameState:GetAttribute("Difficulty")
		local sub = if LocalPlayer:GetAttribute("CardPending") then "Pick an upgrade card" else "Fortify: hire defenders on the glowing pads (G) · Ready to skip"
		if typeof(difficulty) == "string" then
			sub = string.upper(difficulty) .. " · " .. sub
		end
		local stage = GameState:GetAttribute("Stage")
		if typeof(stage) == "string" then
			sub = string.upper(stage) .. " · " .. sub
		end
		return title, sub
	elseif phase == "Wave" then
		if boss then
			return string.format("BOSS WAVE %d / %d: BEHEMOTH INBOUND", wave, total), string.format("%d hostiles remaining", remaining)
		end
		local modifier = GameState:GetAttribute("WaveModifier")
		local headline = if modifier == "Blackout" then "POWER FAILURE" elseif modifier == "Fog" then "FOG BANK" elseif modifier == "Swarm" then "RUNNER SWARM" else "HORDE INBOUND"
		return string.format("WAVE %d / %d: %s", wave, total, headline), string.format("%d hostiles remaining", remaining)
	elseif phase == "Extraction" then
		return "EXTRACTION " .. timer, "Reach the landing zone south of the base"
	elseif phase == "Victory" then
		return "MISSION COMPLETE", ""
	elseif phase == "Defeat" then
		return "MISSION FAILED", ""
	end
	return "", ""
end

local function findBoss(): Humanoid?
	local zombies = workspace:FindFirstChild("Zombies")
	if not zombies then
		return nil
	end
	for _, model in zombies:GetChildren() do
		if model:GetAttribute("Boss") then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				return humanoid
			end
		end
	end
	return nil
end

type Member = { Name: string, HeroName: string?, Humanoid: Humanoid?, Shield: number?, MaxShield: number?, Downed: boolean, UserId: number, IsLocal: boolean }

local function squadMembers(): { Member }
	local members: { Member } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		table.insert(members, {
			Name = player.DisplayName,
			HeroName = player:GetAttribute("Hero"),
			Humanoid = character and character:FindFirstChildOfClass("Humanoid"),
			Shield = player:GetAttribute("Shield"),
			MaxShield = player:GetAttribute("MaxShield"),
			Downed = player:GetAttribute("Downed") == true,
			UserId = player.UserId,
			IsLocal = player == LocalPlayer,
		})
	end
	table.sort(members, function(a, b)
		if a.IsLocal ~= b.IsLocal then
			return a.IsLocal
		end
		return a.Name < b.Name
	end)
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		for _, model in bots:GetChildren() do
			if model:IsA("Model") then
				table.insert(members, {
					Name = model.Name,
					HeroName = model:GetAttribute("Hero"),
					Humanoid = model:FindFirstChildOfClass("Humanoid"),
					Shield = model:GetAttribute("Shield"),
					MaxShield = model:GetAttribute("MaxShield"),
					Downed = model:GetAttribute("Downed") == true,
					UserId = 0,
					IsLocal = false,
				})
			end
		end
	end
	return members
end

local function setPortrait(image: ImageLabel, badge: TextLabel, userId: number, heroName: string?)
	local hero = heroOf(heroName)
	local content = if userId > 0 then Images.headshot(userId) else nil
	content = content or (if hero then Images.get("Portrait_" .. (heroName :: string)) else nil)
	local color = if hero then hero.Color else C.Accent
	if content then
		image.Image = content
		image.Visible = true
		badge.Visible = false
	else
		image.Visible = false
		badge.Visible = true
		badge.Text = if hero then string.sub(hero.DisplayName, 1, 1) else "?"
		badge.TextColor3 = color
		badge.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.6)
	end
	local stroke = image:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color
	end
end

local function updateSquad()
	local members = squadMembers()
	squadList.Visible = #members > 1
	for index, row in squadRows do
		local member = members[index]
		row.Frame.Visible = member ~= nil
		if member then
			local hero = heroOf(member.HeroName)
			row.Name.Text = string.upper(member.Name) .. (if hero then "  ·  " .. string.upper(hero.DisplayName) else "")
			row.Name.TextColor3 = if member.IsLocal then C.Accent else C.Text
			local humanoid = member.Humanoid
			local fraction = if humanoid and humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0
			row.Health.set(fraction)
			row.Health.Fill.BackgroundColor3 = if member.Downed then C.Bad elseif fraction < 0.3 then C.Orange else C.Good
			local maxShield = member.MaxShield
			row.Shield.Frame.Visible = typeof(maxShield) == "number" and maxShield > 0
			if typeof(maxShield) == "number" and maxShield > 0 then
				row.Shield.set((member.Shield or 0) / maxShield)
			end
			row.Down.Visible = member.Downed
			setPortrait(row.Portrait, row.Badge, member.UserId, member.HeroName)
		end
	end
end

local function updateSlots(hero: any, now: number)
	abilityRow.Visible = hero ~= nil
	if not hero then
		return
	end
	local heroName = LocalPlayer:GetAttribute("Hero") :: string
	local cooldownScale = LocalPlayer:GetAttribute("Stat_Cooldown") or 1
	for _, key in SLOT_KEYS do
		local slot = slots[key]
		slot.Name.Text = string.upper(slotName(hero, key))
		local image = Images.get(iconName(heroName, key))
		slot.Icon.Image = image or ""
		slot.Icon.Visible = image ~= nil
		slot.Glyph.Visible = image == nil
		slot.Glyph.Text = if key == "Primary" then "◆" elseif key == "Heavy" then (if hero.Primary.Type == "Gun" then "⊕" else "▲") else key
		local active = key == "Heavy" and ClientState.ADS
		if key == "Q" or key == "E" or key == "F" then
			local ability = hero.Abilities[key]
			local left = (LocalPlayer:GetAttribute("CD_" .. key) or 0) - now
			if left > 0 then
				slot.Shade.Size = UDim2.fromScale(1, math.clamp(left / (ability.Cooldown * cooldownScale), 0, 1))
				slot.Time.Text = string.format("%d", math.ceil(left))
			else
				slot.Shade.Size = UDim2.fromScale(1, 0)
				slot.Time.Text = ""
			end
			active = active or (key == "F" and (LocalPlayer:GetAttribute("OverdriveUntil") or 0) > now)
		else
			slot.Shade.Size = UDim2.fromScale(1, 0)
			slot.Time.Text = ""
		end
		slot.Stroke.Color = if active then C.Orange else C.Accent
		slot.Stroke.Transparency = if active then 0 else 0.6
	end
end

local function updateAmmo(now: number)
	local maxAmmo = LocalPlayer:GetAttribute("MaxAmmo")
	ammoPanel.Visible = typeof(maxAmmo) == "number"
	if typeof(maxAmmo) ~= "number" then
		return
	end
	local reserve = LocalPlayer:GetAttribute("ReserveAmmo")
	local heroName = LocalPlayer:GetAttribute("Hero")
	local hero = if typeof(heroName) == "string" then Heroes[heroName] else nil
	local fireMode = LocalPlayer:GetAttribute("FireMode")
	if hero and hero.Primary.Semi then
		fireMode = "Semi"
	elseif hero and hero.Primary.SpinUp then
		fireMode = if ClientState.Spinning then "Spinning" else "Spin up"
	end
	fireModeLabel.Text = if typeof(fireMode) == "string" then string.upper(fireMode) else ""
	if (LocalPlayer:GetAttribute("OverdriveUntil") or 0) > now then
		ammoLabel.Text = "∞"
		ammoLabel.TextColor3 = C.Gold
		reserveLabel.Text = if hero and hero.Abilities.F.Name then string.upper(hero.Abilities.F.Name) else "OVERDRIVE"
	elseif LocalPlayer:GetAttribute("Reloading") then
		ammoLabel.Text = "--"
		ammoLabel.TextColor3 = C.Muted
		reserveLabel.Text = "RELOADING"
	else
		local ammo = LocalPlayer:GetAttribute("Ammo") or 0
		ammoLabel.Text = tostring(ammo)
		ammoLabel.TextColor3 = if ammo <= math.max(3, maxAmmo * 0.2) then C.Bad else C.Text
		reserveLabel.Text = if typeof(reserve) == "number" then "/ " .. tostring(reserve) else "/ " .. tostring(maxAmmo)
	end
end

local function update()
	local now = ClientState.serverNow()
	local phase = GameState:GetAttribute("Phase")
	local wave = GameState:GetAttribute("Wave") or 0
	local total = GameState:GetAttribute("TotalWaves") or 10
	local remaining = GameState:GetAttribute("ZombiesRemaining") or 0
	local title, sub = phaseText(phase, wave, total, remaining)
	waveLabel.Text = title
	waveLabel.TextColor3 = if GameState:GetAttribute("BossWave") and phase == "Wave" then C.Bad else C.Text
	local coreHealth = GameState:GetAttribute("CoreHealth") or 0
	local coreMax = math.max(1, GameState:GetAttribute("CoreMaxHealth") or 1)
	local coreFraction = coreHealth / coreMax
	coreBar.set(coreFraction)
	coreBar.Fill.BackgroundColor3 = if coreFraction < 0.3 then C.Bad elseif coreFraction < 0.6 then C.Orange else C.Good
	subLabel.Text = string.format("CORE HEALTH: %d%%", math.ceil(coreFraction * 100)) .. (if sub ~= "" then "   ·   " .. sub else "")

	local boss = findBoss()
	bossFrame.Visible = boss ~= nil
	if boss then
		local model = boss.Parent :: Model
		bossName.Text = string.upper(tostring(model:GetAttribute("Boss")))
		bossBar.set(boss.Health / boss.MaxHealth, string.format("%d / %d", math.ceil(boss.Health), boss.MaxHealth))
	end

	updateSquad()

	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local heroName = LocalPlayer:GetAttribute("Hero")
	local hero = heroOf(heroName)
	heroLabel.Text = if hero then string.upper(hero.DisplayName .. " · " .. hero.Role) else "NO HERO PICKED"
	heroLabel.TextColor3 = if hero then hero.Color else C.Muted
	setPortrait(selfPortrait, selfBadge, LocalPlayer.UserId, heroName)
	if humanoid then
		local fraction = humanoid.Health / math.max(1, humanoid.MaxHealth)
		healthBar.set(fraction)
		healthBar.Fill.BackgroundColor3 = if fraction < 0.3 then C.Bad elseif fraction < 0.6 then C.Orange else C.Good
		hpLabel.Text = string.format('%d<font size="15" color="#8096a5"> / %d HP</font>', math.ceil(humanoid.Health), humanoid.MaxHealth)
	end
	local shield, maxShield = LocalPlayer:GetAttribute("Shield"), LocalPlayer:GetAttribute("MaxShield")
	local hasShield = typeof(maxShield) == "number" and maxShield > 0
	shieldBar.Frame.Visible = hasShield
	shieldLabel.Visible = hasShield
	if hasShield then
		local fraction = (shield or 0) / maxShield
		shieldBar.set(fraction)
		shieldLabel.Text = string.format("SHIELD: %d%%", math.floor(fraction * 100 + 0.5))
	end
	local stamina, maxStamina = LocalPlayer:GetAttribute("Stamina"), LocalPlayer:GetAttribute("MaxStamina")
	local hasStamina = typeof(maxStamina) == "number" and maxStamina > 0
	staminaBar.Frame.Visible = hasStamina
	staminaLabel.Visible = hasStamina
	if hasStamina then
		local fraction = (stamina or 0) / maxStamina
		staminaBar.set(fraction)
		local low = fraction < 0.25
		staminaBar.Fill.BackgroundColor3 = if low then C.Bad else C.Stamina
		staminaLabel.Text = if ClientState.Sprinting then "STAMINA · SPRINTING" elseif low then "STAMINA · EXHAUSTED" else "STAMINA"
	end
	coinsLabel.Text = string.format("● %d", LocalPlayer:GetAttribute("Coins") or 0)
	local owned = LocalPlayer:GetAttribute("Cards")
	if typeof(owned) == "string" and owned ~= "" then
		local names = {}
		for _, cardId in string.split(owned, ",") do
			local card = Cards.ById[cardId]
			if card then
				table.insert(names, card.Name)
			end
		end
		cardsLabel.Text = "CARDS: " .. table.concat(names, " · ")
		cardsLabel.Visible = true
	else
		cardsLabel.Visible = false
	end

	updateSlots(hero, now)
	updateAmmo(now)

	local downed = LocalPlayer:GetAttribute("Downed") == true
	downedLabel.Visible = downed
	if downed then
		local left = (LocalPlayer:GetAttribute("DownedUntil") or now) - now
		downedLabel.Text = string.format("YOU ARE DOWN — A TEAMMATE CAN REVIVE YOU (%ds)", math.max(0, math.ceil(left)))
	end
	local aiming = hero ~= nil and not ClientState.MenuOpen and not ClientState.FreeMouse and not downed
	crosshair.Visible = aiming and not ClientState.ADS
	local scoped = hero ~= nil and hero.Primary.Scope == true and ClientState.ADS and not ClientState.MenuOpen and not downed
	scope.Visible = scoped
	redDot.Visible = hero ~= nil and ClientState.ADS and not ClientState.MenuOpen and not downed and not scoped
	if resultsFrame and phase ~= "Victory" and phase ~= "Defeat" then
		resultsFrame:Destroy()
		resultsFrame = nil
	end
end

function HUD.init()
	gui = UIKit.screen("HUD", 1)
	buildTop()
	buildSquadList()
	buildPlayerPanel()
	buildAbilities()
	buildCenter()
	local lastFree = ClientState.FreeMouse
	ClientState.Changed.Event:Connect(function()
		if ClientState.FreeMouse ~= lastFree then
			lastFree = ClientState.FreeMouse
			HUD.showBanner(if lastFree then "Shift lock off" else "Shift lock on", C.Muted, 1.2)
		end
	end)
	ClientState.HitMarker.Event:Connect(showHitMarker)

	-- Touch screens: the thumbstick sits bottom-left and the action buttons bottom-right, so the player
	-- panel moves to the top right and the abilities to the bottom centre.
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		playerPanel.AnchorPoint = Vector2.new(1, 0)
		playerPanel.Position = UDim2.new(1, -14, 0, 14)
		abilityRow.AnchorPoint = Vector2.new(0.5, 1)
		abilityRow.Position = UDim2.new(0.5, 0, 1, -10)
		ammoPanel.AnchorPoint = Vector2.new(0.5, 1)
		ammoPanel.Position = UDim2.new(0.5, 0, 1, -120)
		cardsLabel.Visible = false
	end
	-- Shrink the HUD on small screens.
	local scaled: { GuiObject } = { squadList, playerPanel, abilityRow, ammoPanel, bossFrame }
	local scales: { UIScale } = {}
	for _, object in scaled do
		local scale = Instance.new("UIScale")
		scale.Parent = object
		table.insert(scales, scale)
	end
	local top = waveLabel.Parent :: GuiObject
	local topScale = Instance.new("UIScale")
	topScale.Parent = top
	table.insert(scales, topScale)
	local camera = workspace.CurrentCamera
	local function fit()
		local viewport = camera.ViewportSize
		local factor = math.clamp(math.min(viewport.Y / 820, viewport.X / 1280), 0.55, 1)
		for _, scale in scales do
			scale.Scale = factor
		end
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	Remotes.get("Notify").OnClientEvent:Connect(function(text, color, duration)
		if typeof(text) == "string" then
			HUD.showBanner(text, if typeof(color) == "Color3" then color else nil, if typeof(duration) == "number" then duration else nil)
		end
	end)
	Remotes.get("MatchResult").OnClientEvent:Connect(function(data)
		if typeof(data) == "table" then
			showResults(data)
		end
	end)
	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock >= 0.05 then
			clock = 0
			update()
		end
	end)
	-- Swap crosshair and red dot the moment aiming starts, not on the next HUD tick.
	local lastADS = ClientState.ADS
	RunService.RenderStepped:Connect(function()
		if ClientState.ADS ~= lastADS then
			lastADS = ClientState.ADS
			update()
		end
	end)
end

return HUD
