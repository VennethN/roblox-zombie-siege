--!strict
-- Cold Iron: the story of the Stellhorn Pass campaign (docs/CODE_CONTRACT.md "Story data").
-- Plain data. The readable version, with the full beat sheet, is docs/CAMPAIGNS.md.

return {
	Id = "ColdIron",
	Title = "Cold Iron",
	Region = "Stellhorn Pass",
	Blurb = "Eleven days ago an avalanche closed Stellhorn Pass, and the Cordon wrote off everyone behind it. One army signaller is still on the mast, and the town's last families are freezing in the chapel. Bring them over the gorge and up to the ridge, past a sanatorium nobody is supposed to go near.",
	-- The run in one line, for the briefing and the status screen: where to go and what ends it.
	Goal = "Bring the chapel families over Stellhorn Pass: light the six beacons from the Plough Depot up to the ridge, kill the Warden, then radio for the helicopter and hold the helipad until it lands.",

	Contact = {
		Name = "Corporal Annika Falk",
		Callsign = "LOOKOUT",
		Role = "Cordon signaller, alone at the Signal Mast for eleven days",
	},

	Boss = {
		Id = "Warden",
		Name = "The Warden",
		Description = "A towering host in a frost-crusted greatcoat and armour plates, two coals of heat burning in its chest. It walks the Avalanche Gallery and never sleeps, and where it passes, the sleepers wake.",
	},

	Acts = {
		{ Site = "Depot", Title = "Cold Start", Objective = "Hold the Plough Depot while the fuel sledge is loaded" },
		{ Site = "Chapel", Title = "Whiteout", Objective = "Hold the chapel until the families are ready to walk" },
		{ Site = "Bridge", Title = "The Gorge", Objective = "Hold the Gorge Bridge while the families cross" },
		{ Site = "Mast", Title = "Lookout", Objective = "Hold the Signal Mast while Falk gets the transmitter up" },
		{ Site = "Sanatorium", Title = "The Cold Ward", Objective = "Hold the Sanatorium while the nurses shutter the ward" },
		{ Site = "Gallery", Title = "The Warden", Objective = "Put down the Warden and open the gallery to the ridge" },
	},

	Radio = {
		Intro = {
			{ Speaker = "LOOKOUT", Text = "Kiln team, this is Lookout at the Signal Mast. Corporal Falk. First voices I've heard in eleven days." },
			{ Speaker = "LOOKOUT", Text = "Sorry. Procedure. The pass is shut, the families are in the chapel, your chopper comes at first light." },
			{ Speaker = "LOOKOUT", Text = "It can't find the ridge without my mast, and my mast can't run without fuel. Plough Depot. Go." },
		},

		ActStart = {
			[1] = {
				{ Speaker = "LOOKOUT", Text = "Light's up. The sick up here sleep in the cold, but heat and noise wake them. You are heat and noise." },
				{ Speaker = "LOOKOUT", Text = "Fuel's in the plough tanks. Siphon it onto the sledge and keep them off the hose." },
			},
			[2] = {
				{ Speaker = "LOOKOUT", Text = "The chapel's thick-walled and cold as a fridge, which is why they're alive. Greta Imhof's in charge." },
				{ Speaker = "LOOKOUT", Text = "She's got eleven kids from the ski school. They sing when the knocking starts. Don't tell them I cried." },
			},
			[3] = {
				{ Speaker = "LOOKOUT", Text = "The Gorge Bridge is the only way to my side. Its lamps run on a cable from the depot. Hope it holds." },
				{ Speaker = "LOOKOUT", Text = "Families go over in threes. Nobody stops in the middle, nobody looks down. That's an order. I think." },
			},
			[4] = {
				{ Speaker = "LOOKOUT", Text = "That's my light! I can see you from the hut! Sorry. I've been on my own a while." },
				{ Speaker = "LOOKOUT", Text = "The transmitter's up on the platform. I need ten minutes and both hands. Keep them off the ladder." },
			},
			[5] = {
				{ Speaker = "LOOKOUT", Text = "Orders said an armed group. Flares fired at the plough crews. The Major said never go near it." },
				{ Speaker = "LOOKOUT", Text = "...Kiln team, those aren't guards in the doorway. Those are nurses." },
				{ Speaker = "KROLL", Text = "Keep your lights off our windows, please. Twenty-three people are sleeping in here. Keep them asleep." },
			},
			[6] = {
				{ Speaker = "LOOKOUT", Text = "The gallery's the last way up to the ridge. Snow at both ends, a road of dark between." },
				{ Speaker = "LOOKOUT", Text = "Something in there is warm. My scope shows heat. Two points, chest height. A very tall chest." },
			},
		},

		ActClear = {
			[1] = {
				{ Speaker = "LOOKOUT", Text = "Fuel's on the sledge. My generator's coughing. That means happy, for a generator." },
				{ Speaker = "LOOKOUT", Text = "Chapel next. Follow the bell rope up the path. Mind the drifts; there are sleepers under them." },
			},
			[2] = {
				{ Speaker = "LOOKOUT", Text = "Greta has the children roped together like a ski class. They're coming with you." },
				{ Speaker = "LOOKOUT", Text = "Jonas, the plough driver, says the slope fell on a still night. Slopes don't. ...Probably nothing." },
				{ Speaker = "LOOKOUT", Text = "Gorge Bridge. Get them over before that cable freezes." },
			},
			[3] = {
				{ Speaker = "LOOKOUT", Text = "All across. Eleven kids, nineteen adults, one very cross dog." },
				{ Speaker = "LOOKOUT", Text = "Come up to the mast. I've made tea. It's mostly snow, but it's hot snow." },
			},
			[4] = {
				{ Speaker = "SQUAD", Text = "Falk, there's an officer's case in your hut. Order Seven. Decoded." },
				{ Speaker = "LOOKOUT", Text = "I sent that order. I send them, I don't read them. ...Read it to me." },
				{ Speaker = "LOOKOUT", Text = "Bring the slope down on the gallery. No further evacuation. The Sanatorium not to be told." },
				{ Speaker = "LOOKOUT", Text = "It wasn't the weather. He shut us in on purpose. ...The ridge path runs past the Sanatorium. Go." },
			},
			[5] = {
				{ Speaker = "KROLL", Text = "Your Major came to us that night. He asked how long the cold would hold them. I lit him a stove." },
				{ Speaker = "KROLL", Text = "The warmth woke a patient, and she caught his hand. He said: then I'll close it myself, from inside." },
				{ Speaker = "LOOKOUT", Text = "...So he's in the gallery. With the charges. Eleven days." },
				{ Speaker = "LOOKOUT", Text = "The ridge is through the gallery, and the chopper's in the air. Go." },
			},
		},

		DarkRising = {
			{ Speaker = "LOOKOUT", Text = "Dark's coming down off the slope. Thirty seconds. Get to the next light!" },
		},
		Stalker = {
			{ Speaker = "LOOKOUT", Text = "Tall one on the snow behind you. That's the Late Man. Bullets only slow it." },
			{ Speaker = "LOOKOUT", Text = "Light the beacon! The lamps are the only thing it's scared of." },
		},
		Supply = {
			{ Speaker = "LOOKOUT", Text = "Kiln drop's down on the snow. Somebody sign for it. Not literally. Grab what you need." },
		},
		PowerFail = {
			{ Speaker = "LOOKOUT", Text = "The depot cable's gone. Bridge lamps are dead. You're on torches." },
			{ Speaker = "LOOKOUT", Text = "Beacon's on its reserve. It's dimmer, not dead. Neither are you. Keep it that way." },
		},
		Weather = {
			{ Speaker = "LOOKOUT", Text = "Whiteout coming down the col. You won't see them till they're on you. Listen for the crunch." },
			{ Speaker = "LOOKOUT", Text = "Stay close to the light. In this you can get lost three steps from it." },
		},
		BossIntro = {
			{ Speaker = "LOOKOUT", Text = "That's a Cordon greatcoat. Officer's plates. ...That's his coat. That's Major Lenz." },
			{ Speaker = "LOOKOUT", Text = "He went in to set the charges and never came out. He's been in there the whole time." },
			{ Speaker = "LOOKOUT", Text = "Kiln team. Do it. He'd have given the order himself." },
		},
		BossShroud = {
			{ Speaker = "LOOKOUT", Text = "He's frozen over. Nothing gets through that. Break the growths round the gallery!" },
		},
		BossDefeated = {
			{ Speaker = "LOOKOUT", Text = "...He's down. Major Lenz is down." },
			{ Speaker = "LOOKOUT", Text = "I'm keeping Order Seven. Someone has to read it out loud. Me, I think." },
			{ Speaker = "LOOKOUT", Text = "There's a radio on the ridge. Call the chopper in." },
		},
		EvacCalled = {
			{ Speaker = "LOOKOUT", Text = "Chopper's coming up the valley on my signal. Every sleeper on the mountain just heard that rotor." },
			{ Speaker = "LOOKOUT", Text = "Hold the ridge. Families on first. I'm coming up the path now. Don't you dare leave without me." },
		},
		EvacArrived = {
			{ Speaker = "LOOKOUT", Text = "Chopper's down! Kids first, then everyone. Thirty seconds." },
			{ Speaker = "LOOKOUT", Text = "I'm aboard. I'm actually aboard. Come on!" },
		},
		FirstDowned = {
			{ Speaker = "LOOKOUT", Text = "Someone's down! Get them up before the snow does." },
		},
		Wipe = {
			{ Speaker = "LOOKOUT", Text = "Kiln team, respond. ...Kiln team?" },
			{ Speaker = "LOOKOUT", Text = "This is Lookout, Signal Mast. I'm still here. I'll keep the light on." },
		},
	},

	Notes = {
		{
			Id = "CI01",
			Act = 1,
			Site = "Depot",
			Title = "Plough Log",
			Author = "Jonas Ried, plough driver",
			Text = "Night of the 5th. The Cordon told us to park the ploughs and go home; the pass is closing. I asked who's closing it. The corporal said the weather. Weather doesn't take orders.\n6th, 03:10. Felt it before I heard it. The whole slope above the gallery let go at once. Both portals buried.\nThings that are wrong about that: no wind for two days. No new snow. Minus eighteen and dead still. I've driven this pass for twenty-two winters, and slopes don't come down on still nights.\nAlso: there was a flash first. White, from the top. Then the sound.\nWriting it down because nobody's asking.",
		},
		{
			Id = "CI02",
			Act = 1,
			Site = "Depot",
			Title = "Cordon Notice",
			Author = "Stellhorn Cordon",
			Text = "NOTICE TO RESIDENTS OF STELLHORN\nThe pass has been closed by a natural avalanche. It cannot be cleared this winter.\nStay indoors. Ration fuel. Do not light fires near windows: heat and light disturb the sick.\nThe Sanatorium above the gorge is held by an armed group, which has fired on plough crews. DO NOT APPROACH.\nSupplies will be dropped when the weather permits.\n[Underneath, in marker:] 'When the weather permits' means never. Drops so far: none. The weather's been lovely. J.R.",
		},
		{
			Id = "CI03",
			Act = 2,
			Site = "Chapel",
			Title = "Ski School Register",
			Author = "Greta Imhof, ski instructor",
			Text = "Week 3, Beginners, Blue Group. All eleven present. Again.\nTomasz: lost a mitten, found a mitten, not his. Leni: brave, bossy, will run the world one day. The twins: still won't say which is which. I've stopped asking.\nRules of the chapel: no candles near the windows. No shouting. When the knocking starts we sing the counting song, quietly, all the verses.\nSnack inventory: two tins of peaches, one bag of oats, one jar of mustard (nobody wants the mustard).\nIf someone comes for us, we go out roped together, like a ski class. They're good at that. They're good at everything I've taught them.",
		},
		{
			Id = "CI04",
			Act = 2,
			Site = "Chapel",
			Title = "Letter Left on a Pew",
			Author = "Dr. Pieter Vann, Stellhorn doctor",
			Text = "To whoever reads this.\nI took twenty-three patients up to the Sanatorium on the last train, on Health Service orders. People call it the Hush. We call it grey mould encephalitis, which sounds better and helps no one.\nHere is what we know: cold slows it. Below freezing the sick go still, like sleepers. Heat, noise and light wake them. The old Sanatorium was built for cold-air cures, so the Health Service reopened it as a cold ward, with nurses who volunteered.\nThe army now calls those nurses 'an armed group'. I trained half of them. They are not armed. They are stubborn, which is worse.",
		},
		{
			Id = "CI05",
			Act = 3,
			Site = "Bridge",
			Title = "Telegrams, Bridge Signal Hut",
			Author = "Stellhorn Station",
			Text = "STELLHORN TO VALLEY CONTROL. 5TH 18:40.\nLAST TRAIN UP ARRIVED. 23 PATIENTS FOR SANATORIUM COLD WARD. 6 NURSES. 1 DOCTOR, RETURNING. BLINDS DOWN, HEATING OFF ON ORDERS. PASSENGERS QUIET.\nVALLEY CONTROL TO STELLHORN. 6TH 01:15.\nNO FURTHER TRAINS. HOLD ENGINE AT STELLHORN. LINE TO BE CLOSED BY CORDON ENGINEERS AT 03:00. ACKNOWLEDGE.\nSTELLHORN TO VALLEY CONTROL. 6TH 01:20.\nCLOSED HOW. ACKNOWLEDGE WHAT.\nVALLEY CONTROL TO STELLHORN. 6TH 01:22.\nACKNOWLEDGE.",
		},
		{
			Id = "CI06",
			Act = 4,
			Site = "Mast",
			Title = "Signals Log",
			Author = "Cpl. Annika Falk",
			Text = "6th, 00:50. Major Lenz up the mast in person, with a sealed case. Sent Order Seven himself on the key, then had me send the acknowledgement. Didn't let me see the pad.\n01:30. Major left for the gallery with the engineers. Told me: 'Whatever you hear tonight, Falk, you did nothing wrong.' Odd thing to say. He kept his left hand in his pocket.\n03:10. Big avalanche. Felt it in my teeth.\n7th. No traffic. Valley says hold position.\n11th. No traffic. Talked to the stove.\n15th. The stove and I have agreed not to discuss the Major.\n17th. Lights on the snow. People! A Kiln team. Making tea.",
		},
		{
			Id = "CI07",
			Act = 4,
			Site = "Mast",
			Title = "Order Seven (Decoded)",
			Author = "Major K. Lenz, Warden of the Stellhorn Cordon",
			Text = "ORDER SEVEN, STELLHORN. MOST SECRET.\n1. Cordon engineers will bring the north slope down onto the Avalanche Gallery at 03:00 on the 6th. Both portals to be buried. The pass will stay closed until spring.\n2. No further evacuation. Residents are to be told the avalanche was natural.\n3. The Sanatorium is not to be informed. Its patients cannot be moved and its staff will not leave them.\n4. The valley hospitals are full. Estimated lives saved below the pass: many thousands. Estimated cost above it: under two hundred.\n5. I will see this done myself.\nK. Lenz, Major, Warden of the Stellhorn Cordon",
		},
		{
			Id = "CI08",
			Act = 5,
			Site = "Sanatorium",
			Title = "Cold Ward Notes",
			Author = "Senior Nurse Edda Kroll",
			Text = "Cold Ward, night 12.\nTwenty-three sleeping. Windows open, stoves out, everyone in two blankets and a hat, staff included. Ward temperature: minus four. Nobody wakes at minus four.\nRounds every hour, by red torch only. No talking above a murmur. We sing to them sometimes, very low. I don't know if it helps them. It helps us.\nWhen anyone comes up the drive we fire flares over their heads to turn them back. One warm, noisy plough crew could wake the whole ward. The Cordon calls that firing on crews. The Cordon is welcome to do a night round with me.\nSupplies: six days. Courage: plenty. Hot water: none.",
		},
		{
			Id = "CI09",
			Act = 5,
			Site = "Sanatorium",
			Title = "Visitors' Book",
			Author = "Stellhorn Sanatorium",
			Text = "5th, 19:30. Dr. P. Vann, with twenty-three patients from the last train. Left at 21:00, very sad.\n5th, 23:30. Major K. Lenz, Cordon. Came alone. Asked how long the cold would hold them. Told him: as long as nobody lights a fire.\n[In the margin, in Nurse Kroll's hand:] He was frozen through, so I lit the office stove for him. My mistake. The warmth woke Patient 14, and she caught his hand before we could settle her. He looked at the scratch for a long time. Then he said, 'Then I'll close it myself, from inside.'\nLeft 00:20. Under 'Purpose of visit' he wrote: Sorry.",
		},
		{
			Id = "CI10",
			Act = 6,
			Site = "Gallery",
			Title = "Note Pinned in the Gallery",
			Author = "K. Lenz",
			Text = "Charges set, 02:40. I've sent the engineers down the valley path and told them I would follow.\nMy hand is grey to the wrist and my voice is going. The nurse says the cold slows it. Good. I'll stay in here with the cold, where I can't follow anyone.\nI did the arithmetic: many thousands below, two hundred above. I would do it again, and that is the worst thing I know about myself.\nIf someone reads this, tell Corporal Falk she did nothing wrong. She sent what I gave her. That is all a signaller is for. It is not all she is.\nK.L.",
		},
	},

	Epilogue = {
		Victory = "The Kiln's chopper lifted thirty people and one cross dog off Stellhorn ridge as the sun came over the col. The nurses stayed: twenty-three sleepers can't be flown, and Edda Kroll would not leave a ward unwatched. Corporal Falk carried Order Seven down the mountain inside her coat and read it aloud at the inquiry, every word, with the Major's name left on it. The treatment came up the cleared pass in March. Nineteen of the sleepers woke up as themselves, asked for tea, and were annoyed to find it was spring.",
		Defeat = "The storm closed the window, and the mast went quiet a little before four in the morning. The Cordon's report calls the Stellhorn closure a natural avalanche with regrettable loss of life. When the clearance teams came up in spring they found the chapel empty, the bridge down and the Sanatorium's windows still open to the cold, every bed made. Order Seven was never found. Lookout's last transmission was a weather report, read correctly, all the way to the end.",
	},
}
