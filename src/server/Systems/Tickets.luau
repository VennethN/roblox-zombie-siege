--!strict
-- The diner's tickets (docs/CONTRACT.md, "Tickets"). When the owner takes an order at the register,
-- Systems/Service opens a ticket here; the stations then record each finished part of it (Tickets.setPart):
-- the Build station the grill and build parts when it wraps a burger, the Fryer the fries, the Drinks
-- station the drink. A ticket is Ready once every part its order needs is in (Orders.stations), and Service
-- serves it from the register.
--
-- What you see in the diner:
--   * A paper ticket prints and hangs on the ticket rail over the pass: its number, the customer and the
--     order in handwriting (Orders.describe), with a tick by each part as it's done and a READY stamp at the
--     end. When the rail is full, new tickets clip on in front of older ones.
--   * The finished parts (the wrapped burger, the fries carton, the cup) gather on the ticket's own red serve
--     tray on the pass, with a little tag over it ("#12 Gus", then "Ready"). The pass holds four trays; a
--     fifth waits in the warmer (out of sight) until a spot frees up. The customer takes the tray away when
--     they collect (Tickets.takeTray).
--
-- The owner's client gets the open tickets ("Tickets" remote, Types.Ticket) after every change. Its Done.Grill
-- also turns true while enough cooked patties for that ticket wait on the warming tray (Grill.tray), so the
-- grill tab stops asking for patties that are already cooked; Tickets.needs and Ready only count the parts
-- actually recorded.
--
-- Beyond the contract, for Service: Tickets.open, Tickets.serve, Tickets.takeTray, Tickets.cancel,
-- Tickets.clear, and ServerTicket.Patience (the waiting allowance shown on the ticket strip).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Customers = require(Shared.Config.Customers)
local Orders = require(Shared.Orders)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Signal)
local Types = require(Shared.Types)
local Theme = require(Shared.UI.Theme)
local Handles = require(script.Parent.Parent.World.Handles)
local Notify = require(script.Parent.Notify)
local Plots = require(script.Parent.Plots)

local Tickets = {}

export type Part = "Grill" | "Fryer" | "Build" | "Drinks"
export type ServerTicket = {
	Id: number,
	Name: string,
	Kind: string,
	Regular: string?,
	Order: Orders.Order,
	ArrivedAt: number,
	TakenAt: number,
	Parts: { [string]: { Result: any, Score: number } },
	State: "Waiting" | "Ready" | "Served",
	Patience: number, -- seconds after TakenAt before the waiting score starts to drop (beyond the contract)
}

-- What Service gives to open a ticket.
export type NewTicket = {
	Name: string,
	Kind: string,
	Regular: string?,
	Order: Orders.Order,
	ArrivedAt: number,
	TakenAt: number,
	Patience: number,
}

Tickets.Changed = Signal.new() -- (player: Player) after any change to the player's tickets

type Tray = {
	Model: Model,
	Base: BasePart,
	Spot: number, -- the pass spot it stands on (0: waiting in the warmer, out of sight)
	Tag: BillboardGui,
	TagText: TextLabel,
	TagBack: Frame,
}

type Paper = {
	Model: Model,
	Spot: number,
	Marks: { [string]: { TextLabel } }, -- part -> its tick on each face
	Stamps: { TextLabel },
}

type Entry = {
	Ticket: ServerTicket,
	Tray: Tray?,
	Paper: Paper?,
	Covered: boolean, -- Done.Grill shown from the warming tray
}

type Board = {
	Player: Player,
	Diner: Handles.DinerHandles,
	Open: { Entry }, -- Waiting and Ready tickets, in the order they were taken
	Handover: { [number]: Entry }, -- served, the tray still on the pass until the customer takes it
	NextId: number,
	PassUsed: { [number]: Entry }, -- pass spot -> the ticket whose tray stands there
	Rail: { [number]: { Entry } }, -- rail spot -> papers clipped there, oldest first
}

local IS_PART: { [string]: boolean } = { Grill = true, Fryer = true, Build = true, Drinks = true }
local COVER_POLL = 0.5 -- seconds between looks at the warming tray

local C = Theme.Colors
local F = Theme.Fonts
local TRAY_RED = Color3.fromRGB(196, 44, 52)
local TRAY_RIM = Color3.fromRGB(170, 34, 44)
local PAPER = Color3.fromRGB(252, 248, 236)
local CLIP = Color3.fromRGB(196, 200, 206)

local boards: { [Player]: Board } = {}
local systems: { [string]: any } = {}
local ticketsRemote: RemoteEvent? = nil
local warmer: Folder? = nil

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The parts an order needs, in the order its ticket lists them (Orders.describe: patty, burger, fries, drink).
local function partsOf(order: Orders.Order): { string }
	local out = { "Grill", "Build" }
	if order.Fries then
		table.insert(out, "Fryer")
	end
	if order.Drink then
		table.insert(out, "Drinks")
	end
	return out
end

local function isReady(ticket: ServerTicket): boolean
	for part, needed in Orders.stations(ticket.Order) do
		if needed and not ticket.Parts[part] then
			return false
		end
	end
	return true
end

local function liveFolder(diner: Handles.DinerHandles): Instance
	local live = diner.Model:FindFirstChild("Live")
	if live then
		return live
	end
	local made = Instance.new("Folder")
	made.Name = "Live"
	made.Parent = diner.Model
	return made
end

local function warmerFolder(): Folder
	local existing = warmer
	if existing and existing.Parent then
		return existing
	end
	local made = Instance.new("Folder")
	made.Name = "TraysInTheWarmer"
	made.Parent = ServerStorage
	warmer = made
	return made
end

-- (This module's own type Part, the parts of an order, hides Roblox's Part class here: hence the cast.)
local function prop(name: string, size: Vector3, color: Color3, cframe: CFrame, material: Enum.Material?): BasePart
	local part: BasePart = Instance.new("Part") :: any
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = true
	return part
end

-- A frame at `position` with X along the line of `spots` (the pass or the rail) and Y up.
local function lineFrame(spots: { CFrame }, position: Vector3, fallback: CFrame): CFrame
	local along = if #spots >= 2 then flat(spots[#spots].Position - spots[1].Position) else flat(fallback.RightVector)
	if along.Magnitude < 1e-3 then
		along = Vector3.xAxis
	end
	return CFrame.fromMatrix(position, along.Unit, Vector3.yAxis)
end

-- The smallest gap between neighbouring spots (or `fallback` with fewer than two).
local function spacing(spots: { CFrame }, fallback: number): number
	local best = math.huge
	for index = 2, #spots do
		best = math.min(best, (spots[index].Position - spots[index - 1].Position).Magnitude)
	end
	return if best < math.huge then best else fallback
end

-------------------------------------------------------------------------------------------------
-- Trays on the pass

local function traySize(diner: Handles.DinerHandles): (number, number)
	local width = math.clamp(spacing(diner.Pass, 4.4) - 0.3, 2.6, 4.4)
	return width, math.clamp(width * 0.66, 2, 2.9)
end

-- Where the middle of the tray's base goes at pass spot `spot` (0: out of sight in the warmer).
local function trayFrame(diner: Handles.DinerHandles, spot: number): CFrame
	local spots = diner.Pass
	local at = spots[spot]
	if not at then
		return CFrame.new(0, -500, 0)
	end
	return lineFrame(spots, at.Position, at) * CFrame.new(0, 0.06, 0)
end

local function setTag(tray: Tray, ticket: ServerTicket)
	local ready = ticket.State == "Ready"
	tray.TagText.Text = if ready then string.format("✓ #%d Ready", ticket.Id) else string.format("#%d %s", ticket.Id, ticket.Name)
	tray.TagBack.BackgroundColor3 = if ready then C.Olive else C.Cream
	tray.TagText.TextColor3 = if ready then C.White else C.Ink
end

local function buildTray(diner: Handles.DinerHandles, ticket: ServerTicket): Tray
	local width, depth = traySize(diner)
	local model = Instance.new("Model")
	model.Name = "Tray" .. ticket.Id
	local at = CFrame.new(0, -500, 0)
	local base = prop("Base", Vector3.new(width, 0.12, depth), TRAY_RED, at)
	base.Parent = model
	local rimHeight = 0.16
	for _, z in { -1, 1 } do
		prop("Rim", Vector3.new(width, rimHeight, 0.1), TRAY_RIM, at * CFrame.new(0, 0.06 + rimHeight / 2, z * (depth / 2 - 0.05))).Parent = model
	end
	for _, x in { -1, 1 } do
		prop("Rim", Vector3.new(0.1, rimHeight, depth - 0.2), TRAY_RIM, at * CFrame.new(x * (width / 2 - 0.05), 0.06 + rimHeight / 2, 0)).Parent = model
	end
	local liner = prop("Liner", Vector3.new(width - 0.4, 0.02, depth - 0.4), C.Cream, at * CFrame.new(0, 0.07, 0))
	liner.CastShadow = false
	liner.Parent = model
	model.PrimaryPart = base

	local tag = Instance.new("BillboardGui")
	tag.Name = "TrayTag"
	tag.Adornee = base
	tag.Size = UDim2.new(3.2, 0, 0.7, 0)
	tag.StudsOffset = Vector3.new(0, 2.2, 0)
	tag.MaxDistance = 45
	tag.LightInfluence = 0
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = C.Cream
	back.BackgroundTransparency = 0.05
	back.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.Linen
	stroke.Thickness = 1.5
	stroke.Parent = back
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = F.Bold
	text.TextScaled = true
	text.TextColor3 = C.Ink
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.14, 0)
	pad.PaddingBottom = UDim.new(0.14, 0)
	pad.PaddingLeft = UDim.new(0.08, 0)
	pad.PaddingRight = UDim.new(0.08, 0)
	pad.Parent = text
	text.Parent = back
	back.Parent = tag
	tag.Parent = model

	local tray: Tray = { Model = model, Base = base, Spot = 0, Tag = tag, TagText = text, TagBack = back }
	setTag(tray, ticket)
	return tray
end

-- Moves a tray (with whatever is on it) to pass spot `spot`, or into the warmer (0).
local function standTray(board: Board, tray: Tray, spot: number)
	tray.Spot = spot
	tray.Model:PivotTo(trayFrame(board.Diner, spot))
	tray.Model.Parent = if spot > 0 then liveFolder(board.Diner) else warmerFolder()
end

local function freePassSpot(board: Board): number
	for spot = 1, #board.Diner.Pass do
		if not board.PassUsed[spot] then
			return spot
		end
	end
	return 0
end

-- Brings trays waiting in the warmer out to free spots on the pass (oldest ticket first).
local function fillPass(board: Board)
	for _, entry in board.Open do
		local tray = entry.Tray
		if tray and tray.Spot == 0 then
			local spot = freePassSpot(board)
			if spot == 0 then
				return
			end
			board.PassUsed[spot] = entry
			standTray(board, tray, spot)
		end
	end
end

local function trayOf(board: Board, entry: Entry): Tray
	local existing = entry.Tray
	if existing then
		return existing
	end
	local tray = buildTray(board.Diner, entry.Ticket)
	entry.Tray = tray
	local spot = freePassSpot(board)
	if spot > 0 then
		board.PassUsed[spot] = entry
	else
		Notify.toast(board.Player, string.format("The pass is full: #%d is kept in the warmer until a tray spot frees up.", entry.Ticket.Id), "info")
	end
	standTray(board, tray, spot)
	return tray
end

local function releaseSpot(board: Board, entry: Entry)
	for spot, holder in board.PassUsed do
		if holder == entry then
			board.PassUsed[spot] = nil
		end
	end
end

-- The extent of a model's visible parts in `frame`'s space: the lowest and highest corners.
local function extents(model: Model, frame: CFrame): (Vector3?, Vector3?)
	local lo: Vector3? = nil
	local hi: Vector3? = nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 0.99 then
			local half = descendant.Size / 2
			for _, corner in {
				Vector3.new(half.X, half.Y, half.Z),
				Vector3.new(half.X, half.Y, -half.Z),
				Vector3.new(half.X, -half.Y, half.Z),
				Vector3.new(half.X, -half.Y, -half.Z),
				Vector3.new(-half.X, half.Y, half.Z),
				Vector3.new(-half.X, half.Y, -half.Z),
				Vector3.new(-half.X, -half.Y, half.Z),
				Vector3.new(-half.X, -half.Y, -half.Z),
			} do
				local p = frame:PointToObjectSpace(descendant.CFrame * corner)
				local low, high = lo, hi
				lo = if low then Vector3.new(math.min(low.X, p.X), math.min(low.Y, p.Y), math.min(low.Z, p.Z)) else p
				hi = if high then Vector3.new(math.max(high.X, p.X), math.max(high.Y, p.Y), math.max(high.Z, p.Z)) else p
			end
		end
	end
	return lo, hi
end

-- Cuts any joint between `model` and things outside it (a cup still welded to the fountain, say), so it
-- moves with its tray alone.
local function cutLoose(model: Model)
	local function outside(instance: Instance?): boolean
		return instance ~= nil and not instance:IsDescendantOf(model)
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			for _, joint in descendant:GetJoints() do
				local loose = false
				if joint:IsA("JointInstance") then
					loose = outside(joint.Part0) or outside(joint.Part1)
				elseif joint:IsA("WeldConstraint") then
					loose = outside(joint.Part0) or outside(joint.Part1)
				elseif joint:IsA("Constraint") then
					local a0, a1 = joint.Attachment0, joint.Attachment1
					loose = outside(if a0 then a0.Parent else nil) or outside(if a1 then a1.Parent else nil)
				end
				if loose then
					joint:Destroy()
				end
			end
		end
	end
end

-- Sets `model` on `surface` (a CFrame on the tray's top, Y up), centred on it and standing on it, shrunk to
-- fit within `room` studs across if it's bigger. It keeps the way it was turned (it comes upright from its
-- station; its pivot may be a part turned on its side, like a bun cylinder).
local function setOn(model: Model, surface: CFrame, room: number)
	cutLoose(model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		end
	end
	model:PivotTo(CFrame.new(surface.Position) * model:GetPivot().Rotation)
	local lo, hi = extents(model, surface)
	if not lo or not hi then
		return
	end
	local across = math.max(hi.X - lo.X, hi.Z - lo.Z)
	if across > room and across > 0 then
		local factor = math.max(0.5, room / across)
		local ok = pcall(function()
			model:ScaleTo(model:GetScale() * factor)
		end)
		if ok then
			lo, hi = extents(model, surface)
			if not lo or not hi then
				return
			end
		end
	end
	local low, high = lo :: Vector3, hi :: Vector3
	local shift = surface:VectorToWorldSpace(Vector3.new(-(low.X + high.X) / 2, -low.Y, -(low.Z + high.Z) / 2))
	model:PivotTo(model:GetPivot() + shift)
end

-- Puts a finished part's model on its ticket's tray: the burger on the left, fries at the back right, the
-- drink at the front right.
local function putOnTray(board: Board, entry: Entry, part: string, model: Model)
	local tray = trayOf(board, entry)
	local width, depth = traySize(board.Diner)
	local top = tray.Base.CFrame * CFrame.new(0, 0.08, 0)
	local burger = part == "Build"
	local x = if burger then -width * 0.2 else width * 0.3
	local z = if part == "Fryer" then -depth * 0.22 elseif part == "Drinks" then depth * 0.22 else 0
	local room = if burger then math.min(width * 0.56, depth - 0.2) else math.min(width * 0.36, depth * 0.48)
	setOn(model, top * CFrame.new(x, 0, z), room)
	model.Parent = tray.Model
end

-------------------------------------------------------------------------------------------------
-- Paper tickets on the rail

local function kindMark(ticket: ServerTicket): string
	if ticket.Regular then
		return "⭐"
	end
	local kind = Customers.get(ticket.Kind)
	local id = if kind then kind.Id else ""
	return if id == "critic" then "📝" elseif id == "celebrity" then "🕶️" elseif id == "kid" then "🧒" elseif id == "rusher" then "⏱️" else "🙂"
end

-- One printed face of a paper ticket; returns its ticks (by part) and its READY stamp.
local function paperFace(paper: BasePart, face: Enum.NormalId, ticket: ServerTicket): ({ [string]: TextLabel }, TextLabel)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Print" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 110
	gui.LightInfluence = 0.25
	gui.Parent = paper

	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.05, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.PaddingLeft = UDim.new(0.07, 0)
	pad.PaddingRight = UDim.new(0.07, 0)
	pad.Parent = root
	root.Parent = gui

	local function text(content: string, font: Enum.Font, color: Color3, position: UDim2, size: UDim2, align: Enum.TextXAlignment?): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Font = font
		label.Text = content
		label.TextColor3 = color
		label.TextScaled = true
		label.TextXAlignment = align or Enum.TextXAlignment.Left
		label.Position = position
		label.Size = size
		label.Parent = root
		return label
	end

	text("#" .. ticket.Id, F.Title, C.Terracotta, UDim2.fromScale(0, 0), UDim2.fromScale(0.62, 0.13))
	text(kindMark(ticket), F.Body, C.Ink, UDim2.fromScale(0.66, 0), UDim2.fromScale(0.34, 0.12), Enum.TextXAlignment.Right)
	text(ticket.Name, F.Hand, C.Ink, UDim2.fromScale(0, 0.13), UDim2.fromScale(1, 0.1))
	local rule = Instance.new("Frame")
	rule.BackgroundColor3 = C.Linen
	rule.BorderSizePixel = 0
	rule.Position = UDim2.fromScale(0, 0.245)
	rule.Size = UDim2.new(1, 0, 0, 2)
	rule.Parent = root

	local marks: { [string]: TextLabel } = {}
	local lines = Orders.describe(ticket.Order)
	local parts = partsOf(ticket.Order)
	local rowHeight = 0.5 / math.max(4, #lines)
	for index, line in lines do
		local y = 0.27 + (index - 1) * (rowHeight + 0.02)
		local mark = text("✓", F.Bold, C.Olive, UDim2.fromScale(0, y), UDim2.fromScale(0.13, rowHeight), Enum.TextXAlignment.Center)
		mark.TextTransparency = 1
		text(line, F.Hand, C.Ink, UDim2.fromScale(0.15, y), UDim2.fromScale(0.85, rowHeight))
		local part = parts[index]
		if part then
			marks[part] = mark
		end
	end

	local stamp = text("✓ READY", F.Bold, C.Olive, UDim2.fromScale(0.08, 0.83), UDim2.fromScale(0.84, 0.12), Enum.TextXAlignment.Center)
	stamp.Rotation = -8
	stamp.Visible = false
	local stampStroke = Instance.new("UIStroke")
	stampStroke.Color = C.Olive
	stampStroke.Thickness = 2
	stampStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stampStroke.Parent = stamp
	return marks, stamp
end

local function railSpotFor(board: Board): (number, number)
	local rail = board.Diner.TicketRail
	local best, bestCount = 1, math.huge
	for spot = 1, #rail do
		local count = #(board.Rail[spot] or {})
		if count < bestCount then
			best, bestCount = spot, count
		end
	end
	return best, if bestCount < math.huge then bestCount else 0
end

-- Prints the ticket and clips it to the rail (dropping in from just above).
local function hangPaper(board: Board, entry: Entry)
	local rail = board.Diner.TicketRail
	if not rail or #rail == 0 then
		return
	end
	local ticket = entry.Ticket
	local spot, layer = railSpotFor(board)
	local width = math.clamp(spacing(rail, 1.6) * 0.9, 0.9, 1.5)
	local height = width * 1.5
	local frame = lineFrame(rail, rail[spot].Position, rail[spot])
	local tilt = math.rad(((ticket.Id * 7) % 5 - 2) * 1.5)
	local hangAt = frame * CFrame.new(0, -0.05 - layer * 0.12, -layer * 0.05) * CFrame.Angles(0, 0, tilt)

	local model = Instance.new("Model")
	model.Name = "Ticket" .. ticket.Id
	local paper = prop("Paper", Vector3.new(width, height, 0.03), PAPER, hangAt * CFrame.new(0, -height / 2, 0))
	paper.CastShadow = false
	paper.Parent = model
	local clip = prop("Clip", Vector3.new(0.34, 0.16, 0.09), CLIP, hangAt * CFrame.new(0, -0.04, 0), Enum.Material.Metal)
	clip.CastShadow = false
	clip.Parent = model
	model.PrimaryPart = paper

	local marks: { [string]: { TextLabel } } = {}
	local stamps: { TextLabel } = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local faceMarks, stamp = paperFace(paper, face, ticket)
		for part, mark in faceMarks do
			local list = marks[part] or {}
			table.insert(list, mark)
			marks[part] = list
		end
		table.insert(stamps, stamp)
	end

	-- Drop in from just above.
	local lift = CFrame.new(0, 0.7, 0)
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	for _, part in { paper, clip } do
		local goal = part.CFrame
		part.CFrame = lift * goal
		TweenService:Create(part, info, { CFrame = goal }):Play()
	end
	model.Parent = liveFolder(board.Diner)

	local list = board.Rail[spot] or {}
	table.insert(list, entry)
	board.Rail[spot] = list
	entry.Paper = { Model = model, Spot = spot, Marks = marks, Stamps = stamps }
end

local function removePaper(board: Board, entry: Entry)
	local paper = entry.Paper
	if not paper then
		return
	end
	entry.Paper = nil
	local list = board.Rail[paper.Spot]
	if list then
		local index = table.find(list, entry)
		if index then
			table.remove(list, index)
		end
	end
	paper.Model:Destroy()
end

local function markPaper(entry: Entry, done: { [string]: boolean })
	local paper = entry.Paper
	if not paper then
		return
	end
	for part, marks in paper.Marks do
		for _, mark in marks do
			mark.TextTransparency = if done[part] then 0 else 1
		end
	end
	for _, stamp in paper.Stamps do
		stamp.Visible = entry.Ticket.State == "Ready"
	end
end

-------------------------------------------------------------------------------------------------
-- The board and the owner's copy

local function boardOf(player: Player, create: boolean): Board?
	local existing = boards[player]
	if existing or not create then
		return existing
	end
	local diner = Plots.of(player)
	if not diner or player.Parent ~= Players then
		return nil
	end
	local board: Board = {
		Player = player,
		Diner = diner,
		Open = {},
		Handover = {},
		NextId = 1,
		PassUsed = {},
		Rail = {},
	}
	boards[player] = board
	return board
end

local function findOpen(board: Board, id: any): (Entry?, number?)
	if typeof(id) ~= "number" then
		return nil, nil
	end
	for index, entry in board.Open do
		if entry.Ticket.Id == id then
			return entry, index
		end
	end
	return nil, nil
end

-- Which open tickets have their patties waiting on the warming tray: the oldest tickets first take what's
-- there (patties of their kind, as many as their burger needs).
local function coveredByTray(board: Board): { [number]: boolean }
	local out: { [number]: boolean } = {}
	local Grill = systems.Grill
	if typeof(Grill) ~= "table" or typeof(Grill.tray) ~= "function" then
		return out
	end
	local ok, tray = pcall(Grill.tray, board.Player)
	if not ok or typeof(tray) ~= "table" then
		return out
	end
	local cooked: { [string]: number } = {}
	for _, slot in tray :: { [any]: any } do
		local result = if typeof(slot) == "table" then slot.Result else nil
		local kind = if typeof(result) == "table" then result.Kind else nil
		if typeof(kind) == "string" then
			cooked[kind] = (cooked[kind] or 0) + 1
		end
	end
	for _, entry in board.Open do
		local ticket = entry.Ticket
		local burger = ticket.Order.Burger
		if ticket.State == "Waiting" and not ticket.Parts.Grill then
			local have = cooked[burger.Patty] or 0
			if have >= burger.Count then
				out[ticket.Id] = true
				cooked[burger.Patty] = have - burger.Count
			end
		end
	end
	return out
end

local function doneOf(entry: Entry): { [string]: boolean }
	local ticket = entry.Ticket
	return {
		Grill = ticket.Parts.Grill ~= nil or entry.Covered,
		Fryer = ticket.Parts.Fryer ~= nil,
		Build = ticket.Parts.Build ~= nil,
		Drinks = ticket.Parts.Drinks ~= nil,
	}
end

-- Sends the owner their open tickets and tells the server's listeners.
local function push(board: Board)
	local list: { Types.Ticket } = {}
	for _, entry in board.Open do
		local ticket = entry.Ticket
		local done = doneOf(entry)
		markPaper(entry, done)
		table.insert(list, {
			Id = ticket.Id,
			Name = ticket.Name,
			Kind = ticket.Kind,
			Regular = ticket.Regular,
			Order = ticket.Order,
			State = ticket.State,
			Done = { Grill = done.Grill, Fryer = done.Fryer, Build = done.Build, Drinks = done.Drinks },
			TakenAt = ticket.TakenAt,
			Patience = ticket.Patience,
		})
	end
	local remote = ticketsRemote
	if remote and board.Player.Parent == Players then
		remote:FireClient(board.Player, list)
	end
	Tickets.Changed:Fire(board.Player)
end

-- Re-reads the warming tray; true if what the tickets show changed.
local function refreshCover(board: Board): boolean
	local covered = coveredByTray(board)
	local changed = false
	for _, entry in board.Open do
		local now = covered[entry.Ticket.Id] == true
		if now ~= entry.Covered then
			entry.Covered = now
			changed = true
		end
	end
	return changed
end

local function destroyEntry(board: Board, entry: Entry)
	removePaper(board, entry)
	releaseSpot(board, entry)
	local tray = entry.Tray
	entry.Tray = nil
	if tray then
		tray.Model:Destroy()
	end
end

-------------------------------------------------------------------------------------------------
-- The contract

-- An open or just-served ticket of the player's, or nil.
function Tickets.get(player: Player, id: number): ServerTicket?
	local board = boardOf(player, false)
	if not board then
		return nil
	end
	local entry = findOpen(board, id)
	if entry then
		return entry.Ticket
	end
	local served = if typeof(id) == "number" then board.Handover[id] else nil
	return if served then served.Ticket else nil
end

-- The player's open tickets (Waiting and Ready), oldest first.
function Tickets.list(player: Player): { ServerTicket }
	local board = boardOf(player, false)
	local out: { ServerTicket } = {}
	if board then
		for _, entry in board.Open do
			table.insert(out, entry.Ticket)
		end
	end
	return out
end

-- Whether the ticket's order has `part` and it hasn't been made yet.
function Tickets.needs(player: Player, id: number, part: Part): boolean
	local board = boardOf(player, false)
	local entry = if board then findOpen(board, id) else nil
	if not entry or not IS_PART[part] then
		return false
	end
	local ticket = entry.Ticket
	return ticket.State == "Waiting" and Orders.stations(ticket.Order)[part] == true and ticket.Parts[part] == nil
end

-- Records a finished part of a ticket: its result and score (0-100). `model` (the wrapped burger, the
-- carton, the cup) goes onto the ticket's serve tray on the pass and belongs to Tickets from then on. When
-- every part the order needs is in, the ticket is Ready. Returns false (and leaves `model` alone) if the
-- ticket isn't open or doesn't need that part.
function Tickets.setPart(player: Player, id: number, part: Part, result: any, score: number, model: Model?): boolean
	local board = boardOf(player, false)
	local entry = if board then findOpen(board, id) else nil
	if not board or not entry or not Tickets.needs(player, id, part) then
		return false
	end
	local ticket = entry.Ticket
	local value = if typeof(score) == "number" and score == score then math.clamp(score, 0, 100) else 0
	ticket.Parts[part] = { Result = result, Score = value }
	if model and typeof(model) == "Instance" and model:IsA("Model") then
		local ok, err = pcall(putOnTray, board, entry, part, model)
		if not ok then
			warn("[Tickets] couldn't put #" .. ticket.Id .. "'s " .. part .. " on its tray: " .. tostring(err))
		end
	end
	if isReady(ticket) then
		ticket.State = "Ready"
		local tray = entry.Tray
		if tray then
			setTag(tray, ticket)
		end
	end
	push(board)
	return true
end

-------------------------------------------------------------------------------------------------
-- For Service

-- Opens a ticket for an order just taken at the register: prints it on the rail and tells the owner.
-- Returns nil if the player has no diner.
function Tickets.open(player: Player, info: NewTicket): ServerTicket?
	local board = boardOf(player, true)
	if not board then
		return nil
	end
	local ticket: ServerTicket = {
		Id = board.NextId,
		Name = info.Name,
		Kind = info.Kind,
		Regular = info.Regular,
		Order = info.Order,
		ArrivedAt = info.ArrivedAt,
		TakenAt = info.TakenAt,
		Parts = {},
		State = "Waiting",
		Patience = info.Patience,
	}
	board.NextId += 1
	local entry: Entry = { Ticket = ticket, Tray = nil, Paper = nil, Covered = false }
	table.insert(board.Open, entry)
	local ok, err = pcall(hangPaper, board, entry)
	if not ok then
		warn("[Tickets] couldn't print ticket #" .. ticket.Id .. ": " .. tostring(err))
	end
	refreshCover(board)
	push(board)
	return ticket
end

-- Serves a Ready ticket: it leaves the open list and the rail; its tray stays on the pass until the
-- customer takes it (Tickets.takeTray). False if it isn't Ready.
function Tickets.serve(player: Player, id: number): boolean
	local board = boardOf(player, false)
	if not board then
		return false
	end
	local entry, index = findOpen(board, id)
	if not entry or not index or entry.Ticket.State ~= "Ready" then
		return false
	end
	entry.Ticket.State = "Served"
	table.remove(board.Open, index)
	board.Handover[entry.Ticket.Id] = entry
	removePaper(board, entry)
	push(board)
	return true
end

-- Hands a served ticket's tray (with the food on it) to the caller, who owns it from then on. It is still
-- standing where it was on the pass (or at the first pass spot if it was in the warmer). Frees the spot.
function Tickets.takeTray(player: Player, id: number): Model?
	local board = boardOf(player, false)
	local entry = if board and typeof(id) == "number" then board.Handover[id] else nil
	if not board or not entry then
		return nil
	end
	board.Handover[id] = nil
	releaseSpot(board, entry)
	local tray = entry.Tray
	entry.Tray = nil
	if not tray then
		return nil
	end
	if tray.Spot == 0 then
		standTray(board, tray, 1)
	end
	tray.Tag:Destroy()
	fillPass(board)
	return tray.Model
end

-- Cancels a ticket (the customer walked out, or never came to collect): its paper and tray, food and all,
-- are thrown away.
function Tickets.cancel(player: Player, id: number): boolean
	local board = boardOf(player, false)
	if not board then
		return false
	end
	local open, index = findOpen(board, id)
	local entry: Entry
	if open and index then
		table.remove(board.Open, index)
		entry = open
	else
		local served = if typeof(id) == "number" then board.Handover[id] else nil
		if not served then
			return false
		end
		board.Handover[id] = nil
		entry = served
	end
	destroyEntry(board, entry)
	fillPass(board)
	push(board)
	return true
end

-- Throws away all of the player's tickets, trays and papers (the diner was released or the day reset).
function Tickets.clear(player: Player)
	local board = boards[player]
	if not board then
		return
	end
	boards[player] = nil
	for _, entry in board.Open do
		destroyEntry(board, entry)
	end
	for _, entry in board.Handover do
		destroyEntry(board, entry)
	end
	table.clear(board.Open)
	table.clear(board.Handover)
	local remote = ticketsRemote
	if remote and player.Parent == Players then
		remote:FireClient(player, {})
	end
	Tickets.Changed:Fire(player)
end

function Tickets.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	systems = ctx.Systems
	ticketsRemote = Remotes.get("Tickets")
end

function Tickets.start()
	Plots.Released:Connect(function(player: Player)
		Tickets.clear(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		Tickets.clear(player)
	end)
	-- Patties on the warming tray count towards the grill part on the owner's ticket strip.
	task.spawn(function()
		while true do
			task.wait(COVER_POLL)
			for _, board in boards do
				if #board.Open > 0 then
					local ok, changed = pcall(refreshCover, board)
					if ok and changed then
						push(board)
					end
				end
			end
		end
	end)
end

return Tickets
