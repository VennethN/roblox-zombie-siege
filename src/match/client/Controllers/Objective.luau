-- Where to go and what to do, always in view:
--   * a marker over the current objective (the beacon, the supply cache, the evac radio, the landing zone)
--     with what to do there and how far it is, seen through walls;
--   * a pillar of light standing on it while you travel, so you can find it across the map;
--   * an arrow at the edge of the screen when it is behind you or off screen;
--   * "BACK TO THE LIGHT" when you are outside the beacon's circle during a wave;
--   * the campaign briefing at the start of a run: the goal, the route of six beacons, how a run works.
-- Everything comes from GameState attributes the server already publishes (Phase, Act, BeaconPos,
-- BeaconRadius, BeaconName, BeaconCost, SupplyPos, EvacRadioPos, EvacPos, EvacRadius, Campaign, Route).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UIKit = require(Shared.UI.UIKit)
local ClientState = require(Shared.UI.ClientState)
local Campaigns = require(Shared.Config.Campaigns)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local C, F = UIKit.Colors, UIKit.Fonts

local STUDS_TO_METRES = 0.28 -- the compass uses the same scale

local Objective = {}

export type Goal = {
	Title: string, -- what to do, in capitals
	Detail: string?, -- one line under it
	Position: Vector3,
	Color: Color3,
	Radius: number, -- inside this you have arrived: the world marker steps back
	Pillar: boolean, -- a pillar of light marks it
}

local gui: ScreenGui
local anchor: Part
local billboard: BillboardGui
local markerTitle: TextLabel
local markerDistance: TextLabel
local markerIcon: TextLabel
local pillarTop: Attachment
local pillarBottom: Attachment
local pillar: Beam
local edge: Frame
local edgeArrow: TextLabel
local edgeLabel: TextLabel
local warning: TextLabel
local briefing: CanvasGroup
local briefingShown = false

local function root(): BasePart?
	local character = LocalPlayer.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	return if part and part:IsA("BasePart") then part else nil
end

local function vector(name: string): Vector3?
	local value = GameState:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else nil
end

-- The objective right now, or nil (results screen, waiting room).
function Objective.current(): Goal?
	local phase = GameState:GetAttribute("Phase")
	local beacon = vector("BeaconPos")
	local siteName = GameState:GetAttribute("BeaconName") or "the wardfire"
	if phase == "Travel" and beacon then
		local cost = GameState:GetAttribute("BeaconCost") or 0
		return {
			Title = "KINDLE THE WARDFIRE",
			Detail = string.format("%s · hold E%s", siteName, if cost > 0 then string.format(" · %d embers from the squad", cost) else ""),
			Position = beacon,
			Color = C.Accent,
			Radius = 10,
			Pillar = true,
		}
	elseif (phase == "Wave" or phase == "Break" or phase == "Boss") and beacon then
		return {
			Title = if phase == "Boss" then "KILL THE BOSS" else "HOLD THE LIGHT",
			Detail = siteName,
			Position = beacon,
			Color = C.Accent,
			Radius = GameState:GetAttribute("BeaconRadius") or 50,
			Pillar = false,
		}
	elseif phase == "Supply" then
		local supply = vector("SupplyPos")
		if supply then
			return { Title = "WAYFARER'S CACHE", Detail = "hold E at the chest to restock", Position = supply, Color = C.Gold, Radius = 12, Pillar = true }
		end
	elseif phase == "EvacCall" then
		local radio = vector("EvacRadioPos")
		if radio then
			return {
				Title = "CALL THE ESCAPE",
				Detail = string.format("the speaking stone · %d embers", GameState:GetAttribute("EvacCost") or 0),
				Position = radio,
				Color = C.Good,
				Radius = 8,
				Pillar = true,
			}
		end
	elseif phase == "Surge" or phase == "Boarding" then
		local lz = vector("EvacPos")
		if lz then
			return {
				Title = if phase == "Boarding" then "ALL ABOARD" else "HOLD THE LANDING",
				Detail = if phase == "Boarding" then "stand in the landing circle" else "survive until the ship arrives",
				Position = lz,
				Color = C.Good,
				Radius = GameState:GetAttribute("EvacRadius") or 18,
				Pillar = true,
			}
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Building

local function build()
	gui = UIKit.screen("Objective", 3)

	-- World marker: an invisible anchor part the billboard follows.
	anchor = Instance.new("Part")
	anchor.Name = "ObjectiveAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Parent = workspace.CurrentCamera
	billboard = Instance.new("BillboardGui")
	billboard.Name = "ObjectiveMarker"
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = math.huge
	billboard.Size = UDim2.fromOffset(240, 74)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	billboard.Adornee = anchor
	billboard.Enabled = false
	billboard.ResetOnSpawn = false
	billboard.Parent = LocalPlayer:WaitForChild("PlayerGui") -- billboards don't draw inside a ScreenGui
	markerIcon = UIKit.label(billboard, "◆", { Size = UDim2.new(1, 0, 0, 26), Font = F.Title, TextSize = 26, TextStrokeTransparency = 0.4 })
	markerTitle = UIKit.label(billboard, "", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 24), Font = F.Title, TextSize = 22, TextStrokeTransparency = 0.4 })
	markerDistance = UIKit.label(billboard, "", { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 20), Font = F.Mono, TextSize = 16, TextColor3 = C.Bone, TextStrokeTransparency = 0.4 })

	-- Pillar of light: a beam from the ground up, facing the camera, fading towards the top.
	local pillarPart = Instance.new("Part")
	pillarPart.Name = "ObjectivePillar"
	pillarPart.Anchored = true
	pillarPart.CanCollide = false
	pillarPart.CanQuery = false
	pillarPart.CanTouch = false
	pillarPart.Transparency = 1
	pillarPart.Size = Vector3.new(0.2, 0.2, 0.2)
	pillarPart.Parent = workspace.CurrentCamera
	pillarBottom = Instance.new("Attachment")
	pillarBottom.Parent = pillarPart
	pillarTop = Instance.new("Attachment")
	pillarTop.Parent = pillarPart
	pillar = Instance.new("Beam")
	pillar.Attachment0 = pillarBottom
	pillar.Attachment1 = pillarTop
	pillar.FaceCamera = true
	pillar.LightEmission = 1
	pillar.LightInfluence = 0
	pillar.Segments = 1
	pillar.Width0 = 2.6
	pillar.Width1 = 1.2
	pillar.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	pillar.Enabled = false
	pillar.Parent = pillarPart

	-- Edge arrow for an objective off screen.
	edge = UIKit.frame(gui, { Size = UDim2.fromOffset(200, 60), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false })
	edgeArrow = UIKit.label(edge, "▲", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromOffset(34, 34), Font = F.Title, TextSize = 32, TextStrokeTransparency = 0.3 })
	edgeLabel = UIKit.label(edge, "", { Position = UDim2.new(0, 0, 0.6, 0), Size = UDim2.new(1, 0, 0, 20), Font = F.Title, TextSize = 16, TextStrokeTransparency = 0.3 })

	-- Out of the light during a wave.
	warning = UIKit.label(gui, "BACK TO THE LIGHT", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(600, 40),
		Font = F.Title,
		TextSize = 34,
		TextColor3 = C.Bad,
		TextStrokeTransparency = 0.3,
		Visible = false,
	})

	-- Briefing card.
	briefing = Instance.new("CanvasGroup")
	briefing.Name = "Briefing"
	briefing.AnchorPoint = Vector2.new(0.5, 0)
	briefing.Position = UDim2.new(0.5, 0, 0, 150)
	briefing.Size = UDim2.fromOffset(640, 318)
	briefing.BackgroundColor3 = C.Panel
	briefing.BackgroundTransparency = 0.15
	briefing.BorderSizePixel = 0
	briefing.GroupTransparency = 1
	briefing.Visible = false
	briefing.Parent = gui
	UIKit.stroke(briefing, C.Accent, 1, 0.5)
end

local function fillBriefing()
	for _, child in briefing:GetChildren() do
		if not child:IsA("UIStroke") then
			child:Destroy()
		end
	end
	local campaignId = GameState:GetAttribute("Campaign")
	local campaign = if typeof(campaignId) == "string" then Campaigns.get(campaignId) else nil
	local storyModule = if typeof(campaignId) == "string" then Shared:FindFirstChild("Story") and Shared.Story:FindFirstChild(campaignId) else nil
	local ok, story = false, nil
	if storyModule and storyModule:IsA("ModuleScript") then
		ok, story = pcall(require, storyModule)
	end
	local goal = if ok and typeof(story) == "table" and typeof(story.Goal) == "string" then story.Goal else nil
	local title = if campaign then string.upper(campaign.DisplayName) else "THE RUN"
	local region = if campaign then campaign.Region else ""
	UIKit.label(briefing, title, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -40, 0, 40), Font = F.Title, TextSize = 36, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.label(briefing, region, { Position = UDim2.fromOffset(20, 50), Size = UDim2.new(1, -40, 0, 18), Font = F.Light, TextSize = 15, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.label(briefing, goal or "Kindle the six wardfires, kill the boss at the last one, then call the escape and get out.", {
		Position = UDim2.fromOffset(20, 76),
		Size = UDim2.new(1, -40, 0, 58),
		Font = F.Body,
		TextSize = 16,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local route = GameState:GetAttribute("Route")
	if typeof(route) == "string" and route ~= "" then
		UIKit.label(briefing, "ROUTE   " .. string.gsub(route, "|", "  ›  "), {
			Position = UDim2.fromOffset(20, 138),
			Size = UDim2.new(1, -40, 0, 36),
			Font = F.Body,
			TextSize = 14,
			TextColor3 = C.Bone,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
	local steps = table.concat({
		"1   Walk to the wardfire and hold E to kindle it (the squad's embers pay).",
		"2   Hold the light: the Hollow come out of the Dark. Stay inside the circle.",
		"3   When the act is clear, get to the next wardfire before the Dark rises.",
		"4   Kill the boss at the last wardfire, call the ship at the speaking stone, hold, board.",
	}, "\n")
	UIKit.label(briefing, steps, {
		Position = UDim2.fromOffset(20, 180),
		Size = UDim2.new(1, -40, 0, 92),
		Font = F.Light,
		TextSize = 14,
		TextColor3 = C.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	UIKit.label(briefing, "Follow the ◆ marker and the pillar of light.  Tab shows the plan again.\nB: third person   ·   Ctrl: shift lock in third person   ·   I / O: zoom", {
		Position = UDim2.new(0, 20, 1, -44),
		Size = UDim2.new(1, -40, 0, 36),
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = F.Light,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

-- Shown once at the start of each run (insertion: Act 0, travelling to the first beacon).
local function showBriefing()
	fillBriefing()
	briefing.Visible = true
	briefing.GroupTransparency = 1
	TweenService:Create(briefing, TweenInfo.new(0.6), { GroupTransparency = 0 }):Play()
	task.delay(16, function()
		local fade = TweenService:Create(briefing, TweenInfo.new(1.2), { GroupTransparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		if briefing.GroupTransparency >= 0.99 then
			briefing.Visible = false
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Per frame

local function hideAll()
	billboard.Enabled = false
	pillar.Enabled = false
	edge.Visible = false
	warning.Visible = false
end

local function step()
	local goal = Objective.current()
	local me = root()
	local camera = workspace.CurrentCamera
	if not goal or not me or not camera or ClientState.Spectating then
		hideAll()
		return
	end
	local flat = Vector3.new(goal.Position.X - me.Position.X, 0, goal.Position.Z - me.Position.Z)
	local distance = flat.Magnitude
	local arrived = distance <= goal.Radius
	local phase = GameState:GetAttribute("Phase")
	-- Out in the dark during a wave: the one thing that matters is getting back.
	local outside = (phase == "Wave" or phase == "Boss") and not arrived
	warning.Visible = outside
	local title = if outside then "BACK TO THE LIGHT" else goal.Title
	local color = if outside then C.Bad else goal.Color

	anchor.Position = goal.Position
	billboard.Enabled = not arrived
	markerTitle.Text = title
	markerTitle.TextColor3 = color
	markerIcon.TextColor3 = color
	markerDistance.Text = string.format("%d m", math.floor(distance * STUDS_TO_METRES + 0.5))

	pillar.Enabled = goal.Pillar and not arrived
	if pillar.Enabled then
		pillarBottom.WorldPosition = goal.Position
		pillarTop.WorldPosition = goal.Position + Vector3.new(0, 160, 0)
		pillar.Color = ColorSequence.new(color)
	end

	-- Off screen (or behind): an arrow at the edge pointing the way.
	local markerPoint = goal.Position + Vector3.new(0, 9, 0)
	local viewport = camera.ViewportSize
	local screen, onScreen = camera:WorldToViewportPoint(markerPoint)
	local inside = onScreen and screen.X > 40 and screen.X < viewport.X - 40 and screen.Y > 40 and screen.Y < viewport.Y - 40
	if arrived or inside then
		edge.Visible = false
		return
	end
	local local3 = camera.CFrame:PointToObjectSpace(markerPoint)
	local dir = Vector2.new(local3.X, -local3.Y)
	if local3.Z > 0 then
		-- Behind: point by the side it is on, never into the middle of the screen.
		dir = Vector2.new(if local3.X >= 0 then 1 else -1, 0.25)
	end
	if dir.Magnitude < 1e-3 then
		dir = Vector2.new(0, 1)
	end
	dir = dir.Unit
	local half = viewport / 2
	local margin = Vector2.new(half.X - 90, half.Y - 70)
	local scale = math.min(margin.X / math.max(1e-3, math.abs(dir.X)), margin.Y / math.max(1e-3, math.abs(dir.Y)))
	local point = half + dir * scale
	edge.Position = UDim2.fromOffset(point.X, point.Y)
	edge.Visible = true
	edgeArrow.Rotation = math.deg(math.atan2(dir.X, -dir.Y))
	edgeArrow.TextColor3 = color
	edgeLabel.Text = string.format("%s · %d m", title, math.floor(distance * STUDS_TO_METRES + 0.5))
	edgeLabel.TextColor3 = color
end

function Objective.init()
	build()
	local function onPhase()
		local phase = GameState:GetAttribute("Phase")
		if phase == "Travel" and (GameState:GetAttribute("Act") or 0) == 0 then
			if not briefingShown then
				briefingShown = true
				showBriefing()
			end
		elseif phase == "Results" or phase == "Waiting" then
			briefingShown = false
		end
	end
	GameState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()
	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if clock < 1 / 30 then
			return
		end
		clock = 0
		step()
	end)
end

return Objective
