--!strict
-- The fryer station on the client (docs/DESIGN.md, "Fryer"). Two jobs:
--
-- 1. Every diner's fryer is drawn here from what Systems/Fryer puts in Live.Fryer (attributes only): the
--    baskets swing down into the oil and back up (the server never moves them), the fries in them go from
--    pale to golden to burnt with Shared.Cooking, the oil bubbles and steams while a basket is down (smoke
--    when it burns), a lifted basket tips its fries into the hopper, salt whitens the pile, and the carton
--    fills up to its line (and spills past it) as the scoop is held. Everyone sees the same frying.
--
-- 2. While you work your own fryer (StationUI): click a bag of fries (or a fries button on the panel), then
--    an empty basket to load it; click the basket to drop it into the oil and again to lift it at golden (it
--    tips into the hopper by itself when that's free; otherwise click the basket or the hopper later); hold
--    the salt shaker to salt; pick a carton size; hold the hopper to scoop fries into the carton up to the
--    line; click the carton (or Box on the panel) to box it for the picked ticket. Space works like a click
--    or hold where you point. Meters over each basket, the hopper and the carton show the cook, the salt and
--    the fill against what the picked ticket wants; with the Fryer Timer a basket pops when it turns golden.
--    Timing actions send At = StationUI.now() and show at once.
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
local Scoring = require(Shared.Scoring)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local State = require(script.Parent.Parent.State)
local StationUI = require(script.Parent.StationUI)
local Toasts = require(script.Parent.Toasts)

local FryerController = {}

local C = Theme.Colors
local F = Theme.Fonts
local FR = StationsConfig.Fryer
local SALT_TARGETS = (FR.SaltTargets :: any) :: { [string]: number }
local SIZE_NAMES = (Menu.SizeNames :: any) :: { [string]: string }
local LocalPlayer = Players.LocalPlayer

-- Geometry shared with Systems/Fryer (keep them the same).
local CARTON: { [string]: Vector3 } = {
	S = Vector3.new(0.8, 0.9, 0.55),
	M = Vector3.new(0.95, 1.1, 0.65),
	L = Vector3.new(1.1, 1.3, 0.75),
}
local WALL = 0.05
local FLOOR = 0.06
local LINE = 0.82
local FILL_BOX = Vector3.new(1.5, 1.6, 1.2)
local MAX_HOLD = 6

local MOVE_TIME = 0.35 -- seconds for a basket to go down or up
local TIP_TIME = 0.55
local PILE_FLY = 0.35
local PENDING_TIMEOUT = 1.5
local EFFECT_RANGE = 140
local SALT_MAX = 2.6 -- the salt meter's right end
local FILL_MAX = 1.3 -- the fill meter's top
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local DARK = Color3.fromRGB(46, 36, 32)
local SIZES = { "S", "M", "L" }

type Press = Cooking.Press
type Hold = { Start: number, Stop: number?, Sent: number }
type Hand = { Tool: string, Kind: string? } -- "Bag" (Kind) or "Trash"
type Hit = { Kind: string, Basket: number?, Bag: string?, Size: string?, Target: Instance? }

type Fx = { Attachment: Attachment, Bubbles: ParticleEmitter, Steam: ParticleEmitter, Smoke: ParticleEmitter, Shade: number }
type MiniMeter = { Gui: BillboardGui, Status: TextLabel, Back: Frame, Fill: Frame, Zone: Frame, Center: Frame }

type BasketView = {
	Index: number,
	Up: BasePart,
	Down: BasePart,
	UpCF: CFrame,
	DownCF: CFrame,
	Hit: BasePart?,
	World: Model?, -- the world's basket model we move
	Offset: CFrame, -- its pivot relative to Up
	Alpha: number, -- 0 hanging up .. 1 in the oil
	Placed: boolean, -- false: put everything where Alpha says on the next frame
	TipStart: number?,
	TipAxis: Vector3,
	Fries: Model?,
	Bits: { BasePart },
	Color: Color3?,
	WasDown: boolean,
	Beeped: boolean,
	Warned: boolean,
	PredictDrop: number?,
	PredictLift: number?,
	PredictSent: number,
	Hidden: number?, -- os.clock() a trash was sent
	Fx: Fx?,
	Meter: MiniMeter?,
}

type CartonDraw = {
	Model: Model,
	Folder: Folder,
	Body: Part,
	Heap: { Part },
	Spill: { Part },
	Size: string,
	Spot: CFrame,
	Level: number,
	Color: Color3?,
}

type View = {
	Diner: Instance,
	Folder: Instance,
	Kit: Instance,
	Food: Instance,
	Baskets: { [number]: BasketView },
	Pile: Model?,
	PileBits: { BasePart },
	PileBase: Color3?,
	PileTint: number,
	PileTip: { Start: number, From: CFrame, To: CFrame }?,
	PileHidden: number?,
	Carton: CartonDraw?,
	CartonHidden: number?,
	Connections: { RBXScriptConnection },
}

local fryerRemote: RemoteEvent
local views: { [Instance]: View } = {} -- Live.Fryer folder -> its view
local myDiner: Instance? = nil
local atFryer = false
local hand: Hand? = nil
local hovered: Hit = { Kind = "None" }
local holding: string? = nil -- "Salt" or "Fill" while you hold one
local saltHold: Hold? = nil
local fillHold: Hold? = nil
local sayText: string? = nil
local sayUntil = 0
local nextHint = 0
local nextPanel = 0
local loadSent: { [number]: number } = {} -- basket -> os.clock() a Load was sent

local playerGui: PlayerGui
local highlight: Highlight
local badgeGui: ScreenGui
local badge: TextLabel
local saltMeter: MiniMeter? = nil
local fillMeter: MiniMeter? = nil
local saltFx: { Attachment: Attachment, Emitter: ParticleEmitter }? = nil
local scoopFx: { Attachment: Attachment, Emitter: ParticleEmitter }? = nil

local panel: Frame
local ui: {
	Count: TextLabel,
	TicketTitle: TextLabel,
	TicketLine: TextLabel,
	Targets: TextLabel,
	Hand: TextLabel,
	Bags: { [string]: TextButton },
	Trash: TextButton,
	Rows: Frame,
	Hopper: TextLabel,
	SaltBack: Frame,
	SaltFill: Frame,
	SaltZone: Frame,
	Sizes: { [string]: TextButton },
	FillBack: Frame,
	FillFill: Frame,
	FillText: TextLabel,
	Box: TextButton,
}
local rows: { [number]: { Frame: Frame, Emoji: TextLabel, Fill: Frame, Status: TextLabel } } = {}
local rowCount = 0

-------------------------------------------------------------------------------------------------
-- Small helpers

local function num(value: any): number?
	return if typeof(value) == "number" and value == value then value else nil
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function toward(value: number, goal: number, step: number): number
	if value < goal then
		return math.min(goal, value + step)
	end
	return math.max(goal, value - step)
end

local function parsePresses(value: any): { Press }
	local out: { Press } = {}
	if typeof(value) == "string" then
		for start, stop in string.gmatch(value, "([^:,]+):([^,]*)") do
			local s = tonumber(start)
			if s then
				table.insert(out, { Start = s, Stop = tonumber(stop) })
			end
		end
	end
	return out
end

-- The server's presses with your own hold (not yet in them) added, each at most MAX_HOLD long.
local function withHold(server: { Press }, hold: Hold?, now: number): { Press }
	local out: { Press } = table.clone(server)
	if hold then
		local last = out[#out]
		local sameAsLast = last ~= nil and math.abs(last.Start - hold.Start) < 0.05
		if hold.Stop == nil then
			if not (last and last.Stop == nil) then
				table.insert(out, { Start = hold.Start })
			end
		elseif last and last.Stop == nil then
			out[#out] = { Start = last.Start, Stop = hold.Stop }
		elseif not sameAsLast then
			table.insert(out, { Start = hold.Start, Stop = hold.Stop })
		end
	end
	for index, press in out do
		out[index] = { Start = press.Start, Stop = math.min(press.Stop or now, press.Start + MAX_HOLD) }
	end
	return out
end

local function itemName(kind: string?): string
	local item = Menu.get(kind)
	return if item then item.Name elseif kind then kind else "?"
end

local function itemEmoji(kind: string?): string
	local item = Menu.get(kind)
	return if item then item.Emoji else "🍟"
end

local function bandOf(kind: string?): number
	local info = if kind then Menu.Fries[kind] else nil
	return if info and info.Band then info.Band else FR.Band
end

local function say(text: string)
	sayText = text
	sayUntil = os.clock() + 2.6
	nextHint = 0
end

local function partIn(parent: Instance?, name: string): BasePart?
	local part = parent and parent:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function myView(): View?
	local live = myDiner and myDiner:FindFirstChild("Live")
	local folder = live and live:FindFirstChild("Fryer")
	return if folder then views[folder] else nil
end

local function ticketFries(): (number?, { Kind: string, Size: string, Salt: string }?)
	local id = StationUI.selected("Fryer")
	local ticket = State.ticket(id)
	if ticket and ticket.Order.Fries then
		return ticket.Id, ticket.Order.Fries
	end
	return id, nil
end

local function saltName(amount: number): string
	if amount < 0.3 then
		return "None"
	elseif amount < 0.75 then
		return "Light"
	elseif amount < 1.3 then
		return "Normal"
	elseif amount < 1.75 then
		return "Heavy"
	elseif amount < 2.3 then
		return "Extra"
	end
	return "Too salty"
end

-------------------------------------------------------------------------------------------------
-- Meters (small billboards over the equipment)

local function miniMeter(adornee: BasePart, above: number, width: number): MiniMeter
	local gui = Instance.new("BillboardGui")
	gui.Name = "FryerMeter"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(width, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, above, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local back = Kit.frame(gui, { BackgroundTransparency = 0.35, BackgroundColor3 = C.Night })
	Kit.corner(back, 8)
	local status = Kit.label(back, "", {
		Position = UDim2.fromOffset(6, 2),
		Size = UDim2.new(1, -12, 0, 18),
		Font = F.Title,
		TextSize = 14,
		TextColor3 = C.White,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local bar = Kit.frame(back, {
		Position = UDim2.fromOffset(8, 23),
		Size = UDim2.new(1, -16, 0, 11),
		BackgroundTransparency = 0,
		BackgroundColor3 = DARK,
	})
	Kit.corner(bar, 4)
	local fill = Kit.frame(bar, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0, ZIndex = 2 })
	Kit.corner(fill, 4)
	Kit.stroke(fill, C.White, 1, 0.55)
	local zone = Kit.frame(bar, { BackgroundTransparency = 0.55, BackgroundColor3 = C.Gold, ZIndex = 3, Visible = false })
	local center = Kit.frame(bar, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 3, 1, 6),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		ZIndex = 5,
		Visible = false,
	})
	gui.Parent = playerGui
	return { Gui = gui, Status = status, Back = bar, Fill = fill, Zone = zone, Center = center }
end

local function tick(meter: MiniMeter, at: number, color: Color3, name: string)
	if meter.Back:FindFirstChild(name) then
		return
	end
	Kit.frame(meter.Back, {
		Name = name,
		Position = UDim2.new(math.clamp(at, 0, 1), -1, 0, 1),
		Size = UDim2.new(0, 2, 1, -2),
		BackgroundTransparency = 0.3,
		BackgroundColor3 = color,
		ZIndex = 4,
	})
end

local function setZone(meter: MiniMeter, low: number?, high: number?, center: number?)
	if low and high then
		meter.Zone.Visible = true
		meter.Zone.Position = UDim2.fromScale(math.clamp(low, 0, 1), 0)
		meter.Zone.Size = UDim2.fromScale(math.clamp(high, 0, 1) - math.clamp(low, 0, 1), 1)
	else
		meter.Zone.Visible = false
	end
	meter.Center.Visible = center ~= nil
	if center then
		meter.Center.Position = UDim2.fromScale(math.clamp(center, 0, 1), 0.5)
	end
end

local function dropMeter(meter: MiniMeter?)
	if meter then
		meter.Gui:Destroy()
	end
end

-- A word that floats up and fades (PERFECT, Golden!, a score).
local function pop(position: Vector3, text: string, color: Color3, size: number, sub: string?, font: Enum.Font?)
	local anchor = Instance.new("Attachment")
	anchor.Name = "FryerPop"
	anchor.Parent = Workspace.Terrain
	anchor.WorldPosition = position
	local gui = Instance.new("BillboardGui")
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(260, 74)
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
			TextSize = 14,
			TextColor3 = C.White,
			TextStrokeColor3 = C.Ink,
			TextStrokeTransparency = 0.3,
		})
	end
	gui.Parent = playerGui
	Kit.tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
	Kit.tween(gui, 1.5, { StudsOffsetWorldSpace = Vector3.new(0, 1.4, 0) }, Enum.EasingStyle.Sine)
	task.delay(1.05, function()
		Kit.tween(main, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		if subLabel then
			Kit.tween(subLabel, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
	task.delay(1.55, function()
		gui:Destroy()
		anchor:Destroy()
	end)
end

-------------------------------------------------------------------------------------------------
-- Effects

local function emitter(name: string, parent: Instance, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.Rate = 0
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = parent
	return e
end

local function setRate(e: ParticleEmitter, rate: number)
	if math.abs(e.Rate - rate) > 0.4 or (rate == 0 and e.Rate ~= 0) then
		e.Rate = rate
	end
end

local function makeFx(b: BasketView): Fx
	local attachment = Instance.new("Attachment")
	attachment.Name = "FryerOil"
	attachment.Position = Vector3.new(0, b.Down.Size.Y / 2, 0)
	attachment.Parent = b.Down
	local bubbles = emitter("Bubbles", attachment, SMOKE)
	bubbles.Color = ColorSequence.new(Color3.fromRGB(255, 246, 206))
	bubbles.Size = NumberSequence.new(0.14, 0.05)
	bubbles.Transparency = NumberSequence.new(0.15, 1)
	bubbles.Lifetime = NumberRange.new(0.2, 0.45)
	bubbles.Speed = NumberRange.new(0.6, 1.6)
	bubbles.SpreadAngle = Vector2.new(80, 80)
	bubbles.Acceleration = Vector3.new(0, -3, 0)
	bubbles.LightInfluence = 0.5
	bubbles.LightEmission = 0.2
	local steam = emitter("Steam", attachment, SMOKE)
	steam.Color = ColorSequence.new(Color3.fromRGB(248, 248, 248))
	steam.Size = NumberSequence.new(0.4, 1.5)
	steam.Transparency = NumberSequence.new(0.62, 1)
	steam.Lifetime = NumberRange.new(0.9, 1.5)
	steam.Speed = NumberRange.new(1, 2)
	steam.SpreadAngle = Vector2.new(15, 15)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-30, 30)
	steam.LightInfluence = 0.7
	local smoke = emitter("Smoke", attachment, SMOKE)
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 62, 56))
	smoke.Size = NumberSequence.new(0.5, 2)
	smoke.Transparency = NumberSequence.new(0.4, 1)
	smoke.Lifetime = NumberRange.new(1.2, 2)
	smoke.Speed = NumberRange.new(1, 1.8)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	return { Attachment = attachment, Bubbles = bubbles, Steam = steam, Smoke = smoke, Shade = 0 }
end

local function holdFx(parent: BasePart, offset: Vector3, color: Color3, size: number): { Attachment: Attachment, Emitter: ParticleEmitter }
	local attachment = Instance.new("Attachment")
	attachment.Name = "FryerHold"
	attachment.Position = offset
	attachment.Parent = parent
	local e = emitter("Pour", attachment, SPARK)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size, size * 0.6)
	e.Transparency = NumberSequence.new(0, 0.4)
	e.Lifetime = NumberRange.new(0.25, 0.4)
	e.Speed = NumberRange.new(2, 3.5)
	e.SpreadAngle = Vector2.new(14, 14)
	e.Acceleration = Vector3.new(0, -18, 0)
	e.LightInfluence = 0.6
	return { Attachment = attachment, Emitter = e }
end

-------------------------------------------------------------------------------------------------
-- Views of every diner's fryer

local function bitsOf(model: Model?): { BasePart }
	local out: { BasePart } = {}
	if model then
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") and child.Name ~= "Root" then
				table.insert(out, child)
			end
		end
	end
	return out
end

local function worldBasket(b: BasketView): Model?
	local link = b.Hit and b.Hit:FindFirstChild("Model")
	local value = if link and link:IsA("ObjectValue") then link.Value else nil
	return if value and value:IsA("Model") and value.Parent then value else nil
end

-- Puts the world's basket and its fries where the basket is now.
local function placeBasket(b: BasketView, pose: CFrame)
	local world = worldBasket(b)
	if world then
		if b.World ~= world then
			b.World = world
			b.Offset = b.UpCF:ToObjectSpace(world:GetPivot())
		end
		world:PivotTo(pose * b.Offset)
	end
	local fries = b.Fries
	if fries and fries.Parent then
		fries:PivotTo(pose)
	end
end

local function dropBasket(b: BasketView)
	if b.Fx then
		b.Fx.Attachment:Destroy()
		b.Fx = nil
	end
	dropMeter(b.Meter)
	b.Meter = nil
	-- Back where the server keeps it.
	if b.World and b.World.Parent then
		b.World:PivotTo(b.UpCF * b.Offset)
	end
end

local function refreshBaskets(view: View)
	local seen: { [number]: boolean } = {}
	for _, child in view.Kit:GetChildren() do
		local index = num(child:GetAttribute("Basket"))
		if index and child.Name == "Basket" .. index and child:IsA("BasePart") then
			seen[index] = true
			local up, down = partIn(view.Kit, "Up" .. index), partIn(view.Kit, "Down" .. index)
			if up and down and not view.Baskets[index] then
				view.Baskets[index] = {
					Index = index,
					Up = up,
					Down = down,
					UpCF = up.CFrame,
					DownCF = down.CFrame,
					Hit = child,
					World = nil,
					Offset = CFrame.identity,
					Alpha = 0,
					Placed = false,
					TipStart = nil,
					TipAxis = Vector3.xAxis,
					Fries = nil,
					Bits = {},
					WasDown = false,
					Beeped = false,
					Warned = false,
					PredictSent = 0,
				}
			end
		end
	end
	for index, b in view.Baskets do
		if not seen[index] then
			dropBasket(b)
			view.Baskets[index] = nil
		end
	end
end

local function dropCarton(view: View)
	local draw = view.Carton
	if draw then
		draw.Folder:Destroy()
		view.Carton = nil
	end
end

local function unview(folder: Instance)
	local view = views[folder]
	if not view then
		return
	end
	views[folder] = nil
	for _, connection in view.Connections do
		connection:Disconnect()
	end
	for _, b in view.Baskets do
		dropBasket(b)
	end
	dropCarton(view)
end

local function makeView(diner: Instance, folder: Instance)
	local kit = folder:FindFirstChild("Kit")
	local food = folder:FindFirstChild("Food")
	if views[folder] or not kit or not food then
		return
	end
	local view: View = {
		Diner = diner,
		Folder = folder,
		Kit = kit,
		Food = food,
		Baskets = {},
		Pile = nil,
		PileBits = {},
		PileTint = -1,
		Carton = nil,
		Connections = {},
	}
	views[folder] = view
	refreshBaskets(view)
	table.insert(view.Connections, kit.ChildAdded:Connect(function()
		task.defer(refreshBaskets, view)
	end))
	table.insert(view.Connections, kit.ChildRemoved:Connect(function()
		refreshBaskets(view)
	end))
	table.insert(view.Connections, folder.AncestryChanged:Connect(function()
		if not folder:IsDescendantOf(Workspace) then
			unview(folder)
		end
	end))
end

local function scan()
	local world = Workspace:FindFirstChild("World")
	local diners = world and world:FindFirstChild("Diners")
	if not diners then
		return
	end
	for _, diner in diners:GetChildren() do
		local live = diner:FindFirstChild("Live")
		local folder = live and live:FindFirstChild("Fryer")
		if folder and not views[folder] then
			makeView(diner, folder)
		end
	end
	for folder in views do
		if not folder:IsDescendantOf(Workspace) then
			unview(folder)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Reading the fryer's state (with your own guesses until the server answers)

type BasketState = { Kind: string, DroppedAt: number?, LiftedAt: number? }

local function basketState(b: BasketView): BasketState?
	local fries = b.Fries
	if not fries or not fries.Parent or b.Hidden then
		return nil
	end
	local kind = fries:GetAttribute("Kind")
	if typeof(kind) ~= "string" then
		return nil
	end
	return {
		Kind = kind,
		DroppedAt = num(fries:GetAttribute("DroppedAt")) or b.PredictDrop,
		LiftedAt = num(fries:GetAttribute("LiftedAt")) or b.PredictLift,
	}
end

local function cookOf(state: BasketState, now: number): number
	if not state.DroppedAt then
		return 0
	end
	return Cooking.friesCook({ Kind = state.Kind, DroppedAt = state.DroppedAt :: number, LiftedAt = state.LiftedAt }, now)
end

local function pileOf(view: View): Model?
	local pile = view.Pile
	if pile and pile.Parent and not view.PileHidden then
		return pile
	end
	return nil
end

local function cartonOf(view: View): Model?
	local draw = view.Carton
	if draw and draw.Model.Parent and not view.CartonHidden then
		return draw.Model
	end
	return nil
end

local function saltOf(view: View, now: number, mine: boolean): number
	local pile = pileOf(view)
	if not pile then
		return 0
	end
	local presses = withHold(parsePresses(pile:GetAttribute("Salt")), if mine then saltHold else nil, now)
	return Cooking.salt(presses, now)
end

local function fillOf(view: View, now: number, mine: boolean): number
	local draw = view.Carton
	local carton = cartonOf(view)
	if not draw or not carton then
		return 0
	end
	local presses = withHold(parsePresses(carton:GetAttribute("Fill")), if mine then fillHold else nil, now)
	return Cooking.fill(draw.Size, presses, now)
end

-- The fries colour of what's in the hopper (or was scooped into the carton).
local function friesTint(view: View): (string?, number?)
	local pile = pileOf(view)
	local carton = cartonOf(view)
	local kind = (pile and pile:GetAttribute("Kind")) or (carton and carton:GetAttribute("Kind"))
	local cook = num(pile and pile:GetAttribute("Cook")) or num(carton and carton:GetAttribute("Cook"))
	return if typeof(kind) == "string" then kind else nil, cook
end

-------------------------------------------------------------------------------------------------
-- Drawing the fill in the carton (local parts; the server draws the final fill when it's boxed)

local function stick(parent: Instance, name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.12, 0.12, 0.6)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function makeCartonDraw(view: View, model: Model): CartonDraw?
	local fill = partIn(view.Kit, "Fill")
	local size = model:GetAttribute("Size")
	if not fill or typeof(size) ~= "string" or not CARTON[size] then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "FryerFill"
	folder.Parent = Workspace
	local draw: CartonDraw = {
		Model = model,
		Folder = folder,
		Body = stick(folder, "Fries"),
		Heap = {},
		Spill = {},
		Size = size,
		Spot = fill.CFrame * CFrame.new(0, -FILL_BOX.Y / 2, 0),
		Level = -1,
	}
	for index = 1, 6 do
		table.insert(draw.Heap, stick(folder, "Heap" .. index))
		table.insert(draw.Spill, stick(folder, "Spill" .. index))
	end
	return draw
end

local function drawFill(draw: CartonDraw, fill: number, color: Color3)
	local level = math.floor(fill * 200 + 0.5) / 200
	if level == draw.Level and color == draw.Color then
		return
	end
	draw.Level = level
	draw.Color = color
	local dims = CARTON[draw.Size] or CARTON.M
	local spot = draw.Spot
	local inside = dims.Y - FLOOR
	local height = math.clamp(level, 0, 1 / LINE) * inside * LINE
	local body = draw.Body
	if height > 0.02 then
		body.Size = Vector3.new(dims.X - 2 * WALL - 0.02, height, dims.Z - 2 * WALL - 0.02)
		body.CFrame = spot * CFrame.new(0, FLOOR + height / 2, 0)
		body.Color = color
		body.Transparency = 0
	else
		body.Transparency = 1
	end
	local rise = math.clamp((level - 0.9) / 0.35, 0, 1)
	for index, part in draw.Heap do
		if level > 0.9 then
			local angle = math.rad(index * 60)
			part.Size = Vector3.new(0.12, 0.12, 0.55 + 0.25 * rise)
			part.CFrame = spot
				* CFrame.new(math.cos(angle) * dims.X * 0.22, FLOOR + height + 0.12 * rise, math.sin(angle) * dims.Z * 0.2)
				* CFrame.Angles(math.rad(70 + index * 4), angle, math.rad(10 * (index % 3 - 1)))
			part.Color = color
			part.Transparency = 0
		else
			part.Transparency = 1
		end
	end
	local spilled = if level > FR.Spill then math.ceil(math.clamp((level - FR.Spill) / 0.2, 0, 1) * #draw.Spill) else 0
	for index, part in draw.Spill do
		if index <= spilled then
			local angle = math.rad(index * 57 + 20)
			part.CFrame = spot
				* CFrame.new(math.cos(angle) * (dims.X / 2 + 0.3), 0.07, math.sin(angle) * (dims.Z / 2 + 0.3))
				* CFrame.Angles(0, angle + math.rad(index * 23), math.rad(90))
			part.Color = color
			part.Transparency = 0
		else
			part.Transparency = 1
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Every frame: each basket, the hopper and the carton

local function basketStatus(state: BasketState?, cook: number): (string, Color3)
	if not state then
		return "empty", C.Linen
	end
	if not state.DroppedAt then
		return "Click to drop", C.White
	end
	local band = bandOf(state.Kind)
	if state.LiftedAt then
		local score = Scoring.near(cook, 1, band, FR.Zero, FR.Burnt)
		return string.format("Lifted · %d", math.floor(score + 0.5)), Theme.scoreColor(score)
	end
	if cook >= FR.Burnt then
		return "Burnt!", C.Berry
	elseif cook > 1 + band then
		return "Lift now!", C.Berry
	elseif cook >= 1 - band * 0.5 then
		return "Golden! Lift!", C.Gold
	end
	local info = Menu.Fries[state.Kind]
	local seconds = (1 - cook) * (if info then info.Time else 9)
	return string.format("%.1f s to golden", seconds), C.White
end

local function updateBasket(view: View, b: BasketView, now: number, clock: number, dt: number, mine: boolean, cameraAt: Vector3)
	-- A new batch of fries (or none) in this basket.
	local found = view.Food:FindFirstChild("Fries" .. b.Index)
	local fries = if found and found:IsA("Model") then found else nil
	if fries ~= b.Fries then
		b.Fries = fries
		b.Bits = bitsOf(fries)
		b.Color = nil
		b.Beeped = false
		b.Warned = false
		b.PredictDrop = nil
		b.PredictLift = nil
		b.Hidden = nil
		b.Placed = false
	end
	if worldBasket(b) ~= b.World then
		b.Placed = false
	end
	if fries then
		if num(fries:GetAttribute("DroppedAt")) then
			b.PredictDrop = nil
		end
		if num(fries:GetAttribute("LiftedAt")) then
			b.PredictLift = nil
		end
	end
	if (b.PredictDrop or b.PredictLift) and clock - b.PredictSent > PENDING_TIMEOUT then
		b.PredictDrop = nil
		b.PredictLift = nil
	end
	if b.Hidden and clock - b.Hidden > PENDING_TIMEOUT then
		b.Hidden = nil
		for _, bit in b.Bits do
			bit.LocalTransparencyModifier = 0
		end
	end

	local state = basketState(b)
	local down = state ~= nil and state.DroppedAt ~= nil and state.LiftedAt == nil
	local cook = if state then cookOf(state, now) else 0
	local near = (b.UpCF.Position - cameraAt).Magnitude < EFFECT_RANGE

	-- Down into the oil, up out of it, tipping over the hopper.
	local goal = if down then 1 else 0
	if b.Alpha ~= goal or b.TipStart or not b.Placed then
		b.Alpha = toward(b.Alpha, goal, dt / MOVE_TIME)
		local pose = b.UpCF:Lerp(b.DownCF, smooth(b.Alpha))
		local tipStart = b.TipStart
		if tipStart then
			local t = (clock - tipStart) / TIP_TIME
			if t >= 1 then
				b.TipStart = nil
			else
				pose = CFrame.new(pose.Position) * CFrame.fromAxisAngle(b.TipAxis, 1.25 * math.sin(math.pi * t)) * pose.Rotation
			end
		end
		placeBasket(b, pose)
		b.Placed = true
	end

	-- The fries' colour.
	if state and #b.Bits > 0 then
		local q = math.floor(cook * 200 + 0.5) / 200
		local color = Cooking.friesColor(state.Kind, q)
		if color ~= b.Color then
			b.Color = color
			for _, bit in b.Bits do
				bit.Color = color
			end
		end
	end

	-- Bubbles, steam and smoke.
	if near and not b.Fx then
		b.Fx = makeFx(b)
	end
	local fx = b.Fx
	if fx then
		if down and not b.WasDown then
			fx.Bubbles:Emit(40)
			fx.Steam:Emit(6)
		end
		local hot = math.min(cook, 1)
		setRate(fx.Bubbles, if down and near then 28 - 12 * hot else 0)
		setRate(fx.Steam, if down and near then 5 - 2.5 * hot else 0)
		setRate(fx.Smoke, if down and near and cook > 1.1 then 2 + 10 * math.clamp((cook - 1.1) / 0.25, 0, 1) else 0)
	end
	b.WasDown = down

	if not mine then
		return
	end
	-- Your own: the meter, the timer's beep and a warning while you're away.
	if atFryer and state then
		local meter = b.Meter or miniMeter(b.Up, b.Up.Size.Y / 2 + 0.6, 140)
		b.Meter = meter
		local band = bandOf(state.Kind)
		tick(meter, 1 / FR.Burnt, C.White, "Golden")
		setZone(meter, (1 - band) / FR.Burnt, (1 + band) / FR.Burnt, 1 / FR.Burnt)
		meter.Zone.BackgroundTransparency = if math.abs(cook - 1) <= band then 0.15 else 0.6
		meter.Fill.Size = UDim2.fromScale(math.clamp(cook / FR.Burnt, 0, 1), 1)
		meter.Fill.BackgroundColor3 = Cooking.friesColor(state.Kind, cook)
		local text, color = basketStatus(state, cook)
		meter.Status.Text = itemEmoji(state.Kind) .. " " .. text
		meter.Status.TextColor3 = color
		meter.Back.BackgroundColor3 = if cook >= FR.Burnt and math.floor(clock * 6) % 2 == 0 then C.Berry else DARK
	elseif b.Meter then
		dropMeter(b.Meter)
		b.Meter = nil
	end
	if down and state then
		if cook >= 1 and not b.Beeped then
			b.Beeped = true
			if State.owns("fryer_timer") then
				if atFryer then
					pop(b.Up.Position + Vector3.new(0, b.Up.Size.Y / 2 + 1.4, 0), "⏲️ Golden!", C.Gold, 26, "Lift it now")
				else
					Toasts.show(string.format("⏲️ Fryer: basket %d is golden!", b.Index), "info")
				end
			end
		end
		if cook >= FR.Burnt - 0.05 and not b.Warned and not atFryer then
			b.Warned = true
			Toasts.show(string.format("🍟 Fries are burning in basket %d!", b.Index), "bad")
		end
	end
end

local function updateHopper(view: View, now: number, clock: number, mine: boolean)
	local found = view.Food:FindFirstChild("Pile")
	local pile = if found and found:IsA("Model") then found else nil
	if pile ~= view.Pile then
		view.Pile = pile
		view.PileBits = bitsOf(pile)
		view.PileBase = nil
		view.PileTint = -1
		view.PileHidden = nil
		view.PileTip = nil
		if pile then
			-- Just tipped: fly from the basket into the hopper, and tip the basket.
			local from = num(pile:GetAttribute("FromBasket"))
			local tippedAt = num(pile:GetAttribute("TippedAt"))
			local b = if from then view.Baskets[from] else nil
			if b and tippedAt and now - tippedAt < 1 then
				local to = pile:GetPivot()
				view.PileTip = { Start = clock, From = b.UpCF, To = to }
				local toward3 = Vector3.new(to.Position.X - b.UpCF.Position.X, 0, to.Position.Z - b.UpCF.Position.Z)
				if toward3.Magnitude > 0.05 then
					b.TipAxis = Vector3.yAxis:Cross(toward3.Unit)
					b.TipStart = clock
				end
				pile:PivotTo(b.UpCF)
			end
		end
	end
	if view.PileHidden and clock - view.PileHidden > PENDING_TIMEOUT then
		view.PileHidden = nil
		for _, bit in view.PileBits do
			bit.LocalTransparencyModifier = 0
		end
	end
	if not pile then
		return
	end
	local tip = view.PileTip
	if tip then
		local t = (clock - tip.Start) / PILE_FLY
		if t >= 1 then
			view.PileTip = nil
			pile:PivotTo(tip.To)
		else
			local pose = tip.From:Lerp(tip.To, smooth(t))
			pile:PivotTo(pose + Vector3.new(0, 1.2 * math.sin(math.pi * t), 0))
		end
	end
	-- Salt whitens the pile a little.
	local salt = saltOf(view, now, mine)
	local tint = math.floor(math.clamp(salt / SALT_MAX, 0, 1) * 20 + 0.5) / 20
	if tint ~= view.PileTint and #view.PileBits > 0 then
		local base = view.PileBase or view.PileBits[1].Color
		view.PileBase = base
		view.PileTint = tint
		local color = base:Lerp(Color3.new(1, 1, 1), 0.22 * tint)
		for _, bit in view.PileBits do
			bit.Color = color
		end
	end
end

local function updateCarton(view: View, now: number, clock: number, mine: boolean)
	local found = view.Food:FindFirstChild("Carton")
	local model = if found and found:IsA("Model") then found else nil
	local draw = view.Carton
	if (draw and draw.Model ~= model) or (draw and not model) then
		dropCarton(view)
		draw = nil
	end
	if model and not draw then
		draw = makeCartonDraw(view, model)
		view.Carton = draw
		view.CartonHidden = nil
	end
	if view.CartonHidden and clock - view.CartonHidden > PENDING_TIMEOUT then
		view.CartonHidden = nil
		if model then
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0
				end
			end
		end
	end
	if not draw or not model then
		return
	end
	if view.CartonHidden then
		drawFill(draw, 0, draw.Color or C.Gold)
		return
	end
	local kind, cook = friesTint(view)
	local color = if kind then Cooking.friesColor(kind, cook or 1) else Color3.fromRGB(240, 190, 70)
	drawFill(draw, fillOf(view, now, mine), color)
end

-------------------------------------------------------------------------------------------------
-- Your own fryer: the hand, actions and holds

local function setHand(next: Hand?)
	hand = next
	nextHint = 0
end

local function unlocked(kind: string): boolean
	return State.unlocked()[kind] == true
end

local function takeBag(kind: string)
	if not unlocked(kind) then
		local item = Menu.get(kind)
		say(string.format("🔒 %s unlock at rank %d.", itemName(kind), if item then item.Rank else 1))
		return
	end
	if hand and hand.Tool == "Bag" and hand.Kind == kind then
		setHand(nil)
	else
		setHand({ Tool = "Bag", Kind = kind })
	end
end

local function firstLifted(view: View): number?
	for index, b in view.Baskets do
		local state = basketState(b)
		if state and state.DroppedAt and state.LiftedAt then
			return index
		end
	end
	return nil
end

local function trashSent(parts: { BasePart })
	for _, part in parts do
		part.LocalTransparencyModifier = 1
	end
end

local function clickBasket(view: View, index: number)
	local b = view.Baskets[index]
	if not b then
		return
	end
	local state = basketState(b)
	local now = StationUI.now()
	if hand and hand.Tool == "Trash" then
		if state then
			b.Hidden = os.clock()
			trashSent(b.Bits)
			fryerRemote:FireServer("Trash", { Basket = index })
		end
		return
	end
	if not state then
		if hand and hand.Tool == "Bag" and hand.Kind then
			local sent = loadSent[index]
			if not sent or os.clock() - sent > 0.6 then
				loadSent[index] = os.clock()
				fryerRemote:FireServer("Load", { Basket = index, Kind = hand.Kind })
			end
		else
			say("Take a bag of fries first: click a bag (or a fries button on the right).")
		end
	elseif not state.DroppedAt then
		b.PredictDrop = now
		b.PredictSent = os.clock()
		fryerRemote:FireServer("Drop", { Basket = index, Kind = state.Kind, At = now })
	elseif not state.LiftedAt then
		b.PredictLift = math.max(now, state.DroppedAt :: number)
		b.PredictSent = os.clock()
		fryerRemote:FireServer("Lift", { Basket = index, At = now })
		local cook = cookOf(state, now)
		local score = Scoring.near(cook, 1, bandOf(state.Kind), FR.Zero, FR.Burnt)
		local word = if score >= 95 then "Golden!" elseif cook < 1 then "Pale…" elseif cook >= FR.Burnt then "Burnt!" else "Dark…"
		pop(b.Up.Position + Vector3.new(0, b.Up.Size.Y / 2 + 1.2, 0), word, Theme.scoreColor(score), 24, tostring(math.floor(score + 0.5)))
	elseif pileOf(view) then
		say("The hopper is full: box those fries first (or throw them out).")
	else
		fryerRemote:FireServer("Tip", { Basket = index })
	end
end

local function beginHold(kind: string)
	if holding then
		return
	end
	local at = StationUI.now()
	local hold: Hold = { Start = at, Stop = nil, Sent = os.clock() }
	if kind == "Salt" then
		saltHold = hold
	else
		fillHold = hold
	end
	holding = kind
	fryerRemote:FireServer(kind .. "Start", { At = at })
	nextHint = 0
end

local function endHold()
	local kind = holding
	if not kind then
		return
	end
	holding = nil
	local at = StationUI.now()
	local hold = if kind == "Salt" then saltHold else fillHold
	if hold then
		hold.Stop = at
		hold.Sent = os.clock()
	end
	fryerRemote:FireServer(kind .. "Stop", { At = at })
	nextHint = 0
end

local function pressHopper(view: View)
	if hand and hand.Tool == "Trash" then
		if pileOf(view) then
			view.PileHidden = os.clock()
			trashSent(view.PileBits)
			fryerRemote:FireServer("Trash", { Hopper = true })
		end
		return
	end
	if not pileOf(view) then
		local waiting = firstLifted(view)
		if waiting then
			fryerRemote:FireServer("Tip", { Basket = waiting })
		else
			say("Lift a basket at golden: the fries tip in here.")
		end
		return
	end
	if not cartonOf(view) then
		say("Pick a carton size first (S, M or L), then hold here to fill it.")
		return
	end
	beginHold("Fill")
end

local function pressSalt(view: View)
	if pileOf(view) then
		beginHold("Salt")
	else
		say("Salt goes on fries in the hopper: fry a basket first.")
	end
end

local function pickCarton(view: View, size: string)
	local carton = cartonOf(view)
	if carton and carton:GetAttribute("Size") == size and fillOf(view, StationUI.now(), true) <= 0 then
		return
	end
	if carton and fillOf(view, StationUI.now(), true) > 0.05 then
		say("Swapped cartons: the old one went in the trash.")
	end
	fryerRemote:FireServer("Carton", { Size = size })
end

local function boxIt(view: View)
	local carton = cartonOf(view)
	if not carton then
		say("Pick a carton size first.")
		return
	end
	if fillOf(view, StationUI.now(), true) < 0.05 then
		say("Hold the hopper to scoop fries into the carton.")
		return
	end
	local id, spec = ticketFries()
	if not id then
		say("Pick a ticket along the top to box these for.")
		return
	end
	local ticket = State.ticket(id)
	if not spec or not ticket or ticket.Done.Fryer then
		say(string.format("Ticket #%d doesn't need fries.", id))
		return
	end
	fryerRemote:FireServer("Box", { Ticket = id })
end

local function clickCarton(view: View)
	if hand and hand.Tool == "Trash" then
		local carton = cartonOf(view)
		if carton then
			view.CartonHidden = os.clock()
			for _, part in carton:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 1
				end
			end
			fryerRemote:FireServer("Trash", { Carton = true })
		end
		return
	end
	boxIt(view)
end

-- What a 3D part under the pointer is, on your own fryer.
local function classify(part: BasePart?): Hit
	local view = myView()
	if not part or not view or not part:IsDescendantOf(view.Folder) then
		return { Kind = "None" }
	end
	if part:IsDescendantOf(view.Food) then
		local node: Instance = part
		while node.Parent and node.Parent ~= view.Food do
			node = node.Parent
		end
		local index = num(node:GetAttribute("Basket"))
		if index then
			return { Kind = "Basket", Basket = index, Target = node }
		elseif node.Name == "Pile" then
			return { Kind = "Hopper", Target = node }
		elseif node.Name == "Carton" then
			return { Kind = "Fill", Target = node }
		end
		return { Kind = "None" }
	end
	local link = part:FindFirstChild("Target")
	local value = if link and link:IsA("ObjectValue") then link.Value else nil
	local index = num(part:GetAttribute("Basket"))
	if index then
		local b = view.Baskets[index]
		return { Kind = "Basket", Basket = index, Target = (if b then b.World else nil) or b and b.Fries }
	end
	local bag = part:GetAttribute("Bag")
	if typeof(bag) == "string" then
		return { Kind = "Bag", Bag = bag, Target = value }
	end
	local size = part:GetAttribute("Carton")
	if typeof(size) == "string" then
		return { Kind = "Cartons", Size = size, Target = value }
	end
	local role = part:GetAttribute("Role")
	if role == "Hopper" then
		return { Kind = "Hopper", Target = view.Pile }
	elseif role == "Salt" then
		return { Kind = "Salt", Target = value }
	elseif role == "Fill" then
		return { Kind = "Fill", Target = cartonOf(view) }
	end
	return { Kind = "None" }
end

local function press(hit: Hit)
	local view = myView()
	if not view then
		return
	end
	if hit.Kind == "Bag" and hit.Bag then
		takeBag(hit.Bag)
	elseif hit.Kind == "Basket" and hit.Basket then
		clickBasket(view, hit.Basket)
	elseif hit.Kind == "Hopper" then
		pressHopper(view)
	elseif hit.Kind == "Salt" then
		pressSalt(view)
	elseif hit.Kind == "Cartons" and hit.Size then
		pickCarton(view, hit.Size)
	elseif hit.Kind == "Fill" then
		clickCarton(view)
	elseif hand then
		setHand(nil)
	end
end

local function onInput(phase: StationUI.Phase, part: BasePart?, _position: Vector3?, source: "Pointer" | "Key")
	if phase == "Up" then
		endHold()
		return
	end
	local target = if source == "Key" then (StationUI.pointer()) else part
	press(classify(target))
end

-------------------------------------------------------------------------------------------------
-- The panel

local function rowFor(slot: number)
	local frame = Kit.frame(ui.Rows, { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = slot })
	Kit.label(frame, tostring(slot), { Size = UDim2.fromOffset(14, 20), Font = F.Bold, TextSize = 12, TextColor3 = C.Muted })
	local emoji = Kit.label(frame, "", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(20, 20), TextSize = 14 })
	local back = Kit.frame(frame, {
		Position = UDim2.fromOffset(40, 5),
		Size = UDim2.fromOffset(110, 10),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Linen,
	})
	Kit.corner(back, 4)
	local fill = Kit.frame(back, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0 })
	Kit.corner(fill, 4)
	Kit.frame(back, {
		Position = UDim2.new(1 / FR.Burnt, -1, 0, -2),
		Size = UDim2.new(0, 2, 1, 4),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		ZIndex = 3,
	})
	local status = Kit.label(frame, "", {
		Position = UDim2.fromOffset(158, 0),
		Size = UDim2.new(1, -158, 1, 0),
		Font = F.Bold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	rows[slot] = { Frame = frame, Emoji = emoji, Fill = fill, Status = status }
end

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
		rowFor(slot)
	end
end

local function panelBar(parent: Instance, y: number, x: number, width: number): (Frame, Frame, Frame)
	local back = Kit.frame(parent, {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 12),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Linen,
	})
	Kit.corner(back, 5)
	local fill = Kit.frame(back, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0, ZIndex = 2 })
	Kit.corner(fill, 5)
	local zone = Kit.frame(back, { BackgroundTransparency = 1, ZIndex = 3, Visible = false })
	Kit.stroke(zone, C.Gold, 2)
	Kit.corner(zone, 4)
	return back, fill, zone
end

local function makePanel()
	panel = StationUI.panel("Fryer")
	panel.Size = UDim2.fromOffset(300, 420)
	local pad = 12
	Kit.label(panel, "🍟 Fryer", {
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
		Size = UDim2.new(1, -2 * pad, 0, 70),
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
	local targets = Kit.label(card, "", {
		Position = UDim2.fromOffset(10, 46),
		Size = UDim2.new(1, -20, 0, 18),
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local handLabel = Kit.label(panel, "", {
		Position = UDim2.fromOffset(pad, 118),
		Size = UDim2.new(1, -2 * pad, 0, 22),
		Font = F.Body,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local tools = Kit.frame(panel, { Position = UDim2.fromOffset(pad, 144), Size = UDim2.new(1, -2 * pad, 0, 40) })
	Kit.list(tools, Enum.FillDirection.Horizontal, 7)
	local bags: { [string]: TextButton } = {}
	for order, item in Menu.inCategory("Fries") do
		local button = Kit.button(tools, item.Emoji, {
			Size = UDim2.fromOffset(40, 40),
			TextSize = 22,
			Font = F.Body,
			LayoutOrder = order,
			BackgroundColor3 = item.Color:Lerp(C.Cream, 0.5),
		}, function()
			takeBag(item.Id)
		end, "secondary")
		button.MouseEnter:Connect(function()
			if atFryer then
				say(if unlocked(item.Id) then "Take a bag of " .. item.Name .. "." else string.format("🔒 %s unlock at rank %d.", item.Name, item.Rank))
			end
		end)
		bags[item.Id] = button
	end
	local trashButton = Kit.button(tools, "🗑️", { Size = UDim2.fromOffset(40, 40), TextSize = 20, Font = F.Body, LayoutOrder = 20 }, function()
		setHand(if hand and hand.Tool == "Trash" then nil else { Tool = "Trash" })
	end, "secondary")

	local rowsFrame = Kit.frame(panel, { Position = UDim2.fromOffset(pad, 192), Size = UDim2.new(1, -2 * pad, 0, 66) })
	Kit.list(rowsFrame, Enum.FillDirection.Vertical, 3)

	local hopper = Kit.label(panel, "", {
		Position = UDim2.fromOffset(pad, 262),
		Size = UDim2.new(1, -2 * pad, 0, 18),
		Font = F.Body,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local saltBack, saltFill, saltZone = panelBar(panel, 284, pad, 276)
	for _, mark in { 1, 2 } do
		Kit.frame(saltBack, {
			Position = UDim2.new(mark / SALT_MAX, -1, 0, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = C.White,
			ZIndex = 4,
		})
	end

	local sizes: { [string]: TextButton } = {}
	local sizeRow = Kit.frame(panel, { Position = UDim2.fromOffset(pad, 306), Size = UDim2.fromOffset(130, 36) })
	Kit.list(sizeRow, Enum.FillDirection.Horizontal, 5)
	for order, size in SIZES do
		sizes[size] = Kit.button(sizeRow, size, { Size = UDim2.fromOffset(40, 36), TextSize = 18, LayoutOrder = order }, function()
			local view = myView()
			if view then
				pickCarton(view, size)
			end
		end, "secondary")
	end
	local fillText = Kit.label(panel, "", {
		Position = UDim2.fromOffset(pad + 138, 304),
		Size = UDim2.fromOffset(138, 18),
		Font = F.Body,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local fillBack, fillFill = panelBar(panel, 326, pad + 138, 138)
	Kit.frame(fillBack, {
		Position = UDim2.new(1 / FILL_MAX, -1, 0, -2),
		Size = UDim2.new(0, 3, 1, 4),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		ZIndex = 4,
	})
	Kit.frame(fillBack, {
		Position = UDim2.new(FR.Spill / FILL_MAX, -1, 0, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Berry,
		ZIndex = 4,
	})
	local box = Kit.button(panel, "📦 Box it", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -2 * pad, 0, 44),
		TextSize = 20,
	}, function()
		local view = myView()
		if view then
			boxIt(view)
		end
	end, "good")
	ui = {
		Count = count,
		TicketTitle = ticketTitle,
		TicketLine = ticketLine,
		Targets = targets,
		Hand = handLabel,
		Bags = bags,
		Trash = trashButton,
		Rows = rowsFrame,
		Hopper = hopper,
		SaltBack = saltBack,
		SaltFill = saltFill,
		SaltZone = saltZone,
		Sizes = sizes,
		FillBack = fillBack,
		FillFill = fillFill,
		FillText = fillText,
		Box = box,
	}
end

local function updatePanel(view: View?, now: number)
	if not ui then
		return
	end
	local owned = 0
	if view then
		for _ in view.Baskets do
			owned += 1
		end
	end
	buildRows(owned)
	ui.Count.Text = string.format("%d baskets", owned)

	local id, spec = ticketFries()
	local ticket = State.ticket(id)
	if ticket and spec then
		ui.TicketTitle.Text = string.format("#%d  %s", ticket.Id, ticket.Name)
		ui.TicketLine.Text = string.format("%s %s%s", itemName(spec.Kind), spec.Size, if spec.Salt == "None" then ", no salt" elseif spec.Salt == "Extra" then ", extra salt" else "")
		ui.Targets.Text = string.format("Golden · Salt: %s · Carton: %s", spec.Salt, spec.Size)
	elseif ticket then
		ui.TicketTitle.Text = string.format("#%d  %s", ticket.Id, ticket.Name)
		ui.TicketLine.Text = "No fries on this one"
		ui.Targets.Text = "Pick a ticket with fries along the top."
	else
		ui.TicketTitle.Text = "No ticket picked"
		ui.TicketLine.Text = "Pick a ticket along the top"
		ui.Targets.Text = ""
	end

	local current = hand
	if not current then
		ui.Hand.Text = "🙌 Hands free"
	elseif current.Tool == "Bag" then
		ui.Hand.Text = string.format("In hand: %s %s bag", itemEmoji(current.Kind), itemName(current.Kind))
	else
		ui.Hand.Text = "In hand: 🗑️ Trash: click what to throw out"
	end
	local open = State.unlocked()
	for kind, button in ui.Bags do
		local item = Menu.get(kind)
		local isOpen = open[kind] == true
		button.Text = if isOpen then (if item then item.Emoji else "?") else "🔒"
		button.BackgroundTransparency = if isOpen then 0 else 0.5
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke then
			local picked = current ~= nil and current.Tool == "Bag" and current.Kind == kind
			stroke.Color = if picked then C.Gold else C.Linen
			stroke.Thickness = if picked then 3 else 2
		end
	end
	Kit.restyle(ui.Trash, if current and current.Tool == "Trash" then "danger" else "secondary")

	if view then
		for index, row in rows do
			local b = view.Baskets[index]
			local state = if b then basketState(b) else nil
			local cook = if state then cookOf(state, now) else 0
			local text, color = basketStatus(state, cook)
			row.Emoji.Text = if state then itemEmoji(state.Kind) else ""
			row.Fill.Size = UDim2.fromScale(math.clamp(cook / FR.Burnt, 0, 1), 1)
			row.Fill.BackgroundColor3 = if state then Cooking.friesColor(state.Kind, cook) else C.Linen
			row.Status.Text = text
			row.Status.TextColor3 = if color == C.White then C.Ink else color
		end
	end

	-- The hopper and its salt.
	local pile = if view then pileOf(view) else nil
	local salt = if view then saltOf(view, now, true) else 0
	if pile then
		local kind = pile:GetAttribute("Kind")
		local cook = num(pile:GetAttribute("Cook")) or 1
		local band = bandOf(if typeof(kind) == "string" then kind else nil)
		local cookScore = Scoring.near(cook, 1, band, FR.Zero, FR.Burnt)
		ui.Hopper.Text = string.format("Hopper: %s %s · cooked %d · salt %s", itemEmoji(if typeof(kind) == "string" then kind else nil), if typeof(kind) == "string" then itemName(kind) else "", math.floor(cookScore + 0.5), saltName(salt))
	else
		ui.Hopper.Text = "Hopper: empty"
	end
	ui.SaltFill.Size = UDim2.fromScale(math.clamp(salt / SALT_MAX, 0, 1), 1)
	ui.SaltFill.BackgroundColor3 = Color3.fromRGB(250, 250, 246):Lerp(C.Sky, 0.25)
	local saltTarget = if spec then SALT_TARGETS[spec.Salt] else nil
	ui.SaltZone.Visible = saltTarget ~= nil
	if saltTarget then
		ui.SaltZone.Position = UDim2.fromScale(math.max(0, saltTarget - FR.SaltBand) / SALT_MAX, 0)
		ui.SaltZone.Size = UDim2.fromScale((math.min(SALT_MAX, saltTarget + FR.SaltBand) - math.max(0, saltTarget - FR.SaltBand)) / SALT_MAX, 1)
	end

	-- The carton.
	local carton = if view then cartonOf(view) else nil
	local size = carton and carton:GetAttribute("Size")
	for name, button in ui.Sizes do
		Kit.restyle(button, if size == name then "primary" else "secondary")
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke and spec and spec.Size == name and size ~= name then
			stroke.Color = C.Gold
			stroke.Thickness = 3
		elseif stroke then
			stroke.Thickness = 2
		end
	end
	local fill = if view then fillOf(view, now, true) else 0
	local kind: string?, cook: number? = nil, nil
	if view then
		kind, cook = friesTint(view)
	end
	ui.FillFill.Size = UDim2.fromScale(math.clamp(fill / FILL_MAX, 0, 1), 1)
	ui.FillFill.BackgroundColor3 = if kind then Cooking.friesColor(kind, cook or 1) else C.Gold
	ui.FillText.Text = if carton then string.format("%s carton · %d%%", tostring(size), math.floor(fill * 100 + 0.5)) else "No carton"
	ui.FillText.TextColor3 = if fill > FR.Spill then C.Berry else C.Ink
	local ready = carton ~= nil and fill >= 0.05 and pile ~= nil
	ui.Box.Text = if ticket and spec then string.format("📦 Box it for #%d", ticket.Id) else "📦 Box it"
	Kit.restyle(ui.Box, if ready and spec and ticket and not ticket.Done.Fryer then "good" else "secondary")
end

-------------------------------------------------------------------------------------------------
-- Hints, hover, the hold meters and the badge

local function hintText(view: View?, now: number): string
	if sayText and os.clock() < sayUntil then
		return sayText
	end
	local _, spec = ticketFries()
	if holding == "Salt" then
		return if spec then string.format("Salting… let go at %s (the gold zone).", spec.Salt) else "Salting… let go when it's right."
	elseif holding == "Fill" then
		return "Scooping… let go when the fries reach the line."
	end
	local current = hand
	if current and current.Tool == "Bag" then
		return string.format("Click an empty basket to load the %s.", itemName(current.Kind))
	elseif current and current.Tool == "Trash" then
		return "Click a basket, the hopper or the carton to throw it out (or the 🗑️ again to stop)."
	end
	if not view then
		return "Click a bag of fries, then an empty basket."
	end
	local loaded, frying = false, false
	for index, b in view.Baskets do
		local state = basketState(b)
		if state then
			loaded = true
			local cook = cookOf(state, now)
			if state.DroppedAt and not state.LiftedAt then
				frying = true
				if cook >= FR.Burnt then
					return string.format("Basket %d is burnt: lift it and throw it out.", index)
				elseif cook >= 1 - bandOf(state.Kind) * 0.5 then
					return string.format("Basket %d is golden: lift it now!", index)
				end
			elseif not state.DroppedAt then
				return string.format("Click basket %d to drop it into the oil.", index)
			end
		end
	end
	local pile = pileOf(view)
	if pile then
		local salt = saltOf(view, now, true)
		if spec and spec.Salt ~= "None" and salt < 0.3 then
			return string.format("Hold the salt shaker to salt them: %s.", spec.Salt)
		end
		local carton = cartonOf(view)
		if not carton then
			return string.format("Pick a carton: %s.", if spec then SIZE_NAMES[spec.Size] or spec.Size else "S, M or L")
		end
		local fill = fillOf(view, now, true)
		if fill < 0.9 then
			return "Hold the hopper to scoop fries into the carton, up to the line."
		end
		return "Click the carton (or Box it) to box it for the picked ticket."
	end
	if frying then
		return "Lift each basket when its fries turn golden (the gold mark)."
	end
	if not loaded then
		return "Click a bag of fries (or a fries button on the right), then an empty basket."
	end
	return "Click a basket to drop it, and again to lift it at golden."
end

local function updateHover()
	local part = StationUI.pointer()
	hovered = classify(part)
	local target = hovered.Target
	local adornee: Instance? = if target and (target:IsA("BasePart") or target:IsA("Model")) then target else nil
	if highlight.Adornee ~= adornee then
		highlight.Adornee = adornee
	end
	highlight.Enabled = adornee ~= nil
end

local function updateHoldMeters(view: View?, now: number)
	local _, spec = ticketFries()
	-- Salt, over the hopper.
	local hopperPart = if view then partIn(view.Kit, "Hopper") else nil
	local pile = if view then pileOf(view) else nil
	if atFryer and view and hopperPart and pile then
		local meter = saltMeter or miniMeter(hopperPart, hopperPart.Size.Y / 2 + 1.1, 160)
		saltMeter = meter
		tick(meter, 1 / SALT_MAX, C.White, "Normal")
		tick(meter, 2 / SALT_MAX, C.White, "Extra")
		local salt = saltOf(view, now, true)
		local target = if spec then SALT_TARGETS[spec.Salt] else nil
		if target then
			setZone(meter, (target - FR.SaltBand) / SALT_MAX, (target + FR.SaltBand) / SALT_MAX, target / SALT_MAX)
			meter.Zone.BackgroundTransparency = if math.abs(salt - target) <= FR.SaltBand then 0.15 else 0.6
		else
			setZone(meter, nil, nil, nil)
		end
		meter.Fill.Size = UDim2.fromScale(math.clamp(salt / SALT_MAX, 0, 1), 1)
		meter.Fill.BackgroundColor3 = Color3.fromRGB(250, 250, 246)
		meter.Status.Text = string.format("🧂 Salt: %s%s", saltName(salt), if spec then " · want " .. spec.Salt else "")
	elseif saltMeter then
		dropMeter(saltMeter)
		saltMeter = nil
	end
	-- Fill, over the carton.
	local fillPart = if view then partIn(view.Kit, "Fill") else nil
	local carton = if view then cartonOf(view) else nil
	if atFryer and view and fillPart and carton then
		local meter = fillMeter or miniMeter(fillPart, FILL_BOX.Y / 2 + 0.5, 150)
		fillMeter = meter
		tick(meter, FR.Spill / FILL_MAX, C.Berry, "Spill")
		local fill = fillOf(view, now, true)
		setZone(meter, (1 - FR.FillBand) / FILL_MAX, (1 + FR.FillBand) / FILL_MAX, 1 / FILL_MAX)
		meter.Zone.BackgroundTransparency = if math.abs(fill - 1) <= FR.FillBand then 0.15 else 0.6
		meter.Fill.Size = UDim2.fromScale(math.clamp(fill / FILL_MAX, 0, 1), 1)
		local kind, cook = friesTint(view)
		meter.Fill.BackgroundColor3 = if kind then Cooking.friesColor(kind, cook or 1) else C.Gold
		local size = carton:GetAttribute("Size")
		meter.Status.Text = string.format("📦 %s · %d%%%s", tostring(size), math.floor(fill * 100 + 0.5), if fill > FR.Spill then " · spilling!" else "")
		meter.Status.TextColor3 = if fill > FR.Spill then C.Berry elseif math.abs(fill - 1) <= FR.FillBand then C.Gold else C.White
	elseif fillMeter then
		dropMeter(fillMeter)
		fillMeter = nil
	end
	-- Salt falling and fries pouring while you hold.
	if view and hopperPart then
		if not saltFx or saltFx.Attachment.Parent ~= hopperPart then
			if saltFx then
				saltFx.Attachment:Destroy()
			end
			saltFx = holdFx(hopperPart, Vector3.new(0, hopperPart.Size.Y / 2 + 1, 0), Color3.fromRGB(255, 255, 255), 0.07)
		end
	end
	if view and fillPart then
		if not scoopFx or scoopFx.Attachment.Parent ~= fillPart then
			if scoopFx then
				scoopFx.Attachment:Destroy()
			end
			scoopFx = holdFx(fillPart, Vector3.new(0, FILL_BOX.Y / 2 + 0.2, 0), Color3.fromRGB(240, 190, 70), 0.14)
		end
	end
	if saltFx then
		setRate(saltFx.Emitter, if holding == "Salt" then 70 else 0)
	end
	if scoopFx then
		local kind: string?, cook: number? = nil, nil
		if view then
			kind, cook = friesTint(view)
		end
		if kind then
			scoopFx.Emitter.Color = ColorSequence.new(Cooking.friesColor(kind, cook or 1))
		end
		setRate(scoopFx.Emitter, if holding == "Fill" then 34 else 0)
	end
end

local function updateBadge()
	local current = hand
	local show = atFryer and current ~= nil and UserInputService.MouseEnabled
	badge.Visible = show
	if show and current then
		badge.Text = if current.Tool == "Bag" then itemEmoji(current.Kind) else "🗑️"
		local mouse = UserInputService:GetMouseLocation()
		badge.Position = UDim2.fromOffset(mouse.X + 14, mouse.Y + 8)
	end
end

local function onRender(dt: number)
	myDiner = State.diner()
	local now = StationUI.now()
	local clock = os.clock()
	local camera = Workspace.CurrentCamera
	local cameraAt = if camera then camera.CFrame.Position else Vector3.zero
	for folder, view in views do
		if folder.Parent then
			local mine = myDiner ~= nil and view.Diner == myDiner
			for _, b in view.Baskets do
				updateBasket(view, b, now, clock, dt, mine, cameraAt)
			end
			updateHopper(view, now, clock, mine)
			updateCarton(view, now, clock, mine)
		end
	end
	-- Your own holds settle once the server has them.
	for _, kind in { "Salt", "Fill" } do
		local hold = if kind == "Salt" then saltHold else fillHold
		if hold and hold.Stop and os.clock() - hold.Sent > PENDING_TIMEOUT then
			if kind == "Salt" then
				saltHold = nil
			else
				fillHold = nil
			end
		end
	end
	if atFryer then
		local view = myView()
		updateHover()
		updateHoldMeters(view, now)
		updateBadge()
		if clock >= nextPanel then
			nextPanel = clock + 1 / 15
			updatePanel(view, now)
		end
		if clock >= nextHint then
			nextHint = clock + 0.2
			StationUI.hint(hintText(view, now))
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Feedback from the server

local function onFx(station: any, event: any, data: any)
	if station ~= "Fryer" or typeof(data) ~= "table" then
		return
	end
	if event == "Say" and typeof(data.Text) == "string" then
		say(data.Text)
	elseif event == "Boxed" then
		local view = myView()
		local fillPart = if view then partIn(view.Kit, "Fill") else nil
		if not fillPart then
			return
		end
		local score = num(data.Score) or 0
		local result = if typeof(data.Result) == "table" then data.Result else {}
		local ticket = State.ticket(num(data.Ticket))
		local spec = if ticket then ticket.Order.Fries else nil
		local parts = ""
		if spec and typeof(result.Cook) == "number" and typeof(result.Salt) == "number" and typeof(result.Fill) == "number" then
			local cookScore = Scoring.near(result.Cook, 1, bandOf(result.Kind), FR.Zero, FR.Burnt)
			local saltScore = Scoring.near(result.Salt, SALT_TARGETS[spec.Salt] or 1, FR.SaltBand, FR.SaltBand + 1)
			local fillScore = Scoring.near(result.Fill, 1, FR.FillBand, FR.FillZero)
			if result.Fill > FR.Spill then
				fillScore = math.min(fillScore, 40)
			end
			parts = string.format("Cook %d · Salt %d · Fill %d", math.floor(cookScore + 0.5), math.floor(saltScore + 0.5), math.floor(fillScore + 0.5))
			if result.Size ~= spec.Size then
				parts ..= " · wrong carton"
			end
		end
		local at = fillPart.Position + Vector3.new(0, FILL_BOX.Y / 2 + 1, 0)
		if score >= 95 then
			pop(at, "★ PERFECT ★", C.Gold, 30, parts, F.Bold)
		elseif score >= 85 then
			pop(at, "Great fries!", C.Olive, 26, parts)
		elseif score >= 65 then
			pop(at, "Boxed", Theme.scoreColor(score), 24, parts)
		else
			pop(at, "Could be better", Theme.scoreColor(score), 22, parts)
		end
		saltHold = nil
		fillHold = nil
	end
end

-------------------------------------------------------------------------------------------------
-- Coming and going

local function onStation(station: string?)
	local now = station == "Fryer"
	if now == atFryer then
		return
	end
	if not now then
		endHold()
	end
	atFryer = now
	if not atFryer then
		setHand(nil)
		highlight.Adornee = nil
		highlight.Enabled = false
		badge.Visible = false
		dropMeter(saltMeter)
		saltMeter = nil
		dropMeter(fillMeter)
		fillMeter = nil
		for _, view in views do
			for _, b in view.Baskets do
				dropMeter(b.Meter)
				b.Meter = nil
				b.Warned = false
			end
		end
		if saltFx then
			setRate(saltFx.Emitter, 0)
		end
		if scoopFx then
			setRate(scoopFx.Emitter, 0)
		end
	else
		scan()
	end
end

function FryerController.init()
	fryerRemote = Remotes.get("Fryer")
	playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	highlight = Instance.new("Highlight")
	highlight.Name = "FryerHover"
	highlight.FillColor = C.Gold
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = Color3.fromRGB(255, 236, 160)
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace
	badgeGui = Kit.screen("FryerCursor", 8)
	badge = Kit.label(badgeGui, "", { Size = UDim2.fromOffset(34, 34), TextSize = 26, Visible = false, ZIndex = 5 })
end

function FryerController.start()
	makePanel()
	StationUI.onInput("Fryer", onInput)
	StationUI.Changed:Connect(onStation)
	Remotes.get("StationFx").OnClientEvent:Connect(onFx)
	RunService.RenderStepped:Connect(onRender)
	task.spawn(function()
		while true do
			local ok, err = pcall(scan)
			if not ok then
				warn("[FryerController] " .. tostring(err))
			end
			task.wait(if atFryer then 0.5 else 1.5)
		end
	end)
	onStation(StationUI.current())
end

return FryerController
