-- Lighting presets, transitions and weather for the campaign maps. Each campaign has a dusk preset
-- (Start, Act I) and a night preset (End, Act VI and the evac); the run blends between them act by act.
-- Weather (rain, snow, drifting spores) is a set of particle emitters over the map; setWeather scales it
-- and storm() gives the look of the Act II weather threat (rising tide, whiteout, spore drift).
-- Requires Lighting.Technology = Future (set in the project file).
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
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

StageLighting.Presets = {
	-- Low Tide: a wet harbour under low cloud; sodium lamps, rain haze.
	LowTideDusk = {
		ClockTime = 18.75,
		Brightness = 1.6,
		ExposureCompensation = 0.1,
		Ambient = rgb(54, 58, 68),
		OutdoorAmbient = rgb(96, 104, 120),
		EnvironmentDiffuseScale = 0.45,
		EnvironmentSpecularScale = 0.9,
		ShadowSoftness = 0.45,
		Atmosphere = { Density = 0.36, Offset = 0.1, Color = rgb(140, 150, 166), Decay = rgb(72, 80, 100), Glare = 0.08, Haze = 2 },
		ColorCorrection = { TintColor = rgb(234, 238, 250), Contrast = 0.12, Saturation = -0.12, Brightness = 0.01 },
		Bloom = { Intensity = 0.7, Size = 24, Threshold = 1.2 },
		SunRays = { Intensity = 0.03, Spread = 0.5 },
		Clouds = { Cover = 0.9, Density = 0.7, Color = rgb(112, 118, 132) },
	} :: Preset,
	LowTideNight = {
		ClockTime = 22,
		Brightness = 1.2,
		ExposureCompensation = 0.3,
		Ambient = rgb(38, 42, 54),
		OutdoorAmbient = rgb(64, 72, 92),
		EnvironmentDiffuseScale = 0.4,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.45,
		Atmosphere = { Density = 0.42, Offset = 0.14, Color = rgb(74, 88, 108), Decay = rgb(26, 34, 50), Glare = 0, Haze = 2.4 },
		ColorCorrection = { TintColor = rgb(216, 226, 248), Contrast = 0.16, Saturation = -0.16, Brightness = 0.02 },
		Bloom = { Intensity = 1, Size = 30, Threshold = 0.95 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		Clouds = { Cover = 0.95, Density = 0.75, Color = rgb(52, 58, 70) },
	} :: Preset,
	-- Cold Iron: snow under a clearing sky; blue moonlight on white ground.
	ColdIronDusk = {
		ClockTime = 18.2,
		Brightness = 2,
		ExposureCompensation = -0.1,
		Ambient = rgb(66, 74, 96),
		OutdoorAmbient = rgb(118, 130, 162),
		EnvironmentDiffuseScale = 0.6,
		EnvironmentSpecularScale = 0.6,
		ShadowSoftness = 0.3,
		Atmosphere = { Density = 0.34, Offset = 0.08, Color = rgb(182, 194, 222), Decay = rgb(100, 112, 150), Glare = 0.3, Haze = 1.6 },
		ColorCorrection = { TintColor = rgb(230, 238, 255), Contrast = 0.1, Saturation = -0.1, Brightness = 0 },
		Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.3 },
		SunRays = { Intensity = 0.06, Spread = 0.6 },
		Clouds = { Cover = 0.6, Density = 0.45, Color = rgb(190, 198, 226) },
	} :: Preset,
	ColdIronNight = {
		ClockTime = 22.5,
		Brightness = 1.5,
		ExposureCompensation = 0.15,
		Ambient = rgb(40, 50, 72),
		OutdoorAmbient = rgb(74, 90, 126),
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.6,
		ShadowSoftness = 0.35,
		Atmosphere = { Density = 0.4, Offset = 0.12, Color = rgb(94, 116, 156), Decay = rgb(34, 48, 80), Glare = 0.05, Haze = 2 },
		ColorCorrection = { TintColor = rgb(206, 222, 255), Contrast = 0.14, Saturation = -0.12, Brightness = 0.01 },
		Bloom = { Intensity = 0.9, Size = 28, Threshold = 1 },
		SunRays = { Intensity = 0.01, Spread = 0.4 },
		Clouds = { Cover = 0.7, Density = 0.5, Color = rgb(70, 82, 110) },
	} :: Preset,
	-- Green Silence: humid jungle haze; work lights and lanterns.
	GreenSilenceDusk = {
		ClockTime = 18.5,
		Brightness = 1.8,
		ExposureCompensation = 0.05,
		Ambient = rgb(58, 62, 52),
		OutdoorAmbient = rgb(104, 112, 94),
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.6,
		ShadowSoftness = 0.35,
		Atmosphere = { Density = 0.42, Offset = 0.06, Color = rgb(150, 158, 126), Decay = rgb(90, 96, 68), Glare = 0.2, Haze = 2.4 },
		ColorCorrection = { TintColor = rgb(240, 244, 224), Contrast = 0.1, Saturation = -0.04, Brightness = 0 },
		Bloom = { Intensity = 0.7, Size = 24, Threshold = 1.2 },
		SunRays = { Intensity = 0.05, Spread = 0.6 },
		Clouds = { Cover = 0.75, Density = 0.55, Color = rgb(150, 150, 128) },
	} :: Preset,
	GreenSilenceNight = {
		ClockTime = 22,
		Brightness = 1.2,
		ExposureCompensation = 0.3,
		Ambient = rgb(36, 46, 42),
		OutdoorAmbient = rgb(58, 74, 70),
		EnvironmentDiffuseScale = 0.45,
		EnvironmentSpecularScale = 0.6,
		ShadowSoftness = 0.4,
		Atmosphere = { Density = 0.47, Offset = 0.1, Color = rgb(72, 94, 86), Decay = rgb(26, 42, 38), Glare = 0, Haze = 2.6 },
		ColorCorrection = { TintColor = rgb(216, 236, 226), Contrast = 0.15, Saturation = -0.08, Brightness = 0.02 },
		Bloom = { Intensity = 1, Size = 30, Threshold = 0.95 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		Clouds = { Cover = 0.85, Density = 0.65, Color = rgb(50, 60, 56) },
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

function StageLighting.apply(preset: Preset)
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
	elseif kind == "Spores" then
		out.Atmosphere.Density = math.min(0.72, preset.Atmosphere.Density + 0.2)
		out.Atmosphere.Color = rgb(118, 142, 84)
		out.Atmosphere.Decay = rgb(60, 80, 40)
		out.Atmosphere.Haze = preset.Atmosphere.Haze + 1.6
		out.ColorCorrection.TintColor = preset.ColorCorrection.TintColor:Lerp(rgb(220, 240, 180), 0.5)
	else
		out.Atmosphere.Density = math.min(0.7, preset.Atmosphere.Density + 0.14)
		out.Atmosphere.Haze = preset.Atmosphere.Haze + 1
		out.Brightness = preset.Brightness * 0.85
		out.Clouds.Cover = 1
		out.Clouds.Density = math.min(1, preset.Clouds.Density + 0.15)
	end
	return out
end

-- Power failure (Act III): near-black ambient, only flashlights and fires light the way.
function StageLighting.blackout(preset: Preset): Preset
	local out = StageLighting.blend(preset, preset, 0)
	out.Brightness = 0.25
	out.ExposureCompensation = preset.ExposureCompensation - 0.2
	out.Ambient = Color3.fromRGB(10, 12, 18)
	out.OutdoorAmbient = Color3.fromRGB(22, 26, 36)
	out.Atmosphere.Density = math.min(0.7, preset.Atmosphere.Density + 0.12)
	out.Atmosphere.Color = Color3.fromRGB(40, 50, 65)
	out.Atmosphere.Decay = Color3.fromRGB(10, 14, 22)
	out.ColorCorrection.Saturation = -0.25
	out.ColorCorrection.Contrast = preset.ColorCorrection.Contrast + 0.08
	out.Bloom.Intensity = 1.3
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
