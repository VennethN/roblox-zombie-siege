-- The three hero cards, used by the lobby and by the in-match hero menu.
local Heroes = require(script.Parent.Parent.Config.Heroes)
local UIKit = require(script.Parent.UIKit)

local HeroCards = {}

export type Cards = { Row: Frame, setSelected: (heroName: string?) -> () }

local CARD_WIDTH, CARD_HEIGHT, GAP = 300, 430, 18

local function abilityLine(parent: Instance, key: string, name: string, description: string, order: number)
	local row = UIKit.frame(parent, { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = order })
	UIKit.label(row, key, {
		Size = UDim2.fromOffset(34, 20),
		TextColor3 = UIKit.Colors.Accent,
		TextSize = 13,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UIKit.label(row, name, { Size = UDim2.new(1, -36, 0, 18), Position = UDim2.fromOffset(36, 0), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left })
	UIKit.label(row, description, {
		Size = UDim2.new(1, -36, 0, 28),
		Position = UDim2.fromOffset(36, 17),
		TextSize = 12,
		Font = Enum.Font.GothamMedium,
		TextColor3 = UIKit.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

-- Builds the row of cards centred in `parent`. `onPick` runs when a card's button is pressed.
function HeroCards.build(parent: Instance, onPick: (heroName: string) -> ()): Cards
	local row = UIKit.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3 * CARD_WIDTH + 2 * GAP, CARD_HEIGHT),
		BackgroundTransparency = 1,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, GAP, Enum.HorizontalAlignment.Center)
	local scale = Instance.new("UIScale")
	scale.Parent = row
	local strokes: { [string]: UIStroke } = {}
	for order, heroName in Heroes.Order do
		local hero = Heroes[heroName]
		local card = UIKit.frame(row, { Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), BackgroundColor3 = UIKit.Colors.PanelLight, LayoutOrder = order })
		UIKit.corner(card, 12)
		strokes[heroName] = UIKit.stroke(card, hero.Color, 3, 1)
		local stripe = UIKit.frame(card, { Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = hero.Color, BackgroundTransparency = 0 })
		UIKit.corner(stripe, 4)
		local body = UIKit.frame(card, { Size = UDim2.new(1, -24, 1, -70), Position = UDim2.fromOffset(12, 16), BackgroundTransparency = 1 })
		UIKit.list(body, Enum.FillDirection.Vertical, 4)
		UIKit.label(body, hero.DisplayName, { Size = UDim2.new(1, 0, 0, 30), TextSize = 26, Font = Enum.Font.GothamBlack, TextColor3 = hero.Color, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 })
		UIKit.label(body, hero.Role .. string.format("  ·  %d HP  ·  speed %d", hero.MaxHealth, hero.WalkSpeed), {
			Size = UDim2.new(1, 0, 0, 18),
			TextSize = 13,
			TextColor3 = UIKit.Colors.Muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 2,
		})
		UIKit.label(body, hero.Description, {
			Size = UDim2.new(1, 0, 0, 52),
			TextSize = 13,
			Font = Enum.Font.GothamMedium,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = 3,
		})
		abilityLine(body, "LMB", hero.Primary.Label, if hero.Primary.Type == "Gun" then "Hold to fire. R to reload." else "Hold to swing a combo.", 4)
		for index, key in { "Q", "E", "F" } do
			local ability = hero.Abilities[key]
			abilityLine(body, key, ability.Name, ability.Description, 4 + index)
		end
		UIKit.button(card, "PICK " .. string.upper(hero.DisplayName), {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -12),
			Size = UDim2.new(1, -24, 0, 40),
			BackgroundColor3 = hero.Color,
		}, function()
			onPick(heroName)
		end)
	end

	-- Shrink the cards on small screens.
	local function fit()
		local viewport = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / 1000, (viewport.Y - 200) / 460), 0.45, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()

	return {
		Row = row,
		setSelected = function(selected: string?)
			for heroName, stroke in strokes do
				stroke.Transparency = if heroName == selected then 0 else 1
			end
		end,
	}
end

return HeroCards
