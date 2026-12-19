# Flip & Stack: design

*Working title.* A 3D Roblox restaurant game in the style of order-and-station cooking games: you run your own burger diner
on Maple Street. Customers line up and order at the counter; you work each ticket through the stations (grill, fryer,
build board, drink fountain) where every action is timed and every station is scored; then you serve, they rate you, and
they tip. Days get busier, customers get pickier, and you rank up, unlock new ingredients and upgrade your diner.

Everything is original: the name, the town, the characters, the look (a bright 3D retro diner: chrome, checkered floors,
cherry-red booths, teal tiles). No ingredients are gathered: the kitchen is stocked, and new ingredients unlock with rank.

## A day

1. Press **Open** (the sign by the door, or the HUD button). The day's customers start arriving: a calm start, a rush in
   the middle, a calm end (Economy.Arrival). The number grows with the day (Economy.dayCustomers: 4 on day 1, up to 14).
2. Customers queue at the counter. At the **Order** station (the register), take the order of the customer at the front:
   they tell you what they want and a ticket prints and hangs on the rail. They go and sit in the lobby.
3. Work the ticket through the stations, in any order, switching freely (tabs or keys 1–5). Several tickets can be in
   progress at once: pick which ticket you're working on at each station from the ticket strip.
4. When every part of a ticket is on its serve tray, the ticket is **Ready**: serve it from the Order station. The customer
   walks up, collects the tray, and rates each station. You get a tip and rank XP.
5. When the last customer has been served (or has left), the day ends with a summary: customers served, average score,
   tips, the day's wage, XP and any rank-ups and unlocks. Then shop for upgrades and open the next day when ready.

## Stations

Each station is a close-up 3D view of real equipment in your kitchen. You click on things and hold buttons; what you see
(the colour of a patty, the gold of the fries, the swing of the drop arm, the drink rising) comes from the same rules that
score you (Shared.Cooking, Shared.Scoring).

### Grill

- Take a raw patty from the cooler (click the bin of the patty kind on the ticket) and click an empty grill slot to lay it
  down. Slots: 4, 6 or 8 with upgrades.
- The side facing down cooks. Each patty shows a doneness meter for both sides with marks for **rare, medium and well
  done**. Click a patty to **flip** it when the down side reaches the ticket's doneness; let the other side get there
  too; then click **take off** to slide it onto the warming tray.
- Optional: season a patty in its first 6 seconds on the grill (click the shaker, then the patty) for +5 points.
- Each side scores 100 at the target doneness, 60 at the edge of its band, 0 further off, and 0 if burnt. A patty's score
  is the mean of its sides. Patties cook at different speeds (chicken slower, veggie faster); some only come in one
  doneness (chicken well done, veggie medium); wagyu has a narrow band.
- Patties left on the warming tray more than 20 seconds start to cool and lose points (the Heat Lamp upgrade stops this).

### Fryer

- Pick a basket, click the frozen bag of the fries kind on the ticket, then lower the basket into the oil.
- The fries go from pale to **golden** to burnt. Lift the basket when they're golden (a meter shows where they are; the
  Fryer Timer upgrade beeps at golden).
- Tip them into the hopper, **salt** them (hold the shaker: none, normal or extra, as the ticket says), pick the carton
  size, and **fill** it (hold the scoop until the fries reach the line; overfilling spills).
- Score: 60% the cook, 20% the salt, 20% the fill; the wrong carton costs 30 points; the wrong kind of fries scores a third.

### Build

- Click the bun on the ticket: the bottom bun goes on the board. Then, in the ticket's order from the bottom up, click
  each ingredient's bin (patties come from the warming tray): the **drop arm** picks it up and swings it back and forth
  over the bun. **Click to drop** it when it's over the centre.
- Sauces: click the bottle and **hold** to squeeze; let go at the right amount (a meter shows the target).
- Finish with the top bun (dropped the same way), then wrap the burger: it goes on the ticket's serve tray.
- Score: 50% the right ingredients in the right order, 35% how centred each piece landed, 15% sauce amounts. The burger's
  patties also give the ticket its grill score. Made a mess? Throw it away and start again.

### Drinks

- Pick the cup size, put it under the tap of the ticket's flavour, press the ice lever first if the ticket wants ice, then
  **hold** to pour. While pouring, foam rides on top; after you let go it settles. Stop so the drink (not the foam) ends
  on the fill line. Over the top spills. Put a lid on: it goes on the tray.
- Score: 20% the right cup and flavour, 70% the fill, 10% the ice.

### Order (the register)

- Take the next customer's order (they must be at the front of the line), and serve Ready tickets.
- Waiting score: customers lose patience in the line after about 12 seconds, and after ordering once the wait passes
  45 seconds plus 12 per item on the ticket, stretched by their kind's patience and your lobby's comfort.

## Scoring, tips and XP

- A customer's total is the weighted mean of the stations their order used (Waiting 15%, Grill 25%, Fryer 15%, Build 30%,
  Drinks 15%), judged by their kind: some weigh one station more (picky eaters the build, grill fans the grill) and the
  harshest count bad scores double.
- The tip grows with the size of the order and with the square of the score, times the kind's tip and your comfort bonus
  and their loyalty badge. Rank XP is the total times the kind's XP multiplier (critics ×3).
- Excellent: 90+. Perfect: 95+ (a gold pop).

## Customers

- **Kinds**: walk-ins; kids (simple, very patient, small tips); lunch rushers (impatient, tip well); picky eaters (judge the
  build); big appetites (2–3 patties, large sides); grill fans (judge the grill); health nuts (veggie, greens, small
  sides); food critics (rank 5+, at most one a day, judge everything, triple XP, write a review); celebrities (rank 9+, rare,
  triple tips).
- **Regulars**: 16 named townsfolk (a mail carrier, a skateboarder, a night-shift doctor, a retired sailor, a retired
  baker, a marathon runner, a gym teacher, a firefighter, an architect, a florist, a taxi driver, a librarian, a trucker, a
  streamer, a visiting chef, a surf instructor) who start visiting at different ranks and always order their favourite
  (using only what you've unlocked). Loyalty points (their scores) earn bronze, silver and gold badges with bigger tips.
  The Customer Book lists who you've met, their favourite and their badge.

## Ranks and unlocks

Rank XP thresholds rise steadily (Economy.rankXP: rank 2 at 450, rank 5 at 3,860, rank 10 at 13,520, rank 20 at about
43,000). Ranks unlock ingredients (Config.Menu: brioche at 4, chicken at 6, wagyu at 12 ...), customer kinds, regulars and
upgrades. A rank-up shows what's new.

## Upgrades

| Group | Upgrades |
| --- | --- |
| Grill | wider grill (6 slots), double flat-top (8), doneness chime, hot plate (cooks 20% faster), heat lamp |
| Fryer | third basket, fryer timer |
| Build | order guide (lights the next bin), steady arm (slower swing) |
| Drinks | fill-line glow, foam-guard nozzles (half the foam) |
| Lobby | more waiting seats (4 → 6 → 8 → 10), with comfort |
| Decor | plants, posters, neon sign, checkered floor, jukebox, chrome trim, fish tank, milkshake-bar look: comfort |

Comfort stretches every customer's patience (up to +30%) and raises tips (up to +50%).

## The street

Maple Street: six diners side by side (one per player in the server), a sidewalk with lamp posts and trees, parked cars,
a supply store front (opens the upgrade shop), and the town beyond. Each diner: a glass front with the door, the lobby
(queue line to the counter, booths and stools), the counter with the register and the pick-up spot, the ticket rail over
the pass, and the open kitchen behind (grill, warming tray, fryer, build board with its bins and bottles and drop arm,
drink fountain).

## Controls

| Action | Keys |
| --- | --- |
| Walk, jump, look | as usual on Roblox |
| Work a station / switch station / step away | E at the station, then 1–5, Q |
| Click / hold on the equipment | left mouse (or touch); Space also holds |
| Shop, Customer Book, Goals | HUD buttons (and B, C, G) |

## Saving

Coins, rank XP, the next day number, upgrades, regulars met and their loyalty, stats, goals and records are saved
(DataStore). You get a free diner on Maple Street whenever you join a server.

## Later ideas

Milkshake and dessert stations, holidays with seasonal ingredients, a second shift (dinner), co-op cooking in a friend's
kitchen, daily challenges, customer requests mid-order, costumes for the chef.
