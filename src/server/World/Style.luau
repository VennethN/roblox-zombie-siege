--!strict
-- The look of Maple Street: one palette for every World/* builder, so the street, the diners and their
-- kitchens read as one bright 1950s town (cream walls, cherry-red booths and stools, teal tiles, chrome trim,
-- black-and-white checks, pastel cars). Also the materials those colours are used with.
local Style = {}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Diner
Style.Cream = c(248, 238, 214) -- walls
Style.CreamDeep = c(234, 218, 186) -- trims on cream
Style.Ivory = c(244, 240, 230) -- counter tops, ceilings
Style.Cherry = c(204, 38, 54) -- booths, stools, counter fronts
Style.CherryDeep = c(150, 24, 38)
Style.Teal = c(52, 170, 162) -- tiles
Style.TealDeep = c(30, 122, 118)
Style.TealPale = c(160, 218, 210)
Style.Chrome = c(222, 226, 232)
Style.Steel = c(184, 190, 196) -- kitchen equipment
Style.SteelDark = c(112, 118, 126)
Style.Griddle = c(50, 50, 54)
Style.Rubber = c(44, 42, 44)
Style.Ink = c(58, 40, 32) -- text
Style.Mustard = c(246, 182, 46)
Style.White = c(250, 249, 244)
Style.Black = c(34, 34, 38)
Style.Glass = c(196, 226, 238)
Style.Wood = c(150, 102, 64)
Style.WoodPale = c(214, 176, 128)
Style.Chalk = c(44, 70, 58) -- chalkboards
Style.Floor = c(236, 226, 204) -- lobby terrazzo
Style.KitchenFloor = c(206, 200, 190)
Style.Warm = c(255, 228, 188) -- light colour inside
Style.Neon = c(255, 92, 170) -- pink neon
Style.Oil = c(206, 150, 44)

-- Facade accents, one per diner (Diner1 .. Diner6), so neighbours look different from the street.
Style.Accents = {
	c(204, 38, 54), -- cherry
	c(40, 160, 150), -- teal
	c(236, 160, 30), -- mustard
	c(70, 150, 214), -- sky
	c(96, 184, 130), -- mint
	c(228, 104, 150), -- pink
}

-- Street
Style.Asphalt = c(68, 70, 76)
Style.Pavement = c(214, 208, 198)
Style.Curb = c(186, 182, 174)
Style.Grass = c(118, 172, 88)
Style.Leaves = { c(86, 158, 70), c(104, 176, 78), c(72, 138, 62) }
Style.Bark = c(110, 78, 54)
Style.LampGreen = c(40, 74, 64)
Style.LineYellow = c(246, 200, 60)
Style.LineWhite = c(240, 240, 236)
Style.CarColors = { c(146, 214, 196), c(214, 58, 64), c(246, 226, 168), c(120, 176, 226), c(250, 196, 70), c(236, 150, 180), c(96, 110, 150) }
Style.Brick = c(176, 96, 76)

-- Materials
Style.Metal = Enum.Material.Metal
Style.Smooth = Enum.Material.SmoothPlastic

return Style
