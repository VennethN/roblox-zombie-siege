-- Menus that free the mouse: the field-upgrade draft (T, opens by itself between waves), the supply
-- cache shop (E at the cache), the run status (hold Tab: your upgrades and the squad) and settings (P).
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Perks = require(Shared.Config.Perks)
local Items = require(Shared.Config.Items)
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local UIKit = require(Shared.UI.UIKit)
local Images = require(Shared.UI.Images)
local ClientState = require(Shared.UI.ClientState)
local EffectsController = require(script.Parent.EffectsController)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local C = UIKit.Colors
local F = UIKit.Fonts

local Menus = {}

local gui: ScreenGui
local draftFrame: Frame
local draftCards: Frame
local draftInfo: TextLabel
local draftReroll: TextButton
local draftOffer: any = nil
local supplyFrame: Frame
local supplyList: ScrollingFrame
local supplyScrip: TextLabel
local supplySkip: TextButton
local statusFrame: Frame
local statusText: TextLabel
local settingsFrame: Frame

local function itemPrice(base: number): number
	return Items.price(base, GameState:GetAttribute("Act") or 1)
end

---------------------------------------------------------------------------------------------------
-- Draft

local function closeDraft()
	draftFrame.Visible = false
	UIKit.releaseFocus(draftFrame)
	ClientState.setMenu("Draft", false)
end

local function openDraft()
	if not draftOffer then
		return
	end
	draftFrame.Visible = true
	ClientState.setMenu("Draft", true)
	task.defer(UIKit.focusFirst, draftFrame)
end

local function renderDraft()
	for _, child in draftCards:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local offer = draftOffer
	LocalPlayer:SetAttribute("DraftPending", offer ~= nil)
	if not offer then
		closeDraft()
		return
	end
	draftInfo.Text = string.format("Pick a power card  ·  capacity %d / %d stars  ·  %s", offer.Used or 0, offer.Capacity or 0, if (offer.Draws or 1) > 1 then string.format("%d picks left", offer.Draws) else "1 pick")
	draftReroll.Text = if (offer.RerollCost or 0) <= 0 then "REROLL (FREE)" else string.format("REROLL (%d)", offer.RerollCost or 0)
	for i, id in offer.Options or {} do
		local perk = Perks.get(id)
		if not perk then
			continue
		end
		local rarity = Perks.Rarity[perk.Stars] or Perks.Rarity[1]
		local card = UIKit.panel(draftCards, { Size = UDim2.fromOffset(200, 250), BackgroundTransparency = 0.1, LayoutOrder = i }, rarity.Color)
		UIKit.label(card, string.rep("★", perk.Stars), { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 22), TextColor3 = rarity.Color, Font = F.Heading, TextSize = 20 })
		UIKit.label(card, perk.Name, { Position = UDim2.fromOffset(8, 36), Size = UDim2.new(1, -16, 0, 50), Font = F.Heading, TextSize = 22, TextColor3 = C.Text })
		UIKit.label(card, rarity.Name .. (if perk.Class then " · " .. perk.Class else ""), { Position = UDim2.fromOffset(8, 86), Size = UDim2.new(1, -16, 0, 16), Font = F.Body, TextSize = 12, TextColor3 = rarity.Color })
		UIKit.label(card, perk.Description, { Position = UDim2.fromOffset(12, 110), Size = UDim2.new(1, -24, 0, 90), Font = F.Body, TextSize = 15, TextColor3 = C.Bone, TextYAlignment = Enum.TextYAlignment.Top })
		UIKit.button(card, string.format("TAKE  [%d]", i), { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 34), BackgroundColor3 = rarity.Color }, function()
			Remotes.get("Draft"):FireServer(i)
			EffectsController.playSound("UI_Click", nil, 1)
		end)
	end
end

local function buildDraft()
	draftFrame = UIKit.frame(gui, { Name = "Draft", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Visible = false })
	UIKit.label(draftFrame, "POWER CARD", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 0), Size = UDim2.fromOffset(600, 40), Font = F.Title, TextSize = 38, TextColor3 = C.Accent })
	draftInfo = UIKit.label(draftFrame, "", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 42), Size = UDim2.fromOffset(800, 22), Font = F.Body, TextSize = 16, TextColor3 = C.Bone })
	-- Room for five cards (the hero tree's Fortune's Favour adds one).
	draftCards = UIKit.frame(draftFrame, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(1080, 250), BackgroundTransparency = 1 })
	UIKit.list(draftCards, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	-- Narrow screens shrink the row rather than cut cards off.
	local cardScale = Instance.new("UIScale")
	cardScale.Parent = draftCards
	local function fitCards()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		cardScale.Scale = math.clamp((viewport.X - 40) / 1080, 0.5, 1)
	end
	fitCards()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitCards)
	end
	local row = UIKit.frame(draftFrame, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.52, 145), Size = UDim2.fromOffset(560, 40), BackgroundTransparency = 1 })
	UIKit.list(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	draftReroll = UIKit.button(row, "REROLL", { Size = UDim2.fromOffset(170, 36), BackgroundColor3 = C.PanelLight, TextColor3 = C.Text }, function()
		Remotes.get("Draft"):FireServer("Reroll")
	end)
	UIKit.button(row, string.format("BURN (+%d EMBERS)", 40), { Size = UDim2.fromOffset(190, 36), BackgroundColor3 = C.PanelLight, TextColor3 = C.Text }, function()
		Remotes.get("Draft"):FireServer("Burn")
	end)
	UIKit.button(row, "LATER  [T]", { Size = UDim2.fromOffset(150, 36), BackgroundColor3 = C.PanelLight, TextColor3 = C.Muted }, closeDraft)
end

---------------------------------------------------------------------------------------------------
-- Supply shop

local function closeSupply()
	supplyFrame.Visible = false
	UIKit.releaseFocus(supplyFrame)
	ClientState.setMenu("Supply", false)
end

local function renderSupply()
	for _, child in supplyList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local entries: { { Id: string, Name: string, Desc: string, Price: number, Icon: string } } = {}
	for _, id in Items.ShopOrder do
		local item = Items.get(id)
		if item and item.Price then
			table.insert(entries, { Id = id, Name = item.Name, Desc = item.Description, Price = itemPrice(item.Price), Icon = item.Icon })
		end
	end
	for _, weaponId in Weapons.ShopPrimaries do
		local weapon = Weapons.get(weaponId)
		local base = Items.WeaponPrices[weaponId]
		if weapon and base then
			table.insert(entries, { Id = "Weapon_" .. weaponId, Name = weapon.Name, Desc = "Replace your main weapon, fully stocked.", Price = itemPrice(base), Icon = "Item_" .. weapon.Model })
		end
	end
	for i, entry in entries do
		local row = UIKit.frame(supplyList, { Size = UDim2.new(1, -12, 0, 56), BackgroundColor3 = C.PanelLight, BackgroundTransparency = 0.3, LayoutOrder = i })
		UIKit.corner(row, 3)
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Position = UDim2.fromOffset(6, 6)
		icon.Size = UDim2.fromOffset(44, 44)
		icon.Image = Images.get(entry.Icon) or ""
		icon.Parent = row
		UIKit.label(row, entry.Name, { Position = UDim2.fromOffset(58, 4), Size = UDim2.new(1, -200, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, Font = F.Heading, TextSize = 17 })
		UIKit.label(row, entry.Desc, { Position = UDim2.fromOffset(58, 24), Size = UDim2.new(1, -200, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Font = F.Body, TextSize = 12, TextColor3 = C.Muted })
		UIKit.button(row, string.format("%d", entry.Price), { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(120, 36), BackgroundColor3 = C.Gold }, function()
			Remotes.get("Buy"):FireServer(entry.Id)
		end)
	end
	supplyList.CanvasSize = UDim2.fromOffset(0, #entries * 62)
end

local function openSupply()
	renderSupply()
	supplyFrame.Visible = true
	ClientState.setMenu("Supply", true)
	task.defer(UIKit.focusFirst, supplyFrame)
end

local function buildSupply()
	supplyFrame = UIKit.panel(gui, {
		Name = "Supply",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(620, 560),
		BackgroundTransparency = 0.08,
		Visible = false,
	})
	UIKit.label(supplyFrame, "WAYFARER'S CACHE", { Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(300, 34), Font = F.Title, TextSize = 30, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Left })
	supplyScrip = UIKit.label(supplyFrame, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 14), Size = UDim2.fromOffset(240, 26), Font = F.Mono, TextSize = 20, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Right })
	supplyList = Instance.new("ScrollingFrame")
	supplyList.Position = UDim2.fromOffset(12, 52)
	supplyList.Size = UDim2.new(1, -24, 1, -110)
	supplyList.BackgroundTransparency = 1
	supplyList.BorderSizePixel = 0
	supplyList.ScrollBarThickness = 6
	supplyList.Parent = supplyFrame
	UIKit.list(supplyList, Enum.FillDirection.Vertical, 6)
	local row = UIKit.frame(supplyFrame, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -24, 0, 40), BackgroundTransparency = 1 })
	UIKit.list(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	supplySkip = UIKit.button(row, "VOTE TO SKIP", { Size = UDim2.fromOffset(200, 38), BackgroundColor3 = C.PanelLight, TextColor3 = C.Text }, function()
		Remotes.get("SkipSupply"):FireServer()
	end)
	UIKit.button(row, "CLOSE", { Size = UDim2.fromOffset(140, 38), BackgroundColor3 = C.PanelLight, TextColor3 = C.Muted }, closeSupply)
end

---------------------------------------------------------------------------------------------------
-- Run status (Tab) and settings (P)

-- The campaign's goal (from its story data) and the route of beacons: lit ones ticked, the one being
-- held or walked to highlighted.
local function planLines(lines: { string })
	local campaignId = GameState:GetAttribute("Campaign")
	local storyFolder = Shared:FindFirstChild("Story")
	local module = if typeof(campaignId) == "string" and storyFolder then storyFolder:FindFirstChild(campaignId) else nil
	local goal: string? = nil
	if module and module:IsA("ModuleScript") then
		local ok, story = pcall(require, module)
		if ok and typeof(story) == "table" and typeof(story.Goal) == "string" then
			goal = story.Goal
		end
	end
	table.insert(lines, '<font color="#e8b252">THE PLAN</font>')
	if goal then
		table.insert(lines, goal)
	end
	local route = GameState:GetAttribute("Route")
	if typeof(route) == "string" and route ~= "" then
		local act = GameState:GetAttribute("Act") or 0
		local travelling = GameState:GetAttribute("Phase") == "Travel"
		local current = if travelling then act + 1 else act
		local parts = {}
		for i, name in string.split(route, "|") do
			if i < current then
				table.insert(parts, '<font color="#84c478">✓ ' .. name .. "</font>")
			elseif i == current then
				table.insert(parts, '<font color="#e8b252">▶ ' .. name .. "</font>")
			else
				table.insert(parts, '<font color="#968e84">' .. name .. "</font>")
			end
		end
		table.insert(lines, table.concat(parts, "  ›  "))
	end
	table.insert(lines, "")
end

local function renderStatus()
	local lines = {}
	planLines(lines)
	local perks = string.split(LocalPlayer:GetAttribute("Perks") or "", ",")
	table.insert(lines, string.format('<font color="#e8b252">POWER CARDS</font>  %d / %d stars', LocalPlayer:GetAttribute("StarsUsed") or 0, LocalPlayer:GetAttribute("Capacity") or 0))
	for _, id in perks do
		local perk = Perks.get(id)
		if perk then
			table.insert(lines, string.format("%s %s  <font color=\"#968e84\">%s</font>", string.rep("★", math.max(1, perk.Stars)), perk.Name, perk.Description))
		end
	end
	table.insert(lines, "")
	table.insert(lines, '<font color="#e8b252">SQUAD</font>')
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InRun") then
			table.insert(lines, string.format("%s · %s · %d kills · %d embers", player.DisplayName, tostring(player:GetAttribute("Class") or "?"), player:GetAttribute("Kills") or 0, player:GetAttribute("Scrip") or 0))
		end
	end
	table.insert(lines, "")
	table.insert(lines, string.format('<font color="#968e84">%s · %s · modifiers: %s</font>', tostring(GameState:GetAttribute("CampaignName") or ""), tostring(GameState:GetAttribute("Difficulty") or ""), (GameState:GetAttribute("Modifiers") or "") ~= "" and GameState:GetAttribute("Modifiers") or "none"))
	statusText.Text = table.concat(lines, "\n")
end

local function buildStatus()
	statusFrame = UIKit.panel(gui, {
		Name = "Status",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 520),
		BackgroundTransparency = 0.1,
		Visible = false,
	})
	statusText = UIKit.label(statusFrame, "", {
		Position = UDim2.fromOffset(18, 14),
		Size = UDim2.new(1, -36, 1, -28),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = F.Body,
		TextSize = 15,
		RichText = true,
	})
end

local function slider(parent: Instance, y: number, title: string, key: string, min: number, max: number, default: number, fmt: string)
	UIKit.label(parent, title, { Position = UDim2.fromOffset(20, y), Size = UDim2.fromOffset(200, 24), TextXAlignment = Enum.TextXAlignment.Left, Font = F.Body, TextSize = 16 })
	local valueLabel = UIKit.label(parent, "", { Position = UDim2.fromOffset(400, y), Size = UDim2.fromOffset(80, 24), Font = F.Mono, TextSize = 15, TextColor3 = C.Accent })
	local track = UIKit.frame(parent, { Position = UDim2.fromOffset(200, y + 9), Size = UDim2.fromOffset(190, 6), BackgroundColor3 = C.PanelLight, BackgroundTransparency = 0 })
	local knob = UIKit.frame(track, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 18), BackgroundColor3 = C.Accent, BackgroundTransparency = 0 })
	local function value(): number
		local v = LocalPlayer:GetAttribute("Settings_" .. key)
		return if typeof(v) == "number" then v else default
	end
	local function draw(v: number)
		knob.Position = UDim2.fromScale((v - min) / (max - min), 0.5)
		valueLabel.Text = string.format(fmt, v)
	end
	draw(value())
	local dragging = false
	local function set(x: number)
		local a = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local v = min + (max - min) * a
		LocalPlayer:SetAttribute("Settings_" .. key, v)
		draw(v)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			set(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			set(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			Remotes.get("Settings"):FireServer({
				Fov = LocalPlayer:GetAttribute("Settings_Fov"),
				Sens = LocalPlayer:GetAttribute("Settings_Sens"),
				AdsSens = LocalPlayer:GetAttribute("Settings_AdsSens"),
				Volume = LocalPlayer:GetAttribute("Settings_Volume"),
			})
		end
	end)
end

local function buildSettings()
	settingsFrame = UIKit.panel(gui, {
		Name = "Settings",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 260),
		BackgroundTransparency = 0.08,
		Visible = false,
	})
	UIKit.label(settingsFrame, "SETTINGS", { Position = UDim2.fromOffset(20, 10), Size = UDim2.fromOffset(300, 34), Font = F.Title, TextSize = 28, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Left })
	slider(settingsFrame, 60, "Field of view", "Fov", 60, 100, 72, "%d")
	slider(settingsFrame, 100, "Mouse sensitivity", "Sens", 0.2, 3, 1, "%.2f")
	slider(settingsFrame, 140, "Aiming sensitivity", "AdsSens", 0.2, 1.5, 0.85, "%.2f")
	slider(settingsFrame, 180, "Volume", "Volume", 0, 1, 1, "%.2f")
	UIKit.button(settingsFrame, "CLOSE  [P]", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -12), Size = UDim2.fromOffset(130, 30), BackgroundColor3 = C.PanelLight, TextColor3 = C.Text }, function()
		settingsFrame.Visible = false
		UIKit.releaseFocus(settingsFrame)
		ClientState.setMenu("Settings", false)
	end)
end

---------------------------------------------------------------------------------------------------

function Menus.init()
	gui = UIKit.screen("Menus", 5)
	buildDraft()
	buildSupply()
	buildStatus()
	buildSettings()
	Remotes.get("DraftOffer").OnClientEvent:Connect(function(offer)
		draftOffer = if typeof(offer) == "table" then offer else nil
		renderDraft()
		if draftOffer then
			EffectsController.playSound("Perk_Reveal", nil, 1)
			local phase = GameState:GetAttribute("Phase")
			if phase == "Break" or phase == "Travel" or phase == "Supply" or draftFrame.Visible then
				openDraft()
			end
		end
	end)
	GameState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = GameState:GetAttribute("Phase")
		if draftOffer and (phase == "Break" or phase == "Supply") then
			openDraft()
		end
		if phase ~= "Supply" and supplyFrame.Visible then
			closeSupply()
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind)
		if kind == "OpenSupply" then
			openSupply()
		elseif kind == "Bought" and supplyFrame.Visible then
			supplyScrip.Text = string.format("EMBERS %d", LocalPlayer:GetAttribute("Scrip") or 0)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("Scrip"):Connect(function()
		supplyScrip.Text = string.format("EMBERS %d", LocalPlayer:GetAttribute("Scrip") or 0)
	end)
	GameState:GetAttributeChangedSignal("SupplyVotes"):Connect(function()
		supplySkip.Text = string.format("VOTE TO SKIP (%d)", GameState:GetAttribute("SupplyVotes") or 0)
	end)
	ContextActionService:BindAction("SiegeDraft", function(_, state)
		if state == Enum.UserInputState.Begin then
			if draftFrame.Visible then
				closeDraft()
			elseif draftOffer then
				openDraft()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.T)
	ContextActionService:BindAction("SiegeStatus", function(_, state)
		if state == Enum.UserInputState.Begin then
			renderStatus()
			statusFrame.Visible = true
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			statusFrame.Visible = false
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect)
	ContextActionService:BindAction("SiegeSettings", function(_, state)
		if state == Enum.UserInputState.Begin then
			settingsFrame.Visible = not settingsFrame.Visible
			ClientState.setMenu("Settings", settingsFrame.Visible)
			if settingsFrame.Visible then
				task.defer(UIKit.focusFirst, settingsFrame)
			else
				UIKit.releaseFocus(settingsFrame)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.P)
	-- Number keys pick draft cards while the draft is open.
	UserInputService.InputBegan:Connect(function(input)
		-- (Number keys are also bound to weapon slots, so don't rely on gameProcessed; skip chat typing.)
		if UserInputService:GetFocusedTextBox() or not draftFrame.Visible or not draftOffer then
			return
		end
		local index = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5 })[input.KeyCode]
		if index and draftOffer.Options and draftOffer.Options[index] then
			Remotes.get("Draft"):FireServer(index)
		end
	end)
end

return Menus
