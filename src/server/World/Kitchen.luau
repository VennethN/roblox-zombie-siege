--!strict
-- The open kitchen of a diner (called by World/Diner): the room itself (teal tiles, the hood, the fridge, the
-- sink, the lights) and the five stations, each a Model in the diner's "Stations" folder with everything the
-- station systems need (World/Handles):
--   Register  on the front counter, by the door end: the till, the ordering spot in front of it.
--   Fryer     on the back wall, west: three basket wells, frozen bags, the hopper, salt, cartons, the fill spot.
--   Grill     on the back wall, middle: the flat-top (8 slots), the patty cooler, the seasoning shaker; and the
--             warming tray with its heat lamp, which stand on the front of the build table, next to the grill.
--   Build     on the back wall, east: the warming tray in front, the board in the middle (the drop arm swings
--             along the board's RightVector), sauces to the right, wrap and trash to the left, and a stepped
--             rack of labelled bins (buns, cheeses, toppings) behind.
--   Drinks    the soda fountain behind the front counter, facing the kitchen.
--
-- Each station is laid out in its own frame: u is the screen's right in the station camera, v is up from the
-- floor and w is the depth away from the cook (w = 0 is the counter's front edge). The camera looks over the
-- cook's shoulder at about 50 degrees down; labels turn to face it so they read clearly. Every station anchor
-- CFrame has the station's rotation: RightVector = the screen's right, LookVector = away from the cook.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Menu = require(Shared:WaitForChild("Config"):WaitForChild("Menu"))
local StationsConfig = require(Shared:WaitForChild("Config"):WaitForChild("Stations"))
local Handles = require(script.Parent.Handles)
local Parts = require(script.Parent.Parts)
local Style = require(script.Parent.Style)

local Kitchen = {}

type Ctx = {
	Model: Model, -- the station's model
	S: CFrame, -- the station frame on the floor (world space)
	Eye: Vector3, -- where its camera is (labels face it)
}

-- The cook faces the back wall (+Z of the diner) or the lobby (-Z).
local TO_BACK = CFrame.Angles(0, math.pi, 0)
local TO_FRONT = CFrame.new()
local TURN = CFrame.Angles(0, math.pi, 0)

local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local DECO = Parts.DECO

local INK = Style.Ink
local LABEL_BG = Style.White

-------------------------------------------------------------------------------------------------
-- Station-frame helpers

local function at(S: CFrame, u: number, v: number, w: number): CFrame
	return S * CFrame.new(u, v, -w)
end

local function pos(S: CFrame, u: number, v: number, w: number): Vector3
	return S * Vector3.new(u, v, -w)
end

local function box(parent: Instance, S: CFrame, u1: number, v1: number, w1: number, u2: number, v2: number, w2: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.box(parent, Vector3.new(u1, v1, -w1), Vector3.new(u2, v2, -w2), color, material, opts, S)
end

-- An upright cylinder standing at (u, v, w).
local function cyl(parent: Instance, S: CFrame, u: number, v: number, w: number, height: number, diameter: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.upright(parent, at(S, u, v, w), height, diameter, color, material, opts)
end

local function named(name: string, base: Parts.Opts?): Parts.Opts
	local out: Parts.Opts = {}
	if base then
		for key, value in base :: any do
			(out :: any)[key] = value
		end
	end
	out.Name = name
	return out
end

-- The camera of a station: `pitch` degrees down, `distance` studs back from `target` (u, v, w), over the
-- cook's shoulder.
local function cameraOf(S: CFrame, target: Vector3, pitch: number, distance: number): (CFrame, Vector3)
	local p = math.rad(pitch)
	local look = pos(S, target.X, target.Y, target.Z)
	local eye = pos(S, target.X, target.Y + distance * math.sin(p), target.Z - distance * math.cos(p))
	return CFrame.lookAt(eye, look), eye
end

-- Dark or light text for a background colour.
local function inkOn(color: Color3): Color3
	local luminance = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return if luminance > 0.6 then INK else Style.White
end

-- A label whose bottom edge sits at `bottom` and that leans back to face the camera: an invisible carrier
-- with a rounded cream tag painted on it.
local function label(ctx: Ctx, bottom: Vector3, width: number, height: number, text: string, background: Color3?): Part
	local frame = CFrame.lookAt(bottom, ctx.Eye)
	local part = Parts.block(ctx.Model, frame * CFrame.new(0, height / 2, 0), Vector3.new(width, height, 0.05), LABEL_BG, SMOOTH, Parts.GHOST)
	part.Name = "Label"
	local fill = background or LABEL_BG
	Parts.text(part, Enum.NormalId.Front, text, {
		Background = fill,
		Border = Style.CreamDeep,
		Color = inkOn(fill),
		PixelsPerStud = 70,
		Padding = 0.1,
		Light = 0.25,
		MaxDistance = 60,
		Round = 0.3,
	})
	return part
end

local function shortName(item: Menu.Item): string
	local name = item.Name
	name = string.gsub(name, " Patty", "")
	name = string.gsub(name, " Bun", "")
	name = string.gsub(name, " Sauce", "")
	return name
end

-------------------------------------------------------------------------------------------------
-- Food in bins: a few small pieces of an item (by its Menu shape), lying on a bin's top at height v.

local function food(parent: Instance, S: CFrame, item: Menu.Item, u: number, w: number, du: number, dw: number, v: number)
	local color, accent = item.Color, item.Accent
	local size = math.min(du, dw)
	local shape = item.Shape
	if shape == "Bun" then
		for k = -1, 1, 2 do
			local d = math.min(size * 0.92, du * 0.48)
			local centre = at(S, u + k * du * 0.24, v + 0.12, w)
			Parts.ellipsoid(parent, centre, Vector3.new(d, 0.5, d), color, SMOOTH, DECO)
			if accent then
				for s = -1, 1 do
					Parts.ball(parent, (centre * CFrame.new(s * d * 0.18, 0.24, s * 0.08)).Position, 0.12, accent, SMOOTH, DECO)
				end
			end
		end
	elseif shape == "Disc" or shape == "Rings" then
		local d = size * 0.62
		local thick = math.clamp(item.Height, 0.08, 0.2)
		for k = -1, 1 do
			local top = pos(S, u + k * du * 0.26, v + thick + (k + 1) * 0.03, w + k * dw * 0.08)
			Parts.disc(parent, top, thick, d, color, SMOOTH, DECO)
			if shape == "Rings" then
				Parts.disc(parent, top + Vector3.new(0, 0.01, 0), thick, d * 0.55, accent or Style.Steel, SMOOTH, DECO)
			elseif accent then
				Parts.disc(parent, top + Vector3.new(0, 0.01, 0), thick, d * 0.45, accent, SMOOTH, DECO)
			end
		end
	elseif shape == "Slice" or shape == "Square" then
		local side = size * (if shape == "Square" then 0.42 else 0.7)
		for k = -1, 1 do
			local cf = at(S, u + k * du * 0.22, v + 0.05 + (k + 1) * 0.04, w + k * 0.05) * CFrame.Angles(0, math.rad(k * 14), 0)
			Parts.block(parent, cf, Vector3.new(side, math.clamp(item.Height, 0.06, 0.14), side), color, SMOOTH, DECO)
		end
		if accent then
			for k = -1, 1, 2 do
				Parts.ball(parent, pos(S, u + k * du * 0.16, v + 0.2, w - k * dw * 0.12), 0.16, accent, SMOOTH, DECO)
			end
		end
	elseif shape == "Leaf" then
		for k = -1, 1, 2 do
			local cf = at(S, u + k * du * 0.2, v + 0.14, w) * CFrame.Angles(math.rad(k * 8), math.rad(k * 25), 0)
			Parts.ellipsoid(parent, cf, Vector3.new(du * 0.55, 0.3, dw * 0.75), color, SMOOTH, DECO)
		end
	elseif shape == "Strips" then
		for k = -1, 1 do
			local cf = at(S, u, v + 0.06 + (k + 1) * 0.03, w + k * dw * 0.24) * CFrame.Angles(0, math.rad(k * 6), 0)
			Parts.block(parent, cf, Vector3.new(du * 0.8, 0.08, dw * 0.2), color, SMOOTH, DECO)
			if accent then
				Parts.block(parent, cf * CFrame.new(0, 0.03, 0), Vector3.new(du * 0.8, 0.06, dw * 0.06), accent, SMOOTH, DECO)
			end
		end
	elseif shape == "Egg" then
		for k = -1, 1, 2 do
			local top = pos(S, u + k * du * 0.24, v + 0.08, w)
			Parts.disc(parent, top, 0.08, size * 0.75, color, SMOOTH, DECO)
			Parts.ball(parent, top + Vector3.new(0, 0.04, 0), size * 0.3, accent or Style.Mustard, SMOOTH, DECO)
		end
	else
		Parts.block(parent, at(S, u, v + 0.08, w), Vector3.new(du * 0.7, 0.16, dw * 0.7), color, SMOOTH, DECO)
	end
end

-- A labelled bin: a steel (or wicker) pan whose top is at v, `du` wide and `dw` deep, centred at (u, w), with
-- `item` showing in it. Returns the pan (the part to click).
local function bin(ctx: Ctx, name: string, item: Menu.Item, u: number, w: number, du: number, dw: number, v: number, wicker: boolean?): Part
	local S = ctx.S
	local body = box(ctx.Model, S, u - du / 2, v - 0.35, w - dw / 2, u + du / 2, v, w + dw / 2, if wicker then Style.WoodPale else Style.Steel, if wicker then Enum.Material.Fabric else METAL, named(name, Parts.SOLID))
	-- the food bed, leaving a rim of pan showing, then the pieces on its back part
	local bedColor = if wicker then Style.Cream else Parts.mix(item.Color, Style.White, 0.55)
	box(ctx.Model, S, u - du / 2 + 0.1, v, w - dw / 2 + 0.1, u + du / 2 - 0.1, v + 0.03, w + dw / 2 - 0.1, bedColor, SMOOTH, DECO)
	local front = w - dw / 2
	local labelDepth = math.min(0.42, dw * 0.36)
	food(ctx.Model, S, item, u, front + labelDepth + (dw - labelDepth) / 2, du * 0.86, (dw - labelDepth) * 0.9, v + 0.03)
	label(ctx, pos(S, u, v + 0.02, front + 0.04), du * 0.92, 0.42, item.Emoji .. " " .. shortName(item))
	Parts.attrs(body, { Item = item.Id, Rank = item.Rank })
	return body
end

-------------------------------------------------------------------------------------------------
-- The room: tiles, hood, fridge, shelves, sink, lights (diner-local: o is the diner's Origin)

local function lb(parent: Instance, o: CFrame, x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, color: Color3, material: Enum.Material?, opts: Parts.Opts?): Part
	return Parts.box(parent, Vector3.new(x1, y1, z1), Vector3.new(x2, y2, z2), color, material, opts, o)
end

local function room(model: Model, o: CFrame)
	local m = Parts.model(model, "Kitchen")
	-- teal tiles up the walls, cream above (the walls themselves are cream)
	lb(m, o, -29, 0, 22.88, 29, 8, 23, Style.Teal, Enum.Material.CeramicTiles, DECO)
	lb(m, o, -29, 0, -0.5, -28.88, 8, 23, Style.Teal, Enum.Material.CeramicTiles, DECO)
	lb(m, o, 28.88, 0, -0.5, 29, 8, 23, Style.Teal, Enum.Material.CeramicTiles, DECO)
	lb(m, o, -29, 8, 22.82, 29, 8.25, 23, Style.Chrome, METAL, DECO)
	-- the hood over the fryer and the grill
	lb(m, o, -28.9, 10.6, 18.4, 2.5, 13.6, 23, Style.Steel, METAL, DECO)
	lb(m, o, -28.9, 10.45, 18.3, 2.5, 10.65, 18.6, Style.Chrome, METAL, DECO)
	lb(m, o, -28.6, 10.55, 18.8, 2.2, 10.6, 22.8, Style.SteelDark, Enum.Material.DiamondPlate, DECO)
	lb(m, o, -15.5, 13.6, 19.5, -10.5, 18, 23, Style.Steel, METAL, DECO)
	-- the fridge and the dry-goods shelves in the east corner
	lb(m, o, 15.4, 0, 19.2, 22.2, 9.2, 23, Style.Steel, METAL, Parts.SOLID)
	lb(m, o, 18.76, 0.4, 19.1, 18.84, 8.8, 19.2, Style.SteelDark, METAL, DECO)
	for _, x in { 18.2, 19.4 } do
		lb(m, o, x - 0.12, 4.2, 18.9, x + 0.12, 6.8, 19.1, Style.Chrome, METAL, DECO)
	end
	lb(m, o, 15.4, 9.2, 19.4, 22.2, 9.9, 23, Style.TealDeep, SMOOTH, DECO)
	for _, x in { 22.8, 28.6 } do
		lb(m, o, x - 0.15, 0, 20.9, x + 0.15, 9, 23, Style.SteelDark, METAL, Parts.SOLID)
	end
	for _, y in { 0.6, 3.4, 6.2, 8.8 } do
		lb(m, o, 22.8, y, 20.9, 28.6, y + 0.15, 23, Style.Steel, METAL, Parts.SOLID)
	end
	local crates = { Style.Cherry, Style.WoodPale, Style.Mustard, Style.TealPale, Style.Cream, Style.WoodPale }
	for index, color in crates do
		local row = (index - 1) // 2
		local col = (index - 1) % 2
		local x = 23.4 + col * 2.6
		local y = 0.75 + row * 2.8
		lb(m, o, x, y, 21.1, x + 2.2, y + 1.6, 22.8, color, Enum.Material.Cardboard, DECO)
	end
	-- the hand sink on the east wall
	lb(m, o, 26.8, 3.0, 9.0, 29, 3.6, 12.4, Style.Steel, METAL, Parts.SOLID)
	lb(m, o, 27.2, 3.35, 9.4, 28.6, 3.62, 12.0, Style.SteelDark, METAL, DECO)
	lb(m, o, 27.6, 0, 10.2, 28.6, 3.0, 11.2, Style.SteelDark, METAL, DECO)
	Parts.rod(m, (o * Vector3.new(28.7, 3.6, 10.7)), (o * Vector3.new(28.7, 4.7, 10.7)), 0.18, Style.Chrome, METAL, DECO)
	Parts.rod(m, (o * Vector3.new(28.7, 4.7, 10.7)), (o * Vector3.new(27.9, 4.7, 10.7)), 0.16, Style.Chrome, METAL, DECO)
	local sign = lb(m, o, 28.84, 5.4, 9.6, 28.9, 6.8, 11.8, Style.White, SMOOTH, DECO)
	Parts.text(sign, Enum.NormalId.Left, "🧼 Wash your hands!", { Color = INK, Background = Style.White, Border = Style.Teal })
	-- light panels flush with the ceiling (the cameras sit below them)
	local warm = Style.Warm
	for _, spot in { { -25.5, 8.5 }, { -8.5, 8.5 }, { 8.5, 7.0 }, { -14.5, 3.2 }, { 18.5, 3.2 }, { 22.5, 13.0 } } do
		local panel = lb(m, o, spot[1] - 3, 17.82, spot[2] - 1.6, spot[1] + 3, 18, spot[2] + 1.6, Color3.fromRGB(255, 248, 232), Enum.Material.Neon, DECO)
		Parts.surfaceLight(panel, Enum.NormalId.Bottom, 20, 1.15, warm, 120)
	end
end

-------------------------------------------------------------------------------------------------
-- Register (the till on the front counter)

local function register(ctx: Ctx, cameraCF: CFrame): Handles.RegisterHandles
	local model, S = ctx.Model, ctx.S
	local body = box(model, S, -1.3, 3.45, 0.85, 1.3, 4.55, 2.45, Style.Teal, SMOOTH, named("Register", Parts.SOLID))
	box(model, S, -1.42, 3.4, 0.75, 1.42, 3.8, 2.55, Style.Chrome, METAL, DECO)
	box(model, S, -1.3, 3.8, 0.78, 1.3, 3.84, 2.5, Style.Black, SMOOTH, DECO)
	-- the keypad slopes down towards the cook (from 4.25 high at w = 0.9 to 3.45 at w = 0.2)
	local keys = Parts.wedge(model, at(S, 0, 3.85, 0.55) * TURN, Vector3.new(2.4, 0.8, 0.7), Style.Ivory, SMOOTH, DECO)
	keys.Name = "Keys"
	for row = 0, 2 do
		local w = 0.36 + row * 0.2
		local v = 3.45 + (w - 0.2) / 0.7 * 0.8
		box(model, S, -1.0, v - 0.02, w - 0.06, 1.0, v + 0.06, w + 0.06, if row == 1 then Style.Cherry else Style.Ink, SMOOTH, DECO)
	end
	local display = box(model, S, -0.85, 4.55, 1.45, 0.85, 5.35, 1.95, Style.Ivory, SMOOTH, DECO)
	Parts.text(display, Enum.NormalId.Front, "🍔 ORDER", { Color = Style.Cherry, Background = Style.Ivory, Border = Style.Chrome })
	Parts.text(display, Enum.NormalId.Back, "🧾 0.00", { Color = INK, Background = Style.TealPale })
	-- the ticket printer (tickets print here, then go up on the rail) and a call bell
	box(model, S, -2.75, 3.4, 1.0, -1.7, 4.05, 2.1, Style.Black, SMOOTH, DECO)
	Parts.block(model, at(S, -2.22, 4.25, 1.15) * CFrame.Angles(math.rad(20), 0, 0), Vector3.new(0.7, 0.45, 0.02), Style.White, SMOOTH, DECO)
	Parts.disc(model, pos(S, 2.1, 3.46, 2.3), 0.06, 0.7, Style.SteelDark, METAL, DECO)
	Parts.ball(model, pos(S, 2.1, 3.5, 2.3), 0.55, Style.Chrome, METAL, DECO)
	model.PrimaryPart = body
	return {
		Model = model,
		Stand = at(S, 0, 0, -1.8),
		Camera = cameraCF,
		Register = body,
		Customer = at(S, 0, 0, 4.9) * TURN,
	}
end

-------------------------------------------------------------------------------------------------
-- Grill (and the warming tray with its heat lamp, on the front of the build table)

local function grill(ctx: Ctx, cameraCF: CFrame, build: Ctx): Handles.GrillHandles
	local model, S = ctx.Model, ctx.S
	-- the counter: a cold rail in front, the flat-top behind
	box(model, S, -7.2, 0, 0, 7.2, 3.3, 10.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -7.2, 3.3, 0, 7.2, 3.4, 3.9, Style.Steel, METAL)
	box(model, S, -7.2, 3.3, 3.9, 7.2, 3.45, 10.2, Style.SteelDark, METAL)
	local plate = box(model, S, -6.0, 3.4, 4.3, 6.0, 3.65, 9.7, Style.Griddle, METAL, named("FlatTop"))
	box(model, S, -6.0, 3.45, 3.95, 6.0, 3.6, 4.3, Style.Rubber, METAL, DECO)
	box(model, S, -6.3, 3.45, 4.3, -6.0, 4.3, 9.7, Style.Steel, METAL, DECO)
	box(model, S, 6.0, 3.45, 4.3, 6.3, 4.3, 9.7, Style.Steel, METAL, DECO)
	box(model, S, -7.2, 3.45, 9.7, 7.2, 6.0, 10.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -7.2, 5.95, 9.9, 7.2, 6.25, 10.2, Style.Chrome, METAL, DECO)
	-- control knobs along the front of the flat-top
	for k = -3, 3, 2 do
		Parts.cylinder(model, at(S, k * 1.6, 3.53, 3.92) * CFrame.Angles(0, math.pi / 2, 0), 0.12, 0.28, Style.Black, SMOOTH, DECO)
	end

	-- slots: 2 rows of 4 on the flat-top, front row first, left to right on screen
	local slots: { CFrame } = {}
	local gap = 2.9
	for row = 0, 1 do
		for col = 0, 3 do
			local u = (col - 1.5) * gap
			local w = if row == 0 then 5.65 else 8.35
			table.insert(slots, at(S, u, 3.65, w))
			-- a seasoned patch on the steel where the slot is
			Parts.disc(model, pos(S, u, 3.66, w), 0.02, 2.3, Color3.fromRGB(70, 66, 64), METAL, DECO)
		end
	end
	local max = StationsConfig.Grill.Slots.Max
	while #slots > max do
		table.remove(slots)
	end

	-- the shelf on the backsplash: seasoning shaker and the spatula's rest
	box(model, S, -3.4, 4.75, 9.05, 3.4, 4.9, 9.7, Style.Steel, METAL, Parts.SOLID)
	local shaker = cyl(model, S, 1.5, 4.9, 9.38, 1.4, 0.85, Style.Cherry, SMOOTH, named("Shaker", Parts.SOLID))
	cyl(model, S, 1.5, 6.3, 9.38, 0.3, 0.88, Style.Chrome, METAL, DECO)
	Parts.ball(model, pos(S, 1.5, 6.6, 9.38), 0.55, Style.Chrome, METAL, DECO)
	label(ctx, pos(S, 1.5, 4.22, 9.0), 1.7, 0.5, "🧂 Season")
	Parts.attrs(shaker, { Tool = "Shaker" })
	local spatula = at(S, -1.6, 4.9, 9.38) * CFrame.Angles(0, math.pi / 2, 0)
	box(model, S, -2.6, 4.9, 9.15, -0.6, 4.95, 9.6, Style.SteelDark, METAL, DECO)

	-- the patty cooler: one big bin per patty kind on the cold rail
	local bins: { [string]: BasePart } = {}
	box(model, S, -6.1, 3.4, 0.25, 6.1, 3.5, 3.65, Style.TealPale, SMOOTH, DECO)
	local kinds = { "beef", "veggie", "chicken", "wagyu" }
	for index, kind in kinds do
		local item = Menu.get(kind)
		local info = Menu.Patties[kind]
		if item and info then
			local u = (index - 2.5) * gap
			local body = box(model, S, u - 1.32, 2.95, 0.45, u + 1.32, 3.6, 3.45, Style.Steel, METAL, named("PattyBin_" .. kind, Parts.SOLID))
			box(model, S, u - 1.2, 3.6, 0.55, u + 1.2, 3.63, 3.35, Color3.fromRGB(226, 238, 242), SMOOTH, DECO)
			for k = 0, 2 do
				local top = pos(S, u + (k - 1) * 0.62, 3.83 + k * 0.04, 1.75 + k * 0.42)
				Parts.disc(model, top, 0.2, 1.45, info.Raw, SMOOTH, DECO)
				if item.Accent then
					Parts.disc(model, top + Vector3.new(0, 0.01, 0), 0.2, 0.5, item.Accent, SMOOTH, DECO)
				end
			end
			label(ctx, pos(S, u, 3.62, 0.5), 2.3, 0.58, item.Emoji .. " " .. shortName(item))
			Parts.attrs(body, { Item = kind, Rank = item.Rank })
			bins[kind] = body
		end
	end

	-- the warming tray, on the build table between the grill and the board (2 rows of 4, nearest the grill first)
	local B = build.S
	local trayModel = Parts.model(model, "WarmingTray")
	box(trayModel, B, -4.95, 3.4, 0.3, 4.95, 3.6, 5.1, Style.SteelDark, METAL, named("Tray", Parts.SOLID))
	box(trayModel, B, -4.95, 3.6, 0.3, 4.95, 3.75, 0.42, Style.Chrome, METAL, DECO)
	box(trayModel, B, -4.95, 3.6, 4.98, 4.95, 3.75, 5.1, Style.Chrome, METAL, DECO)
	box(trayModel, B, -4.95, 3.6, 0.42, -4.83, 3.75, 4.98, Style.Chrome, METAL, DECO)
	box(trayModel, B, 4.83, 3.6, 0.42, 4.95, 3.75, 4.98, Style.Chrome, METAL, DECO)
	box(trayModel, B, -4.83, 3.6, 2.66, 4.83, 3.64, 2.74, Style.SteelDark, METAL, DECO)
	local tray: { CFrame } = {}
	local pitch = 2.35
	for row = 0, 1 do
		local w = if row == 0 then 1.525 else 3.875
		for col = 0, 3 do
			local u = (1.5 - col) * pitch
			table.insert(tray, at(B, u, 3.6, w))
		end
	end
	label({ Model = trayModel, S = B, Eye = build.Eye }, pos(B, -3.6, 3.76, 0.3), 2.2, 0.45, "♨️ Warming tray")

	-- the heat lamp (an upgrade): two small lamp heads on posts at the tray's front corners, glowing down over
	-- it, so nothing crosses the build camera's view of the patties or the bottles behind
	local lamp = Parts.model(model, "HeatLamp")
	local housing: Part? = nil
	for side = -1, 1, 2 do
		local post = side * 5.3
		Parts.rod(lamp, pos(B, post, 3.4, 1.0), pos(B, post, 5.9, 1.0), 0.18, Style.Chrome, METAL, DECO)
		local head = box(lamp, B, side * 4.45, 5.55, 0.55, side * 5.45, 5.95, 2.45, Style.Cherry, SMOOTH, named("Housing", DECO))
		box(lamp, B, side * 4.55, 5.49, 0.65, side * 5.35, 5.55, 2.35, Color3.fromRGB(255, 120, 60), Enum.Material.Neon, DECO)
		Parts.surfaceLight(head, Enum.NormalId.Bottom, 7, 1.8, Color3.fromRGB(255, 136, 80), 140)
		housing = housing or head
	end
	lamp.PrimaryPart = housing

	model.PrimaryPart = plate
	return {
		Model = model,
		Stand = at(S, 0, 0, -2.2),
		Camera = cameraCF,
		Slots = slots,
		Bins = bins,
		Shaker = shaker,
		Tray = tray,
		Lamp = lamp,
		Spatula = spatula,
	}
end

-------------------------------------------------------------------------------------------------
-- Fryer

local BAG_COLORS = {
	fries = Color3.fromRGB(240, 186, 40),
	curly_fries = Color3.fromRGB(236, 120, 44),
	sweet_potato_fries = Color3.fromRGB(150, 84, 170),
	onion_rings = Color3.fromRGB(70, 150, 200),
}

-- A wire basket: a Model whose PrimaryPart (an invisible box filling the basket) is its pivot.
local function basket(parent: Instance, index: number, up: CFrame): Handles.BasketHandles
	local model = Parts.model(parent, "Basket" .. index)
	local core = Parts.block(model, up, Vector3.new(2.0, 1.0, 2.4), Style.Steel, SMOOTH, named("Basket", Parts.GHOST))
	local wire = { Collide = false, Query = false, Shadow = false, Transparency = 0.3 } :: Parts.Opts
	Parts.block(model, up * CFrame.new(0, -0.47, 0), Vector3.new(2.0, 0.06, 2.4), Style.SteelDark, Enum.Material.DiamondPlate, wire)
	for side = -1, 1, 2 do
		Parts.block(model, up * CFrame.new(0, 0, side * 1.17), Vector3.new(2.0, 0.94, 0.06), Style.SteelDark, Enum.Material.DiamondPlate, wire)
		Parts.block(model, up * CFrame.new(side * 0.97, 0, 0), Vector3.new(0.06, 0.94, 2.4), Style.SteelDark, Enum.Material.DiamondPlate, wire)
	end
	Parts.block(model, up * CFrame.new(0, 0.48, 1.17), Vector3.new(2.06, 0.08, 0.1), Style.Chrome, METAL, DECO)
	-- the handle reaches towards the cook (+Z of the basket frame), the hook back to the rail
	Parts.rod(model, (up * CFrame.new(0, 0.45, 1.2)).Position, (up * CFrame.new(0, 1.0, 2.75)).Position, 0.14, Style.Chrome, METAL, DECO)
	Parts.rod(model, (up * CFrame.new(0, 1.0, 2.75)).Position, (up * CFrame.new(0, 1.08, 3.45)).Position, 0.3, Style.Black, SMOOTH, DECO)
	Parts.rod(model, (up * CFrame.new(0, 0.45, -1.2)).Position, (up * CFrame.new(0, 1.25, -1.85)).Position, 0.1, Style.Chrome, METAL, DECO)
	model.PrimaryPart = core
	model:SetAttribute("Basket", index)
	return { Model = model, Up = up, Down = up }
end

local function fryer(ctx: Ctx, cameraCF: CFrame): Handles.FryerHandles
	local model, S = ctx.Model, ctx.S
	-- the cold front table
	box(model, S, -6.6, 0, 0, 6.6, 3.3, 3.9, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -6.6, 3.3, 0, 6.6, 3.4, 3.9, Style.Steel, METAL)
	-- the fryer: three basket wells of hot oil (screen right)
	box(model, S, -1.2, 0, 3.9, 6.6, 2.3, 10.2, Style.Steel, METAL, Parts.SOLID)
	local front = box(model, S, -1.2, 2.3, 3.9, 6.6, 3.7, 4.4, Style.Steel, METAL, named("FryerFront", Parts.SOLID))
	box(model, S, -1.2, 2.3, 8.6, 6.6, 3.7, 10.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -1.2, 2.3, 4.4, -0.7, 3.7, 8.6, Style.Steel, METAL, Parts.SOLID)
	box(model, S, 6.1, 2.3, 4.4, 6.6, 3.7, 8.6, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -0.7, 2.3, 4.4, 6.1, 3.05, 8.6, Style.Oil, SMOOTH, { Name = "Oil", Reflectance = 0.15, Shadow = false })
	for _, u in { 1.6, 3.9 } do
		box(model, S, u - 0.06, 2.6, 4.4, u + 0.06, 3.55, 8.6, Style.SteelDark, METAL, DECO)
	end
	box(model, S, -1.2, 3.7, 3.88, 6.6, 3.78, 4.02, Style.Chrome, METAL, DECO)
	-- the dump station: the hopper the fries are tipped into (screen left)
	box(model, S, -6.6, 0, 3.9, -1.2, 3.0, 10.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -6.6, 3.0, 3.9, -1.2, 3.4, 4.6, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -6.6, 3.0, 8.4, -1.2, 3.4, 10.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -6.6, 3.0, 4.6, -5.4, 3.4, 8.4, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -1.8, 3.0, 4.6, -1.2, 3.4, 8.4, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -5.4, 2.95, 4.6, -1.8, 3.12, 8.4, Style.Steel, Enum.Material.DiamondPlate, named("Hopper", Parts.SOLID))
	local hopper = at(S, -3.6, 3.12, 6.5)
	box(model, S, -6.6, 3.4, 4.5, -1.2, 3.48, 4.62, Style.Chrome, METAL, DECO)
	-- the backsplash, the basket rail and the hopper's lamp
	box(model, S, -6.6, 3.4, 9.7, 6.6, 6.6, 10.2, Style.Steel, METAL, Parts.SOLID)
	Parts.rod(model, pos(S, -0.9, 6.1, 9.45), pos(S, 6.3, 6.1, 9.45), 0.16, Style.Chrome, METAL, DECO)
	local lampHead = box(model, S, -4.7, 6.1, 8.3, -2.5, 6.6, 9.5, Style.Cherry, SMOOTH, DECO)
	box(model, S, -4.5, 6.0, 8.45, -2.7, 6.1, 9.35, Color3.fromRGB(255, 130, 70), Enum.Material.Neon, DECO)
	Parts.surfaceLight(lampHead, Enum.NormalId.Bottom, 6, 1.6, Color3.fromRGB(255, 150, 90), 110)

	-- baskets: Up hangs over the well, Down sits in the oil
	local baskets: { Handles.BasketHandles } = {}
	for index, u in { 0.45, 2.75, 5.0 } do
		local up = at(S, u, 4.6, 6.85)
		local entry = basket(model, index, up)
		entry.Down = at(S, u, 2.85, 6.45)
		table.insert(baskets, entry)
	end
	while #baskets > StationsConfig.Fryer.Baskets.Max do
		local extra = table.remove(baskets)
		if extra then
			extra.Model:Destroy()
		end
	end

	-- salt, on the dump station beside the hopper
	local salt = cyl(model, S, -6.02, 3.4, 6.5, 1.6, 0.92, Style.White, SMOOTH, named("Salt", Parts.SOLID))
	cyl(model, S, -6.02, 5.0, 6.5, 0.35, 0.95, Style.Chrome, METAL, DECO)
	label(ctx, pos(S, -6.02, 3.45, 5.75), 1.4, 0.46, "🧂 Salt")

	-- frozen bags in front of the fryer
	local bags: { [string]: BasePart } = {}
	local kinds = { "fries", "curly_fries", "sweet_potato_fries", "onion_rings" }
	for index, kind in kinds do
		local item = Menu.get(kind)
		local info = Menu.Fries[kind]
		if item and info then
			local u = 0.6 + (index - 1) * 1.6
			local color = BAG_COLORS[kind] or Style.Mustard
			local bag = box(model, S, u - 0.72, 3.4, 0.6, u + 0.72, 3.95, 3.0, color, SMOOTH, named("Bag_" .. kind, Parts.SOLID))
			box(model, S, u - 0.74, 3.4, 3.0, u + 0.74, 4.0, 3.3, Parts.mix(color, Style.Black, 0.25), SMOOTH, DECO)
			box(model, S, u - 0.46, 3.95, 1.55, u + 0.46, 3.98, 2.65, Style.White, SMOOTH, DECO)
			for k = -1, 1 do
				Parts.block(model, at(S, u + k * 0.24, 4.0, 2.1) * CFrame.Angles(0, math.rad(k * 20), 0), Vector3.new(0.12, 0.08, 0.8), info.Raw, SMOOTH, DECO)
			end
			label(ctx, pos(S, u, 3.96, 0.66), 1.5, 0.56, item.Emoji .. " " .. shortName(item), Style.White)
			Parts.attrs(bag, { Item = kind, Rank = item.Rank })
			bags[kind] = bag
		end
	end

	-- cartons, small to large, in a column at the far left; the fill spot in front of the hopper
	local cartons: { [string]: BasePart } = {}
	local sizes = {
		{ Id = "S", W = 0.9, H = 1.25, D = 0.72, At = 0.9 },
		{ Id = "M", W = 1.05, H = 1.5, D = 0.82, At = 2.05 },
		{ Id = "L", W = 1.25, H = 1.8, D = 0.92, At = 3.3 },
	}
	for _, size in sizes do
		local u, w = -5.4, size.At
		local carton = box(model, S, u - size.W / 2, 3.4, w - size.D / 2, u + size.W / 2, 3.4 + size.H, w + size.D / 2, Style.Cherry, SMOOTH, named("Carton_" .. size.Id, Parts.SOLID))
		box(model, S, u - size.W / 2 - 0.02, 3.4 + size.H * 0.45, w - size.D / 2 - 0.02, u + size.W / 2 + 0.02, 3.4 + size.H * 0.6, w + size.D / 2 + 0.02, Style.White, SMOOTH, DECO)
		for k = 1, 2 do
			local y = 3.4 + size.H - k * 0.16
			box(model, S, u - size.W / 2 - 0.03, y, w - size.D / 2 - 0.03, u + size.W / 2 + 0.03, y + 0.04, w + size.D / 2 + 0.03, Style.CherryDeep, SMOOTH, DECO)
		end
		label(ctx, pos(S, u + size.W / 2 + 0.42, 3.42, w - 0.2), 0.62, 0.5, size.Id)
		Parts.attrs(carton, { Size = size.Id })
		cartons[size.Id] = carton
	end
	local fill = at(S, -2.85, 3.4, 2.55)
	box(model, S, -3.65, 3.4, 1.85, -2.05, 3.43, 3.25, Style.Rubber, SMOOTH, DECO)
	label(ctx, pos(S, -2.85, 3.44, 1.6), 1.3, 0.4, "📦 Fill here")

	model.PrimaryPart = front
	return {
		Model = model,
		Stand = at(S, 0, 0, -2.2),
		Camera = cameraCF,
		Baskets = baskets,
		Bags = bags,
		Hopper = hopper,
		Salt = salt,
		Cartons = cartons,
		Fill = fill,
	}
end

-------------------------------------------------------------------------------------------------
-- Build

-- The rack's bins, front tier first, left to right on screen (the spare 18th spot holds a lidded pan).
local RACK = {
	{ "bun_classic", "bun_sesame", "cheddar", "lettuce", "tomato", "onion" },
	{ "pickles", "bun_brioche", "bacon", "swiss", "jalapenos", "pepper_jack" },
	{ "bun_pretzel", "mushrooms", "avocado", "blue_cheese", "fried_egg", "" },
}

local SAUCES = { "ketchup", "mustard", "mayo", "bbq", "special", "spicy_mayo" }

local function buildStation(ctx: Ctx, cameraCF: CFrame): Handles.BuildHandles
	local model, S = ctx.Model, ctx.S
	box(model, S, -6.2, 0, 0, 6.2, 3.3, 11.2, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -6.2, 3.3, 0, 6.2, 3.4, 11.2, Style.Steel, METAL)
	box(model, S, -6.2, 3.25, -0.05, 6.2, 3.42, 0.05, Style.Chrome, METAL, DECO)
	-- the board: the bottom bun's middle is the board's top at its centre
	local board = box(model, S, -1.7, 3.4, 5.3, 1.7, 3.6, 7.7, Style.WoodPale, Enum.Material.WoodPlanks, named("Board", Parts.SOLID))
	local boardCF = at(S, 0, 3.6, 6.5)
	Parts.disc(model, pos(S, 0, 3.61, 6.5), 0.01, 2.6, Color3.fromRGB(226, 194, 150), SMOOTH, DECO)

	-- the stepped rack of bins behind the board
	local buns: { [string]: BasePart } = {}
	local bins: { [string]: BasePart } = {}
	local tierDepth = 1.08
	for tier, row in RACK do
		local w1 = 7.95 + (tier - 1) * tierDepth
		local top = 3.4 + 0.5 * tier
		box(model, S, -6.0, 3.4, w1, 6.0, top - 0.1, 11.2, Style.Steel, METAL, Parts.SOLID)
		for col, id in row do
			local u = -5.0 + (col - 1) * 2.0
			local w = w1 + tierDepth / 2
			local item = Menu.get(id)
			if item then
				local isBun = item.Category == "Bun"
				local part = bin(ctx, (if isBun then "Bun_" else "Bin_") .. id, item, u, w, 1.84, tierDepth - 0.08, top + 0.08, isBun)
				if isBun then
					buns[id] = part
				else
					bins[id] = part
				end
			else
				box(model, S, u - 0.92, top - 0.27, w - 0.5, u + 0.92, top + 0.08, w + 0.5, Style.Steel, METAL, Parts.SOLID)
				box(model, S, u - 0.95, top + 0.08, w - 0.53, u + 0.95, top + 0.14, w + 0.53, Style.Chrome, METAL, DECO)
			end
		end
	end

	-- sauce bottles in a caddy on the screen's right of the board
	local sauces: { [string]: BasePart } = {}
	box(model, S, 3.05, 3.4, 5.15, 6.2, 3.5, 7.4, Style.SteelDark, METAL, DECO)
	for index, id in SAUCES do
		local item = Menu.get(id)
		if item then
			local row = (index - 1) // 3
			local col = (index - 1) % 3
			-- two rows far enough apart that the back row's tags show over the front row's caps
			local u = 3.55 + col * 1.05
			local w = 5.6 + row * 1.35
			local bottle = cyl(model, S, u, 3.5, w, 1.15, 0.78, item.Color, SMOOTH, named("Sauce_" .. id, Parts.SOLID))
			cyl(model, S, u, 4.65, w, 0.23, 0.55, Style.White, SMOOTH, DECO)
			cyl(model, S, u, 4.88, w, 0.3, 0.16, item.Color, SMOOTH, DECO)
			label(ctx, pos(S, u, if row == 0 then 3.78 else 4.6, w - 0.7), 0.98, 0.32, shortName(item))
			Parts.attrs(bottle, { Item = id, Rank = item.Rank })
			sauces[id] = bottle
		end
	end

	-- wrapping paper and the trash on the screen's left of the board
	local wrap = box(model, S, -5.4, 3.4, 5.25, -3.6, 3.7, 6.15, Style.Ivory, SMOOTH, named("Wrap", Parts.SOLID))
	box(model, S, -5.4, 3.7, 5.55, -3.6, 3.72, 5.75, Style.Cherry, SMOOTH, DECO)
	box(model, S, -5.45, 3.4, 6.15, -3.55, 3.9, 6.27, Style.SteelDark, METAL, DECO)
	label(ctx, pos(S, -4.5, 3.72, 5.3), 1.6, 0.42, "🍔 Wrap")
	local trash = cyl(model, S, -4.5, 3.4, 7.0, 1.0, 1.15, Style.Chrome, METAL, named("Trash", Parts.SOLID))
	cyl(model, S, -4.5, 4.4, 7.0, 0.12, 1.22, Style.SteelDark, METAL, DECO)
	label(ctx, pos(S, -4.5, 4.53, 6.75), 1.3, 0.4, "🗑️ Trash")

	model.PrimaryPart = board
	return {
		Model = model,
		Stand = at(S, 0, 0, -2.2),
		Camera = cameraCF,
		Board = boardCF,
		Buns = buns,
		Bins = bins,
		Sauces = sauces,
		ArmHeight = 3.5,
		Trash = trash,
		Wrap = wrap,
	}
end

-------------------------------------------------------------------------------------------------
-- Drinks

local DRINKS = { "cola", "lemon_lime", "orange_soda", "root_beer", "iced_tea", "cherry_cola" }

local function drinks(ctx: Ctx, cameraCF: CFrame): Handles.DrinksHandles
	local model, S = ctx.Model, ctx.S
	box(model, S, -7.5, 0, 0, 7.5, 3.3, 4.5, Style.Steel, METAL, Parts.SOLID)
	box(model, S, -7.5, 3.3, 0, 7.5, 3.4, 4.5, Style.Ivory, SMOOTH)
	box(model, S, -7.5, 3.25, -0.05, 7.5, 3.42, 0.05, Style.Chrome, METAL, DECO)
	-- the fountain tower (its back, towards the lobby, wears a sign)
	local tower = box(model, S, -4.3, 3.4, 2.9, 4.3, 8.6, 4.5, Style.Chrome, METAL, named("Fountain", Parts.SOLID))
	box(model, S, -4.15, 3.9, 2.84, 4.15, 8.3, 2.9, Style.Teal, SMOOTH, DECO)
	local crown = box(model, S, -4.5, 8.6, 2.8, 5.5, 9.6, 4.6, Style.Cherry, SMOOTH, DECO)
	Parts.text(crown, Enum.NormalId.Back, "🥤 SODA", { Color = Style.White, Brightness = 1.2 })
	Parts.text(crown, Enum.NormalId.Front, "🥤 SODA FOUNTAIN", { Color = Style.White, Brightness = 1.2 })
	box(model, S, -4.3, 3.4, 1.2, 4.3, 3.55, 2.9, Style.Rubber, Enum.Material.DiamondPlate, Parts.SOLID)

	-- one tap per flavour; a cup stands on the drip tray under its spout
	local nozzles: { [string]: Handles.NozzleHandles } = {}
	for index, id in DRINKS do
		local item = Menu.get(id)
		if item then
			local u = -3.5 + (index - 1) * 1.4
			local tap = Parts.block(model, at(S, u, 7.1, 2.4) * TURN, Vector3.new(1.08, 1.3, 1.0), Style.Chrome, METAL, named("Tap_" .. id, Parts.SOLID))
			Parts.text(tap, Enum.NormalId.Front, item.Emoji .. "\n" .. item.Name, {
				Background = item.Color,
				Border = Style.Chrome,
				Color = inkOn(item.Color),
				PixelsPerStud = 80,
				Padding = 0.06,
				Round = 0.2,
				MaxDistance = 60,
			})
			box(model, S, u - 0.12, 7.75, 2.3, u + 0.12, 8.45, 2.54, Style.Black, SMOOTH, DECO)
			cyl(model, S, u, 5.95, 2.05, 0.5, 0.32, Style.Chrome, METAL, DECO)
			Parts.attrs(tap, { Item = id, Rank = item.Rank })
			nozzles[id] = { Part = tap, Spot = at(S, u, 3.55, 2.05) }
		end
	end

	-- the ice dispenser and its lever, on the tower's right
	box(model, S, 4.3, 3.4, 2.9, 5.45, 8.6, 4.5, Style.Steel, METAL, Parts.SOLID)
	local ice = box(model, S, 4.55, 5.3, 2.35, 5.2, 7.15, 2.9, Style.Chrome, METAL, named("Ice", Parts.SOLID))
	Parts.ball(model, pos(S, 4.87, 7.3, 2.55), 0.62, Style.Cherry, SMOOTH, DECO)
	label(ctx, pos(S, 4.87, 3.45, 2.2), 1.1, 0.42, "🧊 Ice")

	-- cups, small to large, in a column on the left
	local cups: { [string]: BasePart } = {}
	local cupSizes = { { Id = "S", D = 0.8, H = 1.5, W = 0.85 }, { Id = "M", D = 0.95, H = 1.8, W = 2.05 }, { Id = "L", D = 1.1, H = 2.1, W = 3.35 } }
	for _, size in cupSizes do
		local u = -5.25
		local cup = cyl(model, S, u, 3.4, size.W, size.H, size.D, Style.White, SMOOTH, named("Cup_" .. size.Id, Parts.SOLID))
		cyl(model, S, u, 3.4 + size.H * 0.4, size.W, size.H * 0.22, size.D + 0.04, Style.Cherry, SMOOTH, DECO)
		cyl(model, S, u, 3.4 + size.H - 0.08, size.W, 0.1, size.D + 0.06, Style.CreamDeep, SMOOTH, DECO)
		label(ctx, pos(S, u + size.D / 2 + 0.42, 3.42, size.W - 0.2), 0.62, 0.48, size.Id)
		Parts.attrs(cup, { Size = size.Id })
		cups[size.Id] = cup
	end

	-- lids and the trash on the right
	local lids = cyl(model, S, 6.1, 3.4, 0.95, 0.6, 1.1, Style.Ivory, SMOOTH, named("Lids", Parts.SOLID))
	cyl(model, S, 6.1, 4.0, 0.95, 0.08, 0.86, Style.White, SMOOTH, DECO)
	label(ctx, pos(S, 6.1, 3.42, -0.05), 1.0, 0.36, "Lids")
	local trash = cyl(model, S, 6.1, 3.4, 2.75, 1.3, 1.1, Style.Chrome, METAL, named("Trash", Parts.SOLID))
	cyl(model, S, 6.1, 4.7, 2.75, 0.12, 1.16, Style.SteelDark, METAL, DECO)
	label(ctx, pos(S, 6.1, 4.85, 2.2), 1.15, 0.4, "🗑️ Trash")

	model.PrimaryPart = tower
	return {
		Model = model,
		Stand = at(S, 0, 0, -2.2),
		Camera = cameraCF,
		Nozzles = nozzles,
		Cups = cups,
		Ice = ice,
		Lids = lids,
		Trash = trash,
	}
end

-------------------------------------------------------------------------------------------------

export type Built = {
	Stations: {
		Register: Handles.RegisterHandles,
		Grill: Handles.GrillHandles,
		Fryer: Handles.FryerHandles,
		Build: Handles.BuildHandles,
		Drinks: Handles.DrinksHandles,
	},
}

-- Where each station stands in the diner (local: x, z of its front edge's middle) and its camera (target in
-- the station frame, pitch, distance).
local PLACES = {
	Register = { X = 18.3, Z = -0.5, Facing = TO_FRONT, Target = Vector3.new(-3.2, 4.6, 4.0), Pitch = 40, Distance = 15 },
	Fryer = { X = -22.0, Z = 12.8, Facing = TO_BACK, Target = Vector3.new(0, 4.0, 4.9), Pitch = 52, Distance = 15.5 },
	Grill = { X = -4.8, Z = 12.8, Facing = TO_BACK, Target = Vector3.new(0, 4.0, 5.2), Pitch = 52, Distance = 15.5 },
	Build = { X = 8.6, Z = 11.8, Facing = TO_BACK, Target = Vector3.new(0, 4.2, 5.4), Pitch = 54, Distance = 14.5 },
	Drinks = { X = -14.5, Z = 4.0, Facing = TO_FRONT, Target = Vector3.new(0.4, 4.8, 2.2), Pitch = 48, Distance = 14.5 },
}

-- Builds the kitchen room and the five stations into the diner `model` (whose Origin is `o`), and the
-- "Cameras" folder with one invisible part per station.
function Kitchen.build(model: Model, o: CFrame): Built
	room(model, o)
	local folder = Parts.folder(model, "Stations")
	local cameras = Parts.folder(model, "Cameras")
	local ctx: { [string]: Ctx } = {}
	local views: { [string]: CFrame } = {}
	for _, id in StationsConfig.Order do
		local place = (PLACES :: any)[id]
		local S = o * CFrame.new(place.X, 0, place.Z) * place.Facing
		local view, eye = cameraOf(S, place.Target, place.Pitch, place.Distance)
		local stationModel = Parts.model(folder, id)
		stationModel:SetAttribute("Station", id)
		ctx[id] = { Model = stationModel, S = S, Eye = eye }
		views[id] = view
		local mark = Parts.block(cameras, view, Vector3.new(0.2, 0.2, 0.2), Style.White, SMOOTH, Parts.GHOST)
		mark.Name = id
	end
	local stations = {
		Register = register(ctx.Register, views.Register),
		Grill = grill(ctx.Grill, views.Grill, ctx.Build),
		Fryer = fryer(ctx.Fryer, views.Fryer),
		Build = buildStation(ctx.Build, views.Build),
		Drinks = drinks(ctx.Drinks, views.Drinks),
	}
	return { Stations = stations }
end

return Kitchen
