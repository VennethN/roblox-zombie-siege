# Zombie Siege

A Roblox co-op base defence game: pick a hero (a Vanguard with a buster sword, a Gunslinger with dual
pistols or a Ravager with twin axes), hold the power core against 10 waves of zombies with up to three
friends, hire R15 defenders on pads between waves, survive two boss waves and reach the extraction
chopper. Everyone plays as their own Roblox avatar in R15.

See [docs/DESIGN.md](docs/DESIGN.md) for the full design and controls.

## Play it in Studio

The place is built from this repository with [Rojo](https://rojo.space).

```bash
rojo build default.project.json -o ZombieSiege.rbxl
```

Open `ZombieSiege.rbxl` in Roblox Studio and press Play (or start a local server with 2–4 players
from the Test tab). To work on it live, run `rojo serve` and connect with the Rojo Studio plugin.

Publish it from Studio to an experience owned by the same account that uploaded the assets (see
below), otherwise Roblox won't load the uploaded models and animations. The game still runs in that
case: it falls back to part-built weapons and to the animation keyframes stored in
`src/shared/Generated/AnimationData.luau`.

## Models and animations

Every weapon, prop and animation is made in Blender by the scripts in [`blender/`](blender/), which
also render previews to `assets/previews/`. See [`blender/README.md`](blender/README.md) to rebuild
them, headless or through Blender MCP.

The names, sizes and grip conventions both sides rely on are in
[docs/ASSET_CONTRACT.md](docs/ASSET_CONTRACT.md).

### Uploading

All 10 models and 32 animations are uploaded to the Roblox account VennethStudio (user
12183798920) and approved by moderation; their ids are in `src/shared/Generated/AssetIds.luau`
and `assets/manifest.json`. Re-run the steps below after changing anything in Blender.

Check the renders in `assets/previews/`, then upload with an Open Cloud API key that has the
**asset** read and write permissions:

```bash
ROBLOX_API_KEY=... python3 tools/upload_assets.py --reviewed
```

The script uploads the FBX models (asset type Model) and the animations (asset type Animation, built
to `.rbxm` with Rojo), records ids and hashes in `assets/manifest.json` so later runs only upload what
changed, prints each asset's moderation status, and writes the ids to
`src/shared/Generated/AssetIds.luau`. Add `--group-id <id>` to upload to a group-owned experience.

## Checking the code

```bash
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=@roblox=globalTypes.d.luau --sourcemap=sourcemap.json src
```

`globalTypes.d.luau` comes from the [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) repository.
