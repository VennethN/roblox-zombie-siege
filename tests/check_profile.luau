-- Offline checks of how saved diners are made, repaired and written (src/server/Systems/DataSchema.luau):
-- a new profile matches docs/CONTRACT.md, old or broken saves come back whole without unknown upgrades or
-- regulars, numbers stay whole and in range, and what is written to the DataStore can be stored and read
-- back. Run from the repository root:
--   lune run tests/check_profile.luau
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")
local Random = require("./lib/random")

-- A small loader like tests/lib/load.luau, plus a stand-in `game` whose ReplicatedStorage.Shared is
-- src/shared (DataSchema finds the configs there, as it does in Roblox).
local cache: { [string]: any } = {}
local load: (path: string) -> any

local function node(path: string): any
	return setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				return node(string.match(path, "^(.*)/[^/]+$") or ".")
			end
			if key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, name)
					return node(path .. "/" .. name)
				end
			end
			return node(path .. "/" .. key)
		end,
	})
end

local replicatedStorage = setmetatable({}, {
	__index = function(_, key)
		if key == "Shared" then
			return node("src/shared")
		end
		if key == "WaitForChild" or key == "FindFirstChild" then
			return function(_, name)
				return if name == "Shared" then node("src/shared") else nil
			end
		end
		return nil
	end,
})

local fakeGame = {
	GetService = function(_, name: string)
		assert(name == "ReplicatedStorage", "DataSchema should only need ReplicatedStorage, not " .. name)
		return replicatedStorage
	end,
}

local environment = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	Random = Random,
	game = fakeGame,
	math = math,
	string = string,
	table = table,
	utf8 = utf8,
	os = os,
	pairs = pairs,
	ipairs = ipairs,
	next = next,
	pcall = pcall,
	error = error,
	assert = assert,
	select = select,
	typeof = typeof,
	tostring = tostring,
	tonumber = tonumber,
	type = type,
	setmetatable = setmetatable,
	getmetatable = getmetatable,
	rawget = rawget,
	print = print,
	warn = print,
}

load = function(path: string): any
	local file = path .. ".luau"
	if cache[file] then
		return cache[file]
	end
	local env = table.clone(environment)
	env.script = node(path)
	env.require = function(target)
		return load(rawget(target, "__path"))
	end
	local chunk = luau.load(fs.readFile(file), { debugName = file, environment = env })
	local result = chunk()
	cache[file] = result
	return result
end

local DataSchema = load("src/server/Systems/DataSchema")
local Economy = load("src/shared/Config/Economy")
local Upgrades = load("src/shared/Config/Upgrades")
local Regulars = load("src/shared/Config/Regulars")

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local NOW = 1_700_000_000
local FIELDS = { "Version", "Name", "Coins", "XP", "Day", "Upgrades", "Regulars", "Stats", "Goals", "Best", "Created" }

-- A new profile, as docs/CONTRACT.md describes it
local fresh = DataSchema.new("Ada", NOW)
check(fresh.Name == "Ada's Diner", "a new diner should be called Ada's Diner, not " .. tostring(fresh.Name))
check(fresh.Coins == Economy.Start.Coins, "a new profile should start with Economy.Start.Coins")
check(fresh.XP == 0 and fresh.Day == 1, "a new profile should have no XP and play day 1 next")
check(fresh.Version == Economy.ProfileVersion and fresh.Created == NOW, "new profile version or created time off")
for _, field in { "Upgrades", "Regulars", "Stats", "Goals" } do
	check(typeof(fresh[field]) == "table" and count(fresh[field]) == 0, "a new profile should have empty " .. field)
end
check(typeof(fresh.Best) == "table" and fresh.Best.DayTips == 0 and fresh.Best.Score == 0, "a new profile's records should be 0")
for _, field in FIELDS do
	check(fresh[field] ~= nil, "a new profile has no " .. field)
end
check(count(fresh) == #FIELDS, "a new profile has fields the contract doesn't list")
check(DataSchema.new("", NOW).Name == "Your Diner" and DataSchema.new("   ", NOW).Name == "Your Diner", "a blank display name should give Your Diner")

-- Two new profiles share no tables
local other = DataSchema.new("Bo", NOW)
other.Upgrades.plants = true
other.Best.Score = 50
check(fresh.Upgrades.plants == nil and fresh.Best.Score == 0, "new profiles should not share tables")

-- Anything that isn't a table gives a new profile
for _, junk in { nil, 5, "profile", true } do
	local profile = DataSchema.reconcile(junk, "Bram", NOW)
	check(profile.Name == "Bram's Diner" and profile.Coins == Economy.Start.Coins and profile.Day == 1, "a junk save should give a new profile")
end

-- A partial save keeps what it has and gets the rest from the default
local partial = DataSchema.reconcile({ Coins = 512, XP = 1200, Name = "The Chrome Spoon" }, "Cora", NOW)
check(partial.Coins == 512 and partial.XP == 1200 and partial.Name == "The Chrome Spoon", "a partial save lost its coins, XP or name")
check(partial.Day == 1 and count(partial.Upgrades) == 0 and count(partial.Regulars) == 0, "a partial save should get the default day, upgrades and regulars")
check(partial.Best.DayTips == 0 and partial.Best.Score == 0 and partial.Created == NOW, "a partial save should get default records and created time")

-- Unknown ids are dropped, bad numbers repaired
local messy = DataSchema.reconcile({
	Version = 0,
	Name = "   ",
	Coins = -40,
	XP = 0 / 0,
	Day = 0,
	Upgrades = { grill_six = true, plants = true, rocket_grill = true, posters = false, seats_6 = "yes" },
	Regulars = {
		gus = { Visits = 3, Points = 251.7, Best = 96 },
		pip = { Visits = -2, Points = 0 / 0, Best = "lots" },
		nobody = { Visits = 5, Points = 500, Best = 90 },
		reuben = "a friend",
		mae = { Visits = 2.9, Points = math.huge, Best = 400 },
	},
	Stats = { Served = 4, OrdersTaken = -2, Weird = 0 / 0, [5] = 3 },
	Goals = { first_order = true, first_serve = false, retired_goal = true },
	Best = { DayTips = 120.6, Score = 140 },
	Created = "yesterday",
	Lock = { JobId = "abc", Time = NOW },
	Future = { Thing = 1 },
}, "Dell", NOW)
check(messy.Name == "Dell's Diner", "a blank name should become the default")
check(messy.Coins == 0 and messy.XP == 0 and messy.Day == 1 and messy.Version == Economy.ProfileVersion, "bad coins, XP, day or version not repaired")
check(messy.Upgrades.grill_six == true and messy.Upgrades.plants == true, "known upgrades should be kept")
check(messy.Upgrades.rocket_grill == nil and messy.Upgrades.posters == nil and messy.Upgrades.seats_6 == nil, "unknown or unowned upgrades should be dropped")
check(messy.Regulars.gus and messy.Regulars.gus.Visits == 3 and messy.Regulars.gus.Points == 251 and messy.Regulars.gus.Best == 96, "a good regular record should be kept (points whole)")
check(messy.Regulars.pip == nil, "a regular with no visits and no points should be dropped")
check(messy.Regulars.nobody == nil, "a regular Config.Regulars doesn't know should be dropped")
check(messy.Regulars.reuben == nil, "a broken regular record should be dropped")
check(messy.Regulars.mae and messy.Regulars.mae.Visits == 2 and messy.Regulars.mae.Points == 0 and messy.Regulars.mae.Best == 400, "regular numbers should be whole and finite")
check(messy.Stats.Served == 4 and messy.Stats.OrdersTaken == 0 and messy.Stats.Weird == nil and messy.Stats[5] == nil, "stats should be finite, not negative and named")
check(messy.Goals.first_order == true and messy.Goals.first_serve == nil and messy.Goals.retired_goal == true, "goals should keep the done ones")
check(messy.Best.DayTips == 120 and messy.Best.Score == 100, "records should be whole tips and a score of at most 100")
check(messy.Created == NOW, "a broken created time should be now")
check((messy :: any).Lock == nil, "the session lock should never be part of the profile")
check((messy :: any).Future and (messy :: any).Future.Thing == 1, "unknown top-level fields should be kept")

-- A list of upgrade ids (an older way of saving a set) is read too
local listed = DataSchema.reconcile({ Upgrades = { "grill_six", "bogus", "heat_lamp" } }, "Eve", NOW)
check(listed.Upgrades.grill_six == true and listed.Upgrades.heat_lamp == true and listed.Upgrades.bogus == nil, "a list of upgrade ids should be read as a set")

-- Every upgrade and regular the configs know survives
local everything = { Upgrades = {}, Regulars = {} }
for _, upgrade in Upgrades.List do
	everything.Upgrades[upgrade.Id] = true
end
for _, regular in Regulars.List do
	everything.Regulars[regular.Id] = { Visits = 1, Points = 80, Best = 80 }
end
local all = DataSchema.reconcile(everything, "Fay", NOW)
check(count(all.Upgrades) == #Upgrades.List, "every known upgrade should be kept")
check(count(all.Regulars) == #Regulars.List, "every known regular should be kept")

-- Long names are cut, not reset
local long = DataSchema.reconcile({ Name = string.rep("é", 150) }, "Greta", NOW)
check(utf8.len(long.Name) == DataSchema.MaxNameLength, "a long name should be cut to " .. DataSchema.MaxNameLength .. " characters")
local longDefault = DataSchema.new(string.rep("x", 200), NOW)
check(utf8.len(longDefault.Name) == DataSchema.MaxNameLength, "a long display name should be cut too")
local bad = DataSchema.reconcile({ Name = "\255\254" }, "Hugo", NOW)
check(bad.Name == "Hugo's Diner", "a name that isn't UTF-8 should become the default")

-- What is written can be stored, and reads back the same
local weird = DataSchema.new("Hal", NOW) :: any
weird.Coins = 0 / 0
weird.Stats.Served = math.huge
weird.Upgrades.grill_six = true
weird.Regulars.gus = { Visits = 4, Points = 330, Best = 97 }
weird.Callback = function() end
weird.Mixed = { 1, 2, Name = "x" }
weird.Gappy = { [1] = "a", [3] = "c" }
local record = DataSchema.serialize(weird)
check(record.Coins == 0 and record.Stats.Served == 0, "serialize should turn NaN and infinity into 0")
check(record.Callback == nil, "serialize should leave out functions")
check(record.Mixed["1"] == 1 and record.Mixed.Name == "x", "serialize should turn a mixed table into a dictionary")
check(record.Gappy["1"] == "a" and record.Gappy["3"] == "c", "serialize should turn a gapped list into a dictionary")
local encoded = serde.encode("json", record)
check(typeof(encoded) == "string" and #encoded > 0, "a serialized profile should encode as JSON")
local decoded = serde.decode("json", encoded)
local back = DataSchema.reconcile(decoded, "Hal", NOW)
check(back.Name == "Hal's Diner" and back.Coins == 0 and back.Day == 1, "a profile should read back as it was written")
check(back.Upgrades.grill_six == true and count(back.Upgrades) == 1, "upgrades should survive a save and load")
check(back.Regulars.gus and back.Regulars.gus.Visits == 4 and back.Regulars.gus.Points == 330 and back.Regulars.gus.Best == 97, "regulars should survive a save and load")
check(back.Best.DayTips == 0 and back.Best.Score == 0 and back.Created == NOW, "records should survive a save and load")
local emptyBack = DataSchema.reconcile(serde.decode("json", serde.encode("json", DataSchema.serialize(DataSchema.new("Ivy", NOW)))), "Ivy", NOW)
check(count(emptyBack.Upgrades) == 0 and count(emptyBack.Regulars) == 0 and count(emptyBack.Stats) == 0, "a new profile should read back empty")

if #failures > 0 then
	print(string.format("%d problem(s):", #failures))
	for _, message in failures do
		print("  - " .. message)
	end
	process.exit(1)
end
print("Profile checks passed")
