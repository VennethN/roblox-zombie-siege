-- Match-wide tuning. Times are in seconds, distances in studs.
return {
	MaxPlayers = 4,

	-- Lobby: once one player is ready the countdown starts; it skips to 3 s when everyone is ready.
	LobbyCountdown = 20,
	AllReadyCountdown = 3,

	TotalWaves = 10,
	BossWaves = { [5] = true, [10] = true },
	FirstPrepTime = 35,
	PrepTime = 25,
	MaxZombiesAlive = 36,
	-- Each wave's zombies get this much more health per wave after the first (0.08 = +8 % per wave).
	WaveHealthGrowth = 0.08,
	-- Each player after the first adds this share of zombies and of boss health.
	ExtraPlayerCountScale = 0.35,
	ExtraPlayerBossHealthScale = 0.5,

	CoreMaxHealth = 2500,
	-- Zombies within this distance of the core centre attack it.
	CoreAttackRadius = 11,

	StartingCoins = 150,
	WaveClearBonus = 60,

	DownedDuration = 15,
	ReviveHoldDuration = 2.5,
	ReviveHealthFraction = 0.5,
	DownedCrawlSpeed = 3,

	-- Extraction: after the last wave the chopper lands and players have this long to reach the landing zone.
	ExtractionDuration = 50,
	ExtractionSpawnInterval = 1.2,
	LandingZoneRadius = 24,

	ResultsDuration = 12,

	-- Set to true to always play the keyframe data in Shared/Generated/AnimationData instead of the uploaded
	-- animation assets (useful when the experience is owned by a different account than the animations).
	ForceFallbackAnimations = false,
}
