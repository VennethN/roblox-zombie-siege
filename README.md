# Flip & Stack

*Working title.* A 3D Roblox burger-diner game in the style of order-and-station cooking games. You run your own diner on
Maple Street: customers line up and order at the counter, and you work each ticket through the grill, fryer, build board
and drink fountain, where every action is timed and scored. Flip patties at the right doneness, lift the fries at golden,
drop each topping dead-centre from a swinging arm, stop the pour on the line. Then serve, get rated and tipped, rank up,
unlock new ingredients and customers, and upgrade your diner.

- What the game is: [docs/DESIGN.md](docs/DESIGN.md)
- How the code fits together: [docs/CONTRACT.md](docs/CONTRACT.md)

The whole game is code: the street, the diners and their kitchens are built from parts when the server starts, so there
are no assets to upload.

## Run it

You need [Rojo](https://rojo.space) 7.4 (and, for the offline checks, [Lune](https://lune-org.github.io/docs) 0.10).
With [aftman](https://github.com/LPGhatguy/aftman) or rokit, `aftman install` fetches both (see `aftman.toml`).

1. Build a place file and open it in Roblox Studio:

   ```bash
   rojo build default.project.json -o FlipAndStack.rbxl
   ```

   Or open an empty baseplate in Studio, run `rojo serve`, and connect with the Rojo plugin (delete the baseplate first).
2. Press Play. The street builds itself when the server starts.
3. To keep progress between sessions, publish the place to an experience and turn on **Game Settings → Security →
   Enable Studio Access to API Services** (saving uses DataStores). Without it the game still runs, with a fresh diner
   each time.

## Checks

The game data and the shared cooking and scoring rules:

```bash
lune run tests/check_rules.luau
```

Saved-profile defaults and repairs:

```bash
lune run tests/check_profile.luau
```

A built place file (every system and controller present, no duplicate names, no asset ids):

```bash
rojo build default.project.json -o build/FlipAndStack.rbxl
```

```bash
lune run tests/validate_place.luau build/FlipAndStack.rbxl
```

Type checking uses [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) with Roblox's type definitions:

```bash
rojo sourcemap default.project.json -o sourcemap.json
```

```bash
luau-lsp analyze --definitions=@roblox=globalTypes.d.luau --sourcemap=sourcemap.json src/
```

## Moving this into its own repository

This game was started on the branch `claude/wild-table-restaurant-game` of another repository (the branch shares no
history with it). To make it a repository of its own, create an empty repository, then from a clone of this one:

```bash
git push <new-repository-url> claude/wild-table-restaurant-game:main
```
