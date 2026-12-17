-- Building blocks shared by the campaign maps (LowTide, ColdIron, GreenSilence): part helpers, lamps
-- (tagged for the power failure), a heightmap terrain writer, ground and line-of-sight queries, the
-- samplers that place infected spawns, roam spawns, pustules, supply spots and journal notes on real
-- ground, and grounded props and buildings. Every map module builds from these and returns the Map
-- shape of docs/CODE_CONTRACT.md.
local Kit = {}

export type Site = {
	Id: string,
	Name: string,
	Act: number,
	Beacon: CFrame,
	Radius: number,
	Spawns: { Vector3 },
	Pustules: { Vector3 }?,
}
export type Evac = {
	Radio: CFrame,
	LandingZone: Vector3,
	Radius: number,
	Vehicle: string,
	Approach: { CFrame },
}
export type Map = {
	Folder: Folder,
	CampaignId: string,
	DisplayName: string,
	PlayerSpawns: { CFrame },
	Sites: { Site },
	SupplySites: { CFrame },
	Evac: Evac,
	Notes: { { Id: string, CFrame: CFrame, Site: string } },
	RoamSpawns: { Vector3 },
	Bounds: { Min: Vector3, Max: Vector3 },
	Water: { Part: BasePart, LowY: number, HighY: number }?,
	Lighting: { Start: any, End: any },
	Insertion: Vector3,
	Routes: { { Vector3 } },
}
export type Campaign = {
	Id: string,
	DisplayName: string,
	Description: string,
	Lighting: { Start: any, End: any },
	build: () -> Map,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
Kit.rgb = rgb

Kit.COLORS = {
	Asphalt = rgb(36, 38, 42),
	Concrete = rgb(112, 112, 108),
	ConcreteDark = rgb(78, 78, 76),
	Brick = rgb(104, 56, 46),
	BrickDark = rgb(72, 42, 36),
	Plaster = rgb(150, 142, 128),
	Timber = rgb(88, 66, 48),
	TimberDark = rgb(54, 41, 32),
	Steel = rgb(74, 78, 84),
	SteelDark = rgb(42, 44, 48),
	Rust = rgb(112, 60, 38),
	Roof = rgb(64, 64, 66),
	RoofTile = rgb(92, 50, 40),
	Corrugated = rgb(104, 108, 110),
	Glass = rgb(22, 28, 34),
	Canvas = rgb(92, 88, 64),
	Olive = rgb(66, 72, 50),
	Sandbag = rgb(118, 106, 80),
	Paint = rgb(190, 156, 44), -- worn yellow road paint, no glow
	White = rgb(200, 200, 194),
	-- Lamp colours: oil lanterns (about 2,000 K; the old "Sodium" name stays), candle and great lanterns
	-- (2,800 K), the cool moonstone light of rune lamps, fire. The *Light colours are the light itself; the
	-- others are the glass and the flame, a little paler.
	Sodium = rgb(255, 170, 90),
	SodiumLight = rgb(255, 158, 78),
	Warm = rgb(255, 196, 128),
	WarmLight = rgb(255, 184, 116),
	Cold = rgb(190, 226, 255),
	ColdLight = rgb(170, 212, 255),
	Fire = rgb(255, 126, 46),
	Warning = rgb(190, 28, 22),
	-- A lit window: a room light behind glass, not a lamp, so dimmer than the lenses (it barely blooms).
	Window = rgb(214, 152, 96),
	-- Fantasy dressing (docs/FANTASY.md): wrought iron, dressed stone, the dim cool glow of carved runes.
	Iron = rgb(46, 42, 40),
	Stone = rgb(98, 94, 86),
	Rune = rgb(66, 146, 176),
}
local COLORS = Kit.COLORS

---------------------------------------------------------------------------------------------------
-- Weathering: repeated surfaces (walls, roofs, barriers, containers, drums) each get a slightly different
-- shade so large areas don't come out one flat colour. The shade comes from the part's position (a hash
-- for part-to-part variation and smooth noise for patches of grime), not from the map's random generator,
-- so it never changes a map's layout.

local function hash(x: number, y: number, z: number): number
	local n = math.sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453
	return n - math.floor(n)
end

local GRIME = rgb(58, 54, 48)

-- `color` weathered for a surface at `at`: brightness varies by about ±`amount` (default 0.07), saturation
-- a little, and some surfaces pick up grime.
function Kit.weather(color: Color3, at: Vector3, amount: number?): Color3
	local a = amount or 0.07
	local h, s, v = color:ToHSV()
	local jitter = hash(at.X, at.Y, at.Z) * 2 - 1
	local patch = math.noise(at.X / 37.3 + 0.31, at.Z / 37.3 + 0.17, 2.9)
	v = math.clamp(v * (1 + a * (0.65 * jitter + 1.1 * patch)), 0, 1)
	s = math.clamp(s * (1 + a * 0.8 * (hash(at.Z, at.X, at.Y) * 2 - 1)), 0, 1)
	local weathered = Color3.fromHSV(h, s, v)
	local dirt = math.clamp(hash(at.Y + 3.7, at.Z, at.X) - 0.55, 0, 1) * a * 2.2
	return weathered:Lerp(GRIME, dirt)
end

-- The material for a facade colour: reds are brick; with `drawn` Brick, other colours are painted brick;
-- otherwise light colours are render (plaster) and greys are rubble stone.
function Kit.facade(color: Color3, drawn: Enum.Material?): Enum.Material
	if color.R > color.G * 1.3 and color.R > color.B * 1.3 then
		return Enum.Material.Brick
	end
	if drawn == Enum.Material.Brick then
		return Enum.Material.Brick
	end
	if drawn == nil or drawn == Enum.Material.Concrete then
		local _, _, v = color:ToHSV()
		return if v > 0.44 and color.R >= color.B then Enum.Material.Plaster else Enum.Material.Cobblestone
	end
	return drawn
end

-- Roof covering for a roof colour: reddish roofs are clay tiles, the rest shingles.
local function roofCovering(color: Color3): Enum.Material
	return if color.R > color.B * 1.25 and color.R > color.G * 1.15 then Enum.Material.ClayRoofTiles else Enum.Material.RoofShingles
end
Kit.roofCovering = roofCovering

---------------------------------------------------------------------------------------------------
-- Per-build state: the map folder, the parts that count as ground, building footprints, roads and
-- areas to keep clear. Kit.begin resets it at the start of every map build.

type Footprint = { X: number, Z: number, HX: number, HZ: number, C: number, S: number }
type Road = { A: Vector3, B: Vector3, Half: number }
type Clear = { Center: Vector3, Radius: number }

local state = {
	Root = nil :: Folder?,
	Ground = {} :: { BasePart },
	Footprints = {} :: { Footprint },
	Roads = {} :: { Road },
	Clear = {} :: { Clear },
	height = function(_x: number, _z: number): number
		return 0
	end,
	blocked = nil :: ((number, number) -> boolean)?,
}

local probe: Part? = nil

function Kit.begin(root: Folder, height: ((number, number) -> number)?)
	state.Root = root
	state.Ground = {}
	state.Footprints = {}
	state.Roads = {}
	state.Clear = {}
	state.height = height or function()
		return 0
	end
	state.blocked = nil
end

-- A test the map supplies for places generated buildings must not go (water, quays, open yards).
function Kit.setBlocked(blocked: ((number, number) -> boolean)?)
	state.blocked = blocked
end

-- The map's analytic ground height (terrain surface) at x, z.
function Kit.heightAt(x: number, z: number): number
	return state.height(x, z)
end

---------------------------------------------------------------------------------------------------
-- Primitives

local function apply(p: BasePart, props: { [string]: any })
	local shape = props.Shape
	if shape ~= nil then
		(p :: any).Shape = shape
	end
	for key, value in props do
		if key ~= "Shape" and key ~= "CFrame" then
			(p :: any)[key] = value
		end
	end
	if props.CFrame then
		p.CFrame = props.CFrame
	end
end

-- Parts default to Concrete: the maps use the 2022 materials, and anything left SmoothPlastic would read
-- as a toy. Pass Material for everything that isn't concrete.
function Kit.part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Concrete
	apply(p, props)
	p.Parent = parent
	return p
end

-- Decoration that nothing should hit or stand on.
function Kit.deco(parent: Instance, props: { [string]: any }): Part
	local p = Kit.part(parent, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- A wedge: full height at its back (+Z), sloping down to its front (-Z).
function Kit.wedge(parent: Instance, props: { [string]: any }): WedgePart
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Concrete
	apply(p, props)
	if props.CanCollide == false then
		p.CanQuery = false
		p.CanTouch = false
	end
	p.Parent = parent
	return p
end

-- A walkable ramp whose top passes through `from` and `to`.
function Kit.ramp(parent: Instance, from: Vector3, to: Vector3, width: number, props: { [string]: any }?): WedgePart
	local low, high = from, to
	if from.Y > to.Y then
		low, high = to, from
	end
	local flatLow = Vector3.new(low.X, 0, low.Z)
	local flatHigh = Vector3.new(high.X, 0, high.Z)
	local length = (flatHigh - flatLow).Magnitude
	local rise = math.max(0.05, high.Y - low.Y)
	local mid = (flatLow + flatHigh) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, low.Y + rise / 2, mid.Z), Vector3.new(low.X, low.Y + rise / 2, low.Z))
	local base: { [string]: any } = { Name = "Ramp", Size = Vector3.new(width, rise, length), CFrame = cf, Color = COLORS.Concrete, Material = Enum.Material.Concrete }
	for key, value in props or {} do
		base[key] = value
	end
	return Kit.wedge(parent, base)
end

-- Roblox cylinders run along X; this stands one upright with its centre at `position`.
function Kit.cylinder(parent: Instance, position: Vector3, diameter: number, height: number, props: { [string]: any }): Part
	local p = Kit.part(parent, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

-- A thin bar between two points (decoration).
function Kit.beam(parent: Instance, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?): Part
	return Kit.deco(parent, {
		Name = "Bar",
		Size = Vector3.new(thickness, thickness, (b - a).Magnitude),
		CFrame = CFrame.lookAt((a + b) / 2, b),
		Color = color,
		Material = material or Enum.Material.Metal,
	})
end

-- A solid bar between two points (a post, a rail that blocks).
function Kit.strut(parent: Instance, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?): Part
	return Kit.part(parent, {
		Name = "Strut",
		Size = Vector3.new(thickness, thickness, (b - a).Magnitude),
		CFrame = CFrame.lookAt((a + b) / 2, b),
		Color = color,
		Material = material or Enum.Material.Metal,
	})
end

function Kit.folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function Kit.model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Marks a part as ground: spawns, notes and supply spots may be placed on it.
function Kit.floor(p: BasePart, noSpawn: boolean?): BasePart
	table.insert(state.Ground, p)
	p:SetAttribute("Ground", true)
	if noSpawn then
		p:SetAttribute("NoSpawn", true)
	end
	return p
end

---------------------------------------------------------------------------------------------------
-- Lights. Every lamp the map adds is tagged "Lamp"; lamps that belong to a site are also tagged
-- "SiteLamp" with a Site attribute, so the Act III power failure can switch them off. The light is
-- always a child of the tagged part.

function Kit.tagLamp(p: BasePart, siteId: string?)
	p:AddTag("Lamp")
	if siteId then
		p:AddTag("SiteLamp")
		p:SetAttribute("Site", siteId)
	end
end

function Kit.light(p: BasePart, color: Color3, range: number, brightness: number, shadows: boolean?): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = shadows == true
	light.Parent = p
	return light
end

function Kit.spot(p: BasePart, color: Color3, range: number, brightness: number, angle: number, shadows: boolean?, face: Enum.NormalId?): SpotLight
	local spot = Instance.new("SpotLight")
	spot.Face = face or Enum.NormalId.Front
	spot.Angle = angle
	spot.Range = range
	spot.Brightness = brightness
	spot.Color = color
	spot.Shadows = shadows == true
	spot.Parent = p
	return spot
end

-- The light a lamp with lens colour `lens` gives (the lens colours are a little paler than their light).
function Kit.lightColor(lens: Color3): Color3
	if lens == COLORS.Sodium then
		return COLORS.SodiumLight
	elseif lens == COLORS.Warm then
		return COLORS.WarmLight
	elseif lens == COLORS.Cold then
		return COLORS.ColdLight
	end
	return lens
end

-- A lantern post (the street light of the towns and roads): a timber post on a stone foot, an iron arm
-- reaching towards `toward` and a lantern hanging from it, its light thrown down. `Off` builds a dead one.
function Kit.streetLamp(parent: Instance, base: Vector3, toward: Vector3, siteId: string?, options: { Off: boolean?, Height: number?, Color: Color3?, Range: number? }?): BasePart
	local opts = options or {}
	local height = opts.Height or 15
	local model = Kit.model("LanternPost", parent)
	local flat = Vector3.new(toward.X - base.X, 0, toward.Z - base.Z)
	local dir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	local timber = Kit.weather(COLORS.TimberDark, base, 0.14)
	Kit.part(model, { Name = "Post", Size = Vector3.new(0.8, height, 0.8), CFrame = CFrame.new(base + Vector3.new(0, height / 2 - 0.5, 0)), Color = timber, Material = Enum.Material.Wood })
	Kit.deco(model, { Name = "Foot", Size = Vector3.new(1.5, 1.2, 1.5), CFrame = CFrame.new(base + Vector3.new(0, 0.4, 0)), Color = Kit.weather(COLORS.Stone, base, 0.1), Material = Enum.Material.Cobblestone })
	local top = base + Vector3.new(0, height - 0.9, 0)
	local tip = top + dir * 3.2
	Kit.beam(model, top, tip, 0.3, COLORS.Iron, Enum.Material.Metal)
	local hang = tip - Vector3.new(0, 1, 0)
	local headCf = CFrame.lookAt(hang, hang + dir)
	Kit.deco(model, { Name = "Cap", Size = Vector3.new(1.1, 0.35, 1.1), CFrame = headCf * CFrame.new(0, 0.82, 0), Color = COLORS.Iron, Material = Enum.Material.Metal })
	local color = opts.Color or COLORS.Sodium
	local lens = Kit.deco(model, {
		Name = "Lens",
		Size = Vector3.new(0.75, 1.15, 0.75),
		CFrame = headCf,
		Color = if opts.Off then rgb(60, 56, 50) else color,
		Material = if opts.Off then Enum.Material.Glass else Enum.Material.Neon,
		CastShadow = false,
	})
	if not opts.Off then
		Kit.spot(lens, if opts.Color then color else COLORS.SodiumLight, opts.Range or 44, 2.4, 120, false, Enum.NormalId.Bottom)
		Kit.tagLamp(lens, siteId)
	end
	return lens
end

-- A lantern mast (the sites' great lights): a tall timber mast on a stone foot, a yard across its top and
-- `count` great shuttered lanterns hung from it, aimed at `target`.
function Kit.floodlight(parent: Instance, base: Vector3, target: Vector3, siteId: string?, options: { Height: number?, Count: number?, Color: Color3?, Shadows: boolean?, Range: number?, Brightness: number? }?): { BasePart }
	local opts = options or {}
	local height = opts.Height or 22
	local count = opts.Count or 2
	local color = opts.Color or COLORS.Warm
	local model = Kit.model("LanternMast", parent)
	local timber = Kit.weather(COLORS.TimberDark, base, 0.12)
	Kit.part(model, { Name = "Mast", Size = Vector3.new(1.2, height, 1.2), CFrame = CFrame.new(base + Vector3.new(0, height / 2 - 0.5, 0)), Color = timber, Material = Enum.Material.Wood })
	Kit.part(model, { Name = "MastFoot", Size = Vector3.new(3, 1.6, 3), CFrame = CFrame.new(base + Vector3.new(0, 0.3, 0)), Color = Kit.weather(COLORS.Stone, base, 0.1), Material = Enum.Material.Cobblestone })
	local top = base + Vector3.new(0, height, 0)
	local flat = Vector3.new(target.X - base.X, 0, target.Z - base.Z)
	local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	Kit.deco(model, { Name = "Yard", Size = Vector3.new(count * 2.4 + 1, 0.5, 0.5), CFrame = CFrame.lookAt(top, top + dir) * CFrame.new(0, 0, -0.4), Color = timber, Material = Enum.Material.Wood })
	local lenses = {}
	for i = 1, count do
		local offset = (i - (count + 1) / 2) * 2.4
		local at = top + side * offset + dir * 0.6 - Vector3.new(0, 1.1, 0)
		Kit.deco(model, { Name = "Housing", Size = Vector3.new(1.5, 0.4, 1.5), CFrame = CFrame.new(at + Vector3.new(0, 0.95, 0)), Color = COLORS.Iron, Material = Enum.Material.Metal })
		local lens = Kit.deco(model, { Name = "Lens", Size = Vector3.new(1.1, 1.4, 1.1), CFrame = CFrame.lookAt(at, target), Color = color, Material = Enum.Material.Neon, CastShadow = false })
		if i == 1 or count <= 2 then
			Kit.spot(lens, Kit.lightColor(color), opts.Range or 90, opts.Brightness or 2.8, 62, opts.Shadows == true and i == 1)
			Kit.tagLamp(lens, siteId)
		end
		table.insert(lenses, lens)
	end
	return lenses
end

-- A brazier tower (the sites' work lights): a braced timber mast on a stone footing carrying an iron fire
-- basket that lights the ground all round it. With the cool colour it holds a rune crystal instead.
function Kit.lightTower(parent: Instance, base: Vector3, target: Vector3, siteId: string?, color: Color3?): BasePart
	local model = Kit.model("BrazierTower", parent)
	local flat = Vector3.new(target.X - base.X, 0, target.Z - base.Z)
	local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local cf = CFrame.lookAt(base, base + dir)
	local timber = Kit.weather(COLORS.Timber, base, 0.12)
	Kit.part(model, { Name = "Footing", Size = Vector3.new(3.6, 1.4, 3.6), CFrame = cf * CFrame.new(0, 0.5, 0), Color = Kit.weather(COLORS.Stone, base, 0.1), Material = Enum.Material.Cobblestone })
	Kit.part(model, { Name = "Mast", Size = Vector3.new(0.9, 15, 0.9), CFrame = cf * CFrame.new(0, 8.5, 0), Color = timber, Material = Enum.Material.Wood })
	for _, s in { -1, 1 } do
		Kit.beam(model, (cf * CFrame.new(s * 1.6, 1.2, 0)).Position, (cf * CFrame.new(0, 9, 0)).Position, 0.4, timber, Enum.Material.Wood)
	end
	local headY = 16.4
	Kit.deco(model, { Name = "Basket", Size = Vector3.new(2.8, 0.9, 2.8), CFrame = cf * CFrame.new(0, headY, 0), Color = COLORS.Iron, Material = Enum.Material.CorrodedMetal })
	local glow = color or COLORS.Fire
	local crystal = glow == COLORS.Cold
	local lens = Kit.deco(model, {
		Name = "Lens",
		Size = if crystal then Vector3.new(1, 1.8, 1) else Vector3.new(2.3, 0.5, 2.3),
		CFrame = cf * CFrame.new(0, headY + (if crystal then 1.3 else 0.6), 0) * (if crystal then CFrame.Angles(0, math.rad(45), 0) else CFrame.identity),
		Color = glow:Lerp(rgb(0, 0, 0), 0.12),
		Material = Enum.Material.Neon,
		CastShadow = false,
	})
	Kit.spot(lens, Kit.lightColor(glow), 80, 2.6, 150, false, Enum.NormalId.Bottom)
	Kit.tagLamp(lens, siteId)
	return lens
end

-- A wall lantern on an iron bracket: `cf` at the wall surface, facing out (-Z = out of the wall).
function Kit.wallLamp(parent: Instance, cf: CFrame, siteId: string?, color: Color3?, range: number?): BasePart
	local glow = color or COLORS.Warm
	Kit.deco(parent, { Name = "LampBox", Size = Vector3.new(0.25, 0.25, 1.1), CFrame = cf * CFrame.new(0, 0.55, -0.55), Color = COLORS.Iron, Material = Enum.Material.Metal })
	local lens = Kit.deco(parent, { Name = "Lens", Size = Vector3.new(0.6, 0.8, 0.6), CFrame = cf * CFrame.new(0, 0, -0.95), Color = glow, Material = Enum.Material.Neon, CastShadow = false })
	Kit.light(lens, glow, range or 22, 1.4)
	Kit.tagLamp(lens, siteId)
	return lens
end

-- A hanging lantern on a short post (camps and villages).
function Kit.lantern(parent: Instance, base: Vector3, siteId: string?, color: Color3?): BasePart
	local model = Kit.model("Lantern", parent)
	Kit.part(model, { Name = "Post", Size = Vector3.new(0.5, 8, 0.5), CFrame = CFrame.new(base + Vector3.new(0, 3.6, 0)), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	Kit.deco(model, { Name = "Hook", Size = Vector3.new(1.8, 0.3, 0.3), CFrame = CFrame.new(base + Vector3.new(0.8, 7.4, 0)), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	local glow = color or COLORS.Warm
	local lamp = Kit.deco(model, { Name = "Lamp", Size = Vector3.new(0.7, 0.9, 0.7), CFrame = CFrame.new(base + Vector3.new(1.4, 6.6, 0)), Color = glow, Material = Enum.Material.Neon })
	Kit.light(lamp, glow, 20, 1.5)
	Kit.tagLamp(lamp, siteId)
	return lamp
end

-- A stone fire bowl (camps and yards): a squat stone pedestal with burning coals on top.
function Kit.fireBarrel(parent: Instance, base: Vector3, siteId: string?): BasePart
	local bowl = Kit.cylinder(parent, base + Vector3.new(0, 1.3, 0), 2.8, 2.6, { Name = "FireBowl", Color = Kit.weather(COLORS.Stone, base, 0.12), Material = Enum.Material.Cobblestone })
	local embers = Kit.deco(parent, { Name = "Embers", Size = Vector3.new(2, 0.3, 2), CFrame = CFrame.new(base + Vector3.new(0, 2.55, 0)), Color = COLORS.Fire, Material = Enum.Material.Neon, CastShadow = false })
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 7
	fire.Color = rgb(255, 120, 40)
	fire.SecondaryColor = rgb(255, 60, 20)
	fire.Parent = embers
	Kit.light(embers, COLORS.Fire, 22, 2.2)
	Kit.tagLamp(embers, siteId)
	return bowl
end

---------------------------------------------------------------------------------------------------
-- Terrain: a heightmap written with WriteVoxels in 128-stud chunks. Smooth terrain puts the surface 2
-- studs above the top of its full voxels, so occupancies are worked out against `height - 2`.

export type TerrainSpec = {
	MinX: number,
	MinZ: number,
	MaxX: number,
	MaxZ: number,
	Bottom: number,
	height: (x: number, z: number) -> number,
	-- Surface material for a column; `slope` is the rise per stud.
	material: (x: number, z: number, h: number, slope: number) -> Enum.Material,
	-- Terrain water surface for a column, if any.
	water: ((x: number, z: number) -> number?)?,
	Deep: Enum.Material?,
	SurfaceDepth: number?,
}

local function align(value: number): number
	return math.floor(value / 4 + 0.5) * 4
end

function Kit.terrain(spec: TerrainSpec)
	local terrain = workspace.Terrain
	local deep = spec.Deep or Enum.Material.Rock
	local surfaceDepth = spec.SurfaceDepth or 8
	local minX, minZ, maxX, maxZ = align(spec.MinX), align(spec.MinZ), align(spec.MaxX), align(spec.MaxZ)
	local bottom = math.floor(spec.Bottom / 4) * 4
	local CHUNK = 32
	for cx = minX, maxX - 1, CHUNK * 4 do
		for cz = minZ, maxZ - 1, CHUNK * 4 do
			local nx = math.min(CHUNK, (maxX - cx) // 4)
			local nz = math.min(CHUNK, (maxZ - cz) // 4)
			-- Heights on a grid one column wider all round, for slopes.
			local grid = table.create(nx + 2)
			for i = 0, nx + 1 do
				local col = table.create(nz + 2)
				local x = cx + (i - 0.5) * 4
				for k = 0, nz + 1 do
					col[k + 1] = spec.height(x, cz + (k - 0.5) * 4)
				end
				grid[i + 1] = col
			end
			local lo, hi = math.huge, -math.huge
			local waterTop = -math.huge
			local waters = table.create(nx)
			for i = 1, nx do
				local wcol = table.create(nz)
				for k = 1, nz do
					local h = grid[i + 1][k + 1]
					lo = math.min(lo, h)
					hi = math.max(hi, h)
					local w = if spec.water then spec.water(cx + (i - 0.5) * 4, cz + (k - 0.5) * 4) else nil
					if w and w > h then
						wcol[k] = w
						waterTop = math.max(waterTop, w)
					else
						wcol[k] = false
					end
				end
				waters[i] = wcol
			end
			local bandLow = math.max(bottom, math.floor((lo - 2) / 4) * 4 - surfaceDepth - 4)
			local bandHigh = math.max(math.ceil((hi - 2) / 4) * 4 + 4, if waterTop > -math.huge then math.ceil((waterTop - 2) / 4) * 4 + 4 else -math.huge)
			if bandLow > bottom then
				terrain:FillBlock(
					CFrame.new(cx + nx * 2, (bottom + bandLow) / 2, cz + nz * 2),
					Vector3.new(nx * 4, bandLow - bottom, nz * 4),
					deep
				)
			end
			local ny = (bandHigh - bandLow) // 4
			if ny > 0 then
				local mats = table.create(nx)
				local occs = table.create(nx)
				for i = 1, nx do
					local mi, oi = table.create(ny), table.create(ny)
					local x = cx + (i - 0.5) * 4
					local colMats = table.create(nz)
					local colH = table.create(nz)
					for k = 1, nz do
						local h = grid[i + 1][k + 1]
						local dx = (grid[i + 2][k + 1] - grid[i][k + 1]) / 8
						local dz = (grid[i + 1][k + 2] - grid[i + 1][k]) / 8
						colH[k] = h
						colMats[k] = spec.material(x, cz + (k - 0.5) * 4, h, math.sqrt(dx * dx + dz * dz))
					end
					for j = 1, ny do
						local yb = bandLow + (j - 1) * 4
						local mj, oj = table.create(nz), table.create(nz)
						for k = 1, nz do
							local surface = colH[k] - 2
							local occ = (surface - yb) / 4
							if occ > 0 then
								oj[k] = math.min(1, occ)
								mj[k] = if yb + 4 > surface - surfaceDepth then colMats[k] else deep
							else
								local w = waters[i][k]
								if w and yb < w - 2 then
									oj[k] = math.min(1, (w - 2 - yb) / 4)
									mj[k] = Enum.Material.Water
								else
									oj[k] = 0
									mj[k] = Enum.Material.Air
								end
							end
						end
						mi[j] = mj
						oi[j] = oj
					end
					mats[i] = mi
					occs[i] = oi
				end
				terrain:WriteVoxels(Region3.new(Vector3.new(cx, bandLow, cz), Vector3.new(cx + nx * 4, bandHigh, cz + nz * 4)), 4, mats, occs)
			end
		end
	end
end

-- Terrain shaping: flat discs, paths and boxes that pull the ground to their own height, with a soft
-- shoulder round them. Returns a function giving (target height, weight 0..1) for a point.
export type Feature = {
	Kind: string, -- "Disc", "Path" or "Box"
	Center: Vector3?,
	Radius: number?,
	Points: { Vector3 }?,
	Width: number?,
	Min: Vector2?,
	Max: Vector2?,
	Height: number?,
	Shoulder: number,
}

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end
Kit.smooth = smooth

function Kit.shaper(features: { Feature }): (number, number) -> (number, number)
	-- Bounding boxes for a quick reject.
	local boxes = {}
	for index, f in features do
		local x0, z0, x1, z1
		if f.Kind == "Disc" then
			local c = f.Center :: Vector3
			local r = (f.Radius :: number) + f.Shoulder
			x0, z0, x1, z1 = c.X - r, c.Z - r, c.X + r, c.Z + r
		elseif f.Kind == "Path" then
			x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			local pad = (f.Width :: number) / 2 + f.Shoulder
			for _, p in f.Points :: { Vector3 } do
				x0, z0 = math.min(x0, p.X - pad), math.min(z0, p.Z - pad)
				x1, z1 = math.max(x1, p.X + pad), math.max(z1, p.Z + pad)
			end
		else
			local mn, mx = f.Min :: Vector2, f.Max :: Vector2
			x0, z0, x1, z1 = mn.X - f.Shoulder, mn.Y - f.Shoulder, mx.X + f.Shoulder, mx.Y + f.Shoulder
		end
		boxes[index] = { x0, z0, x1, z1 }
	end
	return function(x: number, z: number): (number, number)
		local best = 0
		local sumW, sumT = 0, 0
		for index, f in features do
			local box = boxes[index]
			if x < box[1] or x > box[3] or z < box[2] or z > box[4] then
				continue
			end
			local outside, target
			if f.Kind == "Disc" then
				local c = f.Center :: Vector3
				local dx, dz = x - c.X, z - c.Z
				outside = math.max(0, math.sqrt(dx * dx + dz * dz) - (f.Radius :: number))
				target = c.Y
			elseif f.Kind == "Path" then
				local points = f.Points :: { Vector3 }
				local nearest, along = math.huge, points[1].Y
				for i = 1, #points - 1 do
					local a, b = points[i], points[i + 1]
					local abx, abz = b.X - a.X, b.Z - a.Z
					local len2 = abx * abx + abz * abz
					local t = if len2 > 0 then math.clamp(((x - a.X) * abx + (z - a.Z) * abz) / len2, 0, 1) else 0
					local px, pz = a.X + abx * t - x, a.Z + abz * t - z
					local d = px * px + pz * pz
					if d < nearest then
						nearest = d
						along = a.Y + (b.Y - a.Y) * t
					end
				end
				outside = math.max(0, math.sqrt(nearest) - (f.Width :: number) / 2)
				target = along
			else
				local mn, mx = f.Min :: Vector2, f.Max :: Vector2
				local dx = math.max(mn.X - x, 0, x - mx.X)
				local dz = math.max(mn.Y - z, 0, z - mx.Y)
				outside = math.sqrt(dx * dx + dz * dz)
				target = f.Height :: number
			end
			local w = 1 - smooth(outside / math.max(0.01, f.Shoulder))
			if w > 0 then
				sumW += w
				sumT += w * target
				if w > best then
					best = w
				end
			end
		end
		if sumW <= 0 then
			return 0, 0
		end
		return sumT / sumW, best
	end
end

-- A smooth height trend through `points` (inverse-distance weighting): near a point the trend is that
-- point's height, between them it blends.
function Kit.trend(points: { Vector3 }, softness: number?): (number, number) -> number
	local soft = (softness or 30) ^ 2
	return function(x: number, z: number): number
		local sumW, sumY = 0, 0
		for _, p in points do
			local dx, dz = x - p.X, z - p.Z
			local w = 1 / (dx * dx + dz * dz + soft) ^ 1.5
			sumW += w
			sumY += w * p.Y
		end
		return sumY / sumW
	end
end

-- Ridged multi-octave noise in 0..1 (mountain crests).
function Kit.ridged(x: number, z: number, scale: number, seed: number): number
	local total, amplitude, frequency, norm = 0, 1, 1 / scale, 0
	for octave = 1, 4 do
		local n = 1 - math.abs(math.noise(x * frequency, z * frequency, seed + octave * 13.7) * 2)
		total += n * n * amplitude
		norm += amplitude
		amplitude *= 0.5
		frequency *= 2.1
	end
	return total / norm
end

-- Places things at random spots in a rectangle, keeping `spacing` between them and where `accept`
-- allows. `build(position, index)` gets the ground point (from Kit.heightAt).
function Kit.scatter(rng: Random, min: Vector2, max: Vector2, count: number, spacing: number, accept: (number, number, number) -> boolean, build: (Vector3, number) -> ())
	local placed: { Vector2 } = {}
	local cell = spacing
	local grid: { [number]: { Vector2 } } = {}
	local function key(x: number, z: number): number
		return math.floor(x / cell) * 100000 + math.floor(z / cell)
	end
	local attempts = 0
	while #placed < count and attempts < count * 12 do
		attempts += 1
		local x, z = rng:NextNumber(min.X, max.X), rng:NextNumber(min.Y, max.Y)
		local ok = true
		local cx, cz = math.floor(x / cell), math.floor(z / cell)
		for gx = cx - 1, cx + 1 do
			for gz = cz - 1, cz + 1 do
				for _, other in grid[gx * 100000 + gz] or {} do
					if (other.X - x) ^ 2 + (other.Y - z) ^ 2 < spacing * spacing then
						ok = false
						break
					end
				end
				if not ok then
					break
				end
			end
			if not ok then
				break
			end
		end
		if not ok then
			continue
		end
		local h = Kit.heightAt(x, z)
		if not accept(x, z, h) then
			continue
		end
		local p = Vector2.new(x, z)
		table.insert(placed, p)
		local k = key(x, z)
		grid[k] = grid[k] or {}
		table.insert(grid[k], p)
		build(Vector3.new(x, h, z), #placed)
	end
end

-- Slope (rise per stud) of the map's analytic ground at x, z.
function Kit.slopeAt(x: number, z: number): number
	local dx = (Kit.heightAt(x + 2, z) - Kit.heightAt(x - 2, z)) / 4
	local dz = (Kit.heightAt(x, z + 2) - Kit.heightAt(x, z - 2)) / 4
	return math.sqrt(dx * dx + dz * dz)
end

-- Waits until the terrain the physics world sees matches the map's height function at `points`
-- (terrain writes and clears reach raycasts a frame or more later).
function Kit.waitForTerrain(points: { Vector3 })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	local deadline = os.clock() + 8
	repeat
		local ready = true
		for _, point in points do
			local expected = Kit.heightAt(point.X, point.Z)
			local hit = workspace:Raycast(Vector3.new(point.X, expected + 60, point.Z), Vector3.new(0, -120, 0), params)
			if not hit or math.abs(hit.Position.Y - expected) > 1.5 then
				ready = false
				break
			end
		end
		if ready then
			return
		end
		task.wait(0.05)
	until os.clock() > deadline
	warn("[Maps] terrain didn't settle to the expected heights")
end

-- Clears the terrain and waits until raycasts no longer hit it.
function Kit.clearTerrain()
	workspace.Terrain:Clear()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local deadline = os.clock() + 5
	local probes = { Vector3.zero, Vector3.new(-300, 0, 200), Vector3.new(250, 0, -150), Vector3.new(-200, 0, -200), Vector3.new(300, 0, 300) }
	repeat
		local any = false
		for _, p in probes do
			if workspace:Raycast(p + Vector3.new(0, 400, 0), Vector3.new(0, -800, 0), params) then
				any = true
				break
			end
		end
		if not any then
			return
		end
		task.wait(0.05)
	until os.clock() > deadline
end

---------------------------------------------------------------------------------------------------
-- Queries on the built map.

-- The ground under (x, z): terrain or a part marked with Kit.floor, below `fromY`.
function Kit.groundAt(x: number, z: number, fromY: number?): (number?, Vector3?, Instance?, Enum.Material?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = { workspace.Terrain }
	for _, p in state.Ground do
		table.insert(list, p)
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	local top = fromY or 400
	local result = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -(top + 200), 0), params)
	if result then
		return result.Position.Y, result.Normal, result.Instance, result.Material
	end
	return nil, nil, nil, nil
end

local function mapParams(): OverlapParams
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { state.Root :: Instance }
	params.RespectCanCollide = true
	return params
end

-- True if no collidable map part overlaps the box (exact shapes).
function Kit.isClear(cf: CFrame, size: Vector3): boolean
	local p = probe
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Name = "MapProbe"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Parent = workspace
		probe = p
	end
	local box = p :: Part
	box.Size = size
	box.CFrame = cf
	return #workspace:GetPartsInPart(box, mapParams()) == 0
end

function Kit.cleanup()
	if probe then
		probe:Destroy()
		probe = nil
	end
end

-- True if nothing solid (terrain or collidable parts) is between a and b.
function Kit.lineOfSight(a: Vector3, b: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { state.Root :: Instance, workspace.Terrain }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local result = workspace:Raycast(a, b - a, params)
	return result == nil
end

-- Snaps (x, z) to standable ground: returns the ground point or nil if there is no flat, clear spot.
function Kit.standAt(x: number, z: number, size: Vector3?, maxSlope: number?): Vector3?
	local y, normal, inst = Kit.groundAt(x, z)
	if not y or not normal then
		return nil
	end
	if normal.Y < (maxSlope or 0.82) then
		return nil
	end
	if inst and inst:IsA("BasePart") and inst:GetAttribute("NoSpawn") then
		return nil
	end
	local box = size or Vector3.new(3, 5, 3)
	if not Kit.isClear(CFrame.new(x, y + 0.4 + box.Y / 2, z), box) then
		return nil
	end
	return Vector3.new(x, y, z)
end

---------------------------------------------------------------------------------------------------
-- Placement samplers.

export type SpawnOptions = {
	Count: number?,
	MinRadius: number?,
	MaxRadius: number?,
	Avoid: { { Center: Vector3, Radius: number } }?, -- other site circles and no-go areas
	accept: ((Vector3) -> boolean)?,
	Bounds: { Min: Vector3, Max: Vector3 }?,
	Seed: number?,
}

-- 10-16 infected spawn points round a site: on standable ground 70-130 studs from the beacon, spread
-- round the circle, preferring spots hidden from the beacon and the circle's edge.
function Kit.siteSpawns(beacon: Vector3, radius: number, options: SpawnOptions?): { Vector3 }
	local opts = options or {}
	local count = opts.Count or 14
	local rMin, rMax = opts.MinRadius or 76, opts.MaxRadius or 124
	local eyes = { beacon + Vector3.new(0, 6, 0) }
	for k = 0, 7 do
		local a = k * math.pi / 4
		table.insert(eyes, beacon + Vector3.new(math.cos(a) * radius * 0.8, 5.5, math.sin(a) * radius * 0.8))
	end
	type Candidate = { P: Vector3, Seen: number, Angle: number }
	local candidates: { Candidate } = {}
	local rings = 5
	for ring = 0, rings - 1 do
		local r = rMin + (rMax - rMin) * ring / (rings - 1)
		local steps = 56
		for s = 0, steps - 1 do
			local angle = (s + (ring % 2) * 0.5) / steps * math.pi * 2
			local x, z = beacon.X + math.cos(angle) * r, beacon.Z + math.sin(angle) * r
			local bounds = opts.Bounds
			if bounds and (x < bounds.Min.X + 6 or x > bounds.Max.X - 6 or z < bounds.Min.Z + 6 or z > bounds.Max.Z - 6) then
				continue
			end
			local blocked = false
			for _, zone in opts.Avoid or {} do
				local dx, dz = x - zone.Center.X, z - zone.Center.Z
				if dx * dx + dz * dz < zone.Radius * zone.Radius then
					blocked = true
					break
				end
			end
			if blocked then
				continue
			end
			local at = Kit.standAt(x, z, Vector3.new(4, 5, 4))
			if not at then
				continue
			end
			if math.abs(at.Y - beacon.Y) > 40 then
				continue
			end
			if opts.accept and not opts.accept(at) then
				continue
			end
			local seen = 0
			local head = at + Vector3.new(0, 3, 0)
			for _, eye in eyes do
				if Kit.lineOfSight(eye, head) then
					seen += 1
				end
			end
			table.insert(candidates, { P = at, Seen = seen, Angle = angle })
		end
	end
	-- Greedy spread: each pick maximises its distance to the picks so far, with hidden spots favoured.
	local picked: { Vector3 } = {}
	local used = {}
	while #picked < count do
		local best, bestScore = nil, -math.huge
		for index, c in candidates do
			if used[index] then
				continue
			end
			local nearest = 200
			for _, p in picked do
				nearest = math.min(nearest, (p - c.P).Magnitude)
			end
			if nearest < 16 then
				continue
			end
			local score = nearest - c.Seen * 9
			if score > bestScore then
				best, bestScore = index, score
			end
		end
		if not best then
			break
		end
		used[best] = true
		table.insert(picked, candidates[best].P)
	end
	return picked
end

-- Six pustule spots inside a boss circle, on clear ground at 55-80 % of the radius.
function Kit.pustules(beacon: Vector3, radius: number): { Vector3 }
	local spots = {}
	for k = 0, 5 do
		local found = nil
		for attempt = 0, 11 do
			local angle = (k + 0.5) / 6 * math.pi * 2 + (if attempt % 2 == 0 then 1 else -1) * math.floor((attempt + 1) / 2) * 0.12
			local r = radius * (0.66 - (attempt % 3) * 0.08)
			local at = Kit.standAt(beacon.X + math.cos(angle) * r, beacon.Z + math.sin(angle) * r, Vector3.new(3, 3.4, 3))
			if at and math.abs(at.Y - beacon.Y) < 6 then
				found = at
				break
			end
		end
		if found then
			table.insert(spots, found)
		end
	end
	return spots
end

-- Roam spawns spread over the map: standable spots on a grid, away from the sites' circles.
function Kit.roamSpawns(bounds: { Min: Vector3, Max: Vector3 }, sites: { { Center: Vector3, Radius: number } }, spacing: number, accept: ((Vector3) -> boolean)?): { Vector3 }
	local spots = {}
	local x = bounds.Min.X + spacing / 2
	while x < bounds.Max.X do
		local z = bounds.Min.Z + spacing / 2
		while z < bounds.Max.Z do
			local found = nil
			for _, offset in { Vector2.zero, Vector2.new(12, 0), Vector2.new(-12, 0), Vector2.new(0, 12), Vector2.new(0, -12), Vector2.new(20, 20), Vector2.new(-20, -20) } do
				local px, pz = x + offset.X, z + offset.Y
				local near = false
				for _, site in sites do
					local dx, dz = px - site.Center.X, pz - site.Center.Z
					if dx * dx + dz * dz < (site.Radius + 12) ^ 2 then
						near = true
						break
					end
				end
				if near then
					continue
				end
				local at = Kit.standAt(px, pz, Vector3.new(4, 5, 4))
				if at and (not accept or accept(at)) then
					found = at
					break
				end
			end
			if found then
				table.insert(spots, found)
			end
			z += spacing
		end
		x += spacing
	end
	return spots
end

-- A clear spot for the supply cache near (x, z): the crate's foot, facing `facing`.
function Kit.supplySpot(x: number, z: number, facing: Vector3?): CFrame?
	for ring = 0, 4 do
		local steps = if ring == 0 then 1 else ring * 8
		for s = 0, steps - 1 do
			local angle = s / steps * math.pi * 2
			local px, pz = x + math.cos(angle) * ring * 4, z + math.sin(angle) * ring * 4
			local at = Kit.standAt(px, pz, Vector3.new(6, 4, 6), 0.95)
			if at then
				local look = facing or Vector3.new(0, 0, -1)
				return CFrame.lookAt(at, at + Vector3.new(look.X, 0, look.Z))
			end
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Footprints, roads and clear areas, so generated buildings don't overlap streets, sites or each other.

function Kit.keepClear(center: Vector3, radius: number)
	table.insert(state.Clear, { Center = center, Radius = radius })
end

-- Registers a road (a polyline of ground points) `width` wide.
function Kit.road(points: { Vector3 }, width: number)
	for i = 1, #points - 1 do
		table.insert(state.Roads, { A = points[i], B = points[i + 1], Half = width / 2 })
	end
end

local function segmentDistance(px: number, pz: number, a: Vector3, b: Vector3): number
	local abx, abz = b.X - a.X, b.Z - a.Z
	local len2 = abx * abx + abz * abz
	local t = if len2 > 0 then math.clamp(((px - a.X) * abx + (pz - a.Z) * abz) / len2, 0, 1) else 0
	local dx, dz = a.X + abx * t - px, a.Z + abz * t - pz
	return math.sqrt(dx * dx + dz * dz)
end
Kit.segmentDistance = segmentDistance

-- Distance from (x, z) to the nearest road's edge (negative inside a road).
function Kit.roadDistance(x: number, z: number): number
	local best = math.huge
	for _, road in state.Roads do
		best = math.min(best, segmentDistance(x, z, road.A, road.B) - road.Half)
	end
	return best
end

local function footprintOf(cf: CFrame, sx: number, sz: number): Footprint
	local look = cf.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	return { X = cf.Position.X, Z = cf.Position.Z, HX = sx / 2, HZ = sz / 2, C = math.cos(yaw), S = math.sin(yaw) }
end

local function overlaps(a: Footprint, b: Footprint): boolean
	-- Separating axis test on the four edge normals.
	local axes = { { a.C, -a.S }, { a.S, a.C }, { b.C, -b.S }, { b.S, b.C } }
	local dx, dz = b.X - a.X, b.Z - a.Z
	for _, axis in axes do
		local ax, az = axis[1], axis[2]
		local ra = a.HX * math.abs(a.C * ax - a.S * az) + a.HZ * math.abs(a.S * ax + a.C * az)
		local rb = b.HX * math.abs(b.C * ax - b.S * az) + b.HZ * math.abs(b.S * ax + b.C * az)
		if math.abs(dx * ax + dz * az) > ra + rb then
			return false
		end
	end
	return true
end

-- True if a footprint `sx` × `sz` at `cf` (yaw only) is off the roads, clear areas and other buildings.
function Kit.footprintFree(cf: CFrame, sx: number, sz: number, margin: number?): boolean
	local m = margin or 1
	local fp = footprintOf(cf, sx + m * 2, sz + m * 2)
	for _, other in state.Footprints do
		if overlaps(fp, other) then
			return false
		end
	end
	-- Sample the rectangle against roads and clear areas.
	for i = -2, 2 do
		for k = -2, 2 do
			local p = (cf * CFrame.new(i / 2 * (sx / 2 + m), 0, k / 2 * (sz / 2 + m))).Position
			if Kit.roadDistance(p.X, p.Z) < 0.5 then
				return false
			end
			if state.blocked and state.blocked(p.X, p.Z) then
				return false
			end
			for _, zone in state.Clear do
				local ddx, ddz = p.X - zone.Center.X, p.Z - zone.Center.Z
				if ddx * ddx + ddz * ddz < zone.Radius * zone.Radius then
					return false
				end
			end
		end
	end
	return true
end

function Kit.claim(cf: CFrame, sx: number, sz: number)
	table.insert(state.Footprints, footprintOf(cf, sx, sz))
end

---------------------------------------------------------------------------------------------------
-- Props

-- A low wall of sandbags `length` long along the CFrame's X axis, `rows` high (default 3).
function Kit.sandbags(parent: Instance, cf: CFrame, length: number, rows: number?)
	local model = Kit.model("Sandbags", parent)
	local n = rows or 3
	for row = 0, n - 1 do
		local bags = math.max(1, math.floor((length - row * 0.8) / 2.6))
		local span = bags * 2.6
		for i = 0, bags - 1 do
			Kit.part(model, {
				Name = "Sandbag",
				Size = Vector3.new(2.5, 0.95, 1.5 - row * 0.12),
				CFrame = cf * CFrame.new(-span / 2 + 1.3 + i * 2.6, 0.48 + row * 0.92, 0) * CFrame.Angles(0, math.rad(((i + row) % 3 - 1) * 3), 0),
				Color = Kit.weather(if (i + row) % 2 == 0 then COLORS.Sandbag else COLORS.Sandbag:Lerp(rgb(90, 84, 64), 0.4), (cf * CFrame.new(i * 2.6, row, 0)).Position, 0.1),
				Material = Enum.Material.Fabric,
			})
		end
	end
	return model
end

-- A curved sandbag nest (a ring segment) round `center`.
function Kit.sandbagNest(parent: Instance, center: Vector3, radius: number, fromAngle: number, toAngle: number)
	local steps = math.max(2, math.floor(math.abs(toAngle - fromAngle) * radius / 5))
	for s = 0, steps - 1 do
		local a = fromAngle + (toAngle - fromAngle) * (s + 0.5) / steps
		local p = center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		Kit.sandbags(parent, CFrame.lookAt(p, center) * CFrame.Angles(0, 0, 0), 5.4, 3)
	end
end

-- A barricade 8 long along the CFrame's X axis: a stone footing with a timber breastwork on it.
function Kit.jersey(parent: Instance, cf: CFrame, _color: Color3?)
	local model = Kit.model("Barricade", parent)
	Kit.part(model, { Name = "Base", Size = Vector3.new(8, 1.3, 2.4), CFrame = cf * CFrame.new(0, 0.65, 0), Color = Kit.weather(COLORS.Stone, cf.Position, 0.1):Lerp(GRIME, 0.18), Material = Enum.Material.Cobblestone })
	Kit.part(model, { Name = "Top", Size = Vector3.new(8, 1.8, 1.1), CFrame = cf * CFrame.new(0, 2.1, 0), Color = Kit.weather(COLORS.Timber, cf.Position, 0.14), Material = Enum.Material.WoodPlanks })
	return model
end

-- Wooden crates piled round `base`.
function Kit.crates(parent: Instance, base: Vector3, rng: Random, count: number?, color: Color3?)
	local model = Kit.model("Crates", parent)
	local n = count or rng:NextInteger(2, 4)
	-- Up to two crates side by side on the ground, then one on top of them, then more alongside.
	local tops: { number } = {}
	for i = 1, n do
		local size = rng:NextNumber(2.6, 3.6)
		local stacked = i == 3 and #tops >= 2
		local offset = if stacked then Vector3.new(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3)) else Vector3.new(((if i > 3 then i - 1 else i) - 1.5) * 3.8, 0, rng:NextNumber(-0.8, 0.8))
		local bottom
		if stacked then
			bottom = math.min(tops[1], tops[2])
		else
			local x, z = base.X + offset.X, base.Z + offset.Z
			bottom = math.min(Kit.heightAt(x - size / 2, z - size / 2), Kit.heightAt(x + size / 2, z + size / 2), Kit.heightAt(x, z))
		end
		local height = size * 0.85
		Kit.part(model, {
			Name = "Crate",
			Size = Vector3.new(size, height, size),
			CFrame = CFrame.new(base.X + offset.X, bottom + height / 2, base.Z + offset.Z) * CFrame.Angles(0, math.rad(if stacked then rng:NextNumber(-10, 10) else rng:NextNumber(-20, 20)), 0),
			Color = (color or rgb(104, 80, 52)):Lerp(rgb(70, 54, 40), rng:NextNumber(0, 0.5)),
			Material = Enum.Material.WoodPlanks,
		})
		if not stacked then
			table.insert(tops, bottom + height)
		end
	end
	return model
end

-- A pallet with an optional load of sacks or boxes.
function Kit.pallet(parent: Instance, cf: CFrame, load: string?)
	local model = Kit.model("Pallet", parent)
	Kit.part(model, { Name = "Pallet", Size = Vector3.new(4, 0.6, 4), CFrame = cf * CFrame.new(0, 0.3, 0), Color = Kit.weather(rgb(120, 96, 66), cf.Position, 0.12), Material = Enum.Material.WoodPlanks })
	if load == "Sacks" then
		for i = 0, 2 do
			Kit.part(model, { Name = "Sack", Size = Vector3.new(3.6, 0.9, 1.2), CFrame = cf * CFrame.new(0, 1.05, (i - 1) * 1.25), Color = Kit.weather(rgb(150, 140, 110), (cf * CFrame.new(0, i, 0)).Position, 0.1), Material = Enum.Material.Fabric })
		end
	elseif load == "Boxes" then
		Kit.part(model, { Name = "Boxes", Size = Vector3.new(3.6, 2.6, 3.6), CFrame = cf * CFrame.new(0, 1.9, 0), Color = Kit.weather(rgb(112, 86, 58), cf.Position, 0.1), Material = Enum.Material.WoodPlanks })
	end
	return model
end

-- Casks in a cluster: iron-hooped barrels of tarred oak, each with a trace of its merchant's paint.
function Kit.drums(parent: Instance, base: Vector3, rng: Random, count: number, color: Color3?)
	local model = Kit.model("Casks", parent)
	for i = 1, count do
		local angle = i * 2.4
		local r = if i == 1 then 0 else 2.4
		local x, z = base.X + math.cos(angle) * r, base.Z + math.sin(angle) * r
		local y = Kit.heightAt(x, z)
		local paint = color or ({ rgb(120, 52, 36), rgb(46, 66, 96), rgb(70, 78, 52), rgb(90, 90, 86) })[rng:NextInteger(1, 4)]
		Kit.cylinder(model, Vector3.new(x, y + 1.6, z), 2.2, 3.2, { Name = "Cask", Color = Kit.weather(rgb(92, 68, 46):Lerp(paint, 0.18), Vector3.new(x, y, z), 0.12), Material = Enum.Material.WoodPlanks })
	end
	return model
end

-- A stack of old millstones.
function Kit.tyres(parent: Instance, base: Vector3, count: number)
	for i = 0, count - 1 do
		Kit.cylinder(parent, base + Vector3.new((i % 2) * 0.3, 0.45 + i * 0.9, 0), 3, 0.9, { Name = "Millstone", Color = Kit.weather(rgb(104, 100, 94), base + Vector3.new(0, i, 0), 0.1), Material = Enum.Material.Slate })
	end
end

-- A farm cart at `cf`, its shafts towards -Z: a plank bed on four spoked wheels with a load under a cloth
-- of `color`; `burnt` leaves a charred, empty one.
function Kit.car(parent: Instance, cf: CFrame, color: Color3, burnt: boolean?)
	local model = Kit.model("Cart", parent)
	local wood = Kit.weather(if burnt then rgb(38, 32, 28) else COLORS.Timber, cf.Position, 0.12)
	Kit.part(model, { Name = "Bed", Size = Vector3.new(6, 1, 11), CFrame = cf * CFrame.new(0, 2.6, 0.6), Color = wood, Material = Enum.Material.WoodPlanks })
	if burnt then
		Kit.part(model, { Name = "Sides", Size = Vector3.new(5.6, 1.4, 9.4), CFrame = cf * CFrame.new(0, 3.8, 0.8) * CFrame.Angles(0, 0, math.rad(6)), Color = wood:Lerp(rgb(20, 18, 16), 0.4), Material = Enum.Material.WoodPlanks })
	else
		Kit.part(model, { Name = "Load", Size = Vector3.new(5.4, 2.2, 8.6), CFrame = cf * CFrame.new(0, 4.2, 1), Color = Kit.weather(COLORS.Canvas:Lerp(color, 0.25), cf.Position, 0.1), Material = Enum.Material.Fabric })
	end
	for _, x in { -3.3, 3.3 } do
		for _, z in { -3.6, 4.6 } do
			Kit.deco(model, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 3.6, 3.6), CFrame = cf * CFrame.new(x, 1.8, z), Color = wood:Lerp(rgb(40, 32, 24), 0.3), Material = Enum.Material.Wood })
		end
	end
	Kit.deco(model, { Name = "Shafts", Size = Vector3.new(3.6, 0.3, 5), CFrame = cf * CFrame.new(0, 2.2, -7.2) * CFrame.Angles(math.rad(-8), 0, 0), Color = wood, Material = Enum.Material.Wood })
	return model
end

-- A two-wheeled handcart at `cf`, its handles towards +Z, optionally loaded with a crate.
function Kit.forklift(parent: Instance, cf: CFrame, loaded: boolean?)
	local model = Kit.model("Handcart", parent)
	local wood = Kit.weather(COLORS.Timber, cf.Position, 0.12)
	Kit.part(model, { Name = "Bed", Size = Vector3.new(4.4, 0.8, 6), CFrame = cf * CFrame.new(0, 1.9, 0) * CFrame.Angles(math.rad(6), 0, 0), Color = wood, Material = Enum.Material.WoodPlanks })
	for _, x in { -2.5, 2.5 } do
		Kit.deco(model, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 3.4, 3.4), CFrame = cf * CFrame.new(x, 1.7, -0.6), Color = wood:Lerp(rgb(40, 32, 24), 0.3), Material = Enum.Material.Wood })
	end
	Kit.deco(model, { Name = "Handles", Size = Vector3.new(3.4, 0.3, 4), CFrame = cf * CFrame.new(0, 1.4, 4.6) * CFrame.Angles(math.rad(14), 0, 0), Color = wood, Material = Enum.Material.Wood })
	if loaded then
		Kit.part(model, { Name = "Crate", Size = Vector3.new(3.4, 2.4, 3.4), CFrame = cf * CFrame.new(0, 3.5, 0), Color = Kit.weather(rgb(104, 80, 52), cf.Position, 0.12), Material = Enum.Material.WoodPlanks })
	end
	return model
end

-- A wagon at `cf`, its shafts towards -Z: with `canvas` a covered wagon under a canvas tilt, otherwise a
-- boxed wagon with a trace of `paint`; four big spoked wheels and a driver's bench at the front.
function Kit.truck(parent: Instance, cf: CFrame, paint: Color3, canvas: boolean?)
	local model = Kit.model("Wagon", parent)
	local wood = Kit.weather(COLORS.Timber, cf.Position, 0.1)
	Kit.part(model, { Name = "Chassis", Size = Vector3.new(6.6, 1.4, 18), CFrame = cf * CFrame.new(0, 2.6, 1), Color = wood, Material = Enum.Material.WoodPlanks })
	Kit.part(model, { Name = "Bench", Size = Vector3.new(6.4, 2.2, 3), CFrame = cf * CFrame.new(0, 4.4, -6.6), Color = wood:Lerp(rgb(40, 32, 24), 0.2), Material = Enum.Material.WoodPlanks })
	if canvas then
		Kit.part(model, { Name = "Canvas", Size = Vector3.new(7, 6, 13), CFrame = cf * CFrame.new(0, 6.3, 3.4), Color = Kit.weather(rgb(176, 162, 132), cf.Position, 0.1), Material = Enum.Material.Fabric })
	else
		Kit.part(model, { Name = "Box", Size = Vector3.new(7, 7, 13), CFrame = cf * CFrame.new(0, 6.8, 3.4), Color = Kit.weather(paint, cf.Position, 0.08):Lerp(rgb(96, 72, 50), 0.6), Material = Enum.Material.WoodPlanks })
	end
	for _, x in { -3.6, 3.6 } do
		for _, z in { -4.8, 6.4 } do
			Kit.deco(model, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4.4, 4.4), CFrame = cf * CFrame.new(x, 2.2, z), Color = wood:Lerp(rgb(40, 32, 24), 0.3), Material = Enum.Material.Wood })
		end
	end
	Kit.deco(model, { Name = "Shafts", Size = Vector3.new(3.8, 0.3, 5), CFrame = cf * CFrame.new(0, 2.6, -10.4) * CFrame.Angles(math.rad(-6), 0, 0), Color = wood, Material = Enum.Material.Wood })
	return model
end

-- A wattle fence from a to b (ground points), `height` tall: timber stakes every ~10 studs with woven
-- hurdles between them that you can just see through, and a rope along the top with `wire`.
function Kit.fence(parent: Instance, a: Vector3, b: Vector3, height: number?, color: Color3?, wire: boolean?)
	local h = height or 9
	local model = Kit.model("Fence", parent)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local length = flat.Magnitude
	local posts = math.max(1, math.ceil(length / 10))
	local wicker = rgb(112, 92, 64):Lerp(color or rgb(112, 92, 64), 0.15)
	for i = 0, posts do
		local p = a:Lerp(b, i / posts)
		local y = Kit.heightAt(p.X, p.Z)
		Kit.part(model, { Name = "Post", Size = Vector3.new(0.6, h + 1, 0.6), CFrame = CFrame.new(p.X, y + (h + 1) / 2 - 0.5, p.Z), Color = Kit.weather(COLORS.TimberDark, p, 0.12), Material = Enum.Material.Wood })
	end
	for i = 0, posts - 1 do
		local p, q = a:Lerp(b, i / posts), a:Lerp(b, (i + 1) / posts)
		local yp, yq = Kit.heightAt(p.X, p.Z), Kit.heightAt(q.X, q.Z)
		local y = math.min(yp, yq)
		local mid = Vector3.new((p.X + q.X) / 2, y + h / 2, (p.Z + q.Z) / 2)
		local seg = (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude
		Kit.part(model, {
			Name = "Hurdle",
			Size = Vector3.new(0.25, h + math.abs(yp - yq), seg),
			CFrame = CFrame.lookAt(mid + Vector3.new(0, math.abs(yp - yq) / 2 - 0.3, 0), Vector3.new(q.X, mid.Y + math.abs(yp - yq) / 2 - 0.3, q.Z)),
			Color = Kit.weather(wicker, mid, 0.1),
			Material = Enum.Material.Fabric,
			Transparency = 0.45,
			CastShadow = false,
		})
		if wire then
			Kit.beam(model, Vector3.new(p.X, yp + h + 0.4, p.Z), Vector3.new(q.X, yq + h + 0.4, q.Z), 0.3, rgb(120, 102, 72), Enum.Material.Fabric)
		end
	end
	return model
end

-- A pile of fallen masonry.
function Kit.rubble(parent: Instance, base: Vector3, rng: Random, scale: number?)
	local s = scale or 1
	local model = Kit.model("Rubble", parent)
	for _ = 1, rng:NextInteger(3, 5) do
		local size = Vector3.new(rng:NextNumber(2, 5), rng:NextNumber(0.8, 2), rng:NextNumber(2, 4.5)) * s
		local x, z = base.X + rng:NextNumber(-3, 3) * s, base.Z + rng:NextNumber(-3, 3) * s
		Kit.part(model, {
			Name = "Chunk",
			Size = size,
			CFrame = CFrame.new(x, Kit.heightAt(x, z) + size.Y * 0.3, z) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), math.rad(rng:NextNumber(0, 180)), math.rad(rng:NextNumber(-12, 12))),
			Color = COLORS.Stone:Lerp(rgb(66, 64, 60), rng:NextNumber()),
			Material = Enum.Material.Cobblestone,
		})
	end
	return model
end

function Kit.rock(parent: Instance, position: Vector3, rng: Random, color: Color3?, scale: number?, material: Enum.Material?): Part
	local size = rng:NextNumber(4, 9) * (scale or 1)
	return Kit.part(parent, {
		Name = "Rock",
		Size = Vector3.new(size, size * rng:NextNumber(0.5, 0.85), size * rng:NextNumber(0.7, 1.2)),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.18, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-14, 14)), math.rad(rng:NextNumber(0, 180)), math.rad(rng:NextNumber(-14, 14))),
		Color = Kit.weather(color or rgb(70, 72, 74), position, 0.12),
		Material = material or Enum.Material.Slate,
	})
end

-- A small table or crate for a journal note: returns the CFrame of the note lying on top.
function Kit.noteSpot(parent: Instance, base: Vector3, yaw: number, kind: string?): CFrame
	local y = Kit.heightAt(base.X, base.Z)
	local ground = Kit.groundAt(base.X, base.Z, base.Y + 20)
	if ground then
		y = ground
	end
	local cf = CFrame.new(base.X, y, base.Z) * CFrame.Angles(0, yaw, 0)
	local top: number
	if kind == "Crate" then
		Kit.part(parent, { Name = "NoteCrate", Size = Vector3.new(3, 2.4, 2.4), CFrame = cf * CFrame.new(0, 1.2, 0), Color = rgb(96, 74, 50), Material = Enum.Material.WoodPlanks })
		top = 2.4
	elseif kind == "Drum" then
		Kit.cylinder(parent, (cf * CFrame.new(0, 1.6, 0)).Position, 2.2, 3.2, { Name = "NoteCask", Color = rgb(88, 66, 46), Material = Enum.Material.WoodPlanks })
		top = 3.2
	else
		local model = Kit.model("NoteTable", parent)
		Kit.part(model, { Name = "Top", Size = Vector3.new(4, 0.3, 2.6), CFrame = cf * CFrame.new(0, 2.85, 0), Color = rgb(90, 70, 50), Material = Enum.Material.Wood })
		for _, x in { -1.7, 1.7 } do
			for _, z in { -1, 1 } do
				Kit.part(model, { Name = "Leg", Size = Vector3.new(0.3, 2.7, 0.3), CFrame = cf * CFrame.new(x, 1.35, z), Color = rgb(70, 54, 40), Material = Enum.Material.Wood })
			end
		end
		top = 3
	end
	return cf * CFrame.new(0.3, top, 0) * CFrame.Angles(0, math.rad(12), 0)
end

-- A wooden fishing boat floating with its waterline at `cf.Y`; front -Z, a deckhouse aft and a mast with
-- its sail furled. Tagged "Floating" so the tide can lift it with the water.
function Kit.boat(parent: Instance, cf: CFrame, length: number, color: Color3, rng: Random)
	local model = Kit.model("Boat", parent)
	model:AddTag("Floating")
	local w = length * 0.32
	color = Kit.weather(color, cf.Position, 0.1)
	local hull = color:Lerp(rgb(70, 52, 36), 0.55)
	Kit.deco(model, { Name = "Hull", Size = Vector3.new(w, 3.4, length * 0.72), CFrame = cf * CFrame.new(0, -0.6, length * 0.1), Color = hull, Material = Enum.Material.WoodPlanks })
	Kit.wedge(model, { Name = "Bow", Size = Vector3.new(w, 3.4, length * 0.28), CFrame = cf * CFrame.new(0, -0.6, -length * 0.4) * CFrame.Angles(0, math.rad(180), 0), Color = hull, Material = Enum.Material.WoodPlanks, CanCollide = false })
	Kit.deco(model, { Name = "Deck", Size = Vector3.new(w - 0.3, 0.3, length * 0.95), CFrame = cf * CFrame.new(0, 1.2, -length * 0.02), Color = rgb(96, 84, 66), Material = Enum.Material.WoodPlanks })
	Kit.deco(model, { Name = "Cabin", Size = Vector3.new(w * 0.7, 3.2, length * 0.2), CFrame = cf * CFrame.new(0, 2.9, length * 0.18), Color = Kit.weather(rgb(112, 86, 60), cf.Position + Vector3.new(0, 4, 0), 0.08), Material = Enum.Material.WoodPlanks })
	Kit.deco(model, { Name = "Sail", Size = Vector3.new(1.2, length * 0.3, 1.2), CFrame = cf * CFrame.new(0, 5.6 + length * 0.2, -length * 0.15 + 0.8), Color = Kit.weather(rgb(176, 160, 128), cf.Position, 0.08), Material = Enum.Material.Fabric })
	Kit.beam(model, (cf * CFrame.new(0, 5.2, -length * 0.15)).Position, (cf * CFrame.new(0, 5.2 + length * 0.4, -length * 0.15)).Position, 0.4, rgb(70, 52, 36), Enum.Material.Wood)
	if rng:NextNumber() < 0.5 then
		local lamp = Kit.deco(model, { Name = "MastLamp", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, CFrame = cf * CFrame.new(0, 5.4 + length * 0.4, -length * 0.15), Color = COLORS.Warm, Material = Enum.Material.Neon })
		Kit.light(lamp, COLORS.Warm, 14, 0.8)
	end
	return model
end

-- A pine: a collidable trunk and tiers of needles (decoration), snow-capped if `snow`.
function Kit.pine(parent: Instance, base: Vector3, rng: Random, snow: boolean?)
	local model = Kit.model("Pine", parent)
	local scale = rng:NextNumber(0.85, 1.6)
	local green = Color3.fromHSV(rng:NextNumber(0.36, 0.44), 0.42, rng:NextNumber(0.13, 0.2))
	local snowColor = rgb(222, 230, 240)
	Kit.part(model, { Name = "Trunk", Size = Vector3.new(1.4 * scale, 10 * scale, 1.4 * scale), CFrame = CFrame.new(base + Vector3.new(0, 4 * scale, 0)), Color = Kit.weather(rgb(56, 44, 36), base, 0.15), Material = Enum.Material.Wood })
	for tier = 0, 2 do
		local diameter = (11 - tier * 3) * scale
		local y = (5 + tier * 4.2) * scale
		Kit.deco(model, {
			Name = "Needles",
			Size = Vector3.new(diameter, 5 * scale, diameter),
			CFrame = CFrame.new(base + Vector3.new(0, y, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90) + tier * 30), 0),
			Color = if snow and tier == 2 then green:Lerp(snowColor, 0.45) else green,
			Material = Enum.Material.Grass,
		})
	end
	if snow then
		Kit.deco(model, { Name = "Snow", Size = Vector3.new(9 * scale, 0.8 * scale, 9 * scale), CFrame = CFrame.new(base + Vector3.new(0, 7.7 * scale, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0), Color = snowColor, Material = Enum.Material.Snow })
	end
	return model
end

-- A broadleaf jungle tree: a tall trunk, buttress roots and a spreading crown.
function Kit.jungleTree(parent: Instance, base: Vector3, rng: Random)
	local model = Kit.model("JungleTree", parent)
	local height = rng:NextNumber(18, 34)
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), 0, math.rad(rng:NextNumber(-4, 4)))
	local trunkCf = CFrame.new(base) * lean
	local bark = Kit.weather(rgb(70, 60, 48), base, 0.15)
	Kit.part(model, { Name = "Trunk", Size = Vector3.new(2, height, 2), CFrame = trunkCf * CFrame.new(0, height / 2 - 1, 0), Color = bark, Material = Enum.Material.Wood })
	for k = 0, 2 do
		local a = k * 2.1 + rng:NextNumber(0, 1)
		Kit.deco(model, { Name = "Root", Size = Vector3.new(0.7, 3.4, 4), CFrame = CFrame.new(base + Vector3.new(math.cos(a) * 1.6, 1.2, math.sin(a) * 1.6)) * CFrame.Angles(0, -a, 0) * CFrame.Angles(math.rad(-30), 0, 0), Color = bark:Lerp(GRIME, 0.2), Material = Enum.Material.Wood })
	end
	local top = (trunkCf * CFrame.new(0, height, 0)).Position
	local leaf = Color3.fromHSV(rng:NextNumber(0.26, 0.36), rng:NextNumber(0.45, 0.6), rng:NextNumber(0.16, 0.26))
	for k = 1, rng:NextInteger(2, 3) do
		local size = rng:NextNumber(10, 16)
		local offset = Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(-3, 1), rng:NextNumber(-5, 5))
		Kit.deco(model, {
			Name = "Crown",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			CFrame = CFrame.new(top + offset),
			Color = leaf:Lerp(rgb(30, 40, 26), k * 0.1),
			Material = Enum.Material.LeafyGrass,
		})
	end
	return model
end

-- A palm: a curved trunk of two segments and a fan of fronds.
function Kit.palm(parent: Instance, base: Vector3, rng: Random)
	local model = Kit.model("Palm", parent)
	local height = rng:NextNumber(14, 22)
	local bend = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
	local mid = base + Vector3.new(0, height * 0.5, 0) + bend * 0.4
	local top = base + Vector3.new(0, height, 0) + bend
	local bark = Kit.weather(rgb(96, 84, 66), base, 0.15)
	Kit.strut(model, base, mid, 1.2, bark, Enum.Material.Wood)
	Kit.strut(model, mid, top, 1, bark, Enum.Material.Wood)
	local leaf = Color3.fromHSV(rng:NextNumber(0.24, 0.32), 0.55, rng:NextNumber(0.2, 0.3))
	for k = 0, 5 do
		local a = k * math.pi / 3 + rng:NextNumber(-0.2, 0.2)
		local length = rng:NextNumber(7, 10)
		Kit.deco(model, {
			Name = "Frond",
			Size = Vector3.new(2.4, 0.3, length),
			CFrame = CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(rng:NextNumber(18, 34)), 0, 0) * CFrame.new(0, 0, -length / 2),
			Color = leaf,
			Material = Enum.Material.LeafyGrass,
		})
	end
	return model
end

-- A clump of ground ferns (decoration).
function Kit.fern(parent: Instance, base: Vector3, rng: Random)
	local model = Kit.model("Fern", parent)
	local color = Color3.fromHSV(rng:NextNumber(0.26, 0.36), 0.5, rng:NextNumber(0.2, 0.32))
	for k = 1, 3 do
		Kit.deco(model, {
			Name = "Leaf",
			Size = Vector3.new(0.3, rng:NextNumber(3, 5), 1.6),
			CFrame = CFrame.new(base) * CFrame.Angles(0, math.rad(k * 120 + rng:NextNumber(-20, 20)), math.rad(rng:NextNumber(25, 45))) * CFrame.new(0, 1.8, 0),
			Color = color,
			Material = Enum.Material.LeafyGrass,
		})
	end
	return model
end

-- A canvas ridge tent at `cf` (ground, door facing -Z), `size` = width, height, length.
function Kit.tent(parent: Instance, cf: CFrame, size: Vector3, color: Color3?): Model
	local model = Kit.model("Tent", parent)
	local c = Kit.weather(color or COLORS.Canvas, cf.Position, 0.1)
	local w, h, l = size.X, size.Y, size.Z
	local slant = math.sqrt((w / 2) ^ 2 + h * h)
	local angle = math.atan2(h, w / 2)
	for _, s in { -1, 1 } do
		-- Each panel runs from the ridge (x = 0, y = h) down to the ground at x = ±w/2.
		Kit.part(model, {
			Name = "Panel",
			Size = Vector3.new(slant, 0.3, l),
			CFrame = cf * CFrame.new(s * w / 4, h / 2, 0) * CFrame.Angles(0, 0, -s * angle),
			Color = c:Lerp(rgb(40, 40, 30), if s > 0 then 0.15 else 0),
			Material = Enum.Material.Fabric,
		})
		-- The closed back gable: two wedges, high at the middle.
		Kit.wedge(model, {
			Name = "Back",
			Size = Vector3.new(0.3, h, w / 2),
			CFrame = cf * CFrame.new(s * w / 4, h / 2, l / 2) * CFrame.Angles(0, math.rad(-s * 90), 0),
			Color = c:Lerp(rgb(0, 0, 0), 0.2),
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
	end
	Kit.claim(cf, w, l)
	return model
end

-- An airship landing field centred on `center` (its surface at center.Y): a disc of dressed stone with a
-- rune circle cut into it and lanterns on short posts round its edge.
function Kit.helipad(parent: Instance, center: Vector3, radius: number): Model
	local model = Kit.model("LandingField", parent)
	local pad = Kit.part(model, { Name = "Pad", Size = Vector3.new(radius * 2 + 6, 1.2, radius * 2 + 6), CFrame = CFrame.new(center - Vector3.new(0, 0.5, 0)), Color = Kit.weather(rgb(104, 100, 92), center, 0.08), Material = Enum.Material.Cobblestone })
	Kit.floor(pad, true)
	local ring = 12
	for i = 0, ring - 1 do
		local a = i / ring * math.pi * 2
		Kit.deco(model, { Name = "Rune", Size = Vector3.new(1.2, 0.06, radius * 2 * math.pi / ring * 0.45), CFrame = CFrame.new(center + Vector3.new(math.cos(a) * radius * 0.8, 0.12, math.sin(a) * radius * 0.8)) * CFrame.Angles(0, -a, 0), Color = COLORS.Rune, Material = Enum.Material.Neon, CastShadow = false })
	end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local at = center + Vector3.new(math.cos(a) * (radius + 2.4), 0, math.sin(a) * (radius + 2.4))
		Kit.part(model, { Name = "LanternPost", Size = Vector3.new(0.6, 3.2, 0.6), CFrame = CFrame.new(at + Vector3.new(0, 1.1, 0)), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
		local lamp = Kit.deco(model, { Name = "EdgeLight", Size = Vector3.new(0.6, 0.8, 0.6), CFrame = CFrame.new(at + Vector3.new(0, 3.1, 0)), Color = rgb(255, 190, 110), Material = Enum.Material.Neon, CastShadow = false })
		if i % 2 == 0 then
			Kit.light(lamp, rgb(255, 180, 100), 14, 1)
			Kit.tagLamp(lamp, nil)
		end
	end
	return model
end

-- A pennant on a pole (the landing field's wind marker).
function Kit.windsock(parent: Instance, base: Vector3)
	local model = Kit.model("Pennant", parent)
	Kit.part(model, { Name = "Pole", Size = Vector3.new(0.4, 12, 0.4), CFrame = CFrame.new(base + Vector3.new(0, 6, 0)), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	Kit.deco(model, { Name = "Finial", Size = Vector3.new(0.6, 0.6, 0.6), CFrame = CFrame.new(base + Vector3.new(0, 12.2, 0)), Color = rgb(176, 140, 64), Material = Enum.Material.Metal })
	Kit.deco(model, { Name = "Pennant", Size = Vector3.new(4.2, 1.6, 0.12), CFrame = CFrame.new(base + Vector3.new(2.2, 11, 0)) * CFrame.Angles(0, 0, math.rad(-8)), Color = rgb(128, 40, 34), Material = Enum.Material.Fabric })
	Kit.deco(model, { Name = "PennantTail", Size = Vector3.new(2.4, 0.9, 0.1), CFrame = CFrame.new(base + Vector3.new(5.3, 10.4, 0)) * CFrame.Angles(0, 0, math.rad(-12)), Color = rgb(150, 122, 52), Material = Enum.Material.Fabric })
end

-- A timber signal tower `height` tall: four braced legs, small lanterns up its sides, a great lantern on
-- top and guy ropes to stone anchors.
function Kit.latticeMast(parent: Instance, base: Vector3, height: number, guyAngle: number?)
	local model = Kit.model("SignalMast", parent)
	local w = 2.6
	local timber = Kit.weather(COLORS.Timber, base, 0.1)
	local corners = { Vector3.new(-w, 0, -w), Vector3.new(w, 0, -w), Vector3.new(w, 0, w), Vector3.new(-w, 0, w) }
	for _, corner in corners do
		Kit.strut(model, base + corner, base + corner * 0.35 + Vector3.new(0, height, 0), 0.55, timber, Enum.Material.Wood)
	end
	for level = 1, math.floor(height / 10) do
		local y = level * 10
		local shrink = 1 - 0.65 * (y / height)
		local ring = {}
		for _, corner in corners do
			table.insert(ring, base + corner * shrink + Vector3.new(0, y, 0))
		end
		for i = 1, 4 do
			Kit.beam(model, ring[i], ring[i % 4 + 1], 0.3, timber, Enum.Material.Wood)
			if level % 2 == 0 then
				Kit.beam(model, ring[i], base + corners[i % 4 + 1] * (1 - 0.65 * ((y - 10) / height)) + Vector3.new(0, y - 10, 0), 0.22, timber, Enum.Material.Wood)
			end
		end
		if level % 3 == 0 then
			local lamp = Kit.deco(model, { Name = "WarningLight", Size = Vector3.new(0.6, 0.8, 0.6), CFrame = CFrame.new(base + Vector3.new(w * shrink + 0.4, y, 0)), Color = COLORS.Sodium, Material = Enum.Material.Neon, CastShadow = false })
			Kit.light(lamp, COLORS.SodiumLight, 10, 0.9)
		end
	end
	local lantern = Kit.deco(model, { Name = "TopLight", Size = Vector3.new(1.6, 2, 1.6), CFrame = CFrame.new(base + Vector3.new(0, height + 1, 0)), Color = COLORS.Warm, Material = Enum.Material.Neon, CastShadow = false })
	Kit.light(lantern, COLORS.WarmLight, 22, 1.4)
	local start = guyAngle or 0
	for _, angle in { start, start + 120, start + 240 } do
		local rad = math.rad(angle)
		local reach = math.min(height * 0.55, 40)
		local anchor = base + Vector3.new(math.cos(rad) * reach, 0, math.sin(rad) * reach)
		anchor = Vector3.new(anchor.X, Kit.heightAt(anchor.X, anchor.Z) + 0.2, anchor.Z)
		Kit.beam(model, base + Vector3.new(0, height * 0.75, 0), anchor, 0.15, rgb(110, 94, 70), Enum.Material.Fabric)
		Kit.part(model, { Name = "GuyAnchor", Size = Vector3.new(1.4, 1, 1.4), CFrame = CFrame.new(anchor + Vector3.new(0, 0.3, 0)), Color = COLORS.Stone, Material = Enum.Material.Cobblestone })
	end
	return model
end

-- A rune-cut standing stone at `base` (a ground point), its carved face towards `yaw`'s -Z, the runes
-- glowing faintly.
function Kit.runeStone(parent: Instance, base: Vector3, yaw: number, scale: number?): Model
	local s = scale or 1
	local model = Kit.model("RuneStone", parent)
	local stone = CFrame.new(base) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 2.1 * s, 0) * CFrame.Angles(math.rad(3), 0, math.rad(-4))
	Kit.part(model, { Name = "Stone", Size = Vector3.new(1.8, 4.8, 1.2) * s, CFrame = stone, Color = Kit.weather(rgb(86, 88, 92), base, 0.12), Material = Enum.Material.Slate })
	Kit.deco(model, { Name = "Rune", Size = Vector3.new(0.3, 2.8, 0.06) * s, CFrame = stone * CFrame.new(0, 0.3 * s, -0.62 * s), Color = COLORS.Rune, Material = Enum.Material.Neon, CastShadow = false })
	return model
end

-- A banner of `color` on a timber pole at `base`, the cloth facing `yaw`'s -Z, with a gold device on it.
function Kit.banner(parent: Instance, base: Vector3, yaw: number, color: Color3, height: number?): Model
	local h = height or 12
	local model = Kit.model("Banner", parent)
	local cf = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	Kit.part(model, { Name = "Pole", Size = Vector3.new(0.5, h, 0.5), CFrame = cf * CFrame.new(0, h / 2 - 0.4, 0), Color = Kit.weather(COLORS.TimberDark, base, 0.12), Material = Enum.Material.Wood })
	Kit.deco(model, { Name = "Crossbar", Size = Vector3.new(3.6, 0.25, 0.25), CFrame = cf * CFrame.new(0, h - 0.8, -0.35), Color = rgb(150, 120, 60), Material = Enum.Material.Metal })
	Kit.deco(model, { Name = "Cloth", Size = Vector3.new(3, 6, 0.12), CFrame = cf * CFrame.new(0, h - 4, -0.42), Color = Kit.weather(color, base, 0.08), Material = Enum.Material.Fabric })
	Kit.deco(model, { Name = "Device", Size = Vector3.new(1.1, 1.1, 0.06), CFrame = cf * CFrame.new(0, h - 3.6, -0.5) * CFrame.Angles(0, 0, math.rad(45)), Color = rgb(176, 140, 64), Material = Enum.Material.Fabric })
	return model
end

local BANNER_COLORS = { rgb(118, 36, 32), rgb(44, 52, 92), rgb(52, 74, 46), rgb(128, 96, 40) }

-- Dresses a site's circle (docs/FANTASY.md): two rune stones near the wardfire and two banners near the
-- edge of the light, each on clear standable ground and at least 6 studs from the points in `avoid` (the
-- pustules, notes, supply spots and spawns sampled before). Call it after the samplers.
function Kit.dressSite(parent: Instance, site: Site, index: number, avoid: { Vector3 }): Model
	local model = Kit.model("SiteDressing", parent)
	local beacon = site.Beacon.Position
	local function farFrom(p: Vector3): boolean
		for _, q in avoid do
			if Vector3.new(p.X - q.X, 0, p.Z - q.Z).Magnitude < 6 then
				return false
			end
		end
		return true
	end
	local specs = { { 0.25, 0.34, "Stone" }, { 0.5, 0.86, "Banner" }, { 0.75, 0.34, "Stone" }, { 0, 0.86, "Banner" } }
	for k, spec in specs do
		for attempt = 0, 9 do
			local angle = (spec[1] + index * 0.13) * math.pi * 2 + (if attempt % 2 == 0 then 1 else -1) * math.floor((attempt + 1) / 2) * 0.22
			local r = site.Radius * spec[2]
			local x, z = beacon.X + math.cos(angle) * r, beacon.Z + math.sin(angle) * r
			local box = if spec[3] == "Stone" then Vector3.new(3, 5.4, 3) else Vector3.new(4, 12, 4)
			local p = Kit.standAt(x, z, box, 0.9)
			if p and math.abs(p.Y - beacon.Y) < 4 and farFrom(p) then
				local yaw = math.atan2(p.X - beacon.X, p.Z - beacon.Z)
				if spec[3] == "Stone" then
					Kit.runeStone(model, p, yaw)
				else
					Kit.banner(model, p, yaw, BANNER_COLORS[(index + k) % #BANNER_COLORS + 1])
				end
				break
			end
		end
	end
	return model
end

-- Dresses every site of a built map, keeping clear of everything the samplers placed: supply spots, player
-- spawns, notes, pustules, the evac's radio and landing zone. Call it last, before Kit.cleanup.
function Kit.dressSites(parent: Instance, sites: { Site }, supply: { CFrame }, playerSpawns: { CFrame }, notes: { { CFrame: CFrame } }, evac: Evac?)
	local keep: { Vector3 } = {}
	if evac then
		table.insert(keep, evac.Radio.Position)
		table.insert(keep, evac.LandingZone)
	end
	for _, list in { supply, playerSpawns } do
		for _, cf in list do
			table.insert(keep, cf.Position)
		end
	end
	for _, n in notes do
		table.insert(keep, n.CFrame.Position)
	end
	for _, site in sites do
		for _, p in site.Pustules or {} do
			table.insert(keep, p)
		end
	end
	local folder = Kit.folder("SiteDressing", parent)
	for index, site in sites do
		Kit.dressSite(folder, site, index, keep)
	end
end

---------------------------------------------------------------------------------------------------
-- Buildings

export type BuildingOptions = {
	Color: Color3?,
	Material: Enum.Material?,
	Roof: string?, -- "Gable", "Flat", "Shed"
	RoofColor: Color3?,
	Floors: number?,
	FloorHeight: number?,
	LitChance: number?,
	Faces: { string }?, -- which faces get windows: "Front", "Back", "Left", "Right"
	Door: boolean?,
	Rng: Random?,
	WindowColor: Color3?,
	Trim: Color3?,
	Name: string?,
	RoofMaterial: Enum.Material?, -- default: clay tiles or shingles by the roof's colour (gable), metal (shed), bitumen (flat)
}

-- A solid building with its footprint `size` (X wide, Z deep) centred on `cf` (the ground point,
-- front facing the CFrame's -Z). The body goes 4 studs below `cf` so it sits on sloping ground.
function Kit.building(parent: Instance, cf: CFrame, size: Vector2, options: BuildingOptions?): Model
	local opts = options or {}
	local rng = opts.Rng or Random.new(1)
	local floors = opts.Floors or 2
	local floorHeight = opts.FloorHeight or 10
	local height = floors * floorHeight + 2
	local model = Kit.model(opts.Name or "Building", parent)
	local at = cf.Position
	local color = Kit.weather(opts.Color or COLORS.Plaster, at, 0.07)
	local material = opts.Material or Kit.facade(color)
	local w, d = size.X, size.Y
	Kit.part(model, { Name = "Body", Size = Vector3.new(w, height + 4, d), CFrame = cf * CFrame.new(0, height / 2 - 2, 0), Color = color, Material = material })
	-- A darker, grimier base course where rain splashes the wall.
	Kit.deco(model, { Name = "Plinth", Size = Vector3.new(w + 0.4, 2.2, d + 0.4), CFrame = cf * CFrame.new(0, 0.6, 0), Color = color:Lerp(GRIME, 0.5), Material = Enum.Material.Cobblestone })
	local roof = opts.Roof or "Gable"
	-- Roofs are dark, so they need a larger share of variation to show it (moss, soot, newer patches).
	local roofColor = Kit.weather(opts.RoofColor or COLORS.RoofTile, at + Vector3.new(0, 40, 0), 0.16)
	if roof == "Gable" then
		local rise = math.min(w, d) * 0.32
		-- Ridge along the longer side.
		local along = if w >= d then CFrame.new() else CFrame.Angles(0, math.rad(90), 0)
		local rw, rd = if w >= d then w + 1 else d + 1, if w >= d then d + 1.4 else w + 1.4
		local top = cf * CFrame.new(0, height, 0) * along
		local covering = opts.RoofMaterial or roofCovering(roofColor)
		Kit.wedge(model, { Name = "Roof", Size = Vector3.new(rw, rise, rd / 2), CFrame = top * CFrame.new(0, rise / 2, -rd / 4), Color = roofColor, Material = covering })
		-- The other slope weathers a shade differently (sun and rain fall on one side more).
		Kit.wedge(model, { Name = "Roof", Size = Vector3.new(rw, rise, rd / 2), CFrame = top * CFrame.new(0, rise / 2, rd / 4) * CFrame.Angles(0, math.rad(180), 0), Color = roofColor:Lerp(GRIME, 0.12), Material = covering })
		if rng:NextNumber() < 0.6 then
			Kit.deco(model, { Name = "Chimney", Size = Vector3.new(2, rise + 3, 2), CFrame = top * CFrame.new(rw * rng:NextNumber(-0.35, 0.35), (rise + 3) / 2, rd * 0.12), Color = Kit.weather(COLORS.BrickDark, at, 0.1), Material = Enum.Material.Brick })
		end
	elseif roof == "Shed" then
		local rise = d * 0.18
		local sheet = opts.RoofMaterial or (if hash(at.Z, at.X, 1.7) < 0.4 then Enum.Material.WoodPlanks else Enum.Material.RoofShingles)
		Kit.wedge(model, { Name = "Roof", Size = Vector3.new(w + 1, rise, d + 1), CFrame = cf * CFrame.new(0, height + rise / 2, 0) * CFrame.Angles(0, math.rad(180), 0), Color = roofColor, Material = sheet })
	else
		Kit.deco(model, { Name = "Parapet", Size = Vector3.new(w + 0.6, 1.4, d + 0.6), CFrame = cf * CFrame.new(0, height + 0.3, 0), Color = color:Lerp(GRIME, 0.3), Material = material })
		-- The flat roof (slate flags) sits a little above the parapet's top so the two faces never z-fight.
		Kit.deco(model, { Name = "RoofTop", Size = Vector3.new(w - 1, 0.4, d - 1), CFrame = cf * CFrame.new(0, height + 0.88, 0), Color = roofColor, Material = opts.RoofMaterial or Enum.Material.Slate })
	end
	-- Windows: dark glass (some with a curtain or blind behind), a few lit warm.
	local litChance = opts.LitChance or 0.08
	local faces = opts.Faces or { "Front" }
	local windowColor = opts.WindowColor or COLORS.Window
	for _, face in faces do
		local faceCf, faceWidth
		if face == "Front" then
			faceCf, faceWidth = cf * CFrame.new(0, 0, -d / 2), w
		elseif face == "Back" then
			faceCf, faceWidth = cf * CFrame.new(0, 0, d / 2) * CFrame.Angles(0, math.rad(180), 0), w
		elseif face == "Left" then
			faceCf, faceWidth = cf * CFrame.new(-w / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), d
		else
			faceCf, faceWidth = cf * CFrame.new(w / 2, 0, 0) * CFrame.Angles(0, math.rad(-90), 0), d
		end
		local cols = math.max(1, math.floor((faceWidth - 3) / 7))
		local spacing = (faceWidth - 2) / cols
		for floor = 1, floors do
			for c = 1, cols do
				local x = -faceWidth / 2 + 1 + (c - 0.5) * spacing
				local y = (floor - 1) * floorHeight + floorHeight * 0.55 + 1
				if face == "Front" and floor == 1 and opts.Door ~= false and c == math.ceil(cols / 2) then
					Kit.deco(model, { Name = "Door", Size = Vector3.new(4, 7.5, 0.3), CFrame = faceCf * CFrame.new(x, 3.75, -0.1), Color = Kit.weather(COLORS.TimberDark, at + Vector3.new(x, 0, 0), 0.15), Material = Enum.Material.Wood })
				else
					local lit = rng:NextNumber() < litChance
					local spot = (faceCf * CFrame.new(x, y, 0)).Position
					local shade = hash(spot.X, spot.Y, spot.Z)
					Kit.deco(model, {
						Name = if lit then "LitWindow" else "Window",
						Size = Vector3.new(3, 4.4, 0.3),
						CFrame = faceCf * CFrame.new(x, y, -0.1),
						Color = if lit then windowColor:Lerp(rgb(0, 0, 0), 0.08 + shade * 0.22) else COLORS.Glass:Lerp(rgb(52, 46, 40), shade * shade * 0.6),
						Material = if lit then Enum.Material.Neon else Enum.Material.Glass,
						Transparency = if lit then 0.2 else 0,
						Reflectance = if lit then 0 else 0.12,
					})
				end
			end
		end
	end
	if opts.Trim then
		Kit.deco(model, { Name = "Cornice", Size = Vector3.new(w + 0.8, 0.8, d + 0.8), CFrame = cf * CFrame.new(0, height - 0.4, 0), Color = Kit.weather(opts.Trim, at, 0.05), Material = Enum.Material.Limestone })
	end
	Kit.claim(cf, w, d)
	return model
end

-- An open-fronted timber shed (a plank roof on a back wall and posts), its open side facing -Z.
function Kit.shed(parent: Instance, cf: CFrame, size: Vector3, color: Color3?, roofColor: Color3?): Model
	local model = Kit.model("Shed", parent)
	local c = Kit.weather((color or COLORS.Timber):Lerp(COLORS.Timber, 0.6), cf.Position, 0.1)
	local w, h, d = size.X, size.Y, size.Z
	Kit.part(model, { Name = "BackWall", Size = Vector3.new(w, h + 2, 0.6), CFrame = cf * CFrame.new(0, h / 2 - 1, d / 2), Color = c, Material = Enum.Material.WoodPlanks })
	for _, s in { -1, 1 } do
		Kit.part(model, { Name = "SideWall", Size = Vector3.new(0.6, h + 2, d), CFrame = cf * CFrame.new(s * w / 2, h / 2 - 1, 0), Color = c, Material = Enum.Material.WoodPlanks })
	end
	Kit.part(model, { Name = "Roof", Size = Vector3.new(w + 1.2, 0.5, d + 1.6), CFrame = cf * CFrame.new(0, h + 0.2, -0.2) * CFrame.Angles(math.rad(-4), 0, 0), Color = Kit.weather((roofColor or COLORS.Roof):Lerp(rgb(70, 56, 44), 0.5), cf.Position + Vector3.new(0, 20, 0), 0.1), Material = Enum.Material.RoofShingles })
	for i = 0, math.floor(w / 14) do
		local x = -w / 2 + 0.4 + i * ((w - 0.8) / math.max(1, math.floor(w / 14)))
		Kit.part(model, { Name = "Post", Size = Vector3.new(0.6, h, 0.6), CFrame = cf * CFrame.new(x, h / 2, -d / 2 + 0.4), Color = COLORS.TimberDark, Material = Enum.Material.Wood })
	end
	Kit.claim(cf, w, d)
	return model
end

-- Terraced buildings along both sides of a street (a polyline of ground points), skipping anything
-- that would sit on a road, a clear area or another building. Every few lots a lane is left open so the
-- yards behind stay reachable.
export type RowOptions = {
	Setback: number?, -- from the street's centre line to the building fronts
	Depth: { number }?, -- min, max
	Width: { number }?,
	Floors: { number }?,
	Colors: { Color3 }?,
	Materials: { Enum.Material }?,
	Roofs: { string }?,
	RoofColors: { Color3 }?,
	LitChance: number?,
	LaneEvery: number?,
	LaneWidth: number?,
	Sides: { number }?,
	Faces: { string }?,
	Trim: Color3?,
}

function Kit.rowsAlong(parent: Instance, points: { Vector3 }, rng: Random, options: RowOptions?)
	local opts = options or {}
	local setback = opts.Setback or 14
	local depthRange = opts.Depth or { 16, 22 }
	local widthRange = opts.Width or { 14, 22 }
	local floorRange = opts.Floors or { 2, 3 }
	local colors = opts.Colors or { COLORS.Plaster, COLORS.Brick, rgb(122, 112, 98), rgb(96, 100, 104) }
	local materials = opts.Materials or { Enum.Material.Concrete, Enum.Material.Brick }
	local roofs = opts.Roofs or { "Gable", "Gable", "Flat" }
	local roofColors = opts.RoofColors or { COLORS.RoofTile, COLORS.Roof, rgb(70, 62, 58) }
	local laneEvery = opts.LaneEvery or 4
	local laneWidth = opts.LaneWidth or 10
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local length = flat.Magnitude
		if length < 8 then
			continue
		end
		local dir = flat.Unit
		local normal = Vector3.new(-dir.Z, 0, dir.X)
		for _, side in opts.Sides or { -1, 1 } do
			local along = 2
			local lots = 0
			while along < length - 6 do
				local width = rng:NextNumber(widthRange[1], widthRange[2])
				local depth = rng:NextNumber(depthRange[1], depthRange[2])
				if along + width > length then
					break
				end
				local centre = a + dir * (along + width / 2) + normal * side * (setback + depth / 2)
				local y = math.min(
					Kit.heightAt(centre.X, centre.Z),
					Kit.heightAt(centre.X + dir.X * width / 2, centre.Z + dir.Z * width / 2),
					Kit.heightAt(centre.X - dir.X * width / 2, centre.Z - dir.Z * width / 2)
				)
				-- The front (-Z of the CFrame) faces the street.
				local cf = CFrame.lookAt(Vector3.new(centre.X, y, centre.Z), Vector3.new(centre.X, y, centre.Z) - normal * side)
				if Kit.footprintFree(cf, width, depth, 0.6) then
					-- Draw colour then material (the draws keep the layout's random sequence); the material
					-- follows the colour: brick, painted brick, render or concrete.
					local color = colors[rng:NextInteger(1, #colors)]
					local drawn = materials[rng:NextInteger(1, #materials)]
					Kit.building(parent, cf, Vector2.new(width, depth), {
						Color = color,
						Material = Kit.facade(color, drawn),
						Roof = roofs[rng:NextInteger(1, #roofs)],
						RoofColor = roofColors[rng:NextInteger(1, #roofColors)],
						Floors = rng:NextInteger(floorRange[1], floorRange[2]),
						LitChance = opts.LitChance,
						Faces = opts.Faces,
						Rng = rng,
						Trim = opts.Trim,
					})
					lots += 1
					along += width
					if lots % laneEvery == 0 then
						along += laneWidth
					end
				else
					along += 4
				end
			end
		end
	end
end

-- Fills the free land in a rectangle with back-lot buildings (sheds, warehouses, houses) on a loose
-- grid, each kept `gap` studs from its neighbours so the alleys between them stay walkable.
export type LotOptions = {
	Step: number?,
	Size: { number }?, -- min, max footprint side
	Floors: { number }?,
	Gap: number?,
	Chance: number?,
	Colors: { Color3 }?,
	Materials: { Enum.Material }?,
	Roofs: { string }?,
	RoofColors: { Color3 }?,
	LitChance: number?,
	Yaw: number?,
}

function Kit.fillLots(parent: Instance, min: Vector2, max: Vector2, rng: Random, options: LotOptions?)
	local opts = options or {}
	local step = opts.Step or 34
	local sizeRange = opts.Size or { 16, 30 }
	local floorRange = opts.Floors or { 1, 3 }
	local gap = opts.Gap or 5
	local colors = opts.Colors or { COLORS.Plaster, COLORS.Brick, rgb(110, 104, 96), rgb(90, 96, 100) }
	local materials = opts.Materials or { Enum.Material.Concrete, Enum.Material.Brick }
	local roofs = opts.Roofs or { "Gable", "Flat", "Shed" }
	local roofColors = opts.RoofColors or { COLORS.RoofTile, COLORS.Roof, rgb(70, 62, 58) }
	local yaw = opts.Yaw or 0
	local x = min.X + step / 2
	while x < max.X do
		local z = min.Y + step / 2
		while z < max.Y do
			if rng:NextNumber() < (opts.Chance or 0.85) then
				local w = rng:NextNumber(sizeRange[1], sizeRange[2])
				local d = rng:NextNumber(sizeRange[1], sizeRange[2])
				local px, pz = x + rng:NextNumber(-4, 4), z + rng:NextNumber(-4, 4)
				local turn = if rng:NextNumber() < 0.5 then 0 else math.pi / 2
				local y = math.min(Kit.heightAt(px - w / 2, pz - d / 2), Kit.heightAt(px + w / 2, pz + d / 2), Kit.heightAt(px, pz))
				local cf = CFrame.new(px, y, pz) * CFrame.Angles(0, yaw + turn, 0)
				if Kit.footprintFree(cf, w, d, gap) then
					local color = colors[rng:NextInteger(1, #colors)]
					local drawn = materials[rng:NextInteger(1, #materials)]
					Kit.building(parent, cf, Vector2.new(w, d), {
						Color = color,
						Material = Kit.facade(color, drawn),
						Roof = roofs[rng:NextInteger(1, #roofs)],
						RoofColor = roofColors[rng:NextInteger(1, #roofColors)],
						Floors = rng:NextInteger(floorRange[1], floorRange[2]),
						LitChance = opts.LitChance or 0.05,
						Faces = { "Front" },
						Rng = rng,
					})
				end
			end
			z += step
		end
		x += step
	end
end

-- Invisible walls along the edge of the play area (they don't stop bullets).
function Kit.boundary(parent: Instance, a: Vector3, b: Vector3, height: number?)
	local h = height or 60
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local mid = (a + b) / 2
	Kit.part(parent, {
		Name = "Boundary",
		Size = Vector3.new(2, h, flat.Magnitude + 2),
		CFrame = CFrame.lookAt(Vector3.new(mid.X, mid.Y + h / 2 - 6, mid.Z), Vector3.new(b.X, mid.Y + h / 2 - 6, b.Z)),
		Transparency = 1,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
end

return Kit
