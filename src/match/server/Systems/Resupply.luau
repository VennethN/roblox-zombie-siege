-- Ammo crates in the base: hold G to refill your reserve ammo (once every 15 seconds).
local Players = game:GetService("Players")

local GameState = require(script.Parent.GameState)

local Resupply = {}

local COOLDOWN = 15
-- Used when the stage doesn't say where its crates go (Map.ResupplyPositions).
local DEFAULT_POSITIONS = { Vector3.new(-12, 0, 30), Vector3.new(12, 0, 30) }

function Resupply.build(ctx: any)
	local folder = Instance.new("Folder")
	folder.Name = "Resupply"
	folder.Parent = ctx.Map.Folder
	local lastUse: { [Player]: number } = {}
	for _, position in ctx.Map.ResupplyPositions or DEFAULT_POSITIONS do
		local crate = Instance.new("Part")
		crate.Name = "AmmoCrate"
		crate.Anchored = true
		crate.Size = Vector3.new(3.2, 1.8, 2)
		crate.CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0))
		crate.Color = Color3.fromRGB(60, 70, 62)
		crate.Material = Enum.Material.Metal
		crate.Parent = folder
		local stripe = Instance.new("Part")
		stripe.Name = "Glow"
		stripe.Anchored = true
		stripe.CanCollide = false
		stripe.Size = Vector3.new(3.25, 0.2, 2.05)
		stripe.CFrame = crate.CFrame * CFrame.new(0, 0.4, 0)
		stripe.Color = Color3.fromRGB(255, 200, 60)
		stripe.Material = Enum.Material.Neon
		stripe.Parent = folder
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Resupply ammo"
		prompt.ObjectText = "Ammo crate"
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
		prompt.HoldDuration = 0.6
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = crate
		prompt.Triggered:Connect(function(player)
			local t = os.clock()
			if lastUse[player] and t - lastUse[player] < COOLDOWN then
				GameState.notify(player, string.format("Crate restocking: %ds", math.ceil(COOLDOWN - (t - lastUse[player]))), nil, 1.5)
				return
			end
			if ctx.Combat.refillReserve(ctx.Combat.actorForPlayer(player)) then
				lastUse[player] = t
				GameState.notify(player, "Ammo resupplied", Color3.fromRGB(255, 210, 90), 1.5)
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return Resupply
