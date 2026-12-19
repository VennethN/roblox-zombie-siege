# Wild Table: design

*Working title.* A cozy co-op Roblox game: you run your own gourmet restaurant in Fernhollow Valley, and every dish on your
menu starts with an ingredient you caught, hunted, foraged or grew yourself.

## The pitch

Morning mist on the lake, a rod in your hand. A rabbit darts into the pines; you follow with your bow. You come back with
a basket of chanterelles, a trout and a pheasant, light the stove, open your doors, and the valley comes to eat. The
better the ingredient and the better you cook it, the more they pay, and the more the valley talks about your table.

Tone: warm, bright, grown-up cozy. Food is beautiful, nature is calm, nobody gets hurt: a caught animal vanishes in a puff
of leaves and leaves a neat parcel behind. No blood, no alcohol.

## The loop

1. **Gather** anywhere in the valley, any time:
   - **Fish** at Stillwater Lake, from the Saltspray pier, and (at 2 stars) in the Highland river.
   - **Hunt** in Whispering Pines, the lake reeds and (2 stars) the Highland Meadow, with a bow or with snares.
   - **Forage** mushrooms, berries, herbs, nuts, honey and (with a truffle hound) truffles in the pines; clams, mussels,
     sea lettuce, sea salt and lobster at the cove; strawberries and fennel in the highlands.
   - **Grow** vegetables and herbs in the garden beds behind your restaurant. They grow in real time, even while you're away.
   - **Buy** staples (flour, butter, eggs, cream, oil, rice, pasta, sugar, lemons, cheese) at the market.
2. **Cook and serve** when you choose to open your doors:
   - Put up to 3–7 dishes on your menu (more as your reputation grows).
   - Guests walk in, sit, and order a dish you can make right now. Each has a patience bar.
   - Cook it: walk between the prep board, stove, oven, grill and plating pass, playing a short minigame at each.
   - Carry the plate to the table. They pay, tip, and the valley's opinion of you rises or falls.
3. **Grow** your restaurant: better tools reach rarer ingredients, new recipes earn more, more tables seat more guests,
   decor brings more and happier guests, and reputation stars open new parts of the valley.

## The valley

| Place | What you find there | Opens at |
| --- | --- | --- |
| **Fernhollow** village | Gourmet Row (six restaurant lots), the plaza, the Market, the Outfitter, the Builder's Yard, the Recipe Library | start |
| **Stillwater Lake** | perch, rainbow trout, mirror carp, pike, golden eel (night only); ducks in the reeds | start |
| **Whispering Pines** | rabbits, pheasants, wild boar, red deer; chanterelles, porcini, wild garlic, blackberries, pine nuts, thyme, wild honey, truffles (hound) | start |
| **Saltspray Cove** | mackerel, sea bass, red snapper, octopus and bluefin tuna (master rod) off the pier; clams, mussels, sea lettuce, sea salt, lobster in the rock pools | start |
| **Highland Meadow and river** | brook trout, arctic char, wild salmon; deer, pheasants and the rare elk; wild strawberries, fennel | 2 stars |

## Gathering

- **Fishing.** Equip the rod (1), aim at the water and hold the mouse button to cast; release to throw. Wait for the bite,
  click when the bobber dips (about a second), then reel: hold to reel in while the line tension stays out of the red,
  let go when the fish pulls. Better rods cast further, get bites sooner, can land rarer fish and land bigger ones.
  A fish's size sets its quality.
- **Hunting.** Equip the bow (2), hold to draw, release to shoot. Animals wander, and bolt when you come close
  (crouch-walk to get nearer). A head shot is a clean 3-star catch, a body shot 2 stars. **Snares** (3) are set on the
  ground in a hunting zone and catch small game (rabbits, pheasants, ducks) on their own over time; come back to collect.
- **Foraging.** Walk up to a mushroom patch, bush, herb clump, hive, rock pool or salt pan and hold E. It grows back after
  a while. Quality is luck of the pick.
- **Garden.** Each bed takes one crop: pay for the seeds, water it (4) to speed it up and raise its quality, harvest when grown.

## Cooking

A recipe is a list of steps, each at a station. The kitchen shows the next station; walk to it and press E to play its
minigame:

| Station | Minigame | How it plays |
| --- | --- | --- |
| Prep board | **Chop** | markers slide to a line: press Space or click as each crosses it |
| Stove | **Sear** | a needle sweeps: stop it in the golden zone |
| Stove | **Simmer** | keep the heat needle inside the band: hold to raise the heat, let go to lower it |
| Oven | **Bake** | like Simmer, slower and longer, with a narrower band |
| Grill | **Flip** | flip when the char meter reaches the mark, then do the other side |
| Plating pass | **Plate** | click the garnish spots in the order shown, before time runs out |

Each minigame scores 0–1. The dish's quality is 70% cooking and 30% ingredients, shown as a 1–5 star rating.

## Quality

- Ingredients have 1–3 stars: fish by size, game by the shot (head 3, body 2, snare 1–2), forage by luck, garden crops
  by watering (none 1, once 2, twice 3), market staples are always 2.
- Perfect cooking with 1-star ingredients rates 4 stars; perfect cooking with 3-star ingredients rates 5.
- A rating sets the price (×0.6 at 1 star up to ×1.5 at 5), the tip (none below 3 stars) and the reputation earned
  (a 1-star dish loses reputation).

## Service

- Open and close with the sign by your door or the Restaurant panel (R).
- Guests arrive faster with more stars, more ambiance and a longer menu; they only order dishes you can make right now.
- Kinds of guest: villagers, travellers (pay more, less patient), food lovers (1 star+, pay much more, want harder dishes)
  and food critics (1 star+, rare): a critic's review moves your reputation a lot, for good or bad.
- A guest who waits too long leaves, and costs reputation.
- Finished dishes can wait on the pass. A hired waiter (2 stars) carries them out for you.

## Growing the restaurant

| Where | What |
| --- | --- |
| Outfitter | rods (willow, carbon, master's, tidecaller), bows (hunting, recurve, yew longbow), extra snares (up to 6), the truffle hound (3 stars) |
| Builder's Yard | oven, grill, tables (2 → 8), pantry (40 → 300 ingredients), garden beds (2 → 8), decor (ambiance), a waiter |
| Recipe Library | recipe cards for tiers 1–4, each unlocked by reputation stars |
| Market | staples to buy; any ingredient to sell (the fallback income) |

Reputation stars: 250, 1,000, 3,000, 7,500 and 16,000 XP. Two stars open the Highlands.

## Goals

A short list of goals in the corner teaches the game (catch a fish, forage, plant, hunt, open, serve) and then points at
the next steps (a 5-star dish, a critic, the stars), each with a coin reward.

## Controls

| Action | Keys |
| --- | --- |
| Rod / bow / snare / watering can | 1 / 2 / 3 / 4 (again to put away) |
| Cast, shoot | hold and release the left mouse button |
| Interact (forage, stations, tables, beds, shops, sign) | E |
| Pantry / Journal / Goals / Restaurant | P / J / G / R |
| Minigames | Space or click |
| Close a window | Escape or the × |

## Saving

Your coins, reputation, pantry, tools, upgrades, recipes, menu, journal, goals and garden are saved (DataStore) and
come back next time, in whichever server you join; you get a free restaurant lot on Gourmet Row each time.

## Later ideas

Seasons (what grows and bites changes), weather, co-op cooking in a friend's kitchen, daily specials and food festivals,
a smokehouse and a dessert station, more regions (a mountain lake, a mangrove), staff beyond the waiter, a sound track.
