> Research notes on the reference game, gathered at the start of the rebuild (December 2026) by a research agent from wikis, guides, update logs and videos. They describe how that game plays; Zombie Siege borrows the genre and mechanics only, never its names, maps, characters, art or music. See docs/DESIGN.md for what was built.

# The Final Eclipse (TFE) deep dive: how a run plays and feels

This is Blackout: Revival's co-op PvE mode. It launched on 23 May 2025 as a "class-based roguelite with 280+ perks" across five classes. You can start it from the main menu, solo or with friends [1][3].

**How to read this:**
- A bracketed number means the point is confirmed by that source (list at the end).
- **(I)** means my inference.
- Numbers come from the fan-run Miraheze wiki unless noted. Its pages contradict each other in places; I flag conflicts.

**Gaps:** the shared web-search budget ran out partway through, so several things are missing:
- layouts of the two newest maps (Canal Tunnelside, Hollow Town)
- exact relay and extraction positions
- HP for each class
- music cues

Send a follow-up later and I can continue.

## 1. A full run, step by step

**Lobby**
- You load onto ready-up platforms; there is a hidden "Attic" reached by swinging on bars [1].
- A server browser lets you join other runs, even ones already in progress, and you can rejoin your own run from the main menu [3].
- **Choices** [1]:
  - one of 5 classes
  - one of 4 maps: Canal District, Canal Tunnelside, Hollow Town, Azure Forest
  - a difficulty: Standard, Hard (+25% points) or Death Sentence (+100% points)
  - up to **6 modifiers**, each adding a small point bonus

**Modifiers** [1]:

| Modifier | Effect | Points |
|---|---|---|
| Havoc | a different random modifier each round | varies |
| Horde | double spawns | +0% |
| Dark Hours | power out for the whole run | +1% |
| Narrow Scope | one extra perk draw, but each draw shows only 2 perks | +1% |
| Convergence | any enemy type can appear on any map or difficulty | +2% |
| Endurance | double the waves | +2% |
| Shadows | every enemy is always cloaked | +2% |
| Titans | half the spawns, double the enemy HP | +2% |
| Monotype | one enemy type per round | +3% |
| Sudden Death | no downed state (disabled solo) | +3% |
| Dense Flesh | enemies are smaller and faster | +4% |
| Friendly Fire | (disabled solo) | +4% |
| Mystery | perk choices are hidden | +4% |
| Withering | lose 5% of max HP per second; kills heal you | +4% |
| Swarm | up to 30 enemies alive at once | +4% |
| Unity | if one player dies, everyone dies (disabled solo) | +4% |

**Difficulty scaling:** since January 2026, higher difficulties add a rising "Vulnerability" stat instead of negative damage reduction [1][3].

**Acts.** There are 6 acts, each with a name: Calm Before The Storm, The Great Storm, Aftermath, Nightfall Descent, Toxic Tempest, and The Final Eclipse/Extraction [1].

| Act | New enemies | New threats | Perk capacity | Unlocks |
|---|---|---|---|---|
| I | Wraith | none | 20 | — |
| II | Echo, Pyreblast | Earthquake, Cloaked enemies | 40 | 3-star perks |
| III | Vapormaw, Voidshackle | Power Outage | 60 | 4-star perks, 1st class weapon |
| IV | Flare, Shockbane | Bloodlust (enemy hits make you bleed), Eclipsed enemies | 80 | 5-star perks |
| V | Dreadcoil, Shademirror (Hard and up only) | — | 100 | 2nd class weapon |
| VI | HELLFIRE boss (Canal only) | Lunar Rot | 120 | — |

[1][2]

**Rounds and waves**
- **Waves per act**, from the Acts page [2]:
  - Act I: 2 rounds of 1 wave
  - Act II: 3 rounds of 2 waves
  - Act III: 4 waves
  - Act IV and Act V: 6 waves each
  - Act VI: 10 rounds of 1 wave

  That totals about 34 waves, which matches a published "Solo Wave 1–36 Standard" run [39] (I). The main TFE page lists slightly different counts per round [1].
- **Breaks:** about **15 s** between waves [1].
- **Spawning:** waves are no longer a fixed enemy count. A cap on enemies alive at once refills as you kill [1].

**Perk draft**
- Before every round except the first, you pick **1 of 4** perks. From Act III you get 2 draws per round [1].
- The old "fold" option (skip now, take an extra pick later, stacking up to 3) was replaced in December 2026 by **burning** unwanted cards or **rolling 2 random** ones [11][3].

**Relays**
- **Activating (Canal style):**
  - Spend bounty to activate a relay: $1,000 for the first, +$1,000 for each one after, and **$6,000** for the final relay [2][25].
  - A **safe circle** then forms. Leaving it deals rapid damage. You survive the set waves inside it [1][18].
  - Nightbound never attack the relay itself [1].
- **Neglect:**
  - The relay's charge slowly drains and a "RELAY CHARGE CRITICAL" warning appears.
  - If it is fully neglected, an **unkillable Elite Nightbound** spawns with "insane stat boosts".
  - The relay can't be charged while that elite is alive, so the run is over [4]. No timer value was found.
- **Azure Forest (charge-point style):**
  - Some Nightbound carry shard fragments in their torsos.
  - Killing them yields fragments, which you use to charge the relays [1][12].
- **Rewards:** finishing a relay moves you to the next act and gives a class "special perk" [2].
  - The first relay offers a choice: **Relay Regeneration** (2 HP/s near an active relay) or **Quick Cycle** (unequipped weapons reload themselves) [11][3].
  - One page says the Act V relay gives no perk [2].

**Shop rounds** (every **5 rounds**) [1][25][4]
- **Timing:** about **3 minutes**. The shop spawns at one of several set spots, which can change each time. There is a skip button bottom-right, and the round ends early if everyone skips.
- **What's for sale:**
  - Class weapons. Shop items are level-locked.
  - Repairs.
  - Gas masks: buying one before Act III "completely negates" Vapormaw gas [15].
  - Sentry turrets, for the Tactician only [29].
- **Other spending:**
  - Ammo crates cost **$500 in valuables** (valuables are loot items, separate from bounty).
  - Traps cost $500 Stash (banked cash), and Stash also opens secret-lever doors.
- **Machines** (paid in Stash):
  - Puncher, $5,000: random weapon boosts (fire rate, damage, spread, recoil), up to 6 at once.
  - Booster, $2,000: random movement, damage or defence buffs for 5 minutes.
  - Modifier, $3,000: +15 attachment capacity (up to 3 times per weapon), and it also rerolls the weapon's attachments.
  - Upgrader, $15,000: +10 perk capacity for **everyone**. There is one per map. On Canal it sits in a lever-opened Janitor's Room; on Azure it is behind a Purple-keycard gate that opens from Act IV.

**Act VI boss: HELLFIRE** [21][2]
- The relay area is much larger than usual. Of the 10 rounds, about half are boss rounds.
- Each time HELLFIRE loses **one-fifth of its HP**, it "hibernates" and can't be damaged. You then clear a regular wave to bring it back out.
- If you kill it early, the remaining waves are regular Nightbound.
- **Attacks:**
  - Infernal Roar: a fire cone that burns you within seconds.
  - Searing Screech: homing fire projectiles.
  - Eruption Stomp: shockwave and fire fissures; jump at the right moment to avoid being launched.
  - Flame Geysers: launch you, so you take fall damage.
  - Overheat Traps: root you until they explode.
- It is "massive and slow", so keep moving.
- **Lunar Rot:** every enemy hit cuts the healing you receive by **30%** for about 8 s [1].

**Extraction**
- Activating the extraction point needs bounty [4].
- One variant of the Canal map fuels it by killing a wave of **200+ Nightbound** instead of a boss fight [4].
- Fragments found during the run are "extracted for rewards" [3].
- Without extracting, the mode is "technically endless" [1].

**Wipe**
- A game-over screen offers **Retry**, which re-queues the same squad with the same settings [3].
- No source spells out how a run fails beyond everyone dying, the Unity modifier, or the elite (I).

**Other modes (December 2026):** **Onslaught** is one continuous fight with no rounds or shops; **Versus** lets players play as the Nightbound [3].

## 2. Classes ("Agents")

No source gives HP per class. Guides say the Brawler has "high health" [34]. In-run weapon pools come from the class pages [5]–[10].

- **Medic** (backline support)
  - Weapons: Lifekeeper Crossbow whose bolts heal teammates and slow enemies; assault-rifle pool (GALIL ACE 11, FAMAS, M4A1, AK-47, G3, SCAR-17).
  - Perk trees: Lifekeeper, Battle Hardened, Field Surgeon, Hippocratic Oath (chain healing).
  - Altruism: +5 vitality per teammate healed; at 100 you become "Vitalized". Vital Surge: +15% healing on every 5th bolt. There are also Reviving Bolts.
  - Act-unlock weapons: Arctic LMG (a freezing LMG) at Act III; Photon Alternator burst rifle at Act V [6][30].
- **Brawler** (melee front line)
  - Innate perk: Power Strike, +20% melee damage.
  - Starting kit: fists, trench knife, G17 [32]. Melee pool: trench knife, tomahawk, tactical knife, bat, sledgehammer, spear, greataxe, greatsword. The katana unlocks at level 12 [7][30].
  - Act III: Rendbreaker chainsaw-greatsword. Act V: Photon Blades.
  - Perk trees: Street Fighter, Berserker, Combat Engineer, Combat Mastery, Fists of Iron/Fury, Ronin (katana), Undying Will, Unwavering Defense.
  - Example perks:
    - Death's Door: +20% damage below 30% HP.
    - Scaled Punishment: +10% of the target's max HP per hit, capped at 40.
    - Quick Repair: +2% melee durability per parry.
    - Emergency Weld: once per round, a broken weapon comes back at 25% durability.
- **Marksman** (snipers and revolvers)
  - Innate perk: Sniper's Reflex, which chambers 50% faster and readies weapons 30% faster.
  - Act III: RSH-12 revolver.
  - Lethal Precision: a headshot gives +30% reload speed for 5 s.
  - Deadeye Instinct: each headshot adds 10 focus; at 100 you get +200% reload, chamber and aim speed for 30 s.
  - Rifle pool: M24, TRG-04, AWM, AR-BT3, SCAR-20 [8].
- **Demolitionist** (SMGs, explosives, fire)
  - Act III: P90-Z with chain lightning. Act V: RPG-18 that reloads once per round.
  - Ordnance Rig: +carry space and +20% SMG and launcher reload.
  - Rapid Combustion: fire rate stacks up to +25%. Rushing Combustion: reload stacks up to +75% [9][30].
- **Tactician** (shotguns, turrets, drones; "solid solo")
  - Innate perk: Automated Defense, which gives sentries more HP and ammo.
  - Act III: KS-23 shotgun.
  - Perk trees: Drone Master (rated most important; its drone pings enemies), Shotgunner (Close Combat Prodigy: +30% reload for 5 s after a kill), Automated Arsenal (not recommended: sentries have short range and the tree is costly) [10][29].

**Progression:** class levels used to cost points (the first two levels needed 400). In December 2026 they were wiped and refunded as "Upgrade Points"; each class now levels "in its own way" through training and perk trees. Daily and weekly goals and a first-win-of-the-day bonus were added [3][1].

## 3. Perks
- **Size:** 250–280+ perks, grouped into trees. Some are universal ("Neutral"), others class-only. Many require or block other perks. 5-star capstones can need up to 11 prerequisites [11][7].
- **Rarity by star cost:** green 1, blue 2, purple 3, yellow 4 ("Mythic"), red 5 ("Contraband") [1][2].
- **Capacity:** capacity is counted in stars. It starts at **20** and grows **+20 per act**, plus +10 from the Upgrader. Once your remaining capacity can't fit a rarity, perks of that rarity stop being offered [1].
- **Neutral examples** [11]:
  - Iron Will (1★): +15 max HP.
  - Flashguard (3★): −50% flash and concussion effects. Its upgrade Flashproof (5★) gives immunity.
  - Hasty Retreat (2★): +20% sprint speed below 30% HP.
  - Lone Stoat (2★): +10% run speed when more than 100 m from teammates.
  - Balanced Diet (4★): passive regeneration while hunger and thirst are above 2 bars.
  - Craving Hunger (3★): +20% damage dealt and +10% damage taken while hungry.
  - Risk Reload: if it fails, your gun breaks until the next shop.
  - Gambler's Ruin: a failed roll wipes your cash and leaves you **$66,000 in debt** [25].
- **Recommended by players:** health perks first [34].

## 4. Economy inside a run
- **Bounty** pays for relays and extraction; bounty cards are useless in TFE [25]. The general rule is +25 per kill and per looted item [25]. No source gives different values per enemy type or for assists.
- **Valuables** open ammo crates. **Stash** pays for machines, traps and lever doors, and is also earned from challenges [25].
- **Points** equal Lunar Credits earned [25]. Lunar Credits cap at 1,000 and buy armour pieces for 500 each from a trader outside the mode [24].
- **Reviving costs nothing** (I).

## 5. Enemies ("Nightbound")
- **Roster:**
  - Standard: Wraith, Echo, Pyreblast, Voidshackle, Vapormaw, Drifter.
  - Elite: Shockbane, Flare, Shardwarden, Lantern, Dreadcoil, Shademirror.
  - Boss: HELLFIRE.
  - Four more were added in December 2026, unnamed in my sources [12][3].
- **Threat tiers** from the in-game journal: Echo High; Vapormaw Severe; Dreadcoil, Flare and Shockbane Extreme; HELLFIRE Catastrophic [22].
- **Wraith:** **10 / 20 / 40 HP** in Acts I–III and 8 damage per hit. It moves between walking and running speed, in hordes. In later acts its hits cause bleeding (−20% speed) and Lunar Rot [13].
- **Echo:** a close-range screech that damages everyone nearby and distorts vision and hearing. It slows down while screaming. Keep your distance and focus fire [22][31].
- **Pyreblast:** explodes into a neon acid pool when it dies. Smoke grenades cancel the acid. The acid kills downed players faster than a revive can finish, so carry them out. It also destroys turrets [14].
- **Vapormaw** (Act III): crouches and spits gas that applies a "Deadly Gas" damage-over-time effect. A gas mask blocks it but wears down by a quarter of the gas level per tick. Breaking line of sight makes it reposition [15][27].
- **Voidshackle** (Act III):
  - It roots itself and chains a player, who slows to a crawl and sees a warning. If the player doesn't break free, it flings them for **40 damage** on Standard. Shooting it frees you.
  - When it dies, it may set off a void blast that kills everything nearby, after about a **5 s** warning [16].
- **Flare** (Act IV): about **500 HP** and focuses on your head; after a warning, the next hit decapitates you. Shoot it during its Seizing Slam to cancel the slam. It can swap places with the farthest Nightbound, healing both [17].
- **Shockbane** (Act IV):
  - About **600–800 HP** and as slow as a crouching player.
  - Its attack charges for about **4 s** (blue glow, loud sound), hits an area, then cools down for about **10 s**. Its hits "electrify" you: no jumping or reloading.
  - Cover blocks it. You can bait it at the edge of the circle [18].
- **Dreadcoil** (Act V, Hard and up):
  - Its grab is telegraphed by a red sigil and a rising hum. It pulls you out of cover and drains you fast; a perfectly timed parry blocks it.
  - It can link nearby enemies, giving them **80%** damage resistance until you kill it [19].
- **Shademirror** (Act V, Hard and up): steals your equipped weapon and copies your character. When killed it collapses into a shell with high damage reduction; you have **10 s** to perform a finisher, or it revives. Decapitating it before then kills it outright [20].
- **Spawning:** a cap on enemies alive at once refills as you kill [1].

## 6. Maps (summaries; write your own stories)
- **Framing:** the mode is an agency simulation that replays the first outbreak in a quarantined French city [23][4].
- **Canal District:**
  - Where the infection began: "flooded streets, choked canals, crumbling bridges".
  - Landmarks: a movie theatre with a Puncher, a clothing store whose lever opens the Janitor's Room (Upgrader, ammo station, journal), and the HELLFIRE finale [4][1].
- **Azure Forest:**
  - A wooded mountain range on the city's outskirts, described by a pager narrator. A meteor crater just outside the map draws the Nightbound in.
  - Relays are charged with shards rather than bounty. There is no minimap [4][23].
- **Canal Tunnelside:** a tunnel route that ends in a boss [3].
- **Hollow Town:** an abandoned town "under constant attack" [3].
- **Journal:** collectibles include project files and a janitor's messages. Every enemy has a codex entry with its threat tier and a survivor's note (except HELLFIRE) [22].

## 7. Feel
- **Pacing:**
  - About 15 s breaks between waves and about 3 min of shopping every 5 rounds [1].
  - A standard full run is about 34–36 waves (I, from [2][39]).
  - The game-wide average session is about 15–23 minutes [36][37].
- **Escalation:**
  - Each act adds both enemies and environmental "threats": earthquakes, power cuts, cloaked enemies, Lunar Rot. These turn "calm" into "nightfall" into "eclipse" [1][2].
  - Lighting is a mechanic: Power Outage, Dark Hours and Shadows all exist [1][2].
- **Readable tells:** most dangerous attacks are telegraphed:
  - Sound: rising hums, loud charge-ups.
  - Visuals: sigils, colour glows.
  - On-screen text: "Chained…", "RELAY CHARGE CRITICAL", head-damage warnings.
  - Gas-mask cracks on screen [15]–[20][27].
- **Player reception:**
  - Praise: "probably the most fun and addictive I have ever had in a zombie game" [38]; "among the best wave-based zombie shooters on Roblox" [39]; video titles such as "TOO ADDICTING" and "INSANE" [40].
  - A Korean player: it's hard, so adapt by playing rather than reading guides [34].
  - A Japanese guide's poll: 76% "fun" [34].
- **HUD:** confirmed elements are the skip button, warnings and status icons. No source describes a wave counter or bounty display (I).

## 8. Downed, revive and death in TFE
- **Downed rules:** the standard rules apply. You crawl on temporary HP that drains away. A revive is a **5.5 s** hold that breaks on any damage. Teammates can carry you; finishers exist [28].
- **No passive healing while downed** (since December 2026) [3].
- **Modifiers and Medic perks:** Sudden Death removes the downed state, and Unity makes one death a wipe [1]. Medic perks offer reviving bolts and "second wind" effects [6].
- **Spectating:** dead players spectate, with a return button [1].
- **Not documented:** self-revive items, and whether you respawn between rounds (I: assume no respawn until the run ends).

## Design takeaways for an original TFE-style run
1. 6 acts, about 34 waves; 1-wave rounds early, rising to 6 waves per act; 15 s between waves.
2. A perk draft before each round: 1 of 4 cards, with burn or reroll options. Capacity is counted in stars: 20, then +20 per act, up to 120.
3. Five rarities costing 1–5 stars, unlocked by act: 3★ in Act II, 4★ in III, 5★ in IV.
4. Kills earn currency that the squad spends to start the next act's objective: $1k, then +$1k each time, $6k for the last.
5. The objective creates a safe zone that hurts anyone who leaves it. Enemies ignore the objective itself.
6. Objective charge drains when the squad neglects it, then a warning, then an unkillable elite that ends the run (suggest about 60–90 s, I).
7. A shop every 5 rounds for 180 s, at a random one of 3–4 spots, skippable when everyone votes.
8. Three money streams: kill currency → objectives; loot → ammo crates ($500); banked currency → upgrade machines ($2k / $3k / $5k / $15k team-wide).
9. A signature class weapon at Act III and another at Act V.
10. A class innate perk worth about +20–50% on the class's core stat.
11. Fodder HP doubles each act (10, 20, 40); each act also adds 2 new enemy types.
12. Specialists with clear counters: a screamer (distance), acid on death (smoke/carry), gas (a mask that wears out), a binder (shoot it to break free, ~5 s death blast), and a head-hunter whose slam can be interrupted.
13. A 600–800 HP heavy with a 4 s telegraphed area attack and a 10 s cooldown, blocked by cover.
14. Hard-only elites: a grabber that can be parried and shields nearby enemies with 80% damage reduction, and a weapon-stealer that needs a 10 s finisher.
15. A boss with an invulnerable phase every 20% of its HP, during which waves spawn. Also a healing-reduction debuff of −30% for 8 s.
16. A cap on enemies alive at once (about 20–30) that refills as you kill.
17. Up to 6 opt-in modifiers worth +1–4% score each; difficulty multipliers of +25% and +100%.
18. An extraction finale: pay currency, then survive a surge of 200 enemies.
19. Escalating environmental "threats" each act: quake, power cut, cloaked enemies, bleeding hits.
20. One story per map: a collectible journal plus an enemy codex (threat tier + survivor note), with a radio or pager narrator.

## Sources
1. https://blackout.miraheze.org/wiki/The_Final_Eclipse
2. https://blackout.miraheze.org/wiki/Acts
3. https://blackout.miraheze.org/wiki/Update_Log
4. https://blackout.miraheze.org/wiki/Category:Canal_District
5. https://blackout.miraheze.org/wiki/Classes
6. https://blackout.miraheze.org/wiki/Medic
7. https://blackout.miraheze.org/wiki/Brawler
8. https://blackout.miraheze.org/wiki/Marksman
9. https://blackout.miraheze.org/wiki/Demolitionist
10. https://blackout.miraheze.org/wiki/Tactician
11. https://blackout.miraheze.org/wiki/Perks , /Craving_Hunger , /Metabolic_Boost , /Reinforced_Framework
12. https://blackout.miraheze.org/wiki/Nightbounds , /Category:Nightbounds
13. https://blackout.miraheze.org/wiki/Nightbounds/Wraith
14. https://blackout.miraheze.org/wiki/Nightbounds/Pyreblast
15. https://blackout.miraheze.org/wiki/Nightbounds/Vapormaw
16. https://blackout.miraheze.org/wiki/Nightbounds/Voidshackle
17. https://blackout.miraheze.org/wiki/Nightbounds/Flare
18. https://blackout.miraheze.org/wiki/Nightbounds/Shockbane
19. https://blackout.miraheze.org/wiki/Nightbounds/Dreadcoil
20. https://blackout.miraheze.org/wiki/Nightbounds/Shademirror
21. https://blackout.miraheze.org/wiki/Nightbounds/Hellfire
22. https://blackout.miraheze.org/wiki/Journal
23. https://blackout.miraheze.org/wiki/Lore
24. https://blackout.miraheze.org/wiki/Lunar_Trader
25. https://blackout.miraheze.org/wiki/Currency
26. https://blackout.miraheze.org/wiki/Status_Effects
27. https://blackout.miraheze.org/wiki/Gas_Mask
28. https://blackout.miraheze.org/wiki/Reviving
29. https://blackout.miraheze.org/wiki/Sentry_Turret
30. https://blackout.miraheze.org/wiki/Katana , /KS-23 , /P90-Z , /Photon_Blades , /Photon_Alternator
31. https://en.namu.wiki/w/Blackout:%20Revival/Final%20Eclipse/Nightbound
32. https://en.namu.wiki/w/Blackout:%20Revival/Final%20Eclipse/Class
33. https://en.namu.wiki/w/Blackout:%20Revival
34. https://newgame.co.jp/metaverse/en/roblox/8767500166/blackout-revival/guide/ , https://newgame.co.jp/metaverse/en/roblox/8767500166/blackout-revival/
35. https://www.roblox.com/games/8767500166/Blackout-Revival
36. https://www.rolimons.com/game/8767500166
37. https://creatorexchange.io/roblox-game/3326279937/blackout-revival
38. https://www.youtube.com/watch?v=n-csz6QuJfM
39. https://www.youtube.com/watch?v=Bop-gleCyrY
40. https://www.youtube.com/watch?v=rA6X6DIfzi0 , https://www.youtube.com/watch?v=_X4sX5nmalg , https://www.youtube.com/watch?v=xbMHEOZ3yRQ , https://www.youtube.com/watch?v=q8c9JroRBM8 , https://www.youtube.com/watch?v=MQxVR1DvA8g , https://www.youtube.com/watch?v=Y9u8FkGCed8
41. https://blackout.miraheze.org/wiki/Health
