--!strict
-- The drink fountain on your screen (docs/DESIGN.md, "Drinks"; the server side is Systems/Drinks). This
-- module:
--   * draws what's inside every cup from its attributes with Shared.Cooking: the drink rising as it's
--     poured, the foam riding on top and settling after, ice cubes dropping in and floating, the stream from
--     the tap, the fill line glowing as the drink nears it (Fill-Line Glow upgrade), and the spill down the
--     side when it goes over the brim. Cups glide from their stack to the tap and bob gently in hand;
--   * turns your clicks on the cup stacks, taps, ice lever, lids and trash into "Drinks" actions; holding on
--     the tap the cup is under (or Space) pours, each start and stop sent with the exact moment;
--   * shows your pour at once (the server's copy takes over when it arrives) and pops a verdict when you let
--     go: "Spot on!" for a pour right on the line;
--   * fills the Drinks panel: what the ticket wants and how your cup matches it, cup buttons, the ice lever, a
--     big hold-to-pour button, a live cup meter with the line and the foam, and Lid and Trash.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Cooking)
local Scoring = require(Shared.Scoring)
local Remotes = require(Shared.Remotes)
local Menu = require(Shared.Config.Menu)
local StationsConfig = require(Shared.Config.Stations)
local Kit = require(Shared.UI.Kit)
local Theme = require(Shared.UI.Theme)
local State = require(script.Parent.Parent.State)
local StationUI = require(script.Parent.StationUI)

local DrinksController = {}

local D = StationsConfig.Drinks
local C = Theme.Colors
local F = Theme.Fonts

local STATION = "Drinks"
local TAG_CUP = "Drinks_Cup" -- Systems/Drinks tags
local TAG_ROLE = "Drinks_Role"
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local GLIDE = 0.22 -- seconds for a cup to slide under a tap
local ICE_FALL = 0.35 -- seconds for the ice to drop in
local ICE_CUBES = 4
local SEGMENTS = 12 -- the glow ring's pieces, as the cup's wall
local METER_TOP = 1.1 -- the panel's cup meter runs from empty to a little over the brim
local ICE_SETTLE = 0.2 -- seconds for the drink to fill in around the ice once pouring starts
local SIZE_NAMES = { "S", "M", "L" }

type LocalPress = { Start: number, Stop: number?, Sent: number }
type CupView = {
	Model: Model,
	Text: string?,
	Presses: { Cooking.Press },
	MovedAt: number,
	Settled: boolean,
	Stream: Part?,
	Glow: { Part },
	Drips: { Part },
	Puddle: Part?,
}
type Contents = { Level: number, Visual: number, Foam: number, Poured: boolean, Pouring: boolean }
type Toss = { Model: Model, From: CFrame, To: Vector3, Start: number }
type Panel = {
	Title: TextLabel,
	Wants: TextLabel,
	Checks: TextLabel,
	Sizes: { [string]: TextButton },
	Liquid: Frame,
	Foam: Frame,
	Fill: TextLabel,
	Detail: TextLabel,
	Verdict: TextLabel,
	Ice: TextButton,
	Pour: TextButton,
	Lid: TextButton,
	Trash: TextButton,
	Spill: Frame,
}

local remote: RemoteEvent? = nil
local cups: { [Instance]: CupView } = {}
local localPresses: { LocalPress } = {}
local localCup: Model? = nil
local pouringNow = false
local lastPour: { Level: number, Clock: number }? = nil
local tosses: { Toss } = {}
local flashText: string? = nil
local flashUntil = 0
local shownHint: string? = nil
local nextPanelRefresh = 0

local fxFolder: Folder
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

local function localPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3): Part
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
	part.Parent = fxFolder
	return part
end

-- Whether a cup belongs to your diner (Systems/Drinks stamps the diner's index on it).
local function mine(instance: Instance): boolean
	local index = instance:GetAttribute("Diner")
	if typeof(index) == "number" then
		return index == State.Player:GetAttribute("Plot")
	end
	local diner = State.diner()
	return diner ~= nil and instance:IsDescendantOf(diner)
end

local function numberAttr(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function stringAttr(instance: Instance, name: string, default: string): string
	local value = instance:GetAttribute(name)
	return if typeof(value) == "string" then value else default
end

local function cframeAttr(instance: Instance, name: string): CFrame?
	local value = instance:GetAttribute(name)
	return if typeof(value) == "CFrame" then value else nil
end

local function flavorColor(flavor: string): Color3
	local item = Menu.get(flavor)
	return if item then item.Color else C.Sky
end

local function unlocked(id: string): boolean
	if State.unlocked()[id] then
		return true
	end
	local item = Menu.get(id)
	flash(string.format("🔒 %s unlocks at rank %d.", if item then item.Name else id, if item then item.Rank else 1))
	return false
end

-- Where ice cube `index` rests on the floor of a cup (as Systems/Drinks).
local function cubeSpot(index: number, cube: number): (number, number, number, CFrame)
	local angle = index * math.pi / 2 + math.pi / 4
	return math.cos(angle) * cube * 0.55, cube * (if index <= 2 then 0.5 else 1.4), math.sin(angle) * cube * 0.55, CFrame.Angles(index * 0.3, index * 0.7, index * 0.2)
end

local function parsePresses(text: string): { Cooking.Press }
	local out: { Cooking.Press } = {}
	for _, chunk in string.split(text, ",") do
		local startText, stopText = string.match(chunk, "^([%d%.]+)%-([%d%.]*)$")
		local start = if startText then tonumber(startText) else nil
		if start then
			table.insert(out, { Start = start, Stop = if stopText and stopText ~= "" then tonumber(stopText) else nil })
		end
	end
	return out
end

local function pourVerdict(level: number): (string, Color3, boolean)
	if level > 1 then
		return "Spilled!", C.Berry, false
	end
	local score = Scoring.near(level, D.Line, D.FillBand, D.FillZero)
	if score >= 85 then
		return "Spot on!", C.Gold, true
	elseif score >= 60 then
		return "Nice!", C.Olive, false
	elseif score >= 25 then
		return if level < D.Line then "A bit low" else "A bit high", C.Sky, false
	end
	return if level < D.Line then "Too low" else "Too high", C.Berry, false
end

-------------------------------------------------------------------------------------------------
-- Pops (as on the build board)

local function pop(position: Vector3, text: string, color: Color3, sparkle: boolean)
	local anchor = localPart("Pop", Enum.PartType.Block, Vector3.one * 0.1, color)
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(position)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(240, 64)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.6, 0)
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
	Kit.tween(gui, 0.95, { StudsOffsetWorldSpace = Vector3.new(0, 1.7, 0) })
	task.delay(0.5, function()
		Kit.tween(label, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
	end)
	if sparkle then
		local attachment = Instance.new("Attachment")
		attachment.Parent = anchor
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(C.Gold)
		emitter.LightEmission = 0.7
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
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
-- Cups

local function myCup(): Model?
	for instance in cups do
		local model = instance :: Model
		if model.Parent and mine(model) and model:GetAttribute("Lidded") ~= true then
			return model
		end
	end
	return nil
end

-- The cup's pours: the server's, with your own not-yet-confirmed starts and stops on your cup.
local function pressesOf(view: CupView): { Cooking.Press }
	local text = stringAttr(view.Model, "Presses", "")
	if text ~= view.Text then
		view.Text = text
		view.Presses = parsePresses(text)
	end
	local server = view.Presses
	if view.Model ~= localCup or #localPresses == 0 then
		return server
	end
	local clock = os.clock()
	local merged: { Cooking.Press } = {}
	local caughtUp = #server >= #localPresses
	for index = 1, math.max(#server, #localPresses) do
		local confirmed, guess = server[index], localPresses[index]
		if confirmed and guess then
			table.insert(merged, { Start = confirmed.Start, Stop = confirmed.Stop or guess.Stop })
			if guess.Stop and not confirmed.Stop then
				caughtUp = false
			end
		elseif confirmed then
			table.insert(merged, confirmed)
		elseif guess and clock - guess.Sent < 1 then
			table.insert(merged, { Start = guess.Start, Stop = guess.Stop })
		end
	end
	if caughtUp and not pouringNow then
		table.clear(localPresses)
	end
	return merged
end

local function contentsOf(view: CupView, now: number): Contents
	local model = view.Model
	local presses = pressesOf(view)
	local size = stringAttr(model, "Size", "M")
	local ice = model:GetAttribute("Ice") == true
	local poured = #presses > 0
	local drink = Cooking.drinkLevel(size, presses, false, now)
	local level = drink + (if ice then D.IceLevel else 0)
	-- The drink fills in around the ice over the first moment of the pour.
	local visual = drink
	if ice and poured then
		visual += D.IceLevel * math.clamp((now - presses[1].Start) / ICE_SETTLE, 0, 1)
	end
	local last = presses[#presses]
	return {
		Level = level,
		Visual = if poured then visual else 0,
		Foam = Cooking.foam(presses, now, model:GetAttribute("FoamGuard") == true),
		Poured = poured,
		Pouring = last ~= nil and last.Stop == nil,
	}
end

local function clearLocal(view: CupView)
	if view.Stream then
		view.Stream:Destroy()
		view.Stream = nil
	end
	for _, part in view.Glow do
		part:Destroy()
	end
	table.clear(view.Glow)
	for _, part in view.Drips do
		part:Destroy()
	end
	table.clear(view.Drips)
	if view.Puddle then
		view.Puddle:Destroy()
		view.Puddle = nil
	end
end

local function updateCup(view: CupView, now: number, clock: number)
	local model = view.Model
	local root = model.PrimaryPart
	if not root or model:GetAttribute("Lidded") == true then
		clearLocal(view)
		return
	end
	-- Where it is: sliding from its stack to a tap, or bobbing in your hand.
	local to = cframeAttr(model, "MoveTo")
	local movedAt = numberAttr(model, "MovedAt", 0)
	local inHand = model:GetAttribute("Where") == "Hand"
	if movedAt ~= view.MovedAt then
		view.MovedAt = movedAt
		view.Settled = false
	end
	if to and (inHand or not view.Settled) then
		local from = cframeAttr(model, "MoveFrom")
		local t = math.clamp((now - movedAt) / GLIDE, 0, 1)
		local pivot = if from and t < 1 then from:Lerp(to, 1 - (1 - t) ^ 3) else to
		if inHand then
			pivot *= CFrame.new(0, 0.05 * math.sin(clock * 3.2), 0)
		end
		model:PivotTo(pivot)
		view.Settled = t >= 1 and not inHand
	end
	local at = root.CFrame
	local floor = numberAttr(model, "Floor", 0.06)
	local inner = numberAttr(model, "Inner", 1)
	local radius = numberAttr(model, "Radius", 0.3)
	local outer = numberAttr(model, "Outer", 0.35)
	local cube = numberAttr(model, "Cube", 0.2)
	local color = flavorColor(stringAttr(model, "Flavor", ""))
	local contents = contentsOf(view, now)
	local top = math.min(contents.Visual, 1) * inner

	local liquid = model:FindFirstChild("Liquid")
	if liquid and liquid:IsA("BasePart") then
		if top > 0.005 then
			liquid.Color = color
			liquid.Transparency = 0.04
			liquid.Size = Vector3.new(top, radius * 2, radius * 2)
			liquid.CFrame = at * CFrame.new(0, floor + top / 2, 0) * UPRIGHT
		else
			liquid.Transparency = 1
		end
	end
	local foam = model:FindFirstChild("Foam")
	if foam and foam:IsA("BasePart") then
		local height = math.min(contents.Foam * inner, inner * 1.06 - top)
		if contents.Poured and height > 0.005 then
			foam.Color = color:Lerp(Color3.new(1, 1, 1), 0.78)
			foam.Transparency = 0.08
			foam.Size = Vector3.new(height, radius * 1.96, radius * 1.96)
			foam.CFrame = at * CFrame.new(0, floor + top + height / 2, 0) * UPRIGHT
		else
			foam.Transparency = 1
		end
	end
	if model:GetAttribute("Ice") == true then
		local drop = math.clamp(1 - (now - numberAttr(model, "IceAt", 0)) / ICE_FALL, 0, 1)
		for index = 1, ICE_CUBES do
			local part = model:FindFirstChild("Ice" .. index)
			if part and part:IsA("BasePart") then
				local x, y, z, turn = cubeSpot(index, cube)
				local float = math.max(floor + y, floor + top - cube * (if index % 2 == 0 then 0.3 else 0.45))
				local bob = if top > cube then 0.015 * math.sin(clock * 2 + index) else 0
				part.CFrame = at * CFrame.new(x, float + drop * drop * 1.6 + bob, z) * turn
			end
		end
	end

	-- The stream from the tap, while pouring.
	local streamTop = numberAttr(model, "StreamTop", 0)
	local surface = (at * CFrame.new(0, floor + top, 0)).Position
	local length = streamTop - surface.Y
	if contents.Pouring and streamTop > 0 and length > 0.05 then
		local stream = view.Stream
		if not stream then
			stream = localPart("Stream", Enum.PartType.Cylinder, Vector3.one * 0.1, color)
			view.Stream = stream
		end
		local part = stream :: Part
		local wobble = 0.09 + 0.012 * math.sin(clock * 37)
		part.Color = color
		part.Transparency = 0.08
		part.Size = Vector3.new(length, wobble, wobble)
		part.CFrame = CFrame.new(surface.X, surface.Y + length / 2, surface.Z) * UPRIGHT
	elseif view.Stream then
		(view.Stream :: Part).Transparency = 1
	end

	-- The fill line lights up as the drink nears it (Fill-Line Glow).
	local glow = if model:GetAttribute("Glow") == true and contents.Poured then math.clamp(1 - math.abs(contents.Level - D.Line) / 0.25, 0, 1) else 0
	if glow > 0 and #view.Glow == 0 then
		for index = 1, SEGMENTS do
			local part = localPart("Glow", Enum.PartType.Block, Vector3.one * 0.05, C.Gold)
			part.Material = Enum.Material.Neon
			view.Glow[index] = part
		end
	end
	if #view.Glow > 0 then
		local lineY = floor + D.Line * inner
		local chord = 2 * outer * math.sin(math.pi / SEGMENTS) * 1.15
		for index, part in view.Glow do
			local angle = (index - 0.5) * 2 * math.pi / SEGMENTS
			local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
			part.Size = Vector3.new(0.03, 0.05, chord)
			part.CFrame = at * CFrame.fromMatrix(outward * (outer + 0.025) + Vector3.new(0, lineY, 0), outward, Vector3.yAxis)
			part.Color = C.Gold:Lerp(Color3.new(1, 1, 1), glow * glow * 0.6)
			part.Transparency = 1 - 0.9 * glow
		end
	end

	-- Over the brim: it runs down the side and pools around the cup.
	local spill = if contents.Level > 1 then math.clamp((contents.Level - 1) * 5, 0, 1) else 0
	if spill > 0 then
		if #view.Drips == 0 then
			for index = 1, 2 do
				view.Drips[index] = localPart("Drip", Enum.PartType.Cylinder, Vector3.one * 0.07, color)
			end
			view.Puddle = localPart("Spill", Enum.PartType.Cylinder, Vector3.one * 0.1, color)
		end
		local drip = math.max(0.1, spill * inner * 0.8)
		for index, part in view.Drips do
			local angle = index * 2.2
			part.Color = color
			part.Transparency = 0.1
			part.Size = Vector3.new(drip, 0.07, 0.07)
			part.CFrame = at * CFrame.new(math.cos(angle) * (outer + 0.03), floor + inner - drip / 2, math.sin(angle) * (outer + 0.03)) * UPRIGHT
		end
		local puddle = view.Puddle
		if puddle then
			local width = outer * 2 + 0.25 + 0.6 * spill
			puddle.Color = color
			puddle.Transparency = 0.12
			puddle.Size = Vector3.new(0.02, width, width)
			puddle.CFrame = at * CFrame.new(0, 0.01, 0) * UPRIGHT
		end
	elseif #view.Drips > 0 then
		for _, part in view.Drips do
			part:Destroy()
		end
		table.clear(view.Drips)
		if view.Puddle then
			view.Puddle:Destroy()
			view.Puddle = nil
		end
	end
end

-------------------------------------------------------------------------------------------------
-- What was clicked

-- Your fountain's cup stacks, taps, ice lever, lids and trash (tagged by Systems/Drinks).
local function scanRoles(): { { Part: BasePart, Role: string, Item: string? } }
	local found = {}
	local plot = State.Player:GetAttribute("Plot")
	for _, instance in CollectionService:GetTagged(TAG_ROLE) do
		if instance:IsA("BasePart") and instance:GetAttribute("DrinksDiner") == plot then
			local role = instance:GetAttribute("DrinksRole")
			if typeof(role) == "string" then
				local item = instance:GetAttribute("DrinksItem")
				table.insert(found, { Part = instance, Role = role, Item = if typeof(item) == "string" then item else nil })
			end
		end
	end
	return found
end

local roles = scanRoles()

local function distanceToPart(part: BasePart, point: Vector3): number
	local relative = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local clamped = Vector3.new(math.clamp(relative.X, -half.X, half.X), math.clamp(relative.Y, -half.Y, half.Y), math.clamp(relative.Z, -half.Z, half.Z))
	return (relative - clamped).Magnitude
end

local function roleAt(part: BasePart?, position: Vector3?): (string?, string?)
	local node: Instance? = part
	for _ = 1, 4 do
		if not node then
			break
		end
		local role = node:GetAttribute("DrinksRole")
		if typeof(role) == "string" then
			local item = node:GetAttribute("DrinksItem")
			return role, if typeof(item) == "string" then item else nil
		end
		node = node.Parent
	end
	if not position then
		return nil, nil
	end
	local best, bestDistance = nil, 0.6
	for _, entry in roles do
		if entry.Part.Parent then
			local distance = distanceToPart(entry.Part, position)
			if distance < bestDistance then
				best, bestDistance = entry, distance
			end
		end
	end
	if best then
		return best.Role, best.Item
	end
	return nil, nil
end

local function trashSpot(): Vector3?
	for _, entry in roles do
		if entry.Role == "Trash" and entry.Part.Parent then
			return entry.Part.Position
		end
	end
	return nil
end

-------------------------------------------------------------------------------------------------
-- Actions

local function takeCup(size: string)
	local ticket = StationUI.selected(STATION)
	local info = State.ticket(ticket)
	if not ticket or not info then
		flash("Pick a ticket along the top first.")
		return
	end
	if not info.Order.Drink or info.Done.Drinks then
		flash("This ticket doesn't need a drink.")
		return
	end
	if myCup() then
		flash("One cup at a time: lid this one or trash it.")
		return
	end
	send("Cup", { Size = size, Ticket = ticket })
end

local function pourStart()
	local cup = myCup()
	if not cup then
		flash("Grab a cup first: click a cup stack.")
		return
	end
	if cup:GetAttribute("Where") ~= "Tap" then
		flash("Put the cup under a tap first: click the tap.")
		return
	end
	if pouringNow then
		return
	end
	if localCup ~= cup then
		localCup = cup
		table.clear(localPresses)
	end
	local at = StationUI.now()
	local view = cups[cup]
	local presses = if view then pressesOf(view) else {}
	local last = presses[#presses]
	if last and last.Stop then
		at = math.max(at, last.Stop)
	end
	-- Your guesses line up with the server's list: the pours so far as it knows them, then this one.
	local clock = os.clock()
	table.clear(localPresses)
	for _, press in presses do
		table.insert(localPresses, { Start = press.Start, Stop = press.Stop, Sent = clock })
	end
	table.insert(localPresses, { Start = at, Stop = nil, Sent = clock })
	pouringNow = true
	send("PourStart", { At = at })
end

local function pourStop()
	if not pouringNow then
		return
	end
	pouringNow = false
	local at = StationUI.now()
	local guess = localPresses[#localPresses]
	if guess and not guess.Stop then
		guess.Stop = math.max(at, guess.Start)
		guess.Sent = os.clock()
	end
	send("PourStop", { At = at })
	local cup = localCup
	local view = if cup then cups[cup] else nil
	if cup and view then
		local contents = contentsOf(view, at)
		lastPour = { Level = contents.Level, Clock = os.clock() }
		local text, color, sparkle = pourVerdict(contents.Level)
		local top = numberAttr(cup, "Floor", 0.06) + numberAttr(cup, "Inner", 1)
		pop((cup:GetPivot() * CFrame.new(0, top + 0.3, 0)).Position, text, color, sparkle)
	end
end

local function tap(flavor: string)
	local cup = myCup()
	if not cup then
		flash("Grab a cup first: click a cup stack.")
		return
	end
	if cup:GetAttribute("Where") == "Tap" and cup:GetAttribute("Flavor") == flavor then
		pourStart()
		return
	end
	if stringAttr(cup, "Presses", "") ~= "" or #localPresses > 0 and localCup == cup then
		flash("This cup already has a drink in it.")
		return
	end
	if unlocked(flavor) then
		send("Place", { Flavor = flavor })
	end
end

local function addIce()
	local cup = myCup()
	if not cup then
		flash("Grab a cup first: click a cup stack.")
		return
	end
	if cup:GetAttribute("Ice") == true then
		flash("It's already got ice.")
		return
	end
	if stringAttr(cup, "Presses", "") ~= "" then
		flash("Ice goes in before the drink.")
		return
	end
	send("Ice", {})
end

local function lid()
	local cup = myCup()
	if not cup then
		flash("Grab a cup first: click a cup stack.")
		return
	end
	pourStop()
	if stringAttr(cup, "Presses", "") == "" and #localPresses == 0 then
		flash("Pour the drink first: hold on the tap.")
		return
	end
	send("Lid", { Ticket = StationUI.selected(STATION) })
end

local function trash()
	local cup = myCup()
	if not cup then
		return
	end
	pourStop()
	local target = trashSpot()
	if target then
		local copy = cup:Clone()
		-- The copy is just for show: it mustn't count as a cup.
		for _, tag in copy:GetTags() do
			copy:RemoveTag(tag)
		end
		copy.Parent = fxFolder
		for _, descendant in cup:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.LocalTransparencyModifier = 1
			end
		end
		table.insert(tosses, { Model = copy, From = cup:GetPivot(), To = target, Start = os.clock() })
	end
	send("Trash", {})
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
			local position = entry.From.Position:Lerp(entry.To, t) + Vector3.new(0, 1.2 * math.sin(math.pi * t), 0)
			pcall(function()
				entry.Model:ScaleTo(math.max(0.08, 1 - 0.85 * t))
			end)
			entry.Model:PivotTo(CFrame.new(position) * CFrame.Angles(t * 2.6, 0, t * 1.4))
		end
	end
end

local function onInput(phase: StationUI.Phase, part: BasePart?, position: Vector3?, source: "Pointer" | "Key")
	if phase == "Up" then
		pourStop()
		return
	end
	if source == "Key" then
		pourStart()
		return
	end
	local role, item = roleAt(part, position)
	if role == "Cup" and item then
		takeCup(item)
	elseif role == "Tap" and item then
		tap(item)
	elseif role == "Ice" then
		addIce()
	elseif role == "Lids" then
		lid()
	elseif role == "Trash" then
		trash()
	end
end

-------------------------------------------------------------------------------------------------
-- The panel

local function buildPanel()
	local frame = StationUI.panel(STATION)
	local function label(x: number, y: number, width: number, height: number, props: { [string]: any }?): TextLabel
		local made = Kit.label(frame, "", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, height),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextSize = 14,
		})
		if props then
			for key, value in props do
				(made :: any)[key] = value
			end
		end
		return made
	end
	local title = label(12, 8, 276, 26, { Font = F.Title, TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd })
	local wants = label(12, 36, 276, 20, { Font = F.Bold, TextTruncate = Enum.TextTruncate.AtEnd })
	local checks = label(12, 56, 276, 18, { TextSize = 13, TextColor3 = C.Muted })

	local sizes: { [string]: TextButton } = {}
	for index, size in SIZE_NAMES do
		sizes[size] = Kit.button(frame, "🥤 " .. size, {
			Position = UDim2.fromOffset(12 + (index - 1) * 94, 80),
			Size = UDim2.fromOffset(88, 34),
			TextSize = 17,
		}, function()
			takeCup(size)
		end, "secondary")
	end

	-- The cup meter: the drink and its foam, the fill line with its scoring band, and the brim.
	local meter = Kit.panel(frame, { Position = UDim2.fromOffset(12, 124), Size = UDim2.fromOffset(72, 196), BackgroundColor3 = C.Parchment, ClipsDescendants = true })
	local function fromBottom(level: number): UDim2
		return UDim2.fromScale(0, 1 - level / METER_TOP)
	end
	local spill = Kit.frame(meter, {
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1 - 1 / METER_TOP),
		BackgroundTransparency = 0.55,
		BackgroundColor3 = C.Linen,
		ZIndex = 2,
	})
	local band = Kit.frame(meter, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = fromBottom(D.Line),
		Size = UDim2.new(1, 0, 2 * D.FillBand / METER_TOP, 0),
		BackgroundTransparency = 0.5,
		BackgroundColor3 = C.Gold,
		ZIndex = 5,
	})
	band.Name = "Band"
	local liquid = Kit.frame(meter, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Sky,
		ZIndex = 3,
	})
	local foam = Kit.frame(meter, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = C.Cream,
		ZIndex = 3,
	})
	Kit.frame(meter, {
		Name = "Line",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = fromBottom(D.Line),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Terracotta,
		ZIndex = 6,
	})
	Kit.frame(meter, {
		Name = "Brim",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = fromBottom(1),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Ink,
		ZIndex = 6,
	})

	local fill = label(96, 124, 192, 26, { Font = F.Title, TextSize = 22 })
	local detail = label(96, 150, 192, 18, { TextSize = 13, TextColor3 = C.Muted })
	local verdict = label(96, 170, 192, 26, { Font = F.Title, TextSize = 22 })
	local iceButton = Kit.button(frame, "🧊 Ice", { Position = UDim2.fromOffset(96, 200), Size = UDim2.fromOffset(192, 34), TextSize = 17 }, addIce, "secondary")
	-- Hold to pour: pressing the button starts the pour, letting go anywhere stops it.
	local pourButton = Kit.button(frame, "Hold to pour", { Position = UDim2.fromOffset(96, 240), Size = UDim2.fromOffset(192, 44), TextSize = 19 }, nil, "good")
	pourButton.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pourStart()
		end
	end)
	pourButton.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pourStop()
		end
	end)
	local lidButton = Kit.button(frame, "🥤 Lid", { Position = UDim2.fromOffset(96, 290), Size = UDim2.fromOffset(93, 30), TextSize = 16 }, lid, "ghost")
	local trashButton = Kit.button(frame, "🗑️", { Position = UDim2.fromOffset(195, 290), Size = UDim2.fromOffset(93, 30), TextSize = 16 }, trash, "danger")
	label(12, 328, 276, 20, { TextSize = 12, TextColor3 = C.Muted, Text = "Space also pours. Stop the drink on the line." })
	panel = {
		Title = title,
		Wants = wants,
		Checks = checks,
		Sizes = sizes,
		Liquid = liquid,
		Foam = foam,
		Fill = fill,
		Detail = detail,
		Verdict = verdict,
		Ice = iceButton,
		Pour = pourButton,
		Lid = lidButton,
		Trash = trashButton,
		Spill = spill,
	}
end

local function mark(ok: boolean?): string
	return if ok == nil then "–" elseif ok then "✓" else "×"
end

local function contextHint(cup: Model?, contents: Contents?): string
	if flashText and os.clock() < flashUntil then
		return flashText
	end
	local ticket = State.ticket(StationUI.selected(STATION))
	if not cup then
		if not ticket then
			return "Pick a ticket along the top."
		end
		return "Click a cup stack (or a cup button) for the ticket's size."
	end
	if cup:GetAttribute("Where") ~= "Tap" then
		local drink = if ticket then ticket.Order.Drink else nil
		if drink and drink.Ice and cup:GetAttribute("Ice") ~= true then
			return "Pull the ice lever first, then click the tap."
		end
		return "Click the tap of the ticket's flavour."
	end
	if contents and contents.Pouring then
		return "Let go when the drink (not the foam) reaches the line!"
	end
	if contents and contents.Poured then
		return "Top it up, or click the lids to finish."
	end
	return "Hold on the tap (or Space) to pour."
end

local function updatePanel(now: number, cup: Model?)
	local view = if cup then cups[cup] else nil
	local contents = if view then contentsOf(view, now) else nil
	-- The meter, every frame.
	if cup and contents then
		local color = flavorColor(stringAttr(cup, "Flavor", ""))
		local visual = math.min(contents.Visual, METER_TOP)
		local foam = math.min(contents.Foam, METER_TOP - visual)
		panel.Liquid.Size = UDim2.fromScale(1, visual / METER_TOP)
		panel.Liquid.BackgroundColor3 = color
		panel.Foam.Position = UDim2.fromScale(0, 1 - visual / METER_TOP)
		panel.Foam.Size = UDim2.fromScale(1, if contents.Poured then foam / METER_TOP else 0)
		panel.Fill.Text = string.format("Fill %d%%", math.floor(contents.Level * 100 + 0.5))
		panel.Fill.TextColor3 = if contents.Level > 1 then C.Berry else C.Ink
		panel.Detail.Text = string.format("Line %d%% · foam %d%%", math.floor(D.Line * 100 + 0.5), math.floor(contents.Foam * 100 + 0.5))
		panel.Spill.BackgroundColor3 = if contents.Level > 1 then C.Berry else C.Linen
	else
		panel.Liquid.Size = UDim2.fromScale(1, 0)
		panel.Foam.Size = UDim2.fromScale(1, 0)
		panel.Fill.Text = "No cup"
		panel.Fill.TextColor3 = C.Muted
		panel.Detail.Text = string.format("Line %d%%", math.floor(D.Line * 100 + 0.5))
		panel.Spill.BackgroundColor3 = C.Linen
	end
	local pour = lastPour
	if contents and contents.Pouring then
		panel.Verdict.Text = "Pouring…"
		panel.Verdict.TextColor3 = C.Sky
	elseif pour and os.clock() - pour.Clock < 3 then
		local text, color = pourVerdict(pour.Level)
		panel.Verdict.Text = text
		panel.Verdict.TextColor3 = color
	else
		panel.Verdict.Text = ""
	end
	Kit.restyle(panel.Pour, if pouringNow then "primary" else "good")

	if os.clock() < nextPanelRefresh then
		return
	end
	nextPanelRefresh = os.clock() + 0.15
	-- The slower texts.
	local ticket = State.ticket(StationUI.selected(STATION))
	local spec = if ticket then ticket.Order.Drink else nil
	panel.Title.Text = if ticket then string.format("🥤 Drinks · #%d %s", ticket.Id, ticket.Name) else "🥤 Drinks"
	if spec then
		local flavor = Menu.get(spec.Flavor)
		panel.Wants.Text = string.format("Wants: %s %s%s", (Menu.SizeNames :: { [string]: string })[spec.Size] or spec.Size, if flavor then flavor.Name else spec.Flavor, if spec.Ice then " · ice" else " · no ice")
	else
		panel.Wants.Text = if ticket then "This ticket has no drink." else "No ticket picked"
	end
	if cup and spec then
		local flavor = stringAttr(cup, "Flavor", "")
		local sizeOk = stringAttr(cup, "Size", "") == spec.Size
		local flavorOk = if flavor == "" then nil else flavor == spec.Flavor
		local iceOk = (cup:GetAttribute("Ice") == true) == spec.Ice
		panel.Checks.Text = string.format("Cup %s   Flavour %s   Ice %s", mark(sizeOk), mark(flavorOk), mark(iceOk))
		panel.Checks.TextColor3 = if sizeOk and flavorOk ~= false and iceOk then C.Olive else C.Berry
	else
		panel.Checks.Text = ""
	end
	for size, button in panel.Sizes do
		Kit.restyle(button, if spec and spec.Size == size and not cup then "primary" else "secondary")
	end
	Kit.restyle(panel.Lid, if contents and contents.Poured and not contents.Pouring then "good" else "ghost")
	local hint = contextHint(cup, contents)
	if hint ~= shownHint then
		shownHint = hint
		StationUI.hint(hint)
	end
end

-------------------------------------------------------------------------------------------------
-- The loop and start-up

local function onFrame()
	local now = Workspace:GetServerTimeNow()
	local clock = os.clock()
	for instance, view in cups do
		if instance.Parent then
			updateCup(view, now, clock)
		end
	end
	updateTosses()
	if StationUI.current() == STATION then
		updatePanel(now, myCup())
	end
end

local function addCup(instance: Instance)
	if instance:IsA("Model") and not cups[instance] then
		cups[instance] = { Model = instance, Text = nil, Presses = {}, MovedAt = -1, Settled = false, Stream = nil, Glow = {}, Drips = {}, Puddle = nil }
	end
end

local function removeCup(instance: Instance)
	local view = cups[instance]
	cups[instance] = nil
	if view then
		clearLocal(view)
	end
	if instance == localCup then
		localCup = nil
		table.clear(localPresses)
		pouringNow = false
	end
end

local function onStation(station: string?)
	if station == STATION then
		roles = scanRoles()
		shownHint = nil
		nextPanelRefresh = 0
		return
	end
	-- Stepping away lets go of the tap.
	pourStop()
end

function DrinksController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "DrinksFx"
	fxFolder.Parent = Workspace
	buildPanel()
end

function DrinksController.start()
	remote = Remotes.get("Drinks")
	StationUI.onInput(STATION, onInput)
	StationUI.Changed:Connect(onStation)
	CollectionService:GetInstanceAddedSignal(TAG_CUP):Connect(addCup)
	CollectionService:GetInstanceRemovedSignal(TAG_CUP):Connect(removeCup)
	for _, instance in CollectionService:GetTagged(TAG_CUP) do
		addCup(instance)
	end
	Remotes.get("StationFx").OnClientEvent:Connect(function(station: any, event: any, data: any)
		if station ~= STATION or event ~= "Lidded" or typeof(data) ~= "table" then
			return
		end
		local score = tonumber(data.Score) or 0
		flash(string.format("Drink for #%s lidded: %d ★", tostring(data.Ticket), score))
		nextPanelRefresh = 0
	end)
	RunService.RenderStepped:Connect(onFrame)
	if StationUI.current() == STATION then
		onStation(STATION)
	end
end

return DrinksController
