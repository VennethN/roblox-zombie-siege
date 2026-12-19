-- The look of the interface: a bright retro diner. Cream order-pad cards with soft brown ink, cherry-red
-- and teal accents, mustard highlights, chunky rounded headings (docs/CONTRACT.md, "UI").
--
-- Glyph rule: ★ ☆ · × – — … and emoji are safe; don't use other symbols (▾ ▸ ■ □ ◆ ▲ …): some fonts lack them
-- and Roblox draws an empty box. Stars (★) only with the Gotham fonts (Body, Bold, Light).
local Theme = {}

Theme.Colors = {
	Cream = Color3.fromRGB(255, 248, 232), -- card background (order pad paper)
	Parchment = Color3.fromRGB(246, 234, 208), -- inner panels, rows
	Linen = Color3.fromRGB(230, 214, 184), -- borders, dividers
	Ink = Color3.fromRGB(58, 40, 32), -- main text
	Muted = Color3.fromRGB(140, 116, 100), -- secondary text
	Terracotta = Color3.fromRGB(214, 58, 64), -- cherry red: primary buttons, highlights
	Olive = Color3.fromRGB(40, 160, 150), -- teal: good / confirm
	Sage = Color3.fromRGB(150, 210, 200), -- soft teal
	Gold = Color3.fromRGB(246, 182, 46), -- mustard: coins, stars, perfect
	Berry = Color3.fromRGB(176, 40, 70), -- bad / warnings
	Sky = Color3.fromRGB(90, 170, 220), -- info, drinks
	Night = Color3.fromRGB(28, 24, 30), -- dark overlays
	White = Color3.fromRGB(255, 255, 255),
}

Theme.Fonts = {
	Title = Enum.Font.FredokaOne, -- headings, big numbers
	Hand = Enum.Font.PatrickHand, -- handwritten tickets
	Body = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
	Light = Enum.Font.Gotham,
}

-- Score colours: below 50, 50-79, 80-94, 95+.
Theme.ScoreColors = {
	Color3.fromRGB(200, 70, 70),
	Color3.fromRGB(230, 160, 60),
	Color3.fromRGB(60, 170, 120),
	Color3.fromRGB(246, 182, 46),
}

function Theme.scoreColor(score: number): Color3
	return if score >= 95 then Theme.ScoreColors[4] elseif score >= 80 then Theme.ScoreColors[3] elseif score >= 50 then Theme.ScoreColors[2] else Theme.ScoreColors[1]
end

-- Kept for older callers: quality stars 1..3.
Theme.QualityColors = {
	Color3.fromRGB(170, 150, 130),
	Color3.fromRGB(150, 175, 110),
	Color3.fromRGB(246, 182, 46),
}

Theme.Corner = 12
Theme.Padding = 12

return Theme
