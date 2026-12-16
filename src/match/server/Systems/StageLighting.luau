-- Lighting presets and transitions. Each stage has a Start preset (wave 1) and an End preset (wave 10
-- and extraction); the game blends between them as the siege goes on, so the light fades from dusk to
-- a dark, foggy night. Requires Lighting.Technology = Future (set in the project file).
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

-- Presets for the Outpost stage (other stages define their own in their stage module).
StageLighting.Presets = {
	OutpostDusk = {
		ClockTime = 18.35,
		Brightness = 2.4,
		ExposureCompensation = 0.15,
		Ambient = rgb(62, 60, 72),
		OutdoorAmbient = rgb(120, 108, 120),
		EnvironmentDiffuseScale = 0.6,
		EnvironmentSpecularScale = 0.7,
		ShadowSoftness = 0.25,
		Atmosphere = { Density = 0.3, Offset = 0.1, Color = rgb(200, 150, 130), Decay = rgb(100, 70, 90), Glare = 0.6, Haze = 1.2 },
		ColorCorrection = { TintColor = rgb(255, 238, 225), Contrast = 0.1, Saturation = 0.08, Brightness = 0.02 },
		Bloom = { Intensity = 0.7, Size = 24, Threshold = 1.3 },
		SunRays = { Intensity = 0.09, Spread = 0.7 },
		Clouds = { Cover = 0.55, Density = 0.45, Color = rgb(230, 170, 160) },
	} :: Preset,
	OutpostNight = {
		ClockTime = 21.2,
		Brightness = 1.8,
		ExposureCompensation = 0.35,
		Ambient = rgb(40, 48, 62),
		OutdoorAmbient = rgb(78, 96, 122),
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.7,
		ShadowSoftness = 0.3,
		Atmosphere = { Density = 0.36, Offset = 0.15, Color = rgb(90, 125, 150), Decay = rgb(40, 58, 80), Glare = 0.2, Haze = 1.6 },
		ColorCorrection = { TintColor = rgb(220, 236, 255), Contrast = 0.14, Saturation = 0.02, Brightness = 0.03 },
		Bloom = { Intensity = 1.0, Size = 28, Threshold = 1.0 },
		SunRays = { Intensity = 0.03, Spread = 0.5 },
		Clouds = { Cover = 0.7, Density = 0.55, Color = rgb(90, 105, 125) },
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

-- Thick rolling fog (the "Fog" wave).
function StageLighting.foggy(preset: Preset): Preset
	local out = StageLighting.blend(preset, preset, 0)
	out.Atmosphere.Density = math.min(0.75, preset.Atmosphere.Density + 0.28)
	out.Atmosphere.Haze = preset.Atmosphere.Haze + 1.8
	out.Atmosphere.Offset = 0.05
	return out
end

-- Power failure (the "Blackout" wave): near-black ambient, only flashlights and fires light the way.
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

-- Blends smoothly from the current preset to `to` over `seconds`.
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
		-- Every property set here is sent to every client, so step about 10 times a second
		-- rather than every frame; the changes are slow enough that it still looks smooth.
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

return StageLighting
