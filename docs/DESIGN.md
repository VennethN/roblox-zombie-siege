# Zombie Siege: game design (grounded rebuild)

A co-op first-person survival shooter for 1–4 players (bots fill empty slots). A squad drops into one
of three campaign maps and fights through six acts of one long night: at each act's site they power a
beacon and hold its circle of light against the infected, draft field upgrades between rounds, restock
at supply drops, beat the campaign's boss and reach the evac. Each campaign tells its own story through
a radio contact, notes found in the map and a field codex of the infected.

The feel comes from Blackout: Revival's co-op mode The Final Eclipse (research in `docs/research/`):
grounded guns with travel time and real recoil, a body that breaks (limbs, bleeding, downed and
revived), short frantic waves broken by short breathers, a run that escalates act by act, and darkness
that makes every light matter. Names, maps, characters, enemies and stories here are our own.

## A run (about 20–25 minutes)

| Step | What happens |
| --- | --- |
| Lobby | Pick a hero (H), spend its tree points (T), pick a map (M: Random, Low Tide, Cold Iron or Green Silence, each card with its region, boss, weather and your progress), then SET OUT or a squad pad. In a squad the host picks the map, difficulty and modifiers and whether bots fill the squad. |
| Insertion | The squad spawns at the campaign's insertion point. The radio contact briefs them. The first beacon is marked. |
| Power the beacon | Walk to the act's beacon and hold E to feed it scrip (the squad's scrip is pooled at the beacon). When paid, the beacon lights a circle about 55 studs across and the act starts. Act I's beacon is free. |
| Act | The act's rounds are fought inside the circle. Standing outside the light hurts ("the Dark": after 2 s, 6 HP/s rising to 20 HP/s). The infected come from outside it. |
| Round | One or two waves. A wave ends when its kill quota is met (more infected keep spawning up to the alive cap). 15 s between waves. |
| Draft | Before every round except the first, each player drafts 1 of 4 field upgrades (2 drafts per round from Act III). |
| Act clear | After the act's last round the beacon dims and the next site's beacon is marked. The squad has 120 s to reach it and power it (a radio beat plays). At 30 s left: "THE DARK IS RISING". At 0 the Stalker appears: an unkillable hunter. Powering the beacon (now at double cost) burns it away. |
| Supply round | After rounds 5 and 10 and before the boss: a supply cache lands at one of the map's supply sites for 120 s (or until everyone votes to skip). No infected spawn and the Dark lifts, so the cache can be reached wherever it lands. Buy ammo, meds, armour, a gas mask, throwables and weapons with scrip. The act's timers pause. |
| Act VI: boss | The last beacon is at the boss arena. The campaign's boss fights inside the circle with waves. Every 20 % of its health it raises a shroud (invulnerable) and three pustules grow round the arena; destroying them (or clearing the wave that comes with them) drops the shroud. |
| Evac | When the boss dies, the radio at the landing zone can call the evac (paid in scrip). The final surge starts: 150 s of the heaviest horde of the run, then the evac arrives and waits 30 s. Everyone standing in the landing zone when it leaves is extracted. |
| Results | Victory if anyone extracted. The run fails when every player is downed or dead at once, or a player quits the last slot. Retry re-queues the same squad with the same settings. |

### Acts

| Act | Rounds × waves | New infected | Threat | Perk capacity |
| --- | --- | --- | --- | --- |
| I | 2 × 1 | Shambler | — | 6 |
| II | 3 × 1 | Runner, Bloater, Howler | the campaign's weather (rising tide, whiteout, spore drift) | 12 |
| III | 3 × 2 | Spitter, Binder | Power failure: the site's lamps die, the beacon dims; flashlights only | 18 |
| IV | 3 × 2 | Ripper, Brute | Infected hits cause bleeding | 24 |
| V | 3 × 2 | Leech (Veteran and Nightmare only) | Shrouded infected: some are hard to see until close | 30 |
| VI | boss + waves | the campaign's boss | Rot: a hit cuts healing received by 30 % for 8 s | 36 |

Infected health rises each act (×1, 1.3, 1.7, 2.2, 2.8, 3.4). An infected that first appears in a
later act has the health in the table below in that act, and grows from there by the ratio of the
multipliers (a Brute has 700 in act IV and 700 × 2.8 / 2.2 ≈ 890 in act V). The alive cap rises with the
act and the squad size.

## Scrip (the run's money)

Earned: kills (Shambler 15, Runner 20, Bloater/Howler/Spitter/Binder 40, Ripper 90, Brute 120, Leech
80, boss 1,000 each), assists at half, +50 per revive, +60 per round cleared. Spent: beacons (Act II
1,000, III 2,000, IV 3,000, V 4,000, VI 6,000), the evac (3,000), supply drops and draft rerolls.
Beacon and evac prices scale with squad size (×0.5 solo, ×0.7 two, ×0.85 three, ×1 four). Everyone's
scrip counts at a beacon: holding E feeds it from your own pocket first, then from teammates standing in
the circle (bots chip in automatically).

## Field upgrades (the draft)

Each round each player is offered 4 upgrades and takes one, burns the offer (+40 scrip) or rerolls it
(80 scrip, rising by 40 each time). Upgrades cost stars (1–4) against the act's capacity (6, +6 per
act). An upgrade that doesn't fit isn't offered; 3-star upgrades appear from Act II, 4-star from Act
III. About 30 neutral upgrades (stat bonuses and on-kill/on-reload/on-revive effects) and 4 per hero.
At Act III each hero also gets its signature weapon (a stronger version of its weapon), and at Act V
its signature upgrade.

## The body

- 100 HP. Six limbs with their own health (head 40, arms 60, legs 70, torso uses the main bar). A hit
  takes health from the main bar and from the limb it lands on. Infected pick a limb by attack type
  (claws: arms and torso; lunges: legs; the Ripper: the head).
- A limb at 0 is **fractured**: a leg slows you 25 % (both legs: no sprint, no jump), an arm makes aim
  sway and slows reloads 30 %, the head blurs your vision and makes your ears ring. Fractures heal
  with a splint or a medkit, or by themselves after 90 s.
- **Bleeding** (from claws in Act IV, Rippers, Binders): 1 HP/s per stack (up to 3), −15 % speed;
  any medical item stops it.
- Medical items (slot 4; hold to use, moving at half speed): **Bandage** 2 s, +35 HP, stops bleeding,
  heals the worst limb 40. **Trauma Pad** 2.5 s, +10 HP then +25 over 10 s, stops bleeding.
  **Splint** 2.5 s, mends one fracture. **Medkit** 8 s, full heal, mends everything. **Adrenaline**
  0.8 s, +20 HP, +15 % speed for 8 s, clears concussion. **Lifeline** (passive): the next time you
  go down you get up after 3 s with 30 HP.
- **Downed** at 0 HP: you crawl, can shoot your sidearm (wide spread) and bleed out over 30 s (faster
  while infected hit you). A teammate holds E for 5.5 s to revive you (2.75 s for the Field Medic); any
  damage to the reviver breaks it. You get up with 30 HP. Bleeding out means death: you spectate and
  come back when the next beacon is powered (not on Nightmare).
- Armour (supply drops): light vest (−20 % damage to torso and arms, 150 durability), heavy vest
  (−40 %, 300 durability, −8 % speed), helmet (−50 % to the head, head can't be fractured by one
  hit). Gas mask: blocks Spitter gas while its filter lasts (60 s of gas per filter).

## Movement

Walk 14, sprint 21 (Shift; 14 stamina/s from a 100 stamina bar, regen 22/s after 0.8 s), crouch 7 (C
toggles), slide (C while sprinting: 0.7 s, 25 stamina), jump (Space, 12 stamina; repeated jumps lengthen
the cooldown). Aiming down sights walks at 55–80 % speed and reloading at 60–85 % depending on the gun.
Falls over 18 studs hurt the legs; press C just before landing to roll and halve it. Injuries, bleeding
and heavy armour slow you.

## Gunplay

- First person. A view model (arms and gun) sways with the mouse, bobs with your steps, drops low when
  sprinting and lines the gun's own sights up with the centre of the screen when aiming.
- Bullets are projectiles: 1,500–2,600 studs/s with a little drop. Hits are checked on the shooter's
  screen and confirmed by the server (line of sight, timing, distance, fire rate).
- Recoil climbs mostly vertically with a small horizontal drift, recovers part of the way when you stop
  firing, and is lower when aiming and crouched. Hip fire has a small cone; moving widens it.
- Damage by zone: head ×2.5, torso ×1, limbs ×0.75. Shots pierce infected (shotguns little, rifles
  some, bolt rifles a lot), losing damage each time.
- Each gun has a magazine and a reserve. Reloading with a round chambered is faster than an empty
  reload. Ammo is refilled at supply drops and by the Gunner's ammo crate.
- Weapon slots: 1 primary, 2 sidearm, 3 melee, 4 medical, 5 throwable. Mouse wheel cycles. V toggles
  fire mode (guns) or blocks (melee).
- Melee: light attack (LMB, 8 stamina), heavy attack (RMB, 20 stamina, staggers), block (V, reduces
  damage by 70 % and drains stamina). A block that starts just before an infected's hit lands is a
  **parry**: no damage and the attacker staggers.

### Hit feel

- Every hit gives a tick (two variations, at most one every 45 ms) and the X at the centre pops: gold with a
  ring for headshots, red with a heavy thunk for kills.
- Damage numbers rise from the target, merged per target for 0.35 s: white, gold for headshots, large red for
  kills.
- A struck Hollow flashes white and sheds dark ash (no blood); steel and stone throw sparks.
- A kill bursts ash and embers with a short warm light and a crumbling sound. The body tips over round its
  feet (drawn on each screen, so it is smooth), lies a moment, then crumbles to ash and sinks; the server
  removes it 1.6 s after death. The dragon and bursting kinds have their own ends.
- Kills less than 3 s apart count up under the crosshair: ×N, then CLEAVING (4), RAMPAGE (6), UNSTOPPABLE (10).
- Melee: your screen predicts the blade landing at the swing's impact frame. The swing freezes for a few
  hundredths of a second (hit-stop; longer for heavy blows), the camera kicks, sparks and ash fly and the
  struck Hollow freezes too. Blades leave a swing trail. A hit the server confirms but your screen did not
  predict plays the same feedback then.

## Heroes

The classes became six fantasy heroes (docs/FANTASY.md). Each has a fixed weapon set and fixed skills (Q and
F); power cards add to them. Internal ids are the heroes' names; the old class ids still resolve
(`Classes.Legacy`: Vanguard → Breaker, Scout → Ranger, Breacher → Knight, Gunner → Arcanist, Medic → Cleric,
Rifleman → Gunslinger), and saved profiles migrate their XP, levels and weapon choice on load. Every hero can
fight while downed: with the flintlock sidearm, or with the crossbow or the pistols they carry.

| Hero | Weapons (slots) | Q | F | Innate |
| --- | --- | --- | --- | --- |
| Breaker | 1 Buster sword (two-handed: light 66, a 150° sweep that cleaves up to 4; heavy 165, overhead, staggers 1.5 s, hits up to 3); 2 Flintlock | Earthsplitter (14 s): a shockwave line 26 studs ahead, 6 wide: 90 damage, 1.4 s stagger, knock-back | Unbreakable (40 s): 6 s of half damage, no knock-back or daze, and the Hollow within 24 studs turn on you | Brawn: +40 health; heavies cleave through everything in their arc |
| Ranger | 1 Longbow (hold to draw, full in 0.6 s: 135 damage and 480 studs/s at full, from a quarter of the damage and 40 % of the speed at the lightest loose; arrows drop and pierce one; a quiver of 40, no magazines); 2 Flintlock; 3 Hunting knife | Volley (20 s): arrows rain on the spot you aim at (up to 90 studs) for 3 s, 55 damage a second within 10 studs | Snare (12 s): a trap at your feet; the first (up to 3) Hollow to step in are held 4 s, hurt 60 and bleed 18 a second; 3 at once | Keen eye: headshots +30 %; a full draw holds steady twice as long |
| Knight | 1 Arming sword and kite shield (light 48, 2 targets; heavy: a shield bash, 38, knocks back and staggers 1.2 s, up to 4); 2 Flintlock | Shield charge (10 s): an 18-stud rush; the Hollow in the way are hit for 45, staggered and thrown aside | Rally banner (45 s): planted for 20 s; allies within 18 studs take 25 % less harm and get stamina back | Bulwark: the shield costs half the stamina; claws and bites hurt 20 % less |
| Arcanist | 1 Rune staff (arcane bolts, 26 each, 7 a second, 5 mana each from a well of 100 that refills at 20/s while casting and 34/s after 0.6 s; RMB held 0.8 s: a heavy bolt, 30 mana, 110 and a 9-stud burst of 80); 2 Flintlock | Fireball (16 s): bursts for 170 in 14 studs where it lands and leaves the ground burning 6 s | Frost nova (24 s): everything within 16 studs takes 35, is stopped 0.8 s and slowed to 40 % for 5 s | Arcane well: mana refills 30 % faster; skills come back 15 % sooner |
| Cleric | 1 Hand crossbow (one bolt, 110, pierces one, 0.95 s reload by itself; a bolt that strikes a squadmate heals them 16); 3 Mace | Mending light (20 s): a thrown mote; everyone within 12 studs heals 40 over 5 s and stops bleeding | Sanctuary (45 s): a ward for 20 s; 4 health a second within 14 studs, mends bones once, revives there twice as fast | Devotion: revives twice as fast; revived allies get up with 25 more health |
| Gunslinger | 1 Twin flintlocks (58 a ball, pierce one, fired hand over hand, right then left, a two-shot load reloaded by the pair in 1.2 s) | Powder bomb (18 s): sticks where it lands and bursts after 2 s | Quickdraw (30 s): 6 s of 60 % faster fire, reloads 2.2 times as fast, 30 % less kick | Steady hands: reloads 25 % faster, 25 % less recoil |

The Flintlock sidearm: one ball (72, pierces one), 1.35 s reload by itself. Level 3 unlocks a second balance of
the same weapon (Ironbreaker, Warbow, Oathblade, Thornwood staff, Repeating crossbow with four bolts, the
Duelling pair); at Act III each hero's weapon becomes its signature (Cleaver of the Fallen: wider sweeps and a
cleaving heavy; Heartseeker: a faster draw, pierces two; Dawnguard: a better shield and a heavier bash;
Starwrought staff: a deeper well, bolts that pierce; Dawnbringer: harder-hitting bolts that heal 26;
Thunderers: faster reloads, pierce two), and at Act V its signature card (Unbroken, Overwatch, Aegis, Arcane
Torrent, Miracle, Last Word).

- **The draw** (Ranger): the server times it (the Draw remote marks its start; a shot carries the draw the client
  saw and counts no more than the server's clock allows). One arrow per draw; the next is nocked in 0.3 s.
- **Mana** (Arcanist): the server keeps the well and refuses bolts it can't pay for; the client predicts it.
- **The shield** (Knight): V raises it. From the front (a 140° arc) it lets 12 % of claws, bites, lunges, slams,
  spit, boss blows and flings through; for 0.3 s after it goes up it parries (no damage, the attacker staggers).
  It drains stamina (half for the Knight); out of stamina the guard drops. A blade's block (the other melee
  weapons) still stops 70 % of claws, bites and lunges only.

## The Hollow (the infected)

The enemies are the Hollow (docs/FANTASY.md): living things emptied by the Blight, in weathered dark fantasy, not
horror. Players only see each kind's display name (`DisplayName` in `src/shared/Config/Enemies.luau`); the code,
saves and tests keep the internal ids in the table. Every kind is an R15 rig in its own colours and materials
(leather skin, cloth, the Troll's stone, the Wight's shimmering spectral skin, the Pale Knight's steel) with a
face of sunken sockets and an ember of light in each, dressed in its Blender gear set (`Inf_<Kind>`).

| Id | Shown as | Act | Health when it first appears | What it does | Counter |
| --- | --- | --- | --- | --- | --- |
| Shambler | Husk | I | 40 | Horde fodder, walking to jogging speed, 8 damage claws. A hollowed villager or soldier: hood, torn tabard, a rusted pauldron | Headshots, keep moving |
| Runner | Ghoul | II | 30 | Sprints at you, 6 damage swipes. Lean, ragged mane, rag wraps | Stop it early |
| Bloater | Rotbelly | II | 140 | Bursts on death into an acid pool (6 s) that hurts and kills downed players fast. Bile belly in leather bands | Kill it away from the squad |
| Howler | Banshee | II | 160 | Stops and shrieks: damages and blurs everyone near it, calls more Hollow. Long jaw under a grave veil | Distance, focus fire |
| Spitter | Wretch | III | 120 | Crouches and spits bile; the cloud deals damage over time. Sackcloth cowl, bile sacs | Gas mask, break line of sight |
| Binder | Wight | III | 200 | Roots itself and tethers a player with its chains, dragging them to a crawl; 40 damage fling if not freed in 4 s. Half-spectral, hooded, chained | Shoot it to snap the tether |
| Ripper | Ravager | IV | 450 | Hunts heads: after a red flash its lunge hits the head hard (fractures it). Bone claws, spined back, hide mantle | Shoot it during the wind-up to cancel |
| Brute | Troll | IV | 700 | Slow; a 3.5 s glowing wind-up then an area slam that concusses (no jump or reload for 3 s); 10 s cooldown. Stone-skinned, horned, mossy | Cover, distance, staggers |
| Leech | Soulleech | V (Veteran+) | 300 | Links nearby Hollow with glowing tendrils, giving them 80 % damage resistance; its grab can be parried. Pale, robed | Kill it first |
| Stalker | the Pale Knight | neglect | unkillable | Spawns when the dark rises; damage only staggers it. An armoured rider-shape in pale steel, a cold slit for eyes | Kindle the wardfire |

### Bosses (act VI)

Each boss fights in the last wardfire's circle with waves round it. Every 20 % of its health it raises a shroud
(it can't be hurt) and three pustules grow in the circle and send out Hollow; destroying them (or clearing the
wave that comes with them) drops the shroud and the boss reels. Health 12,000 for one, +70 % per extra squad
member, times the difficulty. Its name crosses the screen when it arrives.

| Id | Shown as | Campaign | Fight |
| --- | --- | --- | --- |
| Matriarch | the Drowned Queen | Low Tide | A bloated, barnacled drowned thing crowned in coral, kelp-haired, an anchor chain round her: a bile cone, brine orbs that home, a belly stomp to jump, spouts under people, kelp root traps |
| Warden | the Frost Giant | Cold Iron | Rime-crusted iron over furs, a horned helm, an icicle beard, frost runes in the chest: a stomp ring, ice shards that home, a frost cone, clamps, steam vents |
| Dragon | Cindermaw | Green Silence | A dragon (below) |

**Cindermaw.** A wyvern about 48 studs long and 52 across the wings, of dark basalt scales with ember light in
its throat and chest; it flies. It circles the wardfire in the air (climbing over high ground on the way round)
and between breathers: swoops to hover about 30 studs from someone and **sweeps its fire breath** across a 70°
arc (outlined on the ground first; the ground it touches burns for 4 s), **rains fireballs** that home in slowly
and burst (and burn), or **dives**: it pulls up, a shadow and a ring mark the spot near someone, it lands with a
crush and a **shockwave** ring that is jumped like the bosses' stomp. On the ground it turns and stalks the
nearest, **bites** along a line in front of it (a red flash first; a parried bite rocks it back), **sweeps its
tail** all round it (a ring to step out of), breathes a shorter **flame** cone, or **roars** (a blur and two
Hollow called from the dark); after 9-15 s or four attacks it **takes off** again, and after 9-16 s in the air it
must dive. Its shrouds: **it climbs out of reach** and circles high, dropping fireballs, while three **egg sacs**
(the pustules) grow in the circle and send out the brood; when they burst it **falls out of the sky** near the
wardfire (a crash that knocks back whoever is under it) and **reels** on the ground for 4.5 s, head low. Its head
is the weak point (the usual ×2.5 for headshots); its wings take half of the limb damage. Dead, it falls if it was
flying, lies a while and fades. The server moves it (no physics) and each client poses it procedurally from
`DragonRig` (wing beats, neck and tail sway, the jaw, the head following its breath), drawing it a tenth of a
second behind on an interpolated path so its flight is smooth.

## Bots

Bots fill empty squad slots (up to 3) with heroes nobody plays, the Cleric first. They play by the same
rules as players: same loadouts, health, revives, meds and abilities; their shots deal 85 %. The code is
split in two: `BotBrain` decides (a snapshot of the world in, intents out; tested on built scenarios in
`tests/check_bots.luau`) and `BotService` carries the intents out (walking with `BotNav`, shooting,
reviving). A think takes under a millisecond for the squad and never waits.

- **Spacing.** No two squad members (players or bots) stand within about 4 studs of each other. Every
  goal is checked against the players and the goals other bots already took; walking steers round
  teammates; bots spawn on separate spots.
- **Travel.** Bots follow the players in formation: behind and to either side of the player they follow,
  relative to where the player walks. The formation swings round gradually when the player turns (a
  player who stops and looks around doesn't swing it until they keep looking one way for 2 s), and each
  bot takes the slot nearest to it, so bots don't cross each other's paths. Bots sprint when they fall
  behind and walk when close, and never walk out ahead. When a player stands still the slots spread
  wider and the bots watch outwards. With every player down the bots stay by them and one revives; with
  no player alive the first bot leads along the map's route to the armed beacon and waits for anyone who
  falls behind.
- **Holding the light** (waves, breaks, the boss, and the seconds between a beacon lighting and its first
  wave). Bots take posts at 35–70 % of the circle's radius on the sides the infected come from (the
  infected they can see and the site's spawn points), spread apart, facing out, never outside the light.
  The layout changes when the threat moves enough to be worth it (checked every second), not with every
  infected. Holding a post while shooting, a bot sidesteps every couple of seconds; with nothing to shoot
  it looks round. During the boss, bots keep out of its reach; while it is shrouded they go for its
  pustules.
- **Shooting.** Targets are scored: the kind's threat (a Leech, a Ripper or a Brute before a Shambler;
  the Stalker only when it is on someone, to stagger it), how close it is, and whom it is attacking
  (anything on a downed teammate first, a Binder tethering someone, a Ripper winding up its lunge). Bots
  never shoot through walls or past a teammate in the line of fire, react before the first shot, fire
  full-auto weapons in bursts, and reload in lulls (or when empty; with an infected at arm's length an
  empty primary gives way to the sidearm). A Bloater is shot from range and never hit with a blade, never
  next to a downed teammate (its acid would finish them). Bots with bows, staffs, crossbows and pistols
  step back from Hollow clawing at them; the melee heroes (the Breaker, the Knight) close on what is near
  with the blade, swing the heavy at one winding up, and take the flintlock to Bloaters, Spitters,
  Howlers, Leeches and the boss. A bot ranger looses at full draw and aims over a far target for the drop;
  a bot arcanist holds its fire in lulls to let the mana refill; a bot cleric puts healing bolts into hurt
  squadmates when nothing presses.
- **Hazards.** Bots step out of acid, gas, a Brute's slam radius, a boss's cone, geysers and traps, and
  jump the boss's stomp ring.
- **Support.** Bots revive downed teammates (players first, one bot each) when the area round them is
  clear enough, or straight away when they are about to bleed out; otherwise they clear it first from a
  few studs off. They use meds when hurt or bleeding and nothing is close and heal at a sanctuary. Skills
  go where they help: powder bombs and fireballs into packs, volleys on the thickest knot in reach,
  Earthsplitter along a file of Hollow, a shield charge through a knot ahead, frost nova when the crowd is
  close or something winds up beside them, Unbreakable when the crowd is on them, Quickdraw in a fight,
  mending light to the hurt, a sanctuary by the hurt or by someone being revived, a rally banner at the
  post when a pack comes, snares at their posts.
- **Supply and evac.** At a supply drop bots go to the cache, restock (a full reserve and two bandages,
  since they earn no kill scrip to shop with) and hold round it (if the cache is out in the dark, at the
  edge of the light nearest it). For the evac they spread out inside the landing zone and stay there.

## Difficulty and modifiers

| Difficulty | Infected health | Infected damage | Alive cap (solo / +per player) | XP |
| --- | --- | --- | --- | --- |
| Recruit | ×0.75 | ×0.7 | 16 / +4 | ×0.75 |
| Survivor | ×1 | ×1 | 20 / +5 | ×1 |
| Veteran | ×1.35 | ×1.3 | 24 / +5 | ×1.5 |
| Nightmare | ×1.8 | ×1.6 | 28 / +6 | ×2 (no respawns) |

Modifiers the host can switch on (+XP each): Dark Hours (no lamps all run), Horde (alive cap ×1.5),
Titans (half the spawns, double health), Sudden Death (no downed state), Bloodlust (every hit bleeds).

## Look: materials and light

Weathered heroic fantasy at dusk and night (docs/FANTASY.md "Look"): warm firelight against cold
moonlight, worn stone, timber, iron and cloth; runes and spells glow cool cyan or gold; no neon candy, no
blood. Both places use Future lighting (`Lighting.Technology = Future` in the project files) and the 2022
material set (`MaterialService.Use2022Materials`, set in the project files; game scripts can't read it, so
`tests/check_look.luau` checks it in the built place files with Lune). Scripts never write members that only
plugins and Open Cloud may write (`Lighting.LightingStyle`, `PrioritizeLightingQuality`, `Terrain.Decoration`,
`Terrain.GrassLength`, ...): live servers refuse them, and `tests/check_static.py` fails on them.

- **Materials.** Nothing the map and lobby builders make is SmoothPlastic, and only real plastics are
  Plastic. Walls are rubble stone, brick or plaster by colour (`Kit.facade`); sheds, barns and cabins are
  timber with shingle, tile or thatch roofs; quays, sluices and terraces are dressed stone; ground is cobbles,
  flags, planks or earth. The models' materials come from `docs/ASSETS.md` ("Generated styles"); NPC clothes
  are Fabric, skin the avatar's matte Plastic.
- **Dressing.** The shared pieces (`Maps/Kit.luau`) are of the world: hanging lanterns on timber posts and
  lantern masts instead of street lamps and floods, brazier towers (rune crystals for the cold lights),
  stone fire bowls, stone-and-timber barricades, casks, carts and wagons, wicker hurdles, a stone landing
  field with runes for the airship. Every site has two rune stones and two banners, kept clear of the
  spawn, supply and note points.
- **Weathering.** Repeated surfaces each get a slightly different shade from their position (`Kit.weather`:
  a hash plus smooth noise, never the map's random generator, so layouts don't change); bases of walls and
  barricades are grimier.
- **Terrain.** Low Tide's harbour is the tide plane (murky green-grey glass, slightly reflective); Green
  Silence's river is murky brown-green terrain water.
- **Glow.** Neon only on things that give light (lantern panes, fires, braziers, rune crystals, the
  wardfire, spells), kept modest: lit windows are a dim, half-transparent warm glow.
- **Light per campaign** (`StageLighting.Presets`, dusk at act I blending to night by act VI; clock about
  17.8 at dusk and 23.4 at night): environment diffuse light and reflections at 1 so the materials read, a
  golden key light at dusk and blue-violet moonlight at night, Atmosphere pushed back so it gives depth
  without hiding the play space, bloom that only catches flames and runes (threshold 1.1–1.5). Low Tide: a
  warm haze under heavy cloud, then a cold wet night. Cold Iron: low sun on the snow with violet shadows,
  then a moonlit night with thousands of stars. Green Silence: a golden humid haze with sun shafts, then a
  blue-green night. The act II storm thickens the haze; the act III blackout drops the light to the flames
  that are left (brightness 0.35, still readable).
- **Flames.** Lanterns, braziers and the wardfire are warm orange (about 1,900-2,400 K); rune crystals and
  spells are cool; each glowing part is a little paler than its light.

`tests/check_look.luau` reports, per map, the visible surface by material, the colour spread of the main
materials, the lights, terrain and the values of every preset, and fails on SmoothPlastic or Plastic in
the maps, SmoothPlastic in the models, environment light far from 1 or a glaring bloom.

## Progression

Saved per player: XP and level per hero (level 3 unlocks a second balance of the hero's weapon, level 6 +2
power card capacity; profiles saved under the old class ids migrate), each hero's tree, journal notes
found per campaign, codex entries unlocked, campaigns cleared per difficulty, settings (field of view,
mouse and aim sensitivity, volume, view).

### Hero trees (the roguelite part)

Every run, won or lost, gives the hero you played XP (kills, rounds, acts, the escape, times the
difficulty). Every hero level is a **tree point** for that hero, spent in the lobby (T, or HERO TREE) and
taken back for free at any time there. What the points buy applies to every run as that hero
(`Shared.Config.Talents`, applied by PlayerService on spawn):

| Branch | Tier 1 (3 ranks) | Tier 2 (2) | Tier 3 (2) | Tier 4 (1) |
| --- | --- | --- | --- | --- |
| The hero's own (Steel, Hunt, Oath, Runes, Faith, Powder) | +5% weapon damage | the weapon's own (kill heals, draw, shield, mana, reload) | the hero's own (Earthsplitter reach, headshots, parry window, mana refill, skill healing, recoil) | a card effect: Blood Price (3% lifesteal), Finishing Shot, Front Line, Chain Reaction, Lay on Hands, Ammo Siphon |
| Mettle | +8 max health | 4% less damage taken | remedies heal 10% more, revive 12% faster | Second Wind: once per act, get back up by yourself |
| Fortune | both skills recharge 5% faster | start each run with 40 embers, gather 5% more | one more card in every draft; the first reroll free | Head Start: start each run holding a random power card |

A node needs a rank in the one above it. A full tree costs 24 points and a level-20 hero has 19, so
each hero is built one way or another. The level-up line on the results screen points to the tree. The
lobby saves before a squad teleports, so points spent just before setting out reach the match.

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Fire / attack (bow: hold to draw, release to loose) | LMB | R2 |
| Aim / heavy attack (staff: hold to focus and charge, release to cast the heavy bolt) | RMB | L2 |
| Reload (bow: let the string down) | R | X |
| Weapon slots | 1–5, mouse wheel | Y cycles |
| Fire mode / block (the Knight: raise the shield) | V | D-pad left |
| Abilities | Q, F | L1, R1 |
| Quick throw | G | D-pad right |
| Interact (hold) | E | Square / X hold |
| Sprint / crouch / slide / jump | Shift / C / C while sprinting / Space | L3 / B / B / A |
| Flashlight | L | D-pad up |
| First / third person (saved) | B | R3 |
| Shift lock on / off (third person; off frees the mouse: attacks go at the cursor, hold RMB to turn) | Ctrl | — |
| Third-person zoom | I / O | — |
| Run status (upgrades, squad) | Tab | Select |
