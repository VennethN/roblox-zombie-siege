-- The power core the players defend. When its health reaches zero the match is lost.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Game)
local GameState = require(script.Parent.GameState)

local CoreService = {}

local ctx: any
local health = Config.CoreMaxHealth
local destroyed = false
local lastHitFx = 0
local model: Model?

function CoreService.init(context)
	ctx = context
	GameState.set("CoreMaxHealth", Config.CoreMaxHealth)
	GameState.set("CoreHealth", health)
	GameState.set("CorePosition", ctx.Map.CorePosition)
end

function CoreService.placeModel()
	if model then
		model:Destroy()
	end
	model = ctx.Assets.placeProp("ReactorDome", ctx.Map.CoreAnchor, ctx.Map.Folder)
	local crystal = model and model:FindFirstChild("Glow", true)
	if crystal and crystal:IsA("BasePart") and not crystal:FindFirstChildOfClass("PointLight") then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(90, 220, 255)
		light.Range = 30
		light.Brightness = 2
		light.Parent = crystal
	end
end

function CoreService.position(): Vector3
	return ctx.Map.CorePosition
end

function CoreService.isDestroyed(): boolean
	return destroyed
end

local maxHealth = Config.CoreMaxHealth

function CoreService.reset()
	maxHealth = Config.CoreMaxHealth
	health = maxHealth
	destroyed = false
	GameState.set("CoreMaxHealth", maxHealth)
	GameState.set("CoreHealth", health)
end

-- Reinforced Core card: raise max health by a fraction and add the same amount of health.
function CoreService.increaseMax(fraction: number)
	if destroyed then
		return
	end
	local extra = math.floor(Config.CoreMaxHealth * fraction)
	maxHealth += extra
	health += extra
	GameState.set("CoreMaxHealth", maxHealth)
	GameState.set("CoreHealth", health)
end

function CoreService.damage(amount: number)
	if destroyed or amount <= 0 then
		return
	end
	local phase = GameState.get("Phase")
	if phase ~= "Wave" and phase ~= "Prep" then
		return
	end
	health = math.max(0, health - amount)
	GameState.set("CoreHealth", health)
	local now = os.clock()
	if now - lastHitFx > 0.4 then
		lastHitFx = now
		GameState.fx("CoreHit", { Position = ctx.Map.CorePosition + Vector3.new(0, 6, 0) })
	end
	if health <= 0 then
		destroyed = true
		GameState.fx("Explosion", { Position = ctx.Map.CorePosition + Vector3.new(0, 5, 0), Radius = 24 })
		ctx.Loop.onCoreDestroyed()
	end
end

function CoreService.repair(amount: number)
	if destroyed then
		return
	end
	health = math.min(maxHealth, health + amount)
	GameState.set("CoreHealth", health)
end

return CoreService
