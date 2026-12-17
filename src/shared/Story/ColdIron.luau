--!strict
-- Cold Iron: the story of the Stellhorn Pass campaign (docs/CODE_CONTRACT.md "Story data").
-- Plain data. The readable version, with the full beat sheet, is docs/CAMPAIGNS.md.

return {
	Id = "ColdIron",
	Title = "Cold Iron",
	Region = "Stellhorn Pass",
	Blurb = "Eleven days ago an avalanche closed Stellhorn Pass, and the Watch wrote off everyone behind it. One signaller still keeps the lantern on the Signal Tower, and the town's last families are freezing in the chapel. Bring them over the gorge and up to the ridge, past a hospice nobody is supposed to go near.",
	-- The run in one line, for the briefing and the status screen: where to go and what ends it.
	Goal = "Bring the chapel families over Stellhorn Pass: kindle the six wardfires from the Plough Barns to the Avalanche Gallery, kill the Frost Giant, then call the airship from the ridge's speaking stone and hold the landing.",

	Contact = {
		Name = "Annika Falk",
		Callsign = "LOOKOUT",
		Role = "Watch signaller, alone on the Signal Tower for eleven days",
	},

	Boss = {
		Id = "Warden",
		Name = "The Frost Giant",
		Description = "A towering Hollow in furs and the Watch's iron plates, rimed over with ice that grows on it like armour, two coals of heat burning in its chest. It walks the Avalanche Gallery and never sleeps, and where it passes, the sleepers wake.",
	},

	Acts = {
		{ Site = "Depot", Title = "Cold Start", Objective = "Hold the Plough Barns while the oil sledge is loaded" },
		{ Site = "Chapel", Title = "Whiteout", Objective = "Hold the chapel until the families are ready to walk" },
		{ Site = "Bridge", Title = "The Gorge", Objective = "Hold the Gorge Bridge while the families cross" },
		{ Site = "Mast", Title = "Lookout", Objective = "Hold the Signal Tower while Falk relights the great lantern" },
		{ Site = "Sanatorium", Title = "The Cold Ward", Objective = "Hold the hospice while the sisters shutter the ward" },
		{ Site = "Gallery", Title = "Cold Iron", Objective = "Bring down the Frost Giant and open the gallery to the ridge" },
	},

	Radio = {
		Intro = {
			{ Speaker = "LOOKOUT", Text = "Kiln, this is Lookout on the Signal Tower. Annika Falk. First voices I've heard in eleven days." },
			{ Speaker = "LOOKOUT", Text = "Sorry. Procedure. Pass shut, families in the chapel, your airship comes at first light." },
			{ Speaker = "LOOKOUT", Text = "It can't find the ridge without my lantern, and my lantern can't burn without oil. Plough Barns. Go." },
		},

		ActStart = {
			[1] = {
				{ Speaker = "LOOKOUT", Text = "That's a wardfire. Up here the Hollow sleep in the cold, but heat and noise wake them. You're both." },
				{ Speaker = "LOOKOUT", Text = "The oil's in the barn cisterns. Fill the casks on the sledge and keep them off you." },
			},
			[2] = {
				{ Speaker = "LOOKOUT", Text = "The chapel's thick-walled and cold as a cellar, which is why they're alive. Greta Imhof's in charge." },
				{ Speaker = "LOOKOUT", Text = "She has eleven schoolchildren. They sing when the knocking starts. Don't tell them I cried." },
			},
			[3] = {
				{ Speaker = "LOOKOUT", Text = "The Gorge Bridge is the only way to my side. The wind in that gorge eats lanterns. Hope they hold." },
				{ Speaker = "LOOKOUT", Text = "Families go over in threes. Nobody stops in the middle, nobody looks down. That's an order. I think." },
			},
			[4] = {
				{ Speaker = "LOOKOUT", Text = "That's my light! I can see you from the tower! Sorry. I've been on my own a while." },
				{ Speaker = "LOOKOUT", Text = "The great lantern's up on the platform. I need ten minutes and both hands. Keep them off the ladder." },
			},
			[5] = {
				{ Speaker = "LOOKOUT", Text = "Orders said an armed band. Fire-arrows at the plough crews. The Captain said never go near it." },
				{ Speaker = "LOOKOUT", Text = "...Kiln, those aren't guards in the doorway. Those are the sisters of the hospice." },
				{ Speaker = "KROLL", Text = "Keep your lights off our windows, please. Twenty-three people are sleeping in here. Keep them asleep." },
			},
			[6] = {
				{ Speaker = "LOOKOUT", Text = "The gallery's the last way up to the ridge. Snow at both ends, a road of dark between." },
				{ Speaker = "LOOKOUT", Text = "Something in there is warm. My rune-glass shows heat. Two points, chest height. A very tall chest." },
			},
		},

		ActClear = {
			[1] = {
				{ Speaker = "LOOKOUT", Text = "Oil's on the sledge. The great lantern's spitting. That means happy, for a lantern." },
				{ Speaker = "LOOKOUT", Text = "Chapel next. Follow the bell rope up the path. Mind the drifts; there are sleepers under them." },
			},
			[2] = {
				{ Speaker = "LOOKOUT", Text = "Greta has the children roped together like a climbing party. They're coming with you." },
				{ Speaker = "LOOKOUT", Text = "Jonas, the plough driver, says the slope fell on a still night. Slopes don't. ...Probably nothing." },
				{ Speaker = "LOOKOUT", Text = "Gorge Bridge. Get them over before the ice takes the planks." },
			},
			[3] = {
				{ Speaker = "LOOKOUT", Text = "All across. Eleven children, nineteen grown-ups, one very cross dog." },
				{ Speaker = "LOOKOUT", Text = "Come up to the tower. I've made tea. It's mostly snow, but it's hot snow." },
			},
			[4] = {
				{ Speaker = "SQUAD", Text = "Falk, there's a captain's case in your hut. Order Seven. Unsealed." },
				{ Speaker = "LOOKOUT", Text = "I sent that order. I send them, I don't read them. ...Read it to me." },
				{ Speaker = "LOOKOUT", Text = "Bring the slope down on the gallery. No more evacuation. The hospice not to be told." },
				{ Speaker = "LOOKOUT", Text = "It wasn't the weather. He shut us in on purpose. ...The ridge path runs past the hospice. Go." },
			},
			[5] = {
				{ Speaker = "KROLL", Text = "Your captain came to us that night. He asked how long the cold would hold them. I lit him a stove." },
				{ Speaker = "KROLL", Text = "The warmth woke a patient, and she caught his hand. He said: then I'll close it myself, from inside." },
				{ Speaker = "LOOKOUT", Text = "...So he's in the gallery. With the blast powder. Eleven days." },
				{ Speaker = "LOOKOUT", Text = "The ridge is through the gallery, and the airship's in the air. Go." },
			},
		},

		DarkRising = {
			{ Speaker = "LOOKOUT", Text = "Dark's coming down off the slope. Thirty seconds. Get to the next wardfire!" },
		},
		Stalker = {
			{ Speaker = "LOOKOUT", Text = "Rider on the snow behind you. Pale armour, nobody in it. The Pale Knight. Steel only slows it." },
			{ Speaker = "LOOKOUT", Text = "Kindle the wardfire! Firelight's the only thing it's scared of." },
		},
		Supply = {
			{ Speaker = "LOOKOUT", Text = "Kiln's dropped a wayfarer's cache on the snow. Somebody sign for it. Not really. Grab what you need." },
		},
		PowerFail = {
			{ Speaker = "LOOKOUT", Text = "That wind's put the bridge lanterns out. All of them. You're on hand lanterns." },
			{ Speaker = "LOOKOUT", Text = "The wardfire's burning low. It's dimmer, not dead. Neither are you. Keep it that way." },
		},
		Weather = {
			{ Speaker = "LOOKOUT", Text = "Whiteout coming down the col. You won't see them till they're on you. Listen for the crunch." },
			{ Speaker = "LOOKOUT", Text = "Stay close to the light. In this you can get lost three steps from it." },
		},
		BossIntro = {
			{ Speaker = "LOOKOUT", Text = "Watch iron under all that ice. Captain's plates. ...Those are his. That's Captain Lenz." },
			{ Speaker = "LOOKOUT", Text = "He went in to set the powder and never came out. The cold didn't put him to sleep. It grew him." },
			{ Speaker = "LOOKOUT", Text = "Kiln. Do it. He'd have given the order himself." },
		},
		BossShroud = {
			{ Speaker = "LOOKOUT", Text = "He's frozen over. Nothing gets through that. Break the ice growths round the gallery!" },
		},
		BossDefeated = {
			{ Speaker = "LOOKOUT", Text = "...He's down. Captain Lenz is down." },
			{ Speaker = "LOOKOUT", Text = "I'm keeping Order Seven. Someone has to read it out loud. Me, I think." },
			{ Speaker = "LOOKOUT", Text = "There's a speaking stone on the ridge. Call the airship in." },
		},
		EvacCalled = {
			{ Speaker = "LOOKOUT", Text = "Airship's coming up the valley on my lantern. Every sleeper on the mountain just heard her burners." },
			{ Speaker = "LOOKOUT", Text = "Hold the ridge. Families on first. I'm coming up the path now. Don't you dare leave without me." },
		},
		EvacArrived = {
			{ Speaker = "LOOKOUT", Text = "Airship's down! Children first, then everyone. Thirty seconds." },
			{ Speaker = "LOOKOUT", Text = "I'm aboard. I'm actually aboard. Come on!" },
		},
		FirstDowned = {
			{ Speaker = "LOOKOUT", Text = "Someone's down! Get them up before the snow does." },
		},
		Wipe = {
			{ Speaker = "LOOKOUT", Text = "Kiln, answer. ...Kiln?" },
			{ Speaker = "LOOKOUT", Text = "This is Lookout, Signal Tower. I'm still here. I'll keep the lantern lit." },
		},
	},

	Notes = {
		{
			Id = "CI01",
			Act = 1,
			Site = "Depot",
			Title = "Plough Log",
			Author = "Jonas Ried, plough driver",
			Text = "Night of the 5th. The Watch told us to stable the plough teams and go home; the pass is closing. I asked who's closing it. The sergeant said the weather. Weather doesn't take orders.\n6th, third hour. Felt it before I heard it. The whole slope above the gallery let go at once. Both mouths buried.\nThings that are wrong about that: no wind for two days. No new snow. Bitter cold and dead still. I've driven this pass for twenty-two winters, and slopes don't come down on still nights.\nAlso: there was a flash first. White, from the top. Then the sound.\nWriting it down because nobody's asking.",
		},
		{
			Id = "CI02",
			Act = 1,
			Site = "Depot",
			Title = "Watch Notice",
			Author = "Stellhorn Watch",
			Text = "NOTICE TO THE PEOPLE OF STELLHORN\nThe pass has been closed by an avalanche. It cannot be cleared this winter.\nStay indoors. Ration oil. Light no fires near windows: heat and light stir the Hollow.\nThe hospice above the gorge is held by an armed band, which has loosed fire-arrows at plough crews. DO NOT APPROACH.\nSupplies will be sent up when the weather permits.\n[Underneath, in charcoal:] 'When the weather permits' means never. Supplies so far: none. The weather's been lovely. J.R.",
		},
		{
			Id = "CI03",
			Act = 2,
			Site = "Chapel",
			Title = "School Register",
			Author = "Greta Imhof, schoolmistress",
			Text = "Week 3, the little ones. All eleven present. Again.\nTomasz: lost a mitten, found a mitten, not his. Leni: brave, bossy, will run the world one day. The twins: still won't say which is which. I've stopped asking.\nRules of the chapel: no candles near the windows. No shouting. When the knocking starts we sing the counting song, quietly, all the verses.\nLarder: two jars of peaches, one bag of oats, one pot of mustard (nobody wants the mustard).\nIf someone comes for us, we go out roped together, like a climbing party. They're good at that. They're good at everything I've taught them.",
		},
		{
			Id = "CI04",
			Act = 2,
			Site = "Chapel",
			Title = "Letter Left on a Pew",
			Author = "Pieter Vann, Stellhorn's healer",
			Text = "To whoever reads this.\nI took twenty-three patients up to the hospice on the last sledge train, on the Healers' Hall's orders. People call it the Blight. The Hall calls it the grey rot, which sounds better and helps no one.\nHere is what we know: cold slows it. Below freezing the taken go still, like sleepers. Heat, noise and light wake them. The old hospice was built to shelter travellers from the cold, so the Hall reopened it as a cold ward, with sisters who volunteered.\nThe Watch now calls those sisters 'an armed band'. I trained half of them. They are not armed. They are stubborn, which is worse.",
		},
		{
			Id = "CI05",
			Act = 3,
			Site = "Bridge",
			Title = "Lamp Signals, Bridge Hut",
			Author = "Stellhorn signal hut",
			Text = "STELLHORN TO VALLEY. 5TH, DUSK.\nLAST SLEDGE TRAIN UP ARRIVED. 23 PATIENTS FOR HOSPICE COLD WARD. 6 SISTERS. 1 HEALER, RETURNING. SHUTTERS OPEN, FIRES OUT ON ORDERS. PATIENTS QUIET.\nVALLEY TO STELLHORN. 6TH, PAST MIDNIGHT.\nNO MORE SLEDGES. HOLD THE TEAMS AT STELLHORN. ROAD TO BE CLOSED BY WATCH SAPPERS AT THIRD HOUR. ACKNOWLEDGE.\nSTELLHORN TO VALLEY. 6TH, PAST MIDNIGHT.\nCLOSED HOW. ACKNOWLEDGE WHAT.\nVALLEY TO STELLHORN.\nACKNOWLEDGE.",
		},
		{
			Id = "CI06",
			Act = 4,
			Site = "Mast",
			Title = "Signals Log",
			Author = "Annika Falk, Watch signaller",
			Text = "6th, past midnight. Captain Lenz up the tower in person, with a sealed case. Sent Order Seven himself on the stone, then had me send the acknowledgement. Didn't let me see the slate.\nLater. Captain left for the gallery with the sappers. Told me: 'Whatever you hear tonight, Falk, you did nothing wrong.' Odd thing to say. He kept his left hand in his pocket.\nThird hour. Big avalanche. Felt it in my teeth.\n7th. Nothing on the stone. Valley says hold position.\n11th. Nothing on the stone. Talked to the stove.\n15th. The stove and I have agreed not to discuss the Captain.\n17th. Lights on the snow. People! Kiln heroes. Making tea.",
		},
		{
			Id = "CI07",
			Act = 4,
			Site = "Mast",
			Title = "Order Seven (Unsealed)",
			Author = "Captain K. Lenz, Warden of the Stellhorn Watch",
			Text = "ORDER SEVEN, STELLHORN. FOR THE CAPTAIN'S EYES.\n1. Watch sappers will bring the north slope down onto the Avalanche Gallery at the third hour of the 6th. Both mouths to be buried. The pass will stay closed until spring.\n2. No more evacuation. The people are to be told the avalanche was the mountain's doing.\n3. The hospice is not to be told. Its patients cannot be moved and its sisters will not leave them.\n4. The valley's sickhouses are full. Lives saved below the pass: many thousands. Cost above it: under two hundred.\n5. I will see this done myself.\nK. Lenz, Captain, Warden of the Stellhorn Watch",
		},
		{
			Id = "CI08",
			Act = 5,
			Site = "Sanatorium",
			Title = "Cold Ward Notes",
			Author = "Sister Edda Kroll, keeper of the cold ward",
			Text = "Cold Ward, night 12.\nTwenty-three sleeping. Shutters open, stoves out, everyone in two blankets and a hood, sisters included. The water jugs froze again. Nobody wakes when the jugs freeze.\nRounds every hour, by shaded lamp only. No talking above a murmur. We sing to them sometimes, very low. I don't know if it helps them. It helps us.\nWhen anyone comes up the path we loose fire-arrows over their heads to turn them back. One warm, noisy plough crew could wake the whole ward. The Watch calls that firing on crews. The Watch is welcome to do a night round with me.\nStores: six days. Courage: plenty. Hot water: none.",
		},
		{
			Id = "CI09",
			Act = 5,
			Site = "Sanatorium",
			Title = "Visitors' Book",
			Author = "Stellhorn Hospice",
			Text = "5th, dusk. Healer P. Vann, with twenty-three patients from the last sledge train. Left by moonrise, very sad.\n5th, near midnight. Captain K. Lenz, the Watch. Came alone. Asked how long the cold would hold them. Told him: as long as nobody lights a fire.\n[In the margin, in Sister Kroll's hand:] He was frozen through, so I lit the office stove for him. My mistake. The warmth woke Patient 14, and she caught his hand before we could settle her. He looked at the scratch for a long time. Then he said, 'Then I'll close it myself, from inside.'\nLeft after midnight. Under 'Reason for visit' he wrote: Sorry.",
		},
		{
			Id = "CI10",
			Act = 6,
			Site = "Gallery",
			Title = "Note Pinned in the Gallery",
			Author = "K. Lenz",
			Text = "Powder set, the third hour coming. I've sent the sappers down the valley path and told them I would follow.\nMy hand is grey to the wrist and my voice is going. The sister says the cold slows it. Good. I'll stay in here with the cold, where I can't follow anyone.\nI did the sums: many thousands below, two hundred above. I would do it again, and that is the worst thing I know about myself.\nIf someone reads this, tell Annika Falk she did nothing wrong. She sent what I gave her. That is all a signaller is for. It is not all she is.\nK.L.",
		},
	},

	Epilogue = {
		Victory = "The Kiln's airship lifted thirty people and one cross dog off Stellhorn ridge as the sun came over the col. The sisters stayed: twenty-three sleepers can't be flown, and Edda Kroll would not leave a ward unwatched. Annika Falk carried Order Seven down the mountain inside her coat and read it aloud at the inquiry, every word, with the Captain's name left on it. The bitter cure came up the cleared pass in the thaw. Nineteen of the sleepers woke up as themselves, asked for tea, and were annoyed to find it was spring.",
		Defeat = "The storm closed the window, and the tower's great lantern went out a little before the fourth hour. The Watch's report calls the Stellhorn closure an avalanche, with regrettable loss of life. When the clearing teams came up in spring they found the chapel empty, the bridge down and the hospice's shutters still open to the cold, every bed made. Order Seven was never found. Lookout's last message was a weather report, read correctly, all the way to the end.",
	},
}
