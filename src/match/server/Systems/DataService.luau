-- Saved progress per player (docs/DESIGN.md "Progression"): hero XP and levels, journal notes found,
-- codex entries, campaigns cleared per difficulty, settings and totals. Used by the match and the lobby.
-- Without DataStore access (Studio without API access, test servers) it keeps profiles in memory.
--
-- Heroes replaced the classes (docs/FANTASY.md): a profile saved under the old class ids (Vanguard,
-- Scout, ...) migrates on load, its XP and level and its chosen weapon going to the hero that replaced
-- the class (Config.Classes.Legacy). Saves also keep the XP under the old ids, so a server still running
-- the old code doesn't lose it.
--
-- Player attributes for the UI: ClassLevel_<Hero>, ClassXP_<Hero>, NotesFound_<Campaign>,
-- Settings_Fov, Settings_Sens, Settings_AdsSens, Settings_Volume, Settings_View (1 = third person),
-- Settings_ShiftLock (1 = on).
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage:WaitForChild("Shared").Config.Classes)
local Talents = require(ReplicatedStorage:WaitForChild("Shared").Config.Talents)

local DataService = {}

local STORE_NAME = "ZombieSiegeProfile_v2"
local VERSION = 3 -- 3: heroes (the class keys migrated)
local CLASSES = Classes.Order
-- The level-3 alternative each old class had: a saved choice of it becomes the hero's alternative.
local LEGACY_ALTERNATIVE = { Rifleman = "C5", Medic = "C5", Scout = "D10", Breacher = "Vesper", Gunner = "R7", Vanguard = "Warden12" }
local CAMPAIGNS = { "LowTide", "ColdIron", "GreenSilence" }
local MAX_LEVEL = 20

export type Profile = {
	Version: number,
	Classes: { [string]: { XP: number } },
	Notes: { [string]: { [string]: boolean } },
	Codex: { [string]: boolean },
	Clears: { [string]: { [string]: number } },
	Settings: { Fov: number, Sens: number, AdsSens: number, Volume: number, View: number, ShiftLock: number },
	Stats: { Runs: number, Extractions: number, Kills: number },
	Loadout: { [string]: string }, -- hero → chosen primary
	Talents: { [string]: { [string]: number } }, -- hero → its tree's ranks (Config.Talents)
}

local profiles: { [Player]: Profile } = {}
local dirty: { [Player]: boolean } = {}
local loading: { [Player]: boolean } = {}
local store: DataStore? = nil
DataService.Loaded = Instance.new("BindableEvent")

local function newProfile(): Profile
	local classes = {}
	for _, id in CLASSES do
		classes[id] = { XP = 0 }
	end
	return {
		Version = VERSION,
		Classes = classes,
		Notes = {},
		Codex = {},
		Clears = {},
		Settings = { Fov = 75, Sens = 1, AdsSens = 0.85, Volume = 1, View = 0, ShiftLock = 1 },
		Stats = { Runs = 0, Extractions = 0, Kills = 0 },
		Loadout = {},
		Talents = {},
	}
end

-- Fills anything missing so old or partial profiles still work.
local function reconcile(data: any): Profile
	local profile = newProfile()
	if typeof(data) ~= "table" then
		return profile
	end
	if typeof(data.Classes) == "table" then
		for _, id in CLASSES do
			local c = data.Classes[id]
			if typeof(c) == "table" and typeof(c.XP) == "number" and c.XP == c.XP then
				profile.Classes[id].XP = math.max(0, c.XP)
			end
		end
		-- Old class keys: their XP goes to the hero that replaced the class (the larger, if both are there).
		for old, hero in Classes.Legacy do
			local c = data.Classes[old]
			if typeof(c) == "table" and typeof(c.XP) == "number" and c.XP == c.XP and profile.Classes[hero] then
				profile.Classes[hero].XP = math.max(profile.Classes[hero].XP, c.XP)
			end
		end
	end
	for _, key in { "Notes", "Clears" } do
		if typeof(data[key]) == "table" then
			for campaign, entries in data[key] do
				if typeof(campaign) == "string" and typeof(entries) == "table" then
					local copy = {}
					for k, v in entries do
						if typeof(k) == "string" then
							copy[k] = v
						end
					end
					(profile :: any)[key][campaign] = copy
				end
			end
		end
	end
	if typeof(data.Codex) == "table" then
		for kind, value in data.Codex do
			if typeof(kind) == "string" and value == true then
				profile.Codex[kind] = true
			end
		end
	end
	if typeof(data.Settings) == "table" then
		for key, default in profile.Settings do
			local value = data.Settings[key]
			if typeof(value) == "number" and value == value then
				(profile.Settings :: any)[key] = value
			end
		end
	end
	if typeof(data.Stats) == "table" then
		for key in profile.Stats do
			local value = data.Stats[key]
			if typeof(value) == "number" then
				(profile.Stats :: any)[key] = value
			end
		end
	end
	if typeof(data.Loadout) == "table" then
		for class, weapon in data.Loadout do
			if typeof(class) == "string" and typeof(weapon) == "string" then
				local hero = Classes.get(class)
				if hero and hero.Id == class then
					profile.Loadout[class] = weapon
				elseif hero and profile.Loadout[hero.Id] == nil then
					-- An old class's choice: its alternative becomes the hero's alternative, anything else the
					-- hero's own weapon (no entry).
					if weapon == LEGACY_ALTERNATIVE[class] then
						profile.Loadout[hero.Id] = hero.AltPrimary
					end
				end
			end
		end
	end
	-- Hero trees: only what the hero's level pays for, in branch order (Config.Talents.sanitize).
	if typeof(data.Talents) == "table" then
		for _, id in CLASSES do
			local saved = data.Talents[id]
			if typeof(saved) == "table" then
				local level = DataService.levelFromXP(profile.Classes[id].XP)
				local ranks = Talents.sanitize(id, saved, Talents.points(level))
				if next(ranks) then
					profile.Talents[id] = ranks
				end
			end
		end
	end
	profile.Version = VERSION
	return profile
end

-- XP needed to go from level n to n + 1.
function DataService.xpForLevel(level: number): number
	return 1000 + 250 * (level - 1)
end

function DataService.levelFromXP(xp: number): (number, number, number)
	local level = 1
	local left = xp
	while level < MAX_LEVEL and left >= DataService.xpForLevel(level) do
		left -= DataService.xpForLevel(level)
		level += 1
	end
	return level, left, DataService.xpForLevel(level)
end

local function publish(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	for _, id in CLASSES do
		local xp = profile.Classes[id].XP
		local level, into, need = DataService.levelFromXP(xp)
		player:SetAttribute("ClassLevel_" .. id, level)
		player:SetAttribute("ClassXP_" .. id, into)
		player:SetAttribute("ClassXPNeed_" .. id, need)
		local ranks = profile.Talents[id] or {}
		player:SetAttribute("Talents_" .. id, Talents.encode(ranks))
		player:SetAttribute("TalentPoints_" .. id, Talents.points(level) - Talents.spent(ranks))
	end
	for _, campaign in CAMPAIGNS do
		local count = 0
		for _ in profile.Notes[campaign] or {} do
			count += 1
		end
		player:SetAttribute("NotesFound_" .. campaign, count)
		local clears = profile.Clears[campaign] or {}
		local best = nil
		for _, difficulty in { "Recruit", "Survivor", "Veteran", "Nightmare" } do
			if (clears[difficulty] or 0) > 0 then
				best = difficulty
			end
		end
		player:SetAttribute("BestClear_" .. campaign, best)
	end
	local codexCount = 0
	for _ in profile.Codex do
		codexCount += 1
	end
	player:SetAttribute("CodexCount", codexCount)
	for key, value in profile.Settings do
		player:SetAttribute("Settings_" .. key, value)
	end
	player:SetAttribute("ProfileLoaded", true)
end

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	end
	return store
end

local function key(player: Player): string
	return "u" .. tostring(player.UserId)
end

function DataService.load(player: Player): Profile
	if profiles[player] then
		return profiles[player]
	end
	if loading[player] then
		while loading[player] and player.Parent do
			task.wait(0.1)
		end
		return profiles[player] or newProfile()
	end
	loading[player] = true
	local data = nil
	local ds = getStore()
	if ds and player.UserId > 0 then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return (ds :: DataStore):GetAsync(key(player))
			end)
			if ok then
				data = result
				break
			end
			task.wait(attempt)
		end
	end
	local profile = reconcile(data)
	profiles[player] = profile
	loading[player] = nil
	publish(player)
	DataService.Loaded:Fire(player)
	return profile
end

function DataService.get(player: Player): Profile?
	return profiles[player]
end

function DataService.save(player: Player)
	local profile = profiles[player]
	local ds = getStore()
	if not profile or not ds or player.UserId <= 0 or not dirty[player] then
		return
	end
	dirty[player] = nil
	local payload = HttpService:JSONDecode(HttpService:JSONEncode(profile))
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			(ds :: DataStore):UpdateAsync(key(player), function(old)
				-- Merge: never lose notes, codex or clears another server saved meanwhile.
				local merged = reconcile(old)
				for id, c in payload.Classes do
					merged.Classes[id] = { XP = math.max(merged.Classes[id] and merged.Classes[id].XP or 0, c.XP) }
				end
				for campaign, notes in payload.Notes do
					merged.Notes[campaign] = merged.Notes[campaign] or {}
					for id in notes do
						merged.Notes[campaign][id] = true
					end
				end
				for kind in payload.Codex do
					merged.Codex[kind] = true
				end
				for campaign, clears in payload.Clears do
					merged.Clears[campaign] = merged.Clears[campaign] or {}
					for difficulty, count in clears do
						merged.Clears[campaign][difficulty] = math.max(merged.Clears[campaign][difficulty] or 0, count)
					end
				end
				merged.Settings = payload.Settings
				merged.Loadout = payload.Loadout
				merged.Talents = payload.Talents
				-- The old class keys keep the XP too, for servers still running the old code.
				for old, hero in Classes.Legacy do
					local c = merged.Classes[hero]
					if c then
						(merged.Classes :: any)[old] = { XP = c.XP }
					end
				end
				for k, v in payload.Stats do
					(merged.Stats :: any)[k] = math.max((merged.Stats :: any)[k] or 0, v)
				end
				merged.Version = VERSION
				return merged
			end)
		end)
		if ok then
			return
		end
		warn("[DataService] save failed: " .. tostring(err))
		task.wait(attempt * 2)
	end
	dirty[player] = true
end

local function touch(player: Player)
	dirty[player] = true
	publish(player)
end

-- Adds hero XP (an old class id counts for its hero); returns the new level and whether it went up.
function DataService.addXP(player: Player, classId: string, amount: number): (number, boolean)
	classId = Classes.resolve(classId) or classId
	local profile = profiles[player]
	if not profile or not profile.Classes[classId] then
		return 1, false
	end
	local before = DataService.levelFromXP(profile.Classes[classId].XP)
	profile.Classes[classId].XP += math.max(0, math.floor(amount))
	local after = DataService.levelFromXP(profile.Classes[classId].XP)
	touch(player)
	return after, after > before
end

function DataService.classLevel(player: Player, classId: string): number
	classId = Classes.resolve(classId) or classId
	local profile = profiles[player]
	if not profile or not profile.Classes[classId] then
		return 1
	end
	return (DataService.levelFromXP(profile.Classes[classId].XP))
end

-- A hero's tree ranks ({ [nodeId] = rank }, a copy); old class ids count for their hero.
function DataService.talents(player: Player, heroId: any): { [string]: number }
	local profile = profiles[player]
	local hero = Classes.get(heroId)
	if not profile or not hero then
		return {}
	end
	return table.clone(profile.Talents[hero.Id] or {})
end

-- Buys one rank of a node in a hero's tree (Config.Talents.canBuy). Returns whether it did, and if not, why.
function DataService.spendTalent(player: Player, heroId: any, nodeId: any): (boolean, string?)
	local profile = profiles[player]
	if not profile then
		return false, "Your progress hasn't loaded yet."
	end
	local hero = Classes.get(heroId)
	if not hero or typeof(nodeId) ~= "string" then
		return false, "There is no such node."
	end
	local ranks = profile.Talents[hero.Id] or {}
	local ok, why = Talents.canBuy(hero.Id, ranks, nodeId, Talents.points(DataService.classLevel(player, hero.Id)))
	if not ok then
		return false, why
	end
	ranks[nodeId] = (ranks[nodeId] or 0) + 1
	profile.Talents[hero.Id] = ranks
	touch(player)
	return true, nil
end

-- Gives back every point spent in a hero's tree (free, any time in the lobby).
function DataService.resetTalents(player: Player, heroId: any): boolean
	local profile = profiles[player]
	local hero = Classes.get(heroId)
	if not profile or not hero then
		return false
	end
	profile.Talents[hero.Id] = nil
	touch(player)
	return true
end

-- Returns true the first time this player finds the note.
function DataService.markNote(player: Player, campaign: string, noteId: string): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	profile.Notes[campaign] = profile.Notes[campaign] or {}
	if profile.Notes[campaign][noteId] then
		return false
	end
	profile.Notes[campaign][noteId] = true
	touch(player)
	return true
end

function DataService.hasNote(player: Player, campaign: string, noteId: string): boolean
	local profile = profiles[player]
	return profile ~= nil and profile.Notes[campaign] ~= nil and profile.Notes[campaign][noteId] == true
end

function DataService.unlockCodex(player: Player, kind: string): boolean
	local profile = profiles[player]
	if not profile or profile.Codex[kind] then
		return false
	end
	profile.Codex[kind] = true
	touch(player)
	return true
end

function DataService.recordClear(player: Player, campaign: string, difficulty: string)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Clears[campaign] = profile.Clears[campaign] or {}
	profile.Clears[campaign][difficulty] = (profile.Clears[campaign][difficulty] or 0) + 1
	profile.Stats.Extractions += 1
	touch(player)
end

function DataService.recordRun(player: Player, kills: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Stats.Runs += 1
	profile.Stats.Kills += kills
	touch(player)
end

function DataService.setSettings(player: Player, settings: any)
	local profile = profiles[player]
	if not profile or typeof(settings) ~= "table" then
		return
	end
	-- View: 0 first person, 1 third person. ShiftLock: 1 on, 0 off (third person only).
	local limits = { Fov = { 60, 100 }, Sens = { 0.1, 4 }, AdsSens = { 0.1, 2 }, Volume = { 0, 1 }, View = { 0, 1 }, ShiftLock = { 0, 1 } }
	for k, range in limits do
		local value = settings[k]
		if typeof(value) == "number" and value == value then
			(profile.Settings :: any)[k] = math.clamp(value, range[1], range[2])
		end
	end
	touch(player)
end

-- Stores a class's starting primary. Only the class's own primaries are accepted, and its alternative
-- only once the class has reached level 3. Returns whether the choice was stored.
function DataService.setLoadout(player: Player, classId: any, weaponId: any): boolean
	local profile = profiles[player]
	local class = Classes.get(classId)
	if not profile or not class or typeof(weaponId) ~= "string" then
		return false
	end
	local allowed = weaponId == class.Primary or (weaponId == class.AltPrimary and DataService.classLevel(player, class.Id) >= 3)
	if not allowed then
		return false
	end
	profile.Loadout[class.Id] = weaponId
	touch(player)
	return true
end

function DataService.chosenPrimary(player: Player, classId: string): string?
	local profile = profiles[player]
	local hero = Classes.resolve(classId) or classId
	return profile and profile.Loadout[hero]
end

-- Exposed for the tests: a stored profile (any version) as this version reads it.
DataService.reconcile = reconcile

local started = false
function DataService.init()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(player)
		DataService.load(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(DataService.load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		DataService.save(player)
		profiles[player] = nil
		dirty[player] = nil
	end)
	game:BindToClose(function()
		if RunService:IsStudio() then
			return
		end
		for _, player in Players:GetPlayers() do
			task.spawn(DataService.save, player)
		end
		task.wait(3)
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				task.spawn(DataService.save, player)
			end
		end
	end)
end

return DataService
