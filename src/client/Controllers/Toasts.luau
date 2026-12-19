--!strict
-- Toasts: short messages stacked in the bottom-right corner, the newest at the bottom (docs/CONTRACT.md,
-- "UI"). The server sends them with the "Notify" remote (Systems/Notify); client controllers call
-- Toasts.show(text, kind). Each toast slides in with a coloured edge for its kind (info, good, bad, money,
-- rank: rank toasts are bigger, with a mustard border), stays a few seconds (longer for longer text) and
-- slides away; the same message again while it is still showing adds "×2" to it instead of a second toast.
-- While you work a station the stack sits above the station tabs and shows fewer toasts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = Shared:WaitForChild("UI")
local Kit = require(UI:WaitForChild("Kit"))
local Theme = require(UI:WaitForChild("Theme"))

local Toasts = {}

local C = Theme.Colors
local F = Theme.Fonts

local WIDTH = 340
local MAX_SHOWN = 5
local MAX_AT_STATION = 2 -- fewer while you work a station, so the station panel stays clear
local SLIDE = WIDTH + 30 -- how far right a toast starts and leaves
local STATION_LIFT = 78 -- pixels the stack moves up at a station, clear of the tabs

local ACCENTS: { [string]: Color3 } = {
	info = C.Sky,
	good = C.Olive,
	bad = C.Berry,
	money = C.Gold,
	rank = C.Gold,
}

type Toast = {
	Frame: Frame,
	Card: Frame,
	Count: TextLabel,
	Scale: UIScale,
	Text: string,
	Kind: string,
	N: number,
	Ends: number,
	Leaving: boolean,
}

local stack: Frame? = nil
local shown: { Toast } = {}
local order = 0
local connected = false
local atStation = false
local baseBottom = -16

local function lifetime(text: string, kind: string): number
	local seconds = math.clamp(3.2 + (utf8.len(text) or #text) / 35, 3.5, 9)
	return if kind == "rank" then math.max(seconds, 8) else seconds
end

local function place(frame: Frame, animate: boolean)
	local target = UDim2.new(1, -16, 1, baseBottom - (if atStation then STATION_LIFT else 0))
	if animate then
		Kit.tween(frame, 0.25, { Position = target })
	else
		frame.Position = target
	end
end

local function ensureStack(): Frame
	local existing = stack
	if existing then
		return existing
	end
	local gui = Kit.screen("Toasts", 40)
	-- On touch screens the jump button sits in the corner: keep clear of it.
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	baseBottom = if touchOnly then -190 else -16
	local frame = Kit.frame(gui, {
		Name = "Stack",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(WIDTH, 520),
	})
	place(frame, false)
	local layout = Kit.list(frame, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	stack = frame
	return frame
end

local function dismiss(toast: Toast)
	if toast.Leaving then
		return
	end
	toast.Leaving = true
	local index = table.find(shown, toast)
	if index then
		table.remove(shown, index)
	end
	Kit.tween(toast.Card, 0.3, { Position = UDim2.fromOffset(SLIDE, 0) }, Enum.EasingStyle.Quad)
	task.delay(0.25, function()
		-- Close the gap it leaves smoothly, then remove it.
		local frame = toast.Frame
		local height = frame.AbsoluteSize.Y
		frame.AutomaticSize = Enum.AutomaticSize.None
		frame.ClipsDescendants = true
		frame.Size = UDim2.fromOffset(WIDTH, height)
		Kit.tween(frame, 0.2, { Size = UDim2.fromOffset(WIDTH, 0) })
		task.delay(0.22, function()
			frame:Destroy()
		end)
	end)
end

local function trim()
	local limit = if atStation then MAX_AT_STATION else MAX_SHOWN
	while #shown > limit do
		dismiss(shown[1])
	end
end

local function schedule(toast: Toast)
	task.delay(math.max(0.05, toast.Ends - os.clock()), function()
		if toast.Leaving then
			return
		end
		if os.clock() < toast.Ends - 0.05 then
			schedule(toast) -- it was shown again meanwhile
			return
		end
		dismiss(toast)
	end)
end

local function make(parent: Frame, text: string, kind: string): Toast
	order += 1
	local big = kind == "rank"
	local frame = Kit.frame(parent, {
		Name = "Toast",
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	local card = Kit.panel(frame, {
		Name = "Card",
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(SLIDE, 0),
	})
	if big then
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = C.Gold
			stroke.Thickness = 3
		end
	end
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, if big then 12 else 10)
	padding.PaddingBottom = UDim.new(0, if big then 12 else 10)
	padding.PaddingLeft = UDim.new(0, 20)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = card
	local accent = Kit.frame(card, {
		Name = "Accent",
		BackgroundTransparency = 0,
		BackgroundColor3 = ACCENTS[kind] or C.Sky,
		Position = UDim2.new(0, -13, 0, if big then -5 else -3),
		Size = UDim2.new(0, 5, 1, if big then 10 else 6),
	})
	Kit.corner(accent, 3)
	Kit.label(card, text, {
		Name = "Text",
		Font = if big then F.Bold else F.Body,
		TextSize = if big then 16 else 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -30, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LineHeight = if big then 1.2 else 1.1,
	})
	local count = Kit.label(card, "", {
		Name = "Count",
		Font = F.Bold,
		TextSize = 14,
		TextColor3 = ACCENTS[kind] or C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(28, 18),
		Visible = false,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = card
	return {
		Frame = frame,
		Card = card,
		Count = count,
		Scale = scale,
		Text = text,
		Kind = kind,
		N = 1,
		Ends = os.clock() + lifetime(text, kind),
		Leaving = false,
	}
end

-- Shows a toast. `kind`: "info" (default), "good", "bad", "money" or "rank".
function Toasts.show(text: string, kind: string?)
	if typeof(text) ~= "string" or text == "" then
		return
	end
	local style = if typeof(kind) == "string" and ACCENTS[kind] then kind else "info"
	local newest = shown[#shown]
	if newest and not newest.Leaving and newest.Text == text and newest.Kind == style then
		newest.N += 1
		newest.Count.Text = "×" .. newest.N
		newest.Count.Visible = true
		newest.Ends = os.clock() + lifetime(text, style)
		newest.Scale.Scale = 1.06
		Kit.tween(newest.Scale, 0.2, { Scale = 1 })
		return
	end
	local toast = make(ensureStack(), text, style)
	table.insert(shown, toast)
	Kit.tween(toast.Card, 0.35, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back)
	schedule(toast)
	trim()
end

function Toasts.init()
	if connected then
		return
	end
	connected = true
	Remotes.get("Notify").OnClientEvent:Connect(function(text: any, kind: any)
		if typeof(text) == "string" then
			Toasts.show(text, if typeof(kind) == "string" then kind else nil)
		end
	end)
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

function Toasts.start()
	-- Lift the stack above the station tabs while you work a station.
	local StationUI = stationUI()
	if not StationUI then
		return
	end
	local function update(station: string?)
		local now = station ~= nil
		if now == atStation then
			return
		end
		atStation = now
		place(ensureStack(), true)
		trim()
	end
	StationUI.Changed:Connect(update)
	update(StationUI.current())
end

return Toasts
