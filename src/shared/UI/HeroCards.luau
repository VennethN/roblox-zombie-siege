-- The hero cards, used by the lobby and by the in-match hero menu. Hero data comes from Config.Heroes.
local Heroes = require(script.Parent.Parent.Config.Heroes)
local Images = require(script.Parent.Images)
local UIKit = require(script.Parent.UIKit)

local HeroCards = {}

export type Cards = { Row: Frame, setSelected: (heroName: string?) -> () }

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

-- Builds the class picker centred in `parent`: a row of compact class tiles and, below it, the
-- selected class's details (description and abilities) with a pick button. Clicking a tile shows
-- that class; the button runs `onPick`.
local TILE_WIDTH, TILE_HEIGHT, TILE_GAP = 168, 186, 12
local DETAIL_HEIGHT = 262

function HeroCards.build(parent: Instance, onPick: (heroName: string) -> ()): Cards
	local count = #Heroes.Order
	local width = count * TILE_WIDTH + (count - 1) * TILE_GAP
	local row = UIKit.frame(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(width, TILE_HEIGHT + 14 + DETAIL_HEIGHT),
		BackgroundTransparency = 1,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = row

	local tiles = UIKit.frame(row, { Size = UDim2.new(1, 0, 0, TILE_HEIGHT), BackgroundTransparency = 1 })
	UIKit.list(tiles, Enum.FillDirection.Horizontal, TILE_GAP, Enum.HorizontalAlignment.Center)
	local detail = UIKit.panel(row, { Size = UDim2.new(1, 0, 0, DETAIL_HEIGHT), Position = UDim2.fromOffset(0, TILE_HEIGHT + 14) })

	local strokes: { [string]: UIStroke } = {}
	local shown: string? = nil
	local chosen: string? = nil

	local function show(heroName: string)
		shown = heroName
		for _, child in detail:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local hero = Heroes[heroName]
		local stripe = UIKit.frame(detail, { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = hero.Color, BackgroundTransparency = 0 })
		stripe.ZIndex = 2
		UIKit.label(detail, string.upper(hero.DisplayName), {
			Position = UDim2.fromOffset(20, 14),
			Size = UDim2.fromOffset(320, 30),
			TextSize = 26,
			Font = UIKit.Fonts.Title,
			TextColor3 = hero.Color,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local stats = string.format("%s  ·  %d HP", string.upper(hero.Role), hero.MaxHealth)
		if hero.MaxShield then
			stats ..= string.format("  ·  %d SHIELD", hero.MaxShield)
		end
		stats ..= string.format("  ·  SPEED %d", hero.WalkSpeed)
		UIKit.label(detail, stats, {
			Position = UDim2.fromOffset(20, 46),
			Size = UDim2.fromOffset(320, 16),
			TextSize = 11,
			Font = UIKit.Fonts.Heading,
			TextColor3 = C.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		UIKit.label(detail, hero.Description, {
			Position = UDim2.fromOffset(20, 70),
			Size = UDim2.fromOffset(320, 100),
			TextSize = 13,
			Font = UIKit.Fonts.Light,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local picked = chosen == heroName
		UIKit.button(detail, if picked then "PLAYING " .. string.upper(hero.DisplayName) else "PLAY " .. string.upper(hero.DisplayName), {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 20, 1, -16),
			Size = UDim2.fromOffset(320, 44),
			BackgroundColor3 = hero.Color,
			Font = UIKit.Fonts.Title,
			TextSize = 15,
		}, function()
			onPick(heroName)
		end)

		-- Abilities in two columns.
		local abilities = UIKit.frame(detail, {
			Position = UDim2.fromOffset(364, 14),
			Size = UDim2.new(1, -380, 1, -28),
			BackgroundTransparency = 1,
		})
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(0.5, -8, 0, 72)
		grid.CellPadding = UDim2.fromOffset(16, 6)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = abilities
		local isGun = hero.Primary.Type == "Gun"
		local primaryText = if not isGun
			then "Click to swing a combo. Costs stamina."
			elseif hero.Primary.SpinUp then "Hold to spin up the barrels, then a storm of fire. R reloads."
			elseif hero.Primary.Semi then "One powerful shot per click; pierces zombies. R reloads."
			else "Hold to fire. R reloads, V switches fire mode."
		abilityLine(abilities, "LMB", hero.Primary.Label, primaryText, 1, heroName, "Primary")
		local secondaryName = if not isGun then "Heavy attack" elseif hero.Primary.Scope then "Scope" elseif hero.Primary.SpinUp then "Brace" else "Aim down sights"
		local secondaryText = if not isGun
			then "A slow, crushing blow that costs more stamina."
			elseif hero.Primary.Scope then "A long-range scope with perfect accuracy."
			elseif hero.Primary.SpinUp then "Plant yourself for tighter spread; you move slower."
			else "Tighter spread and a zoomed view."
		abilityLine(abilities, "RMB", secondaryName, secondaryText, 2, heroName, "Heavy")
		for index, key in { "Q", "E", "F" } do
			local ability = hero.Abilities[key]
			abilityLine(abilities, key, ability.Name, ability.Description, 2 + index, heroName, key)
		end
	end

	for order, heroName in Heroes.Order do
		local hero = Heroes[heroName]
		local tile = UIKit.panel(tiles, { Size = UDim2.fromOffset(TILE_WIDTH, TILE_HEIGHT), LayoutOrder = order }, hero.Color)
		strokes[heroName] = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
		local stripe = UIKit.frame(tile, { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = hero.Color, BackgroundTransparency = 0 })
		stripe.ZIndex = 2
		local portraitImage = Images.get("Portrait_" .. heroName)
		if portraitImage then
			local portrait = Instance.new("ImageLabel")
			portrait.AnchorPoint = Vector2.new(0.5, 0)
			portrait.Size = UDim2.fromOffset(96, 96)
			portrait.Position = UDim2.new(0.5, 0, 0, 14)
			portrait.BackgroundColor3 = Color3.fromRGB(14, 22, 30)
			portrait.BorderSizePixel = 0
			portrait.Image = portraitImage
			portrait.Parent = tile
			UIKit.stroke(portrait, hero.Color, 1, 0.3)
		else
			UIKit.badge(tile, string.sub(hero.DisplayName, 1, 1), hero.Color, {
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(96, 96),
				Position = UDim2.new(0.5, 0, 0, 14),
			})
		end
		UIKit.label(tile, string.upper(hero.DisplayName), {
			Position = UDim2.fromOffset(6, 116),
			Size = UDim2.new(1, -12, 0, 24),
			TextSize = 17,
			Font = UIKit.Fonts.Title,
			TextColor3 = hero.Color,
		})
		UIKit.label(tile, string.upper(hero.Role), {
			Position = UDim2.fromOffset(6, 140),
			Size = UDim2.new(1, -12, 0, 16),
			TextSize = 11,
			Font = UIKit.Fonts.Heading,
			TextColor3 = C.Text,
		})
		UIKit.label(tile, hero.Primary.Label, {
			Position = UDim2.fromOffset(6, 158),
			Size = UDim2.new(1, -12, 0, 16),
			TextSize = 11,
			Font = UIKit.Fonts.Light,
			TextColor3 = C.Muted,
		})
		local hit = Instance.new("TextButton")
		hit.Name = "Select"
		hit.Size = UDim2.fromScale(1, 1)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.ZIndex = 5
		hit.Parent = tile
		hit.Activated:Connect(function()
			show(heroName)
			for name, stroke in strokes do
				local isShown = name == heroName
				stroke.Transparency = if isShown or name == chosen then 0 else 0.6
				stroke.Thickness = if name == chosen then 3 elseif isShown then 2 else 1
			end
		end)
	end

	-- Shrink on small screens.
	local camera = workspace.CurrentCamera
	local function fit()
		local viewport = camera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / (width + 80), (viewport.Y - 220) / (row.Size.Y.Offset + 20)), 0.4, 1)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()
	show(Heroes.Order[1])

	return {
		Row = row,
		setSelected = function(selected: string?)
			-- Called on every refresh: only redraw when the pick actually changed, so a class the
			-- player is looking at stays on screen.
			if selected == chosen then
				return
			end
			chosen = selected
			for heroName, stroke in strokes do
				local isSelected = heroName == selected
				stroke.Transparency = if isSelected then 0 else 0.6
				stroke.Thickness = if isSelected then 3 else 1
			end
			show(selected or shown or Heroes.Order[1])
		end,
	}
end

return HeroCards
