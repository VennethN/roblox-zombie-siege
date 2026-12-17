# Zombie Siege

A grounded co-op first-person survival shooter on Roblox for 1–4 players (bots fill empty slots). A squad
drops into one of three campaign maps and fights through six acts of one long night: at each act's site
they power a beacon and hold its circle of light against the infected, draft field upgrades between
rounds, restock at supply drops, beat the campaign's boss and reach the evac. Each campaign tells its own
story through a radio contact, notes found in the map and a field codex of the infected.

The feel follows Blackout: Revival's co-op mode (research in [docs/research/](docs/research/)): guns with
travel time and real recoil, a body that breaks (limbs, bleeding, downed and revived), short frantic
waves broken by short breathers, and darkness that makes every light matter. Names, maps, characters,
enemies and stories are this game's own.

| Document | What |
| --- | --- |
| [docs/DESIGN.md](docs/DESIGN.md) | The game: a run, acts, scrip, upgrades, the body, movement, gunplay, classes, the infected, difficulty, controls. |
| [docs/CAMPAIGNS.md](docs/CAMPAIGNS.md) | The three campaigns' stories, notes, radio scripts and the codex. |
| [docs/CODE_CONTRACT.md](docs/CODE_CONTRACT.md) | How the code is split: map, infected and story interfaces, remotes. |
| [docs/ASSETS.md](docs/ASSETS.md) | Blender models, markers, animations and icons. Older conventions: [ASSET_CONTRACT.md](docs/ASSET_CONTRACT.md). |
| [docs/AUDIO.md](docs/AUDIO.md) | Every sound and music cue, made in LMMS. |

## Two places

Built from this repository with [Rojo](https://rojo.space):

| Place | Project | Code | What happens there |
| --- | --- | --- | --- |
| Lobby (start place) | `lobby.project.json` | `src/lobby/` | The safehouse: pick a class (and, from level 3, its second primary), then Quick Deploy or step on a squad pad. The host picks the campaign, difficulty, modifiers and bots. The squad is teleported to its own match server. |
| Match | `match.project.json` | `src/match/` | The run; then everyone votes to retry or goes back to the safehouse. |

Both use `src/shared/` (configs, story data, UI helpers, the lobby-to-match hand-off in
`MatchLaunch.luau`). Progress (class XP, journal notes, codex, clears, settings) is saved with
DataStores by `src/match/server/Systems/DataService.luau`, which the lobby uses too.

### Code layout

| Path | What |
| --- | --- |
| `src/shared/Config/` | All tuning: classes, weapons, items, field upgrades, enemies, the run, difficulties, campaigns. |
| `src/shared/Combat/` | Pure math shared by client and server: ballistics, damage, stats, springs. |
| `src/shared/Story/` | Each campaign's story data and the codex. |
| `src/match/server/Systems/` | `Bootstrap` wires everything; `RunDirector` drives a run; `HealthService` (the body), `WeaponService` (shots, hits, melee), `AbilityService`, `PerkService`, `ScripService`, `BeaconService`, `SupplyService`, `StoryService`, `EvacService`, `InfectedService`, `BossService`, `BotService`, `PlayerService`, `DataService`, `AssetLoader`. |
| `src/match/server/Maps/` | The three campaign maps and their building blocks. |
| `src/match/client/Controllers/` | `FPSCamera`, `ViewModel` (arms and gun), `WeaponController`, `MovementController`, `HUD`, `Menus` (draft, supply, status, settings), `StoryUI` (radio, notes, results), `ClassPicker`, `Spectate`, `InfectedFx`, `WeatherFx` (rain, snow or spores round the camera, thunder, gusts), `Objective` (marker over the objective with its distance, a pillar of light, an edge arrow, the run briefing), effects, audio, animation. |

### Try it in Studio

```bash
rojo build match.project.json -o ZombieSiegeMatch.rbxl
rojo build lobby.project.json -o ZombieSiegeLobby.rbxl
```

Teleports don't work in Studio, so test each place on its own. Opened directly, the match place shows
the class picker with a Ready button; the run starts when a player is ready (bots fill the squad).

### Publishing

1. The experience and both places exist under the group that owns the uploaded assets.
2. Publish both, which also writes their ids into `src/shared/Config/Places.luau` (leave out
   `--version-type Published` to save a version without publishing it to players):

```bash
ROBLOX_API_KEY=... python3 tools/publish_places.py --lobby-place-id <lobby id> --match-place-id <match id> --version-type Published
```

## Models, animations and sound

Every model, animation and UI image is made in Blender by the scripts in [`blender/`](blender/) (see
[`blender/README.md`](blender/README.md)); every sound is made in LMMS by [`audio/`](audio/) (see
[`audio/README.md`](audio/README.md)). Upload them to the group with an Open Cloud key that has the
asset read and write permissions:

```bash
ROBLOX_API_KEY=... python3 tools/upload_assets.py --reviewed --group-id <group id>
```

The game always runs without uploads: weapons and props fall back to part-built stand-ins with the same
markers, animations to the keyframes in `src/shared/Generated/AnimationData.luau`, and sounds stay silent
or use a few built-in Roblox sounds.

## Checking the code

```bash
rojo sourcemap match.project.json -o sourcemap.json
luau-lsp analyze --definitions=@roblox=globalTypes.d.luau --sourcemap=sourcemap.json src/match src/shared
python3 tests/check_static.py                      # remotes, sound cues, animations
rojo build match.project.json -o match.rbxl && lune run tests/validate.luau match.rbxl
rojo build lobby.project.json -o lobby.rbxl && lune run tests/validate_lobby.luau lobby.rbxl
lune run tests/check_story.luau                    # campaign stories and codex against the contract
```

On a real Roblox server (Open Cloud Luau execution against the place's latest saved version; these
servers run no physics and have no players, so the tests drive systems directly):

```bash
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 280 tests/check_core.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 300 tests/check_maps.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 300 tests/check_infected.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 120 tests/smoke_audio.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 200 tests/check_viewarms.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <match place> --timeout 600 tests/check_look.luau
python3 tools/run_luau.py --universe-id <universe> --place-id <lobby place> --timeout 120 tests/smoke_lobby.luau
```

`check_maps.luau` builds each campaign and checks walkability, spawn paths, reachability and lamps;
`check_infected.luau` covers every infected type, wave spawning, the AI's pathing and every boss attack;
`smoke_audio.luau` checks that the uploaded audio loads and covers its regions; `check_viewarms.luau` builds
the first-person arms from a real R15 character in a class kit and checks how they pose; `check_look.luau`
reports each map's materials by surface area and the lighting of every preset; `smoke_lobby.luau` builds
the lobby and checks squads, launch data and the class statues.

`check_core.luau` plays a whole run end to end (six acts, supply rounds, boss, evac) with stand-in
infected at fast timings, and checks the configs, the damage and ballistics math, the health system on a
real rig and the asset templates. `globalTypes.d.luau` comes from the
[luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) repository.
