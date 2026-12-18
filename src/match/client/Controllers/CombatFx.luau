-- How your own hits feel on your screen, beyond the crosshair's hit marker (HUD):
--   * damage numbers where a hit lands: hits on the same Hollow in a quick run (pellets, fast fire) add up
--     into one number that pops again; gold for headshots, big and red for the killing blow;
--   * a white flash over the Hollow you hit, and on a kill a burst of dark essence and embers (no blood)
--     with a flare of light;
--   * melee weight: the moment a swing reaches a Hollow (predicted here, before the server's confirm), the
--     swing freezes for a beat on your arms and on the Hollow's animation (hit-stop), the camera takes a
--     punch and sparks and essence fly where the blade bit. Heavies hit harder on every count.
-- The server stays in charge of damage; if it confirms a melee hit this didn't see coming, the impact plays
-- then.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClientState = require(Shared.UI.ClientState)
local UIKit = require(Shared.UI.UIKit)
local EffectsController = require(script.Parent.EffectsController)
local AnimationController = require(script.Parent.AnimationController)
local FPSCamera = require(script.Parent.FPSCamera)
local ViewModel = require(script.Parent.ViewModel)

local LocalPlayer = Players.LocalPlayer

local CombatFx = {}

local NUMBER_MERGE = 0.35 -- seconds within which hits on one Hollow add up into one number
local NUMBER_LIFE = 0.8
local MAX_NUMBERS = 24
local MAX_FLASHES = 6 -- Roblox draws at most 31 highlights at once; marks and outlines need theirs
local COLORS = {
	Hit = Color3.fromRGB(240, 234, 220),
	Head = Color3.fromRGB(246, 200, 92),
	Kill = Color3.fromRGB(236, 96, 70),
}

type Number = { Part: Part, Label: TextLabel, Scale: UIScale, Total: number, Born: number, Last: number, Kill: boolean, Head: boolean }
local numbers: { [Instance]: Number } = {} -- per target
local live: { Number } = {}
local flashes: { [Instance]: Highlight } = {}
local flashCount = 0
local lastPredicted = 0 -- when a melee swing last connected here (the server's echo then stays quiet)

local function effectsFolder(): Instance
	return workspace:FindFirstChild("ClientEffects") or workspace
end

local function retire(n: Number)
	local index = table.find(live, n)
	if index then
		table.remove(live, index)
	end
	n.Part:Destroy()
end

-- Pops a number up at `position` for `target`, or adds to the one already rising there.
local function showNumber(target: Instance?, position: Vector3, amount: number, head: boolean, kill: boolean)
	if amount <= 0 then
		return
	end
	local now = os.clock()
	local existing = target and numbers[target]
	if existing and existing.Part.Parent and now - existing.Last < NUMBER_MERGE then
		existing.Total += amount
		existing.Last = now
		existing.Head = existing.Head or head
		existing.Kill = existing.Kill or kill
		existing.Label.Text = tostring(existing.Total)
		existing.Label.TextColor3 = if existing.Kill then COLORS.Kill elseif existing.Head then COLORS.Head else COLORS.Hit
		existing.Scale.Scale = if existing.Kill then 1.9 elseif existing.Head then 1.6 else 1.35
		return
	end
	if #live >= MAX_NUMBERS then
		retire(live[1])
	end
	local part = Instance.new("Part")
	part.Name = "DamageNumber"
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	-- A little sideways scatter so a burst of numbers doesn't stack into one.
	part.CFrame = CFrame.new(position + Vector3.new((math.random() - 0.5) * 0.8, 0.6, (math.random() - 0.5) * 0.8))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 44)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	gui.Parent = part
	local label = UIKit.label(gui, tostring(amount), {
		Size = UDim2.fromScale(1, 1),
		Font = UIKit.Fonts.Title,
		TextSize = if kill then 30 else 24,
		TextColor3 = if kill then COLORS.Kill elseif head then COLORS.Head else COLORS.Hit,
		TextStrokeTransparency = 0.35,
		TextStrokeColor3 = Color3.fromRGB(10, 8, 6),
	})
	local scale = Instance.new("UIScale")
	scale.Scale = if kill then 1.9 elseif head then 1.6 else 1.35
	scale.Parent = label
	part.Parent = effectsFolder()
	local n: Number = { Part = part, Label = label, Scale = scale, Total = amount, Born = now, Last = now, Kill = kill, Head = head }
	table.insert(live, n)
	if target then
		numbers[target] = n
	end
end

-- Rises, settles from its pop and fades; called every frame.
local function stepNumbers(dt: number)
	local now = os.clock()
	for i = #live, 1, -1 do
		local n = live[i]
		local age = now - n.Last
		if not n.Part.Parent or age > NUMBER_LIFE then
			retire(n)
			continue
		end
		n.Part.CFrame += Vector3.new(0, dt * (if n.Kill then 2.4 else 1.8), 0)
		n.Scale.Scale += (1 - n.Scale.Scale) * math.min(1, dt * 14)
		local fade = math.clamp((age - (NUMBER_LIFE - 0.3)) / 0.3, 0, 1)
		n.Label.TextTransparency = fade
		n.Label.TextStrokeTransparency = 0.35 + 0.65 * fade
	end
	for target, n in numbers do
		if not n.Part.Parent then
			numbers[target] = nil
		end
	end
end

-- A white flash over a Hollow that's been hit.
local function flashTarget(target: Instance, strength: number)
	if not target:IsA("Model") or not target.Parent then
		return
	end
	local highlight = flashes[target]
	if not highlight or not highlight.Parent then
		if highlight then
			flashes[target] = nil
			flashCount -= 1
		end
		if flashCount >= MAX_FLASHES then
			return
		end
		flashCount += 1
		highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = target
		flashes[target] = highlight
	end
	local h = highlight :: Highlight
	h.FillTransparency = 1 - 0.55 * strength
	TweenService:Create(h, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FillTransparency = 1 }):Play()
	task.delay(0.2, function()
		if flashes[target] == h and (h.FillTransparency >= 0.99 or not h.Parent) then
			flashes[target] = nil
			flashCount -= 1
			h:Destroy()
		end
	end)
end

local function bodyPosition(target: Instance): Vector3?
	if not target:IsA("Model") then
		return nil
	end
	local part = target:FindFirstChild("UpperTorso") or target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	return if part and part:IsA("BasePart") then part.Position else nil
end

-- A Hollow coming apart: dark essence, embers and a flare of light.
function CombatFx.killBurst(position: Vector3, big: boolean)
	EffectsController.burst("Essence", position, if big then 26 else 18)
	EffectsController.burst("Embers", position, if big then 14 else 9)
	EffectsController.lightFlash(position, Color3.fromRGB(255, 150, 80), if big then 14 else 10, if big then 3 else 2, 0.22)
	EffectsController.playSound("Essence_Burst", position, if big then 1 else 0.8)
end

-- The feel of a blade landing: freeze, punch, sparks and the hit sound.
local function meleeImpact(targets: { Model }, heavy: boolean, shield: boolean)
	lastPredicted = os.clock()
	ViewModel.hitStop(if heavy then 0.11 else 0.065)
	FPSCamera.shake(if heavy then 0.1 else 0.055)
	local camera = workspace.CurrentCamera
	for i, target in targets do
		AnimationController.hitStop(target, if heavy then 0.12 else 0.07)
		local position = bodyPosition(target)
		if position then
			local toward = if camera then (camera.CFrame.Position - position) else Vector3.yAxis
			EffectsController.burst("Sparks", position, if heavy then 12 else 7, toward)
			EffectsController.burst("Essence", position, if heavy then 10 else 6, toward)
			if i == 1 then
				EffectsController.playSound(if shield or heavy then "Melee_Hit_Hard" else "Melee_Hit", position, if heavy then 1.2 else 1)
			end
		end
		flashTarget(target, if heavy then 1 else 0.8)
	end
end

-- The Hollow a swing would reach now: within `range` (and a stud) of you, inside `arc` degrees of where you
-- look, nearest first, at most `limit`.
local function swingTargets(range: number, arc: number, limit: number): { Model }
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local folder = workspace:FindFirstChild("Infected")
	if not (root and root:IsA("BasePart") and folder) then
		return {}
	end
	local _, look = FPSCamera.aim()
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 1e-3 then
		return {}
	end
	flatLook = flatLook.Unit
	local cosArc = math.cos(math.rad(arc / 2))
	local found: { { Model: Model, Distance: number } } = {}
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and not model:GetAttribute("Dead") then
			local their = model:FindFirstChild("HumanoidRootPart")
			if their and their:IsA("BasePart") then
				local to = their.Position - root.Position
				local flat = Vector3.new(to.X, 0, to.Z)
				local distance = flat.Magnitude
				if distance <= range + 1 + their.Size.X / 2 and math.abs(to.Y) < 8 and (distance < 1.5 or flat.Unit:Dot(flatLook) >= cosArc) then
					table.insert(found, { Model = model, Distance = distance })
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	local out = {}
	for i = 1, math.min(limit, #found) do
		table.insert(out, found[i].Model)
	end
	return out
end

-- Called as a melee swing starts: at its impact moment, if it reaches anything, the impact plays at once.
function CombatFx.meleeSwing(attack: any, heavy: boolean, shield: boolean)
	local impact = (attack and attack.Impact) or 0.2
	task.delay(impact, function()
		local character = LocalPlayer.Character
		if not character or character:GetAttribute("Downed") then
			return
		end
		local targets = swingTargets(attack.Range or 6, attack.Arc or 90, attack.Targets or (if heavy then 3 else 2))
		if #targets > 0 then
			meleeImpact(targets, heavy, shield)
		end
	end)
end

local function onHit(info: any)
	if typeof(info) ~= "table" then
		return
	end
	local target = if typeof(info.Target) == "Instance" then info.Target else nil
	local position = if typeof(info.Position) == "Vector3" then info.Position elseif target then bodyPosition(target) else nil
	local kill = info.Kill == true
	local head = info.Headshot == true
	local melee = info.Kind == "Melee" or info.Kind == "Heavy"
	if position and typeof(info.Damage) == "number" then
		showNumber(target, position, info.Damage, head, kill)
	end
	if target then
		if melee and os.clock() - lastPredicted > 0.5 and target:IsA("Model") then
			-- The server saw a hit this screen didn't predict: give it its weight now.
			meleeImpact({ target }, info.Kind == "Heavy", false)
		elseif not melee then
			flashTarget(target, if head then 0.9 else 0.6)
		end
	end
	if kill and position then
		CombatFx.killBurst((target and bodyPosition(target)) or position, head or info.Kind == "Heavy")
		FPSCamera.shake(if head then 0.05 else 0.035)
	end
end

function CombatFx.init()
	ClientState.HitMarker.Event:Connect(onHit)
	game:GetService("RunService").RenderStepped:Connect(stepNumbers)
end

return CombatFx
