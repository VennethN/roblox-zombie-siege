-- Special waves (Modifier): "Fog" thick fog rolls in, "Blackout" the base loses power and every map
-- light goes out (fight by flashlight), "Swarm" twice as many Runners arrive.
--
-- Wave composition for one player. Counts grow with the player count (Config/Game.ExtraPlayerCountScale);
-- boss counts do not. Groups spawn in order, spread across the lanes, `Interval` seconds apart.

return {
	{ Groups = { { Type = "Walker", Count = 10, Interval = 1.4 } } },
	{ Groups = { { Type = "Walker", Count = 12, Interval = 1.1 }, { Type = "Runner", Count = 4, Interval = 1.5 } } },
	{
		Modifier = "Fog",
		Groups = {
			{ Type = "Walker", Count = 12, Interval = 1.0 },
			{ Type = "Runner", Count = 6, Interval = 1.2 },
			{ Type = "Spitter", Count = 3, Interval = 2.0 },
		},
	},
	{
		Groups = {
			{ Type = "Walker", Count = 14, Interval = 0.9 },
			{ Type = "Brute", Count = 2, Interval = 4.0 },
			{ Type = "Runner", Count = 8, Interval = 1.0 },
			{ Type = "Spitter", Count = 4, Interval = 1.6 },
		},
	},
	{
		Boss = true,
		Groups = {
			{ Type = "Walker", Count = 10, Interval = 0.9 },
			{ Type = "Behemoth", Count = 1, Interval = 1, Fixed = true },
			{ Type = "Runner", Count = 8, Interval = 1.0 },
			{ Type = "Walker", Count = 8, Interval = 1.0 },
		},
	},
	{
		Modifier = "Blackout",
		Groups = {
			{ Type = "Walker", Count = 16, Interval = 0.8 },
			{ Type = "Boomer", Count = 5, Interval = 1.6 },
			{ Type = "Runner", Count = 8, Interval = 0.9 },
			{ Type = "Spitter", Count = 4, Interval = 1.5 },
		},
	},
	{
		Groups = {
			{ Type = "Walker", Count = 16, Interval = 0.8 },
			{ Type = "Brute", Count = 4, Interval = 3.0 },
			{ Type = "Runner", Count = 10, Interval = 0.8 },
			{ Type = "Boomer", Count = 6, Interval = 1.4 },
		},
	},
	{
		Modifier = "Swarm",
		Groups = {
			{ Type = "Walker", Count = 18, Interval = 0.7 },
			{ Type = "Spitter", Count = 6, Interval = 1.3 },
			{ Type = "Brute", Count = 5, Interval = 2.5 },
			{ Type = "Runner", Count = 10, Interval = 0.8 },
			{ Type = "Boomer", Count = 6, Interval = 1.2 },
		},
	},
	{
		Groups = {
			{ Type = "Walker", Count = 20, Interval = 0.6 },
			{ Type = "Runner", Count = 14, Interval = 0.7 },
			{ Type = "Spitter", Count = 8, Interval = 1.2 },
			{ Type = "Brute", Count = 6, Interval = 2.2 },
			{ Type = "Boomer", Count = 8, Interval = 1.0 },
		},
	},
	{
		Boss = true,
		Groups = {
			{ Type = "Walker", Count = 14, Interval = 0.6 },
			{ Type = "Behemoth", Count = 1, Interval = 1, Fixed = true },
			{ Type = "Brute", Count = 4, Interval = 2.5 },
			{ Type = "Runner", Count = 12, Interval = 0.7 },
			{ Type = "Behemoth", Count = 1, Interval = 1, Fixed = true },
			{ Type = "Boomer", Count = 6, Interval = 1.0 },
			{ Type = "Walker", Count = 10, Interval = 0.6 },
		},
	},
	-- Zombies that keep coming during extraction (picked at random each spawn).
	Extraction = { "Walker", "Walker", "Runner", "Runner", "Boomer", "Brute" },
}
