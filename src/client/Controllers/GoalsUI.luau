--!strict
-- The goals list (docs/CONTRACT.md, "UI": left, below the HUD's card). Shows the next few unfinished goals
-- from Config.Goals (Goals.Shown of them, in order) with a progress bar and the coin reward. When one is done
-- (the server marks it and pays the reward) its card turns green and ticks, then makes way for the next.
-- G, or the 🎯 button at the top right, hides and shows the list; it is always hidden while you work a
-- station.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local GoalsConfig = require(Config:WaitForChild("Goals"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))
local UI = Shared:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))
local State = require(script.Parent.Parent.State)
local HUD = require(script.Parent.HUD)

local GoalsUI = {}

local C = Theme.Colors
local F = Theme.Fonts

local WIDTH = 284
local TOP = 142 -- below the HUD's card

type Card = { Frame: Frame, Text: TextLabel, Bar: Kit.Bar, Count: TextLabel, Done: boolean }

local holder: Frame
local note: TextLabel
local cards: { [string]: Card } = {}
local visible = true -- the player's choice (G)
local atStation = false
local built = false
local started = false

local function indexOf(goal: GoalsConfig.Goal): number
	return table.find(GoalsConfig.List, goal) or 0
end

local function makeCard(goal: GoalsConfig.Goal): Card
	local frame = Kit.panel(holder, {
		Name = "Goal_" .. goal.Id,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.06,
		LayoutOrder = indexOf(goal) + 1,
	})
	Kit.padding(frame, 10)
	Kit.list(frame, Enum.FillDirection.Vertical, 6)
	local text = Kit.label(frame, goal.Text, {
		Name = "Text",
		Font = F.Body,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
	})
	local bar = Kit.bar(frame, C.Olive, { Name = "Progress", Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 2 })
	local foot = Kit.frame(frame, { Name = "Foot", Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 3 })
	local count = Kit.label(foot, "", {
		Name = "Count",
		Font = F.Bold,
		TextSize = 12,
		TextColor3 = C.Muted,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 1),
	})
	Kit.label(foot, "🪙 " .. Util.commas(goal.Reward), {
		Name = "Reward",
		Font = F.Bold,
		TextSize = 12,
		TextColor3 = C.Gold:Lerp(C.Ink, 0.2),
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.4, 1),
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.85
	scale.Parent = frame
	Kit.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	return { Frame = frame, Text = text, Bar = bar, Count = count, Done = false }
end

local function setProgress(card: Card, goal: GoalsConfig.Goal, profile: Types.Profile)
	if goal.Stat == "Rank" then
		-- Rank goals: show the XP still to earn.
		local target = math.max(1, Economy.rankXP(goal.Need))
		local xp = math.min(profile.XP, target)
		card.Bar.set(xp / target)
		card.Count.Text = string.format("%s / %s XP", Util.commas(xp), Util.commas(target))
		return
	end
	local value = math.min(profile.Stats[goal.Stat] or 0, goal.Need)
	card.Bar.set(value / math.max(1, goal.Need))
	card.Count.Text = if goal.Need > 1 then string.format("%s / %s", Util.commas(value), Util.commas(goal.Need)) else "Not yet"
end

-- A finished goal's card: green, ticked, then gone.
local function celebrate(id: string, card: Card)
	if card.Done then
		return
	end
	card.Done = true
	card.Frame.BackgroundColor3 = C.Sage:Lerp(C.Cream, 0.35)
	card.Text.Text = "✅ " .. card.Text.Text
	card.Bar.set(1, C.Olive)
	card.Count.Text = "Done!"
	local scale = card.Frame:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 1.06
		Kit.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	task.delay(1.8, function()
		if scale then
			Kit.tween(scale, 0.25, { Scale = 0 })
		end
		task.wait(0.27)
		card.Frame:Destroy()
		if cards[id] == card then
			cards[id] = nil
		end
	end)
end

local function refresh()
	if not built then
		return
	end
	local profile = State.Profile
	if not profile then
		holder.Visible = false
		return
	end
	holder.Visible = visible and not atStation
	local wanted: { GoalsConfig.Goal } = {}
	for _, goal in GoalsConfig.List do
		if not profile.Goals[goal.Id] then
			table.insert(wanted, goal)
			if #wanted >= GoalsConfig.Shown then
				break
			end
		end
	end
	local keep: { [string]: boolean } = {}
	for _, goal in wanted do
		keep[goal.Id] = true
		local card = cards[goal.Id]
		if not card then
			card = makeCard(goal)
			cards[goal.Id] = card
		end
		setProgress(card, goal, profile)
	end
	for id, card in cards do
		if not keep[id] and not card.Done then
			if profile.Goals[id] then
				celebrate(id, card)
			else
				card.Frame:Destroy()
				cards[id] = nil
			end
		end
	end
	note.Text = if #wanted == 0 then "all done 🎉" else "G to hide"
end

local function build()
	if built then
		return
	end
	built = true
	local gui = Kit.screen("GoalsUI", 4)
	gui.IgnoreGuiInset = false
	holder = Kit.frame(gui, {
		Name = "Goals",
		Position = UDim2.fromOffset(12, TOP),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	})
	Kit.list(holder, Enum.FillDirection.Vertical, 6)
	local title = Kit.frame(holder, { Name = "Title", Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 0 })
	Kit.label(title, "🎯 Goals", {
		Font = F.Title,
		TextSize = 18,
		TextColor3 = C.Cream,
		TextStrokeColor3 = C.Ink,
		TextStrokeTransparency = 0.45,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 1),
	})
	note = Kit.label(title, "G to hide", {
		Font = F.Bold,
		TextSize = 11,
		TextColor3 = C.Cream,
		TextStrokeColor3 = C.Ink,
		TextStrokeTransparency = 0.55,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.4, 1),
	})
end

-- StationUI (the stations' shared frame), if it loads; nil otherwise (this controller still works).
local function stationUI(): any
	local module = script.Parent:FindFirstChild("StationUI")
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok and typeof(result) == "table" then result else nil
end

-- Hides or shows the list (G, or the 🎯 button).
function GoalsUI.toggle()
	build()
	visible = not visible
	refresh()
end

function GoalsUI.setVisible(show: boolean)
	build()
	visible = show
	refresh()
end

function GoalsUI.init()
	build()
end

function GoalsUI.start()
	if started then
		return
	end
	started = true
	HUD.addButton("Goals", "🎯", "Goals (G)", 30, GoalsUI.toggle)
	State.ProfileChanged:Connect(function()
		refresh()
	end)
	refresh()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			GoalsUI.toggle()
		end
	end)

	-- Hidden while you work a station.
	local StationUI = stationUI()
	if StationUI then
		StationUI.Changed:Connect(function(station: string?)
			atStation = station ~= nil
			refresh()
		end)
		atStation = StationUI.current() ~= nil
		refresh()
	end
end

return GoalsUI
