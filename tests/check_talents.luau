-- Offline check of the hero trees (Shared.Config.Talents): every hero has one of the agreed shape, every
-- stat and card effect a node names is one the game knows, buying follows the rules, saved ranks are
-- cleaned, and the bonuses add up as the descriptions say. Run from the repository root:
--   lune run tests/check_talents.luau
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

-- Config modules use Roblox types (Color3) and find their siblings through script.Parent: load them in a
-- small Roblox-like environment, as tests/validate.luau does.
local environment = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Enum = roblox.Enum,
	math = math,
	string = string,
	table = table,
	pairs = pairs,
	ipairs = ipairs,
	next = next,
	pcall = pcall,
	typeof = typeof,
	tostring = tostring,
	tonumber = tonumber,
	type = type,
	setmetatable = setmetatable,
}
local modules: { [string]: any } = {}
local function loadModule(path: string): any
	if modules[path] then
		return modules[path]
	end
	local env = table.clone(environment)
	local folder = string.match(path, "^(.*)/[^/]+$") or "."
	env.script = {
		Parent = setmetatable({}, {
			__index = function(_, name)
				return { __path = folder .. "/" .. name .. ".luau" }
			end,
		}),
	}
	env.require = function(target)
		return loadModule(target.__path)
	end
	local chunk = luau.load(fs.readFile(path), { debugName = path, environment = env })
	modules[path] = chunk()
	return modules[path]
end

local Talents = loadModule("src/shared/Config/Talents.luau")
local Classes = loadModule("src/shared/Config/Classes.luau")
local Perks = loadModule("src/shared/Config/Perks.luau")

local failures: { string } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end
local function near(a: number?, b: number): boolean
	return a ~= nil and math.abs(a - b) < 1e-6
end
local function isAdditive(name: string): boolean
	return Perks.Additive[name] == true
end

-- The stats and card effects the game knows: whatever the cards and heroes already use, plus the additive
-- list.
local knownStats: { [string]: boolean } = {}
local knownHooks: { [string]: boolean } = {}
for name in Perks.Additive do
	knownStats[name] = true
end
for _, perk in Perks.List or {} do
	for name in perk.Stats or {} do
		knownStats[name] = true
	end
	for name in perk.Hooks or {} do
		knownHooks[name] = true
	end
end
for _, id in Classes.Order do
	for name in Classes[id].Innate.Stats do
		knownStats[name] = true
	end
end
check(next(knownHooks) ~= nil, "found no card effects in Config.Perks (Perks.List missing?)")

local runKeys = {}
for _, key in Talents.RunKeys do
	runKeys[key] = true
end

for _, heroId in Classes.Order do
	local tree = Talents.tree(heroId)
	check(tree ~= nil, heroId .. " has no tree")
	if not tree then
		continue
	end
	check(#tree.Branches == 3, heroId .. " should have three branches")
	local ids = {}
	local total = 0
	for b, branch in tree.Branches do
		check(typeof(branch.Name) == "string" and #branch.Name > 0, heroId .. " branch " .. b .. " has no name")
		check(#branch.Nodes == 4, string.format("%s's %s branch should have four tiers", heroId, branch.Name))
		for tier, node in branch.Nodes do
			local where = string.format("%s %s", heroId, node.Id)
			check(not ids[node.Id], where .. " is listed twice")
			ids[node.Id] = true
			check(node.MaxRank == ({ 3, 2, 2, 1 })[tier], string.format("%s should have %d ranks", where, ({ 3, 2, 2, 1 })[tier]))
			check(typeof(node.Name) == "string" and #node.Name > 0 and typeof(node.Text) == "string" and #node.Text > 0, where .. " needs a name and text")
			check(node.Each ~= nil or node.Ranks ~= nil, where .. " gives nothing")
			local effects = {}
			if node.Each then
				table.insert(effects, node.Each)
			end
			for _, e in node.Ranks or {} do
				table.insert(effects, e)
			end
			for _, effect in effects do
				for name in effect.Stats or {} do
					check(knownStats[name], string.format("%s uses the unknown stat %s", where, name))
				end
				for name in effect.Hooks or {} do
					check(knownHooks[name], string.format("%s uses the unknown card effect %s", where, name))
				end
				for name in effect.Run or {} do
					check(runKeys[name], string.format("%s uses the unknown run bonus %s", where, name))
				end
			end
			total += node.MaxRank
		end
	end
	check(total > Talents.points(Talents.MaxLevel), string.format("%s's tree (%d ranks) should cost more than the %d points of a top-level hero", heroId, total, Talents.points(Talents.MaxLevel)))
end

-- Buying: in order down a branch, within the points, up to the top rank.
local ranks: { [string]: number } = {}
check(not Talents.canBuy("Breaker", ranks, "W2", 5), "W2 must need W1 first")
check(Talents.canBuy("Breaker", ranks, "W1", 5), "W1 should be buyable with points")
check(not Talents.canBuy("Breaker", ranks, "W1", 0), "nothing is buyable without points")
check(not Talents.canBuy("Breaker", ranks, "Nope", 5), "an unknown node must not be buyable")
check(not Talents.canBuy("Wizard", ranks, "W1", 5), "an unknown hero has no tree")
ranks.W1 = 3
check(not Talents.canBuy("Breaker", ranks, "W1", 9), "W1 is at its top rank")
check(Talents.canBuy("Breaker", ranks, "W2", 9), "W2 opens once W1 has a rank")
check(not Talents.canBuy("Breaker", ranks, "W2", 3), "three points are spent already")

-- Cleaning saved ranks.
local clean = Talents.sanitize("Ranger", { W1 = 2, W2 = 9, W4 = 1, X9 = 3, S2 = 1, F1 = 1.7 }, 19)
check(clean.W1 == 2 and clean.W2 == 2, "ranks should be kept and capped at the top rank")
check(clean.W4 == nil, "W4 without W3 hangs off nothing and must go")
check(clean.X9 == nil, "unknown nodes must go")
check(clean.S2 == nil, "S2 without S1 must go")
check(clean.F1 == 1, "fractional ranks round down")
check(next(Talents.sanitize("Ranger", { W1 = 3, W2 = 2 }, 4)) == nil, "a tree over its points is cleared")
check(next(Talents.sanitize("Ranger", "junk", 19)) == nil, "junk saves give an empty tree")

-- Bonuses.
local e = Talents.effects("Knight", { S1 = 3, S2 = 2, S3 = 1, S4 = 1, F1 = 3, F2 = 2, F3 = 2, F4 = 1, W1 = 1 }, isAdditive)
check(near(e.Stats.MaxHealth, 24), "three ranks of Hardened should give +24 health (additive), got " .. tostring(e.Stats.MaxHealth))
check(near(e.Stats.DamageTaken, 0.96 ^ 2), "two ranks of Thick Hide should compound")
check(near(e.Stats.CooldownQ, 0.95 ^ 3) and near(e.Stats.CooldownF, 0.95 ^ 3), "Quick Study should cut both cooldowns")
check(near(e.Stats.ScripGain, 1.05 ^ 2) and e.Run.StartEmbers == 80, "Ember Purse: 80 embers and +10%")
check(e.Run.DraftChoices == 1 and e.Run.FreeRerolls == 1 and e.Run.StartCard == 1, "Fortune's Favour and Head Start run bonuses")
check(e.Hooks.SecondWind == 4, "Second Wind should give the SecondWind effect")
check(near(e.Stats.MeleeDamage, 1.05), "one rank of Tempered Blade")
local f = Talents.effects("Knight", { F3 = 1 }, isAdditive)
check(f.Run.DraftChoices == 1 and f.Run.FreeRerolls == nil, "rank 1 of Fortune's Favour gives only the extra choice")

-- The attribute form.
local text = Talents.encode({ W1 = 3, S1 = 1, F2 = 0 })
check(text == "S1:1,W1:3", "encode should sort and skip empty nodes, got " .. text)
local back = Talents.decode(text)
check(back.W1 == 3 and back.S1 == 1 and back.F2 == nil, "decode should read encode's form back")
check(Talents.points(1) == 0 and Talents.points(20) == 19, "one point per level after the first")

if #failures > 0 then
	for _, message in failures do
		print("FAIL " .. message)
	end
	process.exit(1)
end
print(string.format("Talent checks passed: %d heroes, %d points at level %d", #Classes.Order, Talents.points(Talents.MaxLevel), Talents.MaxLevel))
