-- Hero trees (docs/DESIGN.md "Progression"): permanent, saved bonuses each hero earns between runs, in
-- the roguelite way: every run, won or lost, gives the hero XP; every hero level gives one tree point;
-- points are spent (and can be taken back for free) in the lobby, and what they buy applies to every run
-- with that hero.
--
-- Each hero's tree has three branches of four tiers: its weapon (its own), Mettle (survival) and Fortune
-- (the run itself: skills, embers, power cards). A node needs a rank in the node above it; tiers have
-- 3, 2, 2 and 1 ranks, so a full tree costs 24 points and level 20 gives 19: no hero has everything.
--
-- What a node gives, per rank (`Each`) or rank by rank (`Ranks`, cumulative):
--   Stats: stat names as in Config.Perks (multipliers compound per rank, additive stats add up);
--   Hooks: card effects (Config.Perks "Hooks"), looked up by PlayerStats.hook like a card's;
--   Run:   StartEmbers (embers at the start of each run), StartCard (free random hero cards at the start
--          of each run), DraftChoices (more cards to choose from in each draft), FreeRerolls (free
--          rerolls in each draft).
-- Plain data plus pure helpers, shared by the lobby UI, the lobby and match servers and the tests.
local Talents = {}

export type Effect = { Stats: { [string]: number }?, Hooks: { [string]: any }?, Run: { [string]: number }? }
export type Node = {
	Id: string,
	Name: string,
	MaxRank: number,
	Text: string, -- what one rank gives (or, with Ranks, what the node gives in all)
	Each: Effect?,
	Ranks: { Effect }?,
}
export type Branch = { Name: string, Blurb: string, Nodes: { Node } }
export type Tree = { Branches: { Branch } }
export type Effects = { Stats: { [string]: number }, Hooks: { [string]: any }, Run: { [string]: number } }

Talents.MaxLevel = 20
Talents.RunKeys = { "StartEmbers", "StartCard", "DraftChoices", "FreeRerolls" }

-- Tree points a hero has at `level` (one per level after the first).
function Talents.points(level: number): number
	return math.max(0, math.floor(level) - 1)
end

local function weapon(name: string, blurb: string, nodes: { Node }): Branch
	return { Name = name, Blurb = blurb, Nodes = nodes }
end

-- The two branches every hero shares.
local METTLE: Branch = {
	Name = "Mettle",
	Blurb = "Staying on your feet.",
	Nodes = {
		{ Id = "S1", Name = "Hardened", MaxRank = 3, Text = "+8 max health.", Each = { Stats = { MaxHealth = 8 } } },
		{ Id = "S2", Name = "Thick Hide", MaxRank = 2, Text = "Take 4% less damage.", Each = { Stats = { DamageTaken = 0.96 } } },
		{
			Id = "S3",
			Name = "Field Medicine",
			MaxRank = 2,
			Text = "Remedies heal 10% more; you revive squadmates 12% faster.",
			Each = { Stats = { MedHealing = 1.1, ReviveSpeed = 1.12 } },
		},
		{
			Id = "S4",
			Name = "Second Wind",
			MaxRank = 1,
			Text = "Once per act, you get back up by yourself 4 s after going down.",
			Each = { Hooks = { SecondWind = 4 } },
		},
	},
}

local FORTUNE: Branch = {
	Name = "Fortune",
	Blurb = "A better start to every run.",
	Nodes = {
		{
			Id = "F1",
			Name = "Quick Study",
			MaxRank = 3,
			Text = "Both skills recharge 5% faster.",
			Each = { Stats = { CooldownQ = 0.95, CooldownF = 0.95 } },
		},
		{
			Id = "F2",
			Name = "Ember Purse",
			MaxRank = 2,
			Text = "Start every run with 40 embers; gather 5% more.",
			Each = { Stats = { ScripGain = 1.05 }, Run = { StartEmbers = 40 } },
		},
		{
			Id = "F3",
			Name = "Fortune's Favour",
			MaxRank = 2,
			Text = "Rank 1: one more power card to choose from in every draft. Rank 2: the first reroll in every draft is free.",
			Ranks = { { Run = { DraftChoices = 1 } }, { Run = { FreeRerolls = 1 } } },
		},
		{
			Id = "F4",
			Name = "Head Start",
			MaxRank = 1,
			Text = "Start every run holding a random power card for this hero.",
			Each = { Run = { StartCard = 1 } },
		},
	},
}

local function tree(own: Branch): Tree
	return { Branches = { own, METTLE, FORTUNE } }
end

Talents.Trees = {
	Breaker = tree(weapon("Steel", "The buster sword and the ground it breaks.", {
		{ Id = "W1", Name = "Honed Edge", MaxRank = 3, Text = "+5% melee damage.", Each = { Stats = { MeleeDamage = 1.05 } } },
		{ Id = "W2", Name = "Bloodied Steel", MaxRank = 2, Text = "Melee kills heal 3.", Each = { Stats = { MeleeKillHeal = 3 } } },
		{
			Id = "W3",
			Name = "Earthbreaker",
			MaxRank = 2,
			Text = "Earthsplitter reaches 15% further and recharges 8% faster.",
			Each = { Stats = { AbilityRange = 1.15, CooldownQ = 0.92 } },
		},
		{ Id = "W4", Name = "Blood Price", MaxRank = 1, Text = "Heal 3% of the damage you deal.", Each = { Hooks = { Lifesteal = 0.03 } } },
	})),
	Ranger = tree(weapon("Hunt", "The longbow, the draw and the head.", {
		{ Id = "W1", Name = "Broadheads", MaxRank = 3, Text = "+5% ranged damage.", Each = { Stats = { GunDamage = 1.05 } } },
		{ Id = "W2", Name = "Strong Draw", MaxRank = 2, Text = "Draw 8% faster.", Each = { Stats = { DrawSpeed = 1.08 } } },
		{ Id = "W3", Name = "Eagle Eye", MaxRank = 2, Text = "+8% headshot damage.", Each = { Stats = { HeadshotDamage = 1.08 } } },
		{
			Id = "W4",
			Name = "Finishing Shot",
			MaxRank = 1,
			Text = "+30% damage to Hollow under 30% health.",
			Each = { Hooks = { Executioner = { 0.3, 1.3 } } },
		},
	})),
	Knight = tree(weapon("Oath", "Sword, shield and the parry.", {
		{ Id = "W1", Name = "Tempered Blade", MaxRank = 3, Text = "+5% melee damage.", Each = { Stats = { MeleeDamage = 1.05 } } },
		{
			Id = "W2",
			Name = "Shield Wall",
			MaxRank = 2,
			Text = "The raised shield lets 15% less through and costs 10% less stamina.",
			Each = { Stats = { ShieldResist = 0.85, BlockCost = 0.9 } },
		},
		{ Id = "W3", Name = "Riposte", MaxRank = 2, Text = "The parry window is 20% longer.", Each = { Stats = { ParryWindow = 1.2 } } },
		{
			Id = "W4",
			Name = "Front Line",
			MaxRank = 1,
			Text = "+20% damage to Hollow within 12 studs.",
			Each = { Hooks = { CloseQuarters = { 12, 1.2 } } },
		},
	})),
	Arcanist = tree(weapon("Runes", "The staff, its bolts and its mana.", {
		{ Id = "W1", Name = "Focused Runes", MaxRank = 3, Text = "+5% spell damage.", Each = { Stats = { GunDamage = 1.05 } } },
		{ Id = "W2", Name = "Deep Well", MaxRank = 2, Text = "+12% mana.", Each = { Stats = { ManaMax = 1.12 } } },
		{ Id = "W3", Name = "Flowing Mana", MaxRank = 2, Text = "Mana refills 12% faster.", Each = { Stats = { ManaRegen = 1.12 } } },
		{
			Id = "W4",
			Name = "Chain Reaction",
			MaxRank = 1,
			Text = "15% of your kills burst, dealing 70 damage within 9 studs.",
			Each = { Hooks = { KillExplode = { 0.15, 70, 9 } } },
		},
	})),
	Cleric = tree(weapon("Faith", "The crossbow and the healing light.", {
		{ Id = "W1", Name = "Blessed Bolts", MaxRank = 3, Text = "+5% ranged damage.", Each = { Stats = { GunDamage = 1.05 } } },
		{ Id = "W2", Name = "Swift Rites", MaxRank = 2, Text = "Reload 8% faster.", Each = { Stats = { ReloadSpeed = 1.08 } } },
		{
			Id = "W3",
			Name = "Mender",
			MaxRank = 2,
			Text = "Your skills heal 12% more.",
			Each = { Stats = { AbilityHealing = 1.12 } },
		},
		{
			Id = "W4",
			Name = "Lay on Hands",
			MaxRank = 1,
			Text = "Reviving shields you both: 30% less damage for 5 s.",
			Each = { Hooks = { Guardian = { 5, 0.7 } } },
		},
	})),
	Gunslinger = tree(weapon("Powder", "The twin flintlocks.", {
		{ Id = "W1", Name = "Hot Loads", MaxRank = 3, Text = "+5% ranged damage.", Each = { Stats = { GunDamage = 1.05 } } },
		{ Id = "W2", Name = "Practised Reload", MaxRank = 2, Text = "Reload 8% faster.", Each = { Stats = { ReloadSpeed = 1.08 } } },
		{
			Id = "W3",
			Name = "Steady Hands",
			MaxRank = 2,
			Text = "10% less recoil; +5% headshot damage.",
			Each = { Stats = { Recoil = 0.9, HeadshotDamage = 1.05 } },
		},
		{ Id = "W4", Name = "Ammo Siphon", MaxRank = 1, Text = "Kills put a ball back in your pistols.", Each = { Hooks = { KillAmmo = 1 } } },
	})),
}

-- A hero's tree (old class ids are not resolved here; pass the hero id).
function Talents.tree(heroId: any): Tree?
	return if typeof(heroId) == "string" then Talents.Trees[heroId] else nil
end

-- The node `nodeId` of a hero's tree, its branch index and its tier (1-4).
function Talents.node(heroId: any, nodeId: any): (Node?, number, number)
	local t = Talents.tree(heroId)
	if not t or typeof(nodeId) ~= "string" then
		return nil, 0, 0
	end
	for b, branch in t.Branches do
		for tier, node in branch.Nodes do
			if node.Id == nodeId then
				return node, b, tier
			end
		end
	end
	return nil, 0, 0
end

-- Points spent in `ranks` ({ [nodeId] = rank }).
function Talents.spent(ranks: { [string]: number }): number
	local total = 0
	for _, rank in ranks do
		total += rank
	end
	return total
end

-- Whether one more rank of `nodeId` can be bought with `points` tree points, and if not, why.
function Talents.canBuy(heroId: string, ranks: { [string]: number }, nodeId: string, points: number): (boolean, string?)
	local node, b, tier = Talents.node(heroId, nodeId)
	if not node then
		return false, "There is no such node."
	end
	local rank = ranks[nodeId] or 0
	if rank >= node.MaxRank then
		return false, node.Name .. " is at its top rank."
	end
	if tier > 1 then
		local above = (Talents.tree(heroId) :: Tree).Branches[b].Nodes[tier - 1]
		if (ranks[above.Id] or 0) < 1 then
			return false, "Take " .. above.Name .. " first."
		end
	end
	if Talents.spent(ranks) >= points then
		return false, "No tree points left: level this hero up in runs."
	end
	return true, nil
end

-- A clean copy of saved ranks: unknown nodes and ranks out of range dropped, nodes cut off from the top of
-- their branch removed, and everything cleared if more points are spent than `points` (a profile edited
-- elsewhere, or a tree that changed shape).
function Talents.sanitize(heroId: string, saved: any, points: number): { [string]: number }
	local t = Talents.tree(heroId)
	local out: { [string]: number } = {}
	if not t or typeof(saved) ~= "table" then
		return out
	end
	for _, branch in t.Branches do
		for _, node in branch.Nodes do
			local rank = saved[node.Id]
			if typeof(rank) ~= "number" or rank ~= rank or rank < 1 then
				break -- the rest of the branch hangs off this node
			end
			out[node.Id] = math.min(node.MaxRank, math.floor(rank))
		end
	end
	if Talents.spent(out) > points then
		return {}
	end
	return out
end

-- Which stats add up rather than multiply: Config.Perks.Additive (read lazily, so this module stays plain
-- data for the offline tests, which pass their own).
local additiveStats: { [string]: boolean }? = nil
local function defaultAdditive(name: string): boolean
	if not additiveStats then
		local ok, perks = pcall(function()
			return require((script :: any).Parent.Perks) :: any
		end)
		additiveStats = if ok and typeof(perks) == "table" and typeof(perks.Additive) == "table" then perks.Additive else {}
	end
	return (additiveStats :: any)[name] == true
end

local function addEffect(out: Effects, effect: Effect, times: number, isAdditive: (string) -> boolean)
	for name, value in effect.Stats or {} do
		if isAdditive(name) then
			out.Stats[name] = (out.Stats[name] or 0) + value * times
		else
			out.Stats[name] = (out.Stats[name] or 1) * value ^ times
		end
	end
	for name, value in effect.Hooks or {} do
		out.Hooks[name] = value
	end
	for name, value in effect.Run or {} do
		out.Run[name] = (out.Run[name] or 0) + value * times
	end
end

-- What a hero's ranks add up to. `isAdditive` defaults to Config.Perks.Additive.
function Talents.effects(heroId: string, ranks: { [string]: number }, isAdditive: ((string) -> boolean)?): Effects
	local additive = isAdditive or defaultAdditive
	local out: Effects = { Stats = {}, Hooks = {}, Run = {} }
	local t = Talents.tree(heroId)
	if not t then
		return out
	end
	for _, branch in t.Branches do
		for _, node in branch.Nodes do
			local rank = math.min(ranks[node.Id] or 0, node.MaxRank)
			if rank > 0 then
				if node.Each then
					addEffect(out, node.Each, rank, additive)
				end
				if node.Ranks then
					for i = 1, rank do
						if node.Ranks[i] then
							addEffect(out, node.Ranks[i], 1, additive)
						end
					end
				end
			end
		end
	end
	return out
end

-- Ranks to and from the "W1:3,S1:2" form the profile attributes use.
function Talents.encode(ranks: { [string]: number }): string
	local parts = {}
	for id, rank in ranks do
		if rank > 0 then
			table.insert(parts, id .. ":" .. rank)
		end
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

function Talents.decode(text: any): { [string]: number }
	local out: { [string]: number } = {}
	if typeof(text) ~= "string" then
		return out
	end
	for id, rank in string.gmatch(text, "(%w+):(%d+)") do
		out[id] = tonumber(rank) :: number
	end
	return out
end

return Talents
