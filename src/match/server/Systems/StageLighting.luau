-- Lighting presets, transitions and weather for the campaign maps. Each campaign has a dusk preset
-- (Start, Act I) and a night preset (End, Act VI and the evac); the run blends between them act by act.
-- Weather (rain, snow, drifting spores) is a set of particle emitters over the map; setWeather scales it
-- and storm() gives the look of the Act II weather threat (rising tide, whiteout, spore drift).
--
-- The look is built for Future lighting (Lighting.Technology = Future in the project file; the engine's
-- LightingStyle Realistic with lighting quality first) and the 2022 materials (MaterialService
-- .Use2022Materials in the project file): the environment's diffuse light and reflections at full
-- strength so the physically based materials read, flat ambient kept low (darker at night) so the lamps
-- and the moon shape the scene, the exposure carrying the overall level, mild desaturation and contrast
-- with a tint per campaign, a bloom that only catches the lamps, and a slight depth of field far away.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local StageLighting = {}

export type Preset = {
	ClockTime: number,
	Brightness: number,
	ExposureCompensation: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
	ShadowSoftness: number,
	Atmosphere: { Density: number, Offset: number, Color: Color3, Decay: Color3, Glare: number, Haze: number },
	ColorCorrection: { TintColor: Color3, Contrast: number, Saturation: number, Brightness: number },
	Bloom: { Intensity: number, Size: number, Threshold: number },
	SunRays: { Intensity: number, Spread: number },
	Clouds: { Cover: number, Density: number, Color: Color3 },
	Sky: { StarCount: number, MoonAngularSize: number, SunAngularSize: number, CelestialBodiesShown: boolean },
	DepthOfField: { FarIntensity: number, FocusDistance: number, InFocusRadius: number, NearIntensity: number },
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

StageLighting.Presets = {
	-- Low Tide: a wet harbour under a low, unbroken overcast. Grey-blue rain haze that swallows the far
	-- side of the harbour, soft shadows, no stars; sodium lamps and wet reflections do the work.
	LowTideDusk = {
		ClockTime = 18.6,
		Brightness = 1.5,
		ExposureCompensation = 0.15,
		Ambient = rgb(40, 44, 52),
		OutdoorAmbient = rgb(84, 90, 104),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.65,
		Atmosphere = { Density = 0.38, Offset = 0.18, Color = rgb(122, 132, 148), Decay = rgb(82, 86, 102), Glare = 0.05, Haze = 2.6 },
		ColorCorrection = { TintColor = rgb(232, 238, 248), Contrast = 0.08, Saturation = -0.18, Brightness = 0 },
		Bloom = { Intensity = 0.32, Size = 22, Threshold = 1.5 },
		SunRays = { Intensity = 0.03, Spread = 0.45 },
		Clouds = { Cover = 0.9, Density = 0.72, Color = rgb(102, 108, 122) },
		Sky = { StarCount = 0, MoonAngularSize = 9, SunAngularSize = 14, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.06, FocusDistance = 120, InFocusRadius = 170, NearIntensity = 0 },
	} :: Preset,
	LowTideNight = {
		ClockTime = 22.3,
		Brightness = 1,
		ExposureCompensation = 0.35,
		Ambient = rgb(20, 24, 32),
		OutdoorAmbient = rgb(46, 52, 66),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.65,
		Atmosphere = { Density = 0.42, Offset = 0.2, Color = rgb(56, 66, 82), Decay = rgb(24, 30, 42), Glare = 0, Haze = 2.8 },
		ColorCorrection = { TintColor = rgb(214, 224, 244), Contrast = 0.12, Saturation = -0.22, Brightness = 0.01 },
		Bloom = { Intensity = 0.4, Size = 22, Threshold = 1.3 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		Clouds = { Cover = 0.93, Density = 0.78, Color = rgb(42, 48, 60) },
		Sky = { StarCount = 0, MoonAngularSize = 9, SunAngularSize = 14, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.08, FocusDistance = 100, InFocusRadius = 150, NearIntensity = 0 },
	} :: Preset,
	-- Cold Iron: thin, clear alpine air. The last sun on the snow with a violet sky away from it, crisp
	-- shadows; then a moonlit night with a high, broken cloud deck and a lot of stars.
	ColdIronDusk = {
		ClockTime = 18.1,
		Brightness = 2.2,
		ExposureCompensation = -0.05,
		Ambient = rgb(50, 58, 78),
		OutdoorAmbient = rgb(100, 112, 142),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.25,
		Atmosphere = { Density = 0.3, Offset = 0.12, Color = rgb(178, 190, 216), Decay = rgb(112, 106, 140), Glare = 0.45, Haze = 1.3 },
		ColorCorrection = { TintColor = rgb(234, 240, 255), Contrast = 0.1, Saturation = -0.08, Brightness = 0 },
		Bloom = { Intensity = 0.3, Size = 22, Threshold = 1.6 },
		SunRays = { Intensity = 0.12, Spread = 0.7 },
		Clouds = { Cover = 0.55, Density = 0.4, Color = rgb(196, 204, 228) },
		Sky = { StarCount = 2500, MoonAngularSize = 13, SunAngularSize = 16, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.04, FocusDistance = 160, InFocusRadius = 220, NearIntensity = 0 },
	} :: Preset,
	ColdIronNight = {
		ClockTime = 22.8,
		Brightness = 1.5,
		ExposureCompensation = 0.15,
		Ambient = rgb(26, 32, 48),
		OutdoorAmbient = rgb(56, 68, 96),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.3,
		Atmosphere = { Density = 0.36, Offset = 0.15, Color = rgb(82, 98, 132), Decay = rgb(28, 38, 64), Glare = 0.05, Haze = 1.6 },
		ColorCorrection = { TintColor = rgb(208, 222, 255), Contrast = 0.12, Saturation = -0.15, Brightness = 0.01 },
		Bloom = { Intensity = 0.38, Size = 22, Threshold = 1.4 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		Clouds = { Cover = 0.5, Density = 0.4, Color = rgb(60, 72, 98) },
		Sky = { StarCount = 5000, MoonAngularSize = 13, SunAngularSize = 16, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.05, FocusDistance = 140, InFocusRadius = 200, NearIntensity = 0 },
	} :: Preset,
	-- Green Silence: heavy, humid air. A low yellow-green haze close to the ground, sun shafts through it
	-- at dusk; a dark green night with a veiled sky and work lights and lanterns.
	GreenSilenceDusk = {
		ClockTime = 18.4,
		Brightness = 1.9,
		ExposureCompensation = 0.1,
		Ambient = rgb(44, 48, 38),
		OutdoorAmbient = rgb(92, 100, 80),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.45,
		Atmosphere = { Density = 0.42, Offset = 0.08, Color = rgb(146, 156, 118), Decay = rgb(88, 98, 62), Glare = 0.25, Haze = 2.6 },
		ColorCorrection = { TintColor = rgb(242, 246, 226), Contrast = 0.08, Saturation = -0.06, Brightness = 0 },
		Bloom = { Intensity = 0.32, Size = 22, Threshold = 1.5 },
		SunRays = { Intensity = 0.08, Spread = 0.75 },
		Clouds = { Cover = 0.72, Density = 0.55, Color = rgb(150, 152, 128) },
		Sky = { StarCount = 600, MoonAngularSize = 10, SunAngularSize = 18, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.07, FocusDistance = 100, InFocusRadius = 140, NearIntensity = 0 },
	} :: Preset,
	GreenSilenceNight = {
		ClockTime = 22.2,
		Brightness = 1,
		ExposureCompensation = 0.35,
		Ambient = rgb(20, 28, 24),
		OutdoorAmbient = rgb(42, 56, 50),
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.5,
		Atmosphere = { Density = 0.46, Offset = 0.1, Color = rgb(56, 74, 62), Decay = rgb(20, 32, 26), Glare = 0, Haze = 2.8 },
		ColorCorrection = { TintColor = rgb(214, 234, 220), Contrast = 0.12, Saturation = -0.12, Brightness = 0.01 },
		Bloom = { Intensity = 0.4, Size = 22, Threshold = 1.3 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		Clouds = { Cover = 0.82, Density = 0.62, Color = rgb(44, 54, 48) },
		Sky = { StarCount = 1500, MoonAngularSize = 10, SunAngularSize = 18, CelestialBodiesShown = true },
		DepthOfField = { FarIntensity = 0.09, FocusDistance = 90, InFocusRadius = 130, NearIntensity = 0 },
	} :: Preset,
}

local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- A preset between `a` and `b` (t = 0 → a, 1 → b).
function StageLighting.blend(a: Preset, b: Preset, t: number): Preset
	local function mix(x: any, y: any): any
		if typeof(x) == "number" then
			return lerpNumber(x, y, t)
		elseif typeof(x) == "Color3" then
			return x:Lerp(y, t)
		elseif typeof(x) == "table" then
			local out = {}
			for key, value in x do
				out[key] = mix(value, y[key])
			end
			return out
		end
		return if t < 0.5 then x else y
	end
	return mix(a, b)
end

local function effect(className: string): any
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local created = Instance.new(className)
	created.Parent = Lighting
	return created
end

local styleSet = false

function StageLighting.apply(preset: Preset)
	if not styleSet then
		styleSet = true
		-- The engine's names for Future lighting (Lighting.Technology is deprecated and locked to scripts):
		-- realistic lighting, quality first.
		pcall(function()
			local lighting = Lighting :: any
			lighting.LightingStyle = (Enum :: any).LightingStyle.Realistic
			lighting.PrioritizeLightingQuality = true
		end)
	end
	Lighting.ClockTime = preset.ClockTime
	Lighting.Brightness = preset.Brightness
	Lighting.ExposureCompensation = preset.ExposureCompensation
	Lighting.Ambient = preset.Ambient
	Lighting.OutdoorAmbient = preset.OutdoorAmbient
	Lighting.EnvironmentDiffuseScale = preset.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = preset.EnvironmentSpecularScale
	Lighting.ShadowSoftness = preset.ShadowSoftness
	Lighting.GlobalShadows = true
	local atmosphere = effect("Atmosphere")
	for key, value in preset.Atmosphere do
		atmosphere[key] = value
	end
	local correction = effect("ColorCorrectionEffect")
	for key, value in preset.ColorCorrection do
		correction[key] = value
	end
	local bloom = effect("BloomEffect")
	for key, value in preset.Bloom do
		bloom[key] = value
	end
	local rays = effect("SunRaysEffect")
	for key, value in preset.SunRays do
		rays[key] = value
	end
	if preset.DepthOfField then
		local depth = effect("DepthOfFieldEffect")
		for key, value in preset.DepthOfField do
			depth[key] = value
		end
	end
	if preset.Sky then
		-- The default sky textures (the engine darkens and tints them with the time of day and the
		-- atmosphere); the preset sets the stars and the size of the sun and moon.
		local sky = effect("Sky")
		sky.StarCount = math.floor(preset.Sky.StarCount + 0.5)
		sky.MoonAngularSize = preset.Sky.MoonAngularSize
		sky.SunAngularSize = preset.Sky.SunAngularSize
		sky.CelestialBodiesShown = preset.Sky.CelestialBodiesShown
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Parent = workspace.Terrain
	end
	clouds.Cover = preset.Clouds.Cover
	clouds.Density = preset.Clouds.Density
	clouds.Color = preset.Clouds.Color
end

-- Thick rolling fog.
function StageLighting.foggy(preset: Preset): Preset
	local out = StageLighting.blend(preset, preset, 0)
	out.Atmosphere.Density = math.min(0.75, preset.Atmosphere.Density + 0.28)
	out.Atmosphere.Haze = preset.Atmosphere.Haze + 1.8
	out.Atmosphere.Offset = 0.05
	return out
end

-- The Act II weather threat's look: "Rain" (rising tide: a downpour), "Snow" (whiteout) or "Spores"
-- (spore drift: a sickly green haze).
function StageLighting.storm(preset: Preset, kind: string): Preset
	local out = StageLighting.blend(preset, preset, 0)
	if kind == "Snow" then
		out.Atmosphere.Density = math.min(0.78, preset.Atmosphere.Density + 0.3)
		out.Atmosphere.Color = rgb(196, 206, 224)
		out.Atmosphere.Decay = rgb(150, 160, 186)
		out.Atmosphere.Haze = preset.Atmosphere.Haze + 2.2
		out.Atmosphere.Offset = 0.02
		out.OutdoorAmbient = preset.OutdoorAmbient:Lerp(rgb(150, 160, 180), 0.4)
		out.Sky.StarCount = 0
		out.DepthOfField.FarIntensity = preset.DepthOfField.FarIntensity + 0.08
		out.DepthOfField.InFocusRadius = preset.DepthOfField.InFocusRadius * 0.6
	elseif kind == "Spores" then
		out.Atmosphere.Density = math.min(0.72, preset.Atmosphere.Density + 0.2)
		out.Atmosphere.Color = rgb(118, 142, 84)
		out.Atmosphere.Decay = rgb(60, 80, 40)
		out.Atmosphere.Haze = preset.Atmosphere.Haze + 1.6
		out.ColorCorrection.TintColor = preset.ColorCorrection.TintColor:Lerp(rgb(220, 240, 180), 0.5)
		out.DepthOfField.FarIntensity = preset.DepthOfField.FarIntensity + 0.06
	else
		out.Atmosphere.Density = math.min(0.7, preset.Atmosphere.Density + 0.14)
		out.Atmosphere.Haze = preset.Atmosphere.Haze + 1
		out.Brightness = preset.Brightness * 0.85
		out.Clouds.Cover = 1
		out.Clouds.Density = math.min(1, preset.Clouds.Density + 0.15)
		out.Sky.StarCount = 0
		out.DepthOfField.FarIntensity = preset.DepthOfField.FarIntensity + 0.05
	end
	return out
end

-- Power failure (Act III): near-black ambient, only flashlights and fires light the way.
function StageLighting.blackout(preset: Preset): Preset
	local out = StageLighting.blend(preset, preset, 0)
	out.Brightness = 0.25
	out.ExposureCompensation = preset.ExposureCompensation - 0.2
	out.Ambient = Color3.fromRGB(10, 12, 18)
	out.OutdoorAmbient = Color3.fromRGB(20, 24, 34)
	out.Atmosphere.Density = math.min(0.7, preset.Atmosphere.Density + 0.12)
	out.Atmosphere.Color = Color3.fromRGB(36, 44, 58)
	out.Atmosphere.Decay = Color3.fromRGB(10, 14, 22)
	out.ColorCorrection.Saturation = -0.28
	out.ColorCorrection.Contrast = preset.ColorCorrection.Contrast + 0.08
	-- The few lights left (flashlights, fires, the dimmed beacon) bloom a little more, without glare.
	out.Bloom.Intensity = 0.5
	out.Bloom.Threshold = 1.1
	out.SunRays.Intensity = 0
	return out
end

local tweenToken = 0

-- Blends smoothly from `from` to `to` over `seconds`.
function StageLighting.tween(from: Preset, to: Preset, seconds: number)
	tweenToken += 1
	local token = tweenToken
	local started = os.clock()
	local lastStep = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if token ~= tweenToken then
			connection:Disconnect()
			return
		end
		-- Every property set here is sent to every client, so step about 10 times a second.
		local clock = os.clock()
		local t = math.clamp((clock - started) / seconds, 0, 1)
		if t < 1 and clock - lastStep < 0.1 then
			return
		end
		lastStep = clock
		StageLighting.apply(StageLighting.blend(from, to, t))
		if t >= 1 then
			connection:Disconnect()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Weather: invisible emitter slabs over the map. Areas are squares (centre, half-width); the slab
-- floats `Height` above each area's centre (spores fill a volume near the ground instead).

export type WeatherArea = { Center: Vector3, Half: number, Density: number? }

local weatherEmitters: { ParticleEmitter } = {}
local weatherScale = 1

local function emitterFor(kind: string, area: number, density: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = kind
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.LightInfluence = 1
	-- Rate per 10,000 square studs of area.
	local per = area / 10000
	local rate
	if kind == "Rain" then
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Color = ColorSequence.new(rgb(180, 196, 214))
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.Size = NumberSequence.new(0.07)
		emitter.Squash = NumberSequence.new(-3.6)
		emitter.Transparency = NumberSequence.new(0.5)
		emitter.Lifetime = NumberRange.new(1.1, 1.4)
		emitter.Speed = NumberRange.new(72, 82)
		emitter.Acceleration = Vector3.new(5, 0, 3)
		emitter.LightEmission = 0.05
		rate = 70 * per * density
	elseif kind == "Snow" then
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Color = ColorSequence.new(rgb(240, 246, 255))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.24), NumberSequenceKeypoint.new(1, 0.16) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.85, 0.3), NumberSequenceKeypoint.new(1, 1) })
		emitter.Lifetime = NumberRange.new(7, 9)
		emitter.Speed = NumberRange.new(5, 8)
		emitter.SpreadAngle = Vector2.new(14, 14)
		emitter.RotSpeed = NumberRange.new(-60, 60)
		emitter.Acceleration = Vector3.new(2, 0, 1)
		emitter.LightEmission = 0.25
		rate = 14 * per * density
	else -- Spores
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Color = ColorSequence.new(rgb(206, 224, 140), rgb(170, 200, 120))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.14), NumberSequenceKeypoint.new(0.8, 0.12), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.5) })
		emitter.Lifetime = NumberRange.new(9, 14)
		emitter.Speed = NumberRange.new(0.4, 1.4)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0.4, 0.15, 0.2)
		emitter.LightEmission = 0.8
		emitter.LightInfluence = 0.2
		rate = 9 * per * density
	end
	emitter.Rate = rate
	emitter:SetAttribute("BaseRate", rate)
	return emitter
end

-- Builds the weather emitters under `parent` (the map folder). Kind: "Rain", "Snow" or "Spores".
function StageLighting.weather(parent: Instance, kind: string, areas: { WeatherArea }, height: number?): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Weather"
	folder:SetAttribute("Kind", kind)
	weatherEmitters = {}
	for _, area in areas do
		local side = area.Half * 2
		local slab = Instance.new("Part")
		slab.Name = kind .. "Area"
		slab.Anchored = true
		slab.CanCollide = false
		slab.CanQuery = false
		slab.CanTouch = false
		slab.Transparency = 1
		slab.CastShadow = false
		if kind == "Spores" then
			slab.Size = Vector3.new(side, 26, side)
			slab.CFrame = CFrame.new(area.Center + Vector3.new(0, 12, 0))
		else
			slab.Size = Vector3.new(side, 1, side)
			slab.CFrame = CFrame.new(area.Center + Vector3.new(0, height or 60, 0))
		end
		local emitter = emitterFor(kind, side * side, area.Density or 1)
		emitter.Rate = (emitter:GetAttribute("BaseRate") :: number) * weatherScale
		emitter.Parent = slab
		table.insert(weatherEmitters, emitter)
		slab.Parent = folder
	end
	folder.Parent = parent
	return folder
end

-- Scales the weather (1 = normal; about 2.5 for the Act II storm).
function StageLighting.setWeather(scale: number)
	weatherScale = scale
	for _, emitter in weatherEmitters do
		if emitter.Parent then
			emitter.Rate = ((emitter:GetAttribute("BaseRate") :: number?) or emitter.Rate) * scale
		end
	end
end

return StageLighting
