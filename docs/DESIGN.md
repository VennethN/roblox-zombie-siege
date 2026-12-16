# Zombie Siege: game design

A co-op horde defence game for 1–4 players. Pick a hero, defend the power core in the middle of a
walled base through 10 waves of zombies, hire defenders on pads between waves, beat two boss waves,
then run to the extraction chopper.

## Match flow

| Phase | What happens |
| --- | --- |
| Lobby | Pick a hero, press Ready. A 20 s countdown starts once someone is ready; it drops to 3 s when everyone is. |
| Prep | 35 s before wave 1, 25 s before the others. Hire defenders, swap heroes (H). Everyone pressing Ready skips the timer. |
| Wave | Zombies come down three lanes (north, east, west) through the gates. The wave ends when all are dead. +60 coins each. |
| Boss waves | Waves 5 and 10 add the Behemoth (wave 10 has two). |
| Extraction | After wave 10 the south gate opens and a chopper flies in to the landing zone. Be standing on the pad, alive, when the 50 s timer ends. The core no longer matters. |
| Results | Victory if anyone extracted; defeat if the core is destroyed during a wave or nobody reached the pad. Then back to the lobby. |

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
| Free the mouse | Left Ctrl | — | — |

## Code layout

| Path | In Studio | What |
| --- | --- | --- |
| `src/shared/Config/` | ReplicatedStorage.Shared.Config | All tuning: heroes, zombies, waves, defenders, match timings. |
| `src/shared/AnimLibrary.luau` | ReplicatedStorage.Shared | Chooses uploaded animation or Blender keyframe data. |
| `src/shared/Generated/` | ReplicatedStorage.Shared.Generated | `AssetIds` (written by the upload tool), `AnimationData` (written by the Blender exporter). |
| `src/server/Systems/` | ServerScriptService.Server.Systems | Map, assets, players, combat, zombies, defenders, core, match loop. |
| `src/client/Controllers/` | StarterPlayerScripts.Client.Controllers | Animation, effects, camera, input, HUD, hero select, hire menu. |

The server is authoritative: clients play animations immediately and send attack requests; the
server checks cooldowns, waits for each animation's impact time and works out hits.
