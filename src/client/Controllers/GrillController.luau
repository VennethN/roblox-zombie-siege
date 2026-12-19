--!strict
-- The grill station on the client (docs/DESIGN.md, "Grill"). Two jobs:
--
-- 1. Every patty on every diner's grill (the Models in Live.Grill.Patties that Systems/Grill makes) is drawn
--    here from its attributes with Shared.Cooking: the side facing up shows its own doneness, char marks
--    darken as a side cooks, seasoning shows on the seasoned side, flipping plays a lift-and-turn, taking
--    off slides it onto the warming tray, and the grill sizzles and smokes more as the patty cooks (steam on
--    the tray while it's warm). Everyone sees the same cooking because it all comes from the same times.
--
-- 2. While you work your own grill (StationUI): take a raw patty from a cooler bin (or the patty buttons on
--    the panel) and click an empty spot to lay it down; click a patty to flip it; pick the shaker and click a
--    patty in its first seconds to season it; take it off with the button on its meter (or Space while
--    pointing at it); the trash tool throws one away. Each patty has a meter for both sides with marks for
--    rare, medium and well done, and the doneness it's aimed at (the ticket picked when it went on, else the
--    picked ticket) lit up. Timing actions send At = StationUI.now() and are shown at once (the server's
--    answer replaces the guess). With the Doneness Chime a bell pops when a side reaches its mark; a good
--    take-off pops its score.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Menu = require(Shared.Config.Menu)
local StationsConfig = require(Shared.Config.Stations)
local Cooking = require(Shared.Cooking)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local State = require(script.Parent.Parent.State)
local StationUI = require(script.Parent.StationUI)
local Toasts = require(script.Parent.Toasts)

local GrillController = {}

local C = Theme.Colors
local F = Theme.Fonts
local G = StationsConfig.Grill
local LocalPlayer = Players.LocalPlayer

-- Geometry shared with Systems/Grill (keep them the same).
local ROT_UP = CFrame.Angles(0, 0, math.pi / 2)
local ROT_DOWN = ROT_UP:Inverse()
local MARK_Y = 0.025
local LIFT = 0.09

local MIN_FLIP_GAP = 0.25 -- as the server: the first flip may come 0.4 of this after placing
local FLIP_TIME = 0.24 -- shorter than the smallest gap between two flips, so turns never overlap
local SLIDE_TIME = 0.42
local PENDING_TIMEOUT = 1.5 -- seconds a guessed action waits for the server before it's dropped
local PATTY_PARTS = 14 -- Body, Top, Bottom, 6 char marks, 5 specks (Systems/Grill makePatty)
local EFFECT_RANGE = 140
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SMOKE_LIGHT = Color3.fromRGB(226, 222, 216)
local SMOKE_DARK = Color3.fromRGB(58, 52, 48)

type Hand = { Tool: string, Kind: string? } -- Tool: "Patty" (Kind), "Shaker" or "Trash"

type Anim = { Kind: string, Start: number, Duration: number, PreDown: string?, Axis: Vector3, From: CFrame? }
type Effects = { Sizzle: ParticleEmitter, Smoke: ParticleEmitter, Steam: ParticleEmitter, Shade: number }
type MeterBar = { Back: Frame, Fill: Frame, Zone: Frame, Center: Frame, Flame: TextLabel }
type Meter = { Gui: BillboardGui, A: MeterBar, B: MeterBar, Button: TextButton }
type Tag = { Gui: BillboardGui, Text: TextLabel, Warm: Frame }
type Pending = { At: number, Sent: number }

type Tracked = {
	Model: Model,
	Diner: Instance?,
	Kit: Instance?,
	Kind: string,
	Width: number,
	Height: number,
	PlacedAt: number,
	Heat: number,
	Slot: number?,
	Tray: number?,
	RemovedAt: number?,
	Since: number?,
	Seasoned: boolean,
	SeasonedSide: string?,
	Target: string?,
	Score: number?,
	Doneness: string?,
	ServerFlips: { number },
	Pending: { Pending },
	PendingRemove: number?,
	PendingRemoveSent: number,
	PendingSeason: number?,
	PendingSide: string?,
	Trashed: number?,
	Parts: { BasePart },
	Body: BasePart?,
	Top: BasePart?,
	Bottom: BasePart?,
	MarksT: { BasePart },
	MarksB: { BasePart },
	Specks: { BasePart },
	RestPose: CFrame,
	Anim: Anim?,
	Fx: Effects?,
	Meter: Meter?,
	Tag: Tag?,
	Cache: { [string]: any },
	Chimed: { [string]: boolean },
	Warned: boolean,
	Connections: { RBXScriptConnection },
}

type Hit = { Kind: string, Patty: Tracked?, Slot: number?, Tray: number?, Bin: string?, Target: BasePart? }

local grillRemote: RemoteEvent
local tracked: { [Model]: Tracked } = {}
local watched: { [Instance]: { RBXScriptConnection } } = {}
local hand: Hand? = nil
local hovered: Hit = { Kind = "None" }
local placing: { [number]: number } = {} -- slot -> os.clock() a Place was sent (so a double click doesn't place twice)
local myDiner: Instance? = nil -- your diner's Model (refreshed every frame)
local sayText: string? = nil
local sayUntil = 0
local nextHint = 0
local atGrill = false
local nextPanel = 0

-- Things on screen while you work the grill.
local playerGui: PlayerGui
local panel: Frame
local ui: {
	Count: TextLabel,
	TicketTitle: TextLabel,
	TicketLine: TextLabel,
	Gradient: UIGradient,
	TargetZone: Frame,
	TargetMark: Frame,
	Hand: TextLabel,
	KindButtons: { [string]: TextButton },
	Shaker: TextButton,
	Trash: TextButton,
	Rows: Frame,
	Tray: TextLabel,
}
local rows: { [number]: { Frame: Frame, Emoji: TextLabel, A: Frame, AFill: Frame, B: Frame, BFill: Frame, Status: TextLabel } } = {}
local rowCount = 0
local highlight: Highlight
local ghost: Part
local ghostPose: CFrame? = nil
local ghostDrop: { From: CFrame, To: CFrame, Start: number }? = nil
local badgeGui: ScreenGui
local badge: TextLabel

-------------------------------------------------------------------------------------------------
-- Small helpers

local function num(value: any): number?
	return if typeof(value) == "number" and value == value then value else nil
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function parseTimes(value: any): { number }
	local out: { number } = {}
	if typeof(value) == "string" then
		for piece in string.gmatch(value, "[^,]+") do
			local n = tonumber(piece)
			if n then
				table.insert(out, n)
			end
		end
	end
	return out
end

local function bandOf(kind: string): number
	local info = Menu.Patties[kind]
	return if info and info.Band then info.Band else G.Band
end

local function itemName(kind: string): string
	local item = Menu.get(kind)
	return if item then item.Name else kind
end

local function itemEmoji(kind: string): string
	local item = Menu.get(kind)
	return if item then item.Emoji else "🥩"
end

local function say(text: string)
	sayText = text
	sayUntil = os.clock() + 2.6
	nextHint = 0
end

local function myGrillFolder(): Instance?
	local diner = State.diner()
	local live = diner and diner:FindFirstChild("Live")
	return live and live:FindFirstChild("Grill")
end

local function myKit(): Instance?
	local grill = myGrillFolder()
	return grill and grill:FindFirstChild("Kit")
end

local function isMine(t: Tracked): boolean
	return myDiner ~= nil and t.Diner == myDiner
end

local function spotOf(marker: BasePart): CFrame
	return marker.CFrame * ROT_DOWN * CFrame.new(0, -MARK_Y, 0)
end

local function markerIn(kit: Instance?, name: string): BasePart?
	local part = kit and kit:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

-- The doneness a patty is aimed at: its Target, else the picked ticket's (when that ticket wants this
-- kind of patty), else the only doneness the kind comes in.
local function targetOf(t: Tracked): string?
	if t.Target then
		return t.Target
	end
	local ticket = State.ticket(StationUI.selected("Grill"))
	if ticket and ticket.Order.Burger.Patty == t.Kind then
		return ticket.Order.Burger.Doneness
	end
	local info = Menu.Patties[t.Kind]
	return if info and #info.Doneness == 1 then info.Doneness[1] else nil
end

local function effectiveFlips(t: Tracked): { number }
	if #t.Pending == 0 then
		return t.ServerFlips
	end
	local out = table.clone(t.ServerFlips)
	for _, pending in t.Pending do
		table.insert(out, pending.At)
	end
	table.sort(out)
	return out
end

local function cookOf(t: Tracked, flips: { number }?): Cooking.Patty
	return {
		Kind = t.Kind,
		PlacedAt = t.PlacedAt,
		Flips = flips or effectiveFlips(t),
		RemovedAt = t.RemovedAt or t.PendingRemove,
		Heat = t.Heat,
	}
end

local function onGrill(t: Tracked): boolean
	return t.Slot ~= nil and t.RemovedAt == nil and t.PendingRemove == nil and t.Trashed == nil
end

-- What a patty needs now, for the panel and the hints.
local function statusOf(t: Tracked, a: number, b: number, down: string): (string, Color3, number)
	local d = if down == "A" then a else b
	local u = if down == "A" then b else a
	if math.max(a, b) >= G.Burnt then
		return "Burnt!", C.Berry, 5
	end
	local target = targetOf(t)
	if not target then
		local nearest, gap = "Rare", math.huge
		for _, doneness in Menu.Doneness do
			local g = math.abs(Cooking.target(doneness) - d)
			if g < gap then
				nearest, gap = doneness, g
			end
		end
		return if d < 0.15 then "Raw" else nearest .. "…", C.Muted, 0
	end
	local goal = Cooking.target(target)
	local band = bandOf(t.Kind)
	local upDone = u >= goal - band
	if d > goal + band then
		return if upDone then "Take off!" else "Flip!", C.Berry, 4
	elseif d >= goal - band * 0.35 then
		return if upDone then "Take off!" else "Flip!", if upDone then C.Olive else C.Gold, 3
	end
	local seconds = (goal - d) / Cooking.pattyRate(t.Kind, t.Heat)
	return string.format(if upDone then "Off in %ds" else "Flip in %ds", math.max(1, math.ceil(seconds - 0.2))), C.Muted, 1
end

-------------------------------------------------------------------------------------------------
-- Drawing a patty

local function setColor(t: Tracked, part: BasePart?, key: string, color: Color3)
	if part and t.Cache[key] ~= color then
		t.Cache[key] = color
		part.Color = color
	end
end

local function setTransparency(t: Tracked, part: BasePart, key: string, value: number)
	if t.Cache[key] ~= value then
		t.Cache[key] = value
		part.Transparency = value
	end
end

local function charTransparency(doneness: number): number
	return 1 - 0.85 * math.clamp((doneness - 0.2) / 0.5, 0, 1)
end

-- Doneness rounded so colours are only rewritten when they visibly change.
local function q(value: number): number
	return math.floor(value * 400 + 0.5) / 400
end

local function paint(t: Tracked, a: number, b: number, down: string)
	local up = if down == "A" then "B" else "A"
	local upValue = q(if up == "A" then a else b)
	local downValue = q(if down == "A" then a else b)
	setColor(t, t.Top, "Top", Cooking.pattyColor(t.Kind, upValue))
	setColor(t, t.Bottom, "Bottom", Cooking.pattyColor(t.Kind, downValue))
	setColor(t, t.Body, "Body", Cooking.pattyColor(t.Kind, q((a + b) / 2)))
	local upChar = math.floor(charTransparency(upValue) * 50 + 0.5) / 50
	local downChar = math.floor(charTransparency(downValue) * 50 + 0.5) / 50
	for index, mark in t.MarksT do
		setTransparency(t, mark, "MT" .. index, upChar)
	end
	for index, mark in t.MarksB do
		setTransparency(t, mark, "MB" .. index, downChar)
	end
	local seasoned = t.Seasoned or t.PendingSeason ~= nil
	local side = t.SeasonedSide or t.PendingSide
	local speck = if seasoned and side == up then 0 else 1
	for index, part in t.Specks do
		setTransparency(t, part, "S" .. index, speck)
	end
end

local function pivot(t: Tracked, pose: CFrame)
	if t.Model.Parent then
		t.Model:PivotTo(pose)
	end
end

-- The axis a patty turns over on: across the camera's view, so you see it flip.
local function flipAxis(): Vector3
	local camera = Workspace.CurrentCamera
	local right = if camera then camera.CFrame.RightVector else Vector3.xAxis
	local flat = Vector3.new(right.X, 0, right.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
end

-- Where the patty rests now: on its grill slot or tray spot (from the kit), else where it was.
local function restPose(t: Tracked): CFrame
	local name = if t.Slot then "Slot" .. t.Slot elseif t.Tray then "Tray" .. t.Tray else nil
	local marker = if name then markerIn(t.Kit, name) else nil
	if marker then
		return spotOf(marker) * CFrame.new(0, LIFT + t.Height / 2, 0)
	end
	return t.RestPose
end

local function sidesBefore(t: Tracked, flips: { number }, at: number): string
	local _, _, down = Cooking.pattySides({ Kind = t.Kind, PlacedAt = t.PlacedAt, Flips = flips, Heat = t.Heat }, at - 0.001)
	return down
end

local function startFlip(t: Tracked, preDown: string)
	t.Anim = { Kind = "Flip", Start = os.clock(), Duration = FLIP_TIME, PreDown = preDown, Axis = flipAxis() }
	local fx = t.Fx
	if fx then
		fx.Sizzle:Emit(14)
		fx.Smoke:Emit(3)
	end
end

-------------------------------------------------------------------------------------------------
-- Effects, meters and tags

local function emitter(name: string, parent: Instance, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.EmissionDirection = Enum.NormalId.Right -- the face's +X is up while the patty rests
	e.Rate = 0
	e.LockedToPart = false
	e.Parent = parent
	return e
end

local function makeEffects(t: Tracked): Effects?
	local top = t.Top
	if not top then
		return nil
	end
	local sizzle = emitter("GrillSizzle", top, SPARK)
	sizzle.Color = ColorSequence.new(Color3.fromRGB(255, 252, 236), Color3.fromRGB(255, 214, 150))
	sizzle.LightEmission = 0.6
	sizzle.Size = NumberSequence.new(0.1, 0.02)
	sizzle.Transparency = NumberSequence.new(0.05, 1)
	sizzle.Lifetime = NumberRange.new(0.15, 0.35)
	sizzle.Speed = NumberRange.new(2, 4.5)
	sizzle.SpreadAngle = Vector2.new(55, 55)
	sizzle.Acceleration = Vector3.new(0, -16, 0)
	sizzle.Drag = 2
	local smoke = emitter("GrillSmoke", top, SMOKE)
	smoke.Color = ColorSequence.new(SMOKE_LIGHT)
	smoke.Size = NumberSequence.new(0.35, 1.6)
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(0.35, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(1, 1.8)
	smoke.Speed = NumberRange.new(0.8, 1.6)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-40, 40)
	smoke.Acceleration = Vector3.new(0, 0.8, 0)
	smoke.LightInfluence = 0.8
	local steam = emitter("GrillSteam", top, SMOKE)
	steam.Color = ColorSequence.new(Color3.fromRGB(250, 250, 250))
	steam.Size = NumberSequence.new(0.2, 0.8)
	steam.Transparency = NumberSequence.new(0.72, 1)
	steam.Lifetime = NumberRange.new(0.9, 1.4)
	steam.Speed = NumberRange.new(0.4, 0.8)
	steam.SpreadAngle = Vector2.new(10, 10)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-20, 20)
	steam.LightInfluence = 0.6
	return { Sizzle = sizzle, Smoke = smoke, Steam = steam, Shade = -1 }
end

local function setRate(e: ParticleEmitter, rate: number)
	if math.abs(e.Rate - rate) > 0.4 or (rate == 0 and e.Rate ~= 0) then
		e.Rate = rate
	end
end

local function updateEffects(t: Tracked, a: number, b: number, down: string, now: number, near: boolean)
	if not near then
		local fx = t.Fx
		if fx then
			setRate(fx.Sizzle, 0)
			setRate(fx.Smoke, 0)
			setRate(fx.Steam, 0)
		end
		return
	end
	if not t.Fx then
		t.Fx = makeEffects(t)
	end
	local fx = t.Fx
	if not fx then
		return
	end
	if onGrill(t) then
		local d = if down == "A" then a else b
		local s = math.clamp((d - 0.25) / 0.7, 0, 1)
		setRate(fx.Sizzle, 8 + 28 * math.clamp(d / G.Targets.Well, 0, 1))
		setRate(fx.Smoke, 0.5 + 6 * s * s + (if math.max(a, b) >= G.Burnt then 10 else 0))
		setRate(fx.Steam, 0)
		local shade = math.floor(math.clamp((math.max(a, b) - G.Targets.Well) / (G.Burnt - G.Targets.Well), 0, 1) * 8 + 0.5) / 8
		if shade ~= fx.Shade then
			fx.Shade = shade
			fx.Smoke.Color = ColorSequence.new(SMOKE_LIGHT:Lerp(SMOKE_DARK, shade))
		end
	else
		setRate(fx.Sizzle, 0)
		setRate(fx.Smoke, 0)
		local warm = t.Since ~= nil and (State.owns("heat_lamp") or now - (t.Since :: number) < G.TrayGrace)
		setRate(fx.Steam, if warm and t.Tray then 3 else 0)
	end
end

local function meterBar(parent: Frame, y: number): MeterBar
	local flame = Kit.label(parent, "", {
		Position = UDim2.fromOffset(1, y - 2),
		Size = UDim2.fromOffset(16, 15),
		TextSize = 12,
		Font = F.Bold,
		TextColor3 = C.White,
	})
	local back = Kit.frame(parent, {
		Position = UDim2.fromOffset(18, y),
		Size = UDim2.fromOffset(94, 11),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromRGB(46, 36, 32),
		ClipsDescendants = false,
	})
	Kit.corner(back, 4)
	local fill = Kit.frame(back, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0, ZIndex = 2 })
	Kit.corner(fill, 4)
	Kit.stroke(fill, C.White, 1, 0.55)
	local zone = Kit.frame(back, { BackgroundTransparency = 0.55, BackgroundColor3 = C.Gold, Visible = false, ZIndex = 3 })
	for _, doneness in Menu.Doneness do
		Kit.frame(back, {
			Position = UDim2.new(Cooking.target(doneness) / G.Burnt, -1, 0, 1),
			Size = UDim2.new(0, 2, 1, -2),
			BackgroundTransparency = 0.4,
			BackgroundColor3 = C.White,
			ZIndex = 4,
		})
	end
	local center = Kit.frame(back, {
		Size = UDim2.new(0, 3, 1, 6),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		Visible = false,
		ZIndex = 5,
	})
	return { Back = back, Fill = fill, Zone = zone, Center = center, Flame = flame }
end

local takeOff: (t: Tracked) -> ()

local function makeMeter(t: Tracked): Meter?
	local body = t.Body
	if not body then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "GrillMeter"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(116, 50)
	gui.StudsOffsetWorldSpace = Vector3.new(0, t.Height / 2 + 0.15, 0)
	gui.SizeOffset = Vector2.new(0, 0.6)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Active = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local back = Kit.frame(gui, { BackgroundTransparency = 0.35, BackgroundColor3 = C.Night })
	Kit.corner(back, 8)
	local meter: Meter = {
		Gui = gui,
		A = meterBar(back, 3),
		B = meterBar(back, 17),
		Button = Kit.button(back, "Take off", {
			Position = UDim2.fromOffset(4, 31),
			Size = UDim2.new(1, -8, 0, 16),
			TextSize = 13,
		}, function()
			takeOff(t)
		end, "good"),
	}
	gui.Parent = playerGui
	return meter
end

local function drawBar(bar: MeterBar, kind: string, value: number, cooking: boolean, target: string?, clock: number)
	bar.Fill.Size = UDim2.fromScale(math.clamp(value / G.Burnt, 0, 1), 1)
	bar.Fill.BackgroundColor3 = Cooking.pattyColor(kind, value)
	bar.Flame.Text = if cooking then "🔥" else "·"
	if value >= G.Burnt then
		bar.Back.BackgroundColor3 = if math.floor(clock * 6) % 2 == 0 then C.Berry else Color3.fromRGB(46, 36, 32)
	else
		bar.Back.BackgroundColor3 = Color3.fromRGB(46, 36, 32)
	end
	if target then
		local goal = Cooking.target(target)
		local band = bandOf(kind)
		local inside = math.abs(value - goal) <= band
		bar.Zone.Visible = true
		bar.Zone.Position = UDim2.fromScale((goal - band) / G.Burnt, 0)
		bar.Zone.Size = UDim2.fromScale(2 * band / G.Burnt, 1)
		bar.Zone.BackgroundTransparency = if inside then 0.15 else 0.6
		bar.Center.Visible = true
		bar.Center.Position = UDim2.fromScale(goal / G.Burnt, 0.5)
	else
		bar.Zone.Visible = false
		bar.Center.Visible = false
	end
end

local function makeTag(t: Tracked): Tag?
	local body = t.Body
	if not body then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "GrillTrayTag"
	gui.Adornee = body
	gui.Size = UDim2.fromOffset(104, 24)
	gui.StudsOffsetWorldSpace = Vector3.new(0, t.Height / 2 + 0.1, 0)
	gui.SizeOffset = Vector2.new(0, 0.6)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local back = Kit.frame(gui, { BackgroundTransparency = 0.35, BackgroundColor3 = C.Night })
	Kit.corner(back, 6)
	local text = Kit.label(back, "", {
		Size = UDim2.new(1, -6, 1, -5),
		Position = UDim2.fromOffset(3, 0),
		Font = F.Title,
		TextSize = 14,
		TextColor3 = C.White,
	})
	local warmBack = Kit.frame(back, {
		Position = UDim2.new(0, 6, 1, -5),
		Size = UDim2.new(1, -12, 0, 3),
		BackgroundTransparency = 0.5,
		BackgroundColor3 = C.Linen,
	})
	local warm = Kit.frame(warmBack, { BackgroundTransparency = 0, BackgroundColor3 = C.Gold })
	gui.Parent = playerGui
	return { Gui = gui, Text = text, Warm = warm }
end

local function dropMeter(t: Tracked)
	if t.Meter then
		t.Meter.Gui:Destroy()
		t.Meter = nil
	end
end

local function dropTag(t: Tracked)
	if t.Tag then
		t.Tag.Gui:Destroy()
		t.Tag = nil
	end
end

-- A word that floats up and fades (a score, a bell, "PERFECT").
local function pop(position: Vector3, text: string, color: Color3, size: number, sub: string?, font: Enum.Font?)
	local anchor = Instance.new("Attachment")
	anchor.Name = "GrillPop"
	anchor.Parent = Workspace.Terrain
	anchor.WorldPosition = position
	local gui = Instance.new("BillboardGui")
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(220, 70)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local holder = Kit.frame(gui, {})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.35
	scale.Parent = holder
	local main = Kit.label(holder, text, {
		Size = UDim2.new(1, 0, 0, size + 6),
		Font = font or F.Title,
		TextSize = size,
		TextColor3 = color,
		TextStrokeColor3 = C.Ink,
		TextStrokeTransparency = 0.15,
	})
	local subLabel: TextLabel? = nil
	if sub then
		subLabel = Kit.label(holder, sub, {
			Position = UDim2.fromOffset(0, size + 4),
			Size = UDim2.new(1, 0, 0, 18),
			Font = F.Bold,
			TextSize = 15,
			TextColor3 = C.White,
			TextStrokeColor3 = C.Ink,
			TextStrokeTransparency = 0.3,
		})
	end
	gui.Parent = playerGui
	Kit.tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
	Kit.tween(gui, 1.3, { StudsOffsetWorldSpace = Vector3.new(0, 1.4, 0) }, Enum.EasingStyle.Sine)
	task.delay(0.85, function()
		Kit.tween(main, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		if subLabel then
			Kit.tween(subLabel, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
	task.delay(1.35, function()
		gui:Destroy()
		anchor:Destroy()
	end)
end

-------------------------------------------------------------------------------------------------
-- Tracking patties in every diner

local function readAttributes(t: Tracked, initial: boolean)
	local m = t.Model
	t.Kind = (m:GetAttribute("Kind") :: string?) or t.Kind
	t.PlacedAt = num(m:GetAttribute("PlacedAt")) or t.PlacedAt
	t.Heat = num(m:GetAttribute("Heat")) or 1
	t.Width = num(m:GetAttribute("Width")) or t.Width
	t.Height = num(m:GetAttribute("Height")) or t.Height
	t.RemovedAt = num(m:GetAttribute("RemovedAt"))
	t.Since = num(m:GetAttribute("Since"))
	t.Seasoned = m:GetAttribute("Seasoned") == true
	local side = m:GetAttribute("SeasonedSide")
	t.SeasonedSide = if typeof(side) == "string" then side else nil
	local target = m:GetAttribute("Target")
	t.Target = if typeof(target) == "string" then target else nil
	t.Score = num(m:GetAttribute("Score"))
	local doneness = m:GetAttribute("Doneness")
	t.Doneness = if typeof(doneness) == "string" then doneness else nil
	if t.RemovedAt then
		t.PendingRemove = nil
	end
	if t.Seasoned then
		t.PendingSeason = nil
		t.PendingSide = nil
	end

	-- New flips: each one answers a guessed flip, or (someone else's) plays the lift-and-turn now.
	local flips = parseTimes(m:GetAttribute("Flips"))
	local before = #t.ServerFlips
	t.ServerFlips = flips
	if not initial then
		for index = before + 1, #flips do
			if #t.Pending > 0 then
				table.remove(t.Pending, 1)
			else
				local earlier = table.move(flips, 1, index - 1, 1, {})
				startFlip(t, sidesBefore(t, earlier, flips[index]))
			end
		end
	end

	-- Moving between the grill and the tray slides it across.
	local oldSlot, oldTray = t.Slot, t.Tray
	t.Slot = num(m:GetAttribute("Slot"))
	t.Tray = num(m:GetAttribute("Tray"))
	if not initial and t.Tray ~= nil and t.Tray ~= oldTray then
		local from = t.RestPose
		t.RestPose = restPose(t)
		t.Anim = { Kind = "Slide", Start = os.clock(), Duration = SLIDE_TIME, Axis = Vector3.xAxis, From = from }
	elseif t.Slot ~= oldSlot or t.Tray ~= oldTray or initial then
		t.RestPose = restPose(t)
	end
	if t.Tray or t.RemovedAt then
		dropMeter(t)
	end
	if t.Slot then
		dropTag(t)
	end
end

local function untrack(model: Model)
	local t = tracked[model]
	if not t then
		return
	end
	tracked[model] = nil
	for _, connection in t.Connections do
		connection:Disconnect()
	end
	dropMeter(t)
	dropTag(t)
	local fx = t.Fx
	if fx then
		fx.Sizzle:Destroy()
		fx.Smoke:Destroy()
		fx.Steam:Destroy()
	end
	-- No more animating: a patty that left the grill (the Build station took it) is where the server puts it.
	t.Anim = nil
	for _, part in t.Parts do
		part.LocalTransparencyModifier = 0
	end
	if hovered.Patty == t then
		hovered = { Kind = "None" }
	end
end

-- Finds a patty's parts by name (again later if they hadn't all arrived yet).
local function resolveParts(t: Tracked)
	local model = t.Model
	local function partNamed(name: string): BasePart?
		local part = model:FindFirstChild(name)
		return if part and part:IsA("BasePart") then part else nil
	end
	t.Body = partNamed("Body")
	t.Top = partNamed("Top")
	t.Bottom = partNamed("Bottom")
	table.clear(t.MarksT)
	table.clear(t.MarksB)
	table.clear(t.Specks)
	table.clear(t.Parts)
	table.clear(t.Cache)
	for index = 1, 5 do
		local mt, mb, speck = partNamed("MarkT" .. index), partNamed("MarkB" .. index), partNamed("Speck" .. index)
		if mt then
			table.insert(t.MarksT, mt)
		end
		if mb then
			table.insert(t.MarksB, mb)
		end
		if speck then
			table.insert(t.Specks, speck)
		end
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(t.Parts, part)
		end
	end
end

local function track(model: Instance, diner: Instance?, kit: Instance?)
	if not model:IsA("Model") or tracked[model] then
		return
	end
	local t: Tracked = {
		Model = model,
		Diner = diner,
		Kit = kit,
		Kind = "beef",
		Width = 2.2,
		Height = 0.35,
		PlacedAt = Workspace:GetServerTimeNow(),
		Heat = 1,
		Seasoned = false,
		ServerFlips = {},
		Pending = {},
		PendingRemoveSent = 0,
		Parts = {},
		MarksT = {},
		MarksB = {},
		Specks = {},
		RestPose = model:GetPivot(),
		Cache = {},
		Chimed = {},
		Warned = false,
		Connections = {},
	}
	resolveParts(t)
	tracked[model] = t
	readAttributes(t, true)
	table.insert(t.Connections, model.AttributeChanged:Connect(function()
		if tracked[model] == t then
			readAttributes(t, false)
		end
	end))
end

local function unwatch(folder: Instance)
	local connections = watched[folder]
	if not connections then
		return
	end
	watched[folder] = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	for model, t in tracked do
		if t.Model.Parent == folder or t.Model.Parent == nil then
			untrack(model)
		end
	end
end

local function watch(folder: Instance, diner: Instance, kit: Instance?)
	if watched[folder] then
		return
	end
	local connections: { RBXScriptConnection } = {}
	watched[folder] = connections
	for _, child in folder:GetChildren() do
		track(child, diner, kit)
	end
	table.insert(connections, folder.ChildAdded:Connect(function(child)
		track(child, diner, kit)
	end))
	table.insert(connections, folder.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			untrack(child)
		end
	end))
	table.insert(connections, folder.AncestryChanged:Connect(function()
		if not folder:IsDescendantOf(Workspace) then
			unwatch(folder)
		end
	end))
end

-- Finds every diner's patty folder (they come and go with owners).
local function scan()
	local world = Workspace:FindFirstChild("World")
	local diners = world and world:FindFirstChild("Diners")
	if not diners then
		return
	end
	for _, diner in diners:GetChildren() do
		local live = diner:FindFirstChild("Live")
		local grill = live and live:FindFirstChild("Grill")
		local patties = grill and grill:FindFirstChild("Patties")
		if patties and not watched[patties] then
			watch(patties, diner, grill and grill:FindFirstChild("Kit"))
		end
	end
	for folder in watched do
		if not folder:IsDescendantOf(Workspace) then
			unwatch(folder)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Actions (your own grill)

local function ownedSlots(): number
	local grill = myGrillFolder()
	local fromServer = grill and num(grill:GetAttribute("Slots"))
	return fromServer or State.grillSlots()
end

local function traySlots(): number
	local grill = myGrillFolder()
	return (grill and num(grill:GetAttribute("TraySlots"))) or G.TraySlots
end

local function pattyAt(slot: number?, tray: number?): Tracked?
	for _, t in tracked do
		if isMine(t) and t.Trashed == nil then
			if slot and t.Slot == slot and t.RemovedAt == nil then
				return t
			elseif tray and t.Tray == tray then
				return t
			end
		end
	end
	return nil
end

local function trayCount(): number
	local count = 0
	for _, t in tracked do
		if isMine(t) and t.Trashed == nil and (t.Tray ~= nil or t.PendingRemove ~= nil) then
			count += 1
		end
	end
	return count
end

local function unlocked(kind: string): boolean
	return State.unlocked()[kind] == true
end

local function setHand(next: Hand?)
	hand = next
	nextHint = 0
end

local function takePatty(kind: string)
	if not unlocked(kind) then
		local item = Menu.get(kind)
		say(string.format("🔒 %s unlocks at rank %d.", itemName(kind), if item then item.Rank else 1))
		return
	end
	if hand and hand.Tool == "Patty" and hand.Kind == kind then
		setHand(nil)
	else
		setHand({ Tool = "Patty", Kind = kind })
	end
end

local function place(slot: number, kind: string)
	if slot > ownedSlots() or pattyAt(slot, nil) then
		return
	end
	local sentAt = placing[slot]
	if sentAt and os.clock() - sentAt < 1 then
		return
	end
	placing[slot] = os.clock()
	grillRemote:FireServer("Place", { Slot = slot, Kind = kind, Ticket = StationUI.selected("Grill"), At = StationUI.now() })
	-- The patty in hand drops onto the spot; the real one appears in its place.
	local marker = markerIn(myKit(), "Slot" .. slot)
	if marker then
		local item = Menu.get(kind)
		local to = spotOf(marker) * CFrame.new(0, LIFT + (if item then item.Height else 0.35) / 2, 0)
		ghostDrop = { From = ghostPose or to + Vector3.new(0, 0.7, 0), To = to, Start = os.clock() }
	end
end

local function flip(t: Tracked)
	if not onGrill(t) or not t.Slot then
		return
	end
	local at = StationUI.now()
	local flips = effectiveFlips(t)
	local last = flips[#flips] or t.PlacedAt
	if at < last + MIN_FLIP_GAP * (if #flips == 0 then 0.4 else 1) then
		return
	end
	local preDown = sidesBefore(t, flips, at)
	table.insert(t.Pending, { At = at, Sent = os.clock() })
	startFlip(t, preDown)
	grillRemote:FireServer("Flip", { Slot = t.Slot, At = at })
end

local function season(t: Tracked)
	if not onGrill(t) or not t.Slot then
		return
	end
	if t.Seasoned or t.PendingSeason then
		say("That one is seasoned already.")
		return
	end
	local at = StationUI.now()
	if at - t.PlacedAt > G.SeasonWindow then
		say(string.format("Too late to season that one: only in its first %d seconds on the grill.", G.SeasonWindow))
		return
	end
	local _, _, down = Cooking.pattySides(cookOf(t), at)
	t.PendingSeason = os.clock()
	t.PendingSide = if down == "A" then "B" else "A"
	grillRemote:FireServer("Season", { Slot = t.Slot, At = at })
	local fx = t.Fx
	if fx then
		fx.Sizzle:Emit(20)
	end
	local body = t.Body
	if body then
		pop(body.Position + Vector3.new(0, 0.9, 0), "🧂 +5", C.White, 20)
	end
end

takeOff = function(t: Tracked)
	if not onGrill(t) or not t.Slot then
		return
	end
	if trayCount() >= traySlots() then
		say("The warming tray is full: build a burger to free a spot.")
		return
	end
	t.PendingRemove = StationUI.now()
	t.PendingRemoveSent = os.clock()
	dropMeter(t)
	grillRemote:FireServer("Remove", { Slot = t.Slot, At = t.PendingRemove })
end

local function trash(t: Tracked)
	if t.Trashed then
		return
	end
	local data = if t.Slot and t.RemovedAt == nil then { Slot = t.Slot } elseif t.Tray then { Tray = t.Tray } else nil
	if not data then
		return
	end
	t.Trashed = os.clock()
	for _, part in t.Parts do
		part.LocalTransparencyModifier = 1
	end
	dropMeter(t)
	dropTag(t)
	grillRemote:FireServer("Trash", data)
	local body = t.Body
	if body then
		pop(body.Position + Vector3.new(0, 0.8, 0), "🗑️", C.White, 22)
	end
end

local function clickPatty(t: Tracked)
	if hand and hand.Tool == "Trash" then
		trash(t)
	elseif t.Tray or t.RemovedAt or t.PendingRemove then
		say("Patties on the warming tray go on burgers at the Build station.")
	elseif hand and hand.Tool == "Shaker" then
		season(t)
	else
		flip(t)
	end
end

-- What a 3D part under the pointer is, on your own grill.
local function classify(part: BasePart?): Hit
	if not part then
		return { Kind = "None" }
	end
	local grill = myGrillFolder()
	if not grill or not part:IsDescendantOf(grill) then
		return { Kind = "None" }
	end
	local node: Instance? = part
	while node and node.Parent ~= nil do
		if node:IsA("Model") and tracked[node] then
			return { Kind = "Patty", Patty = tracked[node] }
		end
		if node.Parent == grill then
			break
		end
		node = node.Parent
	end
	local slot = num(part:GetAttribute("Slot"))
	if slot then
		local patty = pattyAt(slot, nil)
		return if patty then { Kind = "Patty", Patty = patty, Slot = slot } else { Kind = "Slot", Slot = slot }
	end
	local tray = num(part:GetAttribute("Tray"))
	if tray then
		local patty = pattyAt(nil, tray)
		return if patty then { Kind = "Patty", Patty = patty, Tray = tray } else { Kind = "Tray", Tray = tray }
	end
	local link = part:FindFirstChild("Target")
	local value = if link and link:IsA("ObjectValue") then link.Value else nil
	local target = if value and value:IsA("BasePart") then value else nil
	local bin = part:GetAttribute("Bin")
	if typeof(bin) == "string" then
		return { Kind = "Bin", Bin = bin, Target = target }
	end
	if part:GetAttribute("Tool") == "Shaker" then
		return { Kind = "Shaker", Target = target }
	end
	return { Kind = "None" }
end

local function click(hit: Hit)
	if hit.Kind == "Bin" and hit.Bin then
		takePatty(hit.Bin)
	elseif hit.Kind == "Shaker" then
		setHand(if hand and hand.Tool == "Shaker" then nil else { Tool = "Shaker" })
	elseif hit.Kind == "Patty" and hit.Patty then
		clickPatty(hit.Patty)
	elseif hit.Kind == "Slot" and hit.Slot then
		if hand and hand.Tool == "Patty" and hand.Kind then
			place(hit.Slot, hand.Kind)
		else
			say("Take a raw patty from the cooler first (click a bin, or a patty button on the right).")
		end
	elseif hit.Kind == "Tray" then
		say("Patties you take off the grill slide onto the warming tray.")
	elseif hand then
		setHand(nil)
	end
end

local function onInput(phase: StationUI.Phase, part: BasePart?, _position: Vector3?, source: "Pointer" | "Key")
	if phase ~= "Down" then
		return
	end
	if source == "Key" then
		-- Space: take off the patty you're pointing at.
		local hit = classify((StationUI.pointer()))
		local t = hit.Patty
		if t and onGrill(t) then
			takeOff(t)
		end
		return
	end
	click(classify(part))
end

-------------------------------------------------------------------------------------------------
-- The panel

local function makePanel()
	panel = StationUI.panel("Grill")
	panel.Size = UDim2.fromOffset(300, 334)
	local pad = 12
	Kit.label(panel, "🔥 Grill", {
		Position = UDim2.fromOffset(pad, 8),
		Size = UDim2.fromOffset(140, 28),
		Font = F.Title,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local count = Kit.label(panel, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -pad, 0, 12),
		Size = UDim2.fromOffset(150, 20),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local card = Kit.frame(panel, {
		Position = UDim2.fromOffset(pad, 42),
		Size = UDim2.new(1, -2 * pad, 0, 86),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Parchment,
	})
	Kit.corner(card, 10)
	local ticketTitle = Kit.label(card, "", {
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 18),
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local ticketLine = Kit.label(card, "", {
		Position = UDim2.fromOffset(10, 21),
		Size = UDim2.new(1, -20, 0, 22),
		Font = F.Hand,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local scaleBar = Kit.frame(card, {
		Position = UDim2.fromOffset(10, 48),
		Size = UDim2.new(1, -20, 0, 12),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.White,
	})
	Kit.corner(scaleBar, 5)
	local gradient = Instance.new("UIGradient")
	gradient.Parent = scaleBar
	local zone = Kit.frame(scaleBar, {
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	Kit.stroke(zone, C.Gold, 2)
	Kit.corner(zone, 4)
	local mark = Kit.frame(scaleBar, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 3, 1, 8),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		ZIndex = 3,
	})
	for _, doneness in Menu.Doneness do
		local x = Cooking.target(doneness) / G.Burnt
		Kit.frame(scaleBar, {
			Position = UDim2.new(x, -1, 0, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundTransparency = 0.3,
			BackgroundColor3 = C.White,
			ZIndex = 2,
		})
		Kit.label(scaleBar, doneness, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(x, 0, 1, 2),
			Size = UDim2.fromOffset(50, 14),
			Font = F.Light,
			TextSize = 11,
			TextColor3 = C.Muted,
		})
	end

	local handLabel = Kit.label(panel, "", {
		Position = UDim2.fromOffset(pad, 134),
		Size = UDim2.new(1, -2 * pad, 0, 22),
		Font = F.Body,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local tools = Kit.frame(panel, { Position = UDim2.fromOffset(pad, 160), Size = UDim2.new(1, -2 * pad, 0, 40) })
	Kit.list(tools, Enum.FillDirection.Horizontal, 7)
	local kindButtons: { [string]: TextButton } = {}
	for order, item in Menu.inCategory("Patty") do
		local button = Kit.button(tools, item.Emoji, {
			Size = UDim2.fromOffset(40, 40),
			TextSize = 22,
			Font = F.Body,
			LayoutOrder = order,
			BackgroundColor3 = item.Color:Lerp(C.Cream, 0.55),
		}, function()
			takePatty(item.Id)
		end, "secondary")
		button.MouseEnter:Connect(function()
			if atGrill then
				say(if unlocked(item.Id) then "Take a raw " .. item.Name .. "." else string.format("🔒 %s unlocks at rank %d.", item.Name, item.Rank))
			end
		end)
		kindButtons[item.Id] = button
	end
	local shaker = Kit.button(tools, "🧂", { Size = UDim2.fromOffset(40, 40), TextSize = 22, Font = F.Body, LayoutOrder = 20 }, function()
		setHand(if hand and hand.Tool == "Shaker" then nil else { Tool = "Shaker" })
	end, "secondary")
	local trashButton = Kit.button(tools, "🗑️", { Size = UDim2.fromOffset(40, 40), TextSize = 20, Font = F.Body, LayoutOrder = 21 }, function()
		setHand(if hand and hand.Tool == "Trash" then nil else { Tool = "Trash" })
	end, "secondary")

	local rowsFrame = Kit.frame(panel, { Position = UDim2.fromOffset(pad, 208), Size = UDim2.new(1, -2 * pad, 0, 100) })
	Kit.list(rowsFrame, Enum.FillDirection.Vertical, 3)
	local trayLabel = Kit.label(panel, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, pad, 1, -8),
		Size = UDim2.new(1, -2 * pad, 0, 18),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	ui = {
		Count = count,
		TicketTitle = ticketTitle,
		TicketLine = ticketLine,
		Gradient = gradient,
		TargetZone = zone,
		TargetMark = mark,
		Hand = handLabel,
		KindButtons = kindButtons,
		Shaker = shaker,
		Trash = trashButton,
		Rows = rowsFrame,
		Tray = trayLabel,
	}
end

local function rowBar(parent: Frame, x: number): (Frame, Frame)
	local back = Kit.frame(parent, {
		Position = UDim2.fromOffset(x, 5),
		Size = UDim2.fromOffset(70, 10),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Linen,
	})
	Kit.corner(back, 4)
	local fill = Kit.frame(back, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0 })
	Kit.corner(fill, 4)
	return back, fill
end

-- One row per grill slot you own (more after a grill upgrade).
local function buildRows(count: number)
	if count == rowCount then
		return
	end
	rowCount = count
	for _, row in rows do
		row.Frame:Destroy()
	end
	table.clear(rows)
	for slot = 1, count do
		local frame = Kit.frame(ui.Rows, { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = slot })
		Kit.label(frame, tostring(slot), {
			Size = UDim2.fromOffset(14, 20),
			Font = F.Bold,
			TextSize = 12,
			TextColor3 = C.Muted,
		})
		local emoji = Kit.label(frame, "", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(20, 20), TextSize = 14 })
		local a, aFill = rowBar(frame, 40)
		local b, bFill = rowBar(frame, 114)
		local status = Kit.label(frame, "", {
			Position = UDim2.fromOffset(190, 0),
			Size = UDim2.new(1, -190, 1, 0),
			Font = F.Bold,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		rows[slot] = { Frame = frame, Emoji = emoji, A = a, AFill = aFill, B = b, BFill = bFill, Status = status }
	end
	panel.Size = UDim2.fromOffset(300, 238 + count * 23)
	ui.Rows.Size = UDim2.new(1, -24, 0, count * 23)
end

local function updatePanel(now: number)
	if not ui then
		return
	end
	buildRows(ownedSlots())
	-- The picked ticket.
	local ticket = State.ticket(StationUI.selected("Grill"))
	local kind = "beef"
	local target: string? = nil
	if ticket then
		local burger = ticket.Order.Burger
		kind = burger.Patty
		target = burger.Doneness
		ui.TicketTitle.Text = string.format("#%d  %s", ticket.Id, ticket.Name)
		ui.TicketLine.Text = string.format("%s%s · %s", if burger.Count > 1 then burger.Count .. " × " else "", itemName(burger.Patty), burger.Doneness)
	else
		ui.TicketTitle.Text = "No ticket picked"
		ui.TicketLine.Text = "Pick a ticket along the top"
	end
	if ui.Gradient:GetAttribute("Kind") ~= kind then
		ui.Gradient:SetAttribute("Kind", kind)
		local keys = {}
		for index = 0, 10 do
			local x = index / 10
			table.insert(keys, ColorSequenceKeypoint.new(x, Cooking.pattyColor(kind, x * G.Burnt)))
		end
		ui.Gradient.Color = ColorSequence.new(keys)
	end
	ui.TargetZone.Visible = target ~= nil
	ui.TargetMark.Visible = target ~= nil
	if target then
		local goal = Cooking.target(target)
		local band = bandOf(kind)
		ui.TargetZone.Position = UDim2.fromScale((goal - band) / G.Burnt, 0)
		ui.TargetZone.Size = UDim2.fromScale(2 * band / G.Burnt, 1)
		ui.TargetMark.Position = UDim2.fromScale(goal / G.Burnt, 0.5)
	end

	-- In hand.
	local current = hand
	if not current then
		ui.Hand.Text = "🙌 Hands free"
	elseif current.Tool == "Patty" and current.Kind then
		ui.Hand.Text = string.format("In hand: %s %s", itemEmoji(current.Kind), itemName(current.Kind))
	elseif current.Tool == "Shaker" then
		ui.Hand.Text = "In hand: 🧂 Seasoning"
	else
		ui.Hand.Text = "In hand: 🗑️ Trash: click a patty"
	end
	local owned = State.unlocked()
	for id, button in ui.KindButtons do
		local open = owned[id] == true
		local item = Menu.get(id)
		button.Text = if open then (if item then item.Emoji else "?") else "🔒"
		button.BackgroundTransparency = if open then 0 else 0.5
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke then
			local picked = current ~= nil and current.Tool == "Patty" and current.Kind == id
			stroke.Color = if picked then C.Gold else C.Linen
			stroke.Thickness = if picked then 3 else 2
		end
	end
	Kit.restyle(ui.Shaker, if current and current.Tool == "Shaker" then "primary" else "secondary")
	Kit.restyle(ui.Trash, if current and current.Tool == "Trash" then "danger" else "secondary")

	-- The grill, slot by slot.
	local onIt = 0
	for slot, row in rows do
		local t = pattyAt(slot, nil)
		if t and onGrill(t) then
			onIt += 1
			local a, b, down = Cooking.pattySides(cookOf(t), now)
			local word, color = statusOf(t, a, b, down)
			row.Emoji.Text = itemEmoji(t.Kind)
			row.AFill.Size = UDim2.fromScale(math.clamp(a / G.Burnt, 0, 1), 1)
			row.AFill.BackgroundColor3 = Cooking.pattyColor(t.Kind, a)
			row.BFill.Size = UDim2.fromScale(math.clamp(b / G.Burnt, 0, 1), 1)
			row.BFill.BackgroundColor3 = Cooking.pattyColor(t.Kind, b)
			row.A.BackgroundColor3 = if down == "A" then Color3.fromRGB(250, 196, 150) else C.Linen
			row.B.BackgroundColor3 = if down == "B" then Color3.fromRGB(250, 196, 150) else C.Linen
			row.Status.Text = word
			row.Status.TextColor3 = color
		else
			row.Emoji.Text = ""
			row.AFill.Size = UDim2.fromScale(0, 1)
			row.BFill.Size = UDim2.fromScale(0, 1)
			row.A.BackgroundColor3 = C.Linen
			row.B.BackgroundColor3 = C.Linen
			row.Status.Text = "empty"
			row.Status.TextColor3 = C.Linen
		end
	end
	local onTray, cooling = 0, 0
	local lamp = State.owns("heat_lamp")
	for _, t in tracked do
		if isMine(t) and t.Tray and t.Trashed == nil then
			onTray += 1
			if not lamp and t.Since and now - t.Since > G.TrayGrace then
				cooling += 1
			end
		end
	end
	ui.Count.Text = string.format("%d/%d on the grill", onIt, ownedSlots())
	ui.Tray.Text = string.format("Warming tray: %d of %d%s%s", onTray, traySlots(), if cooling > 0 then string.format(" · %d cooling", cooling) else "", if lamp then " · 💡" else "")
	ui.Tray.TextColor3 = if cooling > 0 then C.Berry else C.Muted
end

-------------------------------------------------------------------------------------------------
-- Hints, hover and the hand

local function hintText(now: number): string
	if sayText and os.clock() < sayUntil then
		return sayText
	end
	local current = hand
	if current and current.Tool == "Patty" and current.Kind then
		return string.format("Click an empty spot on the grill to lay the %s down.", itemName(current.Kind))
	elseif current and current.Tool == "Shaker" then
		return string.format("Click a patty in its first %d seconds on the grill to season it (+%d).", G.SeasonWindow, G.SeasonBonus)
	elseif current and current.Tool == "Trash" then
		return "Click a patty to throw it away (or the 🗑️ again to stop)."
	end
	local hoveredPatty = hovered.Patty
	if hoveredPatty and onGrill(hoveredPatty) then
		local a, b, down = Cooking.pattySides(cookOf(hoveredPatty), now)
		local word = statusOf(hoveredPatty, a, b, down)
		if word == "Take off!" then
			return "Both sides are done: press Space or Take off to plate it!"
		end
		return word .. "  ·  Click to flip, Space to take it off."
	end
	local best: Tracked? = nil
	local bestRank, bestWord = 1, ""
	for _, t in tracked do
		if isMine(t) and onGrill(t) then
			local a, b, down = Cooking.pattySides(cookOf(t), now)
			local word, _, rank = statusOf(t, a, b, down)
			if rank > bestRank then
				best, bestRank, bestWord = t, rank, word
			end
		end
	end
	if best and best.Slot then
		if bestWord == "Burnt!" then
			return string.format("The patty on spot %d is burnt: throw it away with the 🗑️.", best.Slot)
		elseif bestWord == "Take off!" then
			return string.format("Spot %d is done on both sides: take it off!", best.Slot)
		end
		return string.format("Spot %d: flip it now!", best.Slot)
	end
	for _, t in tracked do
		if isMine(t) and onGrill(t) then
			return "Flip each patty when the 🔥 side reaches the mark, then take it off."
		end
	end
	return "Click a cooler bin (or a patty button on the right) to take a raw patty."
end

local function updateHover()
	local part = StationUI.pointer()
	hovered = classify(part)
	local adornee: Instance? = nil
	if hovered.Patty and hovered.Patty.Trashed == nil then
		adornee = hovered.Patty.Model
	elseif hovered.Target then
		adornee = hovered.Target
	end
	if highlight.Adornee ~= adornee then
		highlight.Adornee = adornee
	end
	highlight.Enabled = adornee ~= nil
end

local function showMarkers(visible: boolean)
	local kit = myKit()
	if not kit then
		return
	end
	local holding = visible and hand ~= nil and hand.Tool == "Patty"
	for _, child in kit:GetChildren() do
		if child:IsA("BasePart") then
			local slot = num(child:GetAttribute("Slot"))
			local transparency = 1
			if slot and holding and not pattyAt(slot, nil) then
				transparency = if hovered.Slot == slot and hovered.Kind == "Slot" then 0.45 else 0.78
			end
			if child.Transparency ~= transparency then
				child.Transparency = transparency
			end
		end
	end
end

local function updateGhost(dt: number)
	local drop = ghostDrop
	if drop then
		-- A quick drop onto the spot, held there until the real patty shows up.
		local since = os.clock() - drop.Start
		if since < 0.3 then
			ghost.CFrame = drop.From:Lerp(drop.To, smooth(since / 0.09)) * ROT_UP
			ghost.Transparency = 0.12
			return
		end
		ghostDrop = nil
		ghostPose = nil
	end
	local current = hand
	local show = atGrill and current ~= nil and current.Tool == "Patty" and current.Kind ~= nil
	if not show or not current or not current.Kind then
		ghost.Transparency = 1
		ghostPose = nil
		return
	end
	local kind = current.Kind :: string
	local item = Menu.get(kind)
	local width = math.min(if item then item.Width else 2.2, 2.4)
	local height = if item then item.Height else 0.35
	if ghost.Size.Y ~= width or ghost.Size.X ~= height then
		ghost.Size = Vector3.new(height, width, width)
	end
	ghost.Color = Cooking.pattyColor(kind, 0)
	local goal: CFrame? = nil
	if hovered.Kind == "Slot" and hovered.Slot then
		local marker = markerIn(myKit(), "Slot" .. hovered.Slot)
		if marker then
			goal = spotOf(marker) * CFrame.new(0, LIFT + height / 2 + 0.7, 0)
		end
	end
	if not goal then
		local _, position = StationUI.pointer()
		if position then
			goal = CFrame.new(position + Vector3.new(0, 0.7, 0))
		end
	end
	if not goal then
		ghost.Transparency = 1
		return
	end
	local pose: CFrame = ghostPose or goal
	pose = pose:Lerp(goal, 1 - math.exp(-dt * 22))
	ghostPose = pose
	ghost.CFrame = pose * ROT_UP
	ghost.Transparency = 0.2
end

local function updateBadge()
	local current = hand
	local show = atGrill and current ~= nil and UserInputService.MouseEnabled
	badge.Visible = show
	if show and current then
		badge.Text = if current.Tool == "Patty" and current.Kind then itemEmoji(current.Kind) elseif current.Tool == "Shaker" then "🧂" else "🗑️"
		local mouse = UserInputService:GetMouseLocation()
		badge.Position = UDim2.fromOffset(mouse.X + 14, mouse.Y + 8)
	end
end

-------------------------------------------------------------------------------------------------
-- Every frame

local function updatePatty(t: Tracked, now: number, clock: number, cameraAt: Vector3, mine: boolean)
	-- Guesses the server never confirmed are dropped.
	for index = #t.Pending, 1, -1 do
		if clock - t.Pending[index].Sent > PENDING_TIMEOUT then
			table.remove(t.Pending, index)
		end
	end
	if t.PendingRemove and clock - t.PendingRemoveSent > PENDING_TIMEOUT then
		t.PendingRemove = nil
	end
	if t.PendingSeason and clock - t.PendingSeason > PENDING_TIMEOUT then
		t.PendingSeason = nil
		t.PendingSide = nil
	end
	if t.Trashed and clock - t.Trashed > PENDING_TIMEOUT then
		t.Trashed = nil
		for _, part in t.Parts do
			part.LocalTransparencyModifier = 0
		end
	end

	if (not t.Body or #t.Parts < PATTY_PARTS) and clock - (t.Cache.Resolved or 0) > 1 then
		resolveParts(t)
		t.Cache.Resolved = clock
	end
	local a, b, down = Cooking.pattySides(cookOf(t), now)
	local visualDown = down
	local anim = t.Anim
	if anim then
		local alpha = (clock - anim.Start) / anim.Duration
		if alpha >= 1 then
			t.Anim = nil
			pivot(t, t.RestPose)
		elseif anim.Kind == "Flip" then
			visualDown = anim.PreDown or down
			local rest = t.RestPose
			local lift = 1.1 * math.sin(math.pi * alpha)
			local turn = CFrame.fromAxisAngle(anim.Axis, math.pi * smooth(alpha))
			pivot(t, CFrame.new(rest.Position + Vector3.new(0, lift, 0)) * turn * rest.Rotation)
		else
			local from = anim.From or t.RestPose
			local eased = smooth(alpha)
			local pose = from:Lerp(t.RestPose, eased)
			pivot(t, pose + Vector3.new(0, 0.9 * math.sin(math.pi * alpha), 0))
		end
	end
	paint(t, a, b, visualDown)

	local body = t.Body
	local near = body ~= nil and (body.Position - cameraAt).Magnitude < EFFECT_RANGE and t.Trashed == nil
	updateEffects(t, a, b, down, now, near)
	if not mine then
		return
	end

	local target = targetOf(t)
	-- Meters on the grill, tags on the tray (only while you work the grill).
	if atGrill and onGrill(t) then
		local meter = t.Meter or makeMeter(t)
		t.Meter = meter
		if meter then
			drawBar(meter.A, t.Kind, a, down == "A", target, clock)
			drawBar(meter.B, t.Kind, b, down == "B", target, clock)
		end
	else
		dropMeter(t)
	end
	if atGrill and t.Tray and t.Trashed == nil then
		local tag = t.Tag or makeTag(t)
		t.Tag = tag
		if tag then
			local score = t.Score
			tag.Text.Text = string.format("%s %s%s", itemEmoji(t.Kind), t.Doneness or "", if score then " · " .. score else "")
			tag.Text.TextColor3 = if score then Theme.scoreColor(score) else C.White
			local lamp = State.owns("heat_lamp")
			local left = if lamp then 1 else 1 - math.clamp((now - (t.Since or now)) / G.TrayGrace, 0, 1)
			tag.Warm.Size = UDim2.fromScale(if left > 0 then left else 1, 1)
			tag.Warm.BackgroundColor3 = if lamp then C.Gold elseif left > 0 then C.Gold:Lerp(C.Sky, 1 - left) else C.Berry
		end
	else
		dropTag(t)
	end

	-- The chime, and warnings while you're away.
	if onGrill(t) then
		local d = if down == "A" then a else b
		if target and d >= Cooking.target(target) and not t.Chimed[down] and State.owns("grill_chime") then
			t.Chimed[down] = true
			local u = if down == "A" then b else a
			local ready = u >= Cooking.target(target) - bandOf(t.Kind)
			if atGrill and body then
				pop(body.Position + Vector3.new(0, 1.2, 0), "🔔", C.Gold, 26, if ready then "Take off!" else "Flip!")
			elseif not atGrill then
				Toasts.show(string.format("🔔 Grill: the patty on spot %d is ready to %s.", t.Slot or 0, if ready then "come off" else "flip"), "info")
			end
		end
		if not atGrill and not t.Warned and math.max(a, b) >= G.Burnt - 0.05 then
			t.Warned = true
			Toasts.show("🔥 A patty is burning on the grill!", "bad")
		end
	end
end

local function onRender(dt: number)
	myDiner = State.diner()
	local now = StationUI.now()
	local clock = os.clock()
	local camera = Workspace.CurrentCamera
	local cameraAt = if camera then camera.CFrame.Position else Vector3.zero
	if atGrill then
		updateHover()
	end
	for _, t in tracked do
		if t.Model.Parent then
			updatePatty(t, now, clock, cameraAt, t.Diner == myDiner and myDiner ~= nil)
		end
	end
	if atGrill then
		showMarkers(true)
		updateGhost(dt)
		updateBadge()
		if clock >= nextPanel then
			nextPanel = clock + 1 / 15
			updatePanel(now)
		end
		if clock >= nextHint then
			nextHint = clock + 0.2
			StationUI.hint(hintText(now))
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Feedback from the server

local function verdict(data: { [string]: any }): string
	local a, b = num(data.A) or 0, num(data.B) or 0
	local target = if typeof(data.Target) == "string" then data.Target else "Medium"
	local goal = Cooking.target(target)
	local band = bandOf(if typeof(data.Kind) == "string" then data.Kind else "beef")
	if math.max(a, b) >= G.Burnt then
		return "Burnt!"
	elseif math.abs(a - b) > 2.5 * band and math.min(a, b) < goal - band then
		return "Uneven"
	elseif (a + b) / 2 < goal then
		return "Underdone"
	end
	return "Overdone"
end

local function onFx(station: any, event: any, data: any)
	if station ~= "Grill" or typeof(data) ~= "table" then
		return
	end
	if event == "Say" and typeof(data.Text) == "string" then
		say(data.Text)
	elseif event == "Removed" then
		local score = num(data.Score) or 0
		local spot = markerIn(myKit(), "Tray" .. tostring(data.Tray))
		local at = if spot then spot.Position + Vector3.new(0, 1.4, 0) else nil
		if not at then
			return
		end
		local target = if typeof(data.Target) == "string" then data.Target else ""
		if score >= 95 then
			pop(at, "★ PERFECT ★", C.Gold, 30, string.format("%s · %d", target, score), F.Bold)
		elseif score >= 85 then
			pop(at, "Great!", C.Olive, 26, string.format("%s · %d", target, score))
		elseif score >= 65 then
			pop(at, "Good", Theme.scoreColor(score), 24, string.format("%s · %d", target, score))
		else
			pop(at, verdict(data), Theme.scoreColor(score), 24, string.format("%s · %d", target, score))
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Coming and going

local function onStation(station: string?)
	local now = station == "Grill"
	if now == atGrill then
		return
	end
	atGrill = now
	if not atGrill then
		setHand(nil)
		highlight.Adornee = nil
		highlight.Enabled = false
		ghost.Transparency = 1
		ghostPose = nil
		ghostDrop = nil
		badge.Visible = false
		showMarkers(false)
		for _, t in tracked do
			dropMeter(t)
			dropTag(t)
		end
	else
		for _, t in tracked do
			t.Warned = false
		end
		scan()
	end
end

function GrillController.init()
	grillRemote = Remotes.get("Grill")
	playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	highlight = Instance.new("Highlight")
	highlight.Name = "GrillHover"
	highlight.FillColor = C.Gold
	highlight.FillTransparency = 0.82
	highlight.OutlineColor = Color3.fromRGB(255, 236, 160)
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace
	ghost = Instance.new("Part")
	ghost.Name = "PattyInHand"
	ghost.Shape = Enum.PartType.Cylinder
	ghost.Size = Vector3.new(0.35, 2.2, 2.2)
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.CastShadow = true
	ghost.Material = Enum.Material.SmoothPlastic
	ghost.Transparency = 1
	ghost.Parent = Workspace
	badgeGui = Kit.screen("GrillCursor", 8)
	badge = Kit.label(badgeGui, "", { Size = UDim2.fromOffset(34, 34), TextSize = 26, Visible = false, ZIndex = 5 })
end

function GrillController.start()
	makePanel()
	StationUI.onInput("Grill", onInput)
	StationUI.Changed:Connect(onStation)
	Remotes.get("StationFx").OnClientEvent:Connect(onFx)
	RunService.RenderStepped:Connect(onRender)
	task.spawn(function()
		while true do
			local ok, err = pcall(scan)
			if not ok then
				warn("[GrillController] " .. tostring(err))
			end
			task.wait(if atGrill then 0.5 else 1.5)
		end
	end)
	onStation(StationUI.current())
end

return GrillController
