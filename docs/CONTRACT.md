# Flip & Stack: code contract

How the code is split and how the parts talk to each other. docs/DESIGN.md says what the game is. Everything named here
is fixed: add to it, don't rename it. If you need something from another part that isn't here, say so in your report.

## Layout (Rojo: default.project.json)

| Folder | Becomes | Holds |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | `Config/*` (all game data), `Types`, `Remotes`, `Signal`, `Util`, `Cooking`, `Scoring`, `Orders`, `UI/Theme`, `UI/Kit` |
| `src/server` | ServerScriptService.Server | `Main.server.luau`, `World/*`, `Systems/*` |
| `src/client` | StarterPlayerScripts.Client | `Main.client.luau`, `State.luau`, `Controllers/*` |
| `tests` | — | offline Lune checks: `lune run tests/check_rules.luau` (data and rules), `lune run tests/check_profile.luau` |

Shared modules, `src/server/Systems/Stations.luau` and `src/client/Controllers/StationUI.luau` are the common frame:
read them, don't rewrite them (report what you need changed).

## Who owns what

| Part | Server files | Client files |
| --- | --- | --- |
| **World** | `World/*` (entry `World/World.luau`; keep `Handles.luau`'s types) | `Controllers/Ambience.luau` |
| **Grill and Fryer** | `Systems/Grill.luau`, `Systems/Fryer.luau` | `Controllers/GrillController.luau`, `Controllers/FryerController.luau` |
| **Build and Drinks** | `Systems/Build.luau`, `Systems/Drinks.luau` | `Controllers/BuildController.luau`, `Controllers/DrinksController.luau` |
| **Service** | `Systems/Tickets.luau`, `Systems/Service.luau` (+ `Systems/Customer*.luau`), `Config/Reviews.luau` | `Controllers/ServiceUI.luau` |
| **Core** | `Systems/Data.luau`, `Systems/DataSchema.luau`, `Systems/Notify.luau`, `Systems/Wallet.luau`, `Systems/Progression.luau`, `Systems/Goals.luau`, `Systems/Plots.luau`, `Systems/Shop.luau` | `Controllers/Toasts.luau`, `Controllers/HUD.luau`, `Controllers/GoalsUI.luau`, `Controllers/ShopUI.luau`, `Controllers/CustomerBook.luau` |

## Start-up

`Main.server.luau` calls `World.build()`, then requires these systems in order, calls every `init(ctx)` in order, then
every `start()` in order:

Data, Notify, Wallet, Progression, Goals, Plots, Shop, Tickets, Stations, Grill, Fryer, Build, Drinks, Service.

`ctx = { World = WorldHandles, Systems = { [name] = module } }`. **A system may `require` only systems before it.** To hear
from a later one, connect to its Signal from your `start()` through `ctx.Systems`. `init` sets up (no yielding); `start`
connects players and starts loops.

`Main.client.luau` starts `State`, then requires and starts (init, then start) these controllers in order: Toasts, HUD,
GoalsUI, ShopUI, CustomerBook, StationUI, GrillController, FryerController, BuildController, DrinksController, ServiceUI,
Ambience. Controllers `require(script.Parent.Parent.State)` and each other freely (no cycles).

## The profile (Shared.Types.Profile)

Saved per player by Core (Data). A new profile: `Name = DisplayName .. "'s Diner"`, `Coins = Economy.Start.Coins`,
`XP = 0`, `Day = 1`, empty `Upgrades`, `Regulars`, `Stats`, `Goals`, `Best = { DayTips = 0, Score = 0 }`.
Other parts change it only through the Core APIs, except: Service sets `Day` (after a day ends) and `Name` (rename),
then calls `Data.changed`.

## Core APIs

All take a `Player` first and return the empty answer for a player who isn't loaded (never error).

- **Data**: `Data.get(player): Profile?`, `Data.waitFor(player, timeout?): Profile?`, `Data.changed(player)` (pushes
  "Profile" within 0.25 s, saves later), signals `Data.Loaded(player, profile)`, `Data.Releasing(player, profile)`.
  Characters load once the profile is in (CharacterAutoLoads off), at the diner's `Home` or the street `Spawn`; respawn
  after 3 s.
- **Notify**: `Notify.toast(player, text, kind?)` with kind "info" | "good" | "bad" | "money" | "rank".
- **Wallet**: `Wallet.balance(player)`, `Wallet.add(player, amount, reason, quiet?)` (bumps "Earned"),
  `Wallet.spend(player, amount, reason): boolean`.
- **Progression**:
  - `rank(player): number` (Economy.rank of XP); `addXP(player, xp, reason)`; on a rank-up: a toast, the "Rank" stat set,
    `RankChanged(player, rank, previous)`.
  - `bump(player, stat, by?)`, `setStat(player, stat, value)`; signal `Bumped(player, stat, value)`.
  - `owns(player, upgradeId): boolean`; `unlocked(player): { [itemId]: boolean }` (Menu.unlocked of the rank).
  - `meetRegular(player, regularId, points): string?`: records a visit and adds loyalty points; returns the badge name if
    this visit earned a new one.
- **Goals**: pays goal rewards when stats reach them (listens to `Bumped`).
- **Plots** (a diner per player, up to Economy.MaxPlots):
  - `of(player): Handles.DinerHandles?`, `ownerOf(index): Player?`, signals `Assigned(player, diner)`, `Released(player, diner)`.
  - `refresh(player)`: shows the upgrade slots the player owns and hides the rest (seats beyond `Upgrades.seats`, the third
    fryer basket, the heat lamp, decor models) by parenting their models to ServerStorage and back. Call after a purchase.
  - `seats(player)`, `grillSlots(player)`, `baskets(player)`, `comfort(player)`: from `Config.Upgrades` and the profile.
  - `inKitchen(player): boolean`.
  - Sets the player's attribute `Plot` (diner index) and the diner Model's attributes `OwnerId` and `OwnerName`; writes the
    diner's name on its Nameplate.
- **Shop**: the "Shop" remote ("Buy" { Id }): checks rank, `Requires`, coins; buys; `Plots.refresh`; bumps "UpgradesBought".
  Fires "OpenShop" when the street's shop counter prompt is used (the HUD's Shop button opens it client-side directly).

## Tickets (Service, early in the start order)

```lua
export type Part = "Grill" | "Fryer" | "Build" | "Drinks"
export type ServerTicket = { Id: number, Name: string, Kind: string, Regular: string?, Order: Orders.Order,
	ArrivedAt: number, TakenAt: number, Parts: { [string]: { Result: any, Score: number } }, State: "Waiting" | "Ready" | "Served" }
```
- `Tickets.get(player, id): ServerTicket?`, `Tickets.list(player): { ServerTicket }` (open ones), signal `Tickets.Changed(player)`.
- `Tickets.needs(player, id, part): boolean`: the order has that part and it isn't done yet.
- `Tickets.setPart(player, id, part, result, score, model?): boolean`: records a finished part. `model` (the wrapped
  burger, the carton, the cup) is moved onto the ticket's serve tray on the pass (Tickets owns the trays). When every
  part the order needs is in, the ticket turns Ready. Pushes "Tickets" to the owner.
- **The Build station sets two parts when a burger is wrapped**: "Grill" with `{ Patties = { Scoring.PattyResult } }` and
  `Scoring.grill(burger, patties)` (the patties actually used), then "Build" with the pieces and `Scoring.build`.
  The Grill station doesn't touch tickets.

## Stations (the common frame)

Server, `Systems/Stations.luau`: the "Station" remote ("Enter" { Station }, "Exit") and a prompt on every station model.
`Stations.enter(player, id)`, `Stations.exit(player)`, `Stations.at(player)`, `Stations.isAt(player, id)`,
`Stations.diner(player, id): DinerHandles?` (the player's diner if they're working that station: **every station action
checks this first**), signals `Entered(player, id)`, `Left(player, id)`. It sets the player's attribute `Station`.

Client, `Controllers/StationUI.luau`: the close-up camera, tabs (1–5, Q), the ticket strip, the order card and input.
`StationUI.current()`, `enter(id)`, `exit()`, `selected(station): ticketId?`, `select(station, id)`,
`panel(station): Frame` (your controls on the right), `onInput(station, handler(phase, part, position, source))`,
`hint(text?)`, `pointer()`, `now()`, `cameraFor(station)`, signals `Changed(station?)`, `Selected(station, ticketId?)`.

**Timing.** Every timing action (flip, lift, drop, stop pouring, stop squeezing ...) sends `At = StationUI.now()`. The
server uses `Cooking.actionTime(data.At, workspace:GetServerTimeNow())`. Cooking state is kept as times (placed at,
flips, dropped at, presses), and everything you see is computed from times with `Shared.Cooking` on both sides.

**Live models.** Each diner Model has a Folder `Live` for food and objects the stations make (patties, baskets of fries,
the burger in progress, cups, trays, tickets). Server-made food carries attributes the clients draw from (a patty's
`PlacedAt`, `Flips` as a comma list, `Kind`, `Heat`; a basket's `DroppedAt`), so every player sees the same cooking
without the server streaming colours.

**Grill → Build.** `Grill.tray(player): { [number]: { Result: Scoring.PattyResult, Model: Model, Since: number } }`
(warming-tray slot → patty) and `Grill.takeFromTray(player, slot): (Scoring.PattyResult?, Model?)`.

## Remotes (Shared.Remotes, all RemoteEvents)

Server to client: "Profile" (Types.Profile), "Notify" (text, kind), "Tickets" ({ Types.Ticket }), "Day" (Types.DayState),
"Rated" (Types.Rated), "Summary" (Types.Summary), "Review" ({ Name, Paper, Total, Text }), "StationFx" (station, event,
data) for station feedback (chimes, beeps, pops), "OpenShop" ().

Client to server: "Station" (above); "Register" ("Take"); "Service" ("Open", "Serve" { Ticket }, "Rename" { Name },
"GoHome"); "Shop" ("Buy" { Id }); and one remote per station, actions designed by its owner and listed in their report
(e.g. "Grill": "Place" { Slot, Kind }, "Flip" { Slot, At }, "Season" { Slot, At }, "Remove" { Slot, At }, "Trash" { Slot }).
Every handler checks argument types, `Stations.diner(player, station)`, and the rate.

## World handles

`src/server/World/Handles.luau`. Diners are `workspace.World.Diners["Diner" .. i]`; each has the Folders `Cameras` (one
part per station id: the camera view) and `Live` (empty). Each station's handles give its `Model`, the cook's `Stand`
(feet on the floor) and `Camera`, plus its anchors: grill slots, patty bins, shaker, warming tray; fryer baskets (up and
down), bags, hopper, salt, cartons, fill spot; build board, bun and ingredient bins, sauce bottles, arm height, trash and
wrap; drink taps with cup spots, cup stacks, ice lever, lids, trash; the register and the ordering spot. The diner gives
the queue spots, waiting seats, pick-up spot, pass tray spots, ticket rail, door and paths, decor slots, sign, nameplate,
kitchen box and home.

## UI

`Shared.UI.Kit` and `Shared.UI.Theme` for everything: cream order-pad cards, cherry-red and teal buttons, FredokaOne
headings, PatrickHand for handwritten tickets.
- **Glyphs**: emoji and ★ ☆ · × – — … ✓ only; ★ and ✓ only in Gotham fonts. Never ▾ ▸ ■ □ ◆ ▲: Roblox draws a box.
- **Screen areas**: top left HUD (diner name, coins, rank and XP bar); top right a column of round HUD buttons
  (`HUD.addButton(id, emoji, label, order, onClick)`); left the goals list (hidden while at a station); at a station:
  StationUI's ticket strip (top), order card (left), station panel (right), tabs (bottom); centre pop-ups (Rated, rank-up,
  summary); bottom right toasts (`Toasts.show(text, kind?)`).
- **Keys**: 1–5 and Q at stations (StationUI), Space and the left mouse button for station actions; B shop, C customer
  book, G goals (Core). Don't take E (prompts), WASD, Shift, Tab, M.

## Building things

- No uploaded assets: nothing with `rbxassetid://`. Parts, simple shapes, terrain, built-in textures
  (`rbxasset://textures/...`) and the built-in R15 animations (walk 507777826, idle 507766388, sit 2506281703) only.
- Server authority: the server decides every result, score and coin. Check types, ownership (`Stations.diner`), timing
  (`Cooking.actionTime`) and rate on every remote.
- `task.*` only (no `wait`, `spawn`, `delay`); clean up per-player state on `PlayerRemoving` and `Plots.Released`.
- A plain-English header comment on every file. Typed Luau.
- Type check: `rojo sourcemap default.project.json -o <somewhere>/sourcemap.json` then `luau-lsp analyze
  --definitions=@roblox=/opt/tools/globalTypes.d.luau --sourcemap=<that file> <your files>`.

## As built: station protocols and extras

What each part added while building, beyond the sections above. Handlers check argument types, `Stations.diner`, the rate,
and that items are unlocked; every `At` goes through `Cooking.actionTime`.

**"Register"**: "Take" (owner at the Register station; the customer at the front of the line).

**"Service"**: "Open"; "Serve" { Ticket } (at the Register station, ticket Ready); "Rename" { Name } (3–24 letters,
filtered); "GoHome" (steps away from a station, else back to the diner's Home).

**"Grill"**: "Place" { Slot, Kind, Ticket?, At? } (the ticket's doneness becomes the patty's Target); "Flip" { Slot, At }
(0.25 s apart, at most 40); "Season" { Slot, At } (within SeasonWindow, once); "Remove" { Slot, At } (onto the first free
warming-tray spot; bumps PattiesCooked, PerfectPatties at 95+ against the Target); "Trash" { Slot } or { Tray }.
A plain click on a patty flips it; "Take off" is the button on its meter or Space while pointing at it.

**"Fryer"**: "Load" { Basket, Kind }; "Drop" { Basket, Kind?, At }; "Lift" { Basket, At } (tips into the hopper after
0.45 s if it's free, else "Tip" { Basket }); "SaltStart" / "SaltStop" { At }; "Carton" { Size }; "FillStart" / "FillStop"
{ At } (a press is capped at 6 s); "Box" { Ticket }; "Trash" { Basket } | { Hopper = true } | { Carton = true }.

**"Build"**: "Bun" { Bun, Ticket } (bottom bun, one burger at a time); "Pick" { Item } (the bun again gives the top bun);
"PickPatty" { Slot } (from the warming tray via Grill.takeFromTray); "Drop" { At }; "SauceStart" { Sauce, At } /
"SauceStop" { At } (a squeeze stops itself after 3 s); "Wrap" { Ticket? } (sets the ticket's Grill and Build parts);
"Trash" {} (the held piece, else the whole burger).

**"Drinks"**: "Cup" { Size, Ticket }; "Place" { Flavor } (cup still empty); "Ice" {} (before pouring); "PourStart" { At } /
"PourStop" { At } (a pour stops itself after 6 s); "Lid" { Ticket? }; "Trash" {}.

**"StationFx"** events: ("Grill", "Removed", { Slot, Tray, Score, Target, A, B, Kind, Perfect }), ("Fryer", "Boxed",
{ Ticket, Score, Result }), ("Build", "Wrapped", { Ticket, Build, Grill }), ("Drinks", "Lidded", { Ticket, Score, Level }),
(station, "Say", { Text }), and from Service ("Register", "Front", { Present, Ready, Name?, Kind?, Regular?, Badge?, Line }),
("Register", "Said", { Ticket, Name, Kind, Regular?, Line, Order }), ("Register", "Walkout", { Name, Kind, Regular?, Ticket? }).

**Live models.** `Live.Grill.Kit` (invisible click targets Slot1..n, Tray1..8, Bin_<kind>, Shaker) and `Live.Grill.Patties`
(patty models with Kind, PlacedAt, Flips, Heat, Slot/Tray, Seasoned, Target, Ticket, then RemovedAt, Since, A, B, Score);
`Live.Fryer.Kit` and `Live.Fryer.Food` (Fries<i>, Pile, Carton; presses as "start:stop,start:"). Build and Drinks tag
their models (Build_DropArm, Build_Burger, Build_Role, Drinks_Cup, Drinks_Role) with a `Diner` attribute; clients match
it against their `Plot`. Tickets keeps trays under `Live/Tray<id>`. Baskets are moved between Up and Down by clients only.

**Extra APIs.** Core: `Data.Changed(player, profile)`, `Data.isSaved`, `Data.setSpawnPoint`, `Notify.others(except, text,
kind?)`, `Progression.badge(player, regularId)`, `Progression.best(player, key, value)`, `Shop.buy`, `HUD.setBadge(id, text?)`,
`GoalsUI.toggle`, `ShopUI.open/close/toggle`, `CustomerBook.open/toggle`. Tickets: `open`, `serve`, `takeTray`, `cancel`,
`clear`, and `Patience` on a ServerTicket. Service: `take`, `serve`, `day`.

**Rules the parts settled.** Negative XP never drops below the start of the current rank (no rank-downs). A customer still
in line after about 114 s walks out, so an idle day still ends. Ticket ids keep counting up through a session.
