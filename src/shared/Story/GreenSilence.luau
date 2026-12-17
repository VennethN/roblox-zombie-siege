--!strict
-- Green Silence: the story of the Tamarind Ridge campaign (docs/CODE_CONTRACT.md "Story data").
-- Plain data. The readable version, with the full beat sheet, is docs/CAMPAIGNS.md.
-- The contact below is who the crew is told they are talking to. The notes and the radio in acts IV-V
-- reveal who is really on the other end.

return {
	Id = "GreenSilence",
	Title = "Green Silence",
	Region = "Tamarind Ridge",
	Blurb = "Blasting at Corvane's mine on Tamarind Ridge broke into a cave, and the research camp went quiet. Now its doctor is on the radio, asking the Kiln to bring out the village and the camp before the company's boats come back. The doctor sounds very calm.",
	-- The run in one line, for the briefing and the status screen: where to go and what ends it.
	Goal = "Bring the village and the camp out of Tamarind Ridge: light the six beacons from the River Landing up to the mine, kill the Bloom, then radio for the helicopter and hold the helipad until it lands.",

	Contact = {
		Name = "Dr. Saal",
		Callsign = "CANOPY",
		Role = "Camp physician, sealed in at the research camp",
	},

	Boss = {
		Id = "Bloom",
		Name = "The Bloom",
		Description = "A host grown into the mine mouth, thick with fungal shelves and roots and crowned with glowing spore pods. Corvane fenced it, tagged it and called it an asset.",
	},

	Acts = {
		{ Site = "Landing", Title = "Upriver", Objective = "Hold the River Landing while the boat unloads" },
		{ Site = "Village", Title = "Spore Season", Objective = "Hold the stilt village while the canoes are loaded" },
		{ Site = "Crash", Title = "Black Box", Objective = "Hold the crash site while Okoro digs out the recorder" },
		{ Site = "Gatehouse", Title = "Clearance", Objective = "Hold the Security Gatehouse while the codes are pulled" },
		{ Site = "Camp", Title = "Two Voices", Objective = "Hold the Research Camp and find the doctor" },
		{ Site = "Mine", Title = "Burn Season", Objective = "Burn the Bloom and hold the mine mouth" },
	},

	Radio = {
		Intro = {
			{ Speaker = "CANOPY", Text = "Welcome to Tamarind Ridge, friends. This is Dr. Saal, at the research camp. Thank you for coming." },
			{ Speaker = "CANOPY", Text = "The village is upriver, the camp is up the ridge, and the company's boats come back at dawn." },
			{ Speaker = "CANOPY", Text = "Light the landing first. And please, no fires. Burning only spreads the spores." },
		},

		ActStart = {
			[1] = {
				{ Speaker = "CANOPY", Text = "Good. The sick here root in the mud by day and wake at dusk. You've woken them." },
				{ Speaker = "CANOPY", Text = "Unload the medicine and keep the river clear. The village will want what's in those crates." },
			},
			[2] = {
				{ Speaker = "CANOPY", Text = "The stilt village. Ruma Teral keeps the boats. Get the people into the canoes and down the river." },
				{ Speaker = "OKORO", Text = "Hey! You're the Kiln lot? I'm the pilot of the plane in the trees. Long story. Cover me." },
			},
			[3] = {
				{ Speaker = "CANOPY", Text = "The aircraft. Tragic. The recorder belongs to the inquiry. Bring it to me and I'll see it gets there." },
				{ Speaker = "OKORO", Text = "It belongs to me, actually. It's my plane. Was." },
			},
			[4] = {
				{ Speaker = "CANOPY", Text = "The gatehouse holds the camp's codes. Corvane security left in a hurry. Mind the lockers." },
				{ Speaker = "OKORO", Text = "Funny. This radio's still warm. Someone's been talking on it." },
				{ Speaker = "CANOPY", Text = "Rats chew the cables. Keep moving, friends." },
			},
			[5] = {
				{ Speaker = "CANOPY", Text = "The camp. My lab is the long hut. Copy the drives in the cold room, then bring them to the helipad." },
				{ Speaker = "SAAL", Text = "Don't. Copy. Anything. For him." },
				{ Speaker = "SAAL", Text = "This is Saal. Hana Saal. The real one. My voice is going. His isn't. Ask him why." },
				{ Speaker = "CANOPY", Text = "Friends, the sick lose their minds before their voices. Ignore her." },
			},
			[6] = {
				{ Speaker = "CANOPY", Text = "Listen to me. That colony is worth more than this ridge, this river and everyone on it." },
				{ Speaker = "CANOPY", Text = "Burn it and the helipad stays dark. Nobody flies out of here on my clearance." },
				{ Speaker = "OKORO", Text = "I don't need his clearance. I need two minutes and a flat bit. Burn it." },
			},
		},

		ActClear = {
			[1] = {
				{ Speaker = "CANOPY", Text = "Very good. The village is next, upriver. They're frightened of strangers. Be gentle." },
				{ Speaker = "SQUAD", Text = "Doc, how many people are in the village?" },
				{ Speaker = "CANOPY", Text = "...Enough. Go on." },
			},
			[2] = {
				{ Speaker = "OKORO", Text = "Canoes are away. Ruma's taking them down to the river mouth. She hates goodbyes, so she didn't." },
				{ Speaker = "OKORO", Text = "My plane's up the ridge with the recorder still in it. Someone switched the strip lights off on me." },
				{ Speaker = "CANOPY", Text = "A power fault. The recorder, please. It's important." },
			},
			[3] = {
				{ Speaker = "OKORO", Text = "Got it. Lights off and two trucks across the runway. That's not a power fault. That's a decision." },
				{ Speaker = "OKORO", Text = "I'm keeping the recorder on me. No offence, Doc." },
				{ Speaker = "CANOPY", Text = "None taken. The gatehouse next. You'll need its codes to open the camp." },
			},
			[4] = {
				{ Speaker = "SQUAD", Text = "Radio log here. Every call to the Kiln went out from this desk. Operator's initials: E.S." },
				{ Speaker = "OKORO", Text = "E.S. Edmund Strake. Corvane's site chief. He signed my landing refusal." },
				{ Speaker = "CANOPY", Text = "I'm sure there's an explanation. The camp, friends. The drives. Then we all go home." },
			},
			[5] = {
				{ Speaker = "SAAL", Text = "Strake wants the Bloom alive. It eats ore and leaves the metal. He'll ship it. And you with it." },
				{ Speaker = "CANOPY", Text = "You were contractors. Useful ones. Bring the drives to the helipad and you'll be paid. All of you." },
				{ Speaker = "SAAL", Text = "Burn it. The mine mouth. Ivo's down there. He'd want it. So do I." },
				{ Speaker = "OKORO", Text = "Doc's coming with us. Mine mouth first, then the helipad. I'll fly." },
			},
		},

		DarkRising = {
			{ Speaker = "CANOPY", Text = "The dark is closing in under the trees. You'll want the next light. Quickly now." },
		},
		Stalker = {
			{ Speaker = "CANOPY", Text = "Something tall in the trees behind you. The Late Man, your people call it. You can't kill it." },
			{ Speaker = "CANOPY", Text = "Fascinating, really. Run. Light the beacon." },
		},
		Supply = {
			{ Speaker = "CANOPY", Text = "Your supply drop is down. Take what you need. I'll make a note of the cost." },
		},
		PowerFail = {
			{ Speaker = "OKORO", Text = "Battery bank in the wreck's flat. There go the work lamps. Torches!" },
			{ Speaker = "CANOPY", Text = "Unfortunate. The beacon will hold on its reserve. Keep working." },
		},
		Weather = {
			{ Speaker = "CANOPY", Text = "Spore drift coming down off the ridge. It makes the sick restless. Stay inside the light." },
			{ Speaker = "SQUAD", Text = "It's like green fog out there. Can't see past the circle." },
		},
		BossIntro = {
			{ Speaker = "SAAL", Text = "That's Ivo. Ivo Benn. He set the charge that opened the cave." },
			{ Speaker = "CANOPY", Text = "Don't you dare. That is company property. That is the find of the century." },
			{ Speaker = "OKORO", Text = "Light it up." },
		},
		BossShroud = {
			{ Speaker = "SAAL", Text = "It's closing up. The pods round the clearing feed it. Burst them." },
		},
		BossDefeated = {
			{ Speaker = "SAAL", Text = "It's burning. All the way down into the dark. ...Goodbye, Ivo." },
			{ Speaker = "CANOPY", Text = "...Do you have any idea what you've done?" },
			{ Speaker = "OKORO", Text = "Yeah. Helipad radio. Call me and I'll come and get you." },
		},
		EvacCalled = {
			{ Speaker = "OKORO", Text = "Rotors turning. No clearance, no lights, no problem. Hold the pad for me." },
			{ Speaker = "CANOPY", Text = "Every infected on the ridge just heard that. You'll never make it." },
			{ Speaker = "OKORO", Text = "Watch me." },
		},
		EvacArrived = {
			{ Speaker = "OKORO", Text = "Skids down! Doc's aboard, the drives are aboard, the recorder's on me." },
			{ Speaker = "OKORO", Text = "Thirty seconds, then we're gone. Move!" },
		},
		FirstDowned = {
			{ Speaker = "CANOPY", Text = "One of you is down. Get them up, please. You're no use to me lying down." },
		},
		Wipe = {
			{ Speaker = "CANOPY", Text = "Friends? ...Noted." },
			{ Speaker = "CANOPY", Text = "Canopy to Corvane. The volunteers are lost. Send the boats at dawn." },
		},
	},

	Notes = {
		{
			Id = "GS01",
			Act = 1,
			Site = "Landing",
			Title = "River Manifest",
			Author = "Corvane river office",
			Text = "CORVANE MINERALS, TAMARIND RIVER LANDING. MANIFEST 3-17.\nOutbound, coaster DUNLIN, for Harrowmouth: ore concentrate, 40 tonnes. Sample crates, sealed, 12 (label: 'agricultural, keep cool'). Crew: 9. Two crew sick with fever; not to be landed here, by order of the site chief.\nInbound, river barge: lime, 30 sacks. Diesel, 40 drums. Chain-link fencing, 'quarantine grade', 600 metres. Thermite charges: none (request refused, E.S.).\n[Clerk's note:] Why are we fencing the mine mouth and not the people? Asked twice. No answer.",
		},
		{
			Id = "GS02",
			Act = 1,
			Site = "Landing",
			Title = "Kiln Dispatch Card",
			Author = "Tamsin Orrin, Kiln night dispatcher",
			Text = "JOB: Tamarind Ridge. River insertion; chopper out from the camp helipad.\nCONTACT: 'Dr. Saal', camp physician. Didn't give a first name. Called us, not the Health Service. Says the Health Service can't be reached.\nVOICE: Calm. Very calm. Knows the site. Somehow knows our crews' names. Hasn't asked once about the village.\nPEOPLE: Stilt village, sixty or so. Camp: 'a few'.\nFOR THE CREW: Take the spare filters. Take the good flares. Trust the radio, but count heads yourselves. Come home.\nT.O.",
		},
		{
			Id = "GS03",
			Act = 2,
			Site = "Village",
			Title = "Pilot's Note",
			Author = "Captain Esi Okoro",
			Text = "If you're reading this, I'm the pilot of the plane in the trees, and I'm in the hut with the red door, being fed soup against my will.\nHealth Service charter, three weeks ago. One inspector, sixty treatment courses for the camp, one pilot: me. Tamarind strip told us to hold, then went silent. Strip lights off. Something big parked across the runway. Fuel for one go-round. I tried for the river instead. The river was not interested.\nInspector Mai didn't make it. The village carried me out on a door.\nThe plane's recorder is still in the tail. I want it back. Somebody owes me an explanation, and a plane.",
		},
		{
			Id = "GS04",
			Act = 2,
			Site = "Village",
			Title = "Boat Keeper's Tally",
			Author = "Ruma Teral, boat keeper",
			Text = "Notched into the post by the boat steps, with words burnt in under the notches:\nDay 1 after the big blast on the ridge: the birds over the mine go quiet.\nDay 4: the frogs go quiet.\nDay 6: the river fish come up pale and slow. We stop eating them.\nDay 9: miners come down the path without their voices.\nDay 10: we tell the company. The company sends a fence.\nDay 15: the forest round the ridge goes silent. Not night-silent. Empty-silent. The company has a word for this on its papers. We have one too. Ours is not polite.\nDay 40: a plane falls into the trees. We carry the pilot out on a door.\nDay 61: strangers on the river with lights. Good.",
		},
		{
			Id = "GS05",
			Act = 3,
			Site = "Crash",
			Title = "Inspector's Notebook",
			Author = "Inspector Teodor Mai, Health Service",
			Text = "Corvane reports heat exhaustion among its night-shift miners. The symptoms on its own form: hoarseness, loss of voice, aversion to light, aggression. That is not heat exhaustion. That is what they have at Harrowmouth.\nCorvane has refused three inspections, so we are flying in unannounced, with sixty treatment courses. Treatment only works before the voice goes, so every day matters.\nNote to self: don't let the site chief talk. Make him write it down.\n19:40. On approach. The strip lights just went out. There's something across the runway. Captain Okoro is swearing in two languages. I trust her.",
		},
		{
			Id = "GS06",
			Act = 4,
			Site = "Gatehouse",
			Title = "Security Memo: Protocol Green Silence",
			Author = "E. Strake, Site Chief",
			Text = "CORVANE MINERALS, TAMARIND RIDGE. RESTRICTED.\nPROTOCOL GREEN SILENCE is in effect.\n1. All outgoing traffic passes through the site chief. Personal calls are suspended.\n2. In all reports the illness is to be described as heat exhaustion.\n3. The airstrip is closed. Any aircraft without Corvane clearance is to be refused landing by all means: lights off, vehicles on the runway.\n4. Asset TB-1 at the mine mouth is to be kept damp, shaded and fenced. It is not to be burned under any circumstances.\n5. Staff who cannot follow this protocol will be relieved and confined.\nWhat we found here pays for everything. Silence is green.\nE. Strake, Site Chief",
		},
		{
			Id = "GS07",
			Act = 4,
			Site = "Gatehouse",
			Title = "Gatehouse Radio Log",
			Author = "Corvane gatehouse radio log",
			Text = "21st, 21:10. Out to the Kiln safehouse. Operator: E.S. Name used: SAAL, camp physician. Request: volunteer evacuation.\n21st, 21:40. Kiln accepts. Operator: E.S. Note: volunteers are cheaper than our own team, and they will carry the drives and the recorder out for us.\n24th, 18:02. Operator: E.S. Line for the crew: burning spreads the spores. Tell them often.\n24th, 18:05. From head office: retrieval boats confirmed for dawn. Asset TB-1 to be lifted live. Site chief to withdraw downriver and meet them.\n[In the margin, in another hand:] Saal's alive in the cold room. Ask him who he's pretending to be. G., gate guard, resigned.",
		},
		{
			Id = "GS08",
			Act = 5,
			Site = "Camp",
			Title = "Doctor's Notes",
			Author = "Dr. Hana Saal",
			Text = "Isolate TR-114, named for the blast that opened the cave. A mould, old and patient. Light kills its spores, cold slows it, heat and damp make it race. In a person it takes the voice first, then the rest.\nIn ore it does something else. It eats the rock and leaves the metal behind, cleaner than any smelter. That is why Corvane will not burn it. That is why the strip went dark.\nIvo Benn, blast engineer, first case. The site chief had him moved to the mine mouth 'in situ' and fenced. He's rooted there now. The pods on him open at night.\nI'm going down tonight with what thermite I can steal. If I don't come back, someone else has to.",
		},
		{
			Id = "GS09",
			Act = 5,
			Site = "Camp",
			Title = "Dictation, Cold Room",
			Author = "Dr. Hana Saal",
			Text = "[Typed out by the camp's dictation set. The speaker's voice is very faint.]\nCold room, night nine. They caught me at the fence with the thermite. Strake took my lanyard and my radio, and said I'd be more useful quiet.\nI know what he's doing with my name.\nSomething scratched me at the fence. The village sent me one treatment course from the crashed plane, wrapped in a banana leaf. I've started it. Early enough, maybe.\nMy voice is going. Typing is easier.\nIf you're the volunteers: the camp beacon lights up this window. When I see it, I'll talk. Don't believe a calm voice. Believe a tired one.",
		},
		{
			Id = "GS10",
			Act = 6,
			Site = "Mine",
			Title = "Asset Tag",
			Author = "Corvane Minerals",
			Text = "A laminated tag, wired to the fence at the mine mouth:\nCORVANE MINERALS. ASSET TB-1 ('BLOOM'). Live culture. Keep damp. Keep shaded. Do not burn.\nEstimated value: [blacked out, then written over in pen:] More than us.\nHandler: E. Strake.\nScratched into the plastic underneath with something sharp:\nHis name is Ivo Benn. He has a daughter in the lowlands and a terrible singing voice. He opened the cave because they told him to. H.S.",
		},
	},

	Epilogue = {
		Victory = "Captain Okoro flew the company helicopter off Tamarind Ridge with no clearance and no lights, with the crew, Dr. Hana Saal and the lab drives aboard and her plane's recorder zipped inside her jacket. The mine mouth burned for two days. At the inquiry they played the recorder's last minutes: a pilot asking for the runway lights, three times, politely. Corvane lost the concession. Edmund Strake was met at the river mouth by the inquiry's boats, still wearing Saal's lanyard. Saal finished her treatment. Her voice came back hoarse. She says it suits her, and that she has a great deal to say.",
		Defeat = "Corvane's boats came up the river at dawn. Their crews fenced the mine mouth again, misted the Bloom with river water and logged it as a protected asset. The official report says the research camp was lost to a landslide and the plane to pilot error, and the recorder was never found. Tamarind Ridge reopened under new management the next dry season. The forest round the mine is still quiet: no birds, no frogs, nothing. The company calls that a green silence, and puts it in the brochure.",
	},
}
