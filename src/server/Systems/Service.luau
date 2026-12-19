--!strict
-- The diner's day and its customers (docs/DESIGN.md, "A day", "Order", "Scoring", "Customers").
--
-- The day: the owner opens with the "Service" remote ("Open", the day bar's button) or the OPEN/CLOSED sign
-- by the door (its prompt; only the owner can use it). Economy.dayCustomers of the day's number come,
-- spaced by Economy.Arrival: a calm start, a rush in the middle, a calm end. About Regulars.Share of them
-- are named regulars (those unlocked at the diner's rank, each at most once a day), the rest passers-by of
-- the kinds unlocked at the rank, picked by weight (critics and celebrities at most Kind.Day a day). Once
-- everyone has come, the day is Closing; when the last one has been served or has left, it closes: the
-- wage is paid, records are kept, the next day's number is saved, and the owner gets the summary. The
-- owner sees the day as it goes ("Day" remote, Types.DayState) and the sign says OPEN, CLOSING or CLOSED.
--
-- A customer's visit: they appear on the street, walk in by the Approach points and join the line (it
-- runs from the register back out of the door when it's long), stepping up as it moves. At the front they
-- wait for the owner, working the register, to take their order ("Register" "Take"): a ticket prints
-- (Tickets.open, with their regular's favourite or an order for their kind), they say their line, then sit
-- on a free waiting seat (only the seats the diner owns) or stand by the door, showing their order and a
-- patience bar. When the owner serves their Ready ticket ("Service" "Serve" { Ticket }), they come to the
-- pickup spot, take the tray, and rate the visit: the waiting score (Scoring.waiting, with their kind's
-- patience stretched by the diner's comfort) and the score of each part their order needed are weighed by
-- their kind (Scoring.total), and they tip (Scoring.tip, with a regular's loyalty badge bonus) and give
-- rank XP (Scoring.xp). The owner gets the rating ("Rated"), food critics also write a review ("Review"),
-- and regulars add the visit to their loyalty (Progression.meetRegular). Then they leave by the Exit points.
-- Someone who waits far too long (WALKOUT times their allowance after ordering, or a long while in line)
-- walks out: their ticket is thrown away, there's no tip and a little rank XP is lost.
--
-- To the owner's ServiceUI, beyond the contract's remotes, go "StationFx" ("Register", event, data) events:
--   "Front" { Present, Ready, Name?, Kind?, Regular?, Badge?, Line }: who is at the front of the line;
--   "Said" { Ticket, Name, Kind, Regular?, Line, Order }: an order just taken, and what the customer said;
--   "Walkout" { Name, Kind, Regular?, Ticket? }: a customer gave up and left.
-- Also "Service" "Rename" { Name } (3 to 24 letters, filtered for everyone) and "GoHome" (back to the
-- diner's Home). Everything is cleaned up when the diner is released or the owner leaves.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Customers = require(Shared.Config.Customers)
local Economy = require(Shared.Config.Economy)
local Menu = require(Shared.Config.Menu)
local Regulars = require(Shared.Config.Regulars)
local Reviews = require(Shared.Config.Reviews)
local StationsConfig = require(Shared.Config.Stations)
local Orders = require(Shared.Orders)
local Remotes = require(Shared.Remotes)
local Scoring = require(Shared.Scoring)
local Types = require(Shared.Types)
local Theme = require(Shared.UI.Theme)
local Util = require(Shared.Util)
local Handles = require(script.Parent.Parent.World.Handles)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)
local Wallet = require(script.Parent.Wallet)
local Progression = require(script.Parent.Progression)
local Plots = require(script.Parent.Plots)
local Tickets = require(script.Parent.Tickets)
local Stations = require(script.Parent.Stations)
local CustomerNPC = require(script.Parent.CustomerNPC)
local CustomerRoutes = require(script.Parent.CustomerRoutes)

local Service = {}

local WALK = 8 -- studs a second, walking in the diner
local STROLL = 7 -- along the street
local SHUFFLE = 5.5 -- stepping up in line
local SAY_TIME = 2.6 -- seconds a customer's bubble shows what they said when ordering
local STEP_AWAY = 0.6 -- seconds they stay at the register after ordering before going to wait
local WALKOUT = 2.5 -- a customer walks out once their wait passes this many times their allowance
local LINE_LIMIT = 2 -- ... or once their time in line passes this many times (line grace + wait base) x patience
local WALKOUT_XP = 15 -- rank XP lost to a walkout
local HAPPY = 70 -- a regular's total from which they say their Happy line
local TICK = 0.25 -- seconds between patience updates
local NAME_LIMITS = { 3, 24 }

local W = StationsConfig.Waiting
local C = Theme.Colors

type Phase = "Closed" | "Open" | "Closing"
type Step = "Arriving" | "Line" | "Front" | "Ordering" | "Waiting" | "Called" | "Collecting" | "Leaving"
type Outcome = "Served" | "Walkout" | "Lost"

type Customer = {
	Id: number,
	State: DinerState,
	Name: string,
	Kind: Customers.Kind,
	Regular: Regulars.Regular?,
	Badge: string?, -- their loyalty badge when they came in
	Step: Step,
	Outcome: Outcome?,
	Gone: boolean, -- removed from the world (their thread stops)
	NPC: CustomerNPC.NPC?,
	Patience: number, -- their kind's patience, stretched by the diner's comfort
	JoinedAt: number?, -- server time they took their place in line
	TakenAt: number?,
	ServedAt: number?,
	Ticket: number?,
	Record: Tickets.ServerTicket?, -- their ticket once served (its parts are scored)
	Order: Orders.Order?,
	Allowance: number, -- seconds of waiting after ordering before the waiting score drops
	Spot: number?, -- their place along Routes.Line while in line
	Faced: number?, -- the line place they last turned to face from
	Mood: string?, -- the face shown in line
	Seat: number?,
	Seated: boolean,
	Standing: number?,
	Face: string, -- their order as emoji, for the bubble
}

type StationSum = { Sum: number, Count: number }

type DinerState = {
	Player: Player,
	Diner: Handles.DinerHandles,
	Routes: CustomerRoutes.Routes,
	Phase: Phase,
	Day: number,
	Expected: number,
	Arrived: number,
	Served: number,
	Walkouts: number,
	Tips: number,
	XP: number,
	Totals: { number },
	ByStation: { [string]: StationSum },
	RankBefore: number,
	Plan: { boolean }, -- which arrivals are regulars
	Today: { Customer }, -- the day's customers, in arrival order
	Present: { [Customer]: boolean }, -- everyone standing in the world (until they fade away)
	Line: { Customer }, -- waiting to order, front first
	ByTicket: { [number]: Customer },
	Seats: { [number]: Customer },
	Standing: { [number]: number }, -- standing spot -> how many stand there
	Pickup: Customer?, -- who is collecting at the pickup spot
	RegularsToday: { [string]: boolean },
	KindsToday: { [string]: number },
	NamesToday: { [string]: boolean },
	Rng: Random,
	Token: number, -- changes whenever the day starts or stops (the arrivals loop checks it)
	FrontKey: string?, -- the last "Front" sent
}

type SignFace = { Board: Frame, State: TextLabel, Sub: TextLabel }

local diners: { [Player]: DinerState } = {}
local signFaces: { [number]: { SignFace } } = {}
local signPrompts: { [number]: ProximityPrompt } = {}
local lastAction: { [Player]: { [string]: number } } = {}
local renaming: { [Player]: boolean } = {}
local world: Handles.WorldHandles? = nil
local nextCustomerId = 0

local dayRemote: RemoteEvent? = nil
local ratedRemote: RemoteEvent? = nil
local summaryRemote: RemoteEvent? = nil
local reviewRemote: RemoteEvent? = nil
local fxRemote: RemoteEvent? = nil

-------------------------------------------------------------------------------------------------
-- Helpers

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function round(n: number): number
	return math.floor(n + 0.5)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function allow(player: Player, key: string, gap: number): boolean
	local map = lastAction[player]
	if not map then
		map = {}
		lastAction[player] = map
	end
	local clock = os.clock()
	local last = map[key]
	if last and clock - last < gap then
		return false
	end
	map[key] = clock
	return true
end

local function isOwner(player: Player, state: DinerState): boolean
	return diners[player] == state and player.Parent == Players
end

local function dinerName(player: Player): string
	local profile = Data.get(player)
	return if profile then profile.Name else player.DisplayName .. "'s Diner"
end

local function badgeEmoji(name: string?): string
	return if name == "Gold" then "🥇" elseif name == "Silver" then "🥈" elseif name == "Bronze" then "🥉" else ""
end

local function send(remote: RemoteEvent?, player: Player, ...: any)
	if remote and player.Parent == Players then
		remote:FireClient(player, ...)
	end
end

local function fx(player: Player, event: string, data: { [string]: any })
	send(fxRemote, player, "Register", event, data)
end

-- What a customer's order looks like in their bubble: 🍔 and maybe 🍟 and 🥤.
local function orderFace(order: Orders.Order): string
	return "🍔" .. (if order.Fries then "🍟" else "") .. (if order.Drink then "🥤" else "")
end

-- How a customer looks at a total.
local function reactionFace(total: number): string
	return if total >= 95 then "🤩" elseif total >= 80 then "😋" elseif total >= 60 then "🙂" elseif total >= 40 then "😕" else "😠"
end

-- The patience bar's colour: teal while within their allowance, then mustard, then red.
local function patienceColor(waited: number, allowance: number): Color3
	return if waited <= allowance then C.Olive elseif waited <= allowance * 1.75 then C.Gold else C.Berry
end

-- "medium beef burger", "double rare wagyu burger": what a critic says they ate.
local function burgerName(order: Orders.Order): string
	local burger = order.Burger
	local patty = Menu.get(burger.Patty)
	local word = if patty then string.lower((string.gsub(patty.Name, " Patty$", ""):gsub(" Fillet$", ""))) else burger.Patty
	local done = if burger.Doneness == "Well" then "well-done" else string.lower(burger.Doneness)
	local count = if burger.Count >= 3 then "triple " elseif burger.Count == 2 then "double " else ""
	return string.format("%s%s %s burger", count, done, word)
end

-------------------------------------------------------------------------------------------------
-- The sign by the door

-- The two big faces of a board, whichever way it was built.
local function bigFaces(part: BasePart): { Enum.NormalId }
	local size = part.Size
	if size.Z <= size.X and size.Z <= size.Y then
		return { Enum.NormalId.Front, Enum.NormalId.Back }
	elseif size.X <= size.Y then
		return { Enum.NormalId.Left, Enum.NormalId.Right }
	end
	return { Enum.NormalId.Top, Enum.NormalId.Bottom }
end

-- The sign's SurfaceGuis: the world's "SignGui", or one made on each big face.
local function signGuis(sign: BasePart): { SurfaceGui }
	local named = sign:FindFirstChild("SignGui")
	if named and named:IsA("SurfaceGui") then
		return { named }
	end
	local out: { SurfaceGui } = {}
	for _, face in bigFaces(sign) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "SignGui" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0.15
		gui.Parent = sign
		table.insert(out, gui)
	end
	return out
end

local function buildSign(diner: Handles.DinerHandles)
	local sign = diner.Sign
	if not sign then
		return
	end
	local faces: { SignFace } = {}
	for _, gui in signGuis(sign) do
		for _, child in gui:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local board = Instance.new("Frame")
		board.Name = "Board"
		board.AnchorPoint = Vector2.new(0.5, 0.5)
		board.Position = UDim2.fromScale(0.5, 0.5)
		board.Size = UDim2.fromScale(0.94, 0.88)
		board.BackgroundColor3 = C.Berry
		board.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.14, 0)
		round.Parent = board
		local stroke = Instance.new("UIStroke")
		stroke.Color = C.Cream
		stroke.Thickness = 5
		stroke.Parent = board
		board.Parent = gui
		local state = Instance.new("TextLabel")
		state.Name = "State"
		state.BackgroundTransparency = 1
		state.AnchorPoint = Vector2.new(0.5, 0)
		state.Position = UDim2.fromScale(0.5, 0.08)
		state.Size = UDim2.fromScale(0.9, 0.56)
		state.Font = Theme.Fonts.Title
		state.TextScaled = true
		state.TextColor3 = C.Cream
		state.Text = "CLOSED"
		state.Parent = board
		local sub = Instance.new("TextLabel")
		sub.Name = "Sub"
		sub.BackgroundTransparency = 1
		sub.AnchorPoint = Vector2.new(0.5, 0)
		sub.Position = UDim2.fromScale(0.5, 0.66)
		sub.Size = UDim2.fromScale(0.86, 0.24)
		sub.Font = Theme.Fonts.Bold
		sub.TextScaled = true
		sub.TextColor3 = C.Cream
		sub.Text = ""
		sub.Parent = board
		table.insert(faces, { Board = board, State = state, Sub = sub })
	end
	signFaces[diner.Index] = faces
end

local function paintSign(index: number, phase: Phase, owned: boolean, day: number)
	for _, face in signFaces[index] or {} do
		face.Board.BackgroundColor3 = if phase == "Open" then C.Olive elseif phase == "Closing" then C.Gold else C.Berry
		face.State.Text = if phase == "Open" then "OPEN" elseif phase == "Closing" then "CLOSING" else "CLOSED"
		face.Sub.Text = if phase == "Open" then string.format("Day %d · come on in!", day)
			elseif phase == "Closing" then "Last orders"
			elseif owned then "Back soon"
			else ""
	end
	local prompt = signPrompts[index]
	if prompt then
		prompt.Enabled = owned and phase == "Closed"
	end
end

local function drawSign(state: DinerState)
	paintSign(state.Diner.Index, state.Phase, true, state.Day)
	local prompt = signPrompts[state.Diner.Index]
	if prompt then
		prompt.ObjectText = dinerName(state.Player)
		prompt.ActionText = string.format("Open day %d", state.Day)
	end
end

-------------------------------------------------------------------------------------------------
-- What the owner sees

local function dayState(state: DinerState): Types.DayState
	return {
		Day = state.Day,
		Phase = state.Phase,
		Expected = state.Expected,
		Arrived = state.Arrived,
		Served = state.Served,
		Tips = state.Tips,
		Queue = #state.Line,
	}
end

local function pushFront(state: DinerState)
	local c = state.Line[1]
	local data: { [string]: any }
	if c then
		data = {
			Present = true,
			Ready = c.Step == "Front",
			Name = c.Name,
			Kind = c.Kind.Id,
			Regular = if c.Regular then c.Regular.Id else nil,
			Badge = c.Badge,
			Line = #state.Line,
		}
	else
		data = { Present = false, Ready = false, Line = 0 }
	end
	local key = if c then string.format("%d|%s|%d", c.Id, c.Step, #state.Line) else "none"
	if key == state.FrontKey then
		return
	end
	state.FrontKey = key
	fx(state.Player, "Front", data)
end

local function pushDay(state: DinerState)
	if not isOwner(state.Player, state) then
		return
	end
	send(dayRemote, state.Player, dayState(state))
	pushFront(state)
end

-------------------------------------------------------------------------------------------------
-- Seats, standing spots and the line

local function takeSeat(state: DinerState, c: Customer): Handles.SeatSlot?
	local seats = state.Diner.Seats or {}
	local owned = math.min(Plots.seats(state.Player), #seats)
	local free: { number } = {}
	for index = 1, owned do
		local slot = seats[index]
		if slot and not state.Seats[index] and slot.Model and slot.Model:IsDescendantOf(Workspace) then
			table.insert(free, index)
		end
	end
	if #free == 0 then
		return nil
	end
	local index = free[state.Rng:NextInteger(1, #free)]
	state.Seats[index] = c
	c.Seat = index
	return seats[index]
end

local function releaseSeat(state: DinerState, c: Customer)
	local index = c.Seat
	if index and state.Seats[index] == c then
		state.Seats[index] = nil
	end
	c.Seat = nil
	c.Seated = false
end

local function takeStanding(state: DinerState, c: Customer): CFrame
	local spots = state.Routes.Standing
	local best, bestCount = 1, math.huge
	for index = 1, #spots do
		local count = state.Standing[index] or 0
		if count < bestCount then
			best, bestCount = index, count
		end
	end
	state.Standing[best] = (state.Standing[best] or 0) + 1
	c.Standing = best
	return spots[best] or state.Diner.Pickup
end

local function releaseStanding(state: DinerState, c: Customer)
	local index = c.Standing
	if index then
		state.Standing[index] = math.max(0, (state.Standing[index] or 1) - 1)
	end
	c.Standing = nil
end

local function leaveLine(state: DinerState, c: Customer)
	local index = table.find(state.Line, c)
	if index then
		table.remove(state.Line, index)
	end
end

local function freeAll(state: DinerState, c: Customer)
	leaveLine(state, c)
	releaseSeat(state, c)
	releaseStanding(state, c)
	if state.Pickup == c then
		state.Pickup = nil
	end
end

-------------------------------------------------------------------------------------------------
-- The end of the day

local closeDay: (state: DinerState) -> ()

local function checkEnd(state: DinerState)
	if state.Phase == "Closed" or state.Arrived < state.Expected or diners[state.Player] ~= state then
		return
	end
	for _, c in state.Today do
		if c.Outcome == nil then
			return
		end
	end
	closeDay(state)
end

local function resetDay(state: DinerState, day: number)
	state.Day = day
	state.Expected = Economy.dayCustomers(day)
	state.Arrived = 0
	state.Served = 0
	state.Walkouts = 0
	state.Tips = 0
	state.XP = 0
	state.Totals = {}
	state.ByStation = {}
	state.Plan = {}
	state.Today = {}
	state.ByTicket = {}
	state.RegularsToday = {}
	state.KindsToday = {}
	state.NamesToday = {}
end

closeDay = function(state: DinerState)
	local player = state.Player
	state.Phase = "Closed"
	state.Token += 1
	local wage = Economy.wage(state.Day, state.Served)
	Wallet.add(player, wage, "Wage", true)

	local sum = 0
	for _, total in state.Totals do
		sum += total
	end
	local average = if #state.Totals > 0 then round(sum / #state.Totals) else 0
	local best: { Station: string, Score: number }? = nil
	for station, totals in state.ByStation do
		if totals.Count > 0 then
			local mean = round(totals.Sum / totals.Count)
			if not best or mean > best.Score then
				best = { Station = station, Score = mean }
			end
		end
	end
	local rankAfter = Progression.rank(player)
	local unlocked: { string } = {}
	for rank = state.RankBefore + 1, rankAfter do
		for _, item in Menu.newAt(rank) do
			table.insert(unlocked, item.Id)
		end
	end

	local profile = Data.get(player)
	local nextDay = state.Day + 1
	if profile then
		profile.Best.DayTips = math.max(profile.Best.DayTips or 0, state.Tips)
		if #state.Totals > 0 then
			profile.Best.Score = math.max(profile.Best.Score or 0, average)
		end
		profile.Day = math.max(profile.Day, nextDay)
		nextDay = profile.Day
		Data.changed(player)
	end
	Progression.bump(player, "DaysClosed")

	local summary: Types.Summary = {
		Day = state.Day,
		Served = state.Served,
		Walkouts = state.Walkouts,
		Average = average,
		Tips = state.Tips,
		Wage = wage,
		XP = state.XP,
		RankBefore = state.RankBefore,
		RankAfter = rankAfter,
		Best = best,
		Unlocked = unlocked,
	}
	send(summaryRemote, player, summary)

	resetDay(state, nextDay)
	pushDay(state)
	drawSign(state)
end

-------------------------------------------------------------------------------------------------
-- A customer leaves

local function despawn(c: Customer, fade: boolean)
	if c.Gone then
		return
	end
	c.Gone = true
	local state = c.State
	state.Present[c] = nil
	freeAll(state, c)
	local npc = c.NPC
	c.NPC = nil
	if npc then
		CustomerNPC.destroy(npc, fade)
	end
end

-- Something went wrong with a visit: the customer quietly disappears and counts as gone for the day.
local function lose(c: Customer)
	local state = c.State
	if not c.Outcome then
		c.Outcome = "Lost"
		local id = c.Ticket
		if id and state.ByTicket[id] == c then
			state.ByTicket[id] = nil
			Tickets.cancel(state.Player, id)
		end
	end
	despawn(c, false)
	pushDay(state)
	checkEnd(state)
end

-- The customer gives up waiting.
local function walkout(c: Customer)
	if c.Outcome then
		return
	end
	c.Outcome = "Walkout"
	local state = c.State
	local player = state.Player
	state.Walkouts += 1
	leaveLine(state, c)
	local id = c.Ticket
	if id then
		state.ByTicket[id] = nil
		Tickets.cancel(player, id)
	end
	Progression.addXP(player, -WALKOUT_XP, "Walkout")
	state.XP -= WALKOUT_XP
	fx(player, "Walkout", {
		Name = c.Name,
		Kind = c.Kind.Id,
		Regular = if c.Regular then c.Regular.Id else nil,
		Ticket = id,
	})
	local npc = c.NPC
	if npc then
		CustomerNPC.say(npc, "😠 " .. Reviews.walkout(state.Rng))
	end
	pushDay(state)
	checkEnd(state)
end

-- Up from the seat (if sitting) and out by the Exit points to the street, where they fade away.
local function leave(c: Customer)
	local state = c.State
	local npc = c.NPC
	c.Step = "Leaving"
	if not npc then
		despawn(c, false)
		return
	end
	local function gone(): boolean
		return c.Gone
	end
	local seat = if c.Seat then state.Diner.Seats[c.Seat] else nil
	if seat and c.Seated then
		local away = flat(seat.Stand - npc.Root.Position)
		if not CustomerNPC.glide(npc, CustomerNPC.standCFrame(npc, seat.Stand, if away.Magnitude > 0.05 then away else npc.Facing), 0.45, "Idle", gone) then
			return
		end
	end
	freeAll(state, c)
	task.delay(3.5, function()
		local current = c.NPC
		if current and not c.Gone then
			CustomerNPC.hideBubble(current)
		end
	end)
	local routes = state.Routes
	local ends = routes.Ends
	local street = ends[state.Rng:NextInteger(1, #ends)]
	local spot = c.Spot
	local route: { Vector3 }
	if c.TakenAt == nil and spot and spot > routes.QueueSpots + 1 then
		-- Still outside the door (a long line): straight back along the street.
		route = { street }
	else
		local exit = state.Diner.Exit or {}
		route = CustomerRoutes.path(CustomerNPC.feet(npc), exit[1] or routes.Inside)
		for index = 2, #exit do
			table.insert(route, exit[index])
		end
		table.insert(route, street)
	end
	if CustomerNPC.walk(npc, route, WALK, gone) then
		despawn(c, true)
	end
end

-------------------------------------------------------------------------------------------------
-- Rating

local function rate(c: Customer)
	local state = c.State
	local player = state.Player
	local record = c.Record
	local order = c.Order
	if not record or not order or c.Outcome then
		return
	end
	local takenAt = c.TakenAt or now()
	local lineSeconds = math.max(0, takenAt - (c.JoinedAt or takenAt))
	local waitSeconds = math.max(0, (c.ServedAt or now()) - takenAt)
	local scores: { [string]: number } = {
		Waiting = round(Scoring.waiting(lineSeconds, waitSeconds, Orders.items(order), c.Patience)),
	}
	for part, needed in Orders.stations(order) do
		if needed then
			local done = record.Parts[part]
			scores[part] = if done then round(done.Score) else 0
		end
	end
	local kindId = c.Kind.Id
	local total = Scoring.total(scores, kindId)
	local regular = c.Regular
	local badge = if regular then Progression.badge(player, regular.Id) else nil
	local tip = Scoring.tip(order, total, kindId, Plots.comfort(player), if badge then badge.TipBonus else 0)
	local xp = Scoring.xp(total, kindId)

	c.Outcome = "Served"
	state.Served += 1
	state.Tips += tip
	state.XP += xp
	table.insert(state.Totals, total)
	for station, score in scores do
		local sums = state.ByStation[station] or { Sum = 0, Count = 0 }
		sums.Sum += score
		sums.Count += 1
		state.ByStation[station] = sums
	end
	if tip > 0 then
		Wallet.add(player, tip, "Tips", true)
	end
	Progression.addXP(player, xp, "Serve")
	Progression.bump(player, "Served")
	if total >= 90 then
		Progression.bump(player, "Excellent")
	end
	local critic = kindId == "critic"
	if critic and total >= 80 then
		Progression.bump(player, "CriticsPleased")
	end
	local newBadge: string? = nil
	if regular then
		newBadge = Progression.meetRegular(player, regular.Id, total)
	end
	local line = if regular then (if total >= HAPPY then regular.Happy else regular.Unhappy) else Reviews.reaction(state.Rng, total)

	local rated: Types.Rated = {
		Ticket = record.Id,
		Name = c.Name,
		Kind = kindId,
		Regular = if regular then regular.Id else nil,
		Scores = scores,
		Total = total,
		Tip = tip,
		XP = xp,
		Line = line,
		Badge = newBadge,
	}
	send(ratedRemote, player, rated)
	if critic then
		local stars = Reviews.stars(total)
		local diner = dinerName(player)
		local text, paper = Reviews.write(state.Rng, stars, burgerName(order), diner)
		send(reviewRemote, player, { Name = c.Name, Paper = paper, Total = total, Text = text })
		if stars >= 5 then
			Notify.others(player, string.format("📰 %s gives %s five stars!", paper, diner), "info")
		end
	end
	local npc = c.NPC
	if npc then
		CustomerNPC.say(npc, string.format("%s %d", reactionFace(total), total))
		if regular and newBadge then
			CustomerNPC.setTitle(npc, "⭐ " .. c.Name, regular.Job .. " " .. badgeEmoji(newBadge))
		end
	end
	pushDay(state)
	checkEnd(state)
end

-------------------------------------------------------------------------------------------------
-- A customer's visit

-- In line: step up as the line moves, face the counter, and at the front wait to be served. Shows a
-- patience face once their grace runs out; walks out if it runs out entirely. Returns when their order
-- was taken, they walked out, or they're gone.
local function lineUp(c: Customer)
	local state = c.State
	local routes = state.Routes
	local npc = c.NPC :: CustomerNPC.NPC
	local function moved(): boolean
		return c.Gone or c.Outcome ~= nil or (c.Step ~= "Line" and c.Step ~= "Front")
	end
	while not moved() do
		local place = table.find(state.Line, c) or 1
		local _, target = CustomerRoutes.lineSpot(routes, place)
		local spot = c.Spot or #routes.Line
		if spot > target then
			local points: { Vector3 } = {}
			for index = spot - 1, target, -1 do
				table.insert(points, routes.Line[index].Position)
			end
			local speed = if spot > routes.QueueSpots then WALK else SHUFFLE
			if not CustomerNPC.walk(npc, points, speed, moved) then
				break
			end
			c.Spot = target
			c.Faced = nil
		else
			if not c.JoinedAt then
				c.JoinedAt = now()
			end
			if c.Faced ~= spot then
				c.Faced = spot
				CustomerNPC.face(npc, routes.Line[spot].LookVector, moved)
			end
			if place == 1 and spot == 1 and c.Step == "Line" then
				c.Step = "Front"
				if now() - (c.JoinedAt or now()) <= W.LineGrace * c.Patience then
					c.Mood = nil
					CustomerNPC.say(npc, "👋")
				end
				pushDay(state)
			end
			task.wait(TICK)
		end
		-- Patience in line.
		local joined = c.JoinedAt
		if joined and not moved() then
			local waited = now() - joined
			local grace = W.LineGrace * c.Patience
			local limit = (W.LineGrace + W.WaitBase) * LINE_LIMIT * c.Patience
			if waited > grace then
				local left = 1 - (waited - grace) / math.max(1, limit - grace)
				local mood = if left > 0.5 then "😐" elseif left > 0.2 then "😠" else "😡"
				if mood ~= c.Mood then
					c.Mood = mood
					CustomerNPC.showWait(npc, mood)
				end
				CustomerNPC.setPatience(npc, left, if left > 0.5 then C.Gold else C.Berry)
			end
			if waited > limit then
				walkout(c)
			end
		end
	end
end

-- After ordering: to a free seat (or a standing spot by the door), then wait with the patience bar until
-- served or out of patience.
local function waitForFood(c: Customer)
	local state = c.State
	local npc = c.NPC :: CustomerNPC.NPC
	local function called(): boolean
		return c.Gone or c.Outcome ~= nil or c.Step == "Called"
	end
	if c.Step == "Ordering" then
		c.Step = "Waiting"
	end
	local speechEnds = (c.TakenAt or now()) + SAY_TIME
	local showing = false
	local function showOrder()
		if not showing and now() >= speechEnds then
			showing = true
			CustomerNPC.showWait(npc, c.Face)
		end
	end
	local seat = takeSeat(state, c)
	local goal: Vector3
	local standing: CFrame? = nil
	if seat then
		goal = seat.Stand
	else
		standing = takeStanding(state, c)
		goal = (standing :: CFrame).Position
	end
	local route = CustomerRoutes.path(CustomerNPC.feet(npc), goal)
	if CustomerNPC.walk(npc, route, WALK, called) then
		if seat then
			-- Seated from the moment they start to sit, so whoever moves them next stands them up first.
			c.Seated = true
			CustomerNPC.glide(npc, CustomerRoutes.sitAt(seat, npc.Scale, CustomerNPC.SitHeight), 0.5, "Sit", called)
		elseif standing then
			CustomerNPC.face(npc, standing.LookVector, called)
		end
	end
	while not called() do
		local waited = now() - (c.TakenAt or now())
		local limit = c.Allowance * WALKOUT
		showOrder()
		CustomerNPC.setPatience(npc, 1 - waited / math.max(1, limit), patienceColor(waited, c.Allowance))
		if waited > limit then
			walkout(c)
			return
		end
		task.wait(TICK)
	end
end

-- Served: up to the pickup spot (waiting behind it while someone else collects), take the tray and rate.
local function collect(c: Customer)
	local state = c.State
	local player = state.Player
	local npc = c.NPC :: CustomerNPC.NPC
	local function gone(): boolean
		return c.Gone
	end
	local seat = if c.Seat then state.Diner.Seats[c.Seat] else nil
	if seat and c.Seated then
		local away = flat(seat.Stand - npc.Root.Position)
		if not CustomerNPC.glide(npc, CustomerNPC.standCFrame(npc, seat.Stand, if away.Magnitude > 0.05 then away else npc.Facing), 0.4, "Idle", gone) then
			return
		end
	end
	releaseSeat(state, c)
	releaseStanding(state, c)
	local pickup = state.Diner.Pickup
	local waitingSpot = false
	while state.Pickup and state.Pickup ~= c and not c.Gone do
		if not waitingSpot then
			waitingSpot = true
			local behind = state.Routes.PickupWait
			if not CustomerNPC.walk(npc, CustomerRoutes.path(CustomerNPC.feet(npc), behind.Position), WALK, gone) then
				return
			end
			CustomerNPC.face(npc, behind.LookVector, gone)
		end
		task.wait(TICK)
	end
	if c.Gone then
		return
	end
	state.Pickup = c
	if not CustomerNPC.walk(npc, CustomerRoutes.path(CustomerNPC.feet(npc), pickup.Position), WALK, gone) then
		return
	end
	if not CustomerNPC.face(npc, pickup.LookVector, gone) then
		return
	end
	c.Step = "Collecting"
	task.wait(0.3)
	if c.Gone then
		return
	end
	local id = c.Ticket
	local tray = if id then Tickets.takeTray(player, id) else nil
	if id then
		state.ByTicket[id] = nil
	end
	if tray then
		CustomerNPC.hold(npc, tray)
	end
	if c.Gone then
		return
	end
	rate(c)
	if state.Pickup == c then
		state.Pickup = nil
	end
end

local function tagOf(c: Customer): (string, string)
	local regular = c.Regular
	if regular then
		return "⭐ " .. c.Name, regular.Job .. (if c.Badge then " " .. badgeEmoji(c.Badge) else "")
	end
	return c.Name, c.Kind.Name
end

local function visit(c: Customer)
	local state = c.State
	local routes = state.Routes
	local ends = routes.Ends
	local street = ends[state.Rng:NextInteger(1, #ends)]
	local entry = routes.Line[#routes.Line].Position
	local look = if c.Regular then CustomerNPC.lookOfRegular(c.Regular) else CustomerNPC.lookOfKind(c.Kind, state.Rng)
	local title, sub = tagOf(c)
	local toward = flat(entry - street)
	local npc = CustomerNPC.new(look, title, sub, CFrame.lookAt(street, street + (if toward.Magnitude > 0.05 then toward else Vector3.new(0, 0, -1))), true)
	if c.Gone then
		CustomerNPC.destroy(npc, false)
		return
	end
	c.NPC = npc
	local function gone(): boolean
		return c.Gone
	end

	-- Along the street to the way in, then into line.
	if not CustomerNPC.walk(npc, { entry }, STROLL, gone) then
		return
	end
	c.Spot = #routes.Line
	c.Step = "Line"
	lineUp(c)
	if c.Gone then
		return
	end
	if c.Outcome == "Walkout" then
		leave(c)
		return
	end

	-- Order taken (Service.take): they say it at the register, then step away to wait.
	task.wait(STEP_AWAY)
	if c.Gone then
		return
	end
	if c.Outcome == nil then
		waitForFood(c)
	end
	if c.Gone then
		return
	end
	if c.Outcome == nil and c.Step == "Called" then
		collect(c)
	end
	if c.Gone then
		return
	end
	if c.Outcome == nil then
		lose(c)
		return
	end
	leave(c)
end

-------------------------------------------------------------------------------------------------
-- Arrivals

-- Who comes next: a regular for a planned regular's turn (unlocked, not yet seen today), else a passer-by
-- of a kind unlocked at the diner's rank, by weight, within each kind's daily limit.
local function pickWho(state: DinerState, index: number): (Customers.Kind, Regulars.Regular?)
	local rank = Progression.rank(state.Player)
	if state.Plan[index] then
		local options: { Regulars.Regular } = {}
		for _, regular in Regulars.List do
			if regular.Rank <= rank and not state.RegularsToday[regular.Id] and Customers.get(regular.Kind) then
				table.insert(options, regular)
			end
		end
		local regular = Util.pick(state.Rng, options)
		local kind = if regular then Customers.get(regular.Kind) else nil
		if regular and kind then
			return kind, regular
		end
	end
	local kinds: { Customers.Kind } = {}
	for _, kind in Customers.Kinds do
		if kind.Rank <= rank and (kind.Day == nil or (state.KindsToday[kind.Id] or 0) < kind.Day) then
			table.insert(kinds, kind)
		end
	end
	local kind = Util.weighted(state.Rng, kinds, function(option: Customers.Kind): number
		return option.Weight
	end)
	return kind or Customers.Kinds[1], nil
end

local function pickName(state: DinerState): string
	local names = Customers.Names
	for _ = 1, 12 do
		local name = names[state.Rng:NextInteger(1, #names)]
		if not state.NamesToday[name] then
			return name
		end
	end
	return names[state.Rng:NextInteger(1, #names)]
end

local function arrive(state: DinerState, index: number)
	local player = state.Player
	state.Arrived += 1
	local kind, regular = pickWho(state, index)
	local name = if regular then regular.Name else pickName(state)
	state.NamesToday[name] = true
	if regular then
		state.RegularsToday[regular.Id] = true
	end
	state.KindsToday[kind.Id] = (state.KindsToday[kind.Id] or 0) + 1
	local badge = if regular then Progression.badge(player, regular.Id) else nil
	nextCustomerId += 1
	local c: Customer = {
		Id = nextCustomerId,
		State = state,
		Name = name,
		Kind = kind,
		Regular = regular,
		Badge = if badge then badge.Name else nil,
		Step = "Arriving",
		Outcome = nil,
		Gone = false,
		NPC = nil,
		Patience = kind.Patience * Scoring.comfortPatience(Plots.comfort(player)),
		JoinedAt = nil,
		TakenAt = nil,
		ServedAt = nil,
		Ticket = nil,
		Record = nil,
		Order = nil,
		Allowance = W.WaitBase,
		Spot = nil,
		Faced = nil,
		Mood = nil,
		Seat = nil,
		Seated = false,
		Standing = nil,
		Face = "🍔",
	}
	table.insert(state.Today, c)
	table.insert(state.Line, c)
	state.Present[c] = true
	pushDay(state)
	task.spawn(function()
		local ok, err = pcall(visit, c)
		if not ok then
			warn("[Service] a customer's visit failed: " .. tostring(err))
			lose(c)
		end
	end)
end

-- The day's arrivals, spaced calm, rush, calm (Economy.Arrival).
local function runDay(state: DinerState, token: number)
	local A = Economy.Arrival
	task.wait(A.FirstDelay)
	for index = 1, state.Expected do
		if state.Token ~= token or diners[state.Player] ~= state then
			return
		end
		local ok, err = pcall(arrive, state, index)
		if not ok then
			warn("[Service] an arrival failed: " .. tostring(err))
		end
		if index < state.Expected then
			local progress = index / state.Expected
			local range = if progress >= A.RushFrom and progress <= A.RushTo then A.Rush else A.Calm
			task.wait(state.Rng:NextNumber(range[1], range[2]))
		end
	end
	if state.Token ~= token or diners[state.Player] ~= state then
		return
	end
	-- Everyone who was coming has come (an arrival that failed still counts, so the day can end).
	state.Arrived = math.max(state.Arrived, state.Expected)
	state.Phase = "Closing"
	pushDay(state)
	drawSign(state)
	checkEnd(state)
end

-------------------------------------------------------------------------------------------------
-- The owner's actions

local function openDay(player: Player)
	local state = diners[player]
	if not state then
		Notify.toast(player, "You don't have a diner on Maple Street yet.", "bad")
		return
	end
	local profile = Data.get(player)
	if state.Phase ~= "Closed" or not profile then
		return
	end
	local rank = Progression.rank(player)
	resetDay(state, profile.Day)
	state.RankBefore = rank
	state.Rng = Random.new()
	local unlocked = 0
	for _, regular in Regulars.List do
		if regular.Rank <= rank then
			unlocked += 1
		end
	end
	local regulars = math.min(round(state.Expected * Regulars.Share), unlocked)
	local plan: { boolean } = {}
	for index = 1, state.Expected do
		plan[index] = index <= regulars
	end
	for index = #plan, 2, -1 do
		local other = state.Rng:NextInteger(1, index)
		plan[index], plan[other] = plan[other], plan[index]
	end
	state.Plan = plan
	state.Phase = "Open"
	state.Token += 1
	pushDay(state)
	drawSign(state)
	Notify.toast(player, string.format("🔔 Day %d: %s is open! %d customers are on their way.", state.Day, profile.Name, state.Expected), "good")
	task.spawn(runDay, state, state.Token)
end

-- The owner, at the register, takes the order of the customer at the front of the line.
function Service.take(player: Player): boolean
	local state = diners[player]
	if not state or not Stations.diner(player, "Register") or state.Phase == "Closed" then
		return false
	end
	local c = state.Line[1]
	if not c or c.Step ~= "Front" or c.Gone or c.Outcome then
		return false
	end
	local rank = Progression.rank(player)
	local regular = c.Regular
	local order = (if regular then Orders.favorite(regular.Id, rank) else nil) or Orders.generate(state.Rng, c.Kind.Id, rank)
	local takenAt = now()
	c.Allowance = (W.WaitBase + W.WaitPerItem * Orders.items(order)) * c.Patience
	local ticket = Tickets.open(player, {
		Name = c.Name,
		Kind = c.Kind.Id,
		Regular = if regular then regular.Id else nil,
		Order = order,
		ArrivedAt = c.JoinedAt or takenAt,
		TakenAt = takenAt,
		Patience = c.Allowance,
	})
	if not ticket then
		return false
	end
	c.Order = order
	c.Ticket = ticket.Id
	c.TakenAt = takenAt
	c.Step = "Ordering"
	c.Face = orderFace(order)
	table.remove(state.Line, 1)
	state.ByTicket[ticket.Id] = c
	Progression.bump(player, "OrdersTaken")
	local line = if regular then regular.Hello else Reviews.greeting(state.Rng, c.Kind.Id)
	local npc = c.NPC
	if npc then
		CustomerNPC.say(npc, line)
	end
	fx(player, "Said", {
		Ticket = ticket.Id,
		Name = c.Name,
		Kind = c.Kind.Id,
		Regular = if regular then regular.Id else nil,
		Line = line,
		Order = order,
	})
	pushDay(state)
	return true
end

-- The owner, at the register, serves a Ready ticket: its customer comes to collect it.
function Service.serve(player: Player, ticketId: number): boolean
	local state = diners[player]
	if not state or not Stations.diner(player, "Register") then
		return false
	end
	local c = state.ByTicket[ticketId]
	local ticket = Tickets.get(player, ticketId)
	if not c or not ticket or ticket.State ~= "Ready" or c.Gone or c.Outcome or (c.Step ~= "Waiting" and c.Step ~= "Ordering") then
		return false
	end
	if not Tickets.serve(player, ticketId) then
		return false
	end
	c.Record = ticket
	c.ServedAt = now()
	c.Step = "Called"
	local npc = c.NPC
	if npc then
		CustomerNPC.say(npc, "🙋 That's mine!")
	end
	pushDay(state)
	return true
end

-- Tidies a typed name: no control characters or markup brackets, single spaces, none at the ends.
local function tidyName(text: string): string
	text = string.gsub(text, "%c", "")
	text = string.gsub(text, "[<>]", "")
	text = string.gsub(text, "%s+", " ")
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	return text
end

local function rename(player: Player, data: any)
	if typeof(data) ~= "table" or typeof(data.Name) ~= "string" or #data.Name > 200 or renaming[player] then
		return
	end
	local text = tidyName(data.Name)
	local length = utf8.len(text)
	if not length or length < NAME_LIMITS[1] or length > NAME_LIMITS[2] then
		Notify.toast(player, string.format("A diner's name needs %d to %d letters.", NAME_LIMITS[1], NAME_LIMITS[2]), "bad")
		return
	end
	renaming[player] = true
	local ok, filtered = pcall(function(): string
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	renaming[player] = nil
	if player.Parent ~= Players then
		return
	end
	if not ok or typeof(filtered) ~= "string" then
		Notify.toast(player, "Couldn't check that name right now. Try again in a moment.", "bad")
		return
	end
	if filtered ~= text then
		Notify.toast(player, "That name can't be used. Try another one.", "bad")
		return
	end
	local profile = Data.get(player)
	if not profile then
		return
	end
	profile.Name = filtered
	Data.changed(player)
	Plots.refresh(player)
	local state = diners[player]
	if state then
		drawSign(state)
	end
	Notify.toast(player, "✏️ Your diner is now called " .. filtered .. ".", "good")
end

local function goHome(player: Player)
	local diner = Plots.of(player)
	if not diner then
		Notify.toast(player, "You don't have a diner on Maple Street yet.", "bad")
		return
	end
	if Stations.at(player) then
		Stations.exit(player) -- steps them out onto their kitchen floor, at Home
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end
	local seat = humanoid.SeatPart
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		humanoid.Sit = false
	end
	character:PivotTo(diner.Home + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	root.AssemblyLinearVelocity = Vector3.zero
end

local function onService(player: Player, action: any, data: any)
	if typeof(action) ~= "string" or not allow(player, "any", 0.1) then
		return
	end
	if action == "Open" then
		if allow(player, "Open", 1) then
			openDay(player)
		end
	elseif action == "Serve" then
		if typeof(data) == "table" and typeof(data.Ticket) == "number" and allow(player, "Serve", 0.2) then
			Service.serve(player, data.Ticket)
		end
	elseif action == "Rename" then
		if allow(player, "Rename", 5) then
			rename(player, data)
		else
			Notify.toast(player, "One rename at a time: try again in a few seconds.", "info")
		end
	elseif action == "GoHome" then
		if allow(player, "GoHome", 2) then
			goHome(player)
		end
	end
end

local function onRegister(player: Player, action: any)
	if action == "Take" and allow(player, "Take", 0.3) then
		Service.take(player)
	end
end

-------------------------------------------------------------------------------------------------
-- Diners coming and going

local function teardown(player: Player)
	local state = diners[player]
	if not state then
		return
	end
	diners[player] = nil
	state.Token += 1
	state.Phase = "Closed"
	local present: { Customer } = {}
	for c in state.Present do
		table.insert(present, c)
	end
	for _, c in present do
		despawn(c, false)
	end
	table.clear(state.Line)
	Tickets.clear(player)
	paintSign(state.Diner.Index, "Closed", false, 0)
	local prompt = signPrompts[state.Diner.Index]
	if prompt then
		prompt.ObjectText = "Diner"
		prompt.ActionText = "Open for the day"
	end
end

local function onAssigned(player: Player, diner: Handles.DinerHandles)
	local existing = diners[player]
	if existing and existing.Diner == diner then
		return
	end
	teardown(player)
	local profile = Data.get(player)
	local day = if profile then profile.Day else 1
	local state: DinerState = {
		Player = player,
		Diner = diner,
		Routes = CustomerRoutes.new(world, diner),
		Phase = "Closed",
		Day = day,
		Expected = Economy.dayCustomers(day),
		Arrived = 0,
		Served = 0,
		Walkouts = 0,
		Tips = 0,
		XP = 0,
		Totals = {},
		ByStation = {},
		RankBefore = Progression.rank(player),
		Plan = {},
		Today = {},
		Present = {},
		Line = {},
		ByTicket = {},
		Seats = {},
		Standing = {},
		Pickup = nil,
		RegularsToday = {},
		KindsToday = {},
		NamesToday = {},
		Rng = Random.new(),
		Token = 0,
		FrontKey = nil,
	}
	diners[player] = state
	drawSign(state)
	pushDay(state)
end

-------------------------------------------------------------------------------------------------
-- For other systems

-- The player's day as their client sees it, or nil without a diner.
function Service.day(player: Player): Types.DayState?
	local state = diners[player]
	return if state then dayState(state) else nil
end

function Service.init(ctx: { World: Handles.WorldHandles?, Systems: { [string]: any } })
	world = ctx.World
	dayRemote = Remotes.get("Day")
	ratedRemote = Remotes.get("Rated")
	summaryRemote = Remotes.get("Summary")
	reviewRemote = Remotes.get("Review")
	fxRemote = Remotes.get("StationFx")
	local current = world
	if not current then
		return
	end
	for _, diner in current.Diners do
		local sign = diner.Sign
		if sign then
			local ok, err = pcall(buildSign, diner)
			if not ok then
				warn("[Service] couldn't paint diner " .. diner.Index .. "'s sign: " .. tostring(err))
			end
			local index = diner.Index
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "OpenPrompt"
			prompt.ActionText = "Open for the day"
			prompt.ObjectText = "Diner"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.HoldDuration = 0.3
			prompt.Enabled = false
			prompt.Parent = sign
			prompt.Triggered:Connect(function(player: Player)
				local owner = Plots.ownerOf(index)
				if owner ~= player then
					Notify.toast(player, if owner then "This is " .. owner.DisplayName .. "'s diner." else "Nobody runs this diner yet.", "info")
					return
				end
				if allow(player, "Open", 1) then
					openDay(player)
				end
			end)
			signPrompts[index] = prompt
			paintSign(index, "Closed", false, 0)
		end
	end
end

function Service.start()
	Remotes.get("Service").OnServerEvent:Connect(onService)
	Remotes.get("Register").OnServerEvent:Connect(onRegister)
	Plots.Assigned:Connect(onAssigned)
	Plots.Released:Connect(function(player: Player)
		teardown(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		teardown(player)
		lastAction[player] = nil
		renaming[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		local diner = Plots.of(player)
		if diner then
			onAssigned(player, diner)
		end
	end
end

return Service
