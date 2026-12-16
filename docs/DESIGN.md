# Zombie Siege: game design

A co-op horde defence game for 1–4 players. Pick a hero, defend the power core in the middle of a
base on one of three stages through 10 waves of zombies, hire defenders on pads between waves, beat
two boss waves, then run to the extraction chopper.

## Flow

| Phase | Place | What happens |
| --- | --- | --- |
| Lobby | Lobby | Pick a hero, then press QUICK DEPLOY: it puts you in the first squad that has players and room, or else an empty one, and if you're alone with bots on, starts at once. To play with friends, step on one of three squad pads (up to 4 per squad). The first player in a squad is the host: they pick the stage (Random, Outpost, Dockyard or Relay Station) and difficulty (Easy, Normal, Hard, Nightmare), choose whether bots fill the empty slots (on by default) and can start early. A player who isn't in a squad yet can set the stage and difficulty they'd like on the Quick Deploy card; a squad they start takes those. A 20 s countdown starts with the first player, dropping to 5 s when the squad is full; then the squad is teleported to its own match server. |
| Waiting | Match | Squad members arrive (the match starts when all are in, or after 25 s). If the match place was joined directly (e.g. in Studio), the first player is host and starts the mission. |
| Prep | Match | 35 s before wave 1, 25 s before the others. Hire defenders, swap heroes (H). Everyone pressing Ready skips the timer. |
| Card pick | Match | After waves 2, 4, 6 and 8, the prep phase opens with an upgrade card pick (see below). |
| Wave | Match | Zombies come down three lanes (north, east, west) through the gates. The wave ends when all are dead. +60 coins each. |
| Boss waves | Match | Waves 5 and 10 add the Behemoth (wave 10 has two). |
| Extraction | Match | After wave 10 the south gate opens and a chopper flies in to the landing zone. Be standing on the pad, alive, when the 50 s timer ends. The core no longer matters. |
| Results | Match | Victory if any player extracted; defeat if the core is destroyed during a wave or nobody reached the pad. Then everyone is teleported back to the lobby. |

## Stages

Every stage has the core in the middle of a base, three lanes in, eight defence pads (two at each
entrance, two by the core), a player spawn, two ammo crates and an extraction gate leading to the
landing zone. The match server builds the stage the host picked once the squad's first player arrives
(it waits up to 20 s, then picks at random). Each stage lights itself from dusk to night as the waves go
on.

| Stage | Look | How it plays |
| --- | --- | --- |
| Outpost | A walled sci-fi outpost in an alien jungle. | Three open lanes of about the same length meet the north, east and west gates. |
| Dockyard | A rainy cargo port at night, a floodlit container yard round the core. | North: a long, straight, open road (long sight lines). East: a tight maze of container stacks (blind corners, longest walk). West: the waterfront under the quay cranes. The chopper lands at the end of the pier. |
| Relay Station | A snowbound mountain comms station on a walled plateau. | North: a winding canyon, then a steep ramp. East: over a long bridge across the frozen gorge (a choke point). West: a switchback climbing the plateau's flank. The chopper lands on the ridge to the south. |

`tests/check_stage_paths.luau` walks every lane of every stage on a real server the way the zombies
do and checks the pads, spawn, crates and landing zone are clear.

## Bots

With "fill with bots" on, every empty slot in a squad of 4 gets an AI hero, preferring heroes nobody
in the squad plays. If a player leaves mid-match a bot takes their place; if they come back, a bot
leaves. Bots use the same attacks, abilities and cards as players. Each bot holds one of the three
gates, fights zombies in reach, uses abilities when they pay off (a slam into a crowd, a grenade at a
cluster, guard or roll when hurt), revives downed teammates, and runs to the landing zone during
extraction. Bots can be downed and revived like players. Zombie numbers and boss health count bots as
squad members.

## Upgrade cards

After every second wave each player picks one of three cards (a random one is taken if the timer runs
out). Rerolling costs 40 coins, then 20 more each time. Cards stack for the rest of the match. Bots
pick one at random. Rarer cards get more likely as the match goes on. All cards are in
`src/shared/Config/Cards.luau`:

| Rarity | Cards |
| --- | --- |
| Common | Toughness (+20% max health), Sharpened Edge (+12% damage), Adrenaline (+10% attack speed), Fleet Foot (+2 speed), Regeneration (2 HP/s), Greed (+30% coins), War Chest (+150 coins), Reinforced Core (+15% core health, +400 repair), Hiring Discount (defenders −20%), Quick Hands (Gunslinger: +50% magazine, faster reloads), Long Reach (melee heroes: +20% reach) |
| Rare | Quick Recovery (−15% cooldowns), Vampiric (4% lifesteal), Lucky Strikes (+10% double-damage chance), Iron Skin (−12% damage taken), Blast Radius (+30% ability area), Executioner (+50% damage to zombies under 30% health), Field Engineer (your defenders +40% health and damage), Bounty Hunter (+35% boss damage) |
| Epic | Chain Reaction (20% of kills explode), Second Wind (get up on your own once per wave), Berserker (+25% damage, +15% attack speed, +10% damage taken), Juggernaut (+40% max health, −10% damage taken, −1 speed) |

## Heroes

| Hero | HP | Primary (LMB) | Q | E | F |
| --- | --- | --- | --- | --- | --- |
| Vanguard (buster sword) | 260 | 3-hit sword combo | Ground Slam: AoE + knockback | Cyclone: 2.4 s spinning slash | Iron Guard: −70% damage for 4 s, draws zombies |
| Gunslinger (dual pistols) | 150 | 7 shots/s hitscan, 24-round magazine, headshots ×1.5 | Frag Grenade | Combat Roll: dash, brief invulnerability, instant reload | Dead Eye: 5 s of double fire rate, no reloading |
| Ravager (twin axes) | 200 | fast alternating chops | Axe Throw: pierces a line of zombies | Whirlwind: 3 s spin with a speed boost | Battle Rage: +50% damage and 25% lifesteal for 7 s |

Players keep their own Roblox avatar (forced to R15); the hero adds the weapons, stats and moves.

Going to 0 HP downs you instead of killing you: you crawl for 15 s and a teammate can revive you by
holding G next to you. If nobody does, you die and respawn after 8 s.

## Zombies

| Zombie | Notes |
| --- | --- |
| Walker | Slow, the bulk of every wave. |
| Runner | Fast and fragile. |
| Brute | 1.4× size, lots of health, knocks players back, hits the core hard. |
| Spitter | Lobs acid from 45 studs. |
| Boomer | Runs up and explodes. Shoot it first and the blast hurts the zombies around it instead. |
| Behemoth (boss) | 2.6× size, ground slam with knockback. Health scales with player count. |

Zombie health grows 8% per wave; counts grow 35% per extra player.

## Defenders

Hire on the 8 glowing pads (2 inside each gate, 2 beside the core) with coins from kills.

| Defender | Cost | Role |
| --- | --- | --- |
| Rifleman | 100 | Shoots zombies in sight up to 60 studs. |
| Knight | 150 | Tough melee guard; zombies nearby attack it first. |
| Medic | 125 | Heals players and defenders nearby, and repairs the core when placed beside it. |

## Controls

| Action | Keyboard / mouse | Gamepad | Touch |
| --- | --- | --- | --- |
| Attack | LMB (hold) | R2 | Attack button |
| Abilities | Q, E, F | L1, R1, Y | Q / E / F buttons |
| Reload | R | X | R button |
| Hire defender / revive | G | D-pad up | tap the prompt |
| Hero menu | H | — | HEROES button |
| Shift lock on/off (on by default; off frees the mouse and you aim at the cursor) | Shift (or Ctrl) | — | — |

## Code layout

| Path | In Studio | What |
| --- | --- | --- |
| `src/shared/Config/` | ReplicatedStorage.Shared.Config | All tuning: heroes, zombies, waves, defenders, match timings. |
| `src/shared/AnimLibrary.luau` | ReplicatedStorage.Shared | Chooses uploaded animation or Blender keyframe data. |
| `src/shared/Generated/` | ReplicatedStorage.Shared.Generated | `AssetIds` (written by the upload tool), `AnimationData` (written by the Blender exporter). |
| `src/match/server/Systems/` | ServerScriptService.Server.Systems (match) | Map (MapBuilder picks the stage), assets, players, combat, bots, cards and stats, zombies, defenders, core, match loop. |
| `src/match/server/Stages/` | ServerScriptService.Server.Stages (match) | One module per stage (`Outpost`, `Dockyard`, `RelayStation`) and the shared building blocks (`Kit`). The list shown in the lobby is `src/shared/Config/Stages.luau`. |
| `src/match/client/Controllers/` | StarterPlayerScripts.Client.Controllers (match) | Animation, effects, camera, input, HUD, hero menu, hire menu, card picker. |
| `src/lobby/` | the lobby place | Lobby map, squads and teleport, hero statues, lobby UI. |
| `src/shared/UI/` | ReplicatedStorage.Shared.UI | UI helpers and hero cards used by both places. |

The server is authoritative: clients play animations immediately and send attack requests; the
server checks cooldowns, waits for each animation's impact time and works out hits.
