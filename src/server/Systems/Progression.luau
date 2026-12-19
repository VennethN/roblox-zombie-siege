--!strict
-- Rank, stats, upgrades owned and regulars met (docs/CONTRACT.md, "Core APIs": Progression).
--   Rank: rank XP is kept in the profile and Economy.rank turns it into a rank (1 to Economy.MaxRank). A
--     rank-up toasts what the new rank brings (menu items, customer kinds, regulars, upgrades in the shop),
--     sets the "Rank" stat and fires RankChanged; the rest of the server hears about it too. XP can be
--     taken away (a negative amount) but never below the start of the current rank: nobody loses a rank.
--   Stats: the Config.Goals.Stats counters, bumped or set by every part (Goals listens to Bumped).
--   Regulars: each visit of a named regular adds their score to their loyalty points; meetRegular returns
--     the name of a badge the visit earned (Config.Regulars.Loyalty).
-- Beyond the contract: Progression.badge(player, regularId), a regular's current loyalty badge (for tips),
-- and Progression.best(player, "DayTips" | "Score", value), which keeps the records in profile.Best.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Customers = require(Shared.Config.Customers)
local Economy = require(Shared.Config.Economy)
local GoalsConfig = require(Shared.Config.Goals)
local Menu = require(Shared.Config.Menu)
local Regulars = require(Shared.Config.Regulars)
local Signal = require(Shared.Signal)
local Types = require(Shared.Types)
local Upgrades = require(Shared.Config.Upgrades)
local Data = require(script.Parent.Data)
local Notify = require(script.Parent.Notify)

local Progression = {}

Progression.RankChanged = Signal.new() -- (player: Player, rank: number, previous: number)
Progression.Bumped = Signal.new() -- (player: Player, stat: string, value: number)

export type Badge = { Name: string, Points: number, TipBonus: number }

local BIG = 1e12
local MAX_STAT_NAME = 40

local KNOWN_STATS: { [string]: boolean } = {}
for _, stat in GoalsConfig.Stats do
	KNOWN_STATS[stat] = true
end
local warned: { [string]: boolean } = {}

local function finite(value: any): number?
	if typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return nil
end

local function round(n: number): number
	return if n >= 0 then math.floor(n + 0.5) else -math.floor(-n + 0.5)
end

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Progression] " .. message)
	end
end

-- "a", "a and b", "a, b and c"
local function listText(names: { string }): string
	if #names <= 1 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Sets a stat (rather than adding to it) and tells listeners when it changed.
local function setStat(player: Player, profile: Types.Profile, stat: string, value: number)
	if profile.Stats[stat] == value then
		return
	end
	profile.Stats[stat] = value
	Data.changed(player)
	Progression.Bumped:Fire(player, stat, value)
end

-- The lines of the rank-up toast: what ranks above `from` up to `to` bring.
local function unlockLines(from: number, to: number): { string }
	local menu, kinds, regulars, upgrades = {}, {}, {}, {}
	for rank = from + 1, to do
		for _, item in Menu.newAt(rank) do
			table.insert(menu, item.Emoji .. " " .. item.Name)
		end
		for _, kind in Customers.Kinds do
			if kind.Rank == rank then
				table.insert(kinds, kind.Name)
			end
		end
		for _, regular in Regulars.List do
			if regular.Rank == rank then
				table.insert(regulars, regular.Name)
			end
		end
		for _, upgrade in Upgrades.List do
			if upgrade.Rank == rank then
				table.insert(upgrades, upgrade.Name)
			end
		end
	end
	local lines: { string } = {}
	if #menu > 0 then
		table.insert(lines, "🍽️ On the menu: " .. listText(menu))
	end
	if #kinds > 0 then
		table.insert(lines, "🚪 New customers: " .. listText(kinds))
	end
	if #regulars > 0 then
		table.insert(lines, "⭐ Coming in: " .. listText(regulars))
	end
	if #upgrades > 0 then
		table.insert(lines, "🛒 In the shop: " .. listText(upgrades))
	end
	return lines
end

-- The player's rank: Economy.rank of their XP (1 for a player who isn't loaded).
function Progression.rank(player: Player): number
	local profile = Data.get(player)
	return if profile then Economy.rank(profile.XP) else 1
end

-- Adds rank XP. A negative amount takes XP away, but never below the start of the current rank. `reason`
-- is for whoever reads the code ("Serve", "Critic", ...).
function Progression.addXP(player: Player, xp: number, reason: string)
	local profile = Data.get(player)
	local amount = finite(xp)
	if not profile or not amount then
		return
	end
	amount = round(amount)
	if amount == 0 then
		return
	end
	local before = Economy.rank(profile.XP)
	local lowest = if amount < 0 then Economy.rankXP(before) else 0
	profile.XP = math.clamp(profile.XP + amount, math.min(lowest, profile.XP), BIG)
	Data.changed(player)

	local after = Economy.rank(profile.XP)
	if after <= before then
		return
	end
	setStat(player, profile, "Rank", after)
	Progression.RankChanged:Fire(player, after, before)
	local lines = unlockLines(before, after)
	table.insert(lines, 1, string.format("🎉 Rank %d! %s is moving up.", after, profile.Name))
	if after >= Economy.MaxRank then
		table.insert(lines, "🏆 The top rank on Maple Street!")
	end
	Notify.toast(player, table.concat(lines, "\n"), "rank")
	Notify.others(player, string.format("🎉 %s reached rank %d!", profile.Name, after), "info")
end

-- Adds `by` (default 1) to a stat counter and fires Bumped. "Rank" is set by rank-ups, not counted. A stat
-- that Config.Goals.Stats doesn't list is still counted (with a warning, once).
function Progression.bump(player: Player, stat: string, by: number?)
	local profile = Data.get(player)
	if not profile then
		return
	end
	if typeof(stat) ~= "string" or #stat == 0 or #stat > MAX_STAT_NAME or stat == "Rank" then
		warnOnce("bump:" .. tostring(stat), "bump of a stat that can't be counted ignored: " .. tostring(stat))
		return
	end
	if not KNOWN_STATS[stat] then
		warnOnce("unknown:" .. stat, "counting a stat Config.Goals.Stats doesn't list: " .. stat)
	end
	local amount = if by == nil then 1 else finite(by)
	if not amount or amount == 0 then
		return
	end
	local value = math.clamp((profile.Stats[stat] or 0) + amount, 0, BIG)
	profile.Stats[stat] = value
	Data.changed(player)
	Progression.Bumped:Fire(player, stat, value)
end

-- Sets a stat to `value` (not below 0) and fires Bumped if it changed.
function Progression.setStat(player: Player, stat: string, value: number)
	local profile = Data.get(player)
	local n = finite(value)
	if not profile or not n or typeof(stat) ~= "string" or #stat == 0 or #stat > MAX_STAT_NAME then
		return
	end
	setStat(player, profile, stat, math.clamp(n, 0, BIG))
end

-- Whether the player's diner has this upgrade (Config.Upgrades id).
function Progression.owns(player: Player, upgradeId: string): boolean
	local profile = Data.get(player)
	return profile ~= nil and typeof(upgradeId) == "string" and profile.Upgrades[upgradeId] == true
end

-- The menu items unlocked at the player's rank, as a set (empty for a player who isn't loaded).
function Progression.unlocked(player: Player): { [string]: boolean }
	local profile = Data.get(player)
	if not profile then
		return {}
	end
	return Menu.unlocked(Economy.rank(profile.XP))
end

-- Records a visit of a regular (Config.Regulars id) who scored `points` (their total, 0-100): one more visit,
-- the points added to their loyalty, and their best score kept. Returns the badge name ("Bronze", "Silver",
-- "Gold") when this visit earned a new one, else nil. The first visit puts them in the Customer Book.
function Progression.meetRegular(player: Player, regularId: string, points: number): string?
	local profile = Data.get(player)
	local regular = Regulars.get(if typeof(regularId) == "string" then regularId else nil)
	if not profile or not regular then
		return nil
	end
	local gained = math.clamp(round(finite(points) or 0), 0, BIG)
	local record: Types.RegularRecord? = profile.Regulars[regular.Id]
	local first = record == nil
	local entry: Types.RegularRecord = record or { Visits = 0, Points = 0, Best = 0 }
	profile.Regulars[regular.Id] = entry
	local before = Regulars.badge(entry.Points)
	entry.Visits += 1
	entry.Points = math.min(entry.Points + gained, BIG)
	entry.Best = math.max(entry.Best, gained)
	Data.changed(player)
	if first then
		Notify.toast(player, string.format("📖 You met %s, the %s! They're in your Customer Book now (C).", regular.Name, string.lower(regular.Job)), "info")
	end
	local after = Regulars.badge(entry.Points)
	if after and (before == nil or after.Points > before.Points) then
		return after.Name
	end
	return nil
end

-- Keeps a record in profile.Best ("DayTips": the most tips in one day, "Score": the best day's average
-- score): the higher of the saved one and `value`. Returns true when `value` set a new record.
function Progression.best(player: Player, name: string, value: number): boolean
	local profile = Data.get(player)
	local n = finite(value)
	if not profile or not n or (name ~= "DayTips" and name ~= "Score") then
		return false
	end
	n = if name == "Score" then math.clamp(n, 0, 100) else math.clamp(math.floor(n + 0.5), 0, BIG)
	local best = profile.Best :: { [string]: number }
	if n <= (best[name] or 0) then
		return false
	end
	best[name] = n
	Data.changed(player)
	return true
end

-- A regular's current loyalty badge with this player's diner (its TipBonus raises their tips), or nil.
function Progression.badge(player: Player, regularId: string): Badge?
	local profile = Data.get(player)
	if not profile or typeof(regularId) ~= "string" then
		return nil
	end
	local record: Types.RegularRecord? = profile.Regulars[regularId]
	return if record then Regulars.badge(record.Points) else nil
end

function Progression.init(_ctx: any)
	-- Keep the "Rank" stat in step with the XP a save carries (for goals on ranks).
	Data.Loaded:Connect(function(player: Player, profile: Types.Profile)
		setStat(player, profile, "Rank", Economy.rank(profile.XP))
	end)
end

return Progression
