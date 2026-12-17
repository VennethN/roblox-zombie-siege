-- Picking a hero in the match: in the waiting room (with a Ready button when the match place was joined
-- directly, e.g. in Studio) and while dead (the choice takes effect when you respawn).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared.Config.Classes)
local Weapons = require(Shared.Config.Weapons)
local Remotes = require(Shared.Remotes)
local UIKit = require(Shared.UI.UIKit)
local Images = require(Shared.UI.Images)
local ClientState = require(Shared.UI.ClientState)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local C = UIKit.Colors
local F = UIKit.Fonts

local ClassPicker = {}

local gui: ScreenGui
local frame: Frame
local cards: { [string]: { Frame: Frame, Stroke: UIStroke } } = {}
local readyButton: TextButton
local title: TextLabel
local ready = false

local function select(classId: string)
	Remotes.get("SelectClass"):FireServer(classId)
	LocalPlayer:SetAttribute("Class", classId)
end

local function build()
	frame = UIKit.frame(gui, { Name = "ClassPicker", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Visible = false })
	title = UIKit.label(frame, "CHOOSE YOUR HERO", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.1, 0), Size = UDim2.fromOffset(800, 44), Font = F.Title, TextSize = 40, TextColor3 = C.Accent })
	local row = UIKit.frame(frame, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1110, 330), BackgroundTransparency = 1 })
	UIKit.list(row, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
	for i, id in Classes.Order do
		local class = Classes.get(id) :: any
		local card = UIKit.panel(row, { Size = UDim2.fromOffset(176, 330), BackgroundTransparency = 0.1, LayoutOrder = i }, class.Color)
		local stroke = UIKit.stroke(card, class.Color, 2, 1)
		local portrait = Instance.new("ImageLabel")
		portrait.BackgroundTransparency = 1
		portrait.Position = UDim2.fromOffset(28, 8)
		portrait.Size = UDim2.fromOffset(120, 120)
		portrait.Image = Images.get(class.Portrait) or ""
		portrait.Parent = card
		if portrait.Image == "" then
			UIKit.badge(card, string.sub(class.Name, 1, 1), class.Color, { Position = UDim2.fromOffset(48, 18), Size = UDim2.fromOffset(80, 80) })
		end
		UIKit.label(card, class.Name, { Position = UDim2.fromOffset(6, 130), Size = UDim2.new(1, -12, 0, 26), Font = F.Heading, TextSize = 22 })
		UIKit.label(card, class.Role, { Position = UDim2.fromOffset(6, 156), Size = UDim2.new(1, -12, 0, 16), Font = F.Body, TextSize = 13, TextColor3 = class.Color })
		-- The hero's fixed kit: its weapons, then its two skills and its innate gift.
		local kit = {}
		for _, id in { class.Primary, class.Sidearm, class.Melee } do
			local weapon = Weapons.get(id)
			if weapon then
				table.insert(kit, weapon.Name)
			end
		end
		local details = string.format("%s\nQ  %s\nF  %s\n%s", table.concat(kit, " · "), class.Abilities.Q.Name, class.Abilities.F.Name, class.Innate.Description)
		UIKit.label(card, details, { Position = UDim2.fromOffset(10, 178), Size = UDim2.new(1, -20, 0, 104), Font = F.Body, TextSize = 12, TextColor3 = C.Bone, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Left })
		UIKit.button(card, "SELECT", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -20, 0, 30), BackgroundColor3 = class.Color }, function()
			select(id)
		end)
		cards[id] = { Frame = card, Stroke = stroke }
	end
	readyButton = UIKit.button(frame, "READY", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 190), Size = UDim2.fromOffset(240, 46) }, function()
		ready = not ready
		Remotes.get("Ready"):FireServer(ready)
	end)
end

local function refresh()
	local phase = GameState:GetAttribute("Phase")
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local dead = LocalPlayer:GetAttribute("InRun") and (not character or not humanoid or humanoid.Health <= 0 or character:GetAttribute("Dead"))
	local waiting = phase == "Waiting" or phase == "Loading"
	local show = waiting or (dead and phase ~= "Results")
	frame.Visible = show == true
	ClientState.setMenu("ClassPicker", show == true and waiting)
	readyButton.Visible = waiting and GameState:GetAttribute("WaitingHost") == true
	readyButton.Text = if ready then "WAITING… (CLICK TO UNREADY)" else "READY"
	title.Text = if waiting then "CHOOSE YOUR HERO" else "YOU FELL · CHOOSE A HERO FOR YOUR RETURN"
	frame.BackgroundTransparency = if waiting then 0.35 else 0.75
	local current = LocalPlayer:GetAttribute("Class")
	for id, card in cards do
		card.Stroke.Transparency = if id == current then 0 else 1
	end
end

function ClassPicker.init()
	gui = UIKit.screen("ClassPicker", 6)
	build()
	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		if clock > 0.2 then
			clock = 0
			refresh()
		end
	end)
end

return ClassPicker
