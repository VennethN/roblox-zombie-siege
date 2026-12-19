# Wild Table

*Working title.* A cozy Roblox game where you run your own gourmet restaurant in Fernhollow Valley, and gather what you
cook yourself: fish the lake and the sea, hunt and set snares in the pines, forage mushrooms, berries, herbs, honey and
shellfish, and grow vegetables in your own garden. Then open your doors, cook each order through short minigames at the
prep board, stove, oven, grill and plating pass, serve your guests, earn reputation stars and grow your restaurant.

- What the game is: [docs/DESIGN.md](docs/DESIGN.md)
- How the code fits together: [docs/CONTRACT.md](docs/CONTRACT.md)

The whole game is code: the valley, buildings and animals are built from parts and terrain when the server starts, so
there are no assets to upload.

## Run it

You need [Rojo](https://rojo.space) 7.4 (and, for the offline checks, [Lune](https://lune-org.github.io/docs) 0.10).
With [aftman](https://github.com/LPGhatguy/aftman) or rokit, `aftman install` fetches both (see `aftman.toml`).

1. Build a place file: `rojo build default.project.json -o WildTable.rbxl`, and open it in Roblox Studio.
   Or open an empty baseplate in Studio, run `rojo serve`, and connect with the Rojo plugin (delete the baseplate first).
2. Press Play. The valley builds itself when the server starts (a few seconds).
3. To keep progress between sessions, publish the place to an experience and turn on
   **Game Settings → Security → Enable Studio Access to API Services** (for Studio) — saving uses DataStores. Without
   it the game still runs, with a fresh, unsaved restaurant each time.

## Checks

```bash
lune run tests/check_config.luau
```

```bash
lune run tests/check_quality.luau
```

Type checking uses [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) with Roblox's type definitions:

```bash
rojo sourcemap default.project.json -o sourcemap.json
```

```bash
luau-lsp analyze --definitions=@roblox=globalTypes.d.luau --sourcemap=sourcemap.json src/
```

## Moving this into its own repository

This game was started on the branch `claude/wild-table-restaurant-game` of another repository; the branch shares no
history with it. To make it a repository of its own, create an empty repository, then from a clone of this one:

```bash
git push <new-repository-url> claude/wild-table-restaurant-game:main
```
