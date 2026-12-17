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
| Lobby | Pick a class, then Quick Deploy or a squad pad. The host picks the campaign, difficulty and modifiers and whether bots fill the squad. |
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
III. About 30 neutral upgrades (stat bonuses and on-kill/on-reload/on-revive effects) and 3 per class.
At Act III each class also gets its signature weapon (a stronger version of its primary), and at Act V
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

## Classes

Every class has a primary, the P9 pistol, a melee weapon, two abilities (Q and F) and an innate trait.

| Class | Primary | Melee | Q | F | Innate |
| --- | --- | --- | --- | --- | --- |
| Rifleman | R7 rifle (7.62, 30 rounds) | knife | Frag grenade | Adrenal shot (self: +25 HP over 5 s, +15 % speed) | +20 % reserve ammo, reloads 15 % faster |
| Field Medic | Vesper SMG (9 mm, 30) | knife | Med pack (thrown: heals 40 over 5 s in an area, stops bleeding) | Trauma station (deployed 20 s: 4 HP/s nearby, mends fractures) | Revives twice as fast, revived teammates get +25 HP |
| Scout | L308 bolt rifle (5) | machete | Tripwire mine (up to 3) | Marking flare (infected near it are outlined and take +25 % damage for 10 s) | Headshots +30 %; hold Shift while aiming to steady the scope |
| Breacher | Warden 12 pump shotgun (6) | machete | Pipe bomb | Flashbang (stuns infected for 3 s and cancels their attacks) | −20 % melee damage taken; shotgun hits stagger |
| Gunner | Anvil LMG (100) | knife | Ammo crate (refills the squad's reserve) | Sandbag wall (blocks the infected until they tear it down) | No slowdown while firing, −40 % hip-fire spread, +25 max HP |
| Vanguard | Fire axe (two-handed) | — (the axe) | Shove kick (cone knock-back and stagger) | Rally (squad nearby: +20 HP and −20 % damage taken for 8 s) | +40 max HP, melee kills heal 4 HP, wider parry window |

Signature weapons at Act III: Rifleman R7 with a 45-round magazine and a red dot; Medic Vesper with
healing rounds (hitting a teammate heals them); Scout D10 marksman rifle (semi-auto); Breacher Warden
with slugs; Gunner Anvil with a 150-round belt; Vanguard fire axe whose heavy attack cleaves.

## The infected

Players see original names for the infected (from the campaigns' lore, `src/shared/Story/Codex.luau`): the
Shambler is shown as the Hushed, the Runner as the Bolter, the Bloater as the Swollen, the Spitter as the
Retcher and the Stalker as the Late Man. The table uses the internal ids the code uses.

| Infected | Act | Health when it first appears | What it does | Counter |
| --- | --- | --- | --- | --- |
| Shambler | I | 40 | Horde fodder, walking to jogging speed, 8 damage claws | Headshots, keep moving |
| Runner | II | 30 | Sprints at you, 6 damage swipes | Stop it early |
| Bloater | II | 140 | Bursts on death into an acid pool (6 s) that hurts and kills downed players fast | Kill it away from the squad |
| Howler | II | 160 | Stops and screams: damages and blurs everyone near it, calls more infected | Distance, focus fire |
| Spitter | III | 120 | Crouches and lobs gas; the gas cloud deals damage over time | Gas mask, break line of sight |
| Binder | III | 200 | Roots itself and tethers a player, dragging them to a crawl; 40 damage fling if not freed in 4 s | Shoot it to snap the tether |
| Ripper | IV | 450 | Hunts heads: after a red flash its lunge hits the head hard (fractures it) | Shoot it during the wind-up to cancel |
| Brute | IV | 700 | Slow; a 3.5 s glowing wind-up then an area slam that concusses (no jump or reload for 3 s); 10 s cooldown | Cover, distance, staggers |
| Leech | V (Veteran+) | 300 | Links nearby infected, giving them 80 % damage resistance; its grab can be parried | Kill it first |
| Stalker | neglect | unkillable | Spawns when the dark rises; damage only staggers it | Power the beacon |
| Bosses | VI | see campaigns | Cone attack, homing projectiles, a stomp to jump over, geysers that launch you, root traps; shrouds every 20 % | Keep moving, break shrouds |

## Bots

Bots fill empty squad slots (up to 3) with classes nobody plays, a Medic first. They play by the same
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
  next to a downed teammate (its acid would finish them). Gun bots step back from infected clawing at
  them; the Vanguard closes on what is near with the axe and takes the pistol to Bloaters, Spitters,
  Howlers, Leeches and the boss.
- **Hazards.** Bots step out of acid, gas, a Brute's slam radius, a boss's cone, geysers and traps, and
  jump the boss's stomp ring.
- **Support.** Bots revive downed teammates (players first, one bot each) when the area round them is
  clear enough, or straight away when they are about to bleed out; otherwise they clear it first from a
  few studs off. They use meds when hurt or bleeding and nothing is close, pick up ammo at a Gunner's
  crate and heal at a trauma station. Abilities go where they help: frags and pipe bombs into packs,
  flashbangs on wind-ups near the squad, med packs to the hurt, stations, crates, walls and mines at their
  posts, flares on packs and elites, shoves into crowds, Rally when the squad is hurt.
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

Both places use Future lighting (`Lighting.Technology = Future` in the project files; the engine's
`LightingStyle` Realistic with lighting quality first, which `StageLighting.apply` and the lobby also set)
and the 2022 material set (`MaterialService.Use2022Materials`, set in the project files; game scripts can't
read it, so `tests/check_look.luau` checks it in the built place files with Lune).

- **Materials.** Nothing the map and lobby builders make is SmoothPlastic, and only real plastics (fish
  boxes, the life ring) are Plastic. `Kit.part` defaults to Concrete. Facades follow their colour (`Kit.facade`):
  reds are brick, light colours render (Plaster) or painted brick, greys concrete; gable roofs are clay
  tiles or shingles by colour (slate on the chapel and the sanatorium), shed roofs sheet metal, flat roofs
  bitumen (Asphalt). Paint on the ground is painted concrete or planks, not plastic. Trees are Wood with
  Grass (pine needles) or LeafyGrass (jungle crowns, palms, ferns). The models' materials come from
  `docs/ASSETS.md` ("Generated styles"); NPC clothes are Fabric, skin the avatar's matte Plastic.
- **Weathering.** Repeated surfaces (walls, roofs, barriers, containers, drums, sandbags, posts, vehicles)
  each get a slightly different shade from their position (`Kit.weather`: a hash plus smooth noise, never
  the map's random generator, so layouts don't change); bases of walls and barriers are grimier.
- **Terrain.** Grass carries decoration (blades) where there is grass: Low Tide's hills, Green Silence's
  jungle, the lobby's field. Low Tide's harbour is the tide plane (murky green-grey glass, slightly
  reflective); Green Silence's river is murky brown-green terrain water.
- **Glow.** Neon only on things that give light (lamp lenses, fires, warning and nav lights, the beacon),
  kept modest: lit windows are a dim, half-transparent warm glow, not lamps.
- **Light per campaign** (`StageLighting.Presets`, dusk at act I blending to night by act VI): environment
  diffuse light and reflections at 1 so the materials read, low flat ambient that drops at night, exposure
  carrying the level, Atmosphere, a sky (stars, moon) and clouds per place, mild desaturation and contrast
  with a campaign tint, bloom that only catches the lamps (intensity 0.3–0.5, threshold 1.1–1.6), sun rays
  at dusk and a slight far depth of field. Low Tide: grey-blue rain haze under unbroken overcast, soft
  shadows, no stars. Cold Iron: thin clear air, low sun on the snow with a violet sky away from it, then a
  moonlit night with broken high cloud and many stars. Green Silence: a low humid yellow-green haze with
  sun shafts, then a dark green veiled night. The act II storm thickens the haze; the act III blackout
  drops the light to the lamps that are left.
- **Lamps.** Sodium street lamps (about 2,100 K), halogen floods and lanterns (3,000 K), cool-white LED and
  metal-halide work lights (about 6,500 K, not blue); each lens is a little paler than its light.

`tests/check_look.luau` reports, per map, the visible surface by material, the colour spread of the main
materials, the lights, terrain and the values of every preset, and fails on SmoothPlastic or Plastic in
the maps, SmoothPlastic in the models, environment light far from 1 or a glaring bloom.

## Progression

Saved per player: XP and level per class (level 3 unlocks a second primary, level 6 +2 perk capacity),
journal notes found per campaign, codex entries unlocked, campaigns cleared per difficulty, settings
(field of view, mouse and aim sensitivity, volume).

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Fire / attack | LMB | R2 |
| Aim / heavy attack | RMB | L2 |
| Reload | R | X |
| Weapon slots | 1–5, mouse wheel | Y cycles |
| Fire mode / block | V | D-pad left |
| Abilities | Q, F | L1, R1 |
| Quick throw | G | D-pad right |
| Interact (hold) | E | Square / X hold |
| Sprint / crouch / slide / jump | Shift / C / C while sprinting / Space | L3 / B / B / A |
| Flashlight | L | D-pad up |
| First / third person (saved) | B | R3 |
| Shift lock on / off (third person; off frees the mouse: attacks go at the cursor, hold RMB to turn) | Ctrl | — |
| Third-person zoom | I / O | — |
| Run status (upgrades, squad) | Tab | Select |
