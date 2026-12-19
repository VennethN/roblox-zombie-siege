--!strict
-- The light over Maple Street (called by World/World): a warm, sunny afternoon that suits Future lighting
-- (the project sets Lighting.Technology = Future). A soft atmosphere, gentle bloom so neon and heat lamps
-- glow, a light colour correction, a few clouds. Effects already in Lighting are replaced, not stacked.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Sky = {}

local function replace(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local made = Instance.new(className)
	made.Name = name
	return made
end

function Sky.apply()
	Lighting.ClockTime = 15.3
	Lighting.GeographicLatitude = 34
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(112, 104, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(138, 132, 128)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.8
	Lighting.ExposureCompensation = 0.1
	Lighting.ShadowSoftness = 0.25
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 100000

	local atmosphere = replace("Atmosphere", "MapleAtmosphere") :: Atmosphere
	atmosphere.Density = 0.27
	atmosphere.Offset = 0.18
	atmosphere.Color = Color3.fromRGB(214, 200, 176)
	atmosphere.Decay = Color3.fromRGB(120, 124, 140)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.1
	atmosphere.Parent = Lighting

	local bloom = replace("BloomEffect", "MapleBloom") :: BloomEffect
	bloom.Intensity = 0.55
	bloom.Size = 26
	bloom.Threshold = 1.7
	bloom.Parent = Lighting

	local color = replace("ColorCorrectionEffect", "MapleColor") :: ColorCorrectionEffect
	color.Brightness = 0.02
	color.Contrast = 0.07
	color.Saturation = 0.1
	color.TintColor = Color3.fromRGB(255, 248, 238)
	color.Parent = Lighting

	local rays = replace("SunRaysEffect", "MapleSunRays") :: SunRaysEffect
	rays.Intensity = 0.04
	rays.Spread = 0.6
	rays.Parent = Lighting

	local sky = replace("Sky", "MapleSky") :: Sky
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 9
	sky.StarCount = 2000
	sky.CelestialBodiesShown = true
	sky.Parent = Lighting

	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
		clouds.Cover = 0.45
		clouds.Density = 0.55
		clouds.Color = Color3.fromRGB(255, 255, 255)
		clouds.Enabled = true
		clouds.Parent = terrain
	end
end

return Sky
