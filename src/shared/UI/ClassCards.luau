-- Hero cards for the lobby's hero menu: portrait, role, the hero's fixed weapons and skills, the hero's
-- level and XP from the saved profile (player attributes ClassLevel_<Hero>, ClassXP_<Hero>,
-- ClassXPNeed_<Hero>), and the second weapon that unlocks at level 3.
local Players = game:GetService("Players")

local Classes = require(script.Parent.Parent.Config.Classes)
local Weapons = require(script.Parent.Parent.Config.Weapons)
local UIKit = require(script.Parent.UIKit)
local Images = require(script.Parent.Images)

local ClassCards = {}

export type Cards = { setSelected: (classId: string?) -> (), refresh: () -> () }

function ClassCards.build(parent: Instance, onPick: (classId: string, primary: string?) -> ()): Cards
	local LocalPlayer = Players.LocalPlayer
	local C, F = UIKit.Colors, UIKit.Fonts
	local row = UIKit.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(1140, 400),
		BackgroundTransparency = 1,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
	local entries: { [string]: { Stroke: UIStroke, Level: TextLabel, XP: UIKit.Bar, Primary: TextButton } } = {}
	for i, id in Classes.Order do
		local class = Classes.get(id) :: any
		local card = UIKit.panel(row, { Size = UDim2.fromOffset(180, 400), BackgroundTransparency = 0.08, LayoutOrder = i }, class.Color)
		local stroke = UIKit.stroke(card, class.Color, 2, 1)
		local portrait = Instance.new("ImageLabel")
		portrait.BackgroundTransparency = 1
		portrait.Position = UDim2.fromOffset(30, 8)
		portrait.Size = UDim2.fromOffset(120, 120)
		portrait.Image = Images.get(class.Portrait) or ""
		portrait.Parent = card
		if portrait.Image == "" then
			UIKit.badge(card, string.sub(class.Name, 1, 1), class.Color, { Position = UDim2.fromOffset(50, 20), Size = UDim2.fromOffset(80, 80) })
		end
		UIKit.label(card, class.Name, { Position = UDim2.fromOffset(6, 130), Size = UDim2.new(1, -12, 0, 26), Font = F.Heading, TextSize = 22 })
		UIKit.label(card, class.Role, { Position = UDim2.fromOffset(6, 156), Size = UDim2.new(1, -12, 0, 16), Font = F.Body, TextSize = 13, TextColor3 = class.Color })
		UIKit.label(card, class.Description, { Position = UDim2.fromOffset(10, 176), Size = UDim2.new(1, -20, 0, 54), Font = F.Light, TextSize = 12, TextColor3 = C.Muted, TextYAlignment = Enum.TextYAlignment.Top })
		local details = string.format("Q  %s\nF  %s\n%s: %s", class.Abilities.Q.Name, class.Abilities.F.Name, class.Innate.Name, class.Innate.Description)
		-- The fixed kit: the sidearm and the blade beside the main weapon.
		local extras = {}
		for _, weaponId in { class.Sidearm, class.Melee } do
			local weapon = Weapons.get(weaponId)
			if weapon then
				table.insert(extras, weapon.Name)
			end
		end
		if #extras > 0 then
			details ..= "\n+ " .. table.concat(extras, ", ")
		end
		UIKit.label(card, details, { Position = UDim2.fromOffset(10, 232), Size = UDim2.new(1, -20, 0, 64), Font = F.Body, TextSize = 12, TextColor3 = C.Bone, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Left })
		local level = UIKit.label(card, "", { Position = UDim2.fromOffset(10, 298), Size = UDim2.new(1, -20, 0, 16), Font = F.Mono, TextSize = 12, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Left })
		local xp = UIKit.bar(card, UDim2.new(1, -20, 0, 6), C.Accent, { Position = UDim2.fromOffset(10, 316) })
		local primary = UIKit.button(card, "", { Position = UDim2.fromOffset(10, 326), Size = UDim2.new(1, -20, 0, 26), TextSize = 12, BackgroundColor3 = C.PanelLight, TextColor3 = C.Text }, function()
			local current = LocalPlayer:GetAttribute("Primary_" .. id) or class.Primary
			local levelValue = LocalPlayer:GetAttribute("ClassLevel_" .. id) or 1
			if levelValue < 3 then
				return
			end
			local nextPrimary = if current == class.Primary then class.AltPrimary else class.Primary
			LocalPlayer:SetAttribute("Primary_" .. id, nextPrimary)
			onPick(id, nextPrimary)
		end)
		UIKit.button(card, "SELECT", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 32), BackgroundColor3 = class.Color }, function()
			onPick(id, LocalPlayer:GetAttribute("Primary_" .. id))
		end)
		entries[id] = { Stroke = stroke, Level = level, XP = xp, Primary = primary }
	end
	local cards: Cards
	cards = {
		setSelected = function(classId: string?)
			for id, entry in entries do
				entry.Stroke.Transparency = if id == classId then 0 else 1
			end
		end,
		refresh = function()
			for id, entry in entries do
				local class = Classes.get(id) :: any
				local level = LocalPlayer:GetAttribute("ClassLevel_" .. id) or 1
				local into = LocalPlayer:GetAttribute("ClassXP_" .. id) or 0
				local need = LocalPlayer:GetAttribute("ClassXPNeed_" .. id) or 1000
				entry.Level.Text = string.format("LEVEL %d", level)
				entry.XP.set(into / math.max(1, need))
				local primary = LocalPlayer:GetAttribute("Primary_" .. id) or class.Primary
				local weapon = Weapons.get(primary)
				if level >= 3 then
					entry.Primary.Text = string.format("WEAPON: %s  ▸", if weapon then weapon.Name else primary)
					entry.Primary.BackgroundTransparency = 0
				else
					local alt = Weapons.get(class.AltPrimary)
					entry.Primary.Text = string.format("%s unlocks at level 3", if alt then alt.Name else class.AltPrimary)
					entry.Primary.BackgroundTransparency = 0.5
				end
			end
		end,
	}
	return cards
end

return ClassCards
