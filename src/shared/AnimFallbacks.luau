-- Animation names the hero weapons and skills use (docs/FANTASY.md, made in Blender) and the existing clip
-- each plays until its own upload or keyframe export lands. AnimLibrary.resolve follows this table when a
-- name can't play here yet; tests/check_static.py and tests/validate.luau read it too, so every name here
-- must lead to a clip that exists. A plain table: loadable outside Roblox.
return {
	-- The Breaker's buster sword (the old sci-fi Vanguard's clips held a buster sword too).
	Greatsword_Hold = "Vanguard_Hold",
	Greatsword_Swing1 = "Vanguard_Swing1",
	Greatsword_Swing2 = "Vanguard_Swing2",
	Greatsword_Heavy = "Vanguard_Swing3",
	Earth_Slam = "Vanguard_Slam",
	-- The Ranger's longbow.
	Bow_Hold = "Commando_Hold",
	Bow_Draw = "Commando_ADS",
	Bow_Release = "Commando_Fire",
	-- The Arcanist's staff.
	Staff_Hold = "Commando_Hold",
	Staff_Cast = "Commando_Fire",
	Staff_Heavy = "Marksman_Fire",
	-- The Knight's sword and kite shield.
	SwordShield_Hold = "Defender_Knight_Hold",
	Sword_Swing1 = "Melee1H_Swing1",
	Sword_Swing2 = "Melee1H_Swing2",
	Shield_Block = "Vanguard_Guard",
	Shield_Bash = "Tech_Pulse",
	Banner_Plant = "Deploy_Crouch",
	-- The Cleric's hand crossbow.
	Crossbow_Hold = "Pistol_Hold",
	Crossbow_Fire = "Pistol_Fire",
	Crossbow_Reload = "Pistol_Reload",
	-- The Gunslinger's twin flintlocks (the old Gunslinger's dual-pistol clips).
	Flintlock_Hold = "Gunslinger_Hold",
	Flintlock_Fire = "Gunslinger_FireR",
	Flintlock_Reload = "Gunslinger_Reload",
	-- Spells and thrown skills.
	Spell_Throw = "Gunslinger_Throw",
}
