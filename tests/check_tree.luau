-- Real-server check of the hero trees' server side: the profile buys ranks in order and within the hero's
-- points, takes them all back, publishes what the lobby shows; a run applies the bonuses (stats and card
-- effects through PlayerStats) and Head Start's free card (PerkService). The servers have no players, so
-- a stand-in object plays the player for DataService, and a bot-like model owns the run stats.
--   python3 tools/run_luau.py --universe-id 10788843794 --place-id 72664042853100 --timeout 200 tests/check_tree.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Systems = ServerScriptService.Server.Systems
local DataService = require(Systems.DataService) :: any
local PlayerStats = require(Systems.PlayerStats) :: any
local PerkService = require(Systems.PerkService) :: any
local Talents = require(ReplicatedStorage.Shared.Config.Talents) :: any

local failures: { string } = {}
local report: { [string]: any } = {}
local function check(ok: any, message: string)
	if not ok then
		table.insert(failures, message)
	end
end

-- A stand-in player: DataService only reads UserId and Parent and sets attributes (a negative id keeps
-- the profile in memory, as for a Studio test player).
local attributes: { [string]: any } = {}
local player: any = {
	UserId = -7,
	Parent = game,
	Name = "TreeTester",
	SetAttribute = function(_, name, value)
		attributes[name] = value
	end,
	GetAttribute = function(_, name)
		return attributes[name]
	end,
}
DataService.load(player)
check(attributes.ProfileLoaded == true, "the stand-in profile did not load")
check(attributes.TalentPoints_Breaker == 0, "a new hero should have no tree points, has " .. tostring(attributes.TalentPoints_Breaker))

-- Five levels: five points.
local xp = 0
for level = 1, 5 do
	xp += DataService.xpForLevel(level)
end
DataService.addXP(player, "Breaker", xp)
check(DataService.classLevel(player, "Breaker") == 6, "the Breaker should be level 6")
check(attributes.TalentPoints_Breaker == 5, "level 6 should give 5 points, shows " .. tostring(attributes.TalentPoints_Breaker))

local ok, why = DataService.spendTalent(player, "Breaker", "W2")
check(not ok and typeof(why) == "string" and string.find(why, "Honed Edge") ~= nil, "W2 before W1 should be refused, naming Honed Edge: " .. tostring(why))
for i = 1, 3 do
	ok, why = DataService.spendTalent(player, "Breaker", "W1")
	check(ok, "rank " .. i .. " of W1 refused: " .. tostring(why))
end
ok, why = DataService.spendTalent(player, "Breaker", "W1")
check(not ok, "a fourth rank of W1 should be refused")
ok = DataService.spendTalent(player, "Vanguard", "W2") -- the old class id counts for the Breaker
check(ok, "spending through the old class id should reach the Breaker's tree")
ok = DataService.spendTalent(player, "Breaker", "S1")
check(ok, "S1 should be buyable with the fifth point")
ok, why = DataService.spendTalent(player, "Breaker", "W2")
check(not ok and typeof(why) == "string" and string.find(why, "points") ~= nil, "no points should be left: " .. tostring(why))
check(attributes.Talents_Breaker == "S1:1,W1:3,W2:1", "the lobby should see S1:1,W1:3,W2:1, sees " .. tostring(attributes.Talents_Breaker))
check(attributes.TalentPoints_Breaker == 0, "all points spent")
report.afterSpending = attributes.Talents_Breaker
local ranks = DataService.talents(player, "Breaker")
check(ranks.W1 == 3 and ranks.W2 == 1 and ranks.S1 == 1, "talents() should return the ranks")
ranks.W1 = 99
check(DataService.talents(player, "Breaker").W1 == 3, "talents() must hand out a copy")
check(next(DataService.talents(player, "Ranger")) == nil, "the Ranger's tree is separate")
check(not DataService.spendTalent(player, "Wizard", "W1"), "an unknown hero must be refused")

-- The bonuses in a run.
local owner = Instance.new("Model")
owner.Name = "TreeOwner"
PlayerStats.setClass(owner, "Breaker")
local effects = Talents.effects("Breaker", DataService.talents(player, "Breaker"))
PlayerStats.setTalents(owner, effects.Stats, effects.Hooks)
local melee = PlayerStats.get(owner, "MeleeDamage")
local health = PlayerStats.get(owner, "MaxHealth")
check(math.abs(melee - 1.05 ^ 3) < 1e-6, string.format("three ranks of Honed Edge should give x%.4f melee damage, got %.4f", 1.05 ^ 3, melee))
report.stats = string.format("MeleeDamage %.4f, MaxHealth %d, MeleeKillHeal %d", melee, health, PlayerStats.get(owner, "MeleeKillHeal"))
check(PlayerStats.get(owner, "MeleeKillHeal") >= 3, "Bloodied Steel should add 3 health per melee kill")
-- Card effects from the tree, alongside cards.
PlayerStats.setTalents(owner, {}, { SecondWind = 4 })
check(PlayerStats.hook(owner, "SecondWind") == 4, "the tree's Second Wind should be a card effect")
check(PlayerStats.hook(owner, "Phoenix") == nil, "effects the tree doesn't give stay off")
-- Head Start: a free random card for the hero.
pcall(function()
	PerkService.init({
		Infected = { Killed = Instance.new("BindableEvent") },
		Run = { act = function()
			return 1
		end },
		Scrip = { add = function() end, spend = function()
			return true
		end },
	})
end)
local card = PerkService.grantRandom(owner)
check(typeof(card) == "string" and PlayerStats.hasPerk(owner, card), "Head Start should hand over a card the hero can hold")
report.freeCard = card
PerkService.setTreeDraft(owner, 1, 1)

-- Taking everything back.
check(DataService.resetTalents(player, "Breaker"), "reset refused")
check(attributes.TalentPoints_Breaker == 5 and attributes.Talents_Breaker == "", "reset should give all five points back")
owner:Destroy()

report.failures = failures
report.passed = #failures == 0
return report
