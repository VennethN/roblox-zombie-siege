--!strict
-- Green Silence: the story of the Tamarind Ridge campaign (docs/CODE_CONTRACT.md "Story data").
-- Plain data. The readable version, with the full beat sheet, is docs/CAMPAIGNS.md.
-- The contact below is who the heroes are told they are talking to. The notes and the speaking stone in
-- acts IV-V reveal who is really on the other end.

return {
	Id = "GreenSilence",
	Title = "Green Silence",
	Region = "Tamarind Ridge",
	Blurb = "The Corvane Company's miners on Tamarind Ridge broke into a sealed hall under the mountain, and the survey camp went quiet. Now its healer speaks through the camp's stone, asking the Kiln to bring out the village and the camp before the Company's boats come back. The healer sounds very calm.",
	-- The run in one line, for the briefing and the status screen: where to go and what ends it.
	Goal = "Bring the village and the camp out of Tamarind Ridge: kindle the six wardfires from the River Landing to the Mine Mouth, kill the dragon Cindermaw, then call the airship from the landing field and hold it until she lands.",

	Contact = {
		Name = "Healer Saal",
		Callsign = "CANOPY",
		Role = "Camp healer, sealed in at the survey camp",
	},

	Boss = {
		Id = "Dragon",
		Name = "Cindermaw",
		Description = "An old dragon who slept under Tamarind Ridge behind the wardens' seal until the Company's blasting broke it open. The Blight sleeps in her, her brood swells in the dark round her, and the Company calls her the find of the century.",
	},

	Acts = {
		{ Site = "Landing", Title = "Upriver", Objective = "Hold the River Landing while the boat unloads" },
		{ Site = "Village", Title = "Spore Season", Objective = "Hold the stilt village while the canoes are loaded" },
		{ Site = "Crash", Title = "The Log-Stone", Objective = "Hold the wreck while Okoro digs out the log-stone" },
		{ Site = "Gatehouse", Title = "Clearance", Objective = "Hold the Company gatehouse while the camp's keys are found" },
		{ Site = "Camp", Title = "Two Voices", Objective = "Hold the survey camp and find the healer" },
		{ Site = "Mine", Title = "Burn Season", Objective = "Kill Cindermaw and burn her brood at the mine mouth" },
	},

	Radio = {
		Intro = {
			{ Speaker = "CANOPY", Text = "Welcome to Tamarind Ridge, friends. This is Healer Saal, at the survey camp. Thank you for coming." },
			{ Speaker = "CANOPY", Text = "The village is upriver, the camp is up the ridge, and the Company's boats come back at dawn." },
			{ Speaker = "CANOPY", Text = "Kindle the landing's wardfire first. And please, burn nothing else. Fire only spreads the spores." },
		},

		ActStart = {
			[1] = {
				{ Speaker = "CANOPY", Text = "Good. The Hollow here root in the mud by day and wake at dusk. You've woken them." },
				{ Speaker = "CANOPY", Text = "Unload the medicine and keep the river clear. The village will want what's in those crates." },
			},
			[2] = {
				{ Speaker = "CANOPY", Text = "The stilt village. Ruma Teral keeps the boats. Get the people into the canoes and down the river." },
				{ Speaker = "OKORO", Text = "Hey! You're the Kiln lot? I'm the captain of the airship in the trees. Long story. Cover me." },
			},
			[3] = {
				{ Speaker = "CANOPY", Text = "The wreck. Tragic. The log-stone belongs to the inquiry. Bring it to me and I'll see it gets there." },
				{ Speaker = "OKORO", Text = "It belongs to me, actually. It's my ship. Was." },
			},
			[4] = {
				{ Speaker = "CANOPY", Text = "The gatehouse holds the camp's keys. The Company's guards left in a hurry. Mind the strongboxes." },
				{ Speaker = "OKORO", Text = "Funny. This speaking stone's still warm. Someone's been talking on it." },
				{ Speaker = "CANOPY", Text = "The stones do that in the damp. Keep moving, friends." },
			},
			[5] = {
				{ Speaker = "CANOPY", Text = "The camp. My study is the long hut. Copy the journals in the cold room, then bring them to the field." },
				{ Speaker = "SAAL", Text = "Don't. Copy. Anything. For him." },
				{ Speaker = "SAAL", Text = "This is Saal. Hana Saal. The real one. My voice is going. His isn't. Ask him why." },
				{ Speaker = "CANOPY", Text = "Friends, the Hollow lose their minds before their voices. Ignore her." },
			},
			[6] = {
				{ Speaker = "CANOPY", Text = "Listen to me. What sleeps in that hall is worth more than this ridge, this river and everyone on it." },
				{ Speaker = "CANOPY", Text = "Burn that brood and the landing field stays dark. Nobody flies out of here on my say-so." },
				{ Speaker = "OKORO", Text = "I don't need his say-so. I need two minutes and a flat bit. Burn it." },
			},
		},

		ActClear = {
			[1] = {
				{ Speaker = "CANOPY", Text = "Very good. The village is next, upriver. They're frightened of strangers. Be gentle." },
				{ Speaker = "SQUAD", Text = "Healer, how many people are in the village?" },
				{ Speaker = "CANOPY", Text = "...Enough. Go on." },
			},
			[2] = {
				{ Speaker = "OKORO", Text = "Canoes are away. Ruma's taking them down to the river mouth. She hates goodbyes, so she didn't." },
				{ Speaker = "OKORO", Text = "My ship's up the ridge with her log-stone still in her. Someone put the landing fires out on me." },
				{ Speaker = "CANOPY", Text = "A mishap. The log-stone, please. It's important." },
			},
			[3] = {
				{ Speaker = "OKORO", Text = "Got it. Landing fires out and two carts across the field. That's not a mishap. That's a decision." },
				{ Speaker = "OKORO", Text = "I'm keeping the log-stone on me. No offence, Healer." },
				{ Speaker = "CANOPY", Text = "None taken. The gatehouse next. You'll need its keys to open the camp." },
			},
			[4] = {
				{ Speaker = "SQUAD", Text = "Stone log here. Every word to the Kiln went out from this desk. Speaker's mark: E.S." },
				{ Speaker = "OKORO", Text = "E.S. Edmund Strake. The Company's factor. He signed my landing refusal." },
				{ Speaker = "CANOPY", Text = "I'm sure there's an explanation. The camp, friends. The journals. Then we all go home." },
			},
			[5] = {
				{ Speaker = "SAAL", Text = "Strake wants her asleep. Where she sleeps, rock turns to silver. He'll ship her brood. And you." },
				{ Speaker = "CANOPY", Text = "You were hired hands. Useful ones. Bring the journals to the field and you'll be paid. All of you." },
				{ Speaker = "SAAL", Text = "Burn the brood. Kill her before she's all the way awake. Ivo would want it. So do I." },
				{ Speaker = "OKORO", Text = "Healer's coming with us. Mine mouth first, then the landing field. I'll fly." },
			},
		},

		DarkRising = {
			{ Speaker = "CANOPY", Text = "The Dark is closing in under the trees. You'll want the next wardfire. Quickly now." },
		},
		Stalker = {
			{ Speaker = "CANOPY", Text = "A rider in the trees behind you. The Pale Knight, your people call it. You can't kill it." },
			{ Speaker = "CANOPY", Text = "Fascinating, really. Run. Kindle the wardfire." },
		},
		Supply = {
			{ Speaker = "CANOPY", Text = "Your wayfarer's cache is down. Take what you need. I'll make a note of the cost." },
		},
		PowerFail = {
			{ Speaker = "OKORO", Text = "The Dark's come up thick under the trees. It's choking the lanterns. Hand lanterns!" },
			{ Speaker = "CANOPY", Text = "Unfortunate. The wardfire will hold, burning low. Keep working." },
		},
		Weather = {
			{ Speaker = "CANOPY", Text = "Spore drift coming down off the ridge. It makes the Hollow restless. Stay inside the light." },
			{ Speaker = "SQUAD", Text = "It's like green fog out there. Can't see past the circle." },
		},
		BossIntro = {
			{ Speaker = "SAAL", Text = "That's Cindermaw. The wardens put her to sleep with the Blight in her. Ivo's charge woke her." },
			{ Speaker = "CANOPY", Text = "Don't you dare. She is Company property. She is the find of the century." },
			{ Speaker = "OKORO", Text = "Bring her down." },
		},
		BossShroud = {
			{ Speaker = "SAAL", Text = "She's climbing out of reach. The brood feeds her. Burst the egg sacs!" },
		},
		BossDefeated = {
			{ Speaker = "SAAL", Text = "She's down. The fire's going out of her. ...Sleep properly this time." },
			{ Speaker = "CANOPY", Text = "...Do you have any idea what you've done?" },
			{ Speaker = "OKORO", Text = "Yeah. There's a stone at the landing field. Call me and I'll come and get you." },
		},
		EvacCalled = {
			{ Speaker = "OKORO", Text = "Burners lit. No leave, no lights, no problem. Hold the field for me." },
			{ Speaker = "CANOPY", Text = "Every Hollow on the ridge just heard that. You'll never make it." },
			{ Speaker = "OKORO", Text = "Watch me." },
		},
		EvacArrived = {
			{ Speaker = "OKORO", Text = "Moored! Healer's aboard, the journals are aboard, the log-stone's on me." },
			{ Speaker = "OKORO", Text = "Thirty seconds, then we're gone. Move!" },
		},
		FirstDowned = {
			{ Speaker = "CANOPY", Text = "One of you is down. Get them up, please. You're no use to me lying down." },
		},
		Wipe = {
			{ Speaker = "CANOPY", Text = "Friends? ...Noted." },
			{ Speaker = "CANOPY", Text = "Canopy to the Company. The hired heroes are lost. Send the boats at dawn." },
		},
	},

	Notes = {
		{
			Id = "GS01",
			Act = 1,
			Site = "Landing",
			Title = "River Manifest",
			Author = "Corvane river office",
			Text = "CORVANE COMPANY, TAMARIND RIVER LANDING. MANIFEST 3-17.\nOutbound, coaster DUNLIN, for Harrowmouth: silver ore, 40 tons. Sample crates, sealed, 12 (marked: 'seed, keep cool'). Crew: 9. Two crew sick with fever; not to be landed here, by order of the factor.\nInbound, river barge: lime, 30 sacks. Lamp oil, 40 casks. Iron fencing, 'for the hall', 600 yards. Fire oil: none (request refused, E.S.).\n[Clerk's note:] Why are we fencing the mine mouth and not the people? Asked twice. No answer.",
		},
		{
			Id = "GS02",
			Act = 1,
			Site = "Landing",
			Title = "Kiln Dispatch Card",
			Author = "Tamsin Orrin, Kiln night dispatcher",
			Text = "ERRAND: Tamarind Ridge. In by river; out by airship from the camp's landing field.\nCONTACT: 'Healer Saal', camp healer. Didn't give a first name. Called us, not the Healers' Hall. Says the Hall can't be reached.\nVOICE: Calm. Very calm. Knows the ground. Somehow knows our heroes' names. Hasn't asked once about the village.\nPEOPLE: Stilt village, sixty or so. Camp: 'a few'.\nFOR THE HEROES: Take the spare bandages. Take the good flasks. Trust the stone, but count heads yourselves. Come home.\nT.O.",
		},
		{
			Id = "GS03",
			Act = 2,
			Site = "Village",
			Title = "Captain's Note",
			Author = "Captain Esi Okoro",
			Text = "If you're reading this, I'm the captain of the airship in the trees, and I'm in the hut with the red door, being fed soup against my will.\nHealers' Hall charter, three weeks ago. One inspector, sixty courses of the bitter cure for the camp, one captain: me. The camp's landing field told us to hold off, then went silent. Landing fires out. Something big dragged across the field. Burner oil for one go-round. I tried for the river instead. The river was not interested.\nInspector Mai didn't make it. The village carried me out on a door.\nMy ship's log-stone is still in the tail. I want it back. Somebody owes me an explanation, and a ship.",
		},
		{
			Id = "GS04",
			Act = 2,
			Site = "Village",
			Title = "Boat Keeper's Tally",
			Author = "Ruma Teral, boat keeper",
			Text = "Notched into the post by the boat steps, with words burnt in under the notches:\nDay 1 after the big blast on the ridge: the birds over the mine go quiet.\nDay 4: the frogs go quiet.\nDay 6: the river fish come up pale and slow. We stop eating them.\nDay 9: miners come down the path without their voices.\nDay 10: we tell the Company. The Company sends a fence.\nDay 15: the forest round the ridge goes silent. Not night-silent. Empty-silent. Something under the ridge breathes at night, and the ground is warm.\nDay 40: a ship falls out of the sky into the trees. We carry the captain out on a door.\nDay 61: strangers on the river with lights. Good.",
		},
		{
			Id = "GS05",
			Act = 3,
			Site = "Crash",
			Title = "Inspector's Notebook",
			Author = "Inspector Teodor Mai, Healers' Hall",
			Text = "The Company reports marsh fever among its night-shift miners. The signs on its own report: hoarseness, loss of voice, fear of light, rage. That is not marsh fever. That is what they have at Harrowmouth.\nThe Company has refused three inspections, so we are flying in unannounced, with sixty courses of the cure. The cure only works before the voice goes, so every day matters.\nNote to self: don't let the factor talk. Make him write it down.\nDusk. On approach. The landing fires just went out. There's something across the field. Captain Okoro is swearing in two languages. I trust her.",
		},
		{
			Id = "GS06",
			Act = 4,
			Site = "Gatehouse",
			Title = "Factor's Memo: Green Silence",
			Author = "E. Strake, Factor",
			Text = "CORVANE COMPANY, TAMARIND RIDGE. NOT FOR THE CAMP.\nTHE GREEN SILENCE is in force.\n1. All outgoing words pass through the factor. Private stones are taken.\n2. In all reports the sickness is to be called marsh fever.\n3. The landing field is closed. Any ship without the Company's leave is to be refused by all means: fires out, carts on the field.\n4. The sleeper in the hall under the mine mouth is to be kept dark, damp and undisturbed. Her brood is not to be burned under any circumstances.\n5. Staff who cannot keep this rule will be relieved and confined.\nWhat we found here pays for everything. Silence is green.\nE. Strake, Factor",
		},
		{
			Id = "GS07",
			Act = 4,
			Site = "Gatehouse",
			Title = "Gatehouse Stone Log",
			Author = "Corvane gatehouse speaking stone",
			Text = "21st, evening. Out to the Kiln waystation. Speaker: E.S. Name used: SAAL, camp healer. Asked for: volunteers to bring people out.\n21st, later. Kiln accepts. Speaker: E.S. Note: volunteers are cheaper than our own men, and they will carry the journals and the log-stone out for us.\n24th, dusk. Speaker: E.S. Line for the heroes: burning spreads the spores. Tell them often.\n24th, dusk. From the Company's house: boats confirmed for dawn. The brood to be lifted live. Factor to withdraw downriver and meet them.\n[In the margin, in another hand:] Saal's alive in the cold room. Ask him who he's pretending to be. G., gate guard, resigned.",
		},
		{
			Id = "GS08",
			Act = 5,
			Site = "Camp",
			Title = "Healer's Notes",
			Author = "Hana Saal",
			Text = "The Blight, as the miners call it now. It was sealed in the hall under this ridge with the dragon the old wardens put to sleep there. Light kills it, cold slows it, heat and damp make it race. In a person it takes the voice first, then the rest.\nIn rock it does something else. Where she sleeps, it eats the stone and leaves the silver behind, cleaner than any smelter. That is why the Company will not wake her, or burn her brood. That is why the landing field went dark.\nIvo Benn, blast-master, first case. He set the charge that broke the seal. He's down in the hall with her now.\nI'm going down tonight with what fire oil I can steal. If I don't come back, someone else has to.",
		},
		{
			Id = "GS09",
			Act = 5,
			Site = "Camp",
			Title = "Pages from the Cold Room",
			Author = "Hana Saal",
			Text = "[Written in a shaking hand on the back of a survey chart.]\nCold room, night nine. They caught me at the fence with the fire oil. Strake took my healer's chain and my speaking stone, and said I'd be more useful quiet.\nI know what he's doing with my name.\nSomething scratched me at the fence. The village sent me one course of the cure from the wrecked airship, wrapped in a banana leaf. I've started it. Early enough, maybe.\nMy voice is going. Writing is easier.\nIf you're the volunteers: the camp's wardfire lights up this window. I have a shard of stone sewn into my hem. When I see the fire, I'll talk. Don't believe a calm voice. Believe a tired one.",
		},
		{
			Id = "GS10",
			Act = 6,
			Site = "Mine",
			Title = "Claim Tag",
			Author = "Corvane Company",
			Text = "A brass tag, wired to the fence at the mine mouth:\nCORVANE COMPANY. CLAIM 114 ('THE SLEEPER'). One dragon, living, with brood. Keep dark. Keep damp. Do not wake. Do not burn.\nEstimated value: [scratched out, then written over in ink:] More than us.\nKeeper: E. Strake.\nScratched into the brass underneath with something sharp:\nThe wardens cut her name into the seal: Cindermaw. They didn't put her to sleep for her sake. Ivo Benn read the name aloud before he set the charge. He thought it was a poem. H.S.",
		},
	},

	Epilogue = {
		Victory = "Captain Okoro flew the Company's airship off Tamarind Ridge with no leave and no lights, with the heroes, Hana Saal and the survey journals aboard and her own ship's log-stone buttoned inside her coat. The mine mouth burned for two days. At the inquiry they woke the log-stone and played its last minutes: a captain asking for the landing fires, three times, politely. The Company lost its charter. Edmund Strake was met at the river mouth by the inquiry's boats, still wearing Saal's healer's chain. Saal finished the cure. Her voice came back hoarse. She says it suits her, and that she has a great deal to say.",
		Defeat = "The Company's boats came up the river at dawn. Their men fenced the mine mouth again, wet the brood with river water and logged the sleeper as Company property. The official report says the survey camp was lost to a landslide and the airship to her captain's error, and the log-stone was never found. Tamarind Ridge reopened under new management the next dry season. The forest round the mine is still quiet: no birds, no frogs, nothing. The Company calls that a green silence, and puts it in the prospectus.",
	},
}
