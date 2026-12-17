-- Things heroes set down that zombies ignore: the Medic's healing station and the Marksman's shock
-- mines. Both run out after a while. (The Juggernaut's barrier wall is in DefenderService, because
-- zombies attack it.)
local RunService = game:GetService("RunService")

local GameState = require(script.Parent.GameState)

local Deployables = {}

type Item = {
	Kind: string,
	Model: Model,
	Actor: any, -- CombatService actor of whoever placed it
	Position: Vector3,
	Ability: any,
	ExpiresAt: number,
	ArmedAt: number,
	NextPulse: number,
}

local ctx: any
local items: { Item } = {}
local folder: Folder
local TICK = 0.2

local function now(): number
	return GameState.now()
end

local function removeItem(item: Item)
	local index = table.find(items, item)
	if index then
		table.remove(items, index)
	end
	item.Model:Destroy()
end

local function owned(kind: string, actor: any): { Item }
	local list = {}
	for _, item in items do
		if item.Kind == kind and item.Actor.Key == actor.Key then
			table.insert(list, item)
		end
	end
	return list
end

local function place(kind: string, modelName: string, actor: any, cf: CFrame, ability: any, armTime: number): Item
	local model = ctx.Assets.placeProp(modelName, cf, folder)
	model:SetAttribute("Deployable", kind)
	model:SetAttribute("Radius", ability.Radius)
	local t = now()
	local item: Item = {
		Kind = kind,
		Model = model,
		Actor = actor,
		Position = cf.Position,
		Ability = ability,
		ExpiresAt = t + ability.Duration,
		ArmedAt = t + armTime,
		NextPulse = t,
	}
	table.insert(items, item)
	return item
end

-- A healing station; a hero has one at a time, so a new one replaces the old.
function Deployables.placeStation(actor: any, cf: CFrame, ability: any)
	for _, old in owned("MedStation", actor) do
		removeItem(old)
	end
	place("MedStation", "MedStation", actor, cf, ability, 0)
	GameState.fx("Pulse", { Position = cf.Position, Radius = ability.Radius, Color = Color3.fromRGB(90, 230, 140) })
end

-- A shock mine; past MaxActive the oldest one goes.
function Deployables.placeMine(actor: any, cf: CFrame, ability: any)
	local mine = owned("Mine", actor)
	while #mine >= (ability.MaxActive or 3) do
		removeItem(table.remove(mine, 1) :: Item)
	end
	place("Mine", "ShockMine", actor, cf, ability, ability.ArmTime or 1)
end

function Deployables.clearAll()
	for _, item in table.clone(items) do
		removeItem(item)
	end
end

function Deployables.all(): { Item }
	return items
end

local function stillOwned(item: Item): boolean
	-- A player who left can't be credited for kills any more.
	local player = item.Actor.Player
	return player == nil or player.Parent ~= nil
end

local function stepStation(item: Item, t: number)
	if t < item.NextPulse then
		return
	end
	item.NextPulse = t + 1
	local ability = item.Ability
	local amount = ability.HealPerSecond * ctx.Stats.get(item.Actor.Key, "HealPower")
	-- One pulse a second; the floating "+" only every other second so it doesn't spam.
	local healed = 0
	for _, target in ctx.Players.activeTargets() do
		if (target.Root.Position - item.Position).Magnitude <= ability.Radius then
			ctx.Players.heal(target.Player, amount)
			healed += 1
		end
	end
	for _, bot in ctx.Bots.activeTargets() do
		if bot.Root and (bot.Root.Position - item.Position).Magnitude <= ability.Radius then
			ctx.Bots.heal(bot, amount)
			healed += 1
		end
	end
	if healed > 0 then
		GameState.fx("Heal", { Position = item.Position + Vector3.new(0, 4, 0) })
	end
end

local function stepMine(item: Item, t: number): boolean
	if t < item.ArmedAt then
		return false
	end
	local ability = item.Ability
	local triggered = #ctx.Zombies.queryRadius(item.Position, ability.TriggerRadius) > 0
	if not triggered then
		return false
	end
	if stillOwned(item) then
		ctx.Combat.areaDamage(item.Actor, item.Position, ability.Radius, ability.Damage, 40, true)
	end
	GameState.fx("Explosion", { Position = item.Position + Vector3.new(0, 1, 0), Radius = ability.Radius })
	return true
end

function Deployables.init(context)
	ctx = context
	folder = Instance.new("Folder")
	folder.Name = "Deployables"
	folder.Parent = workspace
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < TICK then
			return
		end
		accumulator = 0
		local t = now()
		for _, item in table.clone(items) do
			if t >= item.ExpiresAt or item.Model.Parent == nil then
				removeItem(item)
			elseif item.Kind == "MedStation" then
				stepStation(item, t)
			elseif item.Kind == "Mine" and stepMine(item, t) then
				removeItem(item)
			end
		end
	end)
end

return Deployables
