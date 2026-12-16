# Zombie Siege

A Roblox co-op base defence game: pick a hero (a Vanguard with a buster sword, a Gunslinger with dual
pistols or a Ravager with twin axes), hold the power core against 10 waves of zombies with up to three
friends (or bots), hire R15 defenders on pads, pick an upgrade card every two waves, survive two boss
waves and reach the extraction chopper. Everyone plays as their own Roblox avatar in R15.

See [docs/DESIGN.md](docs/DESIGN.md) for the full design and controls.

## Two places

The experience has two places, built from this repository with [Rojo](https://rojo.space):

| Place | Project | Code | What happens there |
| --- | --- | --- | --- |
| Lobby (start place) | `lobby.project.json` | `src/lobby/` | Pick a hero, then Quick Deploy (or step on a squad pad with friends); the squad host picks the stage, difficulty and bots; the squad is teleported to a match. |
| Match | `match.project.json` | `src/match/` | The waves, cards, defenders and extraction; then everyone is sent back to the lobby. |

Both use `src/shared/` (configs, UI helpers, the lobby-to-match hand-off in `MatchLaunch.luau`). The
place ids live in `src/shared/Config/Places.luau`.

### Try it in Studio

```bash
rojo build match.project.json -o ZombieSiegeMatch.rbxl
rojo build lobby.project.json -o ZombieSiegeLobby.rbxl
```

Teleports don't work in Studio, so test each place on its own. Opened directly, the match place puts
you in a waiting room where the first player is host: toggle "fill empty slots with bots" and press
Start Mission. To work on a place live, run `rojo serve match.project.json` (or the lobby one) and
connect with the Rojo Studio plugin.

### Publishing

1. Create the experience under the group (Studio: File → Publish to Roblox As → the group). That first
   place becomes the lobby. Add a second place for the match (Asset Manager → Places → Add New Place,
   or the Creator Dashboard).
2. Publish both, which also writes their ids into `Places.luau`:

```bash
ROBLOX_API_KEY=... python3 tools/publish_places.py --lobby-place-id <lobby id> --match-place-id <match id> --version-type Published
```

The experience must belong to the same group that owns the uploaded assets, or Roblox won't load
them. The game still runs in that case: it falls back to part-built weapons and to the animation
keyframes in `src/shared/Generated/AnimationData.luau`.

## Models and animations

Every weapon, prop and animation is made in Blender by the scripts in [`blender/`](blender/), which
also render previews to `assets/previews/`. See [`blender/README.md`](blender/README.md) to rebuild
them, headless or through Blender MCP.

The names, sizes and grip conventions both sides rely on are in
[docs/ASSET_CONTRACT.md](docs/ASSET_CONTRACT.md).

### Uploading

All 10 models and 32 animations are uploaded to the group and approved by moderation; their ids are in
`src/shared/Generated/AssetIds.luau` and `assets/manifest.json` (which also keeps an older user-owned
set). Re-run the steps below after changing anything in Blender.

Check the renders in `assets/previews/`, then upload with an Open Cloud API key that has the
**asset** read and write permissions:

```bash
ROBLOX_API_KEY=... python3 tools/upload_assets.py --reviewed --group-id <group id>
```

The script uploads the FBX models (asset type Model) and the animations (asset type Animation, built
to `.rbxm` with Rojo), records ids and hashes in `assets/manifest.json` so later runs only upload what
changed, prints each asset's moderation status, and writes the ids to
`src/shared/Generated/AssetIds.luau`. Add `--group-id <id>` to upload to a group-owned experience.

## Checking the code

```bash
rojo sourcemap match.project.json -o sourcemap.json
luau-lsp analyze --definitions=@roblox=globalTypes.d.luau --sourcemap=sourcemap.json src/match src/shared
rojo build match.project.json -o match.rbxl && lune run tests/validate.luau match.rbxl
rojo build lobby.project.json -o lobby.rbxl && lune run tests/validate_lobby.luau lobby.rbxl
```

`globalTypes.d.luau` comes from the [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) repository.
