-- The kitchen stations and every number that sets how their timing feels (docs/DESIGN.md, "Stations").
-- Shared.Cooking turns these into what you see (a patty's colour, the fries' gold, the drop arm, the
-- pour) and Shared.Scoring into points, the same way on the server and the client.
local Stations = {}

Stations.Order = { "Register", "Grill", "Fryer", "Build", "Drinks" }
Stations.Names = {
	Register = "Order",
	Grill = "Grill",
	Fryer = "Fryer",
	Build = "Build",
	Drinks = "Drinks",
}
Stations.Emoji = { Register = "🧾", Grill = "🔥", Fryer = "🍟", Build = "🍔", Drinks = "🥤" }

-- GRILL. A patty has two sides; the side facing down cooks. Doneness of a side goes up by
-- Rate * patty Rate * heat per second: 0 is raw, Targets give the centre of each doneness, Burnt is
-- ruined. A side scores 100 at its target, 60 at Band from it, 0 at Zero from it (Shared.Scoring).
Stations.Grill = {
	Rate = 1 / 30, -- doneness per second for a beef patty on the base grill
	Targets = { Rare = 0.35, Medium = 0.6, Well = 0.85 },
	Band = 0.08,
	Zero = 0.3,
	Burnt = 1.1,
	HotGrill = 1.2, -- heat multiplier with the Hot Plate upgrade
	Slots = { Base = 4, Max = 8 },
	SeasonWindow = 6, -- seconds after placing in which seasoning counts
	SeasonBonus = 5, -- points added to that patty's grill score (max 100)
	TrayGrace = 20, -- seconds a cooked patty can wait on the warming tray before it cools
	TrayCooling = 1 / 3, -- points lost per second after that (none with the Heat Lamp)
	TraySlots = 8,
}

-- FRYER. Fries go golden at their kind's Time (Menu.Fries) seconds in the oil (cook = 1). Scored like a
-- grill side around 1 with Band and Zero; Burnt at 1.35. Then salt (hold the shaker: Salt per second) and
-- fill the carton (hold the scoop: Fill per second to the line at 1).
Stations.Fryer = {
	Band = 0.08,
	Zero = 0.35,
	Burnt = 1.35,
	Baskets = { Base = 2, Max = 3 },
	SaltRate = 1.0, -- salt per second of shaking
	SaltTargets = { None = 0, Normal = 1, Extra = 2 },
	SaltBand = 0.25,
	FillRate = { S = 0.75, M = 0.6, L = 0.5 }, -- fill per second of scooping, by carton size
	FillBand = 0.08,
	FillZero = 0.45,
	Spill = 1.15, -- overfilled from here
	Weights = { Cook = 0.6, Salt = 0.2, Fill = 0.2 },
	WrongSize = 30, -- points off for the wrong carton
}

-- BUILD. The drop arm swings across the bun: offset(t) = Swing * sin(2*pi * t / Period) studs from the
-- centre. Clicking drops what it holds at the current offset. A piece scores 100 within Bullseye of the
-- centre, falling to 0 at Miss. Sauces: hold the bottle, Squeeze per second, target 1 (SauceBand).
Stations.Build = {
	Swing = 1.1,
	Period = 2.4,
	SteadyPeriod = 3.0, -- with the Steady Arm upgrade
	Bullseye = 0.12, -- about 84 ms of perfect around the centre (105 ms with the Steady Arm)
	Miss = 1.0,
	SqueezeRate = 1.0,
	SauceBand = 0.2,
	SauceZero = 0.8,
	Weights = { Order = 0.5, Placement = 0.35, Sauce = 0.15 },
}

-- DRINKS. Hold to pour: the drink rises at Pour[size] per second to the line at Line. While pouring, the
-- foam stands Foam above the drink; after you let go it settles over Settle seconds. Over 1 spills. Ice
-- (pressed before pouring) adds IceLevel. Fill scores 100 within FillBand of the line, 0 at FillZero.
Stations.Drinks = {
	Pour = { S = 0.42, M = 0.34, L = 0.28 },
	Line = 0.9,
	Foam = 0.12,
	Settle = 1.2,
	IceLevel = 0.15,
	FillBand = 0.06,
	FillZero = 0.35,
	Weights = { Cup = 0.2, Fill = 0.7, Ice = 0.1 },
}

-- WAITING. A customer's waiting score: 100, minus LinePenalty points per second in the queue beyond
-- LineGrace, minus WaitPenalty points per second between ordering and being served beyond
-- WaitBase + WaitPerItem for each item on the ticket (both stretched by patience).
Stations.Waiting = {
	LineGrace = 12,
	LinePenalty = 1.0,
	WaitBase = 45,
	WaitPerItem = 12,
	WaitPenalty = 0.6,
}

-- The customer's total: a weighted mean of the stations their order used.
Stations.TotalWeights = { Waiting = 0.15, Grill = 0.25, Fryer = 0.15, Build = 0.3, Drinks = 0.15 }

-- Timing actions carry the client's synchronised clock (workspace:GetServerTimeNow()). The server uses
-- it when it is at most ClockLead seconds ahead of its own clock and at most ClockLag behind; otherwise
-- it uses its own clock (docs/CONTRACT.md, "Timing").
Stations.ClockLead = 0.05
Stations.ClockLag = 0.6

return Stations
