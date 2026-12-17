-- Visual and sound effects the server asks for (Fx remote), plus buff glows driven by attributes.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local Remotes = require(Shared.Remotes)
local Sounds = require(Shared.Sounds)
local ClientState = require(Shared.UI.ClientState)
local AnimationController = require(script.Parent.AnimationController)

local LocalPlayer = Players.LocalPlayer

local EffectsController = {}

local folder = Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace

local shake = 0
local soundRng = Random.new()
local lastCoreAlarm = 0

local function effectPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = folder
	return part
end

local function fadeOut(part: BasePart, duration: number, grow: Vector3?)
	local goal: { [string]: any } = { Transparency = 1 }
	if grow then
		goal.Size = grow
	end
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(part, duration + 0.05)
end

-- Plays a sound cue once: at a position in the world (3D), on a part (follows it), or
-- in your ears (nil). Small pitch changes keep repeated sounds from feeling robotic.
function EffectsController.playSound(name: string, at: (Vector3 | BasePart)?, volumeScale: number?, pitchVariance: number?): Sound?
	local sound = Instance.new("Sound")
	if not Sounds.apply(sound, name, volumeScale) then
		sound:Destroy()
		return nil
	end
	local variance = pitchVariance or 0.06
	sound.PlaybackSpeed *= 1 + soundRng:NextNumber(-variance, variance)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 220
	local length = if sound.PlaybackRegionsEnabled then sound.PlaybackRegion.Max - sound.PlaybackRegion.Min else 3
	local lifetime = length / sound.PlaybackSpeed + 0.3
	if typeof(at) == "Vector3" then
		local holder = effectPart({ Size = Vector3.one * 0.1, Transparency = 1, CFrame = CFrame.new(at) })
		sound.Parent = holder
		Debris:AddItem(holder, lifetime)
	elseif typeof(at) == "Instance" then
		sound.Parent = at
		Debris:AddItem(sound, lifetime)
	else
		sound.Parent = workspace.CurrentCamera
		Debris:AddItem(sound, lifetime)
	end
	sound:Play()
	return sound
end

function EffectsController.addShake(amount: number)
	shake = math.min(1.5, shake + amount)
end

local function distanceToMe(position: Vector3): number
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return (root.Position - position).Magnitude
	end
	return math.huge
end

function EffectsController.tracer(from: Vector3, to: Vector3, color: Color3?)
	local length = (to - from).Magnitude
	if length < 0.1 then
		return
	end
	local beam = effectPart({
		Size = Vector3.new(0.12, 0.12, length),
		CFrame = CFrame.lookAt((from + to) / 2, to),
		Color = color or Color3.fromRGB(255, 235, 150),
		Transparency = 0.2,
	})
	fadeOut(beam, 0.08)
	local flash = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, CFrame = CFrame.new(from), Color = Color3.fromRGB(255, 210, 120) })
	fadeOut(flash, 0.06)
end

function EffectsController.muzzleFlash(position: Vector3)
	local flash = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, CFrame = CFrame.new(position), Color = Color3.fromRGB(255, 220, 140), Transparency = 0.1 })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 120)
	light.Range = 10
	light.Brightness = 3
	light.Parent = flash
	fadeOut(flash, 0.05)
end

function EffectsController.spark(position: Vector3, color: Color3?)
	for _ = 1, 4 do
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2
		local spark = effectPart({ Size = Vector3.one * 0.25, CFrame = CFrame.new(position + offset * 0.3), Color = color or Color3.fromRGB(255, 255, 200) })
		TweenService:Create(spark, TweenInfo.new(0.25), { CFrame = CFrame.new(position + offset * 1.5), Transparency = 1 }):Play()
		Debris:AddItem(spark, 0.3)
	end
end

function EffectsController.floatingText(position: Vector3, text: string, color: Color3, size: number?)
	local anchor = effectPart({ Size = Vector3.one * 0.1, Transparency = 1, CFrame = CFrame.new(position) })
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = size or 22
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = gui
	TweenService:Create(gui, TweenInfo.new(0.8), { StudsOffset = Vector3.new(math.random() - 0.5, 3, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
end

local function ring(position: Vector3, radius: number, color: Color3, duration: number)
	local disc = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 1, 1),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Transparency = 0.3,
	})
	fadeOut(disc, duration, Vector3.new(0.3, radius * 2, radius * 2))
end

local function burst(position: Vector3, radius: number, color: Color3)
	local ball = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one, CFrame = CFrame.new(position), Color = color, Transparency = 0.1 })
	fadeOut(ball, 0.45, Vector3.one * radius * 2)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = radius * 2.5
	light.Brightness = 4
	light.Parent = ball
end

local HANDLERS: { [string]: (any) -> () } = {
	Tracer = function(data)
		EffectsController.tracer(data.From, data.To, data.Color)
		if distanceToMe(data.From) < 160 then
			local cue = if typeof(data.Sound) == "string" and Sounds.has(data.Sound) then data.Sound else "Shot"
			EffectsController.playSound(cue, data.From, 0.8)
		end
		if distanceToMe(data.To) < 40 then
			EffectsController.playSound("BulletImpact", data.To, 0.6, 0.15)
		end
	end,
	Swing = function(data)
		local cue = if typeof(data.Sound) == "string" and Sounds.has(data.Sound) then data.Sound else "Slash"
		EffectsController.playSound(cue, data.Position, 0.8)
	end,
	Hit = function(data)
		EffectsController.spark(data.Position, if data.Friendly then Color3.fromRGB(255, 120, 100) else nil)
		if data.Attacker == LocalPlayer.UserId and data.Amount and data.Amount > 0 then
			if data.Crit then
				EffectsController.floatingText(data.Position, tostring(data.Amount) .. "!", Color3.fromRGB(255, 140, 40), 30)
			else
				EffectsController.floatingText(data.Position, tostring(data.Amount), Color3.fromRGB(255, 240, 120))
			end
		end
	end,
	PlayerHit = function(data)
		EffectsController.spark(data.Position, Color3.fromRGB(255, 90, 90))
	end,
	Coins = function(data)
		EffectsController.floatingText(data.Position + Vector3.new(0, 2, 0), "+" .. tostring(data.Amount) .. " coins", Color3.fromRGB(255, 215, 70), 18)
	end,
	Slam = function(data)
		ring(data.Position, data.Radius, if data.Big then Color3.fromRGB(255, 120, 80) else Color3.fromRGB(150, 210, 255), 0.5)
		EffectsController.playSound("Explosion", data.Position, if data.Big then 1 else 0.6)
		local distance = distanceToMe(data.Position)
		if distance < 60 then
			EffectsController.addShake((if data.Big then 1 else 0.5) * (1 - distance / 60))
		end
	end,
	Explosion = function(data)
		burst(data.Position, data.Radius, Color3.fromRGB(255, 150, 60))
		ring(data.Position - Vector3.new(0, 1, 0), data.Radius * 1.2, Color3.fromRGB(255, 200, 120), 0.5)
		EffectsController.playSound("Explosion", data.Position, 1)
		local distance = distanceToMe(data.Position)
		if distance < 70 then
			EffectsController.addShake(0.8 * (1 - distance / 70))
		end
	end,
	Splash = function(data)
		burst(data.Position, data.Radius, Color3.fromRGB(150, 255, 80))
	end,
	Heal = function(data)
		EffectsController.floatingText(data.Position + Vector3.new(0, 2.5, 0), "+", Color3.fromRGB(110, 255, 140), 30)
	end,
	HitMarker = function(data)
		ClientState.HitMarker:Fire({ Kill = data.Kill == true, Headshot = data.Headshot == true })
		EffectsController.playSound("HitMarker", nil, if data.Kill or data.Headshot then 1.3 else 0.8, 0.03)
		-- Melee hits freeze your swing for a moment so they land with weight.
		local character = LocalPlayer.Character
		local heroName = character and character:GetAttribute("Hero")
		local hero = heroName and Heroes[heroName]
		if character and hero and hero.Primary.Type == "Melee" then
			AnimationController.hitStop(character, if data.Kill then 0.09 else 0.06)
			EffectsController.addShake(0.12)
			EffectsController.playSound("MeleeHit", nil, 0.9)
		end
	end,
	Alarm = function(_data)
		EffectsController.playSound("Siren", nil, 1, 0)
		EffectsController.addShake(0.2)
	end,
	ShieldHit = function(data)
		EffectsController.playSound("ShieldHit", data.Position, 0.9)
		EffectsController.spark(data.Position, Color3.fromRGB(110, 200, 255))
		ring(data.Position - Vector3.new(0, 2.5, 0), 2.5, Color3.fromRGB(110, 200, 255), 0.25)
	end,
	-- Revive Pulse, Recon Pulse, a new Med Station, a barrier breaking: a coloured ring sweeping out.
	Pulse = function(data)
		local color = if typeof(data.Color) == "Color3" then data.Color else Color3.fromRGB(120, 220, 255)
		ring(data.Position - Vector3.new(0, 2.5, 0), data.Radius, color, 0.7)
		if distanceToMe(data.Position) < 120 then
			EffectsController.playSound("CardReveal", data.Position, 0.6, 0.05)
		end
	end,
	HealBurst = function(data)
		burst(data.Position, data.Radius * 0.6, Color3.fromRGB(90, 230, 140))
		ring(data.Position - Vector3.new(0, 1, 0), data.Radius, Color3.fromRGB(90, 230, 140), 0.5)
		EffectsController.playSound("ShieldHit", data.Position, 1, 0.1)
	end,
	CoreHit = function(data)
		EffectsController.spark(data.Position, Color3.fromRGB(120, 220, 255))
		-- The reactor's alarm chirps at most every few seconds so you notice it is under attack.
		if os.clock() - lastCoreAlarm > 4 then
			lastCoreAlarm = os.clock()
			EffectsController.playSound("CoreAlarm", nil, 0.8, 0)
		end
	end,
}

-- Coloured glow while a buff is active, and a flashing red glow on Boomers about to blow.
local function watchGlow(model: Model)
	local highlight: Highlight? = nil
	local function update()
		local t = workspace:GetServerTimeNow()
		local color: Color3? = nil
		if model:GetAttribute("Fuse") then
			color = Color3.fromRGB(255, 60, 40)
		elseif (model:GetAttribute("RageUntil") or 0) > t then
			color = Color3.fromRGB(255, 70, 50)
		elseif model:GetAttribute("Downed") then
			color = Color3.fromRGB(255, 200, 80)
		end
		if color then
			if not highlight then
				highlight = Instance.new("Highlight")
				highlight.FillTransparency = 0.6
				highlight.OutlineTransparency = 0.2
				highlight.Parent = model
			end
			local h = highlight :: Highlight
			h.FillColor = color
			h.OutlineColor = color
			if model:GetAttribute("Fuse") then
				h.FillTransparency = 0.2 + 0.5 * (math.sin(os.clock() * 20) * 0.5 + 0.5)
			end
		elseif highlight then
			highlight:Destroy()
			highlight = nil
		end
		return model.Parent ~= nil
	end
	task.spawn(function()
		while update() do
			task.wait(0.05)
		end
	end)
end

-- Zombies marked by a Recon Pulse get a violet outline everyone can see through walls.
local function watchMark(model: Model)
	local function update()
		local untilTime = model:GetAttribute("MarkedUntil")
		if typeof(untilTime) ~= "number" or untilTime <= workspace:GetServerTimeNow() then
			return
		end
		local highlight = model:FindFirstChild("ReconMark") :: Highlight?
		if not highlight then
			local new = Instance.new("Highlight")
			new.Name = "ReconMark"
			new.FillColor = Color3.fromRGB(170, 120, 255)
			new.FillTransparency = 0.75
			new.OutlineColor = Color3.fromRGB(200, 160, 255)
			new.OutlineTransparency = 0
			new.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			new.Parent = model
			highlight = new
		end
		local mark = highlight :: Highlight
		task.delay(untilTime - workspace:GetServerTimeNow(), function()
			if model:GetAttribute("MarkedUntil") == untilTime and mark.Parent then
				mark:Destroy()
			end
		end)
	end
	model:GetAttributeChangedSignal("MarkedUntil"):Connect(update)
	update()
end

-- A faint ring on the ground shows how far a Med Station reaches.
local function watchDeployable(model: Instance)
	if not model:IsA("Model") or model:GetAttribute("Deployable") ~= "MedStation" then
		return
	end
	local radius = model:GetAttribute("Radius")
	if typeof(radius) ~= "number" then
		return
	end
	local disc = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, radius * 2, radius * 2),
		CFrame = CFrame.new(model:GetPivot().Position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(90, 230, 140),
		Transparency = 0.82,
	})
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			disc:Destroy()
		end
	end)
end

function EffectsController.init()
	(Remotes.get("Fx") :: any).OnClientEvent:Connect(function(kind, data)
		local handler = HANDLERS[kind]
		if handler and typeof(data) == "table" then
			handler(data)
		end
	end)

	task.spawn(function()
		local zombies = workspace:WaitForChild("Zombies")
		zombies.ChildAdded:Connect(function(child)
			if child:IsA("Model") and child:GetAttribute("Zombie") == "Boomer" then
				watchGlow(child)
			end
			if child:IsA("Model") then
				watchMark(child)
			end
		end)
	end)
	task.spawn(function()
		local deployables = workspace:WaitForChild("Deployables")
		deployables.ChildAdded:Connect(watchDeployable)
		for _, child in deployables:GetChildren() do
			watchDeployable(child)
		end
	end)
	local function watchCharacter(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchGlow(character)
		end)
		if player.Character then
			watchGlow(player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchCharacter)
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end

	Remotes.get("Knockback").OnClientEvent:Connect(function(velocity)
		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if typeof(velocity) == "Vector3" and root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity += velocity
			EffectsController.addShake(0.4)
		end
	end)

	-- Camera shake.
	RunService:BindToRenderStep("ZombieSiegeShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if shake <= 0.001 then
			shake = 0
			return
		end
		local camera = workspace.CurrentCamera
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake * 0.6
		camera.CFrame *= CFrame.new(offset)
		shake = math.max(0, shake - dt * 2.5)
	end)
end

return EffectsController
