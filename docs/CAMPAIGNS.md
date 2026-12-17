# Campaigns: the stories of the three nights

Each campaign tells its own story in one night of six acts (see `docs/DESIGN.md`; the setting, names and
look are fixed in `docs/FANTASY.md`). The story reaches the heroes four ways: the **speaking stone**
(subtitles from the campaign's contact, with an occasional short line from the squad), ten **notes**
found at the act sites, the **bestiary** of the Hollow (the codex), and an **epilogue** on the results
screen. The data lives in `src/shared/Story/` (`LowTide.luau`, `ColdIron.luau`, `GreenSilence.luau`,
`Codex.luau`, in the format of `docs/CODE_CONTRACT.md`). This file is the readable version. The
speaking-stone script, notes, epilogues and codex below are copied from the data, and
`lune run tests/check_story.luau` checks that they still match.

A squad that only listens to the stone gets a complete story. A squad that collects all ten notes learns
the rest: who caused it, what they knew, and what the person at the end of the night chose.

## The world

A weathered heroic fantasy: old roads, harbour towns and mountain passes, wardens' stones from an older
age, firelight against the cold. Danger and grit, but no gore and no horror for its own sake.

**The Blight.** A grey rot that empties living things. It was sealed for centuries in a hall under
Tamarind Ridge, with the dragon the old wardens put to sleep there, until the Corvane Company's miners
blasted through the seal looking for silver. The Healers' Hall calls it the grey rot. Everyone else calls
it the Blight, and the ones it has emptied, the Hollow.

- **How it spreads.** Its breath, thickest at night, in damp places and in the dark, and the bites and
  scratches of the Hollow.
- **How it goes.** Fever and a cough; a grey creeps out from the wound; light starts to hurt; the voice
  goes hoarse, then to a whisper, then to nothing. After the voice, the person goes. What is left is
  Hollow: it shuns firelight, feels no pain, does not speak and comes for warmth, breath and noise, mostly
  at night. In time the Blight reshapes the body, and the different kinds in the bestiary appear.
- **Weather.** Cold slows it: below freezing the Hollow go still, like sleepers, and heat, light and noise
  wake them (Cold Iron). Damp and rain make them restless; those who go into salt water swell (Low Tide).
  Heat and humidity make it race and root into the ground (Green Silence).
- **The cure.** The bitter cure, a hard course of draughts, works, but only if it starts before the voice
  goes. After that there is nobody left to treat.

**The Dark and the wardfires.** After nightfall the Hollow breathe the Blight out as a dark that lies low
wherever firelight doesn't reach. The wardfires are rune-cut standing stones with iron braziers, set by
the wardens of old along the roads, quays and passes. Kindled with embers, their runes wake and the fire
casts a circle of clean light: inside it the air is clear and the Hollow are half blind. Outside it you
choke, and they find you. When a wardfire burns low, the Dark comes back in: "the Dark is rising".

**Embers.** Every Hollow carries a coal of the life it took. When it falls, the ember can be gathered.
Embers kindle the wardfires and wake the speaking stones, and the Kiln's heroes pool them.

**Speaking stones.** Rune stones that carry a voice to their twin. The contact talks to the heroes through
one; the escape is called on another.

**The Pale Knight.** What the heroes call the hunter that comes for the late: a tall rider-shape in armour
pale as frost, with nobody inside, that has walked the Dark so long that nothing but firelight can hurt it.
It comes for heroes who are late to the next light.

**The Kiln.** An old pottery kiln-works at the edge of the Blighted lands, turned waystation (the lobby).
Its volunteers, heroes who go out at night to kindle the wardfires and bring people home, are guided each
time by whoever is on the speaking stone at the other end. Tamsin Orrin dispatches them. The heroes are
the players.

**The Watch.** The Crown's soldiers who wall off Blighted places. They mean to stop the Blight spreading,
and some of their captains will do terrible arithmetic to manage it.

**The Corvane Company.** Merchant miners who hold the charter for Tamarind Ridge. Its factor kept the
outbreak quiet under a rule called the Green Silence, because where the dragon sleeps the Blight eats the
rock and leaves the silver behind.

**How the nights connect.** Each campaign stands alone, but they are one Blight. The Company shipped ore and
sealed "seed" crates out of the Tamarind river on the coaster *Dunlin* with two sick crewmen aboard (Green
Silence, note GS01). Harrowmouth's harbourmaster took silver to let the *Dunlin* tie up at low tide without
a healer's clean bill (Low Tide, LT01 and LT07). The Healers' Hall, seeing the same sickness at
Harrowmouth, flew an inspector to Tamarind Ridge by airship, and the Company put out the landing fires
(GS05). Inland, the Hall sent its early patients up to the cold of Stellhorn's old hospice (Cold Iron,
CI04).

| Campaign | Contact (callsign) | What the heroes are told | What the heroes learn | Boss |
| --- | --- | --- | --- | --- |
| Low Tide | Amos Kerrow (PATIENCE) | Get thirty-eight people from the fish market to the ferry before the Watch closes the lower town at high water. | The Watch will flood the town; the thing chained at the ferry slip is Amos's wife, Maud, who chained herself there. | The Drowned Queen |
| Cold Iron | Annika Falk (LOOKOUT) | Bring the families from the chapel to the ridge; relight the Signal Tower's lantern so the airship can find them; keep away from the armed band at the hospice. | The avalanche was the Watch's own, on Captain Lenz's order; the "armed band" are sisters keeping 23 patients asleep; Lenz walled himself in, and the cold made him a giant. | The Frost Giant |
| Green Silence | "Healer Saal" (CANOPY) | Get the village and camp out, and carry the camp's journals and the wreck's log-stone to the landing field. Don't burn anything. | The calm voice is the Company's factor using the healer's name; the Company brought the airship down; under the mine sleeps the dragon Cindermaw, and the real healer asks you to kill her and burn her brood. | Cindermaw |

## Low Tide

**Harrowmouth harbour, rain. Boss: the Drowned Queen. Escape: the sloop *Patience* at the end of the pier.**

### Lobby card

> **Low Tide** (Harrowmouth). Harrowmouth's lower town has been walled off for three weeks, and at dawn's high water the Watch means to close it for good. Thirty-eight people are still hiding in the fish market's ice house. Go in at low tide, kindle the wardfires down to the ferry slip, and get out before the sea does.
>
> **Contact:** Amos Kerrow, callsign PATIENCE. Retired harbour pilot, master of the sloop Patience.
>
> **Boss:** The Drowned Queen. A vast, brine-swollen Hollow crowned with barnacles and wrapped in the ferry's rusted anchor chain, chained at the slip since the first week. The Hollow gather round her like gulls round a trawler.

**Goal** (the briefing and the status screen): Get the survivors out of Harrowmouth: kindle the six wardfires from the Customs House to the Ferry Slip, kill the Drowned Queen, then call the Patience from the pier's speaking stone and hold the pier until she comes.

### Premise

Harrowmouth is a fishing town on a tidal estuary. Three weeks ago the Blight broke out at the salthouse and
the Watch walled off the lower town. Thirty-eight people, six of them children, are still hiding in the
ice house of the fish market. The Kiln's heroes go in at midnight low water. At dawn's high water the Watch
will close the lower town for good, which turns out to mean opening the sea wall sluices and drowning it.
The heroes' guide is Amos Kerrow, an old harbour pilot circling the harbour in his sloop, who has been
hoping all night that his wife is waiting on her ferry.

### Characters

| Character | Who they are |
| --- | --- |
| **Amos Kerrow** (callsign PATIENCE) | The contact. A retired harbour pilot in his seventies, master of the sloop *Patience* ("Maud named her. Said I had none."). Dry, warm, talks in tides, calls the heroes "my lot". He is the escape. |
| **Maud Kerrow** | Amos's wife, the town's ferry master for thirty years. In the first week she carried 412 people, nine dogs and one rude parrot across the estuary. She went down to the slip on the 8th to ready the ferry and never came back. The Drowned Queen. |
| **Hazel Abley** | Leads the survivors in the ice house. Practical, unsentimental ("Grieve at breakfast"). |
| **Bethan**, age 7 | In the ice house. Her mum went over on the second-to-last crossing; she is waiting for the next one. |
| **Wendel Fenn** | The harbourmaster. Took ninety crowns in silver to let the coaster *Dunlin* tie up at low water with no lanterns and no healer's clean bill. |
| **Peg Rook** | The salthouse healer who nursed the *Dunlin*'s two sick deckhands. |
| **Anwen Marsh** | The town healer. Her notes explain the Blight. |
| **Del Pruett** | Crane hand, stranded up in the wheel-house of crane four. Watched Maud chain herself to the slip. |
| **J. Pellow** | Customs officer who kept the quarantine roll. |
| **R. Strand** | Watch-Captain on the sea wall. Signed the order for the Scouring. |

### The story, act by act

| Act | Site | Why the heroes are here | What happens |
| --- | --- | --- | --- |
| I · Dead Low Water | Customs House | The Watch's old gate, where the heroes come through the wall. The quarantine roll in the back office says who is still inside, and where. | The roll counts thirty-eight people in the fish market ice house. The harbour ledger (LT01) shows a coaster from the Tamarind river slipping in at low water, off the books. The roll's last page (LT02) notes that Maud went down to the slip on the 8th and didn't come back. |
| II · Spring Tide | Salthouse | On dark water the *Patience*'s lanterns are her wardfire, and that many crossings needs oil. The only oil left is in the salthouse cellar. The salthouse is also where it started. | The spring tide rises (weather: the flood plane lifts). The sickroom log (LT03) traces the outbreak to the *Dunlin*'s two sick deckhands and shows Maud bringing them soup. Anwen Marsh's notes (LT04) explain the Blight. Amos hears the Watch say "Scouring" and doesn't like it. |
| III · The Ice House | Fish Market | The survivors. | Sea fog thick with the Dark drowns the market lanterns (the act's darkness). Hazel says Maud went to the slip in the first week to get the ferry ready. Amos decides she must be on the ferry, "sulking that I'm late". Bethan's drawing (LT05). |
| IV · Gantry | Crane Yard | The slip road is under water. The crane gantry is the only dry way to the slip. | The survivors cross. The heroes find the crane log (LT06): Maud on the slip on the 8th, dragging the anchor chain. Amos won't hear it ("Later"). Fenn's unsent confession (LT07). The Watch has moved the Scouring forward: they will open the sluice an hour early and flood the lower town with everyone in it. |
| V · The Scouring | Sea Wall Sluice | Jam the sluice gear so the streets stay dry until the boats are away. | **Twist.** The Scouring order (LT08) says the Kiln's volunteers were not to be told, and that the Watch has been logging "the great Hollow chained" at the slip. In the sluice post the heroes find Maud's stone message to Amos from the night of the 8th, held by the Watch's stone-keepers and never passed on (LT09). Amos understands: she has been at the slip the whole time. |
| VI · Slack Water | Ferry Slip | The only place a boat can take people off. The Drowned Queen is chained there. | The Drowned Queen is Maud, made huge by three weeks of salt water and the Blight, wrapped in the ferry's spare anchor chain. Amos asks the heroes to do it properly. The ferry tally board (LT10) shows what she did and where she left the tiller pin. Hazel takes Maud's ferry across with the survivors (crossing 32) while Amos brings the *Patience* in for the heroes. |

### The twist

The thing chained at the ferry slip is Maud Kerrow. When one of the Hollow caught her hand on the slip,
she sent Amos a message through the harbour stone (the Watch held it), dragged the ferry's spare anchor
chain down the ramp, shackled herself to the bollard so she couldn't follow anyone into town, and left the
ferry's lanterns full and its tiller pin under the bell. Three weeks of tide made her the Drowned Queen,
and the Hollow gathered round her. Underneath it all: the Blight reached Harrowmouth because the
harbourmaster sold one low water to a ship four ports had turned away. And the Watch's "closing" of the
lower town is a flood, brought forward an hour without telling the Kiln.

### Ending

On a **victory** the ferry makes its thirty-second crossing with Bethan aboard, the lower town floods
empty, and the roll (with Fenn's night entries) goes to the inquiry, which traces the *Dunlin* back to the
Corvane Company's wharf. On a **defeat** the town drowns with the ice house shut, the roll is lost and the
inquiry calls it an act of the sea. Amos waits either way.

### For the map

Things the story mentions, if the map can show them: the quarantine roll in the Customs House back office;
the salthouse's chained cold cellar with "sorry" chalked on the door; the fish market's ice house door;
crane four's wheel-house above the yard; the sluice gatehouse on the sea wall; at the slip, the ferry moored
with a bell, the ferry shelter with the tally board, a bollard and a heavy chain running into the water;
the speaking stone on the pier head.

### Speaking-stone script

Each event's lines play in order as subtitles. Speakers: PATIENCE is Amos Kerrow; SQUAD is the heroes.

**Intro** (at insertion; the first wardfire is marked)

- **PATIENCE:** Evening, my lot. Amos Kerrow, on the Patience. Maud named her. Said I had none.
- **PATIENCE:** Low water's at midnight, high water at dawn. At high water the Watch closes the lower town for good.
- **PATIENCE:** Thirty-odd souls are still in there. Customs House first. The quarantine roll says who and where.
- **SQUAD:** Heard you, Patience. Moving.

#### Act I · Dead Low Water (Customs House)

Objective: *Hold the Customs House and find the quarantine roll*

**ActStart 1** (the wardfire is kindled)

- **PATIENCE:** That's a wardfire lit. The Hollow hate it, but they'll come anyway. They always come for the warm.
- **PATIENCE:** The roll's in the back office. Keep them off you while you find it.

**ActClear 1** (the act is cleared; the next wardfire is marked)

- **PATIENCE:** Read me the last page. ...Thirty-eight in the fish market ice house. That matches my count.
- **PATIENCE:** On dark water the Patience's lanterns are her wardfire, and that many crossings burns a lot of oil.
- **PATIENCE:** The salthouse has casks. Go.

#### Act II · Spring Tide (Salthouse)

Objective: *Hold the salthouse while the Patience's oil casks fill*

**ActStart 2** (the wardfire is kindled)

- **PATIENCE:** This is where it started, the salthouse. Don't touch anything you don't have to.
- **PATIENCE:** Oil cellar's under the salting floor. Roll the casks up and mind the doors.

**Weather** (the act's weather threat begins)

- **PATIENCE:** Spring tide's making, faster than the tables said. Water'll be round your ankles soon.
- **PATIENCE:** Rain's got them lively. Stay up on the dry in the circle, and let them come to you.

**ActClear 2** (the act is cleared; the next wardfire is marked)

- **PATIENCE:** Oil's aboard. She'll make it out and back, which is more than I can say for my knees.
- **PATIENCE:** The Watch's stones keep saying 'Scouring'. I don't like a plan that sounds like housework.
- **PATIENCE:** Fish market next. Thirty-eight people and a lot of ice.

#### Act III · The Ice House (Fish Market)

Objective: *Hold the fish market while the survivors get ready to move*

**ActStart 3** (the wardfire is kindled)

- **PATIENCE:** Ice house is at the back of the hall. Hazel Abley's in charge in there. Knock twice, then once.
- **SQUAD:** Hazel says they're packing. Slowly.
- **PATIENCE:** Tell her Maud's ferry is waiting. That'll shift them.

**PowerFail** (the Dark smothers the site's lanterns)

- **PATIENCE:** Sea fog off the harbour, thick with the Dark. It's drowning the lanterns. There they go.
- **PATIENCE:** Hand lanterns out. Count your blows. The ice house door stays shut till I say.

**ActClear 3** (the act is cleared; the next wardfire is marked)

- **PATIENCE:** Hazel says Maud went down to the slip the first week to ready the ferry. Never came back up.
- **PATIENCE:** Then she'll be on the ferry, won't she. Sulking that I'm late.
- **PATIENCE:** Slip road's under water. Crane yard: there's a gantry you can walk them over.

#### Act IV · Gantry (Crane Yard)

Objective: *Hold the crane yard while the survivors cross the gantry*

**ActStart 4** (the wardfire is kindled)

- **PATIENCE:** The gantry runs from the yard over the flooded road to the slip. Hold the yard while they cross.
- **PATIENCE:** Mind the shadows between the cargo stacks. The big ones like the stacks.

**ActClear 4** (the act is cleared; the next wardfire is marked)

- **SQUAD:** Amos, there's a crane log up here. The night of the eighth. It mentions Maud.
- **PATIENCE:** Later. Tell me later. The Watch moved the Scouring up an hour. They'll open the sluice on the lot.
- **PATIENCE:** If that gate opens, the slip goes under with everyone on it. Sea wall. Now.

#### Act V · The Scouring (Sea Wall Sluice)

Objective: *Jam the sea wall sluice before the Watch opens it*

**ActStart 5** (the wardfire is kindled)

- **PATIENCE:** Sluice gear's in the gatehouse on the wall. Wedge it, chain it, pour sand in it. I don't care how.
- **PATIENCE:** Every minute you hold that gate shut is a minute of dry street for Hazel's lot.

**ActClear 5** (the act is cleared; the next wardfire is marked)

- **SQUAD:** Gate's jammed. Amos, there's a stone message here, held by the Watch. It's from Maud. To you.
- **PATIENCE:** ...Don't read it. I can guess the words. She always said the chain was the hard part.
- **PATIENCE:** She's at the slip. She's been at the slip the whole time, keeping the ferry for us.
- **PATIENCE:** The slip's the way out. Whatever's waiting there, she'd want it done properly.

#### Act VI · Slack Water (Ferry Slip)

Objective: *Bring down the Drowned Queen and clear the slip for the Patience*

**ActStart 6** (the wardfire is kindled)

- **PATIENCE:** Slack water. The sea's holding its breath, and so am I.
- **PATIENCE:** Keep that wardfire burning. I'm bringing the Patience round the pier head.

**BossIntro** (the boss appears)

- **PATIENCE:** That's our anchor chain. The ferry's spare. Twice round and through the bollard, like she said.
- **PATIENCE:** Maud. Oh, love.
- **PATIENCE:** She asked for this. Do it properly, my lot. Don't let her suffer it.

**BossShroud** (each time the boss shrouds itself)

- **PATIENCE:** She's pulled the Dark round herself like a shawl. Find those sacs and burst them.

**BossDefeated** (the boss dies)

- **PATIENCE:** ...She's down.
- **PATIENCE:** Thank you. Go easy now, Maud. Hazel's got your ferry.
- **PATIENCE:** There's a speaking stone on the pier head. Wake it and call me in.

**EvacCalled** (the escape is called; the final surge starts)

- **PATIENCE:** Coming round the pier head. Every Hollow in Harrowmouth just saw my lanterns.
- **PATIENCE:** Hold the end of the pier. Two minutes, give or take the tide.

**EvacArrived** (the ship arrives and waits 30 s)

- **PATIENCE:** Alongside! Hazel's got Maud's ferry off the slip. Hear that bell? That's crossing thirty-two.
- **PATIENCE:** Lines off in thirty seconds. Get aboard, you're the last.

#### Any time

**DarkRising** (30 s left to kindle the next wardfire)

- **PATIENCE:** Dark's coming up off the water. Half a minute, my lot. Get to the next wardfire.

**Stalker** (the Pale Knight appears)

- **PATIENCE:** Rider on the quay behind you, pale as a drowned man. That's the Pale Knight. Don't fight it.
- **PATIENCE:** Steel only slows it. Kindle the wardfire and it'll go back where it came from.

**Supply** (a wayfarer's cache lands)

- **PATIENCE:** The Kiln's dropped you a wayfarer's cache. Shop quick. The tide doesn't stop for shopping.

**FirstDowned** (the first time a hero goes down)

- **PATIENCE:** Someone's down. Get them up, that water's no place to lie.

**Wipe** (the run fails)

- **PATIENCE:** My lot? ...My lot, answer me.
- **PATIENCE:** Tide's still coming. I'll wait at the pier end as long as the water lets me.

### Notes

#### LT01 · Harbour Ledger, Page 112

*Act I, Customs House. Harbourmaster W. Fenn.*

> 3rd, small hours, low water. Coaster DUNLIN, out of the Tamarind river with ore in sacks and 'ballast'. Berthed at the salthouse wharf. No pilot, no lanterns, at her master's request. No healer's clean bill.
>
> Two crew sick ('fever, sore eyes, lost their voices'), to be put ashore to rest.
>
> Harbour dues owed: 12 crowns. Harbour dues paid: 90 crowns, in silver.
>
> 4th, first light. DUNLIN sailed on the ebb. The salthouse to sign for the two men.
>
> (In the margin, in a different ink: 'Never here. W.F.')

#### LT02 · Quarantine Roll, Last Page

*Act I, Customs House. Customs Officer J. Pellow.*

> Lower town, souls remaining as of the 21st. Counted by lantern from the roof; nobody went close.
>
> Fish market ice house: 38, six of them children. Hazel Abley in charge. Food for nine days if they're careful. They won't be.
>
> Salthouse cold cellar: none living. Doors chained. Do not open.
>
> Ferry: Maud Kerrow went down to the slip on the 8th to ready the ferry for one more crossing. Didn't come back through. The ferry's still moored. Lanterns seen on her some nights.
>
> Me: going over the wall tonight. If you're reading this here, I didn't make it either. Sorry, Maud. You'd have counted better.

#### LT03 · Sickroom Log

*Act II, Salthouse. Peg Rook, salthouse healer.*

> 4th, small hours. Two lads off the Dunlin carried in. Fever, eyes streaming, wouldn't have the lamp lit. Neither could speak above a whisper. Foreman says the harbourmaster says it's a ship's cold. Gave them blankets and tea.
>
> 4th, noon. Maud Kerrow brought them soup on her break. Said she'd seen ship's colds and this wasn't one.
>
> 5th. Both lads quiet. Not sleeping-quiet. Watching-quiet. Grey creeping up their arms from the hands. Moved them to the cold cellar; the cold calms them.
>
> 6th. Three of the night shift hoarse. Me too, a bit.
>
> 7th. Cold cellar chained by order. I've chalked 'sorry' on the door, for whoever has to open it.

#### LT04 · Healer's Notes

*Act II, Salthouse. Anwen Marsh, town healer.*

> For whoever comes after me. They call it the Blight, and the ones it takes, the Hollow. The order: fever and a cough. A grey creeps out from the wound. Light starts to hurt. Hoarse, then whispering, then nothing. After the voice, the person goes. What's left shuns firelight, feels no pain, and comes for warmth, breath and noise.
>
> It's a rot, and it loves damp. The ones who went into the harbour swell up and burst. Don't be near when they do.
>
> After dark the Hollow breathe it out, and it lies low wherever the light doesn't reach. A wardfire burns it back. Stay in the light.
>
> The bitter cure works only before the voice goes. Remember that. Before the voice goes.

#### LT05 · Drawing on a Price List

*Act III, Fish Market. Bethan, age 7.*

> [Charcoal on the back of a fish price list. A blue boat with a big lady at the front in a captain's hat, arms spread wide. Lots of small people in the boat, all smiling. Big wavy water. A yellow sun with a face, though it's night everywhere else on the page.]
>
> In wobbly capitals: MRS KERROW TAKES EVRYBODY OVER THE WATER. SHE SAYS DONT LOOK DOWN LOOK AT THE LIGHT.
>
> [On the back, in a grown-up's hand:] Bethan's mum went over on the second-to-last crossing, and Maud promised Bethan the next one. There wasn't a next one. Bethan still asks. We tell her the ferry's being got ready. H.A.

#### LT06 · Crane Four Log

*Act IV, Crane Yard. Del Pruett, crane hand.*

> 8th, night. Stuck up in the wheel-house since the yard went bad. Good view, bad company.
>
> Near midnight. Someone on the ferry slip with a lantern. Maud Kerrow. I'd know that coat anywhere. She's got the ferry's spare anchor chain off the pile, the big one, and she's dragging it down the ramp on her own. Takes her ages.
>
> Later. She's sat at the bottom of the slip by the bollard with the chain round her twice. She's done the shackle herself.
>
> She looked up at the crane once and waved me off, like she knew I was up here.
>
> Her lantern's out now. The tide's coming in round her. I didn't go down. I'll never forgive myself. I didn't go down.

#### LT07 · Unsent Letter

*Act IV, Crane Yard. Wendel Fenn, harbourmaster.*

> To the inquiry.
>
> They'll say the salthouse let it in. It was me. Four ports had turned the Dunlin away, and her master offered me more than a year's wage to let her tie up for one low water. No lanterns, no clean bill. Two sick deckhands, he said. A ship's cold.
>
> I told myself the sea sees everything and forgives most of it.
>
> I'm in the crane yard mess room. The quiet ones are on the stairs. I can't speak above a whisper now, so I'm writing instead.
>
> The Dunlin came from the Company's ore wharf on the Tamarind river. Ask them what else she carried. Ask them why she was turned away four times. And don't let anyone call this an act of the sea.

#### LT08 · Watch Order: the Scouring

*Act V, Sea Wall Sluice. Watch-Captain R. Strand, Sea Wall Post.*

> THE SCOURING. BY ORDER OF THE WATCH. NOT FOR THE TOWN.
>
> 1. At high water on the 29th the sea wall sluices will be opened. The lower town will flood to the height of a tall man and a half for one full tide. Salt and cold will end the Blight below the wall.
>
> 2. Revised: opening brought forward to the fourth hour, to meet the top of the spring tide.
>
> 3. Kiln volunteers are not to be told the revised hour. Their errand is their own and their safety is not our charge.
>
> 4. The ferry slip is to be watched. Sightings of the great Hollow chained there are to be logged, not engaged.
>
> R. Strand, Watch-Captain, Sea Wall Post

#### LT09 · Stone Message (Held)

*Act V, Sea Wall Sluice. Maud Kerrow.*

> WATCH STONE-KEEPERS. Message from the lower town, the 8th, before midnight. Held. Not passed on.
>
> 'Amos, it's me. Don't talk, just listen, the stone's going dim. One of the quiet ones caught my hand on the slip. It's nothing much. It's enough.
>
> I'm not coming back up. I won't have you or anyone nursing me in a cold cellar. I've got the spare chain and the big shackle, and you know I tie a better knot than you.
>
> Get Hazel's lot over the water. Use the ferry; her lanterns are full. Don't come looking for me, you daft old man. Put the kettle on. Love you.'

#### LT10 · Ferry Tally Board

*Act VI, Ferry Slip. Maud Kerrow, ferry master.*

> Chalked on the board inside the ferry shelter, in a hand that gets shakier as it goes down:
>
> Crossings since the 4th: 31. Souls carried: 412. Dogs: 9. One parrot (rude).
>
> Crossing 32: cancelled.
>
> Under it, in newer chalk, almost too faint to read:
>
> Ferry's ready. Lanterns full. Tiller pin under the bell.
>
> Whoever's reading this: you'll need the bell rope to get her off the slip. Take everyone. Don't look down. Look at the light.
>
> M.K.

### Epilogues

**Victory.** The Patience cleared the pier head six minutes before the Watch opened the sluice, and Hazel Abley took thirty-eight people across the estuary on Maud's ferry, ringing the bell the whole way over. At sunrise the lower town went under, empty. Amos Kerrow gave the quarantine roll to the inquiry with Harbourmaster Fenn's night entries marked in pencil, and the Dunlin was traced back to the Corvane Company's ore wharf on the Tamarind river. A week later, at slack water, Amos took the Patience over the drowned slip and sat there a while with her sails furled. The tally board in the ferry shelter says thirty-two crossings now. Bethan's drawing is pinned above his wheel.

**Defeat.** The Kiln lost the heroes' speaking stone somewhere in the lower town. Amos Kerrow held the Patience off the pier head until the water reached her rail, then turned her for open sea alone. At sunrise the Watch opened the sluice, and Harrowmouth's lower town went under before the ice house doors could open. The quarantine roll went down with the Customs House, and the inquiry called the Blight an act of the sea. Under the ferry slip, the chain still holds.

## Cold Iron

**Stellhorn Pass, snow. Boss: the Frost Giant. Escape: the Kiln's airship on the ridge.**

### Lobby card

> **Cold Iron** (Stellhorn Pass). Eleven days ago an avalanche closed Stellhorn Pass, and the Watch wrote off everyone behind it. One signaller still keeps the lantern on the Signal Tower, and the town's last families are freezing in the chapel. Bring them over the gorge and up to the ridge, past a hospice nobody is supposed to go near.
>
> **Contact:** Annika Falk, callsign LOOKOUT. Watch signaller, alone on the Signal Tower for eleven days.
>
> **Boss:** The Frost Giant. A towering Hollow in furs and the Watch's iron plates, rimed over with ice that grows on it like armour, two coals of heat burning in its chest. It walks the Avalanche Gallery and never sleeps, and where it passes, the sleepers wake.

**Goal** (the briefing and the status screen): Bring the chapel families over Stellhorn Pass: kindle the six wardfires from the Plough Barns to the Avalanche Gallery, kill the Frost Giant, then call the airship from the ridge's speaking stone and hold the landing.

### Premise

Stellhorn is an iron-mining town high on a mountain pass, with plough barns, a hillside chapel and an old
hospice above the gorge. Eleven days ago an avalanche buried both mouths of the Avalanche Gallery, the
covered stone road that carries the only way down, and the Watch wrote off everyone behind it. The last
families are sheltering in the hillside chapel, kept alive by its cold. The Kiln's airship can only reach
the ridge in the weather window at first light, and only if the great lantern on the Signal Tower is
burning to guide it in. The heroes' guide is Annika Falk, a young Watch signaller left alone on the tower,
who believes the avalanche was the mountain's doing and that the hospice is held by an armed band.

### Characters

| Character | Who they are |
| --- | --- |
| **Annika Falk** (callsign LOOKOUT) | The contact. About twenty, a Watch signaller alone on the Signal Tower for eleven days. Chatty from loneliness, fond of procedure, braver than she thinks. Talks to her stove. |
| **Captain Konrad Lenz** | Falk's commander, Warden of the Stellhorn Watch. He wrote Order Seven, went into the gallery to see it done, and never came out. The cold should have put him to sleep; it grew him instead, and the ice grew over his armour. The Frost Giant. |
| **Sister Edda Kroll** (KROLL on the stone) | Keeps the hospice's cold ward: twenty-three patients kept asleep in the cold. Looses fire-arrows over intruders' heads to keep the ward quiet. |
| **Greta Imhof** | The schoolmistress, sheltering eleven children in the chapel. Has them sing the counting song when the knocking starts. |
| **Jonas Ried** | Plough driver of twenty-two winters, who knows slopes don't come down on still nights. |
| **Pieter Vann** | Stellhorn's healer. Brought the patients up on the last sledge train and trained half the sisters. |

### The story, act by act

| Act | Site | Why the heroes are here | What happens |
| --- | --- | --- | --- |
| I · Cold Start | Plough Barns | The airship drops the heroes below the cloud. Falk's great lantern needs oil, and the only oil is in the barn cisterns. | They fill casks onto a sledge. Jonas's plough log (CI01): the slope fell on a windless night, after a white flash. The Watch notice (CI02): an avalanche, an "armed band" at the hospice, supplies "when the weather permits" (none have come). |
| II · Whiteout | Hillside Chapel | Thirty townsfolk, eleven of them children, are sheltering in the cold stone chapel. | A whiteout comes down the col (weather). Greta ropes the children together like a climbing party. The school register (CI03). Pieter Vann's letter (CI04): cold slows the Blight, and the hospice is a cold ward with volunteer sisters, not an armed band. |
| III · The Gorge | Gorge Bridge | The only way across to the tower and the ridge. | The families cross in threes. The wind in the gorge blows out the bridge lanterns (the act's darkness). The lamp signals in the bridge hut (CI05): the valley knew the road would be "closed" at the third hour. |
| IV · Lookout | Signal Tower | The airship can't find the ridge in cloud without the tower's lantern. | The heroes finally meet Falk's light. Her signals log (CI06) shows Captain Lenz sending Order Seven himself, his hand in his pocket. In his case in the hut is the unsealed order (CI07). **Twist, part one:** Falk reads it. The Watch brought the slope down on purpose, stopped the evacuation and didn't tell the hospice. |
| V · The Cold Ward | The Hospice | The path to the ridge runs past it. | **Twist, part two:** the "armed band" are sisters (CI08), and the fire-arrows were warnings. Sister Kroll explains on the stone, and the visitors' book (CI09) shows it: Lenz came on the night of the 5th, was scratched when a stove she lit for him woke a patient, and said he would close the pass himself, from inside. |
| VI · Cold Iron | Avalanche Gallery | The last way up to the ridge landing. | Something in the gallery is warm. It is Captain Lenz, the Frost Giant: the Blight in his chest burned, the ice grew round it, and so did he. His note pinned in the gallery (CI10) ends with a message for Falk. |

### The twist

The avalanche was no accident. Order Seven had Watch sappers bring the north slope down on the gallery at
the third hour of the 6th, sealing about two hundred people above the pass to protect the valley below,
and the people were to be told it was the mountain's doing. The hospice the Watch called hostile is a ward
of twenty-three sleeping patients and the sisters who stayed with them. Captain Lenz, scratched at the
hospice the night before, set the powder himself and stayed inside the gallery with the cold. The Frost
Giant walking it is him. Falk sent the order without reading it, and his last note tells her that is not
her fault.

### Ending

On a **victory** thirty people and a dog fly out; the sisters stay with their ward; Falk reads Order Seven
aloud at the inquiry with Lenz's name left on it, and in the thaw the bitter cure wakes nineteen sleepers
as themselves. On a **defeat** the official story stands, the clearing teams find the hospice's beds made
and its shutters open, Order Seven is never found, and Falk's last message is a weather report.

### For the map

Things the story mentions, if the map can show them: plough sledges and oil casks at the barns; a bell rope
along the path to the chapel; the signal hut at the bridge; Falk's hut with its stove at the foot of the
tower, the great lantern up the ladder; the hospice's open shutters and dark wards; the buried gallery
mouths and powder kegs inside the gallery; the speaking stone on the ridge.

### Speaking-stone script

Each event's lines play in order as subtitles. Speakers: LOOKOUT is Annika Falk; KROLL is Sister Edda Kroll; SQUAD is the heroes.

**Intro** (at insertion; the first wardfire is marked)

- **LOOKOUT:** Kiln, this is Lookout on the Signal Tower. Annika Falk. First voices I've heard in eleven days.
- **LOOKOUT:** Sorry. Procedure. Pass shut, families in the chapel, your airship comes at first light.
- **LOOKOUT:** It can't find the ridge without my lantern, and my lantern can't burn without oil. Plough Barns. Go.

#### Act I · Cold Start (Plough Barns)

Objective: *Hold the Plough Barns while the oil sledge is loaded*

**ActStart 1** (the wardfire is kindled)

- **LOOKOUT:** That's a wardfire. Up here the Hollow sleep in the cold, but heat and noise wake them. You're both.
- **LOOKOUT:** The oil's in the barn cisterns. Fill the casks on the sledge and keep them off you.

**ActClear 1** (the act is cleared; the next wardfire is marked)

- **LOOKOUT:** Oil's on the sledge. The great lantern's spitting. That means happy, for a lantern.
- **LOOKOUT:** Chapel next. Follow the bell rope up the path. Mind the drifts; there are sleepers under them.

#### Act II · Whiteout (Hillside Chapel)

Objective: *Hold the chapel until the families are ready to walk*

**ActStart 2** (the wardfire is kindled)

- **LOOKOUT:** The chapel's thick-walled and cold as a cellar, which is why they're alive. Greta Imhof's in charge.
- **LOOKOUT:** She has eleven schoolchildren. They sing when the knocking starts. Don't tell them I cried.

**Weather** (the act's weather threat begins)

- **LOOKOUT:** Whiteout coming down the col. You won't see them till they're on you. Listen for the crunch.
- **LOOKOUT:** Stay close to the light. In this you can get lost three steps from it.

**ActClear 2** (the act is cleared; the next wardfire is marked)

- **LOOKOUT:** Greta has the children roped together like a climbing party. They're coming with you.
- **LOOKOUT:** Jonas, the plough driver, says the slope fell on a still night. Slopes don't. ...Probably nothing.
- **LOOKOUT:** Gorge Bridge. Get them over before the ice takes the planks.

#### Act III · The Gorge (Gorge Bridge)

Objective: *Hold the Gorge Bridge while the families cross*

**ActStart 3** (the wardfire is kindled)

- **LOOKOUT:** The Gorge Bridge is the only way to my side. The wind in that gorge eats lanterns. Hope they hold.
- **LOOKOUT:** Families go over in threes. Nobody stops in the middle, nobody looks down. That's an order. I think.

**PowerFail** (the Dark smothers the site's lanterns)

- **LOOKOUT:** That wind's put the bridge lanterns out. All of them. You're on hand lanterns.
- **LOOKOUT:** The wardfire's burning low. It's dimmer, not dead. Neither are you. Keep it that way.

**ActClear 3** (the act is cleared; the next wardfire is marked)

- **LOOKOUT:** All across. Eleven children, nineteen grown-ups, one very cross dog.
- **LOOKOUT:** Come up to the tower. I've made tea. It's mostly snow, but it's hot snow.

#### Act IV · Lookout (Signal Tower)

Objective: *Hold the Signal Tower while Falk relights the great lantern*

**ActStart 4** (the wardfire is kindled)

- **LOOKOUT:** That's my light! I can see you from the tower! Sorry. I've been on my own a while.
- **LOOKOUT:** The great lantern's up on the platform. I need ten minutes and both hands. Keep them off the ladder.

**ActClear 4** (the act is cleared; the next wardfire is marked)

- **SQUAD:** Falk, there's a captain's case in your hut. Order Seven. Unsealed.
- **LOOKOUT:** I sent that order. I send them, I don't read them. ...Read it to me.
- **LOOKOUT:** Bring the slope down on the gallery. No more evacuation. The hospice not to be told.
- **LOOKOUT:** It wasn't the weather. He shut us in on purpose. ...The ridge path runs past the hospice. Go.

#### Act V · The Cold Ward (The Hospice)

Objective: *Hold the hospice while the sisters shutter the ward*

**ActStart 5** (the wardfire is kindled)

- **LOOKOUT:** Orders said an armed band. Fire-arrows at the plough crews. The Captain said never go near it.
- **LOOKOUT:** ...Kiln, those aren't guards in the doorway. Those are the sisters of the hospice.
- **KROLL:** Keep your lights off our windows, please. Twenty-three people are sleeping in here. Keep them asleep.

**ActClear 5** (the act is cleared; the next wardfire is marked)

- **KROLL:** Your captain came to us that night. He asked how long the cold would hold them. I lit him a stove.
- **KROLL:** The warmth woke a patient, and she caught his hand. He said: then I'll close it myself, from inside.
- **LOOKOUT:** ...So he's in the gallery. With the blast powder. Eleven days.
- **LOOKOUT:** The ridge is through the gallery, and the airship's in the air. Go.

#### Act VI · Cold Iron (Avalanche Gallery)

Objective: *Bring down the Frost Giant and open the gallery to the ridge*

**ActStart 6** (the wardfire is kindled)

- **LOOKOUT:** The gallery's the last way up to the ridge. Snow at both ends, a road of dark between.
- **LOOKOUT:** Something in there is warm. My rune-glass shows heat. Two points, chest height. A very tall chest.

**BossIntro** (the boss appears)

- **LOOKOUT:** Watch iron under all that ice. Captain's plates. ...Those are his. That's Captain Lenz.
- **LOOKOUT:** He went in to set the powder and never came out. The cold didn't put him to sleep. It grew him.
- **LOOKOUT:** Kiln. Do it. He'd have given the order himself.

**BossShroud** (each time the boss shrouds itself)

- **LOOKOUT:** He's frozen over. Nothing gets through that. Break the ice growths round the gallery!

**BossDefeated** (the boss dies)

- **LOOKOUT:** ...He's down. Captain Lenz is down.
- **LOOKOUT:** I'm keeping Order Seven. Someone has to read it out loud. Me, I think.
- **LOOKOUT:** There's a speaking stone on the ridge. Call the airship in.

**EvacCalled** (the escape is called; the final surge starts)

- **LOOKOUT:** Airship's coming up the valley on my lantern. Every sleeper on the mountain just heard her burners.
- **LOOKOUT:** Hold the ridge. Families on first. I'm coming up the path now. Don't you dare leave without me.

**EvacArrived** (the ship arrives and waits 30 s)

- **LOOKOUT:** Airship's down! Children first, then everyone. Thirty seconds.
- **LOOKOUT:** I'm aboard. I'm actually aboard. Come on!

#### Any time

**DarkRising** (30 s left to kindle the next wardfire)

- **LOOKOUT:** Dark's coming down off the slope. Thirty seconds. Get to the next wardfire!

**Stalker** (the Pale Knight appears)

- **LOOKOUT:** Rider on the snow behind you. Pale armour, nobody in it. The Pale Knight. Steel only slows it.
- **LOOKOUT:** Kindle the wardfire! Firelight's the only thing it's scared of.

**Supply** (a wayfarer's cache lands)

- **LOOKOUT:** Kiln's dropped a wayfarer's cache on the snow. Somebody sign for it. Not really. Grab what you need.

**FirstDowned** (the first time a hero goes down)

- **LOOKOUT:** Someone's down! Get them up before the snow does.

**Wipe** (the run fails)

- **LOOKOUT:** Kiln, answer. ...Kiln?
- **LOOKOUT:** This is Lookout, Signal Tower. I'm still here. I'll keep the lantern lit.

### Notes

#### CI01 · Plough Log

*Act I, Plough Barns. Jonas Ried, plough driver.*

> Night of the 5th. The Watch told us to stable the plough teams and go home; the pass is closing. I asked who's closing it. The sergeant said the weather. Weather doesn't take orders.
>
> 6th, third hour. Felt it before I heard it. The whole slope above the gallery let go at once. Both mouths buried.
>
> Things that are wrong about that: no wind for two days. No new snow. Bitter cold and dead still. I've driven this pass for twenty-two winters, and slopes don't come down on still nights.
>
> Also: there was a flash first. White, from the top. Then the sound.
>
> Writing it down because nobody's asking.

#### CI02 · Watch Notice

*Act I, Plough Barns. Stellhorn Watch.*

> NOTICE TO THE PEOPLE OF STELLHORN
>
> The pass has been closed by an avalanche. It cannot be cleared this winter.
>
> Stay indoors. Ration oil. Light no fires near windows: heat and light stir the Hollow.
>
> The hospice above the gorge is held by an armed band, which has loosed fire-arrows at plough crews. DO NOT APPROACH.
>
> Supplies will be sent up when the weather permits.
>
> [Underneath, in charcoal:] 'When the weather permits' means never. Supplies so far: none. The weather's been lovely. J.R.

#### CI03 · School Register

*Act II, Hillside Chapel. Greta Imhof, schoolmistress.*

> Week 3, the little ones. All eleven present. Again.
>
> Tomasz: lost a mitten, found a mitten, not his. Leni: brave, bossy, will run the world one day. The twins: still won't say which is which. I've stopped asking.
>
> Rules of the chapel: no candles near the windows. No shouting. When the knocking starts we sing the counting song, quietly, all the verses.
>
> Larder: two jars of peaches, one bag of oats, one pot of mustard (nobody wants the mustard).
>
> If someone comes for us, we go out roped together, like a climbing party. They're good at that. They're good at everything I've taught them.

#### CI04 · Letter Left on a Pew

*Act II, Hillside Chapel. Pieter Vann, Stellhorn's healer.*

> To whoever reads this.
>
> I took twenty-three patients up to the hospice on the last sledge train, on the Healers' Hall's orders. People call it the Blight. The Hall calls it the grey rot, which sounds better and helps no one.
>
> Here is what we know: cold slows it. Below freezing the taken go still, like sleepers. Heat, noise and light wake them. The old hospice was built to shelter travellers from the cold, so the Hall reopened it as a cold ward, with sisters who volunteered.
>
> The Watch now calls those sisters 'an armed band'. I trained half of them. They are not armed. They are stubborn, which is worse.

#### CI05 · Lamp Signals, Bridge Hut

*Act III, Gorge Bridge. Stellhorn signal hut.*

> STELLHORN TO VALLEY. 5TH, DUSK.
>
> LAST SLEDGE TRAIN UP ARRIVED. 23 PATIENTS FOR HOSPICE COLD WARD. 6 SISTERS. 1 HEALER, RETURNING. SHUTTERS OPEN, FIRES OUT ON ORDERS. PATIENTS QUIET.
>
> VALLEY TO STELLHORN. 6TH, PAST MIDNIGHT.
>
> NO MORE SLEDGES. HOLD THE TEAMS AT STELLHORN. ROAD TO BE CLOSED BY WATCH SAPPERS AT THIRD HOUR. ACKNOWLEDGE.
>
> STELLHORN TO VALLEY. 6TH, PAST MIDNIGHT.
>
> CLOSED HOW. ACKNOWLEDGE WHAT.
>
> VALLEY TO STELLHORN.
>
> ACKNOWLEDGE.

#### CI06 · Signals Log

*Act IV, Signal Tower. Annika Falk, Watch signaller.*

> 6th, past midnight. Captain Lenz up the tower in person, with a sealed case. Sent Order Seven himself on the stone, then had me send the acknowledgement. Didn't let me see the slate.
>
> Later. Captain left for the gallery with the sappers. Told me: 'Whatever you hear tonight, Falk, you did nothing wrong.' Odd thing to say. He kept his left hand in his pocket.
>
> Third hour. Big avalanche. Felt it in my teeth.
>
> 7th. Nothing on the stone. Valley says hold position.
>
> 11th. Nothing on the stone. Talked to the stove.
>
> 15th. The stove and I have agreed not to discuss the Captain.
>
> 17th. Lights on the snow. People! Kiln heroes. Making tea.

#### CI07 · Order Seven (Unsealed)

*Act IV, Signal Tower. Captain K. Lenz, Warden of the Stellhorn Watch.*

> ORDER SEVEN, STELLHORN. FOR THE CAPTAIN'S EYES.
>
> 1. Watch sappers will bring the north slope down onto the Avalanche Gallery at the third hour of the 6th. Both mouths to be buried. The pass will stay closed until spring.
>
> 2. No more evacuation. The people are to be told the avalanche was the mountain's doing.
>
> 3. The hospice is not to be told. Its patients cannot be moved and its sisters will not leave them.
>
> 4. The valley's sickhouses are full. Lives saved below the pass: many thousands. Cost above it: under two hundred.
>
> 5. I will see this done myself.
>
> K. Lenz, Captain, Warden of the Stellhorn Watch

#### CI08 · Cold Ward Notes

*Act V, The Hospice. Sister Edda Kroll, keeper of the cold ward.*

> Cold Ward, night 12.
>
> Twenty-three sleeping. Shutters open, stoves out, everyone in two blankets and a hood, sisters included. The water jugs froze again. Nobody wakes when the jugs freeze.
>
> Rounds every hour, by shaded lamp only. No talking above a murmur. We sing to them sometimes, very low. I don't know if it helps them. It helps us.
>
> When anyone comes up the path we loose fire-arrows over their heads to turn them back. One warm, noisy plough crew could wake the whole ward. The Watch calls that firing on crews. The Watch is welcome to do a night round with me.
>
> Stores: six days. Courage: plenty. Hot water: none.

#### CI09 · Visitors' Book

*Act V, The Hospice. Stellhorn Hospice.*

> 5th, dusk. Healer P. Vann, with twenty-three patients from the last sledge train. Left by moonrise, very sad.
>
> 5th, near midnight. Captain K. Lenz, the Watch. Came alone. Asked how long the cold would hold them. Told him: as long as nobody lights a fire.
>
> [In the margin, in Sister Kroll's hand:] He was frozen through, so I lit the office stove for him. My mistake. The warmth woke Patient 14, and she caught his hand before we could settle her. He looked at the scratch for a long time. Then he said, 'Then I'll close it myself, from inside.'
>
> Left after midnight. Under 'Reason for visit' he wrote: Sorry.

#### CI10 · Note Pinned in the Gallery

*Act VI, Avalanche Gallery. K. Lenz.*

> Powder set, the third hour coming. I've sent the sappers down the valley path and told them I would follow.
>
> My hand is grey to the wrist and my voice is going. The sister says the cold slows it. Good. I'll stay in here with the cold, where I can't follow anyone.
>
> I did the sums: many thousands below, two hundred above. I would do it again, and that is the worst thing I know about myself.
>
> If someone reads this, tell Annika Falk she did nothing wrong. She sent what I gave her. That is all a signaller is for. It is not all she is.
>
> K.L.

### Epilogues

**Victory.** The Kiln's airship lifted thirty people and one cross dog off Stellhorn ridge as the sun came over the col. The sisters stayed: twenty-three sleepers can't be flown, and Edda Kroll would not leave a ward unwatched. Annika Falk carried Order Seven down the mountain inside her coat and read it aloud at the inquiry, every word, with the Captain's name left on it. The bitter cure came up the cleared pass in the thaw. Nineteen of the sleepers woke up as themselves, asked for tea, and were annoyed to find it was spring.

**Defeat.** The storm closed the window, and the tower's great lantern went out a little before the fourth hour. The Watch's report calls the Stellhorn closure an avalanche, with regrettable loss of life. When the clearing teams came up in spring they found the chapel empty, the bridge down and the hospice's shutters still open to the cold, every bed made. Order Seven was never found. Lookout's last message was a weather report, read correctly, all the way to the end.

## Green Silence

**Tamarind Ridge, spores. Boss: the dragon Cindermaw. Escape: the Company's airship at the camp's landing field.**

### Lobby card

> **Green Silence** (Tamarind Ridge). The Corvane Company's miners on Tamarind Ridge broke into a sealed hall under the mountain, and the survey camp went quiet. Now its healer speaks through the camp's stone, asking the Kiln to bring out the village and the camp before the Company's boats come back. The healer sounds very calm.
>
> **Contact:** Healer Saal, callsign CANOPY. Camp healer, sealed in at the survey camp.
>
> **Boss:** Cindermaw. An old dragon who slept under Tamarind Ridge behind the wardens' seal until the Company's blasting broke it open. The Blight sleeps in her, her brood swells in the dark round her, and the Company calls her the find of the century.

**Goal** (the briefing and the status screen): Bring the village and the camp out of Tamarind Ridge: kindle the six wardfires from the River Landing to the Mine Mouth, kill the dragon Cindermaw, then call the airship from the landing field and hold it until she lands.

### Premise

Tamarind Ridge is a jungle mining charter held by the Corvane Company. Two months ago a blasting charge
broke the old wardens' seal on a hall under the ridge, the miners lost their voices, the forest round the
mine went silent, and the survey camp stopped answering. Three nights ago a calm voice calling itself Healer
Saal, the camp's healer, asked the Kiln through the camp's speaking stone to bring out the stilt village and
the camp before "the Company's boats come back at dawn". The heroes go up the river with medicine. The voice
is helpful, measured and kind. It never asks about the villagers, it wants the wreck's log-stone and the
camp's journals brought to it, and it keeps saying that burning only spreads the spores.

### Characters

| Character | Who they are |
| --- | --- |
| **"Healer Saal"** (callsign CANOPY) | The contact, as the heroes meet them: calm, courteous, calls the heroes "friends". In fact this is **Edmund Strake**, the Company's factor, using the real healer's name from the gatehouse stone and later from downriver. The lobby card shows what the Kiln was told. |
| **Hana Saal** (SAAL) | The real camp healer. Tried to burn the dragon's brood with stolen fire oil, was caught at the fence, scratched, and locked in the cold room. She has started the bitter cure and her voice is going, so she talks in short, broken lines. |
| **Captain Esi Okoro** (OKORO) | Healers' Hall airship captain. Three weeks ago the landing fires went out under her and she came down in the trees, and the village carried her out on a door. Brisk and funny, and she wants her log-stone back. She flies the heroes out. |
| **Ruma Teral** | The village boat keeper. Kept a tally of the silence and takes the village down the river by canoe. |
| **Ivo Benn** | The blast-master whose charge broke the seal, and the first case. He read the dragon's name off the seal and thought it was a poem. |
| **Cindermaw** | The dragon the old wardens put to sleep under the ridge with the Blight in her. Where she sleeps, the rock gives up its silver; her brood swells in the dark round her. |
| **Inspector Teodor Mai** | Healers' Hall inspector who flew in unannounced and died in the wreck. |
| **Tamsin Orrin** | The Kiln's night dispatcher. Writes the errand card and tells every hero to count heads themselves. |

### The story, act by act

| Act | Site | Why the heroes are here | What happens |
| --- | --- | --- | --- |
| I · Upriver | River Landing | The heroes come in by boat with medicine for the village. | The landing manifest (GS01): silver ore and "seed" crates shipped out on the *Dunlin* with two sick crew; fencing for the hall but not for the people; fire oil refused. The Kiln's dispatch card (GS02) notes that the calm voice has never asked about the village. When the heroes ask how many villagers there are, CANOPY says "Enough." |
| II · Spore Season | Stilt Village | Sixty villagers to load into canoes and send downriver. | Spore drift comes off the ridge (weather). Okoro introduces herself. Her note (GS03) says the landing fires went out and something was dragged across the field. Ruma's tally (GS04) records the forest going silent, something breathing under the ridge, and the Company sending a fence. |
| III · The Log-Stone | Airship Wreck | Okoro's airship is in the canopy with the log-stone still in the tail. | The Dark comes up thick under the trees and chokes the lanterns (the act's darkness). The inspector's notebook (GS05): the Company's "marsh fever" is the Blight. Okoro keeps the log-stone ("That's not a mishap. That's a decision."). |
| IV · Clearance | Company Gatehouse | The camp's keys are here. | The gatehouse stone is still warm. The Green Silence memo (GS06): the field was to be closed "by all means", and the sleeper's brood is never to be burned. The stone log (GS07) shows every word to the Kiln went out from this desk under the name SAAL, speaker E.S. Okoro names him: Edmund Strake. The margin says the real Saal is alive in the cold room. |
| V · Two Voices | Survey Camp | The journals, and the healer. | **Twist.** When the wardfire lights the cold room window, the real Hana Saal breaks in on the stone: "Don't believe a calm voice. Believe a tired one." Her notes (GS08) explain the Blight sealed with the dragon, and why the Company won't wake her or burn her brood: where she sleeps, the rock turns to silver. Her pages (GS09) tell how she was caught. Strake drops the act: the heroes were hired hands who would carry his evidence out to his boats. |
| VI · Burn Season | Mine Mouth | The dragon's hall, and her brood. | Strake threatens to keep the landing field dark. Okoro says she doesn't need his say-so. Cindermaw wakes, and the Company's claim tag on the fence (GS10) carries Saal's note about her name. The heroes bring her down and burn the brood, and Okoro flies everyone out. |

### The twist

The calm voice on the speaking stone is Edmund Strake, the Company's factor, who took the camp healer's
chain and name. He called the Kiln because volunteers were cheaper than his own men: they would carry the
survey journals and the wreck's log-stone (the evidence) to the landing field for his boats, keep the camp
lit, and leave the hall alone, because he told them that burning spreads the spores. The Company put out
its own landing fires to keep a Healers' Hall inspector away, which brought the airship down. Under the
mine sleeps the dragon Cindermaw, and the Company wants her kept asleep, because where she sleeps the
Blight eats the rock and leaves the silver, and her brood is worth more alive.

### Ending

On a **victory** Okoro flies the Company's airship out with no leave and no lights, the mine mouth burns for
two days, the log-stone is heard at the inquiry, the Company loses its charter, and Saal keeps her hoarse
voice and uses it. On a **defeat** the Company's boats arrive, the brood is wetted and the sleeper logged as
Company property, the airship is blamed on its captain, and the silent forest goes in the prospectus.

### For the map

Things the story mentions, if the map can show them: crates and a manifest board at the landing; canoes and
a notched post by the village boat steps, and a hut with a red door; the airship's tail in the canopy; the
gatehouse stone desk and strongboxes; the long survey hut with a cold room window facing the wardfire; an
iron fence with a brass claim tag at the mine mouth; the speaking stone at the landing field.

### Speaking-stone script

Each event's lines play in order as subtitles. Speakers: CANOPY is the voice calling itself Healer Saal; SAAL is Hana Saal; OKORO is Captain Esi Okoro; SQUAD is the heroes.

**Intro** (at insertion; the first wardfire is marked)

- **CANOPY:** Welcome to Tamarind Ridge, friends. This is Healer Saal, at the survey camp. Thank you for coming.
- **CANOPY:** The village is upriver, the camp is up the ridge, and the Company's boats come back at dawn.
- **CANOPY:** Kindle the landing's wardfire first. And please, burn nothing else. Fire only spreads the spores.

#### Act I · Upriver (River Landing)

Objective: *Hold the River Landing while the boat unloads*

**ActStart 1** (the wardfire is kindled)

- **CANOPY:** Good. The Hollow here root in the mud by day and wake at dusk. You've woken them.
- **CANOPY:** Unload the medicine and keep the river clear. The village will want what's in those crates.

**ActClear 1** (the act is cleared; the next wardfire is marked)

- **CANOPY:** Very good. The village is next, upriver. They're frightened of strangers. Be gentle.
- **SQUAD:** Healer, how many people are in the village?
- **CANOPY:** ...Enough. Go on.

#### Act II · Spore Season (Stilt Village)

Objective: *Hold the stilt village while the canoes are loaded*

**ActStart 2** (the wardfire is kindled)

- **CANOPY:** The stilt village. Ruma Teral keeps the boats. Get the people into the canoes and down the river.
- **OKORO:** Hey! You're the Kiln lot? I'm the captain of the airship in the trees. Long story. Cover me.

**Weather** (the act's weather threat begins)

- **CANOPY:** Spore drift coming down off the ridge. It makes the Hollow restless. Stay inside the light.
- **SQUAD:** It's like green fog out there. Can't see past the circle.

**ActClear 2** (the act is cleared; the next wardfire is marked)

- **OKORO:** Canoes are away. Ruma's taking them down to the river mouth. She hates goodbyes, so she didn't.
- **OKORO:** My ship's up the ridge with her log-stone still in her. Someone put the landing fires out on me.
- **CANOPY:** A mishap. The log-stone, please. It's important.

#### Act III · The Log-Stone (Airship Wreck)

Objective: *Hold the wreck while Okoro digs out the log-stone*

**ActStart 3** (the wardfire is kindled)

- **CANOPY:** The wreck. Tragic. The log-stone belongs to the inquiry. Bring it to me and I'll see it gets there.
- **OKORO:** It belongs to me, actually. It's my ship. Was.

**PowerFail** (the Dark smothers the site's lanterns)

- **OKORO:** The Dark's come up thick under the trees. It's choking the lanterns. Hand lanterns!
- **CANOPY:** Unfortunate. The wardfire will hold, burning low. Keep working.

**ActClear 3** (the act is cleared; the next wardfire is marked)

- **OKORO:** Got it. Landing fires out and two carts across the field. That's not a mishap. That's a decision.
- **OKORO:** I'm keeping the log-stone on me. No offence, Healer.
- **CANOPY:** None taken. The gatehouse next. You'll need its keys to open the camp.

#### Act IV · Clearance (Company Gatehouse)

Objective: *Hold the Company gatehouse while the camp's keys are found*

**ActStart 4** (the wardfire is kindled)

- **CANOPY:** The gatehouse holds the camp's keys. The Company's guards left in a hurry. Mind the strongboxes.
- **OKORO:** Funny. This speaking stone's still warm. Someone's been talking on it.
- **CANOPY:** The stones do that in the damp. Keep moving, friends.

**ActClear 4** (the act is cleared; the next wardfire is marked)

- **SQUAD:** Stone log here. Every word to the Kiln went out from this desk. Speaker's mark: E.S.
- **OKORO:** E.S. Edmund Strake. The Company's factor. He signed my landing refusal.
- **CANOPY:** I'm sure there's an explanation. The camp, friends. The journals. Then we all go home.

#### Act V · Two Voices (Survey Camp)

Objective: *Hold the survey camp and find the healer*

**ActStart 5** (the wardfire is kindled)

- **CANOPY:** The camp. My study is the long hut. Copy the journals in the cold room, then bring them to the field.
- **SAAL:** Don't. Copy. Anything. For him.
- **SAAL:** This is Saal. Hana Saal. The real one. My voice is going. His isn't. Ask him why.
- **CANOPY:** Friends, the Hollow lose their minds before their voices. Ignore her.

**ActClear 5** (the act is cleared; the next wardfire is marked)

- **SAAL:** Strake wants her asleep. Where she sleeps, rock turns to silver. He'll ship her brood. And you.
- **CANOPY:** You were hired hands. Useful ones. Bring the journals to the field and you'll be paid. All of you.
- **SAAL:** Burn the brood. Kill her before she's all the way awake. Ivo would want it. So do I.
- **OKORO:** Healer's coming with us. Mine mouth first, then the landing field. I'll fly.

#### Act VI · Burn Season (Mine Mouth)

Objective: *Kill Cindermaw and burn her brood at the mine mouth*

**ActStart 6** (the wardfire is kindled)

- **CANOPY:** Listen to me. What sleeps in that hall is worth more than this ridge, this river and everyone on it.
- **CANOPY:** Burn that brood and the landing field stays dark. Nobody flies out of here on my say-so.
- **OKORO:** I don't need his say-so. I need two minutes and a flat bit. Burn it.

**BossIntro** (the boss appears)

- **SAAL:** That's Cindermaw. The wardens put her to sleep with the Blight in her. Ivo's charge woke her.
- **CANOPY:** Don't you dare. She is Company property. She is the find of the century.
- **OKORO:** Bring her down.

**BossShroud** (each time the boss shrouds itself)

- **SAAL:** She's climbing out of reach. The brood feeds her. Burst the egg sacs!

**BossDefeated** (the boss dies)

- **SAAL:** She's down. The fire's going out of her. ...Sleep properly this time.
- **CANOPY:** ...Do you have any idea what you've done?
- **OKORO:** Yeah. There's a stone at the landing field. Call me and I'll come and get you.

**EvacCalled** (the escape is called; the final surge starts)

- **OKORO:** Burners lit. No leave, no lights, no problem. Hold the field for me.
- **CANOPY:** Every Hollow on the ridge just heard that. You'll never make it.
- **OKORO:** Watch me.

**EvacArrived** (the ship arrives and waits 30 s)

- **OKORO:** Moored! Healer's aboard, the journals are aboard, the log-stone's on me.
- **OKORO:** Thirty seconds, then we're gone. Move!

#### Any time

**DarkRising** (30 s left to kindle the next wardfire)

- **CANOPY:** The Dark is closing in under the trees. You'll want the next wardfire. Quickly now.

**Stalker** (the Pale Knight appears)

- **CANOPY:** A rider in the trees behind you. The Pale Knight, your people call it. You can't kill it.
- **CANOPY:** Fascinating, really. Run. Kindle the wardfire.

**Supply** (a wayfarer's cache lands)

- **CANOPY:** Your wayfarer's cache is down. Take what you need. I'll make a note of the cost.

**FirstDowned** (the first time a hero goes down)

- **CANOPY:** One of you is down. Get them up, please. You're no use to me lying down.

**Wipe** (the run fails)

- **CANOPY:** Friends? ...Noted.
- **CANOPY:** Canopy to the Company. The hired heroes are lost. Send the boats at dawn.

### Notes

#### GS01 · River Manifest

*Act I, River Landing. Corvane river office.*

> CORVANE COMPANY, TAMARIND RIVER LANDING. MANIFEST 3-17.
>
> Outbound, coaster DUNLIN, for Harrowmouth: silver ore, 40 tons. Sample crates, sealed, 12 (marked: 'seed, keep cool'). Crew: 9. Two crew sick with fever; not to be landed here, by order of the factor.
>
> Inbound, river barge: lime, 30 sacks. Lamp oil, 40 casks. Iron fencing, 'for the hall', 600 yards. Fire oil: none (request refused, E.S.).
>
> [Clerk's note:] Why are we fencing the mine mouth and not the people? Asked twice. No answer.

#### GS02 · Kiln Dispatch Card

*Act I, River Landing. Tamsin Orrin, Kiln night dispatcher.*

> ERRAND: Tamarind Ridge. In by river; out by airship from the camp's landing field.
>
> CONTACT: 'Healer Saal', camp healer. Didn't give a first name. Called us, not the Healers' Hall. Says the Hall can't be reached.
>
> VOICE: Calm. Very calm. Knows the ground. Somehow knows our heroes' names. Hasn't asked once about the village.
>
> PEOPLE: Stilt village, sixty or so. Camp: 'a few'.
>
> FOR THE HEROES: Take the spare bandages. Take the good flasks. Trust the stone, but count heads yourselves. Come home.
>
> T.O.

#### GS03 · Captain's Note

*Act II, Stilt Village. Captain Esi Okoro.*

> If you're reading this, I'm the captain of the airship in the trees, and I'm in the hut with the red door, being fed soup against my will.
>
> Healers' Hall charter, three weeks ago. One inspector, sixty courses of the bitter cure for the camp, one captain: me. The camp's landing field told us to hold off, then went silent. Landing fires out. Something big dragged across the field. Burner oil for one go-round. I tried for the river instead. The river was not interested.
>
> Inspector Mai didn't make it. The village carried me out on a door.
>
> My ship's log-stone is still in the tail. I want it back. Somebody owes me an explanation, and a ship.

#### GS04 · Boat Keeper's Tally

*Act II, Stilt Village. Ruma Teral, boat keeper.*

> Notched into the post by the boat steps, with words burnt in under the notches:
>
> Day 1 after the big blast on the ridge: the birds over the mine go quiet.
>
> Day 4: the frogs go quiet.
>
> Day 6: the river fish come up pale and slow. We stop eating them.
>
> Day 9: miners come down the path without their voices.
>
> Day 10: we tell the Company. The Company sends a fence.
>
> Day 15: the forest round the ridge goes silent. Not night-silent. Empty-silent. Something under the ridge breathes at night, and the ground is warm.
>
> Day 40: a ship falls out of the sky into the trees. We carry the captain out on a door.
>
> Day 61: strangers on the river with lights. Good.

#### GS05 · Inspector's Notebook

*Act III, Airship Wreck. Inspector Teodor Mai, Healers' Hall.*

> The Company reports marsh fever among its night-shift miners. The signs on its own report: hoarseness, loss of voice, fear of light, rage. That is not marsh fever. That is what they have at Harrowmouth.
>
> The Company has refused three inspections, so we are flying in unannounced, with sixty courses of the cure. The cure only works before the voice goes, so every day matters.
>
> Note to self: don't let the factor talk. Make him write it down.
>
> Dusk. On approach. The landing fires just went out. There's something across the field. Captain Okoro is swearing in two languages. I trust her.

#### GS06 · Factor's Memo: Green Silence

*Act IV, Company Gatehouse. E. Strake, Factor.*

> CORVANE COMPANY, TAMARIND RIDGE. NOT FOR THE CAMP.
>
> THE GREEN SILENCE is in force.
>
> 1. All outgoing words pass through the factor. Private stones are taken.
>
> 2. In all reports the sickness is to be called marsh fever.
>
> 3. The landing field is closed. Any ship without the Company's leave is to be refused by all means: fires out, carts on the field.
>
> 4. The sleeper in the hall under the mine mouth is to be kept dark, damp and undisturbed. Her brood is not to be burned under any circumstances.
>
> 5. Staff who cannot keep this rule will be relieved and confined.
>
> What we found here pays for everything. Silence is green.
>
> E. Strake, Factor

#### GS07 · Gatehouse Stone Log

*Act IV, Company Gatehouse. Corvane gatehouse speaking stone.*

> 21st, evening. Out to the Kiln waystation. Speaker: E.S. Name used: SAAL, camp healer. Asked for: volunteers to bring people out.
>
> 21st, later. Kiln accepts. Speaker: E.S. Note: volunteers are cheaper than our own men, and they will carry the journals and the log-stone out for us.
>
> 24th, dusk. Speaker: E.S. Line for the heroes: burning spreads the spores. Tell them often.
>
> 24th, dusk. From the Company's house: boats confirmed for dawn. The brood to be lifted live. Factor to withdraw downriver and meet them.
>
> [In the margin, in another hand:] Saal's alive in the cold room. Ask him who he's pretending to be. G., gate guard, resigned.

#### GS08 · Healer's Notes

*Act V, Survey Camp. Hana Saal.*

> The Blight, as the miners call it now. It was sealed in the hall under this ridge with the dragon the old wardens put to sleep there. Light kills it, cold slows it, heat and damp make it race. In a person it takes the voice first, then the rest.
>
> In rock it does something else. Where she sleeps, it eats the stone and leaves the silver behind, cleaner than any smelter. That is why the Company will not wake her, or burn her brood. That is why the landing field went dark.
>
> Ivo Benn, blast-master, first case. He set the charge that broke the seal. He's down in the hall with her now.
>
> I'm going down tonight with what fire oil I can steal. If I don't come back, someone else has to.

#### GS09 · Pages from the Cold Room

*Act V, Survey Camp. Hana Saal.*

> [Written in a shaking hand on the back of a survey chart.]
>
> Cold room, night nine. They caught me at the fence with the fire oil. Strake took my healer's chain and my speaking stone, and said I'd be more useful quiet.
>
> I know what he's doing with my name.
>
> Something scratched me at the fence. The village sent me one course of the cure from the wrecked airship, wrapped in a banana leaf. I've started it. Early enough, maybe.
>
> My voice is going. Writing is easier.
>
> If you're the volunteers: the camp's wardfire lights up this window. I have a shard of stone sewn into my hem. When I see the fire, I'll talk. Don't believe a calm voice. Believe a tired one.

#### GS10 · Claim Tag

*Act VI, Mine Mouth. Corvane Company.*

> A brass tag, wired to the fence at the mine mouth:
>
> CORVANE COMPANY. CLAIM 114 ('THE SLEEPER'). One dragon, living, with brood. Keep dark. Keep damp. Do not wake. Do not burn.
>
> Estimated value: [scratched out, then written over in ink:] More than us.
>
> Keeper: E. Strake.
>
> Scratched into the brass underneath with something sharp:
>
> The wardens cut her name into the seal: Cindermaw. They didn't put her to sleep for her sake. Ivo Benn read the name aloud before he set the charge. He thought it was a poem. H.S.

### Epilogues

**Victory.** Captain Okoro flew the Company's airship off Tamarind Ridge with no leave and no lights, with the heroes, Hana Saal and the survey journals aboard and her own ship's log-stone buttoned inside her coat. The mine mouth burned for two days. At the inquiry they woke the log-stone and played its last minutes: a captain asking for the landing fires, three times, politely. The Company lost its charter. Edmund Strake was met at the river mouth by the inquiry's boats, still wearing Saal's healer's chain. Saal finished the cure. Her voice came back hoarse. She says it suits her, and that she has a great deal to say.

**Defeat.** The Company's boats came up the river at dawn. Their men fenced the mine mouth again, wet the brood with river water and logged the sleeper as Company property. The official report says the survey camp was lost to a landslide and the airship to her captain's error, and the log-stone was never found. Tamarind Ridge reopened under new management the next dry season. The forest round the mine is still quiet: no birds, no frogs, nothing. The Company calls that a green silence, and puts it in the prospectus.

## Bestiary (the field codex)

One entry per kind of Hollow and boss, unlocked in play. The heading gives the name players see and the
internal id the code uses. The description doubles as a gameplay hint and follows the infected table in
`docs/DESIGN.md`; the note is written by a character from one of the campaigns. The Binder is the
**Wight** here, because the name first proposed for it is on the list of borrowed names that
`tests/check_story.luau` keeps.

### Husk (Shambler)

**Threat: Low.** The commonest of the Hollow: they walk, then lurch into a jog when they smell you, and their claws hit for little. They come in numbers and close in from every side outside the light. Headshots drop them fastest; keep moving so they can't box you in.

> We had a rule in the ice house: you can be sad about who they were later. When they come up the alley there's no later, just the next one. Most of them are slow, and they don't plan, and they never stop. You might know every face on that street. I did. Aim for the head and keep your feet moving. Grieve at breakfast.
>
> *Hazel Abley, fish market ice house, Harrowmouth*

### Ghoul (Runner)

**Threat: Moderate.** Lean and crouched, it sprints straight at you and swipes fast for light damage, but goes down to a few hits. Kill it early, before it reaches the line, because a pack arriving at once breaks a squad apart.

> Some of them still run like they're late for the last sledge. You hear the snow squeak fast, then faster. Young ones, mostly. Fit people, before. They don't stop for anything, they just keep coming through you. I knocked one over with the plough board once, by accident, and felt bad about it for a week. Then another came. Don't wait for them to arrive. Strike when you hear the squeak.
>
> *Jonas Ried, plough driver, Stellhorn*

### Rotbelly (Bloater)

**Threat: Moderate.** Slow and swollen with bile, it soaks up a lot of punishment. When it dies it bursts into a pool of acid that burns for about six seconds and finishes downed heroes fast. Kill it away from the squad, and never revive anyone inside the pool.

> The ones who went into the harbour swell. The Blight loves salt water as much as it loves damp, and what builds up inside them is caustic and under pressure. When the body gives out, it bursts. Please understand that the person inside was gone long before. Don't stand near one, don't drag anyone through the puddle, and don't let it reach anyone lying hurt on the ground.
>
> *Anwen Marsh, town healer, Harrowmouth*

### Banshee (Howler)

**Threat: High.** It stops, throws its head back and shrieks: everyone close by takes damage and blurred vision, and the shriek calls more Hollow in. Bring it down fast, or keep your distance once it plants its feet.

> The voice is the first thing the Blight takes. With some of them it comes back, wrong, all at once. On the mountain you hear it across the whole valley, and then you hear the answers from every drift. The children call them the singers. I told them singers need an audience. So the grown-ups deal with the singer first, before the audience arrives.
>
> *Greta Imhof, schoolmistress, Stellhorn*

### Wretch (Spitter)

**Threat: High.** It crouches at range and spits bile that bursts into a choking cloud, and the cloud keeps hurting anyone standing in it. An herb mask keeps the fumes out while its herbs last; otherwise get out of the cloud and break line of sight before you strike back.

> In the village we know these by the cough before the spit. They sit low in the reeds with their throats swollen like frogs, and they spit the green breath at anything warm. My grandmother said never fight a smell. Get out of the cloud, go round, come back from where it isn't looking. Or wear the strangers' herb masks. The masks are very ugly, but they work.
>
> *Ruma Teral, boat keeper, Tamarind Ridge*

### Wight (Binder)

**Threat: High.** Half shadow and wrapped in chains, it roots itself and lashes a chain onto a hero, dragging them to a crawl; if they aren't freed within four seconds they are flung for 40 damage. Strike the Wight itself to snap the chain, and bandage the bleeding its claws leave.

> We had a patient who would not let go of her daughter's hand, even asleep. When the Blight takes the person, some of that grip stays. These ones hold on. Their chains are the Dark itself, gone cold and heavy. If one gets you, don't pull against it. Shout. Your friends must strike the one holding, not the chain. And then, please, let someone bandage you.
>
> *Sister Edda Kroll, Stellhorn Hospice*

### Ravager (Ripper)

**Threat: Severe.** It hunts heads: after a red flash it winds up and lunges on bone claws, and the hit lands on the head hard enough to crack it. Its claws make you bleed. Strike it during the wind-up to cancel the lunge, and wear a helm if you can buy one.

> The salthouse had a gutting table. The fastest hands on it were the first to go quiet, and they came back fast. They look for your face. Always your face. There's a moment before they jump, a sort of red flinch, like they've just remembered something. That's your moment, not theirs. Strike then. If you miss, duck. If you don't duck, the helm was a good idea.
>
> *Peg Rook, salthouse healer, Harrowmouth*

### Troll (Brute)

**Threat: Severe.** Huge, slow and stone-skinned, it glows through a 3.5-second wind-up and then slams the ground, dazing everyone in reach: no jumping or reloading for 3 seconds. Get behind cover or out of reach while it glows; heavy staggers can break the wind-up, and it needs ten seconds before it can slam again.

> I've flown through crosswinds that hit softer than these things. They're the ones the Blight has turned to stone and gristle, with shoulders like a hay cart. When they start to glow, that's your boarding call: leave. Don't be brave in the circle, be somewhere else. Then turn round and give it everything while it gets its breath back. Ten seconds. I've trimmed a whole airship in ten seconds.
>
> *Captain Esi Okoro, airship captain, Tamarind Ridge*

### Soulleech (Leech)

**Threat: Extreme.** It only appears on Veteran and Nightmare. Its glowing tendrils link the Hollow around it, giving them 80% damage resistance while the link holds. Kill it first, and parry its grab.

> The Blight behaves like one creature spread over many bodies, and the Soulleech is where that shows. Its tendrils reach the Hollow around it, and they stop flinching, stop slowing, stop caring. I don't fully understand how. I do understand the remedy: find the one with the glowing threads on its back and kill it before anything else. If it reaches for you, block at the last moment. It hates that.
>
> *Hana Saal, healer, Tamarind survey camp*

### The Pale Knight (Stalker)

**Threat: Extreme.** It comes for a squad that leaves the next wardfire dark after the Dark has risen. It cannot be killed: damage only staggers it. Kindle the next wardfire to burn it away.

> Every hero learns one rule from me before they learn the stone-calls: don't be late to the next light. What comes for the late ones, we call the Pale Knight. Tall, slow, patient, armour like frost and nobody inside. Firelight hurts it, and nothing else does. I've had heroes empty everything they carry into it and watch it stand up again. So don't fight it. Kindle the wardfire. Then come home and tell me all about it.
>
> *Tamsin Orrin, Kiln night dispatcher*

### The Drowned Queen (Matriarch)

**Threat: Catastrophic.** The Low Tide boss, chained at the Ferry Slip: she spews brine in a cone, lobs sacs that home in on you, stomps out a shockwave you must jump, and raises water spouts and chain snares under your feet. Every 20% of her health she pulls the Dark round herself and three sacs grow round the slip. Burst them, or clear the wave that comes with them, to break the shroud.

> Maud Kerrow ran the Harrowmouth ferry for thirty years and never once let me steer. When the Blight caught her, she chained herself at the slip so she couldn't follow anyone up into town. The tide did the rest: three weeks of salt and dark. The Hollow gathered round her like gulls round a trawler. If you meet her, she isn't Maud. Maud's on the tally board. Be quick about it.
>
> *Amos Kerrow, master of the Patience*

### The Frost Giant (Warden)

**Threat: Catastrophic.** The Cold Iron boss, awake in the Avalanche Gallery: it breathes a cone of freezing mist, hurls ice that homes in on you, stomps out a shockwave you must jump, and bursts frost vents and frozen snares from the ground. Every 20% of its health it freezes over and three ice growths rise round the gallery. Destroy them, or clear the wave that comes with them, to crack it open.

> Captain Konrad Lenz taught me to read a weather glass and never to send a message I didn't understand. He broke his own rule with Order Seven, so I keep it for both of us. The cold should have put him to sleep. Instead the Blight in his chest burned, and the ice grew round it, and so did he. If you see the two lights in his chest, don't stand in front of him. He'd tell you that too.
>
> *Annika Falk, Stellhorn Watch*

### Cindermaw (Dragon)

**Threat: Catastrophic.** The Green Silence boss, the dragon under the Mine Mouth: she circles the wardfire, sweeps fire in a cone, rains fireballs that home in on you, lands with a shockwave you must jump, and lashes her tail on the ground. Every 20% of her health she climbs out of reach while three egg sacs of her brood swell round the mine mouth. Destroy them, or clear the wave that comes with them, to bring her back down.

> Claim 114 is not a monster. She is a resource with a containment problem. Where she sleeps, poor rock gives up its silver at a fraction of the cost of smelting. The deaths are regrettable and, frankly, a matter of procedure. If you encounter her, do not wake her, do not burn the brood, and do not listen to the camp healer. Report her condition to me. You will be compensated.
>
> *Edmund Strake, Corvane Company factor*

## Writing rules

For anyone adding lines, notes or campaigns.

- Speaking-stone lines are subtitles: under 110 characters each (aim for under 100), 1-4 lines per event.
  The game shows each for about 3 s plus 0.06 s per character. Speaker is the contact's callsign, `SQUAD`,
  or a character's surname in capitals. Repeating events (the Dark rising, the Pale Knight, the cache, the
  act's darkness, the shroud, the first hero down) must read well at any act and more than once.
- Notes are found objects (ledger pages, logs, letters, held messages, tags), 60-150 words each, in their
  author's voice. Each one reveals something new.
- Codex notes are 40-90 words; descriptions are two or three plain sentences about what the Hollow does in
  play.
- Weathered heroic fantasy: grounded, human, with small moments of warmth and dark humour. The Hollow were
  people and creatures once: describe them with dread, not gore. No horror for its own sake, nothing
  childish, no torture, nothing sexual, no slurs, nothing aimed at real groups, no real brands, places or
  people. Suitable for a 13+ audience. The words players see follow `docs/FANTASY.md`.
- Plain ASCII text in the data files.
- Original names only. Nothing from Blackout: Revival (its modes, maps, factions, enemies or items) or
  from Left 4 Dead and other games. `tests/check_story.luau` keeps a list of names to stay clear of.
