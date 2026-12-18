-- The in-run HUD: act, site, objective and wave progress; a compass with the beacon, supply, evac and
-- teammates; the body diagram (limbs, fractures), health, stamina and status effects; scrip; the weapon,
-- ammo, fire mode and slots; abilities; the squad; crosshair, hit markers and damage direction; the
-- downed and dead overlays; the scope; notifications and banners.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared.Config.Weapons)
local Items = require(Shared.Config.Items)
local Classes = require(Shared.Config.Classes)
local Remotes = require(Shared.Remotes)
local UIKit = require(Shared.UI.UIKit)
local Images = require(Shared.UI.Images)
local ClientState = require(Shared.UI.ClientState)
local EffectsController = require(script.Parent.EffectsController)
local WeaponController = require(script.Parent.WeaponController)
local Objective = require(script.Parent.Objective)

local LocalPlayer = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local C = UIKit.Colors
local F = UIKit.Fonts

local HUD = {}

local gui: ScreenGui
local refs: { [string]: any } = {}
local hitAlpha = 0
local hitKill = false
local hitHead = false
local hitPop = 1 -- the hit marker's size, springing back to 1 after each hit
local lastTick = 0
local streak = 0 -- kills in a quick run (each within STREAK_GAP of the last)
local streakEnds = 0
local STREAK_GAP = 3
local damageMarks: { { Frame: Frame, Arc: Frame, From: Vector3, Ends: number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function fmtTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local l = UIKit.label(parent, text, props)
	l.TextStrokeTransparency = 0.6
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	return l
end

---------------------------------------------------------------------------------------------------
-- Building

local function buildTop()
	local top = UIKit.frame(gui, {
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(640, 108),
		BackgroundTransparency = 1,
	})
	refs.Act = label(top, "", { Size = UDim2.new(1, 0, 0, 26), Font = F.Heading, TextSize = 24, TextColor3 = C.Accent })
	-- Six pips, one per beacon: lit, the one being held or walked to, still ahead.
	local pips = UIKit.frame(top, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 28), Size = UDim2.fromOffset(6 * 22, 10), BackgroundTransparency = 1 })
	UIKit.list(pips, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	refs.Pips = {}
	for i = 1, 6 do
		local pip = UIKit.frame(pips, { Size = UDim2.fromOffset(10, 10), Rotation = 45, BackgroundColor3 = C.Muted, BackgroundTransparency = 0.6, LayoutOrder = i })
		refs.Pips[i] = pip
	end
	refs.Objective = label(top, "", { Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 24), Font = F.Heading, TextSize = 20, TextColor3 = C.Text })
	local bar = UIKit.bar(top, UDim2.new(0.6, 0, 0, 10), C.Accent, { Position = UDim2.new(0.2, 0, 0, 72) })
	refs.WaveBar = bar
	refs.Timer = label(top, "", { Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 0, 22), Font = F.Mono, TextSize = 17, TextColor3 = C.Bone })
	-- Compass
	local compass = UIKit.frame(gui, {
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 122),
		Size = UDim2.fromOffset(420, 22),
		BackgroundTransparency = 0.6,
		ClipsDescendants = true,
	})
	UIKit.stroke(compass, C.Bone, 1, 0.8)
	refs.Compass = compass
	refs.CompassMarks = {}
	for i, letter in { "N", "NE", "E", "SE", "S", "SW", "W", "NW" } do
		local mark = label(compass, letter, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(26, 18),
			Font = F.Mono,
			TextSize = if #letter == 1 then 14 else 11,
			TextColor3 = if letter == "N" then C.Accent else C.Muted,
		})
		refs.CompassMarks[i] = { Label = mark, Angle = (i - 1) * 45 }
	end
	refs.CompassPins = {}
	refs.Banner = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(900, 64),
		Font = F.Title,
		TextSize = 52,
		TextColor3 = C.Text,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	refs.BannerSub = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 46),
		Size = UDim2.fromOffset(900, 28),
		Font = F.Body,
		TextSize = 20,
		TextColor3 = C.Bone,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	refs.Notify = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -230),
		Size = UDim2.fromOffset(700, 26),
		Font = F.Body,
		TextSize = 18,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	refs.Hint = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -200),
		Size = UDim2.fromOffset(700, 22),
		Font = F.Body,
		TextSize = 15,
		TextColor3 = C.Accent,
	})
end

local LIMB_BOXES = {
	{ "Head", UDim2.fromOffset(19, 0), UDim2.fromOffset(18, 18) },
	{ "Torso", UDim2.fromOffset(15, 20), UDim2.fromOffset(26, 32) },
	{ "LeftArm", UDim2.fromOffset(4, 20), UDim2.fromOffset(9, 30) },
	{ "RightArm", UDim2.fromOffset(43, 20), UDim2.fromOffset(9, 30) },
	{ "LeftLeg", UDim2.fromOffset(15, 54), UDim2.fromOffset(12, 34) },
	{ "RightLeg", UDim2.fromOffset(29, 54), UDim2.fromOffset(12, 34) },
}

local function buildVitals()
	local panel = UIKit.panel(gui, {
		Name = "Vitals",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		Size = UDim2.fromOffset(330, 112),
		BackgroundTransparency = 0.35,
	})
	local body = UIKit.frame(panel, { Position = UDim2.fromOffset(10, 12), Size = UDim2.fromOffset(56, 90), BackgroundTransparency = 1 })
	refs.Limbs = {}
	for _, spec in LIMB_BOXES do
		local box = UIKit.frame(body, { Position = spec[2], Size = spec[3], BackgroundColor3 = C.Good, BackgroundTransparency = 0.15 })
		UIKit.corner(box, 2)
		refs.Limbs[spec[1]] = box
	end
	refs.Health = UIKit.bar(panel, UDim2.fromOffset(236, 18), C.Good, { Position = UDim2.fromOffset(80, 12) })
	refs.Stamina = UIKit.bar(panel, UDim2.fromOffset(236, 6), C.Stamina, { Position = UDim2.fromOffset(80, 36) })
	refs.Status = label(panel, "", {
		Position = UDim2.fromOffset(80, 46),
		Size = UDim2.fromOffset(240, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = F.Body,
		TextSize = 13,
		TextColor3 = C.Bone,
		RichText = true,
	})
	refs.Scrip = label(panel, "", {
		Position = UDim2.fromOffset(80, 84),
		Size = UDim2.fromOffset(240, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = F.Mono,
		TextSize = 16,
		TextColor3 = C.Gold,
	})
end

local function buildWeapon()
	local panel = UIKit.panel(gui, {
		Name = "Weapon",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.fromOffset(330, 112),
		BackgroundTransparency = 0.35,
	})
	refs.WeaponName = label(panel, "", {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(200, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = F.Heading,
		TextSize = 18,
	})
	refs.FireMode = label(panel, "", {
		Position = UDim2.fromOffset(12, 28),
		Size = UDim2.fromOffset(200, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = F.Mono,
		TextSize = 13,
		TextColor3 = C.Muted,
	})
	refs.Mag = label(panel, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -78, 0, 4),
		Size = UDim2.fromOffset(110, 46),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = F.Mono,
		TextSize = 40,
	})
	refs.Reserve = label(panel, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 22),
		Size = UDim2.fromOffset(64, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = F.Mono,
		TextSize = 18,
		TextColor3 = C.Muted,
	})
	-- The rune staff's mana (in place of rounds).
	refs.ManaBar = UIKit.bar(panel, UDim2.fromOffset(150, 8), Color3.fromRGB(110, 190, 228), { Position = UDim2.new(1, -164, 0, 40) })
	refs.ManaBar.Frame.Visible = false
	local slots = UIKit.frame(panel, { Position = UDim2.fromOffset(10, 56), Size = UDim2.new(1, -20, 0, 48), BackgroundTransparency = 1 })
	UIKit.list(slots, Enum.FillDirection.Horizontal, 4)
	refs.Slots = {}
	for slot = 1, 5 do
		local box = UIKit.frame(slots, { Size = UDim2.fromOffset(58, 48), BackgroundColor3 = C.PanelLight, BackgroundTransparency = 0.3, LayoutOrder = slot })
		UIKit.corner(box, 3)
		local stroke = UIKit.stroke(box, C.Accent, 1, 0.9)
		local key = label(box, tostring(slot), { Position = UDim2.fromOffset(3, 1), Size = UDim2.fromOffset(12, 12), Font = F.Mono, TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Left })
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Position = UDim2.fromOffset(9, 6)
		icon.Size = UDim2.fromOffset(40, 30)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Parent = box
		local text = label(box, "", { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 14), Font = F.Body, TextSize = 11, TextColor3 = C.Bone })
		refs.Slots[slot] = { Box = box, Stroke = stroke, Icon = icon, Text = text, Key = key }
	end
	-- Abilities
	local abilities = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -358, 1, -18),
		Size = UDim2.fromOffset(124, 60),
		BackgroundTransparency = 1,
	})
	UIKit.list(abilities, Enum.FillDirection.Horizontal, 6)
	refs.Abilities = {}
	for i, slot in { "Q", "F" } do
		local box = UIKit.panel(abilities, { Size = UDim2.fromOffset(58, 58), BackgroundTransparency = 0.35, LayoutOrder = i })
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Position = UDim2.fromOffset(9, 6)
		icon.Size = UDim2.fromOffset(40, 40)
		icon.Parent = box
		local key = label(box, slot, { Position = UDim2.fromOffset(3, 2), Size = UDim2.fromOffset(14, 14), Font = F.Mono, TextSize = 12, TextColor3 = C.Accent })
		local name = label(box, "", { Position = UDim2.fromOffset(2, 40), Size = UDim2.new(1, -4, 0, 16), Font = F.Body, TextSize = 9, TextColor3 = C.Bone, TextScaled = true })
		local shade = UIKit.frame(box, { Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, ZIndex = 5 })
		local count = label(box, "", { Size = UDim2.fromScale(1, 1), Font = F.Mono, TextSize = 20, ZIndex = 6 })
		refs.Abilities[slot] = { Icon = icon, Name = name, Shade = shade, Count = count, Key = key }
	end
end

local function buildSquad()
	local list = UIKit.frame(gui, {
		Name = "Squad",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 150),
		Size = UDim2.fromOffset(200, 220),
		BackgroundTransparency = 1,
	})
	UIKit.list(list, Enum.FillDirection.Vertical, 6)
	refs.SquadList = list
	refs.SquadRows = {}
end

local function buildCenter()
	local dot = UIKit.frame(gui, {
		Name = "Crosshair",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = C.Text,
		BackgroundTransparency = 0.25,
	})
	UIKit.corner(dot, 2)
	refs.Crosshair = dot
	-- The bow's draw and the staff's charge, under the crosshair.
	refs.DrawMeter = UIKit.bar(gui, UDim2.fromOffset(90, 5), C.Accent, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 26) })
	refs.DrawMeter.Frame.Visible = false
	local hit = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Rotation = 45,
	})
	refs.HitScale = Instance.new("UIScale")
	refs.HitScale.Parent = hit
	-- Kills in a quick run: a counter under the crosshair.
	refs.Streak = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 34),
		Size = UDim2.fromOffset(240, 30),
		Font = F.Title,
		TextSize = 22,
		TextColor3 = C.Gold,
		TextStrokeTransparency = 0.4,
		TextTransparency = 1,
	})
	refs.StreakScale = Instance.new("UIScale")
	refs.StreakScale.Parent = refs.Streak
	refs.HitBars = {}
	for _, spec in { { 0.5, 0 }, { 0.5, 1 }, { 0, 0.5 }, { 1, 0.5 } } do
		local bar = UIKit.frame(hit, {
			AnchorPoint = Vector2.new(spec[1], spec[2]),
			Position = UDim2.fromScale(spec[1], spec[2]),
			Size = if spec[1] == 0.5 then UDim2.fromOffset(2, 9) else UDim2.fromOffset(9, 2),
			BackgroundColor3 = C.Text,
			BackgroundTransparency = 1,
		})
		table.insert(refs.HitBars, bar)
	end
	refs.Damage = UIKit.frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(220, 220),
		BackgroundTransparency = 1,
	})
	-- Downed / dead overlay
	refs.DownText = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(700, 60),
		Font = F.Heading,
		TextSize = 26,
		TextColor3 = C.Bad,
		RichText = true,
	})
	-- Scope
	local scope = Instance.new("Frame")
	scope.Name = "Scope"
	scope.BackgroundTransparency = 1
	scope.Size = UDim2.fromScale(1, 1)
	scope.Visible = false
	scope.Parent = gui
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.62, 0.62)
	ring.SizeConstraint = Enum.SizeConstraint.RelativeYY
	ring.BackgroundTransparency = 1
	ring.Parent = scope
	UIKit.corner(ring, 2000)
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Thickness = 1400
	ringStroke.Color = Color3.new(0, 0, 0)
	ringStroke.Parent = ring
	for _, spec in { { UDim2.fromOffset(1, 2000), UDim2.fromScale(0.5, 0.5) }, { UDim2.fromOffset(2000, 1), UDim2.fromScale(0.5, 0.5) } } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = spec[2]
		line.Size = spec[1]
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BorderSizePixel = 0
		line.Parent = scope
	end
	refs.Scope = scope
end

---------------------------------------------------------------------------------------------------
-- Updating

local function limbColor(value: number, max: number, fractured: boolean): Color3
	if fractured then
		return Color3.fromRGB(60, 60, 60)
	end
	local r = math.clamp(value / max, 0, 1)
	return C.Bad:Lerp(C.Good, r)
end

local LIMB_MAX = { Head = 40, LeftArm = 60, RightArm = 60, LeftLeg = 70, RightLeg = 70 }

local function updateVitals()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	local ratio = humanoid.Health / math.max(1, humanoid.MaxHealth)
	refs.Health.set(ratio, string.format("%d", math.ceil(humanoid.Health)))
	refs.Health.Fill.BackgroundColor3 = if character:GetAttribute("Rot") then Color3.fromRGB(150, 110, 170) else C.Bad:Lerp(C.Good, ratio)
	refs.Stamina.set(ClientState.Stamina / math.max(1, ClientState.MaxStamina))
	for limb, box in refs.Limbs do
		if limb == "Torso" then
			box.BackgroundColor3 = limbColor(humanoid.Health, humanoid.MaxHealth, false)
		else
			box.BackgroundColor3 = limbColor(character:GetAttribute("Limb_" .. limb) or LIMB_MAX[limb], LIMB_MAX[limb], character:GetAttribute("Frac_" .. limb) == true)
		end
	end
	local status = {}
	local bleed = character:GetAttribute("Bleed") or 0
	if bleed > 0 then
		table.insert(status, string.format('<font color="#d65440">BLEEDING x%d</font>', bleed))
	end
	local fractured = {}
	for limb in LIMB_MAX do
		if character:GetAttribute("Frac_" .. limb) then
			table.insert(fractured, limb)
		end
	end
	if #fractured > 0 then
		table.insert(status, '<font color="#c8b46e">FRACTURE: ' .. table.concat(fractured, ", ") .. "</font>")
	end
	if character:GetAttribute("Concussed") then
		table.insert(status, '<font color="#c8b46e">DAZED</font>')
	end
	if character:GetAttribute("Gas") then
		table.insert(status, '<font color="#a6c85a">FUMES</font>')
	end
	if character:GetAttribute("Rot") then
		table.insert(status, '<font color="#9a6eaa">ROT: healing -30%</font>')
	end
	if character:GetAttribute("Rooted") then
		table.insert(status, '<font color="#d65440">CHAINED</font>')
	end
	local vest, helmet, mask = character:GetAttribute("Vest"), character:GetAttribute("Helmet"), character:GetAttribute("Mask")
	local gear = {}
	if vest then
		table.insert(gear, string.format("Armour %d", vest))
	end
	if helmet then
		table.insert(gear, string.format("Helm %d", helmet))
	end
	if mask then
		table.insert(gear, string.format("Mask %ds", math.floor(mask)))
	end
	if character:GetAttribute("Lifeline") then
		table.insert(gear, "Second Wind")
	end
	if #gear > 0 then
		table.insert(status, '<font color="#96a0aa">' .. table.concat(gear, " · ") .. "</font>")
	end
	refs.Status.Text = table.concat(status, "  ")
	refs.Scrip.Text = string.format("EMBERS  %d", LocalPlayer:GetAttribute("Scrip") or 0)
end

local function setIcon(image: ImageLabel, name: string?)
	local id = name and Images.get(name)
	image.Image = id or ""
	image.Visible = id ~= nil
end

local function updateWeapon()
	local slot = ClientState.Slot
	local weaponId = LocalPlayer:GetAttribute("Weapon_" .. slot)
	local weapon = Weapons.get(weaponId)
	if slot == 4 then
		local id = LocalPlayer:GetAttribute("SelectedMed")
		local item = Items.get(id)
		refs.WeaponName.Text = if item then item.Name else "Remedies"
		refs.FireMode.Text = if item then "LMB: use · 4: next" else ""
		refs.Mag.Text = if item then tostring(LocalPlayer:GetAttribute("Item_" .. item.Id) or 0) else "0"
		refs.Reserve.Text = ""
	elseif slot == 5 then
		local id = LocalPlayer:GetAttribute("SelectedThrow")
		local item = Items.get(id)
		refs.WeaponName.Text = if item then item.Name else "Throwable"
		refs.FireMode.Text = if item then "LMB: throw · 5: next" else ""
		refs.Mag.Text = if item then tostring(LocalPlayer:GetAttribute("Item_" .. item.Id) or 0) else "0"
		refs.Reserve.Text = ""
	elseif weapon then
		refs.WeaponName.Text = weapon.Name
		refs.ManaBar.Frame.Visible = weapon.Kind == "Staff"
		if weapon.Kind == "Bow" then
			-- Arrows in the quiver; no magazine.
			local arrows = WeaponController.mag(slot)
			refs.FireMode.Text = if ClientState.Draw > 0 then string.format("DRAWN %d%%", math.floor(ClientState.Draw * 100)) else "HOLD LMB: DRAW · RELEASE: LOOSE"
			refs.Mag.Text = tostring(arrows)
			refs.Mag.TextColor3 = if arrows == 0 then C.Bad elseif arrows <= 8 then C.Orange else C.Text
			refs.Reserve.Text = "ARROWS"
		elseif weapon.Kind == "Staff" then
			local mana = ClientState.Mana or 0
			local max = ClientState.ManaMax or 100
			refs.FireMode.Text = if ClientState.Charge >= 1 then "CHARGED · RELEASE RMB" elseif ClientState.Charge > 0 then "CHARGING" else "RMB HOLD: CHARGE"
			refs.Mag.Text = tostring(math.floor(mana))
			refs.Mag.TextColor3 = if mana < (weapon.Mana and weapon.Mana.Cost or 5) then C.Bad elseif mana < max * 0.25 then C.Orange else C.Text
			refs.Reserve.Text = "MANA"
			refs.ManaBar.set(mana / math.max(1, max))
		elseif weapon.Kind == "Gun" then
			local mode = LocalPlayer:GetAttribute("FireMode_" .. slot) or (weapon.Modes and weapon.Modes[1]) or ""
			refs.FireMode.Text = string.upper(mode) .. (if ClientState.Reloading then "  ·  RELOADING" else "")
			local mag = WeaponController.mag(slot)
			refs.Mag.Text = tostring(mag)
			refs.Mag.TextColor3 = if mag == 0 then C.Bad elseif mag <= (weapon.Mag or 30) * 0.25 then C.Orange else C.Text
			refs.Reserve.Text = "/ " .. tostring(WeaponController.reserve(slot))
		else
			refs.FireMode.Text = if weapon.Shield then "LMB sword · RMB shield bash · V raise shield" else "LMB light · RMB heavy · V block"
			refs.Mag.Text = ""
			refs.Reserve.Text = ""
		end
	else
		refs.WeaponName.Text = ""
		refs.FireMode.Text = ""
		refs.Mag.Text = ""
		refs.Reserve.Text = ""
	end
	if not weapon or slot > 3 then
		refs.ManaBar.Frame.Visible = false
	end
	for i, s in refs.Slots do
		s.Stroke.Transparency = if i == slot then 0.1 else 0.9
		s.Box.BackgroundTransparency = if i == slot then 0.1 else 0.45
		if i <= 3 then
			local w = Weapons.get(LocalPlayer:GetAttribute("Weapon_" .. i))
			s.Text.Text = if w then w.Name:match("^(%S+)") or w.Name else ""
			setIcon(s.Icon, w and ("Item_" .. w.Model))
			s.Box.Visible = w ~= nil
		elseif i == 4 then
			local total = 0
			for _, id in Items.MedicalOrder do
				total += LocalPlayer:GetAttribute("Item_" .. id) or 0
			end
			local selected = LocalPlayer:GetAttribute("SelectedMed")
			s.Text.Text = string.format("Heals %d", total)
			setIcon(s.Icon, "Item_" .. (if typeof(selected) == "string" then selected else "Bandage"))
		else
			local total = 0
			for _, id in Items.ThrowableOrder do
				total += LocalPlayer:GetAttribute("Item_" .. id) or 0
			end
			local selected = LocalPlayer:GetAttribute("SelectedThrow")
			s.Text.Text = string.format("Throw %d", total)
			setIcon(s.Icon, "Item_" .. (if typeof(selected) == "string" then selected else "Frag"))
		end
	end
	-- Abilities
	local class = Classes.get(LocalPlayer:GetAttribute("Class"))
	for _, key in { "Q", "F" } do
		local a = refs.Abilities[key]
		local ability = class and (class.Abilities :: any)[key]
		a.Name.Text = if ability then ability.Name else ""
		setIcon(a.Icon, ability and ability.Icon)
		local ready = LocalPlayer:GetAttribute("CD_" .. key) or 0
		local left = ready - now()
		if ability and left > 0 then
			a.Shade.Size = UDim2.fromScale(1, math.clamp(left / ability.Cooldown, 0, 1))
			a.Count.Text = tostring(math.ceil(left))
		else
			a.Shade.Size = UDim2.fromScale(1, 0)
			a.Count.Text = ""
		end
	end
end

local function squadMembers(): { Model }
	local out = {}
	for _, player in Players:GetPlayers() do
		if player ~= LocalPlayer and player:GetAttribute("InRun") then
			local character = player.Character
			if character then
				table.insert(out, character)
			end
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		for _, bot in bots:GetChildren() do
			if bot:IsA("Model") then
				table.insert(out, bot)
			end
		end
	end
	return out
end

local function updateSquad()
	local members = squadMembers()
	for i, member in members do
		local row = refs.SquadRows[i]
		if not row then
			local frame = UIKit.panel(refs.SquadList, { Size = UDim2.fromOffset(200, 40), BackgroundTransparency = 0.4, LayoutOrder = i })
			local name = label(frame, "", { Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, Font = F.Body, TextSize = 13 })
			local bar = UIKit.bar(frame, UDim2.new(1, -16, 0, 8), C.Good, { Position = UDim2.fromOffset(8, 23) })
			row = { Frame = frame, Name = name, Bar = bar }
			refs.SquadRows[i] = row
		end
		row.Frame.Visible = true
		local humanoid = member:FindFirstChildOfClass("Humanoid")
		local classId = member:GetAttribute("Class")
		local class = Classes.get(classId)
		local display = member.Name
		local player = Players:GetPlayerFromCharacter(member)
		if player then
			display = player.DisplayName
		end
		local state = ""
		if member:GetAttribute("Dead") or (humanoid and humanoid.Health <= 0) then
			state = "  DEAD"
		elseif member:GetAttribute("Downed") then
			local left = (member:GetAttribute("DownedUntil") or now()) - now()
			state = string.format("  DOWN %ds", math.max(0, math.ceil(left)))
		end
		row.Name.Text = display .. (if class then " · " .. class.Name else "") .. state
		row.Name.TextColor3 = if state ~= "" then C.Bad else C.Text
		local ratio = if humanoid then humanoid.Health / math.max(1, humanoid.MaxHealth) else 0
		row.Bar.set(if member:GetAttribute("Downed") then 0 else ratio)
		row.Bar.Fill.BackgroundColor3 = C.Bad:Lerp(C.Good, ratio)
	end
	for i = #members + 1, #refs.SquadRows do
		refs.SquadRows[i].Frame.Visible = false
	end
end

local function updateTop()
	local phase = GameState:GetAttribute("Phase")
	local act = GameState:GetAttribute("Act") or 0
	local actName = GameState:GetAttribute("ActName") or ""
	local siteName = GameState:GetAttribute("BeaconName") or ""
	local title = GameState:GetAttribute("ActTitle")
	if act > 0 then
		refs.Act.Text = string.format("ACT %s  ·  %s", actName, title or siteName)
	else
		refs.Act.Text = GameState:GetAttribute("StoryTitle") or GameState:GetAttribute("CampaignName") or ""
	end
	local objective = GameState:GetAttribute("Objective")
	local killed = GameState:GetAttribute("Killed") or 0
	local quota = GameState:GetAttribute("Quota") or 0
	local timerText = ""
	local endsAt = GameState:GetAttribute("PhaseEndsAt") or 0
	if phase == "Travel" then
		local cost = GameState:GetAttribute("BeaconCost") or 0
		objective = string.format("Kindle the wardfire at %s%s", siteName, if cost > 0 then string.format(" (%d embers)", cost) else "")
		local neglect = GameState:GetAttribute("NeglectEnds")
		if GameState:GetAttribute("Stalker") then
			timerText = "THE PALE KNIGHT HUNTS YOU"
		elseif neglect then
			timerText = "The Dark rises in " .. fmtTime(neglect - now())
		end
		refs.WaveBar.Frame.Visible = false
	elseif phase == "Wave" or phase == "Boss" then
		refs.WaveBar.Frame.Visible = quota > 0
		refs.WaveBar.set(if quota > 0 then killed / quota else 0, string.format("%d / %d", killed, quota))
		local round = GameState:GetAttribute("Round") or 0
		local wave, waves = GameState:GetAttribute("Wave") or 1, GameState:GetAttribute("WavesInRound") or 1
		timerText = if phase == "Boss" then "Bring it down" else string.format("Round %d  ·  wave %d/%d", round, wave, waves)
	elseif phase == "Break" then
		refs.WaveBar.Frame.Visible = false
		timerText = "Next wave in " .. fmtTime(endsAt - now())
	elseif phase == "Supply" then
		refs.WaveBar.Frame.Visible = false
		objective = "Wayfarer's cache: restock (E at the chest) or vote to skip"
		timerText = string.format("%s  ·  skip votes %d", fmtTime((GameState:GetAttribute("SupplyEnds") or now()) - now()), GameState:GetAttribute("SupplyVotes") or 0)
	elseif phase == "EvacCall" then
		refs.WaveBar.Frame.Visible = false
		objective = string.format("Call the escape at the speaking stone (%d embers)", GameState:GetAttribute("EvacCost") or 0)
	elseif phase == "Surge" then
		refs.WaveBar.Frame.Visible = false
		objective = "Hold the landing until the ship arrives"
		timerText = fmtTime(endsAt - now())
	elseif phase == "Boarding" then
		refs.WaveBar.Frame.Visible = false
		objective = "GET TO THE LANDING"
		timerText = "Leaving in " .. fmtTime(endsAt - now())
	elseif phase == "Waiting" then
		refs.WaveBar.Frame.Visible = false
		objective = "Waiting for the squad"
	else
		refs.WaveBar.Frame.Visible = false
	end
	-- Distance to where you need to be, and the warning when a wave catches you outside the light.
	local goal = Objective.current()
	local character = LocalPlayer.Character
	local me = character and character:FindFirstChild("HumanoidRootPart")
	refs.Objective.TextColor3 = C.Text
	if goal and me and me:IsA("BasePart") then
		local flat = Vector3.new(goal.Position.X - me.Position.X, 0, goal.Position.Z - me.Position.Z).Magnitude
		if flat > goal.Radius then
			if phase == "Wave" or phase == "Boss" then
				objective = "BACK TO THE LIGHT · " .. math.floor(flat * 0.28 + 0.5) .. " m"
				refs.Objective.TextColor3 = C.Bad
			elseif objective and objective ~= "" then
				objective ..= "  ·  " .. math.floor(flat * 0.28 + 0.5) .. " m"
			end
		end
	end
	refs.Objective.Text = objective or ""
	local travelling = phase == "Travel"
	local currentPip = if travelling then act + 1 else act
	for i, pip in refs.Pips do
		if i < currentPip then
			pip.BackgroundColor3, pip.BackgroundTransparency = C.Good, 0.1
		elseif i == currentPip then
			pip.BackgroundColor3, pip.BackgroundTransparency = C.Accent, 0
		else
			pip.BackgroundColor3, pip.BackgroundTransparency = C.Muted, 0.6
		end
	end
	refs.Timer.Text = timerText
	refs.Timer.TextColor3 = if GameState:GetAttribute("Stalker") or (phase == "Travel" and (GameState:GetAttribute("NeglectEnds") or math.huge) - now() < 30) then C.Bad else C.Bone
end

-- Compass pins: beacon, supply, evac, teammates.
local function pin(key: string, color: Color3, text: string): TextLabel
	local p = refs.CompassPins[key]
	if not p then
		p = label(refs.Compass, text, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(60, 18), Font = F.Body, TextSize = 11, TextColor3 = color, ZIndex = 3 })
		refs.CompassPins[key] = p
	end
	p.Text = text
	p.TextColor3 = color
	return p
end

local function placeOnCompass(element: GuiObject, bearing: number, yaw: number, width: number): boolean
	local delta = ((bearing - yaw + 540) % 360) - 180
	if math.abs(delta) > 90 then
		element.Visible = false
		return false
	end
	element.Visible = true
	element.Position = UDim2.new(0.5, delta / 90 * width / 2, 0.5, 0)
	return true
end

local function updateCompass()
	local camera = workspace.CurrentCamera
	local look = camera.CFrame.LookVector
	local yaw = math.deg(math.atan2(look.X, -look.Z)) % 360
	local width = refs.Compass.AbsoluteSize.X
	for _, mark in refs.CompassMarks do
		placeOnCompass(mark.Label, mark.Angle, yaw, width)
	end
	local origin = camera.CFrame.Position
	local function bearingTo(position: Vector3): (number, number)
		local d = position - origin
		return math.deg(math.atan2(d.X, -d.Z)) % 360, Vector3.new(d.X, 0, d.Z).Magnitude
	end
	local active: { [string]: boolean } = {}
	local beacon = GameState:GetAttribute("BeaconPos")
	if typeof(beacon) == "Vector3" then
		local b, dist = bearingTo(beacon)
		local p = pin("Beacon", C.Accent, string.format("◆ %dm", math.floor(dist * 0.28)))
		placeOnCompass(p, b, yaw, width)
		active.Beacon = true
	end
	local supply = GameState:GetAttribute("SupplyPos")
	if typeof(supply) == "Vector3" and GameState:GetAttribute("SupplyOpen") then
		local b, dist = bearingTo(supply)
		placeOnCompass(pin("Supply", C.Gold, string.format("▣ %dm", math.floor(dist * 0.28))), b, yaw, width)
		active.Supply = true
	end
	local evac = GameState:GetAttribute("EvacPos")
	if typeof(evac) == "Vector3" and GameState:GetAttribute("EvacState") then
		local target = if GameState:GetAttribute("EvacState") == "Radio" then GameState:GetAttribute("EvacRadioPos") else evac
		if typeof(target) == "Vector3" then
			local b, dist = bearingTo(target)
			placeOnCompass(pin("Evac", C.Good, string.format("✚ %dm", math.floor(dist * 0.28))), b, yaw, width)
			active.Evac = true
		end
	end
	for i, member in squadMembers() do
		local root = member:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local b = bearingTo(root.Position)
			local key = "M" .. i
			local color = if member:GetAttribute("Downed") then C.Bad else C.Shield
			placeOnCompass(pin(key, color, if member:GetAttribute("Downed") then "✖" else "•"), b, yaw, width)
			active[key] = true
		end
	end
	for key, p in refs.CompassPins do
		if not active[key] then
			p.Visible = false
		end
	end
end

local function updateOverlay()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and character:GetAttribute("Downed") then
		local left = (character:GetAttribute("DownedUntil") or now()) - now()
		refs.DownText.Text = string.format("YOU ARE DOWN<br/><font size=\"18\" color=\"#e8e2d2\">Bleeding out in %ds · fight on with your sidearm · a teammate can revive you (E)</font>", math.max(0, math.ceil(left)))
	elseif LocalPlayer:GetAttribute("InRun") and (not character or not humanoid or humanoid.Health <= 0 or character:GetAttribute("Dead")) then
		local spectating = ClientState.Spectating
		local who = if spectating then spectating.Name else "the squad"
		refs.DownText.Text = string.format("YOU DIED<br/><font size=\"18\" color=\"#e8e2d2\">You return when the next wardfire is kindled · watching %s</font>", who)
	else
		refs.DownText.Text = ""
	end
	-- Hint line
	local hint = ""
	if character and character:GetAttribute("InDark") then
		hint = "You are outside the light: get back inside the circle"
	elseif LocalPlayer:GetAttribute("DraftPending") then
		hint = "Power card ready: press T"
	end
	refs.Hint.Text = hint
	refs.Hint.TextColor3 = if character and character:GetAttribute("InDark") then C.Bad else C.Accent
end

local function updateCenter(dt: number)
	local weapon = Weapons.get(LocalPlayer:GetAttribute("Weapon_" .. ClientState.Slot))
	local scoped = weapon and weapon.Scope and ClientState.AdsAlpha > 0.92
	refs.Scope.Visible = scoped == true
	-- First person aims through the sights; third person keeps the dot while aiming (shift lock off aims
	-- with the cursor instead).
	local aimingAway = if ClientState.ThirdPerson then ClientState.FreeMouse else ClientState.AdsAlpha >= 0.3
	refs.Crosshair.Visible = not aimingAway and not scoped and not ClientState.Sprinting and not ClientState.MenuOpen
	local meter = if ClientState.Draw > 0 then ClientState.Draw else ClientState.Charge
	refs.DrawMeter.Frame.Visible = meter > 0 and not ClientState.MenuOpen
	if meter > 0 then
		refs.DrawMeter.set(meter)
		refs.DrawMeter.Fill.BackgroundColor3 = if meter >= 1 then C.Good elseif ClientState.Charge > 0 then Color3.fromRGB(110, 190, 228) else C.Accent
	end
	hitAlpha = math.max(0, hitAlpha - dt * (if hitKill then 2.6 else 4))
	hitPop += (1 - hitPop) * math.min(1, dt * 16)
	refs.HitScale.Scale = hitPop
	for _, bar in refs.HitBars do
		bar.BackgroundTransparency = 1 - hitAlpha
		bar.BackgroundColor3 = if hitKill then C.Bad elseif hitHead then C.Gold else C.Text
	end
	-- The kill streak counter fades once the run of kills ends.
	local streakLeft = streakEnds - os.clock()
	refs.StreakScale.Scale += (1 - refs.StreakScale.Scale) * math.min(1, dt * 12)
	refs.Streak.TextTransparency = if streak >= 2 then math.clamp(1 - streakLeft / 0.6, 0, 1) else 1
	refs.Streak.TextStrokeTransparency = 0.4 + 0.6 * refs.Streak.TextTransparency
	if streakLeft <= 0 then
		streak = 0
	end
	-- Damage direction marks
	local camera = workspace.CurrentCamera
	for i = #damageMarks, 1, -1 do
		local mark = damageMarks[i]
		local left = mark.Ends - os.clock()
		if left <= 0 then
			mark.Frame:Destroy()
			table.remove(damageMarks, i)
		else
			local d = mark.From - camera.CFrame.Position
			local localDir = camera.CFrame:VectorToObjectSpace(d)
			local angle = math.atan2(localDir.X, -localDir.Z)
			mark.Frame.Rotation = math.deg(angle)
			mark.Arc.BackgroundTransparency = 1 - math.clamp(left, 0, 1) * 0.85
		end
	end
end

---------------------------------------------------------------------------------------------------

function HUD.banner(title: string, subtitle: string?, color: Color3?)
	refs.Banner.Text = title
	refs.Banner.TextColor3 = color or C.Text
	refs.BannerSub.Text = subtitle or ""
	for _, l in { refs.Banner, refs.BannerSub } do
		l.TextTransparency = 0
		l.TextStrokeTransparency = 0.5
		TweenService:Create(l, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end
end

function HUD.notify(text: string, color: Color3?, duration: number?)
	refs.Notify.Text = text
	refs.Notify.TextColor3 = color or C.Text
	refs.Notify.TextTransparency = 0
	refs.Notify.TextStrokeTransparency = 0.5
	TweenService:Create(refs.Notify, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, duration or 2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
end

local function addDamageMark(from: Vector3)
	local frame = UIKit.frame(refs.Damage, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 220),
		BackgroundTransparency = 1,
	})
	local arc = UIKit.frame(frame, { Size = UDim2.fromOffset(6, 34), BackgroundColor3 = C.Bad, BackgroundTransparency = 0.15 })
	UIKit.corner(arc, 3)
	table.insert(damageMarks, { Frame = frame, Arc = arc, From = from, Ends = os.clock() + 1.2 })
end

function HUD.init()
	gui = UIKit.screen("HUD", 2)
	buildTop()
	buildVitals()
	buildWeapon()
	buildSquad()
	buildCenter()
	-- When the map or another part of the match failed to start, the server says what (GameState MatchNotice).
	local notice = UIKit.label(gui, "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -150),
		Size = UDim2.fromOffset(720, 36),
		TextSize = 13,
		Font = F.Mono,
		TextColor3 = C.Bad,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeTransparency = 0.5,
	})
	local function showNotice()
		local text = GameState:GetAttribute("MatchNotice")
		notice.Text = if typeof(text) == "string" then "Match problem: " .. text else ""
	end
	GameState:GetAttributeChangedSignal("MatchNotice"):Connect(showNotice)
	showNotice()
	EffectsController.onNotify(function(text, color)
		HUD.notify(text, color, 1.6)
	end)
	Remotes.get("Notify").OnClientEvent:Connect(function(text, color, duration)
		if typeof(text) == "string" then
			HUD.notify(text, if typeof(color) == "Color3" then color else nil, if typeof(duration) == "number" then duration else nil)
		end
	end)
	Remotes.get("Banner").OnClientEvent:Connect(function(title, subtitle, color)
		if typeof(title) == "string" then
			HUD.banner(title, if typeof(subtitle) == "string" then subtitle else nil, if typeof(color) == "Color3" then color else nil)
		end
	end)
	Remotes.get("Damaged").OnClientEvent:Connect(function(_amount, from)
		if typeof(from) == "Vector3" then
			addDamageMark(from)
		end
	end)
	ClientState.HitMarker.Event:Connect(function(info)
		local data = if typeof(info) == "table" then info else {}
		local kill = data.Kill == true
		local head = data.Headshot == true
		-- A kill's marker holds a moment longer than a hit's; a stray pellet doesn't wipe it.
		if kill or not hitKill or hitAlpha < 0.5 then
			hitKill = kill
			hitHead = head
		end
		hitAlpha = 1
		hitPop = math.max(hitPop, if kill then 1.9 elseif head then 1.6 else 1.35)
		if kill then
			EffectsController.playSound("Hit_Kill", nil, 1)
			if head then
				EffectsController.playSound("Hit_Head", nil, 0.7)
			end
			local t = os.clock()
			streak = if t < streakEnds then streak + 1 else 1
			streakEnds = t + STREAK_GAP
			if streak >= 2 then
				refs.Streak.Text = string.format("×%d", streak) .. (if streak >= 10 then "  UNSTOPPABLE" elseif streak >= 6 then "  RAMPAGE" elseif streak >= 4 then "  CLEAVING" else "")
				refs.StreakScale.Scale = 1.5
			end
		elseif head then
			EffectsController.playSound("Hit_Head", nil, 1)
		elseif os.clock() - lastTick > 0.045 then
			-- pellets and fast fire: one tick per frame or two, not a buzz
			lastTick = os.clock()
			EffectsController.playSound("Hit_Tick", nil, 1)
		end
	end)
	local clock = 0
	RunService.RenderStepped:Connect(function(dt)
		updateCenter(dt)
		updateCompass()
		clock += dt
		if clock >= 0.08 then
			clock = 0
			updateTop()
			updateVitals()
			updateWeapon()
			updateSquad()
			updateOverlay()
		end
		local inRun = LocalPlayer:GetAttribute("InRun") == true
		for _, name in { "Vitals", "Weapon", "Squad" } do
			local frame = gui:FindFirstChild(name)
			if frame and frame:IsA("GuiObject") then
				frame.Visible = inRun and not ClientState.MenuOpen
			end
		end
	end)
end

return HUD
