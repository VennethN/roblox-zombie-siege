--!strict
-- Low Tide: the story of the Harrowmouth campaign (docs/CODE_CONTRACT.md "Story data").
-- Plain data. The readable version, with the full beat sheet, is docs/CAMPAIGNS.md.

return {
	Id = "LowTide",
	Title = "Low Tide",
	Region = "Harrowmouth",
	Blurb = "Harrowmouth's lower town has been walled off for three weeks, and at dawn's high water the Cordon means to close it for good. Thirty-eight people are still hiding in the fish market. Go in at low tide, get them to the ferry slip, and get out before the sea does.",
	-- The run in one line, for the briefing and the status screen: where to go and what ends it.
	Goal = "Get the survivors out of Harrowmouth: light the six beacons from the Customs House down to the Ferry Terminal, kill the Matriarch at the slip, then radio the Patience and hold the pier until she comes in.",

	Contact = {
		Name = "Amos Kerrow",
		Callsign = "PATIENCE",
		Role = "Retired harbour pilot, skipper of the launch Patience",
	},

	Boss = {
		Id = "Matriarch",
		Name = "The Matriarch",
		Description = "A vast, brine-swollen host crusted with barnacles and wrapped in rusted anchor chain, chained at the ferry slip since the first week. The sick gather round her like gulls round a trawler.",
	},

	Acts = {
		{ Site = "Customs", Title = "Dead Low Water", Objective = "Hold the Customs House and find the quarantine register" },
		{ Site = "Cannery", Title = "Spring Tide", Objective = "Hold the cannery while the Patience's fuel drums fill" },
		{ Site = "Market", Title = "The Ice House", Objective = "Hold the fish market while the survivors get ready to move" },
		{ Site = "Cranes", Title = "Gantry", Objective = "Hold the crane yard while the survivors cross the gantry" },
		{ Site = "Sluice", Title = "Scour", Objective = "Jam the sea wall sluice before the Cordon opens it" },
		{ Site = "Ferry", Title = "Slack Water", Objective = "Bring down the Matriarch and clear the slip for the Patience" },
	},

	Radio = {
		Intro = {
			{ Speaker = "PATIENCE", Text = "Evening, my lot. Amos Kerrow, on the launch Patience. Maud named her. Said I had none." },
			{ Speaker = "PATIENCE", Text = "Low water's at midnight, high water at dawn. At high water the Cordon closes the lower town for good." },
			{ Speaker = "PATIENCE", Text = "Thirty-odd souls are still in there. Customs House first. The quarantine register says who and where." },
			{ Speaker = "SQUAD", Text = "Copy, Patience. Moving." },
		},

		ActStart = {
			[1] = {
				{ Speaker = "PATIENCE", Text = "That's a light. The sick hate it, but they'll come for you anyway. They always come for the warm." },
				{ Speaker = "PATIENCE", Text = "Register's in the back office. Keep them off you while you find it." },
			},
			[2] = {
				{ Speaker = "PATIENCE", Text = "This is where it started, the cannery. Don't touch anything you don't have to." },
				{ Speaker = "PATIENCE", Text = "Fuel bunker's under the canning floor. Get the hose on it and mind the doors." },
			},
			[3] = {
				{ Speaker = "PATIENCE", Text = "Ice house is at the back of the hall. Hazel Abley's in charge in there. Knock twice, then once." },
				{ Speaker = "SQUAD", Text = "Hazel says they're packing. Slowly." },
				{ Speaker = "PATIENCE", Text = "Tell her Maud's ferry is waiting. That'll shift them." },
			},
			[4] = {
				{ Speaker = "PATIENCE", Text = "The gantry runs from the yard over the flooded road to the slip. Hold the yard while they cross." },
				{ Speaker = "PATIENCE", Text = "Mind the shadows between the boxes. The big ones like the boxes." },
			},
			[5] = {
				{ Speaker = "PATIENCE", Text = "Sluice gear's in the gatehouse on the wall. Wedge it, chain it, pour sand in it. I don't care how." },
				{ Speaker = "PATIENCE", Text = "Every minute you hold that gate shut is a minute of dry street for Hazel's lot." },
			},
			[6] = {
				{ Speaker = "PATIENCE", Text = "Slack water. The sea's holding its breath, and so am I." },
				{ Speaker = "PATIENCE", Text = "Light the slip. I'm bringing the Patience round the pier head." },
			},
		},

		ActClear = {
			[1] = {
				{ Speaker = "PATIENCE", Text = "Read me the last page. ...Thirty-eight at the fish market ice house. That matches my count." },
				{ Speaker = "PATIENCE", Text = "The Patience needs fuel to carry that many. The cannery has a bunker. Go." },
			},
			[2] = {
				{ Speaker = "PATIENCE", Text = "Fuel's aboard. She'll make it out and back, which is more than I can say for my knees." },
				{ Speaker = "PATIENCE", Text = "Cordon channel keeps saying 'Scour'. I don't like a plan that sounds like housework." },
				{ Speaker = "PATIENCE", Text = "Fish market next. Thirty-eight people and a lot of ice." },
			},
			[3] = {
				{ Speaker = "PATIENCE", Text = "Hazel says Maud went down to the slip the first week to ready the ferry. Never came back up." },
				{ Speaker = "PATIENCE", Text = "Then she'll be on the ferry, won't she. Sulking that I'm late." },
				{ Speaker = "PATIENCE", Text = "Slip road's under water. Crane yard: there's a gantry you can walk them over." },
			},
			[4] = {
				{ Speaker = "SQUAD", Text = "Amos, there's a crane log up here. The night of the eighth. It mentions Maud." },
				{ Speaker = "PATIENCE", Text = "Later. Tell me later. The Cordon's moved Scour up an hour. They'll open the sluice and flood the lot." },
				{ Speaker = "PATIENCE", Text = "If that gate opens, the slip goes under with everyone on it. Sea wall. Now." },
			},
			[5] = {
				{ Speaker = "SQUAD", Text = "Gate's jammed. Amos, there's a call transcript here, held by the Cordon. It's from Maud. To you." },
				{ Speaker = "PATIENCE", Text = "...Don't read it. I can guess the words. She always said the chain was the hard part." },
				{ Speaker = "PATIENCE", Text = "She's at the slip. She's been at the slip the whole time, keeping the ferry for us." },
				{ Speaker = "PATIENCE", Text = "The slip's the way out. Whatever's waiting there, she'd want it done properly." },
			},
		},

		DarkRising = {
			{ Speaker = "PATIENCE", Text = "Dark's coming up off the water. Half a minute, my lot. Get to the next light." },
		},
		Stalker = {
			{ Speaker = "PATIENCE", Text = "Tall one on the quay behind you. That's the Late Man. Don't stand and fight it." },
			{ Speaker = "PATIENCE", Text = "Bullets only slow him. Light the beacon and he'll go back where he came from." },
		},
		Supply = {
			{ Speaker = "PATIENCE", Text = "The Kiln's dropped you a crate. Shop quick. The tide doesn't stop for shopping." },
		},
		PowerFail = {
			{ Speaker = "PATIENCE", Text = "The market lamps were on the cannery line, and the cannery's flooding. There they go." },
			{ Speaker = "PATIENCE", Text = "Torches on. Count your shots. The ice house door stays shut till I say." },
		},
		Weather = {
			{ Speaker = "PATIENCE", Text = "Spring tide's making, faster than the tables said. Water'll be round your ankles soon." },
			{ Speaker = "PATIENCE", Text = "Rain's got them lively. Stay up on the dry in the circle, and let them come to you." },
		},
		BossIntro = {
			{ Speaker = "PATIENCE", Text = "That's our anchor chain. The ferry's spare. Twice round and through the bollard, like she said." },
			{ Speaker = "PATIENCE", Text = "Maud. Oh, love." },
			{ Speaker = "PATIENCE", Text = "She asked for this. Do it properly, my lot. Don't let her suffer it." },
		},
		BossShroud = {
			{ Speaker = "PATIENCE", Text = "She's pulled the dark round herself like a shawl. Find those sacs and burst them." },
		},
		BossDefeated = {
			{ Speaker = "PATIENCE", Text = "...She's down." },
			{ Speaker = "PATIENCE", Text = "Thank you. Go easy now, Maud. Hazel's got your ferry." },
			{ Speaker = "PATIENCE", Text = "There's a radio on the pier head. Call me in." },
		},
		EvacCalled = {
			{ Speaker = "PATIENCE", Text = "Coming round the pier head. Every sick thing in Harrowmouth just heard my engine." },
			{ Speaker = "PATIENCE", Text = "Hold the end of the pier. Two minutes, give or take the tide." },
		},
		EvacArrived = {
			{ Speaker = "PATIENCE", Text = "Alongside! Hazel's got Maud's ferry off the slip. Hear that bell? That's crossing thirty-two." },
			{ Speaker = "PATIENCE", Text = "Ropes off in thirty seconds. Get aboard, you're the last." },
		},
		FirstDowned = {
			{ Speaker = "PATIENCE", Text = "Someone's down. Get them up, that water's no place to lie." },
		},
		Wipe = {
			{ Speaker = "PATIENCE", Text = "Crew? ...Crew, answer me." },
			{ Speaker = "PATIENCE", Text = "Tide's still coming. I'll wait at the pier end as long as the water lets me." },
		},
	},

	Notes = {
		{
			Id = "LT01",
			Act = 1,
			Site = "Customs",
			Title = "Harbour Ledger, Page 112",
			Author = "Harbourmaster W. Fenn",
			Text = "3rd, 02:40, low water. Coaster DUNLIN, out of the Tamarind river with ore in bags and 'ballast'. Berthed at the cannery wharf. No pilot, no lights, at her master's request. No health papers.\nTwo crew sick ('fever, sore eyes, lost their voices'), to be put ashore to rest.\nHarbour dues owed: 1,200. Harbour dues paid: 9,000, cash.\n4th, 05:10. DUNLIN sailed on the ebb. The cannery to sign for the two men.\n(In the margin, in a different pen: 'Never here. W.F.')",
		},
		{
			Id = "LT02",
			Act = 1,
			Site = "Customs",
			Title = "Quarantine Register, Last Page",
			Author = "Customs Officer J. Pellow",
			Text = "Lower town, persons remaining as of the 21st. Counted by lamp from the roof; nobody went close.\nFish market ice house: 38, six of them children. Hazel Abley in charge. Food for nine days if they're careful. They won't be.\nCannery cold store: none living. Doors chained. Do not open.\nFerry: Maud Kerrow went down to the slip on the 8th to ready the ferry for one more crossing. Didn't come back through. The ferry's still moored. Lights seen on her some nights.\nMe: going over the wall tonight. If you're reading this here, I didn't make it either. Sorry, Maud. You'd have counted better.",
		},
		{
			Id = "LT03",
			Act = 2,
			Site = "Cannery",
			Title = "First-Aid Room Log",
			Author = "Peg Rook, cannery first-aider",
			Text = "4th, 03:30. Two lads off the Dunlin carried in. Fever, eyes streaming, wouldn't have the lamp on. Neither could speak above a whisper. Foreman says the harbourmaster says it's a ship's cold. Gave them blankets and tea.\n4th, 11:00. Maud Kerrow brought them soup on her break. Said she'd seen ship's colds and this wasn't one.\n5th. Both lads quiet. Not sleeping-quiet. Watching-quiet. Moved them to the cold store; the cold calms them.\n6th. Three of the night shift hoarse. Me too, a bit.\n7th. Cold store chained by order. I've chalked 'sorry' on the door, for whoever has to open it.",
		},
		{
			Id = "LT04",
			Act = 2,
			Site = "Cannery",
			Title = "Doctor's Notes",
			Author = "Dr. Anwen Marsh",
			Text = "For whoever comes after me. People call it the Hush, because the voice goes first. The order: fever and a cough. Light starts to hurt. Hoarse, then whispering, then nothing. After the voice, the person goes. What's left shuns strong light, feels no pain, and comes for warmth, breath and noise.\nIt's a mould, and it loves damp. The ones who went into the harbour swell up and burst. Don't be near when they do.\nAfter dark the sick breathe it out and it lies low wherever the light doesn't reach. The Kiln's lamps break it up. Stay in the light.\nTreatment works only before the voice goes. Remember that. Before the voice goes.",
		},
		{
			Id = "LT05",
			Act = 3,
			Site = "Market",
			Title = "Drawing on a Price List",
			Author = "Bethan, age 7",
			Text = "[Crayon on the back of a fish price list. A blue boat with a big lady at the front in a captain's hat, arms spread wide. Lots of small people in the boat, all smiling. Big wavy water. A yellow sun with a face, though it's night everywhere else on the page.]\nIn wobbly capitals: MRS KERROW TAKES EVRYBODY OVER THE WATER. SHE SAYS DONT LOOK DOWN LOOK AT THE LIGHT.\n[On the back, in an adult's hand:] Bethan's mum went over on the second-to-last crossing, and Maud promised Bethan the next one. There wasn't a next one. Bethan still asks. We tell her the ferry's being got ready. H.A.",
		},
		{
			Id = "LT06",
			Act = 4,
			Site = "Cranes",
			Title = "Crane Four Cab Log",
			Author = "Del Pruett, crane driver",
			Text = "8th, night. Stuck up in the cab since the yard went bad. Good view, bad company.\n23:20. Someone on the ferry slip with a lamp. Maud Kerrow. I'd know that coat anywhere. She's got the ferry's spare anchor chain off the pile, the big one, and she's dragging it down the ramp on her own. Takes her ages.\n23:50. She's sat at the bottom of the slip by the bollard with the chain round her twice. She's done the shackle herself.\nShe looked up at the cab once and waved me off, like she knew I was up here.\nHer lamp's out now. The tide's coming in round her. I didn't go down. I'll never forgive myself. I didn't go down.",
		},
		{
			Id = "LT07",
			Act = 4,
			Site = "Cranes",
			Title = "Unsent Letter",
			Author = "Wendel Fenn, harbourmaster",
			Text = "To the inquiry.\nThey'll say the cannery let it in. It was me. Four ports had turned the Dunlin away, and her master offered me more than a year's pay to let her tie up for one low water. No lights, no papers. Two sick deckhands, he said. A ship's cold.\nI told myself the sea sees everything and forgives most of it.\nI'm in the crane yard mess room. The quiet ones are on the stairs. I can't speak above a whisper now, so I'm writing instead.\nThe Dunlin came from the company's ore wharf on the Tamarind river. Ask them what else she carried. Ask them why she was turned away four times. And don't let anyone call this an act of the sea.",
		},
		{
			Id = "LT08",
			Act = 5,
			Site = "Sluice",
			Title = "Cordon Order: Operation Scour",
			Author = "Lt. R. Strand, Sea Wall Post",
			Text = "OPERATION SCOUR. RESTRICTED.\n1. At high water on the 29th the sea wall sluices will be opened. The lower town will flood to a depth of two and a half metres for one full tide. Salt and cold will end the outbreak below the wall.\n2. Revised: opening brought forward to 04:10, to meet the top of the spring tide.\n3. Volunteer crews are not to be told the revised time. Their operation is unofficial and their safety is not our responsibility.\n4. The ferry slip is to be watched. Sightings of the large host chained there are to be logged, not engaged.\nLt. R. Strand, Sea Wall Post",
		},
		{
			Id = "LT09",
			Act = 5,
			Site = "Sluice",
			Title = "Call Transcript (Held)",
			Author = "Maud Kerrow",
			Text = "CORDON CALL MONITORING. Outgoing call from the lower town, 8th, 23:05. Status: HELD. Not connected.\n'Amos, it's me. Don't talk, just listen, the battery's going. One of the quiet ones caught my hand on the slip. It's nothing much. It's enough.\nI'm not coming back up. I won't have you or anyone nursing me in a cold store. I've got the spare chain and the big shackle, and you know I tie a better knot than you.\nGet Hazel's lot over the water. Use the ferry; she's fuelled. Don't come looking for me, you daft old man. Put the kettle on. Love you.'",
		},
		{
			Id = "LT10",
			Act = 6,
			Site = "Ferry",
			Title = "Ferry Tally Board",
			Author = "Maud Kerrow, ferry master",
			Text = "Chalked on the board inside the ferry shelter, in a hand that gets shakier as it goes down:\nCrossings since the 4th: 31. Souls carried: 412. Dogs: 9. One parrot (rude).\nCrossing 32: cancelled.\nUnder it, in newer chalk, almost too faint to read:\nFerry's ready. Fuel's full. Keys under the bell.\nWhoever's reading this: you'll need the bell rope to get her off the slip. Take everyone. Don't look down. Look at the light.\nM.K.",
		},
	},

	Epilogue = {
		Victory = "The Patience cleared the pier head six minutes before the Cordon opened the sluice, and Hazel Abley took thirty-eight people across the estuary on Maud's ferry, ringing the bell the whole way over. At sunrise the lower town went under, empty. Amos Kerrow gave the quarantine register to the inquiry with Harbourmaster Fenn's night entries marked in pencil, and the Dunlin was traced back to a company ore wharf on the Tamarind river. A week later, at slack water, Amos took the Patience over the drowned slip and sat there a while with the engine off. The tally board in the ferry shelter says thirty-two crossings now. Bethan's drawing is pinned above his wheel.",
		Defeat = "The Kiln lost the crew's signal somewhere in the lower town. Amos Kerrow held the Patience off the pier head until the water reached her rail, then turned her for open sea alone. At sunrise the Cordon opened the sluice, and Harrowmouth's lower town went under before the ice house doors could open. The quarantine register went down with the Customs House, and the inquiry called the outbreak an act of the sea. Under the ferry slip, the chain still holds.",
	},
}
