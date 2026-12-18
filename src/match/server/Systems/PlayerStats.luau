-- Stat tables per squad member (a Player, or a bot's Model): the hero's innate stats, the power cards
-- they took this run and timed buffs, combined by Shared.Combat.Stats. Card hooks (effects that need
-- code) are looked up here too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local Perks = require(Shared.Config.Perks)
local Stats = require(Shared.Combat.Stats)

local PlayerStats = {}

export type Owner = any -- Player or bot Model

type Buff = { Stats: { [string]: number }, Ends: number }
type Entry = {
	Class: string?,
	Perks: { string },
	Buffs: { [string]: Buff },
	Cache: { [string]: number }?,
	Bonus: { [string]: number }, -- permanent extras: the hero's tree (Config.Talents)
	TalentHooks: { [string]: any }, -- card effects the hero's tree gives
}

local entries: { [any]: Entry } = {}
PlayerStats.Changed = Instance.new("BindableEvent")

local function now(): number
	return workspace:GetServerTimeNow()
end

local function entry(owner: Owner): Entry
	local e = entries[owner]
	if not e then
		e = { Class = nil, Perks = {}, Buffs = {}, Cache = nil, Bonus = {}, TalentHooks = {} }
		entries[owner] = e
	end
	return e
end

-- Stats the client needs for its own feel (stamina, recoil, spread, timings), published as Stat_<name>.
local CLIENT_STATS = {
	"MaxStamina",
	"SprintCost",
	"SlideCost",
	"AdsSpeed",
	"EquipSpeed",
	"ReloadSpeed",
	"TacticalReload",
	"Recoil",
	"HipSpread",
	"FireRate",
	"BreathHold",
	"FireWalk",
	"MedSpeed",
	"Pellets",
	"MagSize",
	"BlockCost",
	"DrawSpeed",
	"DrawSteady",
	"ManaRegen",
	"ManaMax",
	"ReserveAmmo",
}

local function changed(owner: Owner)
	local e = entries[owner]
	if e then
		e.Cache = nil
	end
	if typeof(owner) == "Instance" and owner:IsA("Player") then
		task.defer(function()
			for _, name in CLIENT_STATS do
				owner:SetAttribute("Stat_" .. name, PlayerStats.get(owner, name))
			end
		end)
	end
	PlayerStats.Changed:Fire(owner)
end

-- The squad member a character belongs to: its Player, or the bot model itself.
function PlayerStats.ownerOf(character: Instance?): Owner?
	if not character or not character:IsA("Model") then
		return nil
	end
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		return player
	end
	if character:GetAttribute("Bot") then
		return character
	end
	return nil
end

-- The hero (old class ids resolve to their hero, so cards and innates always see the hero id).
function PlayerStats.setClass(owner: Owner, classId: string)
	local e = entry(owner)
	e.Class = Classes.resolve(classId) or classId
	changed(owner)
end

function PlayerStats.classOf(owner: Owner): string?
	local e = entries[owner]
	return e and e.Class
end

function PlayerStats.setBonus(owner: Owner, bonus: { [string]: number })
	entry(owner).Bonus = bonus
	changed(owner)
end

-- The hero tree's stats and card effects for this owner (replaces any set before).
function PlayerStats.setTalents(owner: Owner, stats: { [string]: number }, hooks: { [string]: any })
	local e = entry(owner)
	e.Bonus = stats
	e.TalentHooks = hooks
	changed(owner)
end

function PlayerStats.addPerk(owner: Owner, perkId: string)
	if Perks.get(perkId) then
		table.insert(entry(owner).Perks, perkId)
		changed(owner)
	end
end

function PlayerStats.perks(owner: Owner): { string }
	local e = entries[owner]
	return if e then table.clone(e.Perks) else {}
end

function PlayerStats.hasPerk(owner: Owner, perkId: string): boolean
	local e = entries[owner]
	return e ~= nil and table.find(e.Perks, perkId) ~= nil
end

-- Stars used by drafted perks (signature perks are free).
function PlayerStats.starsUsed(owner: Owner): number
	local total = 0
	for _, id in PlayerStats.perks(owner) do
		local perk = Perks.get(id)
		if perk and not perk.Signature then
			total += perk.Stars
		end
	end
	return total
end

-- A timed buff (replaces an earlier buff with the same name).
function PlayerStats.addBuff(owner: Owner, name: string, stats: { [string]: number }, duration: number)
	entry(owner).Buffs[name] = { Stats = stats, Ends = now() + duration }
	changed(owner)
end

function PlayerStats.removeBuff(owner: Owner, name: string)
	local e = entries[owner]
	if e and e.Buffs[name] then
		e.Buffs[name] = nil
		changed(owner)
	end
end

function PlayerStats.hasBuff(owner: Owner, name: string): boolean
	local e = entries[owner]
	local buff = e and e.Buffs[name]
	return buff ~= nil and buff.Ends > now()
end

function PlayerStats.all(owner: Owner): { [string]: number }
	local e = entries[owner]
	if not e then
		return {}
	end
	local t = now()
	local expired = false
	for name, buff in e.Buffs do
		if buff.Ends <= t then
			e.Buffs[name] = nil
			expired = true
		end
	end
	if expired then
		e.Cache = nil
	end
	if e.Cache then
		return e.Cache
	end
	local sources = {}
	local class = e.Class and Classes.get(e.Class)
	if class then
		table.insert(sources, class.Innate.Stats)
	end
	table.insert(sources, e.Bonus)
	for _, id in e.Perks do
		local perk = Perks.get(id)
		if perk and perk.Stats then
			table.insert(sources, perk.Stats)
		end
	end
	for _, buff in e.Buffs do
		table.insert(sources, buff.Stats)
	end
	e.Cache = Stats.combine(sources)
	return e.Cache :: any
end

function PlayerStats.get(owner: Owner?, name: string): number
	if owner == nil then
		return Stats.get(nil, name)
	end
	return Stats.get(PlayerStats.all(owner), name)
end

-- The value of a perk hook if any taken perk has it (the first one found), else nil.
function PlayerStats.hook(owner: Owner?, name: string): any
	local e = owner and entries[owner]
	if not e then
		return nil
	end
	for _, id in e.Perks do
		local perk = Perks.get(id)
		if perk and perk.Hooks and perk.Hooks[name] ~= nil then
			return perk.Hooks[name]
		end
	end
	if e.TalentHooks and e.TalentHooks[name] ~= nil then
		return e.TalentHooks[name]
	end
	return nil
end

-- Clears the run's perks and buffs (a new run).
function PlayerStats.reset(owner: Owner)
	local e = entries[owner]
	if e then
		e.Perks = {}
		e.Buffs = {}
		changed(owner)
	end
end

function PlayerStats.remove(owner: Owner)
	entries[owner] = nil
end

Players.PlayerRemoving:Connect(function(player)
	-- Kept until the run ends in case they rejoin; RunDirector clears leavers at the results.
	local e = entries[player]
	if e then
		e.Buffs = {}
	end
end)

return PlayerStats
