# Wild Table: code contract

How the code is split and how the parts talk to each other. Read docs/DESIGN.md for what the game is. Everything named
here is fixed: add to it, don't rename it. If a part needs something from another that isn't here, write the smallest
addition into this file in the same change.

## Layout (Rojo: default.project.json)

| Folder | Becomes | Holds |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | `Config/*` (all game data), `Types`, `Remotes`, `Signal`, `Util`, `Quality`, `PantryMath`, `UI/Theme`, `UI/Kit` |
| `src/server` | ServerScriptService.Server | `Main.server.luau` (start-up), `World/*` (the valley), `Systems/*` (one module per system) |
| `src/client` | StarterPlayerScripts.Client | `Main.client.luau` (start-up), `State.luau` (profile mirror), `Controllers/*` (one module per controller) |
| `tests` | — | offline Lune checks (`lune run tests/<name>.luau`) |

Shared modules are written already; extend `Config` only by adding fields, never by renaming.

## Who owns what

Each part writes only its own files (and may add fields to Config modules, and lines to this file and docs/DESIGN.md).

| Part | Server files | Client files |
| --- | --- | --- |
| **World** | `World/*` (entry: `World/World.luau`), `Systems/DayNight.luau` | `Controllers/Ambience.luau` |
| **Gathering** | `Systems/Fishing.luau`, `Systems/Wildlife.luau`, `Systems/Hunting.luau`, `Systems/Foraging.luau`, `Systems/Garden.luau` | `Controllers/GearController.luau`, `Controllers/FishingController.luau`, `Controllers/HuntingController.luau`, `Controllers/GardenUI.luau` |
| **Kitchen** | `Systems/Kitchen.luau`, `Systems/Restaurant.luau` (+ any `Systems/Customer*.luau`), `Config/Reviews.luau` | `Controllers/Minigames.luau`, `Controllers/KitchenController.luau`, `Controllers/RestaurantUI.luau` |
| **Core** | `Systems/Data.luau`, `Systems/Notify.luau`, `Systems/Wallet.luau`, `Systems/Pantry.luau`, `Systems/Progression.luau`, `Systems/Goals.luau`, `Systems/Plots.luau`, `Systems/Shop.luau` | `Controllers/Toasts.luau`, `Controllers/HUD.luau`, `Controllers/CatchPopup.luau`, `Controllers/PantryUI.luau`, `Controllers/ShopUI.luau`, `Controllers/JournalUI.luau`, `Controllers/GoalsUI.luau` |

## Start-up

`Main.server.luau` calls `World.build()` first, then requires every system in this order and calls each one's
`init(ctx)` in order, then each one's `start()` in order:

Data, Notify, Wallet, Pantry, Progression, Goals, Plots, Shop, DayNight, Fishing, Wildlife, Hunting, Foraging, Garden,
Kitchen, Restaurant.

- `ctx = { World = WorldHandles, Systems = { [name] = module } }`.
- **A system may `require` systems before it in this list, never after** (no require cycles). To hear from a later
  system, connect to a Signal it exposes, from your own `start()` via `ctx.Systems`, or let it call you.
- `init` sets up state and prompts; `start` connects players (`Players.PlayerAdded` and the ones already in) and
  starts loops. Systems don't yield in `init`.

`Main.client.luau` starts `State`, then requires controllers in this order and calls every `init()`, then every
`start()`: Toasts, HUD, CatchPopup, PantryUI, ShopUI, JournalUI, GoalsUI, Ambience, GearController, FishingController,
HuntingController, GardenUI, Minigames, KitchenController, RestaurantUI. Controllers require each other freely (no
cycles) and `require(script.Parent.Parent.State)`.

## The profile (Shared.Types.Profile)

Saved per player (Core: Data). Every field is listed in `src/shared/Types.luau`. Fields a part changes directly
(everything else goes through the Core APIs below):

| Field | Changed by |
| --- | --- |
| `Garden` | Gathering (Garden) |
| `Menu`, `Name` | Kitchen (Restaurant) |
| `Tools`, `Upgrades`, `Recipes` (buying) | Core (Shop, Progression) |

After changing the profile directly, call `Data.changed(player)`. Pantry counts are `{ q1, q2, q3 }` arrays (dense, three
numbers). Garden keys are bed indexes as strings ("1".."8"). No other numeric-keyed tables.

A new profile (Data): `Name = DisplayName .. "'s Bistro"`, coins, tools, pantry (at 2 stars) and menu from
`Economy.Start`, `Recipes` = `Recipes.starting()`, `Upgrades = { Oven = false, Grill = false, Tables = 2, Pantry = 1,
Beds = 2, Waiter = false, Decor = {} }`, empty `Journal`, `Stats`, `Goals`, `Garden`.

## Server systems: Core (other parts call these)

All take a `Player` first. They never error for an unknown or not-yet-loaded player: they return the empty answer.

**Data**
- `Data.get(player): Profile?` (nil until loaded) and `Data.waitFor(player, timeout?): Profile?` (yields).
- `Data.changed(player)`: after changing a profile directly. Sends the client a fresh "Profile" within 0.25 s and saves
  later (autosave every `Economy.AutosaveSeconds`, on leave and on shutdown).
- `Data.Loaded: Signal(player, profile)` fires once per join, after the profile loads.
- `Data.Releasing: Signal(player, profile)` fires when a player leaves, before the last save.
- Players load only when their profile has loaded and the world is built: Data (or Plots) sets
  `Players.CharacterAutoLoads = false` and calls `LoadCharacter`; respawns 3 s after death.

**Notify**
- `Notify.toast(player, text, kind?)` kind: "info" | "good" | "bad" | "money" | "rep".
- `Notify.catch(player, payload: Types.CatchPayload)`: the ingredient popup.

**Wallet**
- `Wallet.balance(player): number`
- `Wallet.add(player, amount, reason, quiet?)`: adds coins; toasts "+N" unless quiet. Bumps the "Earned" stat when the
  reason is "Service".
- `Wallet.spend(player, amount, reason): boolean` (false and nothing spent if short).

**Pantry**
- `Pantry.give(player, payload: Types.CatchPayload): number`: adds `payload.Count` of `payload.Item` at
  `payload.Quality`, as many as fit; shows the catch popup (with `Lost` = what didn't fit); records it in the journal
  (`Progression.record`, which sets `payload.Record` for fish size records). Returns how many were added. Use this for
  everything gathered.
- `Pantry.add(player, item, stars, count): number`: the same without the popup or journal (market purchases, refunds).
- `Pantry.take(player, item, count, bestFirst?): { number }?`: removes `count` units (best first by default), returns
  the star of each unit, or nil and removes nothing if there aren't enough.
- `Pantry.restore(player, item, starsList)`: gives back what `take` returned (a cancelled cook).
- `Pantry.count(player, item): number`, `Pantry.free(player): number`, `Pantry.capacity(player): number`,
  `Pantry.canMake(player, recipeId): boolean`.

**Progression**
- `Progression.stars(player): number` (0..5).
- `Progression.addXP(player, xp, reason)`: reputation (negative allowed, never below 0). Toasts it; on a new star:
  a big toast, sets the "Stars" stat, fires `StarsChanged`.
- `Progression.bump(player, stat, by?)`: adds to a `Config.Goals.Stats` counter (default 1); fires
  `Bumped(player, stat, value)`.
- `Progression.record(player, id, info?: { Size: number?, Rating: number? }): boolean`: the journal (an ingredient or
  recipe id): counts it and keeps the best size / rating; returns true for a new best.
- `Progression.knows(player, recipeId): boolean`, `Progression.learn(player, recipeId)`.
- `Progression.canGather(player, zoneId): (boolean, string?)`: false and a message ("The Highlands open at 2
  stars") if the player's stars are below `Zones.stars(zoneId)`.
- Signals: `Progression.StarsChanged(player, stars)`, `Progression.Bumped(player, stat, value)`.

**Goals**: listens to `Bumped`; pays rewards; nothing for others to call.

**Plots** (a restaurant lot per player; up to `Economy.MaxPlots`; a player who can't get one can still play and gather)
- `Plots.of(player): Handles.PlotHandles?`, `Plots.ownerOf(index): Player?`
- `Plots.Assigned: Signal(player, plot)`, `Plots.Released: Signal(player, plot)` (the lot is cleared for the next owner).
- `Plots.refresh(player)`: shows the slots the player owns (tables, stations, beds, decor, from `Upgrades`) and hides
  the rest. Hidden slot models are parented to ServerStorage: **always ask Plots before using a slot**:
  `Plots.tables(player): number`, `Plots.beds(player): number`, `Plots.hasStation(player, stationId): boolean`,
  `Plots.ambiance(player): number`.
- `Plots.inKitchen(player): boolean`: the player's character stands in their own kitchen.
- Writes the restaurant name on the plot's Nameplate; Restaurant (Kitchen part) writes OPEN/CLOSED on its Sign.

**Shop**: handles the "Shop" remote; fires "OpenShop" to the player when a shop counter's prompt is used.

## Server systems: World

**World** (`World/World.luau`)
- `World.build(): Handles.WorldHandles` (once, by Main) and `World.get(): Handles.WorldHandles`.
- `World.groundAt(x, z): (number?, Vector3?)`: the ground's height and normal there (terrain and walkable parts).
- `World.inBox(box, point): boolean`.
- `World.fishingSpotAt(point): Handles.FishingSpot?`: the fishing water a cast landing at `point` hits.
- `World.huntingAreaAt(point): Handles.HuntingArea?`.
- The first thing `build` does is make the plaza floor and a SpawnLocation, so the spawn point exists early.
- Handles: `src/server/World/Handles.luau` (types and what each field means).

**DayNight**: `DayNight.isNight(): boolean`, `DayNight.hour(): number` (0..24), `DayNight.Changed: Signal(isNight)`.
A day lasts 12 minutes; night is 20:00–06:00.

## Server systems: Gathering and Kitchen

Their internals are their own. Rules they keep:
- Gathered ingredients go in with `Pantry.give` (Source "Fish", "Hunt", "Snare", "Forage" or "Garden").
- Count stats with `Progression.bump`: Gathering bumps "Fished", "Hunted", "Foraged", "Planted", "Harvested";
  Kitchen bumps "Cooked", "Served", "Perfect", "CriticsPleased", "Opened"; Wallet bumps "Earned".
- Zones that need stars are checked with `Progression.canGather`.
- Kitchen exposes `Restaurant.isOpen(player): boolean`.

## Remotes (Shared.Remotes, all RemoteEvents)

Server to client:
| Name | Payload |
| --- | --- |
| Profile | `(profile: Types.Profile)` the whole profile |
| Notify | `(text: string, kind: string?)` |
| Catch | `(payload: Types.CatchPayload)` |
| Orders | `(orders: { Types.Order })` your restaurant's current orders, after any change |
| Review | `({ Name: string, Dish: string, Rating: number, Text: string })` a critic's review |
| FishingState | `(state: string, data: table)`: "Cast" { Bobber: Vector3 }, "Bite" { Window: number }, "Hooked" { Item: string, Difficulty: number, Duration: number }, "Escaped" {}, "Done" {} |
| KitchenState | `(state: string, data: table)`: "Session" { Recipe: string, Steps: { { Station, Game } }, Index: number }, "Play" { Index: number, Game: string, Params: table }, "Plated" { Dish: Types.Dish }, "Carry" { Dish: Types.Dish? }, "Pass" { Dishes: { Types.Dish } }, "Ended" {} |
| BowFx | `(shooter: Player, origin: Vector3, velocity: Vector3)` someone else's arrow |
| OpenShop | `(shopId: string)` |

Client to server (the server checks every argument's type, the player's distance and the rate):
| Name | Actions |
| --- | --- |
| Gear | `(tool: string?)` "Rod", "Bow", "Snare", "Can" or nil |
| Fishing | "Cast" { Target: Vector3 }, "Hook" {}, "Reel" { Won: boolean }, "Cancel" {} |
| Bow | "Shoot" { Origin: Vector3, Direction: Vector3, Charge: number (0..1) } |
| Snare | "Place" { Position: Vector3 }, "Collect" { Id: number }, "Remove" { Id: number } |
| Garden | "Plant" { Bed: number, Crop: string }, "Water" { Bed: number }, "Harvest" { Bed: number } |
| Shop | "Buy" { Item: string, Count: number } (staples), "Sell" { Item: string, Quality: number, Count: number }, "Tool" { Id: string } (rods, bows, "snare", "hound"), "Upgrade" { Id: string } ("Oven", "Grill", "Table", "Pantry", "Bed", "Waiter", or a decor id), "Learn" { Recipe: string } |
| Restaurant | "Open", "Close", "SetMenu" { Recipes: { string } }, "Rename" { Name: string }, "GoHome" |
| Kitchen | "Start" { Recipe: string }, "Step" { Index: number, Score: number }, "Cancel", "Drop", "PassPut", "PassTake" { Index: number } |

Payload fields are added, never renamed. Parts may add new actions to their own remotes (document them here).

## World handles

See `src/server/World/Handles.luau`. In short: `Plots[i]` has its `Stations[id].Part`, `Tables[n]` (Top, Chair,
SitCFrame, Stand), `Beds[n].Soil`, `Decor[id].Model`, `Pass`, `Sign`, `Nameplate`, `Door`, `Entrance`, `Kitchen` (box),
`Approach` / `Exit` (guest paths) and `Home`; `Shops[id].Counter`; `Fishing` spots (box, surface height),
`Hunting` areas (box, spawn points), `Forage` spots (position, kinds); `GuestSpawns`; `Highlands` (box).

## Prompts

ProximityPrompts are made on the server by the part that handles them: stations, pass, tables and the sign (Kitchen),
beds (Gathering: Garden), forage nodes and snares (Gathering), shop counters (Core: Shop). `MaxActivationDistance` 10,
`RequiresLineOfSight` false, `KeyboardKeyCode` E. Set `prompt:SetAttribute("Owner", userId)` on a prompt meant for
one player (their own stations, beds, sign). The server ignores triggers from anyone else and tells them why ("This is
Ada's kitchen"); hiding such prompts from other players on the client is optional.

## UI

Use `Shared.UI.Kit` and `Shared.UI.Theme` for everything (cream cards, terracotta buttons, FredokaOne headings).
- **Glyphs**: emoji and ★ ☆ · × – — … only. ★ only in Gotham fonts (`Theme.Fonts.Body`, `.Bold`, `.Light`). Never
  ▾ ▸ ■ □ ◆ ▲ or other symbols: Roblox draws a box when a font lacks one.
- **Windows** (`Kit.window`): one open at a time; Escape closes it (HUD handles Escape with `Kit.closeWindows`).
- **Screen areas** (keep to yours):

| Area | Owner |
| --- | --- |
| top left: restaurant name, coins, stars and XP bar | Core: HUD |
| top right: a column of round buttons (Pantry, Journal, Goals, Restaurant, ...) | Core: HUD; others add theirs with `HUD.addButton(id, emoji, label, order, onClick)` |
| left, below the top: the goals list | Core: GoalsUI |
| top centre: order tickets while your restaurant is open | Kitchen: RestaurantUI |
| upper centre: the catch popup | Core: CatchPopup |
| bottom right: toasts, stacked upwards | Core: Toasts |
| bottom centre: the tool bar (1–4), and above it the dish you carry | Gathering: GearController; Kitchen |
| centre: minigames and the fishing reel | Kitchen: Minigames; Gathering: FishingController |

- **Keys**: 1–4 tools (Gathering), P pantry, J journal, G goals, Escape (Core), R restaurant (Kitchen), Space and the
  left mouse button for minigames and casting/drawing. Don't take E (prompts), WASD, Shift (shift lock), Tab, M.
- Core: HUD exposes `HUD.addButton(id: string, emoji: string, label: string, order: number, onClick: () -> ())`.
- Core: Toasts exposes `Toasts.show(text, kind?)` for client-side messages.

## Building things

- No uploaded assets: nothing with `rbxassetid://`. Everything is parts, meshes from basic shapes, terrain, and Roblox's
  built-in textures (`rbxasset://textures/...`) and built-in animations (R15 walk 507777826, run 507767714,
  idle 507766388, sit 2506281703: usable in any experience).
- Server authority: the server decides every catch, dish and coin. Check every remote argument's type, the player's
  distance to what they act on, timing (a minigame can't finish faster than `Stations.minTime`) and rate.
- No `wait`, `spawn`, `delay` (use `task.*`); clean up a player's state and connections on `PlayerRemoving`.
- Comments in plain English; a header comment on every file saying what it does.
- Type-check: `rojo sourcemap default.project.json -o sourcemap.json` then
  `luau-lsp analyze --definitions=@roblox=<globalTypes.d.luau> --sourcemap=sourcemap.json src/`. Offline tests:
  `lune run tests/check_config.luau`, `lune run tests/check_quality.luau`.
