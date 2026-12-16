-- The hero cards, used by the lobby and by the in-match hero menu. Hero data comes from Config.Heroes.
local Heroes = require(script.Parent.Parent.Config.Heroes)
local Images = require(script.Parent.Images)
local UIKit = require(script.Parent.UIKit)

local HeroCards = {}

export type Cards = { Row: Frame, setSelected: (heroName: string?) -> () }

local CARD_WIDTH, CARD_HEIGHT, GAP = 300, 470, 18
local C = UIKit.Colors

local function abilityLine(parent: Instance, key: string, name: string, description: string, order: number, heroName: string, slot: string)
	local row = UIKit.frame(parent, { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = order })
	local image = Images.get(string.format("Icon_%s_%s", heroName, slot))
	if image then
		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.fromOffset(30, 30)
		icon.Position = UDim2.fromOffset(0, 2)
		icon.BackgroundTransparency = 1
		icon.Image = image
		icon.Parent = row
	else
		UIKit.label(row, key, {
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset(0, 2),
			BackgroundTransparency = 0.3,
			BackgroundColor3 = C.PanelLight,
			TextColor3 = C.Orange,
			TextSize = 11,
			Font = UIKit.Fonts.Heading,
		})
	end
	UIKit.label(row, string.upper(name), {
		Size = UDim2.new(1, -38, 0, 16),
		Position = UDim2.fromOffset(38, 0),
		TextSize = 12,
		Font = UIKit.Fonts.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(row, description, {
		Size = UDim2.new(1, -38, 0, 28),
		Position = UDim2.fromOffset(38, 16),
		TextSize = 12,
		Font = UIKit.Fonts.Light,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

-- Builds the row of cards centred in `parent`. `onPick` runs when a card's button is pressed.
function HeroCards.build(parent: Instance, onPick: (heroName: string) -> ()): Cards
	local row = UIKit.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(#Heroes.Order * CARD_WIDTH + (#Heroes.Order - 1) * GAP, CARD_HEIGHT),
		BackgroundTransparency = 1,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, GAP, Enum.HorizontalAlignment.Center)
	local scale = Instance.new("UIScale")
	scale.Parent = row
	local strokes: { [string]: UIStroke } = {}
	for order, heroName in Heroes.Order do
		local hero = Heroes[heroName]
		local card = UIKit.panel(row, { Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), LayoutOrder = order }, hero.Color)
		local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
		strokes[heroName] = stroke
		local stripe = UIKit.frame(card, { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = hero.Color, BackgroundTransparency = 0 })
		stripe.ZIndex = 2

		-- Portrait (uploaded render, or a badge with the hero's initial).
		local portraitImage = Images.get("Portrait_" .. heroName)
		if portraitImage then
			local portrait = Instance.new("ImageLabel")
			portrait.Size = UDim2.fromOffset(76, 76)
			portrait.Position = UDim2.fromOffset(12, 14)
			portrait.BackgroundColor3 = Color3.fromRGB(14, 22, 30)
			portrait.BorderSizePixel = 0
			portrait.Image = portraitImage
			portrait.Parent = card
			UIKit.stroke(portrait, hero.Color, 1, 0.3)
		else
			UIKit.badge(card, string.sub(hero.DisplayName, 1, 1), hero.Color, { Size = UDim2.fromOffset(76, 76), Position = UDim2.fromOffset(12, 14) })
		end
		UIKit.label(card, string.upper(hero.DisplayName), {
			Position = UDim2.fromOffset(98, 16),
			Size = UDim2.new(1, -108, 0, 28),
			TextSize = 20,
			Font = UIKit.Fonts.Title,
			TextColor3 = hero.Color,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		UIKit.label(card, string.upper(hero.Role), {
			Position = UDim2.fromOffset(98, 44),
			Size = UDim2.new(1, -108, 0, 16),
			TextSize = 12,
			Font = UIKit.Fonts.Heading,
			TextColor3 = C.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local stats = string.format("%d HP", hero.MaxHealth)
		if hero.MaxShield then
			stats ..= string.format("  ·  %d SHIELD", hero.MaxShield)
		end
		stats ..= string.format("  ·  SPEED %d", hero.WalkSpeed)
		UIKit.label(card, stats, {
			Position = UDim2.fromOffset(98, 62),
			Size = UDim2.new(1, -108, 0, 28),
			TextSize = 11,
			Font = UIKit.Fonts.Body,
			TextColor3 = C.Muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})

		local body = UIKit.frame(card, { Size = UDim2.new(1, -24, 1, -170), Position = UDim2.fromOffset(12, 98), BackgroundTransparency = 1 })
		UIKit.list(body, Enum.FillDirection.Vertical, 2)
		UIKit.label(body, hero.Description, {
			Size = UDim2.new(1, 0, 0, 46),
			TextSize = 12,
			Font = UIKit.Fonts.Light,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = 1,
		})
		local isGun = hero.Primary.Type == "Gun"
		abilityLine(body, "LMB", hero.Primary.Label, if isGun then "Hold to fire. R reloads, V switches fire mode." else "Click to swing a combo. Costs stamina.", 2, heroName, "Primary")
		abilityLine(
			body,
			"RMB",
			if isGun then "Aim down sights" else "Heavy attack",
			if isGun then "Tighter spread and a zoomed view." else "A slow, crushing blow that costs more stamina.",
			3,
			heroName,
			"Heavy"
		)
		for index, key in { "Q", "E", "F" } do
			local ability = hero.Abilities[key]
			abilityLine(body, key, ability.Name, ability.Description, 3 + index, heroName, key)
		end
		UIKit.button(card, "DEPLOY AS " .. string.upper(hero.DisplayName), {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -12),
			Size = UDim2.new(1, -24, 0, 40),
			BackgroundColor3 = hero.Color,
			Font = UIKit.Fonts.Title,
			TextSize = 13,
		}, function()
			onPick(heroName)
		end)
	end

	-- Shrink the cards on small screens.
	local camera = workspace.CurrentCamera
	local function fit()
		local viewport = camera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / (row.Size.X.Offset + 80), (viewport.Y - 220) / (CARD_HEIGHT + 20)), 0.4, 1)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()

	return {
		Row = row,
		setSelected = function(selected: string?)
			for heroName, stroke in strokes do
				local isSelected = heroName == selected
				stroke.Transparency = if isSelected then 0 else 0.6
				stroke.Thickness = if isSelected then 3 else 1
			end
		end,
	}
end

return HeroCards
