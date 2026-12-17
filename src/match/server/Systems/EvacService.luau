-- The evac (docs/DESIGN.md "Evac"): a field radio near the landing zone calls it (paid in scrip), the
-- vehicle (chopper or boat) comes in along the map's approach path and waits; whoever stands in the
-- landing zone when it leaves is extracted. GameState: EvacPos, EvacRadius, EvacState, EvacCost.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local AssetLoader = require(script.Parent.AssetLoader)
local GameState = require(script.Parent.GameState)

local EvacService = {}

local AIRSHIP_HOVER = 9

local ctx: any
local folder: Folder? = nil
local radio: Model? = nil
local vehicle: Model? = nil

local function ensureFolder(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "Evac"
		f.Parent = workspace
		folder = f
	end
	return folder :: Folder
end

function EvacService.reset()
	if folder then
		folder:Destroy()
		folder = nil
	end
	radio = nil
	vehicle = nil
	GameState.set("EvacState", nil)
	GameState.set("EvacPos", nil)
end

-- Places the radio; `called` runs when the squad pays `cost`.
function EvacService.armRadio(map: any, cost: number, called: () -> ())
	local evac = map.Evac
	if not evac then
		task.spawn(called)
		return
	end
	radio = AssetLoader.placeProp(if AssetLoader.has("SpeakingStone") then "SpeakingStone" else "RadioSet", evac.Radio, ensureFolder(), true)
	GameState.set("EvacPos", evac.LandingZone)
	GameState.set("EvacRadius", evac.Radius)
	GameState.set("EvacCost", math.floor(cost))
	GameState.set("EvacState", "Radio")
	GameState.set("EvacRadioPos", evac.Radio.Position)
	local part = (radio :: Model).PrimaryPart or (radio :: Model):FindFirstChildWhichIsA("BasePart")
	if not part then
		task.spawn(called)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = string.format("Call the ship (%d embers)", math.floor(cost))
	prompt.ObjectText = "Speaking stone"
	prompt.HoldDuration = 1.5
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = part
	local done = false
	prompt.Triggered:Connect(function(player)
		if done then
			return
		end
		local others = {}
		for _, member in ctx.Squad.targets() do
			local owner = ctx.Stats.ownerOf(member)
			if owner and owner ~= player then
				table.insert(others, owner)
			end
		end
		local ok = ctx.Scrip.pool(player, others, cost)
		if not ok then
			Remotes.get("Notify"):FireClient(player, string.format("Calling the ship takes %d embers; the squad is short", math.floor(cost)), Color3.fromRGB(255, 120, 90), 2.5)
			return
		end
		done = true
		prompt:Destroy()
		GameState.set("EvacState", "Called")
		task.spawn(called)
	end)
end

-- Brings the vehicle in over `seconds`; returns when it waits at the landing zone.
function EvacService.arrive(map: any, seconds: number)
	local evac = map.Evac
	if not evac then
		return
	end
	local kind = if evac.Vehicle == "Boat" then "EvacBoat" elseif AssetLoader.has("Airship") then "Airship" else "Chopper"
	-- The airship's pivot is its gondola deck (docs/ASSETS.md), so it hangs AIRSHIP_HOVER studs over the
	-- landing field: the squad gathers under the gondola rather than inside it (and the hull stays out of
	-- the ground).
	local lift = if kind == "Airship" then Vector3.new(0, AIRSHIP_HOVER, 0) else Vector3.zero
	local path: { CFrame } = {}
	for i, cf in evac.Approach or {} do
		path[i] = cf + lift
	end
	local final = path[#path] or CFrame.new(evac.LandingZone + Vector3.new(0, 0.5, 0) + lift)
	local start = path[1] or (final + Vector3.new(0, 120, 300))
	local model = AssetLoader.placeProp(kind, start, ensureFolder(), false)
	vehicle = model
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 70
	light.Range = 70
	light.Brightness = 3
	light.Color = Color3.fromRGB(255, 240, 210)
	light.Parent = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	-- Announced after the vehicle exists, so clients find it to attach its engine sound.
	GameState.set("EvacState", "Arriving")
	ctx.Fx("EvacArrive", { Kind = kind, Model = model })
	local value = Instance.new("CFrameValue")
	value.Value = start
	value.Changed:Connect(function(cf)
		if model.Parent then
			model:PivotTo(cf)
		end
	end)
	local legs = math.max(1, #path - 1)
	local legTime = seconds / legs
	for i = 2, #path do
		local tween = TweenService:Create(value, TweenInfo.new(legTime, if i == #path then Enum.EasingStyle.Quad else Enum.EasingStyle.Linear, Enum.EasingDirection.Out), { Value = path[i] })
		tween:Play()
		tween.Completed:Wait()
	end
	if #path < 2 then
		local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = final })
		tween:Play()
		tween.Completed:Wait()
	end
	value:Destroy()
	GameState.set("EvacState", "Boarding")
end

-- Everyone standing (not downed) in the landing zone.
function EvacService.aboard(map: any): { Model }
	local evac = map.Evac
	local out = {}
	if not evac then
		return out
	end
	for _, member in ctx.Squad.standing() do
		local root = member:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local flat = Vector3.new(root.Position.X - evac.LandingZone.X, 0, root.Position.Z - evac.LandingZone.Z)
			if flat.Magnitude <= evac.Radius + 2 and math.abs(root.Position.Y - evac.LandingZone.Y) < 25 then
				table.insert(out, member)
			end
		end
	end
	return out
end

function EvacService.depart()
	GameState.set("EvacState", "Gone")
	local model = vehicle
	if not model then
		return
	end
	local value = Instance.new("CFrameValue")
	value.Value = model:GetPivot()
	value.Changed:Connect(function(cf)
		if model.Parent then
			model:PivotTo(cf)
		end
	end)
	local away = model:GetPivot() * CFrame.new(0, 80, -260)
	local tween = TweenService:Create(value, TweenInfo.new(8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = away })
	tween:Play()
	tween.Completed:Connect(function()
		value:Destroy()
	end)
end

function EvacService.init(context: any)
	ctx = context
end

return EvacService
