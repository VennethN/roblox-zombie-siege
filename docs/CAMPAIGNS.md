# Campaigns: the stories of the three nights

Each campaign tells its own story in one night of six acts (see `docs/DESIGN.md`). The story reaches the
squad four ways: the **radio** (subtitles from the campaign's contact, with an occasional short line from
the squad), ten **notes** found at the act sites, the **field codex** of the infected, and an **epilogue**
on the results screen. The data lives in `src/shared/Story/` (`LowTide.luau`, `ColdIron.luau`,
`GreenSilence.luau`, `Codex.luau`, in the format of `docs/CODE_CONTRACT.md`). This file is the readable
version. The radio script, notes, epilogues and codex below are copied from the data, and
`lune run tests/check_story.luau` checks that they still match.

A squad that only listens to the radio gets a complete story. A squad that collects all ten notes learns
the rest: who caused it, what they knew, and what the person at the end of the night chose.

## The world

**The Hush.** The sickness is a mould. It was first found three hundred and forty metres under Tamarind
Ridge, when a mining company's blasting charge (number 114, hence the lab name *Isolate TR-114*) broke
into a sealed cave. The Health Service calls the disease grey mould encephalitis. Everyone else calls it
the Hush, because the voice goes first.

- **How it spreads.** Spores breathed in near the sick (thickest at night, in damp places and in the
  dark), and bites and scratches.
- **How it goes.** Fever and a cough; light starts to hurt; the voice goes hoarse, then to a whisper,
  then to nothing. After the voice, the person goes. What is left shuns strong light, feels no pain, does
  not speak and comes for warmth, breath and noise, mostly at night. In late stages the mould grows
  through the body, and the different kinds in the codex appear.
- **Weather.** Cold slows it: below freezing the sick go still, like sleepers, and heat, light and noise
  wake them (Cold Iron). Damp and rain make them restless and heavy with spores; those who go into salt
  water swell (Low Tide). Heat and humidity make it race and root into the ground (Green Silence).
- **Treatment.** A hard course of antifungal drugs works, but only if it starts before the voice goes.
  After that there is nobody left to treat.

**The dark and the beacons.** After nightfall the sick breathe the spores out, and they lie low wherever
strong light doesn't reach. The beacons are lamp masts with floodlights and germicidal tubes. Inside their
circle the air is clean and the sick are half blind. Outside it you choke, and they find you. When a
beacon's charge runs down, the dark comes back in: "the dark is rising".

**The Late Man.** Crews' name for the Stalker: a gaunt, tall host wrapped in rags that has lived in the
dark so long that nothing but the lamps can hurt it. It comes for crews who are late to the next light.

**The Kiln.** An old brickworks turned safehouse (the lobby). Its volunteers run night crews into the
quarantine zones to bring people out, guided each time by whoever is on the radio inside. Tamsin Orrin
dispatches them. The crews are the players.

**The Cordon.** The soldiers who seal the zones. They mean to stop the Hush spreading, and some of their
officers will do terrible arithmetic to manage it.

**Corvane Minerals.** The company that holds the Tamarind Ridge concession. Its site chief kept the
outbreak quiet under a protocol called Green Silence, because TR-114 does something valuable to ore.

**How the nights connect.** Each campaign stands alone, but they are one outbreak. Corvane shipped ore
and "agricultural" sample crates out of the Tamarind river on the coaster *Dunlin* with two sick crewmen
aboard (Green Silence, note GS01). Harrowmouth's harbourmaster took money to let the *Dunlin* tie up at
low tide without papers (Low Tide, LT01 and LT07). The Health Service, seeing the same symptoms at
Harrowmouth, flew an inspector to Tamarind Ridge, and his plane was refused the runway (GS05). Inland,
the Health Service sent its early patients up to the cold of Stellhorn's old sanatorium (Cold Iron, CI04).

| Campaign | Contact (callsign) | What the squad is told | What the squad learns | Boss |
| --- | --- | --- | --- | --- |
| Low Tide | Amos Kerrow (PATIENCE) | Get thirty-eight people from the fish market to the ferry before the Cordon closes the lower town at high water. | The Cordon will flood the town; the thing chained at the ferry slip is Amos's wife, Maud, who chained herself there. | The Matriarch |
| Cold Iron | Cpl. Annika Falk (LOOKOUT) | Bring the families from the chapel to the ridge; restart the mast so the chopper can find them; avoid the armed group at the Sanatorium. | The avalanche was the Cordon's own, on Major Lenz's order; the "armed group" are nurses keeping 23 patients asleep; Lenz walled himself in. | The Warden |
| Green Silence | "Dr. Saal" (CANOPY) | Get the village and camp out, and carry the camp's drives and the crash recorder to the helipad. Don't burn anything. | The calm voice is Corvane's site chief using the doctor's name; the company downed the plane; the real doctor asks you to burn the Bloom. | The Bloom |

## Low Tide

**Harrowmouth docks, rain. Boss: the Matriarch. Evac: the launch *Patience* at the end of the pier.**

### Lobby card

> **Low Tide** (Harrowmouth). Harrowmouth's lower town has been walled off for three weeks, and at dawn's high water the Cordon means to close it for good. Thirty-eight people are still hiding in the fish market. Go in at low tide, get them to the ferry slip, and get out before the sea does.
>
> **Contact:** Amos Kerrow, callsign PATIENCE. Retired harbour pilot, skipper of the launch Patience.
>
> **Boss:** The Matriarch. A vast, brine-swollen host crusted with barnacles and wrapped in rusted anchor chain, chained at the ferry slip since the first week. The sick gather round her like gulls round a trawler.

### Premise

Harrowmouth is a fishing town on a tidal estuary. Three weeks ago the Hush broke out at the cannery and the
Cordon walled off the lower town. Thirty-eight people, six of them children, are still hiding in the ice
house of the fish market. The Kiln's crew goes in at midnight low water. At dawn's high water the Cordon
will close the lower town for good, which turns out to mean opening the sea wall sluices and drowning it.
The crew's guide is Amos Kerrow, an old harbour pilot circling the harbour in his launch, who has been
hoping all night that his wife is waiting on her ferry.

### Characters

| Character | Who they are |
| --- | --- |
| **Amos Kerrow** (callsign PATIENCE) | The contact. A retired harbour pilot in his seventies, skipper of the launch *Patience* ("Maud named her. Said I had none."). Dry, warm, talks in tides, calls the crew "my lot". He is the evac. |
| **Maud Kerrow** | Amos's wife, the town's ferry master for thirty years. In the first week she carried 412 people, nine dogs and one rude parrot across the estuary. She went down to the slip on the 8th to ready the ferry and never came back. The Matriarch. |
| **Hazel Abley** | Leads the survivors in the ice house. Practical, unsentimental ("Grieve at breakfast"). |
| **Bethan**, age 7 | In the ice house. Her mum went over on the second-to-last crossing; she is waiting for the next one. |
| **Wendel Fenn** | The harbourmaster. Took nine thousand in cash to let the coaster *Dunlin* tie up at low water with no lights and no papers. |
| **Peg Rook** | Cannery first-aider who nursed the *Dunlin*'s two sick deckhands. |
| **Dr. Anwen Marsh** | The town doctor. Her notes explain the Hush. |
| **Del Pruett** | Crane driver, stranded in his cab. Watched Maud chain herself to the slip. |
| **J. Pellow** | Customs officer who kept the quarantine register. |
| **Lt. R. Strand** | Cordon officer on the sea wall. Signed Operation Scour. |

### The story, act by act

| Act | Site | Why the squad is here | What happens |
| --- | --- | --- | --- |
| I · Dead Low Water | Customs House | The Cordon's old checkpoint, where the crew comes through the wall. The quarantine register in the back office says who is still inside, and where. | The register counts thirty-eight people in the fish market ice house. The harbour ledger (LT01) shows a coaster from the Tamarind river slipping in at low water, off the books. The register's last page (LT02) notes that Maud went down to the slip on the 8th and didn't come back. |
| II · Spring Tide | Cannery | The *Patience* needs fuel to carry that many people, and the only fuel left is in the cannery's bunker. The cannery is also where it started. | The spring tide rises (weather: the flood plane lifts). The first-aid log (LT03) traces the outbreak to the *Dunlin*'s two sick deckhands and shows Maud bringing them soup. Dr. Marsh's notes (LT04) explain the Hush. Amos hears the Cordon say "Scour" and doesn't like it. |
| III · The Ice House | Fish Market | The survivors. | The market lamps die with the cannery's power (power failure). Hazel says Maud went to the slip in the first week to get the ferry ready. Amos decides she must be on the ferry, "sulking that I'm late". Bethan's drawing (LT05). |
| IV · Gantry | Crane Yard | The slip road is under water. The crane gantry is the only dry way to the slip. | The survivors cross. The squad finds the crane driver's log (LT06): Maud on the slip on the 8th, dragging the anchor chain. Amos won't hear it ("Later"). Fenn's unsent confession (LT07). The Cordon has moved Scour forward: they will open the sluice an hour early and flood the lower town with everyone in it. |
| V · Scour | Sea Wall Sluice | Jam the sluice gear so the streets stay dry until the boats are away. | **Twist.** The Scour order (LT08) says the crews were not to be told, and that the Cordon has been logging "the large host chained" at the slip. In the sluice post the squad finds Maud's call to Amos from the night of the 8th, held by Cordon call monitoring and never put through (LT09). Amos understands: she has been at the slip the whole time. |
| VI · Slack Water | Ferry Slip | The only place a boat can take people off. The Matriarch is chained there. | The Matriarch is Maud, made huge by three weeks of salt water and the Hush, wrapped in the ferry's spare anchor chain. Amos asks the crew to do it properly. The ferry tally board (LT10) shows what she did and where she left the keys. Hazel takes Maud's ferry across with the survivors (crossing 32) while Amos brings the *Patience* in for the crew. |

### The twist

The thing chained at the ferry slip is Maud Kerrow. When one of the sick caught her hand on the slip,
she called Amos (the Cordon held the call), dragged the ferry's spare anchor chain down the ramp, shackled
herself to the bollard so she couldn't follow anyone into town, and left the ferry fuelled with its keys
under the bell. Three weeks of tide made her the Matriarch, and the sick gathered round her. Underneath it
all: the Hush reached Harrowmouth because the harbourmaster sold one low water to a ship four ports had
turned away. And the Cordon's "closing" of the lower town is a flood, brought forward an hour without
telling the crews.

### Ending

On a **victory** the ferry makes its thirty-second crossing with Bethan aboard, the lower town floods
empty, and the register (with Fenn's night entries) goes to the inquiry, which traces the *Dunlin* back to
Corvane's wharf. On a **defeat** the town drowns with the ice house shut, the register is lost and the
inquiry calls it an act of the sea. Amos waits either way.

### For the map

Things the story mentions, if the map can show them: the quarantine register in the Customs House back
office; the cannery's chained cold store with "sorry" chalked on the door; the fish market's ice house
door; crane four's cab above the yard; the sluice gatehouse on the sea wall; at the slip, the ferry moored
with a bell, the ferry shelter with the tally board, a bollard and a heavy chain running into the water.

### Radio script

Each event's lines play in order as subtitles. Speakers: PATIENCE is Amos Kerrow; SQUAD is the crew.

**Intro** (at insertion; the first beacon is marked)

- **PATIENCE:** Evening, my lot. Amos Kerrow, on the launch Patience. Maud named her. Said I had none.
- **PATIENCE:** Low water's at midnight, high water at dawn. At high water the Cordon closes the lower town for good.
- **PATIENCE:** Thirty-odd souls are still in there. Customs House first. The quarantine register says who and where.
- **SQUAD:** Copy, Patience. Moving.

#### Act I · Dead Low Water (Customs House)

Objective: *Hold the Customs House and find the quarantine register*

**ActStart 1** (the beacon lights)

- **PATIENCE:** That's a light. The sick hate it, but they'll come for you anyway. They always come for the warm.
- **PATIENCE:** Register's in the back office. Keep them off you while you find it.

**ActClear 1** (the act is cleared; the next beacon is marked)

- **PATIENCE:** Read me the last page. ...Thirty-eight at the fish market ice house. That matches my count.
- **PATIENCE:** The Patience needs fuel to carry that many. The cannery has a bunker. Go.

#### Act II · Spring Tide (Cannery)

Objective: *Hold the cannery while the Patience's fuel drums fill*

**ActStart 2** (the beacon lights)

- **PATIENCE:** This is where it started, the cannery. Don't touch anything you don't have to.
- **PATIENCE:** Fuel bunker's under the canning floor. Get the hose on it and mind the doors.

**Weather** (the act's weather threat begins)

- **PATIENCE:** Spring tide's making, faster than the tables said. Water'll be round your ankles soon.
- **PATIENCE:** Rain's got them lively. Stay up on the dry in the circle, and let them come to you.

**ActClear 2** (the act is cleared; the next beacon is marked)

- **PATIENCE:** Fuel's aboard. She'll make it out and back, which is more than I can say for my knees.
- **PATIENCE:** Cordon channel keeps saying 'Scour'. I don't like a plan that sounds like housework.
- **PATIENCE:** Fish market next. Thirty-eight people and a lot of ice.

#### Act III · The Ice House (Fish Market)

Objective: *Hold the fish market while the survivors get ready to move*

**ActStart 3** (the beacon lights)

- **PATIENCE:** Ice house is at the back of the hall. Hazel Abley's in charge in there. Knock twice, then once.
- **SQUAD:** Hazel says they're packing. Slowly.
- **PATIENCE:** Tell her Maud's ferry is waiting. That'll shift them.

**PowerFail** (the site's lamps die)

- **PATIENCE:** The market lamps were on the cannery line, and the cannery's flooding. There they go.
- **PATIENCE:** Torches on. Count your shots. The ice house door stays shut till I say.

**ActClear 3** (the act is cleared; the next beacon is marked)

- **PATIENCE:** Hazel says Maud went down to the slip the first week to ready the ferry. Never came back up.
- **PATIENCE:** Then she'll be on the ferry, won't she. Sulking that I'm late.
- **PATIENCE:** Slip road's under water. Crane yard: there's a gantry you can walk them over.

#### Act IV · Gantry (Crane Yard)

Objective: *Hold the crane yard while the survivors cross the gantry*

**ActStart 4** (the beacon lights)

- **PATIENCE:** The gantry runs from the yard over the flooded road to the slip. Hold the yard while they cross.
- **PATIENCE:** Mind the shadows between the boxes. The big ones like the boxes.

**ActClear 4** (the act is cleared; the next beacon is marked)

- **SQUAD:** Amos, there's a crane log up here. The night of the eighth. It mentions Maud.
- **PATIENCE:** Later. Tell me later. The Cordon's moved Scour up an hour. They'll open the sluice and flood the lot.
- **PATIENCE:** If that gate opens, the slip goes under with everyone on it. Sea wall. Now.

#### Act V · Scour (Sea Wall Sluice)

Objective: *Jam the sea wall sluice before the Cordon opens it*

**ActStart 5** (the beacon lights)

- **PATIENCE:** Sluice gear's in the gatehouse on the wall. Wedge it, chain it, pour sand in it. I don't care how.
- **PATIENCE:** Every minute you hold that gate shut is a minute of dry street for Hazel's lot.

**ActClear 5** (the act is cleared; the next beacon is marked)

- **SQUAD:** Gate's jammed. Amos, there's a call transcript here, held by the Cordon. It's from Maud. To you.
- **PATIENCE:** ...Don't read it. I can guess the words. She always said the chain was the hard part.
- **PATIENCE:** She's at the slip. She's been at the slip the whole time, keeping the ferry for us.
- **PATIENCE:** The slip's the way out. Whatever's waiting there, she'd want it done properly.

#### Act VI · Slack Water (Ferry Slip)

Objective: *Bring down the Matriarch and clear the slip for the Patience*

**ActStart 6** (the beacon lights)

- **PATIENCE:** Slack water. The sea's holding its breath, and so am I.
- **PATIENCE:** Light the slip. I'm bringing the Patience round the pier head.

**BossIntro** (the boss appears)

- **PATIENCE:** That's our anchor chain. The ferry's spare. Twice round and through the bollard, like she said.
- **PATIENCE:** Maud. Oh, love.
- **PATIENCE:** She asked for this. Do it properly, my lot. Don't let her suffer it.

**BossShroud** (each time the boss shrouds itself)

- **PATIENCE:** She's pulled the dark round herself like a shawl. Find those sacs and burst them.

**BossDefeated** (the boss dies)

- **PATIENCE:** ...She's down.
- **PATIENCE:** Thank you. Go easy now, Maud. Hazel's got your ferry.
- **PATIENCE:** There's a radio on the pier head. Call me in.

**EvacCalled** (the evac is called; the final surge starts)

- **PATIENCE:** Coming round the pier head. Every sick thing in Harrowmouth just heard my engine.
- **PATIENCE:** Hold the end of the pier. Two minutes, give or take the tide.

**EvacArrived** (the evac arrives and waits 30 s)

- **PATIENCE:** Alongside! Hazel's got Maud's ferry off the slip. Hear that bell? That's crossing thirty-two.
- **PATIENCE:** Ropes off in thirty seconds. Get aboard, you're the last.

#### Any time

**DarkRising** (30 s left to power the next beacon)

- **PATIENCE:** Dark's coming up off the water. Half a minute, my lot. Get to the next light.

**Stalker** (the Stalker appears)

- **PATIENCE:** Tall one on the quay behind you. That's the Late Man. Don't stand and fight it.
- **PATIENCE:** Bullets only slow him. Light the beacon and he'll go back where he came from.

**Supply** (a supply cache lands)

- **PATIENCE:** The Kiln's dropped you a crate. Shop quick. The tide doesn't stop for shopping.

**FirstDowned** (the first time a player goes down)

- **PATIENCE:** Someone's down. Get them up, that water's no place to lie.

**Wipe** (the run fails)

- **PATIENCE:** Crew? ...Crew, answer me.
- **PATIENCE:** Tide's still coming. I'll wait at the pier end as long as the water lets me.

### Notes

#### LT01 · Harbour Ledger, Page 112

*Act I, Customs House. Harbourmaster W. Fenn.*

> 3rd, 02:40, low water. Coaster DUNLIN, out of the Tamarind river with ore in bags and 'ballast'. Berthed at the cannery wharf. No pilot, no lights, at her master's request. No health papers.
>
> Two crew sick ('fever, sore eyes, lost their voices'), to be put ashore to rest.
>
> Harbour dues owed: 1,200. Harbour dues paid: 9,000, cash.
>
> 4th, 05:10. DUNLIN sailed on the ebb. The cannery to sign for the two men.
>
> (In the margin, in a different pen: 'Never here. W.F.')

#### LT02 · Quarantine Register, Last Page

*Act I, Customs House. Customs Officer J. Pellow.*

> Lower town, persons remaining as of the 21st. Counted by lamp from the roof; nobody went close.
>
> Fish market ice house: 38, six of them children. Hazel Abley in charge. Food for nine days if they're careful. They won't be.
>
> Cannery cold store: none living. Doors chained. Do not open.
>
> Ferry: Maud Kerrow went down to the slip on the 8th to ready the ferry for one more crossing. Didn't come back through. The ferry's still moored. Lights seen on her some nights.
>
> Me: going over the wall tonight. If you're reading this here, I didn't make it either. Sorry, Maud. You'd have counted better.

#### LT03 · First-Aid Room Log

*Act II, Cannery. Peg Rook, cannery first-aider.*

> 4th, 03:30. Two lads off the Dunlin carried in. Fever, eyes streaming, wouldn't have the lamp on. Neither could speak above a whisper. Foreman says the harbourmaster says it's a ship's cold. Gave them blankets and tea.
>
> 4th, 11:00. Maud Kerrow brought them soup on her break. Said she'd seen ship's colds and this wasn't one.
>
> 5th. Both lads quiet. Not sleeping-quiet. Watching-quiet. Moved them to the cold store; the cold calms them.
>
> 6th. Three of the night shift hoarse. Me too, a bit.
>
> 7th. Cold store chained by order. I've chalked 'sorry' on the door, for whoever has to open it.

#### LT04 · Doctor's Notes

*Act II, Cannery. Dr. Anwen Marsh.*

> For whoever comes after me. People call it the Hush, because the voice goes first. The order: fever and a cough. Light starts to hurt. Hoarse, then whispering, then nothing. After the voice, the person goes. What's left shuns strong light, feels no pain, and comes for warmth, breath and noise.
>
> It's a mould, and it loves damp. The ones who went into the harbour swell up and burst. Don't be near when they do.
>
> After dark the sick breathe it out and it lies low wherever the light doesn't reach. The Kiln's lamps break it up. Stay in the light.
>
> Treatment works only before the voice goes. Remember that. Before the voice goes.

#### LT05 · Drawing on a Price List

*Act III, Fish Market. Bethan, age 7.*

> [Crayon on the back of a fish price list. A blue boat with a big lady at the front in a captain's hat, arms spread wide. Lots of small people in the boat, all smiling. Big wavy water. A yellow sun with a face, though it's night everywhere else on the page.]
>
> In wobbly capitals: MRS KERROW TAKES EVRYBODY OVER THE WATER. SHE SAYS DONT LOOK DOWN LOOK AT THE LIGHT.
>
> [On the back, in an adult's hand:] Bethan's mum went over on the second-to-last crossing, and Maud promised Bethan the next one. There wasn't a next one. Bethan still asks. We tell her the ferry's being got ready. H.A.

#### LT06 · Crane Four Cab Log

*Act IV, Crane Yard. Del Pruett, crane driver.*

> 8th, night. Stuck up in the cab since the yard went bad. Good view, bad company.
>
> 23:20. Someone on the ferry slip with a lamp. Maud Kerrow. I'd know that coat anywhere. She's got the ferry's spare anchor chain off the pile, the big one, and she's dragging it down the ramp on her own. Takes her ages.
>
> 23:50. She's sat at the bottom of the slip by the bollard with the chain round her twice. She's done the shackle herself.
>
> She looked up at the cab once and waved me off, like she knew I was up here.
>
> Her lamp's out now. The tide's coming in round her. I didn't go down. I'll never forgive myself. I didn't go down.

#### LT07 · Unsent Letter

*Act IV, Crane Yard. Wendel Fenn, harbourmaster.*

> To the inquiry.
>
> They'll say the cannery let it in. It was me. Four ports had turned the Dunlin away, and her master offered me more than a year's pay to let her tie up for one low water. No lights, no papers. Two sick deckhands, he said. A ship's cold.
>
> I told myself the sea sees everything and forgives most of it.
>
> I'm in the crane yard mess room. The quiet ones are on the stairs. I can't speak above a whisper now, so I'm writing instead.
>
> The Dunlin came from the company's ore wharf on the Tamarind river. Ask them what else she carried. Ask them why she was turned away four times. And don't let anyone call this an act of the sea.

#### LT08 · Cordon Order: Operation Scour

*Act V, Sea Wall Sluice. Lt. R. Strand, Sea Wall Post.*

> OPERATION SCOUR. RESTRICTED.
>
> 1. At high water on the 29th the sea wall sluices will be opened. The lower town will flood to a depth of two and a half metres for one full tide. Salt and cold will end the outbreak below the wall.
>
> 2. Revised: opening brought forward to 04:10, to meet the top of the spring tide.
>
> 3. Volunteer crews are not to be told the revised time. Their operation is unofficial and their safety is not our responsibility.
>
> 4. The ferry slip is to be watched. Sightings of the large host chained there are to be logged, not engaged.
>
> Lt. R. Strand, Sea Wall Post

#### LT09 · Call Transcript (Held)

*Act V, Sea Wall Sluice. Maud Kerrow.*

> CORDON CALL MONITORING. Outgoing call from the lower town, 8th, 23:05. Status: HELD. Not connected.
>
> 'Amos, it's me. Don't talk, just listen, the battery's going. One of the quiet ones caught my hand on the slip. It's nothing much. It's enough.
>
> I'm not coming back up. I won't have you or anyone nursing me in a cold store. I've got the spare chain and the big shackle, and you know I tie a better knot than you.
>
> Get Hazel's lot over the water. Use the ferry; she's fuelled. Don't come looking for me, you daft old man. Put the kettle on. Love you.'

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
> Ferry's ready. Fuel's full. Keys under the bell.
>
> Whoever's reading this: you'll need the bell rope to get her off the slip. Take everyone. Don't look down. Look at the light.
>
> M.K.

### Epilogues

**Victory.** The Patience cleared the pier head six minutes before the Cordon opened the sluice, and Hazel Abley took thirty-eight people across the estuary on Maud's ferry, ringing the bell the whole way over. At sunrise the lower town went under, empty. Amos Kerrow gave the quarantine register to the inquiry with Harbourmaster Fenn's night entries marked in pencil, and the Dunlin was traced back to a company ore wharf on the Tamarind river. A week later, at slack water, Amos took the Patience over the drowned slip and sat there a while with the engine off. The tally board in the ferry shelter says thirty-two crossings now. Bethan's drawing is pinned above his wheel.

**Defeat.** The Kiln lost the crew's signal somewhere in the lower town. Amos Kerrow held the Patience off the pier head until the water reached her rail, then turned her for open sea alone. At sunrise the Cordon opened the sluice, and Harrowmouth's lower town went under before the ice house doors could open. The quarantine register went down with the Customs House, and the inquiry called the outbreak an act of the sea. Under the ferry slip, the chain still holds.

## Cold Iron

**Stellhorn Pass, snow. Boss: the Warden. Evac: the Kiln's chopper on the ridge.**

### Lobby card

> **Cold Iron** (Stellhorn Pass). Eleven days ago an avalanche closed Stellhorn Pass, and the Cordon wrote off everyone behind it. One army signaller is still on the mast, and the town's last families are freezing in the chapel. Bring them over the gorge and up to the ridge, past a sanatorium nobody is supposed to go near.
>
> **Contact:** Corporal Annika Falk, callsign LOOKOUT. Cordon signaller, alone at the Signal Mast for eleven days.
>
> **Boss:** The Warden. A towering host in a frost-crusted greatcoat and armour plates, two coals of heat burning in its chest. It walks the Avalanche Gallery and never sleeps, and where it passes, the sleepers wake.

### Premise

Stellhorn is a rail town high on a mountain pass, with a ski school, a plough depot and an old sanatorium
above the gorge. Eleven days ago an avalanche buried both ends of the Avalanche Gallery, the snow shed
that carries the only line out, and the Cordon wrote off everyone behind it. The last families are
sheltering in the hillside chapel, kept alive by its cold. The Kiln's chopper can only reach the ridge
in the weather window at first light, and only if the Signal Mast is transmitting to guide it in. The
crew's guide is Corporal Annika Falk, a young Cordon signaller left alone at the mast, who believes the
avalanche was the weather and that the Sanatorium is held by an armed group.

### Characters

| Character | Who they are |
| --- | --- |
| **Cpl. Annika Falk** (callsign LOOKOUT) | The contact. About twenty, a Cordon signaller alone at the Signal Mast for eleven days. Chatty from loneliness, fond of procedure, braver than she thinks. Talks to her stove. |
| **Major Konrad Lenz** | Falk's commanding officer, the Cordon's Warden of Stellhorn. He wrote Order Seven, went into the gallery to see it done, and never came out. The Warden. |
| **Senior Nurse Edda Kroll** (KROLL on the radio) | Runs the Sanatorium's cold ward: twenty-three patients kept asleep at minus four. Fires flares over intruders' heads to keep the ward quiet. |
| **Greta Imhof** | Ski instructor sheltering eleven children in the chapel. Has them sing the counting song when the knocking starts. |
| **Jonas Ried** | Plough driver of twenty-two winters, who knows slopes don't come down on still nights. |
| **Dr. Pieter Vann** | Stellhorn's doctor. Brought the patients up on the last train and trained half the nurses. |

### The story, act by act

| Act | Site | Why the squad is here | What happens |
| --- | --- | --- | --- |
| I · Cold Start | Plough Depot | The chopper drops the crew below the cloud. Falk's mast generator needs diesel, and the only diesel is in the ploughs. | They siphon fuel onto a sledge. Jonas's plough log (CI01): the slope fell on a windless night, after a white flash. The Cordon notice (CI02): "natural avalanche", "armed group" at the Sanatorium, supply drops "when the weather permits" (none have come). |
| II · Whiteout | Hillside Chapel | Thirty townsfolk, eleven of them children, are sheltering in the cold stone chapel. | A whiteout comes down the col (weather). Greta ropes the children together like a ski class. The ski school register (CI03). Dr. Vann's letter (CI04): cold slows the Hush, and the Sanatorium is a Health Service cold ward with volunteer nurses, not an armed group. |
| III · The Gorge | Gorge Bridge | The only way across to the mast and the ridge. | The families cross in threes. The bridge lamps fail when the cable from the depot breaks (power failure). Telegrams in the signal hut (CI05): the valley knew the line would be "closed" at 03:00. |
| IV · Lookout | Signal Mast | The chopper can't find the ridge in cloud without the mast's signal. | The squad finally meets Falk's light. Her signals log (CI06) shows Major Lenz sending Order Seven himself, his hand in his pocket. In his case in the hut is the decoded order (CI07). **Twist, part one:** Falk reads it. The Cordon brought the slope down on purpose, stopped the evacuation and didn't tell the Sanatorium. |
| V · The Cold Ward | The Sanatorium | The path to the ridge runs past it. | **Twist, part two:** the "armed group" are nurses (CI08), and the flares were warnings. Nurse Kroll explains on the radio, and the visitors' book (CI09) shows it: Lenz came on the night of the 5th, was scratched when a stove she lit for him woke a patient, and said he would close the pass himself, from inside. |
| VI · The Warden | Avalanche Gallery | The last way up to the ridge landing zone. | Something in the gallery is warm. It is Major Lenz, the Warden: the mould in his chest grew big enough to make its own heat, so the cold never put him to sleep. His note pinned in the gallery (CI10) ends with a message for Falk. |

### The twist

The avalanche was no accident. Order Seven had Cordon engineers bring the north slope down on the gallery
at 03:00 on the 6th, sealing about two hundred people above the pass to protect the valley below, and the
residents were to be told it was natural. The Sanatorium the Cordon called hostile is a ward of
twenty-three sleeping patients and the nurses who stayed with them. Major Lenz, scratched at the
Sanatorium the night before, set the charges himself and stayed inside the gallery with the cold. The
Warden walking it is him. Falk sent the order without reading it, and his last note tells her that is not
her fault.

### Ending

On a **victory** thirty people and a dog fly out; the nurses stay with their ward; Falk reads Order Seven
aloud at the inquiry with Lenz's name left on it, and in spring the treatment wakes nineteen sleepers as
themselves. On a **defeat** the official story stands, the clearance teams find the Sanatorium's beds made
and its windows open, Order Seven is never found, and Falk's last transmission is a weather report.

### For the map

Things the story mentions, if the map can show them: ploughs and a fuel sledge at the depot; a bell rope
along the path to the chapel; the signal hut at the bridge; Falk's hut with its stove at the foot of the
mast, the transmitter platform up the ladder; the Sanatorium's open windows and dark wards; the buried
gallery portals and charge cases inside the gallery.

### Radio script

Each event's lines play in order as subtitles. Speakers: LOOKOUT is Corporal Annika Falk; SQUAD is the crew.

**Intro** (at insertion; the first beacon is marked)

- **LOOKOUT:** Kiln team, this is Lookout at the Signal Mast. Corporal Falk. First voices I've heard in eleven days.
- **LOOKOUT:** Sorry. Procedure. The pass is shut, the families are in the chapel, your chopper comes at first light.
- **LOOKOUT:** It can't find the ridge without my mast, and my mast can't run without fuel. Plough Depot. Go.

#### Act I · Cold Start (Plough Depot)

Objective: *Hold the Plough Depot while the fuel sledge is loaded*

**ActStart 1** (the beacon lights)

- **LOOKOUT:** Light's up. The sick up here sleep in the cold, but heat and noise wake them. You are heat and noise.
- **LOOKOUT:** Fuel's in the plough tanks. Siphon it onto the sledge and keep them off the hose.

**ActClear 1** (the act is cleared; the next beacon is marked)

- **LOOKOUT:** Fuel's on the sledge. My generator's coughing. That means happy, for a generator.
- **LOOKOUT:** Chapel next. Follow the bell rope up the path. Mind the drifts; there are sleepers under them.

#### Act II · Whiteout (Hillside Chapel)

Objective: *Hold the chapel until the families are ready to walk*

**ActStart 2** (the beacon lights)

- **LOOKOUT:** The chapel's thick-walled and cold as a fridge, which is why they're alive. Greta Imhof's in charge.
- **LOOKOUT:** She's got eleven kids from the ski school. They sing when the knocking starts. Don't tell them I cried.

**Weather** (the act's weather threat begins)

- **LOOKOUT:** Whiteout coming down the col. You won't see them till they're on you. Listen for the crunch.
- **LOOKOUT:** Stay close to the light. In this you can get lost three steps from it.

**ActClear 2** (the act is cleared; the next beacon is marked)

- **LOOKOUT:** Greta has the children roped together like a ski class. They're coming with you.
- **LOOKOUT:** Jonas, the plough driver, says the slope fell on a still night. Slopes don't. ...Probably nothing.
- **LOOKOUT:** Gorge Bridge. Get them over before that cable freezes.

#### Act III · The Gorge (Gorge Bridge)

Objective: *Hold the Gorge Bridge while the families cross*

**ActStart 3** (the beacon lights)

- **LOOKOUT:** The Gorge Bridge is the only way to my side. Its lamps run on a cable from the depot. Hope it holds.
- **LOOKOUT:** Families go over in threes. Nobody stops in the middle, nobody looks down. That's an order. I think.

**PowerFail** (the site's lamps die)

- **LOOKOUT:** The depot cable's gone. Bridge lamps are dead. You're on torches.
- **LOOKOUT:** Beacon's on its reserve. It's dimmer, not dead. Neither are you. Keep it that way.

**ActClear 3** (the act is cleared; the next beacon is marked)

- **LOOKOUT:** All across. Eleven kids, nineteen adults, one very cross dog.
- **LOOKOUT:** Come up to the mast. I've made tea. It's mostly snow, but it's hot snow.

#### Act IV · Lookout (Signal Mast)

Objective: *Hold the Signal Mast while Falk gets the transmitter up*

**ActStart 4** (the beacon lights)

- **LOOKOUT:** That's my light! I can see you from the hut! Sorry. I've been on my own a while.
- **LOOKOUT:** The transmitter's up on the platform. I need ten minutes and both hands. Keep them off the ladder.

**ActClear 4** (the act is cleared; the next beacon is marked)

- **SQUAD:** Falk, there's an officer's case in your hut. Order Seven. Decoded.
- **LOOKOUT:** I sent that order. I send them, I don't read them. ...Read it to me.
- **LOOKOUT:** Bring the slope down on the gallery. No further evacuation. The Sanatorium not to be told.
- **LOOKOUT:** It wasn't the weather. He shut us in on purpose. ...The ridge path runs past the Sanatorium. Go.

#### Act V · The Cold Ward (The Sanatorium)

Objective: *Hold the Sanatorium while the nurses shutter the ward*

**ActStart 5** (the beacon lights)

- **LOOKOUT:** Orders said an armed group. Flares fired at the plough crews. The Major said never go near it.
- **LOOKOUT:** ...Kiln team, those aren't guards in the doorway. Those are nurses.
- **KROLL:** Keep your lights off our windows, please. Twenty-three people are sleeping in here. Keep them asleep.

**ActClear 5** (the act is cleared; the next beacon is marked)

- **KROLL:** Your Major came to us that night. He asked how long the cold would hold them. I lit him a stove.
- **KROLL:** The warmth woke a patient, and she caught his hand. He said: then I'll close it myself, from inside.
- **LOOKOUT:** ...So he's in the gallery. With the charges. Eleven days.
- **LOOKOUT:** The ridge is through the gallery, and the chopper's in the air. Go.

#### Act VI · The Warden (Avalanche Gallery)

Objective: *Put down the Warden and open the gallery to the ridge*

**ActStart 6** (the beacon lights)

- **LOOKOUT:** The gallery's the last way up to the ridge. Snow at both ends, a road of dark between.
- **LOOKOUT:** Something in there is warm. My scope shows heat. Two points, chest height. A very tall chest.

**BossIntro** (the boss appears)

- **LOOKOUT:** That's a Cordon greatcoat. Officer's plates. ...That's his coat. That's Major Lenz.
- **LOOKOUT:** He went in to set the charges and never came out. He's been in there the whole time.
- **LOOKOUT:** Kiln team. Do it. He'd have given the order himself.

**BossShroud** (each time the boss shrouds itself)

- **LOOKOUT:** He's frozen over. Nothing gets through that. Break the growths round the gallery!

**BossDefeated** (the boss dies)

- **LOOKOUT:** ...He's down. Major Lenz is down.
- **LOOKOUT:** I'm keeping Order Seven. Someone has to read it out loud. Me, I think.
- **LOOKOUT:** There's a radio on the ridge. Call the chopper in.

**EvacCalled** (the evac is called; the final surge starts)

- **LOOKOUT:** Chopper's coming up the valley on my signal. Every sleeper on the mountain just heard that rotor.
- **LOOKOUT:** Hold the ridge. Families on first. I'm coming up the path now. Don't you dare leave without me.

**EvacArrived** (the evac arrives and waits 30 s)

- **LOOKOUT:** Chopper's down! Kids first, then everyone. Thirty seconds.
- **LOOKOUT:** I'm aboard. I'm actually aboard. Come on!

#### Any time

**DarkRising** (30 s left to power the next beacon)

- **LOOKOUT:** Dark's coming down off the slope. Thirty seconds. Get to the next light!

**Stalker** (the Stalker appears)

- **LOOKOUT:** Tall one on the snow behind you. That's the Late Man. Bullets only slow it.
- **LOOKOUT:** Light the beacon! The lamps are the only thing it's scared of.

**Supply** (a supply cache lands)

- **LOOKOUT:** Kiln drop's down on the snow. Somebody sign for it. Not literally. Grab what you need.

**FirstDowned** (the first time a player goes down)

- **LOOKOUT:** Someone's down! Get them up before the snow does.

**Wipe** (the run fails)

- **LOOKOUT:** Kiln team, respond. ...Kiln team?
- **LOOKOUT:** This is Lookout, Signal Mast. I'm still here. I'll keep the light on.

### Notes

#### CI01 · Plough Log

*Act I, Plough Depot. Jonas Ried, plough driver.*

> Night of the 5th. The Cordon told us to park the ploughs and go home; the pass is closing. I asked who's closing it. The corporal said the weather. Weather doesn't take orders.
>
> 6th, 03:10. Felt it before I heard it. The whole slope above the gallery let go at once. Both portals buried.
>
> Things that are wrong about that: no wind for two days. No new snow. Minus eighteen and dead still. I've driven this pass for twenty-two winters, and slopes don't come down on still nights.
>
> Also: there was a flash first. White, from the top. Then the sound.
>
> Writing it down because nobody's asking.

#### CI02 · Cordon Notice

*Act I, Plough Depot. Stellhorn Cordon.*

> NOTICE TO RESIDENTS OF STELLHORN
>
> The pass has been closed by a natural avalanche. It cannot be cleared this winter.
>
> Stay indoors. Ration fuel. Do not light fires near windows: heat and light disturb the sick.
>
> The Sanatorium above the gorge is held by an armed group, which has fired on plough crews. DO NOT APPROACH.
>
> Supplies will be dropped when the weather permits.
>
> [Underneath, in marker:] 'When the weather permits' means never. Drops so far: none. The weather's been lovely. J.R.

#### CI03 · Ski School Register

*Act II, Hillside Chapel. Greta Imhof, ski instructor.*

> Week 3, Beginners, Blue Group. All eleven present. Again.
>
> Tomasz: lost a mitten, found a mitten, not his. Leni: brave, bossy, will run the world one day. The twins: still won't say which is which. I've stopped asking.
>
> Rules of the chapel: no candles near the windows. No shouting. When the knocking starts we sing the counting song, quietly, all the verses.
>
> Snack inventory: two tins of peaches, one bag of oats, one jar of mustard (nobody wants the mustard).
>
> If someone comes for us, we go out roped together, like a ski class. They're good at that. They're good at everything I've taught them.

#### CI04 · Letter Left on a Pew

*Act II, Hillside Chapel. Dr. Pieter Vann, Stellhorn doctor.*

> To whoever reads this.
>
> I took twenty-three patients up to the Sanatorium on the last train, on Health Service orders. People call it the Hush. We call it grey mould encephalitis, which sounds better and helps no one.
>
> Here is what we know: cold slows it. Below freezing the sick go still, like sleepers. Heat, noise and light wake them. The old Sanatorium was built for cold-air cures, so the Health Service reopened it as a cold ward, with nurses who volunteered.
>
> The army now calls those nurses 'an armed group'. I trained half of them. They are not armed. They are stubborn, which is worse.

#### CI05 · Telegrams, Bridge Signal Hut

*Act III, Gorge Bridge. Stellhorn Station.*

> STELLHORN TO VALLEY CONTROL. 5TH 18:40.
>
> LAST TRAIN UP ARRIVED. 23 PATIENTS FOR SANATORIUM COLD WARD. 6 NURSES. 1 DOCTOR, RETURNING. BLINDS DOWN, HEATING OFF ON ORDERS. PASSENGERS QUIET.
>
> VALLEY CONTROL TO STELLHORN. 6TH 01:15.
>
> NO FURTHER TRAINS. HOLD ENGINE AT STELLHORN. LINE TO BE CLOSED BY CORDON ENGINEERS AT 03:00. ACKNOWLEDGE.
>
> STELLHORN TO VALLEY CONTROL. 6TH 01:20.
>
> CLOSED HOW. ACKNOWLEDGE WHAT.
>
> VALLEY CONTROL TO STELLHORN. 6TH 01:22.
>
> ACKNOWLEDGE.

#### CI06 · Signals Log

*Act IV, Signal Mast. Cpl. Annika Falk.*

> 6th, 00:50. Major Lenz up the mast in person, with a sealed case. Sent Order Seven himself on the key, then had me send the acknowledgement. Didn't let me see the pad.
>
> 01:30. Major left for the gallery with the engineers. Told me: 'Whatever you hear tonight, Falk, you did nothing wrong.' Odd thing to say. He kept his left hand in his pocket.
>
> 03:10. Big avalanche. Felt it in my teeth.
>
> 7th. No traffic. Valley says hold position.
>
> 11th. No traffic. Talked to the stove.
>
> 15th. The stove and I have agreed not to discuss the Major.
>
> 17th. Lights on the snow. People! A Kiln team. Making tea.

#### CI07 · Order Seven (Decoded)

*Act IV, Signal Mast. Major K. Lenz, Warden of the Stellhorn Cordon.*

> ORDER SEVEN, STELLHORN. MOST SECRET.
>
> 1. Cordon engineers will bring the north slope down onto the Avalanche Gallery at 03:00 on the 6th. Both portals to be buried. The pass will stay closed until spring.
>
> 2. No further evacuation. Residents are to be told the avalanche was natural.
>
> 3. The Sanatorium is not to be informed. Its patients cannot be moved and its staff will not leave them.
>
> 4. The valley hospitals are full. Estimated lives saved below the pass: many thousands. Estimated cost above it: under two hundred.
>
> 5. I will see this done myself.
>
> K. Lenz, Major, Warden of the Stellhorn Cordon

#### CI08 · Cold Ward Notes

*Act V, The Sanatorium. Senior Nurse Edda Kroll.*

> Cold Ward, night 12.
>
> Twenty-three sleeping. Windows open, stoves out, everyone in two blankets and a hat, staff included. Ward temperature: minus four. Nobody wakes at minus four.
>
> Rounds every hour, by red torch only. No talking above a murmur. We sing to them sometimes, very low. I don't know if it helps them. It helps us.
>
> When anyone comes up the drive we fire flares over their heads to turn them back. One warm, noisy plough crew could wake the whole ward. The Cordon calls that firing on crews. The Cordon is welcome to do a night round with me.
>
> Supplies: six days. Courage: plenty. Hot water: none.

#### CI09 · Visitors' Book

*Act V, The Sanatorium. Stellhorn Sanatorium.*

> 5th, 19:30. Dr. P. Vann, with twenty-three patients from the last train. Left at 21:00, very sad.
>
> 5th, 23:30. Major K. Lenz, Cordon. Came alone. Asked how long the cold would hold them. Told him: as long as nobody lights a fire.
>
> [In the margin, in Nurse Kroll's hand:] He was frozen through, so I lit the office stove for him. My mistake. The warmth woke Patient 14, and she caught his hand before we could settle her. He looked at the scratch for a long time. Then he said, 'Then I'll close it myself, from inside.'
>
> Left 00:20. Under 'Purpose of visit' he wrote: Sorry.

#### CI10 · Note Pinned in the Gallery

*Act VI, Avalanche Gallery. K. Lenz.*

> Charges set, 02:40. I've sent the engineers down the valley path and told them I would follow.
>
> My hand is grey to the wrist and my voice is going. The nurse says the cold slows it. Good. I'll stay in here with the cold, where I can't follow anyone.
>
> I did the arithmetic: many thousands below, two hundred above. I would do it again, and that is the worst thing I know about myself.
>
> If someone reads this, tell Corporal Falk she did nothing wrong. She sent what I gave her. That is all a signaller is for. It is not all she is.
>
> K.L.

### Epilogues

**Victory.** The Kiln's chopper lifted thirty people and one cross dog off Stellhorn ridge as the sun came over the col. The nurses stayed: twenty-three sleepers can't be flown, and Edda Kroll would not leave a ward unwatched. Corporal Falk carried Order Seven down the mountain inside her coat and read it aloud at the inquiry, every word, with the Major's name left on it. The treatment came up the cleared pass in March. Nineteen of the sleepers woke up as themselves, asked for tea, and were annoyed to find it was spring.

**Defeat.** The storm closed the window, and the mast went quiet a little before four in the morning. The Cordon's report calls the Stellhorn closure a natural avalanche with regrettable loss of life. When the clearance teams came up in spring they found the chapel empty, the bridge down and the Sanatorium's windows still open to the cold, every bed made. Order Seven was never found. Lookout's last transmission was a weather report, read correctly, all the way to the end.

## Green Silence

**Tamarind Ridge, spores. Boss: the Bloom. Evac: a helicopter at the camp helipad.**

### Lobby card

> **Green Silence** (Tamarind Ridge). Blasting at Corvane's mine on Tamarind Ridge broke into a cave, and the research camp went quiet. Now its doctor is on the radio, asking the Kiln to bring out the village and the camp before the company's boats come back. The doctor sounds very calm.
>
> **Contact:** Dr. Saal, callsign CANOPY. Camp physician, sealed in at the research camp.
>
> **Boss:** The Bloom. A host grown into the mine mouth, thick with fungal shelves and roots and crowned with glowing spore pods. Corvane fenced it, tagged it and called it an asset.

### Premise

Tamarind Ridge is a jungle mining concession held by Corvane Minerals. Two months ago blasting charge 114
broke into a sealed cave, the miners lost their voices, the forest round the mine went silent, and the
research camp stopped answering. Three nights ago a calm voice calling itself Dr. Saal, the camp
physician, asked the Kiln to bring out the stilt village and the camp before "the company's boats come
back at dawn". The crew goes up the river with medicine. The voice is helpful, measured and kind. It never
asks about the villagers, it wants the crash recorder and the lab drives brought to it, and it keeps
saying that burning only spreads the spores.

### Characters

| Character | Who they are |
| --- | --- |
| **"Dr. Saal"** (callsign CANOPY) | The contact, as the crew meets them: calm, courteous, calls the crew "friends". In fact this is **Edmund Strake**, Corvane's site chief, using the real doctor's name from the gatehouse radio and later from downriver. The lobby card shows what the Kiln was told. |
| **Dr. Hana Saal** (SAAL) | The real camp physician. Tried to burn the colony with stolen thermite, was caught at the fence, scratched, and locked in the cold room. She is on a treatment course and her voice is going, so she talks in short, broken lines. |
| **Capt. Esi Okoro** (OKORO) | Health Service charter pilot. Three weeks ago she was refused the runway and came down in the trees, and the village carried her out on a door. Brisk and funny, and she wants her flight recorder back. She flies the crew out. |
| **Ruma Teral** | The village boat keeper. Kept a tally of the silence and takes the village down the river by canoe. |
| **Ivo Benn** | The blast engineer whose charge opened the cave, and the first case. Corvane kept him at the mine mouth "in situ" as Asset TB-1. The Bloom. |
| **Inspector Teodor Mai** | Health Service inspector who flew in unannounced and died in the crash. |
| **Tamsin Orrin** | The Kiln's night dispatcher. Writes the job card and tells every crew to count heads themselves. |

### The story, act by act

| Act | Site | Why the squad is here | What happens |
| --- | --- | --- | --- |
| I · Upriver | River Landing | The crew comes in by boat with medicine for the village. | The landing manifest (GS01): ore and "agricultural" crates shipped out on the *Dunlin* with two sick crew; fencing for the mine but not for the people; thermite refused. The Kiln's dispatch card (GS02) notes that the calm voice has never asked about the village. When the squad asks how many villagers there are, CANOPY says "Enough." |
| II · Spore Season | Stilt Village | Sixty villagers to load into canoes and send downriver. | Spore drift comes off the ridge (weather). Okoro introduces herself. Her note (GS03) says the strip lights went off and something was parked across the runway. Ruma's tally (GS04) records the forest going silent and the company sending a fence. |
| III · Black Box | Crash Site | Okoro's plane is in the canopy with the recorder still in the tail. | The wreck's battery dies (power failure). The inspector's notebook (GS05): Corvane's "heat exhaustion" is the Hush. Okoro keeps the recorder ("That's not a power fault. That's a decision."). |
| IV · Clearance | Security Gatehouse | The camp's codes are here. | The gatehouse radio is still warm. Protocol Green Silence (GS06): the strip was to be blocked "by all means", and the mine mouth asset is never to be burned. The radio log (GS07) shows every call to the Kiln went out from this desk under the name SAAL, operator E.S. Okoro names him: Edmund Strake. The margin says the real Saal is alive in the cold room. |
| V · Two Voices | Research Camp | The lab drives, and the doctor. | **Twist.** When the beacon lights the cold room window, the real Dr. Saal breaks into the channel: "Don't believe a calm voice. Believe a tired one." Her notes (GS08) explain TR-114, which eats rock and leaves the metal behind, and why Corvane won't burn it. Her dictation (GS09) tells how she was caught. Strake drops the act: the crew were cheap contractors who would carry his evidence out to his boats. |
| VI · Burn Season | Mine Mouth | The Bloom, the colony's heart. | Strake threatens to keep the helipad dark. Okoro says she doesn't need his clearance. The Bloom is Ivo Benn, and the asset tag on the fence (GS10) carries Saal's note about who he was. The crew burns it, and Okoro flies everyone out. |

### The twist

The calm voice on the radio is Edmund Strake, Corvane's site chief, who took the camp doctor's lanyard and
name. He called the Kiln because volunteers were cheaper than his own team: they would carry the lab
drives and the crash recorder (the evidence) to the helipad for his retrieval boats, keep the camp
powered, and leave the colony alone, because he told them that burning spreads the spores. Corvane blocked
its own runway to keep a Health Service inspector out, which brought the plane down. The Bloom at the mine
mouth is Ivo Benn, kept alive as Asset TB-1, because the mould leaches metal from ore.

### Ending

On a **victory** Okoro flies the company helicopter out with no clearance and no lights, the mine mouth
burns for two days, the recorder plays at the inquiry, Corvane loses the concession, and Saal keeps her
hoarse voice and uses it. On a **defeat** Corvane's boats arrive, the Bloom is fenced and watered as a
protected asset, the plane is blamed on its pilot, and the silent forest goes in the brochure.

### For the map

Things the story mentions, if the map can show them: crates and a manifest board at the landing; canoes and
a notched post by the village boat steps, and a hut with a red door; the plane's tail in the canopy; the
gatehouse radio desk and lockers; the long lab hut with a cold room window facing the beacon; a chain-link
fence with a laminated tag at the mine mouth.

### Radio script

Each event's lines play in order as subtitles. Speakers: CANOPY is Dr. Saal; SQUAD is the crew.

**Intro** (at insertion; the first beacon is marked)

- **CANOPY:** Welcome to Tamarind Ridge, friends. This is Dr. Saal, at the research camp. Thank you for coming.
- **CANOPY:** The village is upriver, the camp is up the ridge, and the company's boats come back at dawn.
- **CANOPY:** Light the landing first. And please, no fires. Burning only spreads the spores.

#### Act I · Upriver (River Landing)

Objective: *Hold the River Landing while the boat unloads*

**ActStart 1** (the beacon lights)

- **CANOPY:** Good. The sick here root in the mud by day and wake at dusk. You've woken them.
- **CANOPY:** Unload the medicine and keep the river clear. The village will want what's in those crates.

**ActClear 1** (the act is cleared; the next beacon is marked)

- **CANOPY:** Very good. The village is next, upriver. They're frightened of strangers. Be gentle.
- **SQUAD:** Doc, how many people are in the village?
- **CANOPY:** ...Enough. Go on.

#### Act II · Spore Season (Stilt Village)

Objective: *Hold the stilt village while the canoes are loaded*

**ActStart 2** (the beacon lights)

- **CANOPY:** The stilt village. Ruma Teral keeps the boats. Get the people into the canoes and down the river.
- **OKORO:** Hey! You're the Kiln lot? I'm the pilot of the plane in the trees. Long story. Cover me.

**Weather** (the act's weather threat begins)

- **CANOPY:** Spore drift coming down off the ridge. It makes the sick restless. Stay inside the light.
- **SQUAD:** It's like green fog out there. Can't see past the circle.

**ActClear 2** (the act is cleared; the next beacon is marked)

- **OKORO:** Canoes are away. Ruma's taking them down to the river mouth. She hates goodbyes, so she didn't.
- **OKORO:** My plane's up the ridge with the recorder still in it. Someone switched the strip lights off on me.
- **CANOPY:** A power fault. The recorder, please. It's important.

#### Act III · Black Box (Crash Site)

Objective: *Hold the crash site while Okoro digs out the recorder*

**ActStart 3** (the beacon lights)

- **CANOPY:** The aircraft. Tragic. The recorder belongs to the inquiry. Bring it to me and I'll see it gets there.
- **OKORO:** It belongs to me, actually. It's my plane. Was.

**PowerFail** (the site's lamps die)

- **OKORO:** Battery bank in the wreck's flat. There go the work lamps. Torches!
- **CANOPY:** Unfortunate. The beacon will hold on its reserve. Keep working.

**ActClear 3** (the act is cleared; the next beacon is marked)

- **OKORO:** Got it. Lights off and two trucks across the runway. That's not a power fault. That's a decision.
- **OKORO:** I'm keeping the recorder on me. No offence, Doc.
- **CANOPY:** None taken. The gatehouse next. You'll need its codes to open the camp.

#### Act IV · Clearance (Security Gatehouse)

Objective: *Hold the Security Gatehouse while the codes are pulled*

**ActStart 4** (the beacon lights)

- **CANOPY:** The gatehouse holds the camp's codes. Corvane security left in a hurry. Mind the lockers.
- **OKORO:** Funny. This radio's still warm. Someone's been talking on it.
- **CANOPY:** Rats chew the cables. Keep moving, friends.

**ActClear 4** (the act is cleared; the next beacon is marked)

- **SQUAD:** Radio log here. Every call to the Kiln went out from this desk. Operator's initials: E.S.
- **OKORO:** E.S. Edmund Strake. Corvane's site chief. He signed my landing refusal.
- **CANOPY:** I'm sure there's an explanation. The camp, friends. The drives. Then we all go home.

#### Act V · Two Voices (Research Camp)

Objective: *Hold the Research Camp and find the doctor*

**ActStart 5** (the beacon lights)

- **CANOPY:** The camp. My lab is the long hut. Copy the drives in the cold room, then bring them to the helipad.
- **SAAL:** Don't. Copy. Anything. For him.
- **SAAL:** This is Saal. Hana Saal. The real one. My voice is going. His isn't. Ask him why.
- **CANOPY:** Friends, the sick lose their minds before their voices. Ignore her.

**ActClear 5** (the act is cleared; the next beacon is marked)

- **SAAL:** Strake wants the Bloom alive. It eats ore and leaves the metal. He'll ship it. And you with it.
- **CANOPY:** You were contractors. Useful ones. Bring the drives to the helipad and you'll be paid. All of you.
- **SAAL:** Burn it. The mine mouth. Ivo's down there. He'd want it. So do I.
- **OKORO:** Doc's coming with us. Mine mouth first, then the helipad. I'll fly.

#### Act VI · Burn Season (Mine Mouth)

Objective: *Burn the Bloom and hold the mine mouth*

**ActStart 6** (the beacon lights)

- **CANOPY:** Listen to me. That colony is worth more than this ridge, this river and everyone on it.
- **CANOPY:** Burn it and the helipad stays dark. Nobody flies out of here on my clearance.
- **OKORO:** I don't need his clearance. I need two minutes and a flat bit. Burn it.

**BossIntro** (the boss appears)

- **SAAL:** That's Ivo. Ivo Benn. He set the charge that opened the cave.
- **CANOPY:** Don't you dare. That is company property. That is the find of the century.
- **OKORO:** Light it up.

**BossShroud** (each time the boss shrouds itself)

- **SAAL:** It's closing up. The pods round the clearing feed it. Burst them.

**BossDefeated** (the boss dies)

- **SAAL:** It's burning. All the way down into the dark. ...Goodbye, Ivo.
- **CANOPY:** ...Do you have any idea what you've done?
- **OKORO:** Yeah. Helipad radio. Call me and I'll come and get you.

**EvacCalled** (the evac is called; the final surge starts)

- **OKORO:** Rotors turning. No clearance, no lights, no problem. Hold the pad for me.
- **CANOPY:** Every infected on the ridge just heard that. You'll never make it.
- **OKORO:** Watch me.

**EvacArrived** (the evac arrives and waits 30 s)

- **OKORO:** Skids down! Doc's aboard, the drives are aboard, the recorder's on me.
- **OKORO:** Thirty seconds, then we're gone. Move!

#### Any time

**DarkRising** (30 s left to power the next beacon)

- **CANOPY:** The dark is closing in under the trees. You'll want the next light. Quickly now.

**Stalker** (the Stalker appears)

- **CANOPY:** Something tall in the trees behind you. The Late Man, your people call it. You can't kill it.
- **CANOPY:** Fascinating, really. Run. Light the beacon.

**Supply** (a supply cache lands)

- **CANOPY:** Your supply drop is down. Take what you need. I'll make a note of the cost.

**FirstDowned** (the first time a player goes down)

- **CANOPY:** One of you is down. Get them up, please. You're no use to me lying down.

**Wipe** (the run fails)

- **CANOPY:** Friends? ...Noted.
- **CANOPY:** Canopy to Corvane. The volunteers are lost. Send the boats at dawn.

### Notes

#### GS01 · River Manifest

*Act I, River Landing. Corvane river office.*

> CORVANE MINERALS, TAMARIND RIVER LANDING. MANIFEST 3-17.
>
> Outbound, coaster DUNLIN, for Harrowmouth: ore concentrate, 40 tonnes. Sample crates, sealed, 12 (label: 'agricultural, keep cool'). Crew: 9. Two crew sick with fever; not to be landed here, by order of the site chief.
>
> Inbound, river barge: lime, 30 sacks. Diesel, 40 drums. Chain-link fencing, 'quarantine grade', 600 metres. Thermite charges: none (request refused, E.S.).
>
> [Clerk's note:] Why are we fencing the mine mouth and not the people? Asked twice. No answer.

#### GS02 · Kiln Dispatch Card

*Act I, River Landing. Tamsin Orrin, Kiln night dispatcher.*

> JOB: Tamarind Ridge. River insertion; chopper out from the camp helipad.
>
> CONTACT: 'Dr. Saal', camp physician. Didn't give a first name. Called us, not the Health Service. Says the Health Service can't be reached.
>
> VOICE: Calm. Very calm. Knows the site. Somehow knows our crews' names. Hasn't asked once about the village.
>
> PEOPLE: Stilt village, sixty or so. Camp: 'a few'.
>
> FOR THE CREW: Take the spare filters. Take the good flares. Trust the radio, but count heads yourselves. Come home.
>
> T.O.

#### GS03 · Pilot's Note

*Act II, Stilt Village. Captain Esi Okoro.*

> If you're reading this, I'm the pilot of the plane in the trees, and I'm in the hut with the red door, being fed soup against my will.
>
> Health Service charter, three weeks ago. One inspector, sixty treatment courses for the camp, one pilot: me. Tamarind strip told us to hold, then went silent. Strip lights off. Something big parked across the runway. Fuel for one go-round. I tried for the river instead. The river was not interested.
>
> Inspector Mai didn't make it. The village carried me out on a door.
>
> The plane's recorder is still in the tail. I want it back. Somebody owes me an explanation, and a plane.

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
> Day 10: we tell the company. The company sends a fence.
>
> Day 15: the forest round the ridge goes silent. Not night-silent. Empty-silent. The company has a word for this on its papers. We have one too. Ours is not polite.
>
> Day 40: a plane falls into the trees. We carry the pilot out on a door.
>
> Day 61: strangers on the river with lights. Good.

#### GS05 · Inspector's Notebook

*Act III, Crash Site. Inspector Teodor Mai, Health Service.*

> Corvane reports heat exhaustion among its night-shift miners. The symptoms on its own form: hoarseness, loss of voice, aversion to light, aggression. That is not heat exhaustion. That is what they have at Harrowmouth.
>
> Corvane has refused three inspections, so we are flying in unannounced, with sixty treatment courses. Treatment only works before the voice goes, so every day matters.
>
> Note to self: don't let the site chief talk. Make him write it down.
>
> 19:40. On approach. The strip lights just went out. There's something across the runway. Captain Okoro is swearing in two languages. I trust her.

#### GS06 · Security Memo: Protocol Green Silence

*Act IV, Security Gatehouse. E. Strake, Site Chief.*

> CORVANE MINERALS, TAMARIND RIDGE. RESTRICTED.
>
> PROTOCOL GREEN SILENCE is in effect.
>
> 1. All outgoing traffic passes through the site chief. Personal calls are suspended.
>
> 2. In all reports the illness is to be described as heat exhaustion.
>
> 3. The airstrip is closed. Any aircraft without Corvane clearance is to be refused landing by all means: lights off, vehicles on the runway.
>
> 4. Asset TB-1 at the mine mouth is to be kept damp, shaded and fenced. It is not to be burned under any circumstances.
>
> 5. Staff who cannot follow this protocol will be relieved and confined.
>
> What we found here pays for everything. Silence is green.
>
> E. Strake, Site Chief

#### GS07 · Gatehouse Radio Log

*Act IV, Security Gatehouse. Corvane gatehouse radio log.*

> 21st, 21:10. Out to the Kiln safehouse. Operator: E.S. Name used: SAAL, camp physician. Request: volunteer evacuation.
>
> 21st, 21:40. Kiln accepts. Operator: E.S. Note: volunteers are cheaper than our own team, and they will carry the drives and the recorder out for us.
>
> 24th, 18:02. Operator: E.S. Line for the crew: burning spreads the spores. Tell them often.
>
> 24th, 18:05. From head office: retrieval boats confirmed for dawn. Asset TB-1 to be lifted live. Site chief to withdraw downriver and meet them.
>
> [In the margin, in another hand:] Saal's alive in the cold room. Ask him who he's pretending to be. G., gate guard, resigned.

#### GS08 · Doctor's Notes

*Act V, Research Camp. Dr. Hana Saal.*

> Isolate TR-114, named for the blast that opened the cave. A mould, old and patient. Light kills its spores, cold slows it, heat and damp make it race. In a person it takes the voice first, then the rest.
>
> In ore it does something else. It eats the rock and leaves the metal behind, cleaner than any smelter. That is why Corvane will not burn it. That is why the strip went dark.
>
> Ivo Benn, blast engineer, first case. The site chief had him moved to the mine mouth 'in situ' and fenced. He's rooted there now. The pods on him open at night.
>
> I'm going down tonight with what thermite I can steal. If I don't come back, someone else has to.

#### GS09 · Dictation, Cold Room

*Act V, Research Camp. Dr. Hana Saal.*

> [Typed out by the camp's dictation set. The speaker's voice is very faint.]
>
> Cold room, night nine. They caught me at the fence with the thermite. Strake took my lanyard and my radio, and said I'd be more useful quiet.
>
> I know what he's doing with my name.
>
> Something scratched me at the fence. The village sent me one treatment course from the crashed plane, wrapped in a banana leaf. I've started it. Early enough, maybe.
>
> My voice is going. Typing is easier.
>
> If you're the volunteers: the camp beacon lights up this window. When I see it, I'll talk. Don't believe a calm voice. Believe a tired one.

#### GS10 · Asset Tag

*Act VI, Mine Mouth. Corvane Minerals.*

> A laminated tag, wired to the fence at the mine mouth:
>
> CORVANE MINERALS. ASSET TB-1 ('BLOOM'). Live culture. Keep damp. Keep shaded. Do not burn.
>
> Estimated value: [blacked out, then written over in pen:] More than us.
>
> Handler: E. Strake.
>
> Scratched into the plastic underneath with something sharp:
>
> His name is Ivo Benn. He has a daughter in the lowlands and a terrible singing voice. He opened the cave because they told him to. H.S.

### Epilogues

**Victory.** Captain Okoro flew the company helicopter off Tamarind Ridge with no clearance and no lights, with the crew, Dr. Hana Saal and the lab drives aboard and her plane's recorder zipped inside her jacket. The mine mouth burned for two days. At the inquiry they played the recorder's last minutes: a pilot asking for the runway lights, three times, politely. Corvane lost the concession. Edmund Strake was met at the river mouth by the inquiry's boats, still wearing Saal's lanyard. Saal finished her treatment. Her voice came back hoarse. She says it suits her, and that she has a great deal to say.

**Defeat.** Corvane's boats came up the river at dawn. Their crews fenced the mine mouth again, misted the Bloom with river water and logged it as a protected asset. The official report says the research camp was lost to a landslide and the plane to pilot error, and the recorder was never found. Tamarind Ridge reopened under new management the next dry season. The forest round the mine is still quiet: no birds, no frogs, nothing. The company calls that a green silence, and puts it in the brochure.

## Field codex

One entry per infected kind and boss, unlocked in play. The description doubles as a gameplay hint and
follows the infected table in `docs/DESIGN.md`; the note is written by a character from one of the
campaigns.

### Hushed (Shambler)

**Threat: Low.** The commonest of the sick: they walk, then jog when they smell you, and their claws hit for little. They come in numbers and close in from every side outside the light. Headshots drop them fastest; keep moving so they can't box you in.

> We had a rule in the ice house: you can be sad about who they were later. When they come up the alley there's no later, just the next one. Most of them are slow, and they don't plan, and they never stop. You might know every face on that street. I did. Aim for the head and keep your feet moving. Grieve at breakfast.
>
> *Hazel Abley, fish market ice house, Harrowmouth*

### Bolter (Runner)

**Threat: Moderate.** Sprints straight at you and swipes fast for light damage, but goes down to a few hits. Kill it early, before it reaches the line, because a pack arriving at once breaks a squad apart.

> Some of them still run like they're late for the last bus. You hear the snow squeak fast, then faster. Young ones, mostly. Fit people, before. They don't stop for anything, they just keep coming through you. I knocked one over with the plough door once, by accident, and felt bad about it for a week. Then another came. Don't wait for them to arrive. Shoot when you hear the squeak.
>
> *Jonas Ried, plough driver, Stellhorn*

### Swollen (Bloater)

**Threat: Moderate.** Slow and hugely swollen, it soaks up a lot of shooting. When it dies it bursts into a pool of acid that burns for about six seconds and finishes downed players fast. Kill it away from the squad, and never revive anyone inside the pool.

> The ones who went into the harbour swell. The mould loves salt water as much as it loves damp, and what builds up inside them is caustic and under pressure. When the body gives out, it bursts. Please understand that the person inside was gone long before. Don't stand near one, don't drag anyone through the puddle, and don't let it reach a casualty on the ground.
>
> *Dr. Anwen Marsh, Harrowmouth*

### Howler

**Threat: High.** It stops, throws its head back and screams: everyone close by takes damage and blurred vision, and the scream calls more infected in. Focus fire to drop it fast, or keep your distance once it plants its feet.

> The voice is the first thing the Hush takes. With some of them it comes back, wrong, all at once. On the mountain you hear it across the whole valley, and then you hear the answers from every drift. The children call them the singers. I told them singers need an audience. So the grown-ups shoot the singer first, before the audience arrives.
>
> *Greta Imhof, ski instructor, Stellhorn*

### Retcher (Spitter)

**Threat: High.** It crouches at range and lobs gas, and the cloud keeps hurting anyone standing in it. A gas mask blocks the gas while its filter lasts; otherwise get out of the cloud and break line of sight before you shoot back.

> In the village we know these by the cough before the throw. They sit low in the reeds with their throats swollen like frogs, and they spit the green breath at anything warm. My grandmother said never fight a smell. Get out of the cloud, go round, come back from where it isn't looking. Or wear the strangers' masks. The masks are very ugly, but they work.
>
> *Ruma Teral, boat keeper, Tamarind Ridge*

### Binder

**Threat: High.** It roots itself and lashes a tether onto a player, dragging them to a crawl; if they aren't freed within four seconds they are flung for 40 damage. Shoot the Binder itself to snap the tether, and bandage the bleeding its claws leave.

> We had a patient who would not let go of her daughter's hand, even asleep. When the Hush takes the person, some of that grip stays. These ones hold on. The cords are their own sinews, grown long and grey. If one gets you, don't pull against it. Shout. Your friends must shoot the one holding, not the cord. And then, please, let someone bandage you.
>
> *Senior Nurse Edda Kroll, Stellhorn Sanatorium*

### Ripper

**Threat: Severe.** It hunts heads: after a red flash it winds up and lunges, and the hit lands on the head hard enough to fracture it. Its claws make you bleed. Shoot it during the wind-up to cancel the lunge, and wear a helmet if you can buy one.

> The cannery had a filleting line. The fastest hands on it were the first to go quiet, and they came back fast. They look for your face. Always your face. There's a moment before they jump, a sort of red flinch, like they've just remembered something. That's your moment, not theirs. Shoot then. If you miss, duck. If you don't duck, the helmet was a good idea.
>
> *Peg Rook, cannery first-aider, Harrowmouth*

### Brute

**Threat: Severe.** Huge and slow, it glows through a 3.5-second wind-up and then slams the ground, concussing everyone in reach: no jumping or reloading for 3 seconds. Get behind cover or out of reach while it glows; heavy staggers can break the wind-up, and it needs ten seconds before it can slam again.

> I've landed in crosswinds that hit softer than these things. They're the ones the mould has turned to plate and gristle, with shoulders like a truck cab. When they start to glow, that's your boarding call: leave. Don't be brave in the circle, be somewhere else. Then turn round and give it everything while it gets its breath back. Ten seconds. I've done whole checklists in ten seconds.
>
> *Captain Esi Okoro, pilot, Tamarind Ridge*

### Leech

**Threat: Extreme.** It only appears on Veteran and Nightmare. It links the infected around it, giving them 80% damage resistance while the link holds. Kill it first, and parry its grab.

> TR-114 behaves like one organism spread over many bodies, and the Leech is where that shows. Its tendrils reach the hosts around it, and they stop flinching, stop slowing, stop caring. I don't fully understand the mechanism. I do understand the remedy: find the one with the glowing threads on its back and kill it before anything else. If it reaches for you, block at the last moment. It hates that.
>
> *Dr. Hana Saal, Tamarind research camp*

### The Late Man (Stalker)

**Threat: Extreme.** It comes for a squad that leaves the next beacon dark after the dark has risen. It cannot be killed: damage only staggers it. Power the next beacon to burn it away.

> Every crew learns one rule from me before they learn the radio codes: don't be late to the next light. The crews call what comes for the late ones the Late Man. Tall, slow, patient, wrapped in rags. The lamps hurt it, and nothing else does. I've had crews empty everything they carry into it and watch it stand up again. So don't fight it. Light the beacon. Then come home and tell me all about it.
>
> *Tamsin Orrin, Kiln night dispatcher*

### The Matriarch

**Threat: Catastrophic.** The Low Tide boss, chained at the Ferry Slip: it spews brine in a cone, lobs sacs that home in on you, stomps out a shockwave you must jump, and raises water spouts and chain snares under your feet. Every 20% of its health it shrouds itself and three pustules grow round the slip. Burst them, or clear the wave that comes with them, to break the shroud.

> Maud Kerrow ran the Harrowmouth ferry for thirty years and never once let me steer. When the Hush caught her, she chained herself at the slip so she couldn't follow anyone up into town. The tide did the rest: three weeks of salt and dark. The sick gathered round her like gulls round a trawler. If you meet her, she isn't Maud. Maud's on the tally board. Be quick about it.
>
> *Amos Kerrow, skipper of the Patience*

### The Warden

**Threat: Catastrophic.** The Cold Iron boss, awake in the Avalanche Gallery: it breathes a cone of scalding steam, hurls ice that homes in on you, stomps out a shockwave you must jump, and bursts steam vents and frozen snares from the ground. Every 20% of its health it freezes over and three pustules grow round the gallery. Destroy them, or clear the wave that comes with them, to crack it open.

> Major Konrad Lenz taught me to read a weather chart and never to send a message I didn't understand. He broke his own rule with Order Seven, so I keep it for both of us. The mould in his chest grew big enough to make its own heat, so the cold never put him to sleep. He walks the gallery like a sentry. If you see the two lights in his chest, don't stand in front of him. He'd tell you that too.
>
> *Cpl. Annika Falk, Stellhorn Cordon*

### The Bloom

**Threat: Catastrophic.** The Green Silence boss at the Mine Mouth: it sprays spores in a cone, flings pods that home in on you, stomps out a shockwave you must jump, and bursts spore vents and root traps beneath you. Every 20% of its health it closes up and three pustules grow round the mine mouth. Destroy them, or clear the wave that comes with them, to open it again.

> Asset TB-1 is not a monster. It is a resource with a containment problem. It concentrates metal from low-grade ore at a fraction of the cost of smelting. The fatalities are regrettable and, frankly, a matter of procedure. If you encounter it, do not burn it, do not damage the crown, and do not listen to the camp physician. Report its condition to me. You will be compensated.
>
> *Edmund Strake, Corvane site chief*

## Writing rules

For anyone adding lines, notes or campaigns.

- Radio lines are subtitles: under 110 characters each (aim for under 100), 1-4 lines per event. The
  game shows each for about 3 s plus 0.06 s per character. Speaker is the contact's callsign, `SQUAD`, or
  a character's surname in capitals. Repeating events (dark rising, Stalker, supply, power, shroud, first
  downed) must read well at any act and more than once.
- Notes are found objects (ledger pages, logs, letters, transcripts, tags), 60-150 words each, in their
  author's voice. Each one reveals something new.
- Codex notes are 40-90 words; descriptions are two or three plain sentences about what the infected does
  in play.
- Grim, grounded, human, with small moments of warmth and dark humour. The infected are sick people:
  describe them with dread, not gore. No torture, nothing sexual, no slurs, nothing aimed at real groups,
  no real brands, places or people. Suitable for a 13+ audience.
- Plain ASCII text in the data files.
- Original names only. Nothing from Blackout: Revival (its modes, maps, factions, enemies or items) or
  from Left 4 Dead and other games. `tests/check_story.luau` keeps a list of names to stay clear of.
