--!strict
-- The shape of a saved diner, as pure functions: no service is used but ReplicatedStorage (where the configs
-- are), so tests/check_profile.luau runs them offline. Used by Systems/Data:
--   DataSchema.new        a brand-new diner (docs/CONTRACT.md, "The profile")
--   DataSchema.reconcile  an older, partial or broken save repaired against a fresh default: missing or broken
--                         fields are filled in, numbers made whole and kept in range, and upgrades and
--                         regulars this version doesn't know are dropped
--   DataSchema.serialize  a clean copy that a DataStore can store (no NaN, no functions or instances, no table
--                         that mixes list and dictionary keys)
-- This is not a server system: Main only starts the systems it lists, and this module isn't one of them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Regulars = require(Shared.Config.Regulars)
local Types = require(Shared.Types)
local Upgrades = require(Shared.Config.Upgrades)

local DataSchema = {}

DataSchema.MaxNameLength = 100 -- characters kept of a diner's name (renaming sets its own, lower limit)
DataSchema.MaxDay = 1e6

local BIG = 1e12 -- the most coins, XP, points or of any counter a save may hold
local MAX_DEPTH = 16 -- how deep serialize follows nested tables

-- Fields every profile has; anything else at the top level of a save is kept as it is (except the lock).
local KNOWN_FIELDS = {
	Version = true,
	Name = true,
	Coins = true,
	XP = true,
	Day = true,
	Upgrades = true,
	Regulars = true,
	Stats = true,
	Goals = true,
	Best = true,
	Created = true,
	Lock = true, -- Data's session lock: never part of the profile itself
}

-- A finite number, or nil (NaN and the infinities are not numbers a save can hold).
local function finite(value: any): number?
	if typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return nil
end

-- A whole number between min and max, or `default` when `value` isn't a number.
local function whole(value: any, min: number, max: number, default: number): number
	local n = finite(value)
	if n == nil then
		return default
	end
	return math.clamp(math.floor(n), min, max)
end

-- A string that is valid UTF-8 (a DataStore rejects anything else), or nil.
local function text(value: any): string?
	if typeof(value) == "string" and utf8.len(value) ~= nil then
		return value
	end
	return nil
end

-- The ids of a saved set: a dictionary of id = true (how profiles store them), or a plain list of ids.
local function idsOf(value: any): { string }
	local out = {}
	if typeof(value) ~= "table" then
		return out
	end
	for key, child in value do
		if typeof(key) == "string" and child == true then
			table.insert(out, key)
		elseif typeof(key) == "number" and typeof(child) == "string" then
			table.insert(out, child)
		end
	end
	return out
end

-- A copy of `value` with only what a DataStore can hold (see DataSchema.serialize).
local function clean(value: any, depth: number): any
	local kind = typeof(value)
	if kind == "number" then
		return finite(value) or 0
	elseif kind == "string" then
		return text(value)
	elseif kind == "boolean" then
		return value
	elseif kind ~= "table" or depth > MAX_DEPTH then
		return nil
	end
	local count, highest, isList = 0, 0, true
	for key in value do
		count += 1
		if typeof(key) == "number" and key >= 1 and key == math.floor(key) then
			highest = math.max(highest, key)
		else
			isList = false
		end
	end
	local out: { [any]: any } = {}
	if count > 0 and isList and highest == count then
		for index = 1, count do
			local child = clean(value[index], depth + 1)
			if child ~= nil then
				table.insert(out, child)
			end
		end
	else
		for key, child in value do
			local name = if typeof(key) == "string" then text(key) elseif typeof(key) == "number" then tostring(key) else nil
			if name then
				local copy = clean(child, depth + 1)
				if copy ~= nil then
					out[name] = copy
				end
			end
		end
	end
	return out
end

-- `name` cut to at most DataSchema.MaxNameLength characters.
local function cutName(name: string): string
	if (utf8.len(name) or 0) <= DataSchema.MaxNameLength then
		return name
	end
	local stop = utf8.offset(name, DataSchema.MaxNameLength + 1) or (#name + 1)
	return string.sub(name, 1, stop - 1)
end

-- The default name of a player's diner: "Ada's Diner".
function DataSchema.defaultName(displayName: string): string
	local name = text(displayName)
	if not name or string.match(name, "^%s*$") then
		return "Your Diner"
	end
	return cutName(name .. "'s Diner")
end

-- A brand-new diner: Economy.Start coins, no XP, day 1, and no upgrades, regulars, stats, goals or records.
function DataSchema.new(displayName: string, now: number): Types.Profile
	return {
		Version = Economy.ProfileVersion,
		Name = DataSchema.defaultName(displayName),
		Coins = Economy.Start.Coins,
		XP = 0,
		Day = Economy.Start.Day,
		Upgrades = {},
		Regulars = {},
		Stats = {},
		Goals = {},
		Best = { DayTips = 0, Score = 0 },
		Created = now,
	}
end

-- One regular's saved record, repaired (nil when it holds nothing: never met).
local function regularOf(value: any): Types.RegularRecord?
	if typeof(value) ~= "table" then
		return nil
	end
	local record: Types.RegularRecord = {
		Visits = whole(value.Visits, 0, BIG, 0),
		Points = whole(value.Points, 0, BIG, 0),
		Best = math.clamp(finite(value.Best) or 0, 0, BIG),
	}
	if record.Visits == 0 and record.Points == 0 then
		return nil
	end
	return record
end

-- An older or partial save (or anything at all) repaired into a whole profile. A save that isn't a table
-- gives a new profile.
function DataSchema.reconcile(raw: any, displayName: string, now: number): Types.Profile
	local profile = DataSchema.new(displayName, now)
	if typeof(raw) ~= "table" then
		return profile
	end

	local name = text(raw.Name)
	if name and not string.match(name, "^%s*$") then
		profile.Name = cutName(name)
	end
	profile.Coins = whole(raw.Coins, 0, BIG, profile.Coins)
	profile.XP = whole(raw.XP, 0, BIG, 0)
	profile.Day = whole(raw.Day, 1, DataSchema.MaxDay, profile.Day)
	profile.Created = finite(raw.Created) or now

	-- Upgrades: only ids Config.Upgrades knows.
	for _, id in idsOf(raw.Upgrades) do
		if Upgrades.get(id) then
			profile.Upgrades[id] = true
		end
	end

	-- Regulars met: only ids Config.Regulars knows, with whole visits and points.
	if typeof(raw.Regulars) == "table" then
		for id, value in raw.Regulars do
			if typeof(id) == "string" and Regulars.get(id) then
				local record = regularOf(value)
				if record then
					profile.Regulars[id] = record
				end
			end
		end
	end

	if typeof(raw.Stats) == "table" then
		for stat, value in raw.Stats do
			local n = finite(value)
			if typeof(stat) == "string" and text(stat) and n ~= nil then
				profile.Stats[stat] = math.clamp(n, 0, BIG)
			end
		end
	end

	for _, id in idsOf(raw.Goals) do
		if text(id) then
			profile.Goals[id] = true
		end
	end

	if typeof(raw.Best) == "table" then
		profile.Best.DayTips = whole(raw.Best.DayTips, 0, BIG, 0)
		profile.Best.Score = math.clamp(finite(raw.Best.Score) or 0, 0, 100)
	end

	-- Fields this version doesn't know (a newer version's, or another part's) are kept as they are.
	local extra = profile :: any
	for key, value in raw do
		if typeof(key) == "string" and not KNOWN_FIELDS[key] and text(key) then
			local copy = clean(value, 1)
			if copy ~= nil then
				extra[key] = copy
			end
		end
	end
	return profile
end

-- A copy of `profile` (or of any table) a DataStore can store: numbers are finite, strings valid UTF-8,
-- functions, instances and other Roblox values are left out, and a table that mixes list and dictionary
-- keys (or has gaps in its list) becomes a dictionary with string keys.
function DataSchema.serialize(profile: Types.Profile | { [string]: any }): { [string]: any }
	local copy = clean(profile, 1)
	return if typeof(copy) == "table" then copy else {}
end

return DataSchema
