> Research notes on the reference game, gathered at the start of the rebuild (December 2026) by a research agent from wikis, guides, update logs and videos. They describe how that game plays; Zombie Siege borrows the genre and mechanics only, never its names, maps, characters, art or music. See docs/DESIGN.md for what was built.

# Blackout: Revival (BL:R): how it plays and feels

**Main finding: BL:R is now a hub with two modes [4].**
- **The Final Eclipse (TFE)** is free and launched on 23 May 2025. It is co-op, class-based roguelite wave survival against zombie-like "Nightbound" [1]. This is essentially your genre, and its run structure (section 7) maps almost directly onto your waves.
- **Killzone** costs 249 Robux (early access). It is an open-world PvPvE looter shooter [3]. The brief's questions about brokers, raids and extraction are about this mode.

Both modes share one core for guns, health and movement. The hardcore feel (limb damage, a downed state, losing what you carry) comes from Killzone and carries over into TFE.

**How to read this:** a bracketed number means the point is confirmed by that source in the list at the end. **(I)** means it is my inference.

**Source caveats:**
- Most numbers come from the fan-run Miraheze wiki, which contradicts itself in places.
- Direct fetches of Miraheze, NamuWiki and Sportskeeda returned HTTP 403. I read those pages through the search tool's page extraction instead.
- Reddit could not be reached by my tools.

## 1. Camera and controls
- **Camera:** guns work in both first and third person, but some scopes do not work in third person [7]. Guides call the game first-person [8]. Expect aiming down sights in first person to be the real way to shoot (I).
- **PC keys:**
  - Movement: WASD; Shift sprints; Shift+C or Space slides or does a quick leap; Space jumps; Shift+W shoulders through locked doors [7].
  - Actions: E interacts, F "investigates" (probably inspect, I), R reloads [7].
  - Fighting: left mouse fires or does a light melee attack; right mouse aims or does a heavy melee attack; Q blocks or parries in melee [7].
  - Social: hold H for emotes [10]; G toggles party chat [9].
- **Settings and later additions:**
  - Crouch has toggled by default since July 2025 [2].
  - The ping key can be rebound, and holding it opens a radial ping wheel [2].
  - Hotbar keys can be rebound, and key hints show in the bottom-left [2].
  - Console and controller support arrived in June 2024 [12].
- **Lockpicking:** A and D rotate the pick and F attempts the lock [11].
- **Not found:** no source mentions lean, prone or free look. Treat them as absent (I).

## 2. Gunplay
- **Bullets are projectiles,** with a velocity on each gun from 1,500 (725 shotgun) to 2,450 (M24), probably studs per second. Velocities were raised in December 2023 [13][14][2].
  - The crossbow has visible drop [15]. Drop on gun bullets is unconfirmed (I).
- **Each gun has a stat sheet:** base, limb and head damage; RPM; recoil; kickback; aimed kickback; drift; penetration %; range; magazine plus reserve; and walk speed while aiming and while reloading [13]. Examples:

  | Gun | Damage (body/limb/head) | RPM | Recoil | Other |
  |---|---|---|---|---|
  | AK-47 | 24/25/36 | 460 | 100 | 30-round mag, 120 reserve |
  | M4A1 | 18/18/25 | 690 | 95 | 35% penetration |
  | MP5 | 15/15/18 | 815 | 70 | — |
  | G17 | 22/22/28 | 380 | 70 | 17+68 rounds; 70% walk speed aiming, 60% reloading |
  | M24 | 65 body, 105 head | — | — | — |
  | AWM | 80/125/130 | — | — | 55% penetration |

  The SCAR-20 lets you walk at only 30% speed while aiming and 25% while reloading [13][14].
- **Recoil** climbs mostly vertically. Players call it "more realistic" than Criminality, another Roblox shooter of this kind [16]. It was reworked in May 2025 to behave the same at any frame rate [2].
  - Muzzle attachments trade kickback against drift: a flash hider lowers kickback and raises drift, and a compensator does the opposite [13][17].
- **Fire modes** differ by gun: the FAMAS has burst and semi, the G18 has auto and semi [13].
- **Ammo:** each gun has a magazine and a reserve pool. You refill at merchants (each gun has its own refill price) or from a placeable $1,500 Ammo Box, which refills the reserve but not the current magazine [19].
  - A "Reload on Empty" setting exists [2].
  - No source mentions magazines as items, losing a magazine, or separate tactical and empty reloads (I).
- **Attachments:** since December 2025 each gun has a point cap and each attachment a point cost, with one attachment per slot [17].
  - Attachments unlock with the weapon's own level: 3,000 XP per level, 630,000 XP in total to reach level 20. Weapon XP comes from damage dealt, at two-thirds the rate against NPCs [18].
  - You then buy them with cash, for example an Angled Grip for $200 or a 6x scope for $750 [17].
  - Special rounds are attachments: Dragon's Breath sets targets on fire, Hydra's Hailstorm fractures limbs, Confetti concusses [20].
- **Armour** has three stats: damage reduction / limb protection / ragdoll reduction.
  - Light vest: 25% / 50% / 25%.
  - Heavy vest: 60% / 50% / 70%.
  - Tactical helmet: 35% damage reduction, 25% limb protection.
  - Faction helmets: 60–65% damage reduction.
  - Top armour sets: 80% limb protection and 65% ragdoll reduction, plus set bonuses [21].
  - A gun's penetration % cuts through armour; the formula is unknown (I).
- **Durability:** merchants repair weapons and gas masks [22][23]. No source mentions armour durability or guns jamming (I).
- **Headshots:** the head is a limb that can break. A fractured or destroyed head kills instantly and skips the downed state [24].
  - An M24 headshot downs anyone without a helmet; a tactical helmet prevents that one-shot [14][21].
- **Time to kill** (I, worked out from the stats, unarmoured, until the target is downed):
  - AK-47: 5 hits, about 0.52 s.
  - M4A1: 6 hits, about 0.43 s.
  - MP5: 7 hits, about 0.44 s.
  - G17: 5 hits, about 0.63 s.
  - A heavy vest roughly doubles these times.
- **Melee is a full system** [25][20][2]:
  - Light and heavy attacks, plus block and parry. A Katana costs 5 stamina per light swing and 25 per heavy.
  - Swinging with too little stamina is slow and weak.
  - Heavy hits ragdoll the target. Blades cut off limbs and cause bleeding; blunt weapons fracture limbs; a parry stuns.
- **Suppression:** none found (I).

## 3. Movement
- **Parkour** is described as "like Dying Light", with ziplines or grapple lines between rooftops [7]. A combat roll on landing cancels fall damage (December 2026) [2].
- **Stamina:** one 100-point pool covers sprinting, parkour and melee. It refills faster out of combat [24][26]. Repeated jumping lengthens the jump cooldown [26][2].
- **Weight:** the default limit is 10. At or over the limit you move slower [27].
- **Injuries slow you:** one fractured leg slows you, two stop sprinting and jumping, and bleeding cuts speed by 20% [24][20].
- **Fall damage** hits the legs and can tear them off [24].
- **Footsteps** were made louder twice in 2024, with distance falloff fixed [2].
- **No base speeds are published** (I; Roblox's default walk speed is 16 studs/s).

## 4. Health and medical
- **Health and regeneration:** 100 HP with slow passive regeneration. Hunger slows health regeneration and thirst slows stamina regeneration, by about 20% when starving or dehydrated [24]. Killing an NPC restores 5–8% [24].
- **Limbs:** each limb has its own HP, shown on a body diagram in the HUD. At 0 a limb is either:
  - **Fractured**, from falls or blunt hits. It heals over time.
  - **Destroyed**, from blades or explosives. It shows dark grey and can be replaced with a $500 cybernetic limb [24][28].
  - The torso cannot break.
- **Bleeding** deals 1 HP/s per level and cuts speed by 20%. Any medical item stops it. Internal bleeding, from heavy-attack headshots, cannot be treated [20][2].
- **Medical items** [29][2]:
  - Bandage: 50 HP (35 before February 2026) plus 45 limb healing, in 2 s.
  - Trauma Pad: 10 HP plus 25 healed over time, in 2.5 s.
  - Medkit: full heal, with a 9.5 s animation.
- **Combat stims** are risky. The orange inhaler saves you from one lethal hit but kills you if it runs out unused [30].
- **Downed state** [31][24]:
  - At 0 HP you collapse, then crawl on temporary HP that drains away. Medical items refill that temporary HP but cannot revive you.
  - Reviving means holding the key for about 5.5 s. It is cancelled if the key is released or either player takes damage.
  - Anyone can carry a downed player (no weapon, no climbing) or finish them. A finisher gives the killer full health plus Adrenaline Rush: +15% speed, +30% damage, +10% damage reduction [20].
  - Explosions, losing both legs, or a head injury skip the downed state.

## 5. Inventory and loot
- **Carrying:** a hotbar plus backpack overflow, limited by Space (default 10) and Weight (default 10). It is not a grid [27].
- **Gear trades protection for capacity** (January 2026) [2][32]:
  - Backpacks give +5 Space (small) or +8 (large).
  - A light vest gives +2 Space and +5 Weight; a heavy vest gives −1 Space and +5 Weight.
- **Containers:** duffel bags, cases, lockers, trunks, safes, registers and crates. Locked ones need lockpicks (about $10) and a minigame where you listen for a click; mistakes cost picks [33][34][11].
  - Containers respawn. Facility loot respawns only after the facility is opened [2].
  - The wiki calls loot tables "the biggest enigma" in the game [33].
- **Valuables** (gold-tooth icon) exist only to be sold to brokers and are lost on death [35][36].
- **Keycards** are colour-coded and have limited uses [37][38]:
  - Purple: outpost gates and Metro crates. Green: Metro raid.
  - Blue: bunker gate, 2 uses to get in and 1 to get out.
  - Orange: labs. Red: contraband crates and the Bunker Wave Defense. White: task-only.

## 6. Economy and progression
- **Currencies:** cash, stash (banked cash), valuables, bounty, Influence (faction), TFE credits, and a premium currency [35].
- **New Killzone characters** start at level 1 with $10K in the stash [3].
- **Terminals** handle deposits and withdrawals [39][4]:
  - The stash has 50 slots: +2 per level, +10 for $200K (the price rises each time), and +10 for joining the game's Roblox group.
  - Only gear, guns and keycards can be stored. Cash is unlimited.
- **Merchants** sell weapons, gear and ammo refills, buy back at 50% or less, restock every 5–10 minutes, and repair [40][22].
- **Brokers** run a task board that refreshes every 15 minutes. They exchange valuables and bounty cards for cash and XP. For $3,000 (level 10+) they will cut the district's power [41][42].
- **Tasks** [42][43][44]:
  - **Cargo Ambush** (1–5 players): four soldiers guard a crate; reward $600, 200 XP and the loot.
  - **Capture the Target** (reputation 30+): down the target and carry them back; $2,250.
  - **Interrogation** (reputation −40 or lower): $4,000.
  - **Fragile delivery:** pay $500, deliver "with minimal damage", earn $2,500.
  - **Access Denied** (costs 100 Influence): timed; the facility explodes if you fail; $100K shared plus armour.
  - A no-gear melee arena.
  - Daily and weekly missions are the main source of XP [26].
- **Factions:** Rebel tasks raise reputation and Vulture tasks lower it; reaching +50 or −50 joins a side. Influence buys extras, such as a recon drone for 35 [45].
- **Levels:** the cap is 50, and guns are level-gated: AK-47 at 31, AWM at 40, SCAR-20 at 50 [46].
- **Bounty:** +25 per NPC kill or looted item, +50 per player kill. The killer gets 40% of the victim's bounty as cash and 60% as a bounty card [41].
- **Seasons** rotate weekly, changing the map's look and the task list [47].

## 7. Raid structure
- **Killzone has no separate raid instances, no timer and no extraction zone.** It is one persistent 30–35-player server [3][5][7].
  - "Extracting" means getting valuables to a broker and gear to a terminal (I).
  - Entering a combat zone tags you as in combat. Leaving the game while tagged counts as dying [48].
- **Death:** everything carried drops into a lootable body bag: valuables, utilities, armour, and up to $1,500 cash. The stash, levels and unlocks persist [35][39].
  - Spawn protection lasts 10 s, and you respawn at least 400 m from where you died [2].
  - "Permanent" death in guides means dying without being revived, not losing your account (I).
- **High-risk raids:**
  - **Bunker** [38]:
    - Entry takes two Blue keycard swipes within a short window.
    - The gate alarm is heard across the whole map, and the gate has a 5-minute cooldown.
    - Inside are respawning soldiers, gas rooms that need masks, and contraband crates guarded by elite soldiers. Players camp the exit.
  - **Labs:** after a few minutes, a red alarm warns that the doors will seal [49].
  - **Crane:** a one-way drop the wiki calls "guaranteed death" [50].
  - **Bunker Wave Defense:** 20 escalating waves with vault loot [51].
  - A good bunker run nets about $50K [52].
- **TFE run** [1][53][54][2]:
  - **Setup and waves:** pick a class, map and difficulty in the lobby. Rounds of waves follow, with about 15 s between waves.
  - **Perks and shops:** before each round you pick 1 of 4 perks, rising to two picks from Act III. Every 5th round is a shop round of about 3 minutes, at a random spot; it can be skipped.
  - **Relays and acts:**
    - Spending bounty on a relay ($1K, then +$1K each time, $6K for the last) starts the next of 6 acts.
    - Each act brings new enemies and +20 perk capacity. Act VI is a boss.
    - Relay charge decays; if players ignore it, an unkillable elite spawns and ends the run.
  - **Extraction** needs bounty, and on one map, killing a wave of over 200 enemies. Without it the run is endless.
  - **Retry and joining:** a retry button re-queues the same squad, and runs can be joined in progress.
  - Average sessions last 19–23 minutes [6].

## 8. Enemies
- **Killzone NPCs:**
  - **Types:** guards in full armour, mercenaries with more HP, elite soldiers, and power-armour enemies whose suits explode after they are downed [22][57].
  - **Behaviour:** facility soldiers respawn and "always know where you are". Players say they deal half damage but aim near-perfectly [22].
  - **AI history:** the AI shipped simpler than in pre-launch previews, which showed taking cover and rushing [22]. A December 2026 rewrite makes squads cooperate [2].
  - Killing most NPCs gives little reward [7].
- **PvP:** everyone outside your party is hostile. Parties hold at most 5, with a teaming cap of 8, and friendly fire is at full damage [9].
- **TFE Nightbound** [58][1]:
  - **Fodder:** 10, 20 and 40 HP in Acts I–III; 8 damage per hit; moves in hordes; faster than a walking player.
  - **Screamer:** an area screech.
  - **Acid-on-death:** leaves acid pools when it dies.
  - **Gas spitter:** toxic gas that a gas mask blocks, wearing the mask down.
  - **Limb-destroyer:** destroys limbs [7].
  - **Heavies:** about 500 HP (its slam can be interrupted by shooting) and 600–800 HP (electrifies players, so they cannot jump or reload).
  - **Hard-only elites:** one disarms players and hides in an invulnerable shell.
  - **Boss:** becomes invulnerable for a phase after each 20% of its HP is lost while waves attack. Attacks: a fire cone, homing shots, a stomp you can jump over, launch geysers and rooting traps.
  - **Spawning:** a cap on enemies alive at once, refilled as you kill; one modifier allows 30 alive. Enemies never attack the relay.

## 9. Atmosphere and presentation
- **Setting:** a French city under quarantine and martial law. Killzone takes place in a crime-ridden district run by factions.
  - TFE is framed as an agency simulation that replays the outbreak in a flooded canal district. Other maps are a forest with a meteor crater, a tunnel, and a besieged town [60][54][2].
  - Story comes through collectible journal notes. Each enemy type has an entry with a threat tier and a survivor's note [59].
- **Weather:** random rain, fog and wind. Night was made brighter in 2024 [2], so there is a day/night cycle (I).
- **The game's namesake "Blackout" event** lasts 4 minutes: no minimap, no pings, no teammate HP, and the subway seals. It has a 20-minute cooldown [61].
- **Sound** [2][38]:
  - Gunshots were made "punchier and more distinct" in May 2025.
  - How far away a gunshot can be heard depends on the gun's loudness.
  - Footsteps are loud, and alarms carry across the whole map.
- **HUD** [9][23][2][34]:
  - Top-left minimap with icons for brokers, merchants and terminals.
  - Teammates show on the minimap and are outlined through walls.
  - Ping wheel and body diagram.
  - The screen cracks at every 25% of gas-mask wear.
  - The minimap is disabled in high-risk zones.
- **Not found:** a kill feed or compass (I).
- **TFE game over** offers a retry; dead players spectate [2][1].

## 10. Praise and complaints
- **Praise:**
  - TFE: "probably the most fun and addictive I have ever had in a zombie game" [62]; "among the best wave-based zombie shooters on Roblox" [63].
  - Numbers: 85% like ratio, 77M visits, and a 7,470 peak of players online at once a week after TFE launched [5].
  - Killzone: "like Criminality but better" [64], with more realistic recoil and a less toxic community [16].
- **Complaints:**
  - Killzone is "mostly downtime and boring gameplay", and solo players lose to groups [65].
  - Early access is paid [3], players camp exits [38], and NPC kills feel pointless [7].
  - NPCs have "aimbot" accuracy [22], and some find the combat "weird" [16].
  - Gas enemies are hard on high difficulties [7].
  - Players online at once have fallen to about 600–800 [6].
- **Where the tension comes from (I):**
  - What you carry is lost on death, and alarms announce your raid to the whole map.
  - Being downed invites third parties, and revives can be interrupted.
  - Lockpicks and keycard uses are limited, and labs are on a timer.
  - You can see your own missing limbs.

## Design takeaways for an original game in this genre
1. 100 HP plus per-limb HP. A broken head kills; one bad leg slows; losing both legs kills. Blades and explosives destroy limbs, blunt hits and falls fracture them.
2. A downed state instead of instant death: crawl on 20–30 s of draining temporary HP; a 5.5 s hold-to-revive that any damage breaks; carryable bodies; a finisher that fully heals whoever performs it.
3. Three medical tiers: 2 s for +50 HP, 2.5 s for +10 HP plus regeneration over time, and 9.5 s for a full heal. Bleeding at 1 HP/s per stack with −20% speed, cured by any item.
4. Projectile guns at about 1,500–2,500 studs/s. Recoil climbs mostly vertically, with kickback and drift as separate stats. Players walk at 30–70% speed while aiming and 25–60% while reloading. Aim for 0.4–0.6 s to down an unarmoured target.
5. Armour with damage-reduction %, limb-protection % and ragdoll-reduction % (about 25% light, 60% heavy), countered by each gun's penetration %.
6. A point budget for attachments on each gun, unlocked by weapon XP (3,000 per level, 20 levels).
7. One 100-point stamina bar for sprint, slide, vault and melee; a weight limit that slows you; a combat roll that cancels fall damage.
8. Melee with light attacks, heavy attacks and parry (5 and 25 stamina); heavy hits ragdoll.
9. Each round, draft 1 of 4 perks. Perks cost stars against a capacity that starts at 20 and grows by 20 per act. A shop every 5th round for about 3 minutes at a random spot. Players pay earned currency to start the next act ($1K, rising by $1K each time).
10. Anti-camping: the objective decays, and ignoring it spawns an unkillable elite.
11. Enemy roles that scale in HP from act to act: fodder, screamer, acid-on-death, gas (countered by a mask that wears out), limb-destroyer, heavies with attacks that can be interrupted, and a disarmer. Cap enemies alive at 20–30 and refill spawns as players kill.
12. Bosses that turn invulnerable for a phase every 20% of HP lost, while waves attack.
13. Currency carried during a run is lost on death. Banking it, or extracting, costs currency plus a final surge of 200 enemies.
14. One story per campaign, told through collectible notes and an enemy codex (threat tier plus a survivor's note) and voiced by a radio or pager narrator.
15. A timed darkness event that removes the minimap, pings and teammate HP, alongside loud footsteps that fall off with distance and alarms that cover the whole map.

Your existing Medic, Marksman and Juggernaut classes (from your git log) fit BL:R's class roles. BL:R also hands out a signature weapon for each class at Act III or V, which is worth copying in spirit.

## Sources
1. https://blackout.miraheze.org/wiki/The_Final_Eclipse
2. https://blackout.miraheze.org/wiki/Update_Log , https://blackout.miraheze.org/wiki/Update_Log/Legacy
3. https://blackout.miraheze.org/wiki/Killzone
4. https://www.roblox.com/games/8767500166/Blackout-Revival
5. https://www.rolimons.com/game/8767500166
6. https://creatorexchange.io/roblox-game/3326279937/blackout-revival
7. https://en.namu.wiki/w/Blackout:%20Revival (plus its Equipment, Final Eclipse/Nightbound and Final Eclipse/Class subpages)
8. https://newgame.co.jp/metaverse/en/roblox/8767500166/blackout-revival/ , https://newgame.co.jp/metaverse/en/roblox/8767500166/blackout-revival/guide/
9. https://blackout.miraheze.org/wiki/Party_System
10. https://blackout.fandom.com/wiki/Emotes
11. https://itemlevel.net/blackout-easy-lockpick-guide/
12. https://blackout.fandom.com/wiki/Update_Log
13. https://blackout.miraheze.org/wiki/ + AK-47, M4A1, MP5, UMP-45, Glock_17, G18, FAMAS, 725, G3, SCAR-20, KS-23
14. https://blackout.miraheze.org/wiki/M24 , https://blackout.miraheze.org/wiki/AWM
15. https://blackout.fandom.com/wiki/Crossbow
16. https://criminality.fandom.com/f/p/4400000000000104205
17. https://blackout.miraheze.org/wiki/Attachments
18. https://blackout.miraheze.org/wiki/Weapon_Levels
19. https://blackout.miraheze.org/wiki/Ammo_Box
20. https://blackout.miraheze.org/wiki/Status_Effects
21. https://blackout.miraheze.org/wiki/ + Light_Tactical_Armor, Heavy_Tactical_Armor, Tactical_Helmet, Rebel_Helmet, Vulture_Helmet, Operator_Gear, Commander_Gear
22. https://blackout.miraheze.org/wiki/NPCs
23. https://blackout.miraheze.org/wiki/Gas_Mask
24. https://blackout.miraheze.org/wiki/Health , https://blackout.fandom.com/wiki/Health
25. https://blackout.miraheze.org/wiki/Katana , /Brawler , /Perks
26. https://blackout.miraheze.org/wiki/Starter_Guide
27. https://blackout.fandom.com/wiki/Inventory
28. https://blackout.miraheze.org/wiki/Cybernetic_Arm/Leg
29. https://blackout.miraheze.org/wiki/Bandage , /Trauma_Pad , /Medkit
30. https://blackout.miraheze.org/wiki/Orange_Combat_Inhaler
31. https://blackout.miraheze.org/wiki/Reviving
32. https://blackout.miraheze.org/wiki/Large_Backpack
33. https://blackout.miraheze.org/wiki/Containers
34. https://itemlevel.net/blackout-beginners-guide-roblox
35. https://blackout.miraheze.org/wiki/Currency
36. https://blackout.fandom.com/wiki/Category:Game_Mechanics
37. https://blackout.miraheze.org/wiki/Keycards
38. https://blackout.miraheze.org/wiki/Bunker
39. https://blackout.miraheze.org/wiki/Stash
40. https://blackout.miraheze.org/wiki/Merchants
41. https://blackout.miraheze.org/wiki/Brokers , https://blackout.fandom.com/wiki/Brokers , https://blackout.miraheze.org/wiki/Bounties
42. https://blackout.miraheze.org/wiki/Tasks , /Cargo_Ambush , /Scourge
43. https://blackout.miraheze.org/wiki/Access_Denied
44. https://www.sportskeeda.com/roblox-news/beginner-s-guide-roblox-blackout-revival
45. https://blackout.miraheze.org/wiki/Factions , /Drones
46. https://blackout.miraheze.org/wiki/Levels
47. https://blackout.miraheze.org/wiki/Seasons
48. https://blackout.miraheze.org/wiki/Combat_Status
49. https://blackout.miraheze.org/wiki/Category:High-risk_Locations
50. https://blackout.miraheze.org/wiki/Crane
51. https://blackout.miraheze.org/wiki/Bunker_Wave_Defense
52. https://sportskeeda.com/roblox-news/exploring-keycard-areas-in-roblox-blackout-revival
53. https://blackout.miraheze.org/wiki/Acts
54. https://blackout.miraheze.org/wiki/Category:Canal_District
55. https://blackout.miraheze.org/wiki/Classes (+ /Medic, /Marksman, /Demolitionist, /Tactician)
56. https://blackout.miraheze.org/wiki/Lunar_Trader
57. https://blackout.miraheze.org/wiki/Warcaskets
58. https://blackout.miraheze.org/wiki/Nightbounds (+ subpages Wraith, Flare, Shockbane, Hellfire, Shademirror, Dreadcoil, Pyreblast, Vapormaw, Voidshackle)
59. https://blackout.miraheze.org/wiki/Journal
60. https://blackout.miraheze.org/wiki/Lore , https://blackout.miraheze.org/wiki/Blackout_District
61. https://blackout.miraheze.org/wiki/Blackout_(event)
62. https://www.youtube.com/watch?v=n-csz6QuJfM
63. https://www.youtube.com/watch?v=Bop-gleCyrY
64. https://www.youtube.com/watch?v=supzz4kBano
65. https://www.youtube.com/watch?v=_kKu-PnvXbQ , https://www.youtube.com/watch?v=SmnaVYHWZwo , https://www.youtube.com/watch?v=DtafkkoTIW8 , https://www.youtube.com/watch?v=hnItqLWhb58 , https://www.youtube.com/watch?v=q8c9JroRBM8 (the search returned the quotes across this set; which video each quote came from is uncertain)
66. https://itemlevel.net/blackout-easiest-progression-guide
