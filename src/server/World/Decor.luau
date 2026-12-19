--!strict
-- The decor slots of a diner (called by World/Diner): one Model per Config.Upgrades decor id, built in place
-- and kept whole, so Systems/Plots can hide one (move it to ServerStorage) until the owner buys it.
--   plants         potted plants in the lobby's corners and by the door
--   posters        four framed ads for sodas that never existed, high on the lobby walls
--   neon_sign      the diner's name in pink neon, hanging inside the front window (both faces; the client's
--                  Ambience copies the nameplate's text onto it)
--   checker_floor  black and white checks over the lobby floor
--   jukebox        against the east wall of the lobby, with bubbling lights (Ambience cycles their colours)
--   chrome_trim    chrome strips on the counter front, the window bar and the walls
--   fish_tank      on a cabinet between the booths, with fish that Ambience swims back and forth
--   milkshake_bar  pastel panels on the counter front and a shake machine at the counter's west end
-- Everything here is diner-local: X east, Y up, Z towards the back (the front glass is at Z = -24).
-- Tags for Controllers/Ambience: "FlipNeon" (neon tubes that flicker), "FlipNeonName" (text that shows the
-- diner's name), "FlipJukebox" (lights that cycle), "FlipFish" (fish, with attributes SwimA, SwimB, Phase).
local Handles = require(script.Parent.Handles)
local Parts = require(script.Parent.Parts)
local Style = require(script.Parent.Style)

local Decor = {}

local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local DECO = Parts.DECO
local FLAT = { Collide = false, Query = false, Shadow = false } :: Parts.Opts

local function B(parent: Instance, o: CFrame, x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.box(parent, Vector3.new(x1, y1, z1), Vector3.new(x2, y2, z2), color, material, opts, o)
end

local function P(o: CFrame, x: number, y: number, z: number): Vector3
	return o * Vector3.new(x, y, z)
end

local PINK = Style.Neon
local PASTELS = { Color3.fromRGB(170, 226, 204), Color3.fromRGB(250, 196, 214), Color3.fromRGB(176, 212, 244), Color3.fromRGB(252, 236, 160) }

-------------------------------------------------------------------------------------------------

local function plant(m: Model, o: CFrame, x: number, z: number, scale: number, potColor: Color3)
	local h = 1.4 * scale
	Parts.post(m, P(o, x, 0, z), h, 1.5 * scale, potColor, SMOOTH, Parts.SOLID)
	Parts.post(m, P(o, x, h - 0.15, z), 0.25, 1.68 * scale, Parts.mix(potColor, Style.Black, 0.2), SMOOTH, DECO)
	Parts.disc(m, P(o, x, h - 0.05, z), 0.05, 1.3 * scale, Color3.fromRGB(92, 64, 44), SMOOTH, DECO)
	local leaves = Style.Leaves
	for k = 0, 2 do
		local angle = k * 2.1
		local centre = P(o, x + math.cos(angle) * 0.35 * scale, h + (1.0 + k * 0.45) * scale, z + math.sin(angle) * 0.35 * scale)
		Parts.ellipsoid(m, CFrame.new(centre) * CFrame.Angles(0, angle, 0.2), Vector3.new(1.9, 1.5, 1.6) * scale, leaves[k + 1], Enum.Material.Grass, Parts.SOFT)
	end
end

local function plants(m: Model, o: CFrame, _accent: Color3)
	plant(m, o, 28.0, -22.1, 1.0, Color3.fromRGB(196, 98, 64))
	plant(m, o, 13.8, -22.1, 0.9, Style.White)
	plant(m, o, -20.3, -22.1, 0.9, Style.White)
	plant(m, o, 28.0, -8.0, 1.0, Color3.fromRGB(196, 98, 64))
end

-------------------------------------------------------------------------------------------------

local ADS = {
	{ Emoji = "🥤", Name = "Fizz-O Cola", Line = "Ice cold · only 5 cents", Back = Color3.fromRGB(214, 58, 64) },
	{ Emoji = "🚀", Name = "Rocket Root Beer", Line = "Out of this world!", Back = Color3.fromRGB(40, 150, 160) },
	{ Emoji = "🧊", Name = "Polar Pop", Line = "Cool off, Maple Street!", Back = Color3.fromRGB(90, 160, 220) },
	{ Emoji = "🍒", Name = "Cherry Zing", Line = "The fizz with a kiss", Back = Color3.fromRGB(240, 170, 50) },
}

local function poster(m: Model, o: CFrame, x: number, z: number, facing: number, ad: { Emoji: string, Name: string, Line: string, Back: Color3 })
	-- facing: +1 hangs on the west wall facing east, -1 on the east wall facing west
	local x1, x2 = x, x + facing * 0.12
	B(m, o, math.min(x1, x2), 6.0, z - 1.6, math.max(x1, x2), 10.4, z + 1.6, Style.Chrome, METAL, DECO)
	local paper = B(m, o, math.min(x2, x2 + facing * 0.05), 6.2, z - 1.4, math.max(x2, x2 + facing * 0.05), 10.2, z + 1.4, ad.Back, SMOOTH, DECO)
	local face = if facing > 0 then Enum.NormalId.Right else Enum.NormalId.Left
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Ad"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.4
	gui.MaxDistance = 90
	local function line(text: string, y: number, h: number, font: Enum.Font, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.06, y)
		label.Size = UDim2.fromScale(0.88, h)
		label.Font = font
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = text
		label.Parent = gui
	end
	line(ad.Emoji, 0.06, 0.42, Enum.Font.FredokaOne, Style.White)
	line(ad.Name, 0.5, 0.24, Enum.Font.FredokaOne, Style.White)
	line(ad.Line, 0.76, 0.14, Enum.Font.GothamMedium, Style.Cream)
	gui.Parent = paper
end

local function posters(m: Model, o: CFrame, _accent: Color3)
	poster(m, o, -28.95, -20.6, 1, ADS[1])
	poster(m, o, -28.95, -7.3, 1, ADS[2])
	poster(m, o, 28.95, -19.6, -1, ADS[3])
	poster(m, o, 28.95, -5.4, -1, ADS[4])
end

-------------------------------------------------------------------------------------------------

local function neonSign(m: Model, o: CFrame, _accent: Color3)
	local x1, x2, y1, y2, z1, z2 = -10.0, 3.5, 7.7, 10.5, -22.75, -22.55
	local board = B(m, o, x1, y1, z1, x2, y2, z2, Color3.fromRGB(30, 26, 42), SMOOTH, DECO)
	board.Name = "NeonBoard"
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local _, label = Parts.text(board, face, "Open Late", {
			Name = "NeonGui" .. face.Name,
			Font = Enum.Font.FredokaOne,
			Color = Color3.fromRGB(255, 120, 190),
			Stroke = Color3.fromRGB(255, 220, 240),
			StrokeTransparency = 0.55,
			Light = 0,
			Brightness = 2.2,
			Padding = 0.12,
			Wrap = false,
		})
		label:AddTag("FlipNeonName")
	end
	local tubes = {
		B(m, o, x1 - 0.12, y2, z1 - 0.06, x2 + 0.12, y2 + 0.12, z2 + 0.06, PINK, Enum.Material.Neon, DECO),
		B(m, o, x1 - 0.12, y1 - 0.12, z1 - 0.06, x2 + 0.12, y1, z2 + 0.06, PINK, Enum.Material.Neon, DECO),
		B(m, o, x1 - 0.12, y1, z1 - 0.06, x1, y2, z2 + 0.06, PINK, Enum.Material.Neon, DECO),
		B(m, o, x2, y1, z1 - 0.06, x2 + 0.12, y2, z2 + 0.06, PINK, Enum.Material.Neon, DECO),
	}
	for _, tube in tubes do
		tube:AddTag("FlipNeon")
	end
	for _, x in { x1 + 1.2, x2 - 1.2 } do
		Parts.rod(m, P(o, x, 18, -22.65), P(o, x, y2 + 0.12, -22.65), 0.06, Style.Chrome, METAL, DECO)
	end
	local glow = B(m, o, -3.4, y1, z1, -3.2, y1 + 0.05, z2, PINK, Enum.Material.Neon, DECO)
	Parts.pointLight(glow, 9, 0.6, PINK)
end

-------------------------------------------------------------------------------------------------

local function checkerFloor(m: Model, o: CFrame, _accent: Color3)
	local x1, x2, z1, z2 = -29, 29, -23, -3.5
	B(m, o, x1, 0, z1, x2, 0.04, z2, Style.White, Enum.Material.Marble, FLAT)
	local cols, rows = 20, 7
	local w, d = (x2 - x1) / cols, (z2 - z1) / rows
	for row = 0, rows - 1 do
		for col = 0, cols - 1 do
			if (row + col) % 2 == 0 then
				local ax, az = x1 + col * w, z1 + row * d
				B(m, o, ax, 0, az, ax + w, 0.05, az + d, Style.Black, Enum.Material.Marble, FLAT)
			end
		end
	end
end

-------------------------------------------------------------------------------------------------

local function jukebox(m: Model, o: CFrame, _accent: Color3)
	-- against the east wall (x = 29), facing west
	local wood = Color3.fromRGB(150, 54, 40)
	B(m, o, 27.1, 0, -14.0, 29.0, 4.6, -11.0, wood, SMOOTH, Parts.SOLID)
	Parts.cylinder(m, o * CFrame.new(28.05, 4.6, -12.5), 1.9, 3.0, wood, SMOOTH, Parts.SOLID)
	local window = Parts.cylinder(m, o * CFrame.new(27.02, 4.6, -12.5), 0.06, 2.5, Color3.fromRGB(255, 236, 190), Enum.Material.Glass, DECO)
	window.Transparency = 0.15
	local arch = Parts.cylinder(m, o * CFrame.new(27.06, 4.6, -12.5), 0.04, 2.8, Color3.fromRGB(255, 170, 60), Enum.Material.Neon, DECO)
	arch:AddTag("FlipJukebox")
	B(m, o, 27.0, 1.0, -13.3, 27.1, 2.7, -11.7, Style.Chrome, Enum.Material.DiamondPlate, DECO)
	local panel = B(m, o, 27.0, 2.85, -13.0, 27.08, 3.95, -12.0, Style.Cream, SMOOTH, DECO)
	Parts.text(panel, Enum.NormalId.Left, "🎵 A1 · B2 · C3", { Color = Style.Cherry, Background = Style.Cream })
	for _, z in { -13.7, -11.3 } do
		local tube = Parts.post(m, P(o, 26.95, 0.5, z), 4.0, 0.42, Color3.fromRGB(255, 120, 60), Enum.Material.Neon, DECO)
		tube:AddTag("FlipJukebox")
	end
	local top = Parts.ball(m, P(o, 27.4, 6.15, -12.5), 0.5, Style.Mustard, Enum.Material.Neon, DECO)
	top:AddTag("FlipJukebox")
	Parts.pointLight(top, 10, 0.7, Color3.fromRGB(255, 170, 90))
end

-------------------------------------------------------------------------------------------------

local function chromeTrim(m: Model, o: CFrame, _accent: Color3)
	local chrome = { Collide = false, Query = false, Shadow = false, Reflectance = 0.2 } :: Parts.Opts
	-- the counter front: vertical strips and a second band under the top
	for x = -21.5, 24, 3.5 do
		B(m, o, x - 0.12, 0.35, -3.7, x + 0.12, 2.95, -3.48, Style.Chrome, METAL, chrome)
	end
	B(m, o, -24.1, 2.86, -3.74, 25.4, 3.02, -3.5, Style.Chrome, METAL, chrome)
	B(m, o, -24.1, 0.3, -3.62, 25.4, 0.45, -3.5, Style.Chrome, METAL, chrome)
	-- the window bar's edge, the header's underside, a rail round the lobby walls
	B(m, o, -18, 2.9, -21.52, 11.5, 3.06, -21.3, Style.Chrome, METAL, chrome)
	B(m, o, -29, 11.84, -3.76, 29, 12.0, -3.56, Style.Chrome, METAL, chrome)
	B(m, o, -29, 6.0, -23, -28.85, 6.2, -3.6, Style.Chrome, METAL, chrome)
	B(m, o, 28.85, 6.0, -23, 29, 6.2, -3.6, Style.Chrome, METAL, chrome)
	B(m, o, -29, 11.2, -22.95, 29, 11.4, -22.8, Style.Chrome, METAL, chrome)
end

-------------------------------------------------------------------------------------------------

local FISH_COLORS = { Color3.fromRGB(255, 140, 40), Color3.fromRGB(255, 214, 60), Color3.fromRGB(80, 170, 255), Color3.fromRGB(255, 96, 140), Color3.fromRGB(120, 230, 170) }

local function fishTank(m: Model, o: CFrame, _accent: Color3)
	local x1, x2, z1, z2 = -29.0, -27.3, -15.0, -11.2
	B(m, o, x1, 0, z1, x2, 2.4, z2, Style.Teal, SMOOTH, Parts.SOLID)
	B(m, o, x2, 0.3, z1 + 0.2, x2 + 0.02, 2.1, z2 - 0.2, Style.Chrome, METAL, DECO)
	B(m, o, x1, 2.4, z1, x2, 5.4, z2, Style.Glass, Enum.Material.Glass, { Transparency = 0.78, Shadow = false })
	B(m, o, x1 + 0.08, 2.45, z1 + 0.08, x2 - 0.08, 5.05, z2 - 0.08, Color3.fromRGB(90, 170, 225), SMOOTH, { Collide = false, Query = false, Shadow = false, Transparency = 0.6 })
	B(m, o, x1 + 0.08, 2.4, z1 + 0.08, x2 - 0.08, 2.7, z2 - 0.08, Color3.fromRGB(236, 214, 160), Enum.Material.Sand, DECO)
	for k, z in { -14.3, -13.2, -11.9 } do
		Parts.ellipsoid(m, CFrame.new(P(o, -28.4, 3.3 + k * 0.15, z)), Vector3.new(0.3, 1.3 + k * 0.2, 0.35), Style.Leaves[k], SMOOTH, DECO)
	end
	local lid = B(m, o, x1, 5.4, z1 - 0.05, x2 + 0.05, 5.62, z2 + 0.05, Style.Black, SMOOTH, DECO)
	Parts.surfaceLight(lid, Enum.NormalId.Bottom, 4, 1, Color3.fromRGB(200, 235, 255), 100)
	for index, color in FISH_COLORS do
		local y = 2.95 + index * 0.35
		local a = P(o, -28.15 + (index % 2) * 0.2, y, z1 + 0.45)
		local b = P(o, -28.15 + (index % 2) * 0.2, y + 0.1, z2 - 0.45)
		local fish = Parts.ellipsoid(m, CFrame.new(a:Lerp(b, index / 6)), Vector3.new(0.14, 0.3, 0.5), color, SMOOTH, DECO)
		fish.Name = "Fish"
		fish:SetAttribute("SwimA", a)
		fish:SetAttribute("SwimB", b)
		fish:SetAttribute("Phase", index * 1.3)
		fish:AddTag("FlipFish")
	end
end

-------------------------------------------------------------------------------------------------

local function milkshakeBar(m: Model, o: CFrame, _accent: Color3)
	local x = -24.0
	local index = 0
	while x < 25.0 do
		local x2 = math.min(x + 3.5, 25.2)
		index += 1
		B(m, o, x + 0.05, 0.4, -3.6, x2 - 0.05, 2.9, -3.5, PASTELS[(index - 1) % #PASTELS + 1], SMOOTH, DECO)
		x = x2
	end
	B(m, o, -24.0, 2.9, -3.64, 25.2, 3.05, -3.5, Style.White, SMOOTH, DECO)
	-- a shake machine and three shakes on the counter's west end (behind the corner booth)
	B(m, o, -28.6, 3.4, -2.9, -26.6, 3.7, -1.2, Style.Chrome, METAL, DECO)
	B(m, o, -28.4, 3.7, -1.9, -27.6, 6.0, -1.2, Style.Chrome, METAL, DECO)
	B(m, o, -28.5, 5.9, -2.9, -26.8, 6.5, -1.2, PASTELS[2], SMOOTH, DECO)
	for _, x2 in { -28.0, -27.2 } do
		Parts.rod(m, P(o, x2, 5.9, -2.4), P(o, x2, 4.6, -2.4), 0.08, Style.Chrome, METAL, DECO)
		Parts.post(m, P(o, x2, 3.7, -2.4), 0.9, 0.5, Style.Chrome, METAL, { Collide = false, Query = false, Shadow = false, Transparency = 0.2 })
	end
	for k, color in { PASTELS[2], PASTELS[1], Color3.fromRGB(150, 96, 70) } do
		local gx = -26.0 + (k - 1) * 0.8
		Parts.post(m, P(o, gx, 3.4, -2.2), 1.3, 0.55, Style.Glass, Enum.Material.Glass, { Collide = false, Query = false, Shadow = false, Transparency = 0.4 })
		Parts.post(m, P(o, gx, 3.45, -2.2), 1.15, 0.47, color, SMOOTH, DECO)
		Parts.ball(m, P(o, gx, 4.75, -2.2), 0.5, Style.White, SMOOTH, DECO)
		Parts.ball(m, P(o, gx, 5.05, -2.2), 0.22, Style.Cherry, SMOOTH, DECO)
		Parts.rod(m, P(o, gx + 0.08, 4.6, -2.2), P(o, gx + 0.25, 5.6, -2.25), 0.07, Style.Cherry, SMOOTH, DECO)
	end
end

-------------------------------------------------------------------------------------------------

local BUILDERS: { [string]: (Model, CFrame, Color3) -> () } = {
	plants = plants,
	posters = posters,
	neon_sign = neonSign,
	checker_floor = checkerFloor,
	jukebox = jukebox,
	chrome_trim = chromeTrim,
	fish_tank = fishTank,
	milkshake_bar = milkshakeBar,
}

Decor.Ids = { "plants", "posters", "neon_sign", "checker_floor", "jukebox", "chrome_trim", "fish_tank", "milkshake_bar" }

-- Builds every decor slot into a "Decor" folder of the diner `model` (Origin `o`).
function Decor.build(model: Model, o: CFrame, accent: Color3): { [string]: Handles.DecorSlot }
	local folder = Parts.folder(model, "Decor")
	local out: { [string]: Handles.DecorSlot } = {}
	for _, id in Decor.Ids do
		local slot = Parts.model(folder, id)
		BUILDERS[id](slot, o, accent)
		slot:SetAttribute("Upgrade", id)
		out[id] = { Id = id, Model = slot }
	end
	return out
end

return Decor
