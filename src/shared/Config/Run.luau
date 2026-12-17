-- The shape of a run (docs/DESIGN.md "A run" and "Acts"). Times in seconds.
local Run = {}

Run.ActNames = { "I", "II", "III", "IV", "V", "VI" }

-- Rounds per act and waves per round (act VI is the boss).
Run.Acts = {
	{ Rounds = 2, Waves = 1, New = { "Shambler" }, Threat = nil },
	{ Rounds = 3, Waves = 1, New = { "Runner", "Bloater", "Howler" }, Threat = "Weather" },
	{ Rounds = 3, Waves = 2, New = { "Spitter", "Binder" }, Threat = "PowerFail" },
	{ Rounds = 3, Waves = 2, New = { "Ripper", "Brute" }, Threat = "Bleeding" },
	{ Rounds = 3, Waves = 2, New = { "Leech" }, Threat = "Shrouded" },
	{ Rounds = 1, Waves = 1, New = {}, Threat = "Rot" },
}

-- Health multiplier of the infected per act.
Run.HealthScale = { 1, 1.3, 1.7, 2.2, 2.8, 3.4 }

-- Enemy mix per act: kind → weight (kinds that need a harder difficulty are filtered by Config.Enemies).
Run.Pools = {
	{ Shambler = 1 },
	{ Shambler = 6, Runner = 3, Bloater = 1, Howler = 0.6 },
	{ Shambler = 6, Runner = 3, Bloater = 1, Howler = 0.7, Spitter = 0.8, Binder = 0.5 },
	{ Shambler = 6, Runner = 3.5, Bloater = 1, Howler = 0.7, Spitter = 0.8, Binder = 0.6, Ripper = 0.5, Brute = 0.25 },
	{ Shambler = 6, Runner = 4, Bloater = 1.2, Howler = 0.8, Spitter = 1, Binder = 0.7, Ripper = 0.7, Brute = 0.35, Leech = 0.4 },
	{ Shambler = 6, Runner = 4, Bloater = 1, Spitter = 0.8, Ripper = 0.5, Brute = 0.25 },
}

-- Kills that end a wave: base + per wave of the run, × squad size factor.
Run.QuotaBase = 14
Run.QuotaPerWave = 3.2
Run.QuotaPerExtraPlayer = 0.45

Run.WaveBreak = 15
Run.FirstWaveDelay = 6 -- after a beacon lights
Run.NeglectTime = 120 -- to power the next beacon
Run.NeglectWarning = 30
Run.StalkerCostMultiplier = 2

Run.SupplyAfterRounds = { [5] = true, [10] = true, [14] = true }
Run.SupplyTime = 120

Run.BeaconCost = { 0, 1000, 2000, 3000, 4000, 6000 }
Run.EvacCost = 3000
Run.SquadCostScale = { 0.5, 0.7, 0.85, 1 }

Run.FinalSurgeTime = 150
Run.EvacBoardTime = 30
Run.EvacArriveTime = 12 -- the vehicle's flight in

Run.TrickleBetweenActs = 10 -- infected per minute while travelling

-- Scrip
Run.ScripPerRound = 60
Run.ScripPerRevive = 50
Run.DraftBurnScrip = 40
Run.RerollBase = 80
Run.RerollStep = 40

function Run.squadScale(players: number): number
	return Run.SquadCostScale[math.clamp(players, 1, 4)]
end

-- Rounds before act `act` starts (so the first round of act 1 is round 1).
function Run.roundsBefore(act: number): number
	local total = 0
	for i = 1, act - 1 do
		total += Run.Acts[i].Rounds
	end
	return total
end

function Run.totalRounds(): number
	return Run.roundsBefore(6) + Run.Acts[6].Rounds
end

return Run
