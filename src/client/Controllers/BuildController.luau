--!strict
-- The build board on your screen (docs/DESIGN.md, "Build"; the server side is Systems/Build). This module:
--   * swings every diner's drop arm (and the piece it holds) from the arm's attributes with
--     Shared.Cooking.armOffset, so the arm you see is the arm that scores you;
--   * turns your clicks on the board's bins, bottles, warming tray, trash and wrap paper into "Build" actions,
--     and any click (or Space) while the arm holds a piece into a drop, sent with the exact moment you clicked;
--   * shows the drop at once: the piece falls from where the arm was and lands as far off centre as it was,
--     with a "Perfect!" pop for a dead-centre drop. The server's piece takes over when it arrives;
--   * draws sauce while you squeeze (a bottle over the stack, the stream and the zig-zag growing) and other
--     players' pieces falling and sauces flowing;
--   * fills the Build panel: what's in hand, a live swing meter with the gold centre, the sauce meter with its
--     gold target, the warming tray's patties (click one to pick it up), how centred the stack is, and the
--     Trash and Wrap buttons. With the Order Guide upgrade the next bin lights up.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Cooking)
local Scoring = require(Shared.Scoring)
local Orders = require(Shared.Orders)
local Remotes = require(Shared.Remotes)
local Menu = require(Shared.Config.Menu)
local StationsConfig = require(Shared.Config.Stations)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local State = require(script.Parent.Parent.State)
local StationUI = require(script.Parent.StationUI)

local BuildController = {}

local B = StationsConfig.Build
local G = StationsConfig.Grill
local C = Theme.Colors
local F = Theme.Fonts

local STATION = "Build"
local TAG_ARM = "Build_DropArm" -- Systems/Build tags
local TAG_BURGER = "Build_Burger"
local TAG_ROLE = "Build_Role"
local MAX_TILT = math.rad(9) -- as Systems/Build
local MAX_SQUEEZE = 3 -- as Systems/Build
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local BOUNCE_TIME = 0.12
local BOUNCE_HEIGHT = 0.07
local FALL_WINDOW = 0.8 -- pieces that landed longer ago than this just appear
local PREDICTION_TIMEOUT = 1.5 -- a drop the server never took: the arm swings on
local TRAY_CARDS = 8

-- The sauce zig-zag, exactly as Systems/Build draws it.
local DRIZZLE_HALF = 0.72
local DRIZZLE_LEGS = 6
local DRIZZLE_THICK = 0.1
local DRIZZLE_CORNERS: { Vector2 } = {}
for k = 0, DRIZZLE_LEGS do
	table.insert(DRIZZLE_CORNERS, Vector2.new(if k % 2 == 0 then -DRIZZLE_HALF else DRIZZLE_HALF, -DRIZZLE_HALF + k * 2 * DRIZZLE_HALF / DRIZZLE_LEGS))
end
for m = 1, DRIZZLE_LEGS do
	table.insert(DRIZZLE_CORNERS, Vector2.new(-DRIZZLE_HALF + m * 2 * DRIZZLE_HALF / DRIZZLE_LEGS, if m % 2 == 0 then DRIZZLE_HALF else -DRIZZLE_HALF))
end

-- The offset where a drop still scores 70 (the meter's teal zone).
local GOOD_OFFSET = B.Bullseye + 0.3 * (B.Miss - B.Bullseye)
local SHORT_DONENESS: { [string]: string } = { Rare = "Rare", Medium = "Med", Well = "Well" }

type ArmView = { Offset: number, Drawn: number?, ReleasedPick: number?, ReleasedAt: number }
type Fall = { From: CFrame, To: CFrame, Start: number, Duration: number }
type RolePart = { Part: BasePart, Role: string, Item: string? }
type TrayPatty = { Slot: number, Kind: string, A: number, B: number, Seasoned: boolean, Since: number, Position: Vector3 }
type SauceFx = { Model: Model, Bottle: { BasePart }, Stream: BasePart, Segments: { BasePart }, Tip: BasePart, Blob: BasePart }
type Squeeze = { Sauce: string, Start: number, Stop: number?, Base: number, Burger: Model, Board: CFrame, Layer: number, Center: number, Fx: SauceFx }
type Released = { Fx: SauceFx, Burger: Model, Board: CFrame, Layer: number, Center: number, Amount: number, At: number }
type Toss = { Model: Model, From: CFrame, To: Vector3, Start: number }
type Panel = {
	Title: TextLabel,
	Status: TextLabel,
	Track: Frame,
	Marker: Frame,
	ArmLabel: TextLabel,
	SauceMarker: Frame,
	SauceFill: Frame,
	SauceLabel: TextLabel,
	TrayLabel: TextLabel,
	Cards: { TextButton },
	CardSlots: { number },
	StackLabel: TextLabel,
	GuideLabel: TextLabel,
	Trash: TextButton,
	Wrap: TextButton,
}

local remote: RemoteEvent? = nil
local arms: { [Model]: ArmView } = {}
local burgers: { [Instance]: RBXScriptConnection } = {}
local falls: { [Instance]: Fall } = {}
local predicted: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local roles: { RolePart } = {}
local trayText = ""
local trayPatties: { TrayPatty } = {}
local squeeze: Squeeze? = nil
local released: { Released } = {}
local watched: { [Instance]: SauceFx } = {} -- other cooks' squeezes, drawn from their burger's attributes
local tosses: { Toss } = {}
local hiddenUntil: { [Instance]: number } = {} -- real models hidden while a toss plays
local lastSauce: string? = nil
local pendingPick = 0
local pendingBun = 0
local flashText: string? = nil
local flashUntil = 0
local shownHint: string? = nil
local lastDrop: { Offset: number, Clock: number }? = nil
local lastSqueeze: { Amount: number, Sauce: string, Clock: number }? = nil
local lastWrap: { Build: number, Grill: number }? = nil
local nextPanelRefresh = 0

local fxFolder: Folder
local aimDot: Part
local aimShadow: Part
local guide: Highlight
local tags: { BillboardGui } = {}
local panel: Panel

-------------------------------------------------------------------------------------------------
-- Small helpers

local function send(action: string, data: { [string]: any })
	local target = remote
	if target then
		target:FireServer(action, data)
	end
end

local function flash(text: string)
	flashText = text
	flashUntil = os.clock() + 2.2
end

local function localPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.Parent = parent
	return part
end

local function setHidden(model: Instance, hidden: boolean)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- Whether an arm, burger or role part belongs to your diner (Systems/Build stamps the diner's index on them).
local function mine(instance: Instance): boolean
	local index = instance:GetAttribute("Diner")
	if typeof(index) == "number" then
		return index == State.Player:GetAttribute("Plot")
	end
	local diner = State.diner()
	return diner ~= nil and instance:IsDescendantOf(diner)
end

local function myArm(): Model?
	for arm in arms do
		if arm.Parent and mine(arm) then
			return arm
		end
	end
	return nil
end

local function myBurger(): Model?
	for burger in burgers do
		if burger:IsA("Model") and burger.Parent and mine(burger) then
			return burger
		end
	end
	return nil
end

local function numberAttr(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function cframeAttr(instance: Instance, name: string): CFrame?
	local value = instance:GetAttribute(name)
	return if typeof(value) == "CFrame" then value else nil
end

-- What the arm holds, unless you already dropped it (and the server hasn't answered yet).
local function holdingOf(arm: Model): (string?, number?)
	local view = arms[arm]
	local holding = arm:GetAttribute("Holding")
	local pickedAt = arm:GetAttribute("PickedAt")
	if typeof(holding) == "string" and holding ~= "" and typeof(pickedAt) == "number" and (not view or view.ReleasedPick ~= pickedAt) then
		return holding, pickedAt
	end
	return nil, nil
end

-- Where a piece dropped at `offset` comes to rest (as Systems/Build).
local function landing(board: CFrame, top: number, offset: number): CFrame
	local lean = math.clamp(offset / B.Miss, -1, 1) * MAX_TILT
	return board * CFrame.new(offset, top, 0) * CFrame.Angles(0, 0, -lean)
end

local function placementScore(offset: number): number
	local off = math.abs(offset)
	if off <= B.Bullseye then
		return 100
	end
	return math.clamp(100 * (1 - (off - B.Bullseye) / (B.Miss - B.Bullseye)), 0, 100)
end

local function sauceScore(amount: number): number
	return Scoring.near(amount, 1, B.SauceBand, B.SauceZero)
end

local function dropVerdict(offset: number): (string, Color3, boolean)
	local score = placementScore(offset)
	if score >= 100 then
		return "Perfect!", C.Gold, true
	elseif score >= 70 then
		return "Nice!", C.Olive, false
	elseif score >= 30 then
		return "Off centre", C.Sky, false
	end
	return "Way off!", C.Berry, false
end

local function sauceVerdict(amount: number): (string, Color3, boolean)
	local score = sauceScore(amount)
	if score >= 90 then
		return "Perfect!", C.Gold, true
	elseif score >= 60 then
		return "Nice!", C.Olive, false
	elseif amount < 1 then
		return "Too little", C.Sky, false
	end
	return "Too much!", C.Berry, false
end

local function itemName(id: string?): string
	local item = Menu.get(id)
	return if item then item.Emoji .. " " .. item.Name else (id or "")
end

local function unlocked(id: string): boolean
	if State.unlocked()[id] then
		return true
	end
	local item = Menu.get(id)
	flash(string.format("🔒 %s unlocks at rank %d.", if item then item.Name else id, if item then item.Rank else 1))
	return false
end

-------------------------------------------------------------------------------------------------
-- Pops: a word that swells over the stack, rises and fades (with sparkles for the best ones)

local function pop(position: Vector3, text: string, color: Color3, sparkle: boolean)
	local anchor = localPart("Pop", Enum.PartType.Block, Vector3.one * 0.1, color, fxFolder)
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(position)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(240, 64)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.7, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local label = Kit.label(gui, text, {
		Size = UDim2.fromScale(1, 1),
		Font = F.Title,
		TextSize = if sparkle then 36 else 28,
		TextColor3 = color,
		TextStrokeColor3 = C.Ink,
		TextStrokeTransparency = 0.15,
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.35
	scale.Parent = label
	Kit.tween(scale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	Kit.tween(gui, 0.95, { StudsOffsetWorldSpace = Vector3.new(0, 1.8, 0) })
	task.delay(0.5, function()
		Kit.tween(label, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
	end)
	if sparkle then
		local attachment = Instance.new("Attachment")
		attachment.Parent = anchor
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(C.Gold)
		emitter.LightEmission = 0.7
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) })
		emitter.Lifetime = NumberRange.new(0.35, 0.6)
		emitter.Speed = NumberRange.new(4, 7)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Drag = 4
		emitter.Acceleration = Vector3.new(0, -6, 0)
		emitter.Rate = 0
		emitter.Parent = attachment
		emitter:Emit(20)
	end
	task.delay(1.1, function()
		anchor:Destroy()
	end)
end

-------------------------------------------------------------------------------------------------
-- Falls: a dropped piece accelerates down to its spot, then hops once

local function fallTime(from: CFrame, to: CFrame): number
	return math.clamp(0.12 + 0.09 * math.sqrt((from.Position - to.Position).Magnitude), 0.14, 0.32)
end

local function startFall(model: Model, from: CFrame, to: CFrame)
	falls[model] = { From = from, To = to, Start = os.clock(), Duration = fallTime(from, to) }
	model:PivotTo(from)
end

local function updateFalls()
	local clock = os.clock()
	for instance, fall in falls do
		local model = instance :: Model
		if not model.Parent then
			falls[instance] = nil
			continue
		end
		-- The server's resting place wins once it is known.
		local final = cframeAttr(model, "Final")
		if final then
			fall.To = final
		end
		local t = (clock - fall.Start) / fall.Duration
		if t < 1 then
			model:PivotTo(fall.From:Lerp(fall.To, t * t))
		else
			local hop = (clock - fall.Start - fall.Duration) / BOUNCE_TIME
			if hop < 1 then
				model:PivotTo(fall.To * CFrame.new(0, BOUNCE_HEIGHT * math.sin(math.pi * hop), 0))
			else
				model:PivotTo(fall.To)
				falls[instance] = nil
			end
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Sauce: a bottle over the stack, the stream, and the zig-zag drawn so far

local function newSauceFx(sauce: string): SauceFx
	local item = Menu.get(sauce)
	local color = if item then item.Color else C.Terracotta
	local cream = Color3.fromRGB(250, 246, 236)
	local model = Instance.new("Model")
	model.Name = "SauceFx"
	local bottle: { BasePart } = {
		localPart("Nozzle", Enum.PartType.Cylinder, Vector3.new(0.22, 0.1, 0.1), cream, model),
		localPart("Cap", Enum.PartType.Cylinder, Vector3.new(0.2, 0.3, 0.3), cream, model),
		localPart("Body", Enum.PartType.Cylinder, Vector3.new(0.8, 0.46, 0.46), color, model),
		localPart("Label", Enum.PartType.Cylinder, Vector3.new(0.3, 0.47, 0.47), cream, model),
	}
	local stream = localPart("Stream", Enum.PartType.Cylinder, Vector3.new(0.7, 0.06, 0.06), color, model)
	local tip = localPart("Tip", Enum.PartType.Ball, Vector3.one * DRIZZLE_THICK, color, model)
	local blob = localPart("Blob", Enum.PartType.Block, Vector3.one * 0.3, color, model)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = blob
	model.Parent = fxFolder
	return { Model = model, Bottle = bottle, Stream = stream, Segments = {}, Tip = tip, Blob = blob }
end

-- Draws `amount` of sauce lying `layer` high on the stack, centred `center` along the swing. `bottle` is the
-- bottle's transparency (0 while squeezing, fading to 1 after).
local function drawSauce(fx: SauceFx, board: CFrame, layer: number, center: number, amount: number, bottle: number)
	local at = board * CFrame.new(center, layer, 0)
	local legs = math.clamp(amount, 0, 2) * DRIZZLE_LEGS
	local drawn = math.ceil(legs)
	local y = DRIZZLE_THICK / 2 - 0.01
	local tip = DRIZZLE_CORNERS[1]
	for i = 1, 2 * DRIZZLE_LEGS do
		local segment = fx.Segments[i]
		local a, b = DRIZZLE_CORNERS[i], DRIZZLE_CORNERS[i + 1]
		if i <= drawn and a and b then
			local finish = a:Lerp(b, math.min(1, legs - (i - 1)))
			tip = finish
			local delta = Vector3.new(finish.X - a.X, 0, finish.Y - a.Y)
			if not segment then
				segment = localPart("Sauce", Enum.PartType.Cylinder, Vector3.one * DRIZZLE_THICK, fx.Tip.Color, fx.Model)
				fx.Segments[i] = segment
			end
			local part = segment :: BasePart
			if delta.Magnitude > 1e-3 then
				part.Size = Vector3.new(delta.Magnitude, DRIZZLE_THICK, DRIZZLE_THICK)
				part.CFrame = at * CFrame.fromMatrix(Vector3.new((a.X + finish.X) / 2, y, (a.Y + finish.Y) / 2), delta.Unit, Vector3.yAxis)
				part.Transparency = 0
			else
				part.Transparency = 1
			end
		elseif segment then
			segment.Transparency = 1
		end
	end
	fx.Tip.Transparency = if amount > 0 then 0 else 1
	fx.Tip.CFrame = at * CFrame.new(tip.X, y, tip.Y)
	if amount > 2 then
		local size = math.min(1, 0.25 + 0.35 * (amount - 2))
		fx.Blob.Size = Vector3.new(size, size * 0.4, size)
		fx.Blob.CFrame = at * CFrame.new(0, size * 0.18, 0)
		fx.Blob.Transparency = 0
		tip = Vector2.zero
	else
		fx.Blob.Transparency = 1
	end
	-- The bottle hangs upside down over the end of the line; the stream runs down from its nozzle.
	local nozzle = at * CFrame.new(tip.X, 0.75, tip.Y)
	local heights = { 0.11, 0.32, 0.82, 0.82 }
	for index, part in fx.Bottle do
		part.CFrame = nozzle * CFrame.new(0, heights[index], 0) * UPRIGHT
		part.Transparency = bottle
	end
	fx.Stream.CFrame = at * CFrame.new(tip.X, 0.4, tip.Y) * UPRIGHT
	fx.Stream.Transparency = if bottle < 0.05 then 0.05 else 1
end

local function clearReleased(burger: Model)
	for index = #released, 1, -1 do
		local entry = released[index]
		if entry.Burger == burger then
			entry.Fx.Model:Destroy()
			table.remove(released, index)
		end
	end
end

local function squeezeAmount(s: Squeeze, now: number): number
	local stop = s.Stop or now
	return s.Base + math.clamp(stop - s.Start, 0, MAX_SQUEEZE) * B.SqueezeRate
end

local function updateSauces(now: number)
	local clock = os.clock()
	local own = squeeze
	if own then
		if own.Burger.Parent then
			drawSauce(own.Fx, own.Board, own.Layer, own.Center, squeezeAmount(own, now), 0)
		else
			own.Fx.Model:Destroy()
			squeeze = nil
		end
	end
	for index = #released, 1, -1 do
		local entry = released[index]
		local age = clock - entry.At
		if age > 1.6 or not entry.Burger.Parent then
			entry.Fx.Model:Destroy()
			table.remove(released, index)
		else
			drawSauce(entry.Fx, entry.Board, entry.Layer, entry.Center, entry.Amount, math.clamp(age / 0.2, 0, 1))
		end
	end
	-- Other cooks' squeezes, from their burgers' attributes.
	for instance in burgers do
		local burger = instance :: Model
		local sauceAt = numberAttr(burger, "SauceAt", 0)
		local fx = watched[burger]
		local board = cframeAttr(burger, "Board")
		local sauce = burger:GetAttribute("Sauce")
		if sauceAt > 0 and board and typeof(sauce) == "string" and sauce ~= "" and not mine(burger) then
			if not fx then
				fx = newSauceFx(sauce)
				watched[burger] = fx
			end
			local amount = numberAttr(burger, "SauceAmount", 0) + math.clamp(now - sauceAt, 0, MAX_SQUEEZE) * B.SqueezeRate
			drawSauce(fx :: SauceFx, board, numberAttr(burger, "SauceTop", 0), numberAttr(burger, "SauceCenter", 0), amount, 0)
		elseif fx then
			fx.Model:Destroy()
			watched[burger] = nil
		end
	end
	for instance, fx in watched do
		if not burgers[instance] then
			fx.Model:Destroy()
			watched[instance] = nil
		end
	end
end

-------------------------------------------------------------------------------------------------
-- The arms

local function updateArms(now: number, dt: number)
	local clock = os.clock()
	for arm, view in arms do
		if not arm.Parent then
			continue
		end
		local pick = view.ReleasedPick
		if pick and clock - view.ReleasedAt > PREDICTION_TIMEOUT then
			-- The server never took that drop: the piece goes back on the arm.
			view.ReleasedPick = nil
			local held = arm:FindFirstChild("Held")
			if held and arm:GetAttribute("PickedAt") == pick then
				falls[held] = nil
				predicted[held] = nil
			end
		end
		local holding, pickedAt = holdingOf(arm)
		if holding and pickedAt then
			view.Offset = Cooking.armOffset(pickedAt, now, arm:GetAttribute("Steady") == true)
			if mine(arm) then
				pendingPick = 0
			end
		else
			view.Offset *= math.exp(-dt * 7)
			if math.abs(view.Offset) < 1e-3 then
				view.Offset = 0
			end
		end
		if view.Drawn ~= view.Offset then
			view.Drawn = view.Offset
			local carriage = arm:FindFirstChild("Carriage")
			local rest = cframeAttr(arm, "CarriageRest")
			if carriage and carriage:IsA("Model") and rest then
				carriage:PivotTo(rest * CFrame.new(view.Offset, 0, 0))
			end
		end
		if holding then
			local held = arm:FindFirstChild("Held")
			if held and held:IsA("Model") and not falls[held] then
				local rest = cframeAttr(held, "Rest")
				if rest then
					held:PivotTo(rest * CFrame.new(view.Offset, 0, 0))
				end
			end
		end
	end
end

-- The gold dot (the centre of the board on top of the stack) and the held piece's shadow, while you hold one.
local function updateAim()
	local arm = myArm()
	local burger = myBurger()
	local holding = if arm then holdingOf(arm) else nil
	local board = if arm then cframeAttr(arm, "Board") else nil
	if not arm or not burger or not holding or not board or StationUI.current() ~= STATION then
		aimDot.Transparency = 1
		aimShadow.Transparency = 1
		return
	end
	local top = numberAttr(burger, "Top", 0)
	local item = Menu.get(holding)
	local width = if item then item.Width * 0.9 else 2
	local view = arms[arm]
	aimDot.CFrame = board * CFrame.new(0, top + 0.03, 0) * UPRIGHT
	aimDot.Transparency = 0.1
	aimShadow.Size = Vector3.new(0.02, width, width)
	aimShadow.CFrame = board * CFrame.new(if view then view.Offset else 0, top + 0.02, 0) * UPRIGHT
	aimShadow.Transparency = 0.72
end

-------------------------------------------------------------------------------------------------
-- Tosses: what you throw away flies into the trash, shrinking

local function toss(model: Model, target: Vector3)
	local copy = model:Clone()
	-- The copy is just for show: it mustn't count as a burger.
	for _, tag in copy:GetTags() do
		copy:RemoveTag(tag)
	end
	copy.Parent = fxFolder
	setHidden(copy, false)
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	setHidden(model, true)
	hiddenUntil[model] = os.clock() + 1.2
	table.insert(tosses, { Model = copy, From = model:GetPivot(), To = target, Start = os.clock() })
end

local function updateTosses()
	local clock = os.clock()
	for index = #tosses, 1, -1 do
		local entry = tosses[index]
		local t = (clock - entry.Start) / 0.42
		if t >= 1 then
			entry.Model:Destroy()
			table.remove(tosses, index)
		else
			local position = entry.From.Position:Lerp(entry.To, t) + Vector3.new(0, 1.4 * math.sin(math.pi * t), 0)
			pcall(function()
				entry.Model:ScaleTo(math.max(0.08, 1 - 0.85 * t))
			end)
			entry.Model:PivotTo(CFrame.new(position) * entry.From.Rotation * CFrame.Angles(t * 2.4, 0, t * 1.2))
		end
	end
	for model, deadline in hiddenUntil do
		if not model.Parent then
			hiddenUntil[model] = nil
		elseif clock > deadline then
			-- The server kept it after all.
			hiddenUntil[model] = nil
			setHidden(model, false)
		end
	end
end

-------------------------------------------------------------------------------------------------
-- What was clicked

-- Your board's bins, bottles, trash and wrap (tagged by Systems/Build).
local function scanRoles()
	table.clear(roles)
	local plot = State.Player:GetAttribute("Plot")
	for _, instance in CollectionService:GetTagged(TAG_ROLE) do
		if instance:IsA("BasePart") and instance:GetAttribute("BuildDiner") == plot then
			local role = instance:GetAttribute("BuildRole")
			if typeof(role) == "string" then
				local item = instance:GetAttribute("BuildItem")
				table.insert(roles, { Part = instance, Role = role, Item = if typeof(item) == "string" then item else nil })
			end
		end
	end
end

local function distanceToPart(part: BasePart, point: Vector3): number
	local relative = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local clamped = Vector3.new(math.clamp(relative.X, -half.X, half.X), math.clamp(relative.Y, -half.Y, half.Y), math.clamp(relative.Z, -half.Z, half.Z))
	return (relative - clamped).Magnitude
end

-- The role of what was clicked ("Bun", "Bin", "Sauce", "Trash", "Wrap" or "Patty"), its item, and the tray
-- slot for a patty.
local function roleAt(part: BasePart?, position: Vector3?): (string?, string?, number?)
	local node: Instance? = part
	for _ = 1, 4 do
		if not node then
			break
		end
		local role = node:GetAttribute("BuildRole")
		if typeof(role) == "string" then
			local item = node:GetAttribute("BuildItem")
			return role, if typeof(item) == "string" then item else nil, nil
		end
		-- A patty on the warming tray (or its spot): Systems/Grill marks them with the tray slot.
		local traySlot = node:GetAttribute("Tray")
		if typeof(traySlot) == "number" then
			local kind = node:GetAttribute("Kind")
			return "Patty", if typeof(kind) == "string" then kind else nil, traySlot
		end
		node = node.Parent
	end
	if not position then
		return nil, nil, nil
	end
	local bestPatty: TrayPatty? = nil
	local pattyDistance = 1.3
	for _, patty in trayPatties do
		if patty.Position ~= Vector3.zero then
			local distance = (patty.Position - position).Magnitude
			if distance < pattyDistance then
				bestPatty, pattyDistance = patty, distance
			end
		end
	end
	if bestPatty then
		return "Patty", bestPatty.Kind, bestPatty.Slot
	end
	local bestRole: RolePart? = nil
	local roleDistance = 0.75
	for _, entry in roles do
		if entry.Part.Parent then
			local distance = distanceToPart(entry.Part, position)
			if distance < roleDistance then
				bestRole, roleDistance = entry, distance
			end
		end
	end
	if bestRole then
		return bestRole.Role, bestRole.Item, nil
	end
	return nil, nil, nil
end

local function rolePart(role: string, item: string?): BasePart?
	for _, entry in roles do
		if entry.Role == role and entry.Item == item and entry.Part.Parent then
			return entry.Part
		end
	end
	return nil
end

-------------------------------------------------------------------------------------------------
-- Actions

local function burgerClosed(burger: Model): boolean
	return burger:GetAttribute("Closed") == true
end

local function startBurger(bun: string)
	local ticket = StationUI.selected(STATION)
	local info = State.ticket(ticket)
	if not ticket or not info then
		flash("Pick a ticket along the top first.")
		return
	end
	if info.Done.Build then
		flash("This ticket's burger is done: pick another ticket.")
		return
	end
	if os.clock() - pendingBun > 0.6 and unlocked(bun) then
		pendingBun = os.clock()
		send("Bun", { Bun = bun, Ticket = ticket })
	end
end

local function canPick(): boolean
	local burger = myBurger()
	if not burger then
		flash("Start with the bun: click the bun bin.")
		return false
	end
	if burgerClosed(burger) then
		flash("The top bun is on: click the wrap paper.")
		return false
	end
	if squeeze then
		return false
	end
	return os.clock() - pendingPick > 0.6
end

local function pick(item: string)
	if canPick() and unlocked(item) then
		pendingPick = os.clock()
		send("Pick", { Item = item })
	end
end

local function pickPatty(slot: number)
	if canPick() then
		pendingPick = os.clock()
		send("PickPatty", { Slot = slot })
	end
end

local function drop()
	local arm = myArm()
	if not arm then
		return
	end
	local holding, pickedAt = holdingOf(arm)
	local view = arms[arm]
	if not holding or not pickedAt or not view then
		return
	end
	local at = math.max(StationUI.now(), pickedAt)
	local offset = Cooking.armOffset(pickedAt, at, arm:GetAttribute("Steady") == true)
	send("Drop", { At = at })
	view.ReleasedPick = pickedAt
	view.ReleasedAt = os.clock()
	view.Offset = offset
	lastDrop = { Offset = offset, Clock = os.clock() }
	local held = arm:FindFirstChild("Held")
	local burger = myBurger()
	local board = cframeAttr(arm, "Board")
	local to: CFrame? = nil
	if burger and board then
		to = landing(board, numberAttr(burger, "Top", 0), offset)
	end
	if held and held:IsA("Model") then
		local rest = cframeAttr(held, "Rest")
		if rest and to then
			predicted[held] = true
			startFall(held, rest * CFrame.new(offset, 0, 0), to)
		end
	end
	if to then
		local text, color, sparkle = dropVerdict(offset)
		pop(to.Position, text, color, sparkle)
	end
end

local function startSqueeze(sauce: string)
	local burger = myBurger()
	if not burger then
		flash("Start with the bun: click the bun bin.")
		return
	end
	if burgerClosed(burger) then
		flash("The top bun is on: sauce goes under it.")
		return
	end
	local board = cframeAttr(burger, "Board")
	if squeeze or not board or not unlocked(sauce) then
		return
	end
	local at = StationUI.now()
	-- The same sauce again, straight after, tops up the same drizzle.
	local topUp = burger:GetAttribute("Sauce") == sauce
	squeeze = {
		Sauce = sauce,
		Start = at,
		Stop = nil,
		Base = if topUp then numberAttr(burger, "SauceAmount", 0) else 0,
		Burger = burger,
		Board = board,
		Layer = if topUp then numberAttr(burger, "SauceTop", 0) else numberAttr(burger, "Top", 0),
		Center = if topUp then numberAttr(burger, "SauceCenter", 0) else numberAttr(burger, "TopOffset", 0),
		Fx = newSauceFx(sauce),
	}
	lastSauce = sauce
	send("SauceStart", { Sauce = sauce, At = at })
end

local function stopSqueeze()
	local own = squeeze
	if not own then
		return
	end
	squeeze = nil
	local at = math.max(StationUI.now(), own.Start)
	own.Stop = at
	send("SauceStop", { At = at })
	local amount = squeezeAmount(own, at)
	lastSqueeze = { Amount = amount, Sauce = own.Sauce, Clock = os.clock() }
	table.insert(released, { Fx = own.Fx, Burger = own.Burger, Board = own.Board, Layer = own.Layer, Center = own.Center, Amount = amount, At = os.clock() })
	local text, color, sparkle = sauceVerdict(amount)
	pop((own.Board * CFrame.new(own.Center, own.Layer + 0.3, 0)).Position, text, color, sparkle)
end

local function trash()
	local arm = myArm()
	local target = if arm then arm:GetAttribute("TrashAt") else nil
	local holding = if arm then holdingOf(arm) else nil
	local held = if arm and holding then arm:FindFirstChild("Held") else nil
	if held and held:IsA("Model") then
		if typeof(target) == "Vector3" then
			toss(held, target)
		end
		send("Trash", {})
		return
	end
	local burger = myBurger()
	if not burger then
		return
	end
	if typeof(target) == "Vector3" then
		toss(burger, target)
	end
	send("Trash", {})
end

local function wrap()
	local burger = myBurger()
	if not burger then
		flash("There's no burger on the board.")
		return
	end
	if not burgerClosed(burger) then
		flash("Top bun first: click the bun bin, then drop it on.")
		return
	end
	send("Wrap", { Ticket = StationUI.selected(STATION) })
end

local function onInput(phase: StationUI.Phase, part: BasePart?, position: Vector3?, source: "Pointer" | "Key")
	if phase == "Up" then
		stopSqueeze()
		return
	end
	local arm = myArm()
	local holding = if arm then holdingOf(arm) else nil
	local role, item, slot = nil, nil, nil
	if source == "Pointer" then
		role, item, slot = roleAt(part, position)
	end
	if holding then
		-- Any click drops what the arm holds (except a click on the trash, which throws it away).
		if role == "Trash" then
			trash()
		else
			drop()
		end
		return
	end
	if source == "Key" then
		-- Space squeezes the sauce you used last.
		local sauce = lastSauce
		if sauce then
			startSqueeze(sauce)
		end
		return
	end
	if role == "Bun" and item then
		if myBurger() then
			pick(item)
		else
			startBurger(item)
		end
	elseif role == "Bin" and item then
		pick(item)
	elseif role == "Patty" and slot then
		pickPatty(slot)
	elseif role == "Sauce" and item then
		startSqueeze(item)
	elseif role == "Trash" then
		trash()
	elseif role == "Wrap" then
		wrap()
	end
end

-------------------------------------------------------------------------------------------------
-- Bin tags and the Order Guide

local function clearTags()
	for _, gui in tags do
		gui:Destroy()
	end
	table.clear(tags)
end

local function buildTags()
	clearTags()
	local open = State.unlocked()
	for _, entry in roles do
		local item = Menu.get(entry.Item)
		if item and (entry.Role == "Bun" or entry.Role == "Bin" or entry.Role == "Sauce") then
			local gui = Instance.new("BillboardGui")
			gui.Name = "Tag_" .. item.Id
			gui.Adornee = entry.Part
			gui.Size = UDim2.fromOffset(34, 34)
			gui.StudsOffsetWorldSpace = Vector3.new(0, entry.Part.Size.Y / 2 + 0.45, 0)
			gui.LightInfluence = 0
			gui.MaxDistance = 45
			local tile = Kit.icon(gui, item.Id, 30, nil, { Position = UDim2.fromOffset(2, 2) })
			if not open[item.Id] then
				tile.BackgroundTransparency = 0.45
				Kit.label(tile, "🔒", {
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.fromScale(1.15, 1.15),
					Size = UDim2.fromOffset(16, 16),
					TextScaled = true,
					ZIndex = 3,
				})
			end
			gui.Parent = fxFolder
			table.insert(tags, gui)
		end
	end
end

-- The ticket the board is working on: the burger's own, or the one picked along the top.
local function workingTicket(): number?
	local burger = myBurger()
	local id = if burger then burger:GetAttribute("Ticket") else nil
	if typeof(id) == "number" then
		return id
	end
	return StationUI.selected(STATION)
end

-- The next piece the ticket wants ("Wrap" once the top bun is on), matching what's on the board in order.
local function nextPiece(): string?
	local ticket = State.ticket(workingTicket())
	if not ticket then
		return nil
	end
	local sequence = Orders.buildSequence(ticket.Order.Burger)
	local burger = myBurger()
	if not burger then
		return sequence[1]
	end
	if burgerClosed(burger) then
		return "Wrap"
	end
	local items = burger:GetAttribute("Items")
	local index = 1
	for _, id in string.split(if typeof(items) == "string" then items else "", ",") do
		if id ~= "" and sequence[index] == id then
			index += 1
		end
	end
	return sequence[index] or "Wrap"
end

local function updateGuide(next: string?)
	local target: BasePart? = nil
	if next and State.owns("build_guide") and StationUI.current() == STATION then
		if next == "Wrap" then
			target = rolePart("Wrap", nil)
		else
			local item = Menu.get(next)
			if item then
				local burger = myBurger()
				if item.Category == "Bun" then
					target = rolePart("Bun", next)
				elseif item.Category == "Sauce" then
					target = rolePart("Sauce", next)
				elseif item.Category ~= "Patty" and burger then
					target = rolePart("Bin", next)
				end
			end
		end
	end
	if guide.Adornee ~= target then
		guide.Adornee = target
	end
	guide.Enabled = target ~= nil
end

-------------------------------------------------------------------------------------------------
-- The panel

local function parseTray(text: string)
	if text == trayText then
		return
	end
	trayText = text
	table.clear(trayPatties)
	for _, line in string.split(text, ";") do
		local field = string.split(line, "|")
		if #field >= 9 then
			table.insert(trayPatties, {
				Slot = tonumber(field[1]) or 0,
				Kind = field[2],
				A = tonumber(field[3]) or 0,
				B = tonumber(field[4]) or 0,
				Seasoned = field[5] == "1",
				Since = tonumber(field[6]) or 0,
				Position = Vector3.new(tonumber(field[7]) or 0, tonumber(field[8]) or 0, tonumber(field[9]) or 0),
			})
		end
	end
end

local function donenessName(value: number): string
	if value >= G.Burnt then
		return "Burnt"
	elseif value < G.Targets.Rare * 0.6 then
		return "Raw"
	end
	local best, bestDistance = "Medium", math.huge
	for _, name in Menu.Doneness do
		local distance = math.abs(value - Cooking.target(name))
		if distance < bestDistance then
			best, bestDistance = name, distance
		end
	end
	return SHORT_DONENESS[best] or best
end

local function zone(track: Frame, half: number, range: number, color: Color3, z: number)
	local frame = Kit.frame(track, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(math.clamp(half / range, 0, 1), 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = color,
		ZIndex = z,
	})
	Kit.corner(frame, 6)
end

local function buildPanel()
	local frame = StationUI.panel(STATION)
	local function line(y: number, height: number, props: { [string]: any }?): TextLabel
		local label = Kit.label(frame, "", {
			Position = UDim2.fromOffset(12, y),
			Size = UDim2.new(1, -24, 0, height),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextSize = 14,
		})
		if props then
			for key, value in props do
				(label :: any)[key] = value
			end
		end
		return label
	end
	local title = line(8, 26, { Font = F.Title, TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd })
	local status = line(36, 20, { Font = F.Bold, TextTruncate = Enum.TextTruncate.AtEnd })

	-- The swing meter: the arm's offset now, over zones for a perfect, good and scoring drop.
	local track = Kit.frame(frame, { Position = UDim2.fromOffset(12, 62), Size = UDim2.new(1, -24, 0, 24), BackgroundTransparency = 0, BackgroundColor3 = C.Linen, ClipsDescendants = false })
	Kit.corner(track, 8)
	zone(track, 2 * B.Miss, 2 * B.Swing, C.Sage, 2)
	zone(track, 2 * GOOD_OFFSET, 2 * B.Swing, C.Olive, 3)
	zone(track, 2 * B.Bullseye, 2 * B.Swing, C.Gold, 4)
	local marker = Kit.frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 6, 1, 10),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Ink,
		ZIndex = 6,
		Visible = false,
	})
	Kit.corner(marker, 3)
	local armLabel = line(88, 18, { TextSize = 13, TextColor3 = C.Muted })

	-- The sauce meter: 0 to 2, with the target (1) in the middle.
	local sauceTrack = Kit.frame(frame, { Position = UDim2.fromOffset(12, 112), Size = UDim2.new(1, -24, 0, 16), BackgroundTransparency = 0, BackgroundColor3 = C.Linen })
	Kit.corner(sauceTrack, 6)
	zone(sauceTrack, 2 * B.SauceZero, 2, C.Sage, 2)
	zone(sauceTrack, 2 * B.SauceBand, 2, C.Olive, 3)
	zone(sauceTrack, 2 * 0.25 * B.SauceBand, 2, C.Gold, 4)
	local sauceFill = Kit.frame(sauceTrack, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(0, 0, 0, 5),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Terracotta,
		ZIndex = 5,
	})
	Kit.corner(sauceFill, 3)
	local sauceMarker = Kit.frame(sauceTrack, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(0, 5, 1, 8),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Ink,
		ZIndex = 6,
		Visible = false,
	})
	Kit.corner(sauceMarker, 3)
	local sauceLabel = line(130, 18, { TextSize = 13, TextColor3 = C.Muted })

	-- The warming tray: click a patty to put it on the arm.
	local trayLabel = line(150, 18, { Font = F.Bold, TextSize = 13, Text = "Warming tray" })
	local grid = Kit.frame(frame, { Position = UDim2.fromOffset(12, 170), Size = UDim2.new(1, -24, 0, 86) })
	Kit.grid(grid, Vector2.new(64, 40), 6)
	local cards: { TextButton } = {}
	local slots: { number } = {}
	for index = 1, TRAY_CARDS do
		local card = Kit.button(grid, "", {
			LayoutOrder = index,
			Font = F.Bold,
			TextSize = 11,
			TextYAlignment = Enum.TextYAlignment.Bottom,
			Visible = false,
		}, function()
			local slot = slots[index]
			if slot then
				pickPatty(slot)
			end
		end, "secondary")
		local swatch = Kit.frame(card, {
			Name = "Swatch",
			Position = UDim2.fromOffset(5, 5),
			Size = UDim2.new(1, -10, 0, 12),
			BackgroundTransparency = 0,
			BackgroundColor3 = C.Linen,
		})
		Kit.corner(swatch, 5)
		local check = Kit.label(card, "", {
			Name = "Check",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -2, 0, -4),
			Size = UDim2.fromOffset(20, 20),
			Font = F.Bold,
			TextSize = 15,
			TextColor3 = C.Olive,
			ZIndex = 3,
		})
		check.TextStrokeTransparency = 0.6
		local padding = Instance.new("UIPadding")
		padding.PaddingBottom = UDim.new(0, 3)
		padding.Parent = card
		table.insert(cards, card)
	end

	local stackLabel = line(262, 18, { TextSize = 13 })
	local guideLabel = line(282, 18, { TextSize = 13, Font = F.Bold, TextColor3 = C.Olive })
	local trashButton = Kit.button(frame, "🗑️ Trash", { Position = UDim2.fromOffset(12, 306), Size = UDim2.fromOffset(132, 42), TextSize = 17 }, trash, "danger")
	local wrapButton = Kit.button(frame, "📦 Wrap", { Position = UDim2.new(1, -144, 0, 306), Size = UDim2.fromOffset(132, 42), TextSize = 17 }, wrap, "ghost")
	panel = {
		Title = title,
		Status = status,
		Track = track,
		Marker = marker,
		ArmLabel = armLabel,
		SauceMarker = sauceMarker,
		SauceFill = sauceFill,
		SauceLabel = sauceLabel,
		TrayLabel = trayLabel,
		Cards = cards,
		CardSlots = slots,
		StackLabel = stackLabel,
		GuideLabel = guideLabel,
		Trash = trashButton,
		Wrap = wrapButton,
	}
end

-- Which way the arm's swing runs across the screen (so the meter moves the same way as the arm).
local function screenSign(board: CFrame): number
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	return if camera.CFrame:VectorToObjectSpace(board.RightVector).X >= 0 then 1 else -1
end

local function contextHint(arm: Model?, burger: Model?, holding: string?): string
	if flashText and os.clock() < flashUntil then
		return flashText
	end
	if squeeze then
		return "Let go when the sauce meter hits the gold!"
	elseif holding then
		return "Click (or Space) when the piece is over the gold dot!"
	elseif not burger then
		if not StationUI.selected(STATION) then
			return "Pick a ticket along the top."
		end
		return "Click the bun bin for this ticket's bun to start the burger."
	elseif burgerClosed(burger) then
		return "Click the wrap paper (or 📦 Wrap) to send it to the tray."
	end
	return "Next: click a bin, a patty on the warming tray, or hold a sauce bottle."
end

-- The fast part of the panel: the meters, every frame.
local function updateMeters(now: number, arm: Model?, holding: string?, pickedAt: number?)
	local board = if arm then cframeAttr(arm, "Board") else nil
	local sign = if board then screenSign(board) else 1
	local clock = os.clock()
	local drop = lastDrop
	if holding and pickedAt and arm then
		local offset = Cooking.armOffset(pickedAt, now, arm:GetAttribute("Steady") == true)
		panel.Marker.Visible = true
		panel.Marker.Position = UDim2.fromScale(0.5 + sign * offset / (2 * B.Swing), 0.5)
		panel.Marker.BackgroundColor3 = C.Ink
		panel.ArmLabel.Text = "Drop it on the gold!"
		panel.ArmLabel.TextColor3 = C.Muted
	elseif drop and clock - drop.Clock < 2.5 then
		local text, color = dropVerdict(drop.Offset)
		panel.Marker.Visible = true
		panel.Marker.Position = UDim2.fromScale(0.5 + sign * drop.Offset / (2 * B.Swing), 0.5)
		panel.Marker.BackgroundColor3 = color
		panel.ArmLabel.Text = string.format("%s %d%% centred", text, math.floor(placementScore(drop.Offset) + 0.5))
		panel.ArmLabel.TextColor3 = color
	else
		panel.Marker.Visible = false
		panel.ArmLabel.Text = "The drop arm swings here."
		panel.ArmLabel.TextColor3 = C.Muted
	end
	local own = squeeze
	local last = lastSqueeze
	local amount: number? = nil
	local sauce: string? = nil
	if own then
		amount = squeezeAmount(own, now)
		sauce = own.Sauce
		panel.SauceLabel.Text = string.format("%s: %.2f · let go on the gold", itemName(sauce), amount)
		panel.SauceLabel.TextColor3 = C.Ink
	elseif last and clock - last.Clock < 3 then
		amount = last.Amount
		sauce = last.Sauce
		local text, color = sauceVerdict(last.Amount)
		panel.SauceLabel.Text = string.format("%s %.2f · %s", itemName(sauce), last.Amount, text)
		panel.SauceLabel.TextColor3 = color
	else
		panel.SauceLabel.Text = "Hold a bottle: let go on the gold (1.00)."
		panel.SauceLabel.TextColor3 = C.Muted
	end
	if amount then
		local item = Menu.get(sauce)
		local fraction = math.clamp(amount / 2, 0, 1)
		panel.SauceMarker.Visible = true
		panel.SauceMarker.Position = UDim2.fromScale(fraction, 0.5)
		panel.SauceFill.Size = UDim2.new(fraction, 0, 0, 5)
		panel.SauceFill.BackgroundColor3 = if item then item.Color else C.Terracotta
	else
		panel.SauceMarker.Visible = false
		panel.SauceFill.Size = UDim2.new(0, 0, 0, 5)
	end
end

-- The slow part: texts, the tray, the stack, the guide and the hint (a few times a second).
local function refreshPanel(now: number, arm: Model?, burger: Model?, holding: string?)
	local ticketId = workingTicket()
	local ticket = State.ticket(ticketId)
	panel.Title.Text = if ticket then string.format("🍔 Build · #%d %s", ticket.Id, ticket.Name) else "🍔 Build"
	if holding then
		panel.Status.Text = "On the arm: " .. itemName(holding)
	elseif squeeze then
		panel.Status.Text = "Squeezing: " .. itemName((squeeze :: Squeeze).Sauce)
	elseif burger then
		panel.Status.Text = if burgerClosed(burger) then "Top bun on: ready to wrap" else "On the board: pick the next piece"
	else
		panel.Status.Text = "The board is empty"
	end

	-- The warming tray.
	local spec = if ticket then ticket.Order.Burger else nil
	local lamp = State.owns("heat_lamp")
	for index, card in panel.Cards do
		local patty = trayPatties[index]
		if patty then
			local item = Menu.get(patty.Kind)
			local band = G.Band
			local info = Menu.Patties[patty.Kind]
			if info and info.Band then
				band = info.Band
			end
			local match = false
			if spec and spec.Patty == patty.Kind then
				local target = Cooking.target(spec.Doneness)
				match = Scoring.near(patty.A, target, band, G.Zero, G.Burnt) >= 60 and Scoring.near(patty.B, target, band, G.Zero, G.Burnt) >= 60
			end
			local cooling = not lamp and now - patty.Since > G.TrayGrace
			card.Visible = true
			card.Text = string.format("%s %s·%s", if item then item.Emoji else "🥩", donenessName(patty.A), donenessName(patty.B))
			local swatch = card:FindFirstChild("Swatch")
			if swatch and swatch:IsA("Frame") then
				swatch.BackgroundColor3 = Cooking.pattyColor(patty.Kind, patty.B)
			end
			local check = card:FindFirstChild("Check")
			if check and check:IsA("TextLabel") then
				check.Text = if match then "✓" elseif cooling then "🥶" else ""
				check.TextColor3 = if match then C.Olive else C.Sky
			end
			panel.CardSlots[index] = patty.Slot
		else
			card.Visible = false
			panel.CardSlots[index] = nil
		end
	end
	panel.TrayLabel.Text = if #trayPatties > 0 then string.format("Warming tray (%d): click one to pick it up", #trayPatties) else "Warming tray: empty (cook at the grill)"

	-- The stack so far.
	if burger then
		local count, total = 0, 0
		for _, child in burger:GetChildren() do
			local offset = child:GetAttribute("Offset")
			if typeof(offset) == "number" then
				count += 1
				total += placementScore(offset)
			end
		end
		panel.StackLabel.Text = string.format("Stack: %d pieces · %d%% centred", count, if count > 0 then math.floor(total / count + 0.5) else 100)
		panel.StackLabel.TextColor3 = C.Ink
	elseif lastWrap then
		local wrapped = lastWrap :: { Build: number, Grill: number }
		panel.StackLabel.Text = string.format("Last burger: build %d ★ · grill %d ★", wrapped.Build, wrapped.Grill)
		panel.StackLabel.TextColor3 = Theme.scoreColor(wrapped.Build)
	else
		panel.StackLabel.Text = ""
	end

	local next = nextPiece()
	updateGuide(next)
	if State.owns("build_guide") and next then
		panel.GuideLabel.Text = if next == "Wrap" then "Next: 📦 wrap it" else "Next: " .. itemName(next)
	else
		panel.GuideLabel.Text = ""
	end

	panel.Trash.Text = if holding then "🗑️ Trash piece" else "🗑️ Trash"
	Kit.restyle(panel.Wrap, if burger and burgerClosed(burger) then "good" else "ghost")

	local hint = contextHint(arm, burger, holding)
	if hint ~= shownHint then
		shownHint = hint
		StationUI.hint(hint)
	end
end

-------------------------------------------------------------------------------------------------
-- The loop

local function onFrame(dt: number)
	local now = Workspace:GetServerTimeNow()
	updateArms(now, dt)
	updateFalls()
	updateSauces(now)
	updateTosses()
	updateAim()
	if StationUI.current() ~= STATION then
		return
	end
	local arm = myArm()
	local burger = myBurger()
	local holding, pickedAt = nil, nil
	if arm then
		holding, pickedAt = holdingOf(arm)
		local tray = arm:GetAttribute("Tray")
		parseTray(if typeof(tray) == "string" then tray else "")
	end
	updateMeters(now, arm, holding, pickedAt)
	if os.clock() >= nextPanelRefresh then
		nextPanelRefresh = os.clock() + 0.15
		refreshPanel(now, arm, burger, holding)
	end
end

local function onStation(station: string?)
	if station == STATION then
		scanRoles()
		buildTags()
		shownHint = nil
		nextPanelRefresh = 0
		return
	end
	-- Stepping away lets go of the bottle.
	stopSqueeze()
	clearTags()
	guide.Enabled = false
	guide.Adornee = nil
end

-------------------------------------------------------------------------------------------------
-- Start-up

local function addArm(instance: Instance)
	if instance:IsA("Model") and not arms[instance] then
		arms[instance] = { Offset = 0, Drawn = nil, ReleasedPick = nil, ReleasedAt = 0 }
	end
end

local function removeArm(instance: Instance)
	if instance:IsA("Model") then
		arms[instance] = nil
	end
end

-- A piece arriving on a burger: falls from the arm (unless it's your own drop, already falling); a new
-- drizzle replaces the sauce you drew while squeezing.
local function onPiece(burger: Model, child: Instance)
	if not child:IsA("Model") then
		return
	end
	if child:GetAttribute("Amount") ~= nil then
		clearReleased(burger)
		return
	end
	if predicted[child] or falls[child] then
		return
	end
	local landedAt = child:GetAttribute("LandedAt")
	local fallFrom = child:GetAttribute("FallFrom")
	local final = cframeAttr(child, "Final")
	local board = cframeAttr(burger, "Board")
	if typeof(landedAt) ~= "number" or typeof(fallFrom) ~= "number" or not final or not board then
		return
	end
	if Workspace:GetServerTimeNow() - landedAt > FALL_WINDOW then
		return
	end
	startFall(child, board * CFrame.new(numberAttr(child, "Offset", 0), fallFrom, 0), final)
end

local function addBurger(instance: Instance)
	if not instance:IsA("Model") or burgers[instance] then
		return
	end
	local burger = instance
	burgers[burger] = burger.ChildAdded:Connect(function(child: Instance)
		onPiece(burger, child)
	end)
	for _, child in burger:GetChildren() do
		onPiece(burger, child)
	end
end

local function removeBurger(instance: Instance)
	local connection = burgers[instance]
	burgers[instance] = nil
	if connection then
		connection:Disconnect()
	end
	if instance:IsA("Model") then
		clearReleased(instance)
	end
end

function BuildController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BuildFx"
	fxFolder.Parent = Workspace
	aimDot = localPart("AimDot", Enum.PartType.Cylinder, Vector3.new(0.02, 0.28, 0.28), C.Gold, fxFolder)
	aimDot.Material = Enum.Material.Neon
	aimDot.Transparency = 1
	aimShadow = localPart("AimShadow", Enum.PartType.Cylinder, Vector3.new(0.02, 2, 2), Color3.new(0, 0, 0), fxFolder)
	aimShadow.Transparency = 1
	guide = Instance.new("Highlight")
	guide.Name = "OrderGuide"
	guide.FillColor = C.Gold
	guide.OutlineColor = C.Gold
	guide.FillTransparency = 0.55
	guide.OutlineTransparency = 0
	guide.DepthMode = Enum.HighlightDepthMode.Occluded
	guide.Enabled = false
	guide.Parent = fxFolder
	buildPanel()
end

function BuildController.start()
	remote = Remotes.get("Build")
	StationUI.onInput(STATION, onInput)
	StationUI.Changed:Connect(onStation)
	-- A rank-up unlocks bins: redraw their tags.
	local taggedRank = State.rank()
	State.ProfileChanged:Connect(function()
		local rank = State.rank()
		if rank ~= taggedRank then
			taggedRank = rank
			if StationUI.current() == STATION then
				buildTags()
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal(TAG_ARM):Connect(addArm)
	CollectionService:GetInstanceRemovedSignal(TAG_ARM):Connect(removeArm)
	for _, instance in CollectionService:GetTagged(TAG_ARM) do
		addArm(instance)
	end
	CollectionService:GetInstanceAddedSignal(TAG_BURGER):Connect(addBurger)
	CollectionService:GetInstanceRemovedSignal(TAG_BURGER):Connect(removeBurger)
	for _, instance in CollectionService:GetTagged(TAG_BURGER) do
		addBurger(instance)
	end
	Remotes.get("StationFx").OnClientEvent:Connect(function(station: any, event: any, data: any)
		if station ~= STATION or event ~= "Wrapped" or typeof(data) ~= "table" then
			return
		end
		local build = tonumber(data.Build) or 0
		local grill = tonumber(data.Grill) or 0
		lastWrap = { Build = build, Grill = grill }
		local arm = myArm()
		local board = if arm then cframeAttr(arm, "Board") else nil
		if board then
			pop((board * CFrame.new(0, 1.2, 0)).Position, string.format("Wrapped! %d", build), Theme.scoreColor(build), build >= 95)
		end
		nextPanelRefresh = 0
	end)
	RunService.RenderStepped:Connect(onFrame)
	if StationUI.current() == STATION then
		onStation(STATION)
	end
end

return BuildController
