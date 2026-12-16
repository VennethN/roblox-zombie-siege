-- In-match HUD: wave and timer, core health, boss health, your health and coins, ability cooldowns,
-- ammo, crosshair, banners, the downed overlay and the end-of-match results.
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
local UIKit = require(Shared.UI.UIKit)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")

local HUD = {}

local gui: ScreenGui
local phaseLabel: TextLabel
local subLabel: TextLabel
local coreBar: UIKit.Bar
local bossFrame: Frame
local bossBar: UIKit.Bar
local healthBar: UIKit.Bar
local heroLabel: TextLabel
local coinsLabel: TextLabel
local cardsLabel: TextLabel
local ammoLabel: TextLabel
local slots: { [string]: { Frame: Frame, Shade: Frame, Time: TextLabel, Name: TextLabel } } = {}
local abilityBar: Frame
local crosshair: Frame
local banner: TextLabel
local downedLabel: TextLabel
local resultsFrame: Frame?
local helpLabel: TextLabel

local SLOT_KEYS = { "Primary", "Q", "E", "F" }
local bannerToken: {}? = nil

local function buildTop()
	local top = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(440, 86),
	})
	UIKit.corner(top, 10)
	UIKit.stroke(top)
	phaseLabel = UIKit.label(top, "", { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 6), TextSize = 24, Font = Enum.Font.GothamBlack })
	subLabel = UIKit.label(top, "", { Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 34), TextSize = 14, TextColor3 = UIKit.Colors.Muted, Font = Enum.Font.GothamMedium })
	coreBar = UIKit.bar(top, UDim2.new(1, -24, 0, 18), UIKit.Colors.Accent, { Position = UDim2.fromOffset(12, 58) })

	bossFrame = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.fromOffset(520, 34),
		BackgroundTransparency = 1,
		Visible = false,
	})
	bossBar = UIKit.bar(bossFrame, UDim2.fromScale(1, 1), UIKit.Colors.Bad)
	bossBar.Label.TextSize = 16
end

local function buildPlayerPanel()
	local panel = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(300, 86),
	})
	UIKit.corner(panel, 10)
	UIKit.stroke(panel)
	heroLabel = UIKit.label(panel, "", { Size = UDim2.new(1, -24, 0, 24), Position = UDim2.fromOffset(12, 8), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 20, Font = Enum.Font.GothamBlack })
	healthBar = UIKit.bar(panel, UDim2.new(1, -24, 0, 20), UIKit.Colors.Good, { Position = UDim2.fromOffset(12, 36) })
	coinsLabel = UIKit.label(panel, "", { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 60), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UIKit.Colors.Gold, TextSize = 16 })
	cardsLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -108),
		Size = UDim2.fromOffset(420, 40),
		TextSize = 13,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(215, 180, 255),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeTransparency = 0.5,
		Visible = false,
	})
end

local function buildAbilities()
	abilityBar = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(4 * 86 + 3 * 8, 104),
		BackgroundTransparency = 1,
	})
	UIKit.list(abilityBar, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for index, key in SLOT_KEYS do
		local slot = UIKit.frame(abilityBar, { Size = UDim2.fromOffset(86, 86), LayoutOrder = index })
		UIKit.corner(slot, 10)
		UIKit.stroke(slot, nil, 1.5, 0.6)
		local shade = UIKit.frame(slot, { Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, ZIndex = 2 })
		UIKit.corner(shade, 10)
		UIKit.label(slot, if key == "Primary" then "LMB" else key, {
			Size = UDim2.new(1, -8, 0, 18),
			Position = UDim2.fromOffset(6, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = UIKit.Colors.Accent,
			TextSize = 14,
			ZIndex = 3,
		})
		local name = UIKit.label(slot, "", { Size = UDim2.new(1, -8, 0, 40), Position = UDim2.fromOffset(4, 28), TextSize = 13, ZIndex = 3 })
		local time = UIKit.label(slot, "", { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -24), TextSize = 18, Font = Enum.Font.GothamBlack, ZIndex = 3 })
		slots[key] = { Frame = slot, Shade = shade, Time = time, Name = name }
	end
	ammoLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -129, 1, -110),
		Size = UDim2.fromOffset(120, 22),
		TextSize = 18,
		Font = Enum.Font.GothamBlack,
		TextStrokeTransparency = 0.5,
	})
end

local function buildCenter()
	crosshair = UIKit.frame(gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1 })
	for _, spec in { { 0, -7, 2, 6 }, { 0, 7, 2, 6 }, { -7, 0, 6, 2 }, { 7, 0, 6, 2 } } do
		local tick = UIKit.frame(crosshair, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, spec[1], 0.5, spec[2]),
			Size = UDim2.fromOffset(spec[3], spec[4]),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.1,
		})
		UIKit.stroke(tick, Color3.new(0, 0, 0), 1, 0.5)
	end
	banner = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.27),
		Size = UDim2.fromOffset(900, 60),
		TextSize = 34,
		Font = Enum.Font.GothamBlack,
		TextStrokeTransparency = 0.4,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.new(0, 0, 0),
	})
	downedLabel = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(700, 60),
		TextSize = 24,
		Font = Enum.Font.GothamBlack,
		TextColor3 = UIKit.Colors.Gold,
		TextStrokeTransparency = 0.4,
		Visible = false,
	})
	helpLabel = UIKit.label(gui, "LMB attack · Q E F abilities · R reload · G interact · H heroes · Shift shift lock", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -12),
		Size = UDim2.fromOffset(330, 40),
		TextSize = 12,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamMedium,
	})
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		helpLabel.Visible = false
	end
end

function HUD.showBanner(text: string, color: Color3?, duration: number?)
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

local function showResults(data: any)
	if resultsFrame then
		resultsFrame:Destroy()
	end
	local frame = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 360),
		ZIndex = 20,
	})
	resultsFrame = frame
	UIKit.corner(frame, 14)
	UIKit.stroke(frame, if data.Victory then UIKit.Colors.Good else UIKit.Colors.Bad, 2, 0.2)
	UIKit.padding(frame, 18)
	UIKit.list(frame, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)
	UIKit.label(frame, if data.Victory then "EXTRACTED!" else "BASE LOST", {
		Size = UDim2.new(1, 0, 0, 44),
		TextSize = 38,
		Font = Enum.Font.GothamBlack,
		TextColor3 = if data.Victory then UIKit.Colors.Good else UIKit.Colors.Bad,
		ZIndex = 21,
		LayoutOrder = 1,
	})
	UIKit.label(frame, tostring(data.Reason or ""), { Size = UDim2.new(1, 0, 0, 22), TextColor3 = UIKit.Colors.Muted, ZIndex = 21, LayoutOrder = 2 })
	UIKit.label(frame, string.format("Reached wave %d", data.Wave or 0), { Size = UDim2.new(1, 0, 0, 22), ZIndex = 21, LayoutOrder = 3 })
	for index, stat in data.Stats or {} do
		if index > 6 then
			break
		end
		UIKit.label(frame, string.format("%s — %d kills, %d damage", stat.Name, stat.Kills, stat.Damage), {
			Size = UDim2.new(1, 0, 0, 22),
			TextSize = 15,
			Font = Enum.Font.GothamMedium,
			ZIndex = 21,
			LayoutOrder = 3 + index,
		})
	end
	UIKit.label(frame, "Back to the lobby shortly…", { Size = UDim2.new(1, 0, 0, 20), TextSize = 13, TextColor3 = UIKit.Colors.Muted, ZIndex = 21, LayoutOrder = 20 })
end

local function phaseText(phase: string?, wave: number, total: number, remaining: number): (string, string)
	local endsAt = GameState:GetAttribute("PhaseEndsAt") or 0
	local timeLeft = endsAt - ClientState.serverNow()
	local timer = if endsAt > 0 then Util.formatTime(timeLeft) else ""
	if phase == "Loading" then
		return "LOADING", "Building the base…"
	elseif phase == "Waiting" then
		local bots = if GameState:GetAttribute("FillBots") then "bots fill empty slots" else "no bots"
		if GameState:GetAttribute("Standalone") then
			return "WAITING FOR THE HOST", "Pick a hero · " .. bots
		end
		return "SQUAD ARRIVING " .. timer, "Pick a hero · " .. bots
	elseif phase == "Prep" then
		local boss = if GameState:GetAttribute("BossWave") then "BOSS " else ""
		return string.format("%sWAVE %d IN %s", boss, wave, timer), "Hire defenders on the glowing pads (G) · Ready to skip"
	elseif phase == "Wave" then
		local boss = if GameState:GetAttribute("BossWave") then "BOSS " else ""
		return string.format("%sWAVE %d / %d", boss, wave, total), string.format("%d zombies left", remaining)
	elseif phase == "Extraction" then
		return "EXTRACTION " .. timer, "Get to the landing zone south of the base!"
	elseif phase == "Victory" then
		return "VICTORY", ""
	elseif phase == "Defeat" then
		return "DEFEAT", ""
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

local function update()
	local phase = GameState:GetAttribute("Phase")
	local wave = GameState:GetAttribute("Wave") or 0
	local total = GameState:GetAttribute("TotalWaves") or 10
	local remaining = GameState:GetAttribute("ZombiesRemaining") or 0
	local title, sub = phaseText(phase, wave, total, remaining)
	phaseLabel.Text = title
	subLabel.Text = sub
	local coreHealth = GameState:GetAttribute("CoreHealth") or 0
	local coreMax = GameState:GetAttribute("CoreMaxHealth") or 1
	coreBar.set(coreHealth / coreMax, string.format("CORE %d / %d", math.ceil(coreHealth), coreMax))
	coreBar.Fill.BackgroundColor3 = if coreHealth / coreMax < 0.3 then UIKit.Colors.Bad else UIKit.Colors.Accent

	local boss = findBoss()
	bossFrame.Visible = boss ~= nil
	if boss then
		local model = boss.Parent :: Model
		bossBar.set(boss.Health / boss.MaxHealth, string.format("%s  %d / %d", tostring(model:GetAttribute("Boss")), math.ceil(boss.Health), boss.MaxHealth))
	end

	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local heroName = LocalPlayer:GetAttribute("Hero")
	local hero = if heroName and heroName ~= "" then Heroes[heroName] else nil
	heroLabel.Text = if hero then hero.DisplayName .. "  ·  " .. hero.Role else "No hero picked"
	heroLabel.TextColor3 = if hero then hero.Color else UIKit.Colors.Muted
	if humanoid then
		healthBar.set(humanoid.Health / math.max(1, humanoid.MaxHealth), string.format("%d / %d", math.ceil(humanoid.Health), humanoid.MaxHealth))
	end
	coinsLabel.Text = string.format("● %d coins", LocalPlayer:GetAttribute("Coins") or 0)
	local owned = LocalPlayer:GetAttribute("Cards")
	if typeof(owned) == "string" and owned ~= "" then
		local names = {}
		for _, cardId in string.split(owned, ",") do
			local card = Cards.ById[cardId]
			if card then
				table.insert(names, card.Name)
			end
		end
		cardsLabel.Text = "Cards: " .. table.concat(names, " · ")
		cardsLabel.Visible = true
	else
		cardsLabel.Visible = false
	end

	local now = ClientState.serverNow()
	abilityBar.Visible = hero ~= nil
	if hero then
		slots.Primary.Name.Text = hero.Primary.Label
		slots.Primary.Shade.Size = UDim2.fromScale(1, 0)
		slots.Primary.Time.Text = ""
		for _, key in { "Q", "E", "F" } do
			local ability = hero.Abilities[key]
			local slot = slots[key]
			slot.Name.Text = ability.Name
			local readyAt = LocalPlayer:GetAttribute("CD_" .. key) or 0
			local left = readyAt - now
			if left > 0 then
				local cooldown = ability.Cooldown * (LocalPlayer:GetAttribute("Stat_Cooldown") or 1)
				slot.Shade.Size = UDim2.fromScale(1, math.clamp(left / cooldown, 0, 1))
				slot.Time.Text = string.format("%d", math.ceil(left))
			else
				slot.Shade.Size = UDim2.fromScale(1, 0)
				slot.Time.Text = ""
			end
		end
	end
	local maxAmmo = LocalPlayer:GetAttribute("MaxAmmo")
	if maxAmmo then
		ammoLabel.Visible = true
		if (LocalPlayer:GetAttribute("OverdriveUntil") or 0) > now then
			ammoLabel.Text = "DEAD EYE ∞"
			ammoLabel.TextColor3 = UIKit.Colors.Gold
		elseif LocalPlayer:GetAttribute("Reloading") then
			ammoLabel.Text = "RELOADING"
			ammoLabel.TextColor3 = UIKit.Colors.Muted
		else
			local ammo = LocalPlayer:GetAttribute("Ammo") or 0
			ammoLabel.Text = string.format("%d / %d", ammo, maxAmmo)
			ammoLabel.TextColor3 = if ammo <= 5 then UIKit.Colors.Bad else UIKit.Colors.Text
		end
	else
		ammoLabel.Visible = false
	end

	local downed = LocalPlayer:GetAttribute("Downed") == true
	downedLabel.Visible = downed
	if downed then
		local left = (LocalPlayer:GetAttribute("DownedUntil") or now) - now
		downedLabel.Text = string.format("YOU ARE DOWN — a teammate can revive you (%ds)", math.max(0, math.ceil(left)))
	end
	crosshair.Visible = hero ~= nil and not ClientState.MenuOpen and not ClientState.FreeMouse and not downed
	if resultsFrame and phase ~= "Victory" and phase ~= "Defeat" then
		resultsFrame:Destroy()
		resultsFrame = nil
	end
end

function HUD.init()
	gui = UIKit.screen("HUD", 1)
	buildTop()
	buildPlayerPanel()
	buildAbilities()
	buildCenter()
	local lastFree = ClientState.FreeMouse
	ClientState.Changed.Event:Connect(function()
		if ClientState.FreeMouse ~= lastFree then
			lastFree = ClientState.FreeMouse
			HUD.showBanner(if lastFree then "Shift lock off" else "Shift lock on", UIKit.Colors.Muted, 1.2)
		end
	end)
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
end

return HUD
