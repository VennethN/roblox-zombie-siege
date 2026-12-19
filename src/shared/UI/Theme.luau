-- The look of Wild Table's interface: warm cream cards with soft brown ink, terracotta and olive accents,
-- rounded friendly headings (docs/CONTRACT.md, "UI").
--
-- Glyph rule: ★ ☆ · × – — … and emoji are safe; don't use other symbols (▾ ▸ ■ □ ◆ ▲ …): some fonts lack them
-- and Roblox draws an empty box. Star ratings (★) only with the Gotham fonts (Body, Bold, Light).
local Theme = {}

Theme.Colors = {
	Cream = Color3.fromRGB(250, 243, 228), -- card background
	Parchment = Color3.fromRGB(240, 228, 204), -- inner panels, rows
	Linen = Color3.fromRGB(228, 212, 182), -- borders, dividers
	Ink = Color3.fromRGB(62, 44, 32), -- main text
	Muted = Color3.fromRGB(138, 116, 98), -- secondary text
	Terracotta = Color3.fromRGB(200, 100, 59), -- primary buttons, highlights
	Olive = Color3.fromRGB(110, 127, 58), -- good / confirm
	Sage = Color3.fromRGB(157, 177, 124), -- soft good
	Gold = Color3.fromRGB(224, 169, 59), -- coins, stars
	Berry = Color3.fromRGB(162, 59, 83), -- bad / warnings
	Sky = Color3.fromRGB(107, 166, 201), -- water, info
	Night = Color3.fromRGB(30, 26, 23), -- dark overlays
	White = Color3.fromRGB(255, 255, 255),
}

Theme.Fonts = {
	Title = Enum.Font.FredokaOne, -- headings, big numbers
	Hand = Enum.Font.PatrickHand, -- menu boards, chalk notes
	Body = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
	Light = Enum.Font.Gotham,
}

-- Quality star colours (index = stars).
Theme.QualityColors = {
	Color3.fromRGB(170, 150, 130),
	Color3.fromRGB(150, 175, 110),
	Color3.fromRGB(224, 169, 59),
}

Theme.Corner = 10 -- default corner radius (px)
Theme.Padding = 12

return Theme
