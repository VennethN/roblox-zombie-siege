-- Match-wide tuning. Times are in seconds, distances in studs.
return {
	MaxPlayers = 4,

	-- Match place: how long to wait for the squad sent from the lobby before starting anyway.
	WaitingTimeout = 25,
	RespawnTime = 8,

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

	-- Heavy, Dark Souls-like movement. Times in seconds, speeds as multipliers of the hero's walk speed.
	Movement = {
		Acceleration = 0.3, -- seconds from a standstill to full speed
		StartSpeed = 0.35, -- share of full speed when starting to move
		TurnRate = 600, -- degrees per second the character can turn
		AttackSlow = 0.3, -- speed while swinging a melee weapon
		AdsSlow = 0.6,
		SprintMultiplier = 1.45,
		SprintHoldTime = 0.22, -- hold the dodge key this long to sprint instead
		DodgeDistance = 16,
		DodgeDuration = 0.5,
		DodgeInvulnerable = 0.35,
		FlinchSlow = 0.45,
		FlinchDuration = 0.35,
		FlinchThreshold = 8, -- health damage (after shields) that makes you flinch
	},
	Stamina = {
		Max = 100,
		RegenPerSecond = 34,
		RegenDelay = 0.8,
		DodgeCost = 26,
		SprintPerSecond = 16,
		LightAttackCost = 12,
	},
	Shield = {
		RegenDelay = 4.5, -- seconds without damage before the shield recharges
		RegenPerSecond = 22,
	},

	-- Set to true to always play the keyframe data in Shared/Generated/AnimationData instead of the uploaded
	-- animation assets (useful when the experience is owned by a different account than the animations).
	ForceFallbackAnimations = false,
}
