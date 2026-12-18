-- The field-upgrade draft (docs/DESIGN.md "Field upgrades") and the upgrade hooks that react to kills.
-- Player attributes: Perks ("id,id,..."), StarsUsed, Capacity.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Perks = require(Shared.Config.Perks)
local Run = require(Shared.Config.Run)
local Remotes = require(Shared.Remotes)
local PlayerStats = require(script.Parent.PlayerStats)

local PerkService = {}

type Offer = { Options: { string }, Rerolls: number, Draws: number }

local offers: { [any]: Offer } = {}
local capacityBonus: { [any]: number } = {}
-- The hero tree's draft bonuses per owner: more cards to choose from, free rerolls per draft.
local treeDraft: { [any]: { Choices: number, FreeRerolls: number } } = {}
local ctx: any
local rng = Random.new()

local function isPlayer(owner: any): boolean
	return typeof(owner) == "Instance" and owner:IsA("Player")
end

local function act(): number
	return if ctx and ctx.Run then ctx.Run.act() else 1
end

local function capacity(owner: any): number
	return Perks.capacity(act(), capacityBonus[owner])
end

local function publish(owner: any)
	if not isPlayer(owner) then
		return
	end
	owner:SetAttribute("Perks", table.concat(PlayerStats.perks(owner), ","))
	owner:SetAttribute("StarsUsed", PlayerStats.starsUsed(owner))
	owner:SetAttribute("Capacity", capacity(owner))
end

local function rerollCost(owner: any, offer: Offer): number
	local free = if treeDraft[owner] then treeDraft[owner].FreeRerolls else 0
	if offer.Rerolls < free then
		return 0
	end
	return Run.RerollBase + Run.RerollStep * (offer.Rerolls - free)
end

-- Cards to choose from in a draft.
local function choices(owner: any): number
	return 4 + (if treeDraft[owner] then treeDraft[owner].Choices else 0)
end

local function send(owner: any)
	if not isPlayer(owner) then
		return
	end
	local offer = offers[owner]
	if not offer then
		Remotes.get("DraftOffer"):FireClient(owner, nil)
		return
	end
	Remotes.get("DraftOffer"):FireClient(owner, {
		Options = offer.Options,
		RerollCost = rerollCost(owner, offer),
		Draws = offer.Draws,
		Capacity = capacity(owner),
		Used = PlayerStats.starsUsed(owner),
		BurnScrip = Run.DraftBurnScrip,
	})
end

-- Perks this owner could take now.
local function candidates(owner: any): { any }
	local classId = PlayerStats.classOf(owner)
	local room = capacity(owner) - PlayerStats.starsUsed(owner)
	local maxStars = Perks.MaxStarsByAct[math.clamp(act(), 1, 6)]
	local out = {}
	for _, perk in Perks.List do
		if perk.Signature then
			continue
		end
		if perk.Class and perk.Class ~= classId then
			continue
		end
		if perk.Stars > maxStars or perk.Stars > room then
			continue
		end
		if PlayerStats.hasPerk(owner, perk.Id) then
			continue
		end
		table.insert(out, perk)
	end
	return out
end

-- Rarer upgrades get likelier as the night goes on.
local function weight(perk: any): number
	local a = act()
	local byStars = { 6, 4 + a * 0.3, 1.5 + a * 0.5, 0.6 + a * 0.4 }
	return byStars[perk.Stars] or 1
end

local function roll(owner: any, count: number): { string }
	local pool = candidates(owner)
	local picked = {}
	for _ = 1, count do
		if #pool == 0 then
			break
		end
		local total = 0
		for _, perk in pool do
			total += weight(perk)
		end
		local r = rng:NextNumber() * total
		for i, perk in pool do
			r -= weight(perk)
			if r <= 0 then
				table.insert(picked, perk.Id)
				table.remove(pool, i)
				break
			end
		end
	end
	return picked
end

local function take(owner: any, perkId: string)
	PlayerStats.addPerk(owner, perkId)
	publish(owner)
	if isPlayer(owner) then
		local perk = Perks.get(perkId)
		if perk then
			Remotes.get("Fx"):FireClient(owner, "PerkTaken", { Id = perkId })
		end
	end
end

-- Moves the owner's offer to its next draw or closes it.
local function nextDraw(owner: any)
	local offer = offers[owner]
	if not offer then
		return
	end
	offer.Draws -= 1
	if offer.Draws > 0 then
		offer.Options = roll(owner, choices(owner))
		if #offer.Options == 0 then
			offers[owner] = nil
		end
	else
		offers[owner] = nil
	end
	send(owner)
end

-- Opens a draft for every squad member (`draws` picks, 2 from act III).
function PerkService.openDraft(owners: { any }, draws: number)
	for _, owner in owners do
		-- An unanswered offer is resolved with a random pick before the new one opens.
		local old = offers[owner]
		if old and #old.Options > 0 then
			take(owner, old.Options[rng:NextInteger(1, #old.Options)])
		end
		local options = roll(owner, choices(owner))
		if #options == 0 then
			offers[owner] = nil
			continue
		end
		if not isPlayer(owner) then
			-- Bots pick at once.
			take(owner, options[rng:NextInteger(1, #options)])
			for _ = 2, draws do
				local more = roll(owner, 4)
				if #more > 0 then
					take(owner, more[rng:NextInteger(1, #more)])
				end
			end
			continue
		end
		offers[owner] = { Options = options, Rerolls = 0, Draws = draws }
		send(owner)
	end
end

function PerkService.closeAll()
	for owner in offers do
		offers[owner] = nil
		send(owner)
	end
end

function PerkService.giveSignature(owner: any)
	local classId = PlayerStats.classOf(owner)
	if not classId then
		return
	end
	local Classes = require(Shared.Config.Classes)
	local class = Classes.get(classId)
	if class and not PlayerStats.hasPerk(owner, class.SignaturePerk) then
		take(owner, class.SignaturePerk)
	end
end

-- The hero tree's draft bonuses (Config.Talents "Run": DraftChoices, FreeRerolls).
function PerkService.setTreeDraft(owner: any, extraChoices: number, freeRerolls: number)
	treeDraft[owner] = { Choices = math.max(0, math.floor(extraChoices)), FreeRerolls = math.max(0, math.floor(freeRerolls)) }
	if offers[owner] then
		send(owner)
	end
end

-- A random card the owner could draw, given for free (the hero tree's Head Start). Returns its id.
function PerkService.grantRandom(owner: any): string?
	local picked = roll(owner, 1)[1]
	if picked then
		take(owner, picked)
	end
	return picked
end

function PerkService.setCapacityBonus(owner: any, bonus: number)
	capacityBonus[owner] = bonus
	publish(owner)
end

function PerkService.refresh(owner: any)
	publish(owner)
end

local function onDraft(player: Player, choice: any)
	local offer = offers[player]
	if not offer then
		return
	end
	if choice == "Burn" then
		ctx.Scrip.add(player, Run.DraftBurnScrip, "Burned upgrade")
		nextDraw(player)
	elseif choice == "Reroll" then
		local cost = rerollCost(player, offer)
		if ctx.Scrip.spend(player, cost) then
			offer.Rerolls += 1
			offer.Options = roll(player, 2)
			if #offer.Options == 0 then
				offers[player] = nil
			end
			send(player)
		else
			Remotes.get("Notify"):FireClient(player, "Not enough embers", Color3.fromRGB(255, 110, 90), 1.5)
		end
	elseif typeof(choice) == "number" then
		local id = offer.Options[choice]
		local perk = id and Perks.get(id)
		if perk and perk.Stars <= capacity(player) - PlayerStats.starsUsed(player) then
			take(player, id)
			nextDraw(player)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Kill hooks

local function onKilled(model: Model, _kind: string, killer: Player?)
	if not killer then
		return
	end
	local character = killer.Character
	if not character then
		return
	end
	local heal = PlayerStats.hook(killer, "KillHeal")
	if heal then
		ctx.Health.heal(character, heal)
	end
	local ammo = PlayerStats.hook(killer, "KillAmmo")
	if ammo then
		ctx.Weapons.addToMag(killer, ammo)
	end
	local speed = PlayerStats.hook(killer, "KillSpeed")
	if speed then
		PlayerStats.addBuff(killer, "KillSpeed", { MoveSpeed = speed[1] }, speed[2])
	end
	local burst = PlayerStats.hook(killer, "KillExplode")
	if burst and rng:NextNumber() < burst[1] then
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local position = if root then root.Position else model:GetPivot().Position
		task.defer(function()
			ctx.Abilities.explode(position, burst[2], burst[3], nil, nil)
		end)
	end
end

function PerkService.init(context: any)
	ctx = context
	Remotes.get("Draft").OnServerEvent:Connect(onDraft)
	ctx.Infected.Killed.Event:Connect(onKilled)
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
		treeDraft[player] = nil
	end)
end

return PerkService
