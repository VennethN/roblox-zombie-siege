-- Weather close to the camera. The map's rain, snow or spores fall from emitter slabs high over the map
-- (StageLighting.weather), which look thin up close in first person. This adds a small emitter that
-- follows the camera, stops under a roof, and thickens during the Act II storm (GameState "Threat" names
-- the weather then). Rain brings distant thunder with a sky flash; snow brings wind gusts.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local EffectsController = require(script.Parent.EffectsController)

local GameState = ReplicatedStorage:WaitForChild("GameState")
local LocalPlayer = Players.LocalPlayer

local WeatherFx = {}

local STORM_SCALE = 2.2

local holder: Part? = nil
local emitter: ParticleEmitter? = nil
local kind: string? = nil
local baseRate = 0
local sheltered = false
local roofClock = 0
local nextAmbient = 0
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude
roofParams.IgnoreWater = true

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- The same looks as the map's own emitters, denser because they only cover the area round the camera.
local function makeEmitter(weather: string): (ParticleEmitter, number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "CameraWeather"
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.LightInfluence = 1
	local rate
	if weather == "Rain" then
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Color = ColorSequence.new(rgb(180, 196, 214))
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Size = NumberSequence.new(0.06)
		e.Squash = NumberSequence.new(-3.6)
		e.Transparency = NumberSequence.new(0.45)
		e.Lifetime = NumberRange.new(0.55, 0.7)
		e.Speed = NumberRange.new(72, 82)
		e.Acceleration = Vector3.new(5, 0, 3)
		e.LightEmission = 0.05
		rate = 260
	elseif weather == "Snow" then
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Color = ColorSequence.new(rgb(240, 246, 255))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0.12) })
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.85, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Lifetime = NumberRange.new(4, 5)
		e.Speed = NumberRange.new(5, 8)
		e.SpreadAngle = Vector2.new(14, 14)
		e.RotSpeed = NumberRange.new(-60, 60)
		e.Acceleration = Vector3.new(2, 0, 1)
		e.LightEmission = 0.25
		rate = 70
	else -- Spores
		e.EmissionDirection = Enum.NormalId.Top
		e.Color = ColorSequence.new(rgb(206, 224, 140), rgb(170, 200, 120))
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.1),
			NumberSequenceKeypoint.new(0.8, 0.08),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.55) })
		e.Lifetime = NumberRange.new(6, 9)
		e.Speed = NumberRange.new(0.4, 1.2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0.4, 0.15, 0.2)
		e.LightEmission = 0.8
		e.LightInfluence = 0.2
		rate = 22
	end
	e.Rate = rate
	return e, rate
end

local function clear()
	if holder then
		holder:Destroy()
	end
	holder, emitter, kind = nil, nil, nil
end

local function setKind(weather: string?)
	if weather == kind then
		return
	end
	clear()
	if weather ~= "Rain" and weather ~= "Snow" and weather ~= "Spores" then
		return
	end
	local part = Instance.new("Part")
	part.Name = "CameraWeather"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = if weather == "Spores" then Vector3.new(34, 14, 34) else Vector3.new(56, 1, 56)
	local e, rate = makeEmitter(weather)
	e.Parent = part
	part.Parent = workspace.CurrentCamera
	holder, emitter, kind, baseRate = part, e, weather, rate
	nextAmbient = os.clock() + 15 + math.random() * 20
end

-- The weather the map was built with (its Weather folder's Kind attribute).
local function readMapWeather()
	local map = workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Weather")
	local weather = folder and folder:GetAttribute("Kind")
	setKind(if typeof(weather) == "string" then weather else nil)
end

-- Thunder: a short brightening of the sky, then the rumble a moment later.
local function thunder()
	local flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "ThunderFlash"
	flash.Parent = Lighting
	TweenService:Create(flash, TweenInfo.new(0.06), { Brightness = 0.35 }):Play()
	task.delay(0.12, function()
		TweenService:Create(flash, TweenInfo.new(0.5), { Brightness = 0 }):Play()
		task.delay(0.6, function()
			flash:Destroy()
		end)
	end)
	task.delay(0.6 + math.random() * 1.4, function()
		EffectsController.playSound("Thunder", nil, 0.8)
	end)
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local part, e = holder, emitter
	if not (camera and part and e) then
		return
	end
	local position = camera.CFrame.Position
	if kind == "Spores" then
		part.CFrame = CFrame.new(position)
	else
		-- A little ahead of where the camera looks, so the drops fall in view.
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		local ahead = if flat.Magnitude > 0.01 then flat.Unit * 8 else Vector3.zero
		part.CFrame = CFrame.new(position + ahead + Vector3.new(0, 20, 0))
	end
	-- Under a roof (a house, the mine, a snow shed) nothing falls on you.
	roofClock += dt
	if roofClock >= 0.3 then
		roofClock = 0
		local ignore: { Instance } = { camera }
		if LocalPlayer.Character then
			table.insert(ignore, LocalPlayer.Character)
		end
		roofParams.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(position, Vector3.new(0, 45, 0), roofParams)
		sheltered = hit ~= nil and kind ~= "Spores"
	end
	local storm = GameState:GetAttribute("Threat") == kind
	e.Enabled = not sheltered
	e.Rate = baseRate * (if storm then STORM_SCALE else 1)
	-- Now and then: thunder in the rain, a gust in the snow (more often in the storm).
	local t = os.clock()
	if t >= nextAmbient then
		nextAmbient = t + (if storm then 12 else 30) + math.random() * (if storm then 14 else 35)
		if kind == "Rain" then
			thunder()
		elseif kind == "Snow" then
			EffectsController.playSound("Wind_Gust", nil, if sheltered then 0.35 else 0.7)
		end
	end
end

function WeatherFx.init()
	workspace.ChildAdded:Connect(function(child)
		if child.Name == "Map" then
			child:WaitForChild("Weather", 20)
			readMapWeather()
		end
	end)
	workspace.ChildRemoved:Connect(function(child)
		if child.Name == "Map" then
			clear()
		end
	end)
	task.spawn(function()
		local map = workspace:WaitForChild("Map", 30)
		if map then
			map:WaitForChild("Weather", 20)
		end
		readMapWeather()
	end)
	RunService.RenderStepped:Connect(step)
end

return WeatherFx
