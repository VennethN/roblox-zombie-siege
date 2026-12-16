-- Upgrade card offers. After every few waves each player picks one of three cards (they can reroll for
-- coins); bots pick straight away. Unpicked offers are picked at random when the prep phase ends.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Cards = require(Shared.Config.Cards)
local Remotes = require(Shared.Remotes)
local GameState = require(script.Parent.GameState)

local CardService = {}

type Offer = { Cards: { string }, Rerolls: number, Deadline: number }

local ctx: any
local offers: { [Player]: Offer } = {}
local currentWave = 0
local rng = Random.new()

local function weightFor(card: Cards.Card, wave: number): number
	local rarity = Cards.Rarities[card.Rarity]
	local weight = rarity and rarity.Weight or 1
	if card.Rarity == "Epic" then
		weight += Cards.EpicWeightPerWave * wave
	elseif card.Rarity == "Rare" then
		weight += Cards.RareWeightPerWave * wave
	end
	return weight
end

-- Up to `count` different cards this hero can use, weighted by rarity.
local function draw(heroName: string?, isBot: boolean, wave: number, count: number, exclude: { string }?): { string }
	local pool: { Cards.Card } = {}
	for _, card in Cards.List do
		local heroOk = card.Heroes == nil or (heroName ~= nil and table.find(card.Heroes, heroName) ~= nil)
		local botOk = not (isBot and card.PlayersOnly)
		local notExcluded = not (exclude and table.find(exclude, card.Id))
		if heroOk and botOk and notExcluded then
			table.insert(pool, card)
		end
	end
	local picked: { string } = {}
	while #picked < count and #pool > 0 do
		local total = 0
		for _, card in pool do
			total += weightFor(card, wave)
		end
		local roll = rng:NextNumber() * total
		for index, card in pool do
			roll -= weightFor(card, wave)
			if roll <= 0 or index == #pool then
				table.insert(picked, card.Id)
				table.remove(pool, index)
				break
			end
		end
	end
	return picked
end

local function heroNameOf(player: Player): string?
	local name = player:GetAttribute("Hero")
	return if typeof(name) == "string" and name ~= "" then name else nil
end

function CardService.apply(key: any, card: Cards.Card)
	ctx.Stats.addCard(key, card)
	for _, effect in card.Effects do
		if effect.Instant == "Coins" and typeof(key) == "Instance" then
			ctx.Players.addCoins(key, effect.Amount or 0)
		elseif effect.Instant == "CoreMaxHealth" then
			ctx.Core.increaseMax(effect.Amount or 0)
		elseif effect.Instant == "CoreRepair" then
			ctx.Core.repair(effect.Amount or 0)
		end
	end
	if typeof(key) == "Instance" then
		ctx.Players.refreshStats(key)
	else
		ctx.Bots.refreshStats(key)
	end
end

local function send(player: Player, offer: Offer?)
	if offer then
		local cost = Cards.RerollCost + offer.Rerolls * Cards.RerollCostStep
		Remotes.get("CardOffer"):FireClient(player, { Cards = offer.Cards, Deadline = offer.Deadline, RerollCost = cost })
	else
		Remotes.get("CardOffer"):FireClient(player, nil)
	end
end

local function pick(player: Player, index: number)
	local offer = offers[player]
	if not offer then
		return
	end
	local card = Cards.ById[offer.Cards[index]]
	if not card then
		return
	end
	offers[player] = nil
	player:SetAttribute("CardPending", false)
	send(player, nil)
	CardService.apply(player, card)
	GameState.notify(player, "Card: " .. card.Name, Cards.Rarities[card.Rarity].Color, 2)
end

-- Whether cards are handed out after `wave` is cleared.
function CardService.isCardWave(wave: number): boolean
	return wave > 0 and wave % Cards.EveryWaves == 0
end

function CardService.offerAll(wave: number)
	currentWave = wave
	local deadline = GameState.now() + Cards.PickTime
	for _, player in Players:GetPlayers() do
		local offer = { Cards = draw(heroNameOf(player), false, wave, Cards.Choices), Rerolls = 0, Deadline = deadline }
		if #offer.Cards > 0 then
			offers[player] = offer
			player:SetAttribute("CardPending", true)
			send(player, offer)
		end
	end
	for _, bot in ctx.Bots.all() do
		local choice = draw(bot.HeroName, true, wave, 1)[1]
		local card = choice and Cards.ById[choice]
		if card then
			CardService.apply(bot, card)
		end
	end
end

function CardService.anyPending(): boolean
	return next(offers) ~= nil
end

function CardService.autoPickAll()
	for player in table.clone(offers) do
		pick(player, rng:NextInteger(1, #offers[player].Cards))
	end
end

function CardService.clear()
	for player in table.clone(offers) do
		offers[player] = nil
		player:SetAttribute("CardPending", false)
		send(player, nil)
	end
end

function CardService.init(context)
	ctx = context
	Remotes.get("PickCard").OnServerEvent:Connect(function(player, choice)
		local offer = offers[player]
		if not offer then
			return
		end
		if choice == "Reroll" then
			local cost = Cards.RerollCost + offer.Rerolls * Cards.RerollCostStep
			if ctx.Players.spendCoins(player, cost) then
				offer.Rerolls += 1
				offer.Cards = draw(heroNameOf(player), false, currentWave, Cards.Choices, offer.Cards)
				send(player, offer)
			else
				GameState.notify(player, "Not enough coins to reroll.", Color3.fromRGB(255, 160, 120), 2)
			end
		elseif typeof(choice) == "number" and choice == math.floor(choice) and choice >= 1 and choice <= #offer.Cards then
			pick(player, choice)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
	end)
end

return CardService
