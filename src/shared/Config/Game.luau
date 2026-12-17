-- Match-wide tuning (docs/DESIGN.md). Times in seconds, distances in studs, speeds in studs/s.
return {
	MaxPlayers = 4,

	-- Waiting room: how long a fresh match server waits for the squad sent from the lobby.
	WaitingTimeout = 25,
	LandingZoneRadius = 20,
	ResultsDuration = 25,

	Movement = {
		WalkSpeed = 14,
		SprintSpeed = 21,
		CrouchSpeed = 7,
		DownedSpeed = 2.5,
		JumpPower = 38,
		JumpCooldown = 0.55, -- grows with repeated jumps
		JumpCooldownStack = 0.35,
		SlideSpeed = 26,
		SlideDuration = 0.7,
		SlideCooldown = 0.9,
		CrouchHipHeight = 1.15, -- how far the camera drops when crouched
		FallDamageHeight = 18, -- falls higher than this hurt the legs
		FallDamagePerStud = 4,
		RollWindow = 0.25, -- press crouch this close to landing to roll
		AccelTime = 0.18, -- seconds from standstill to full speed
	},

	Stamina = {
		Max = 100,
		SprintPerSecond = 14,
		RegenPerSecond = 22,
		RegenDelay = 0.8,
		JumpCost = 12,
		SlideCost = 25,
		LightMelee = 8,
		HeavyMelee = 20,
		BlockPerSecond = 6,
		ParryHitCost = 10,
	},

	Health = {
		Max = 100,
		Limbs = { Head = 40, LeftArm = 60, RightArm = 60, LeftLeg = 70, RightLeg = 70 },
		FractureHealTime = 90,
		LegFractureSlow = 0.25,
		ArmFractureReload = 0.3,
		BleedPerStack = 1,
		BleedMaxStacks = 3,
		BleedSlow = 0.15,
		DownedDuration = 30,
		DownedDrainPerHit = 2, -- extra seconds of bleed-out lost per infected hit while downed
		ReviveTime = 5.5,
		ReviveHealth = 30,
		ReviveBreakDamage = 5, -- damage to the reviver that breaks a revive
		RespawnWeakened = 0.2, -- respawned players start with this share less max health until a medkit
		RotHealingCut = 0.3,
		RotDuration = 8,
		GasDamagePerSecond = 6,
		GasMaskFilter = 60, -- seconds of gas one filter absorbs
		ConcussionShake = 0.5,
	},

	Dark = {
		Grace = 2, -- seconds outside the light before it hurts
		StartDamage = 6, -- HP/s
		RampPerSecond = 2,
		MaxDamage = 20,
	},

	-- Set to true to always play the keyframe data in Shared/Generated/AnimationData instead of the
	-- uploaded animation assets.
	ForceFallbackAnimations = false,
}
