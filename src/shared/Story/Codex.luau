--!strict
-- The field codex: one entry per infected kind and boss (docs/CODE_CONTRACT.md "Story data").
-- Description is a factual gameplay hint (it matches the infected table in docs/DESIGN.md); Note is a
-- survivor's note by a character from one of the three campaigns. Plain data. Keys are the internal
-- infected ids (Config.Enemies); Name is what players see.

return {
	Shambler = {
		Name = "Hushed",
		Threat = "Low",
		Description = "The commonest of the sick: they walk, then jog when they smell you, and their claws hit for little. They come in numbers and close in from every side outside the light. Headshots drop them fastest; keep moving so they can't box you in.",
		Note = {
			Author = "Hazel Abley, fish market ice house, Harrowmouth",
			Text = "We had a rule in the ice house: you can be sad about who they were later. When they come up the alley there's no later, just the next one. Most of them are slow, and they don't plan, and they never stop. You might know every face on that street. I did. Aim for the head and keep your feet moving. Grieve at breakfast.",
		},
	},
	Runner = {
		Name = "Bolter",
		Threat = "Moderate",
		Description = "Sprints straight at you and swipes fast for light damage, but goes down to a few hits. Kill it early, before it reaches the line, because a pack arriving at once breaks a squad apart.",
		Note = {
			Author = "Jonas Ried, plough driver, Stellhorn",
			Text = "Some of them still run like they're late for the last bus. You hear the snow squeak fast, then faster. Young ones, mostly. Fit people, before. They don't stop for anything, they just keep coming through you. I knocked one over with the plough door once, by accident, and felt bad about it for a week. Then another came. Don't wait for them to arrive. Shoot when you hear the squeak.",
		},
	},
	Bloater = {
		Name = "Swollen",
		Threat = "Moderate",
		Description = "Slow and hugely swollen, it soaks up a lot of shooting. When it dies it bursts into a pool of acid that burns for about six seconds and finishes downed players fast. Kill it away from the squad, and never revive anyone inside the pool.",
		Note = {
			Author = "Dr. Anwen Marsh, Harrowmouth",
			Text = "The ones who went into the harbour swell. The mould loves salt water as much as it loves damp, and what builds up inside them is caustic and under pressure. When the body gives out, it bursts. Please understand that the person inside was gone long before. Don't stand near one, don't drag anyone through the puddle, and don't let it reach a casualty on the ground.",
		},
	},
	Howler = {
		Name = "Howler",
		Threat = "High",
		Description = "It stops, throws its head back and screams: everyone close by takes damage and blurred vision, and the scream calls more infected in. Focus fire to drop it fast, or keep your distance once it plants its feet.",
		Note = {
			Author = "Greta Imhof, ski instructor, Stellhorn",
			Text = "The voice is the first thing the Hush takes. With some of them it comes back, wrong, all at once. On the mountain you hear it across the whole valley, and then you hear the answers from every drift. The children call them the singers. I told them singers need an audience. So the grown-ups shoot the singer first, before the audience arrives.",
		},
	},
	Spitter = {
		Name = "Retcher",
		Threat = "High",
		Description = "It crouches at range and lobs gas, and the cloud keeps hurting anyone standing in it. A gas mask blocks the gas while its filter lasts; otherwise get out of the cloud and break line of sight before you shoot back.",
		Note = {
			Author = "Ruma Teral, boat keeper, Tamarind Ridge",
			Text = "In the village we know these by the cough before the throw. They sit low in the reeds with their throats swollen like frogs, and they spit the green breath at anything warm. My grandmother said never fight a smell. Get out of the cloud, go round, come back from where it isn't looking. Or wear the strangers' masks. The masks are very ugly, but they work.",
		},
	},
	Binder = {
		Name = "Binder",
		Threat = "High",
		Description = "It roots itself and lashes a tether onto a player, dragging them to a crawl; if they aren't freed within four seconds they are flung for 40 damage. Shoot the Binder itself to snap the tether, and bandage the bleeding its claws leave.",
		Note = {
			Author = "Senior Nurse Edda Kroll, Stellhorn Sanatorium",
			Text = "We had a patient who would not let go of her daughter's hand, even asleep. When the Hush takes the person, some of that grip stays. These ones hold on. The cords are their own sinews, grown long and grey. If one gets you, don't pull against it. Shout. Your friends must shoot the one holding, not the cord. And then, please, let someone bandage you.",
		},
	},
	Ripper = {
		Name = "Ripper",
		Threat = "Severe",
		Description = "It hunts heads: after a red flash it winds up and lunges, and the hit lands on the head hard enough to fracture it. Its claws make you bleed. Shoot it during the wind-up to cancel the lunge, and wear a helmet if you can buy one.",
		Note = {
			Author = "Peg Rook, cannery first-aider, Harrowmouth",
			Text = "The cannery had a filleting line. The fastest hands on it were the first to go quiet, and they came back fast. They look for your face. Always your face. There's a moment before they jump, a sort of red flinch, like they've just remembered something. That's your moment, not theirs. Shoot then. If you miss, duck. If you don't duck, the helmet was a good idea.",
		},
	},
	Brute = {
		Name = "Brute",
		Threat = "Severe",
		Description = "Huge and slow, it glows through a 3.5-second wind-up and then slams the ground, concussing everyone in reach: no jumping or reloading for 3 seconds. Get behind cover or out of reach while it glows; heavy staggers can break the wind-up, and it needs ten seconds before it can slam again.",
		Note = {
			Author = "Captain Esi Okoro, pilot, Tamarind Ridge",
			Text = "I've landed in crosswinds that hit softer than these things. They're the ones the mould has turned to plate and gristle, with shoulders like a truck cab. When they start to glow, that's your boarding call: leave. Don't be brave in the circle, be somewhere else. Then turn round and give it everything while it gets its breath back. Ten seconds. I've done whole checklists in ten seconds.",
		},
	},
	Leech = {
		Name = "Leech",
		Threat = "Extreme",
		Description = "It only appears on Veteran and Nightmare. It links the infected around it, giving them 80% damage resistance while the link holds. Kill it first, and parry its grab.",
		Note = {
			Author = "Dr. Hana Saal, Tamarind research camp",
			Text = "TR-114 behaves like one organism spread over many bodies, and the Leech is where that shows. Its tendrils reach the hosts around it, and they stop flinching, stop slowing, stop caring. I don't fully understand the mechanism. I do understand the remedy: find the one with the glowing threads on its back and kill it before anything else. If it reaches for you, block at the last moment. It hates that.",
		},
	},
	Stalker = {
		Name = "The Late Man",
		Threat = "Extreme",
		Description = "It comes for a squad that leaves the next beacon dark after the dark has risen. It cannot be killed: damage only staggers it. Power the next beacon to burn it away.",
		Note = {
			Author = "Tamsin Orrin, Kiln night dispatcher",
			Text = "Every crew learns one rule from me before they learn the radio codes: don't be late to the next light. The crews call what comes for the late ones the Late Man. Tall, slow, patient, wrapped in rags. The lamps hurt it, and nothing else does. I've had crews empty everything they carry into it and watch it stand up again. So don't fight it. Light the beacon. Then come home and tell me all about it.",
		},
	},
	Matriarch = {
		Name = "The Matriarch",
		Threat = "Catastrophic",
		Description = "The Low Tide boss, chained at the Ferry Slip: it spews brine in a cone, lobs sacs that home in on you, stomps out a shockwave you must jump, and raises water spouts and chain snares under your feet. Every 20% of its health it shrouds itself and three pustules grow round the slip. Burst them, or clear the wave that comes with them, to break the shroud.",
		Note = {
			Author = "Amos Kerrow, skipper of the Patience",
			Text = "Maud Kerrow ran the Harrowmouth ferry for thirty years and never once let me steer. When the Hush caught her, she chained herself at the slip so she couldn't follow anyone up into town. The tide did the rest: three weeks of salt and dark. The sick gathered round her like gulls round a trawler. If you meet her, she isn't Maud. Maud's on the tally board. Be quick about it.",
		},
	},
	Warden = {
		Name = "The Warden",
		Threat = "Catastrophic",
		Description = "The Cold Iron boss, awake in the Avalanche Gallery: it breathes a cone of scalding steam, hurls ice that homes in on you, stomps out a shockwave you must jump, and bursts steam vents and frozen snares from the ground. Every 20% of its health it freezes over and three pustules grow round the gallery. Destroy them, or clear the wave that comes with them, to crack it open.",
		Note = {
			Author = "Cpl. Annika Falk, Stellhorn Cordon",
			Text = "Major Konrad Lenz taught me to read a weather chart and never to send a message I didn't understand. He broke his own rule with Order Seven, so I keep it for both of us. The mould in his chest grew big enough to make its own heat, so the cold never put him to sleep. He walks the gallery like a sentry. If you see the two lights in his chest, don't stand in front of him. He'd tell you that too.",
		},
	},
	Bloom = {
		Name = "The Bloom",
		Threat = "Catastrophic",
		Description = "The Green Silence boss at the Mine Mouth: it sprays spores in a cone, flings pods that home in on you, stomps out a shockwave you must jump, and bursts spore vents and root traps beneath you. Every 20% of its health it closes up and three pustules grow round the mine mouth. Destroy them, or clear the wave that comes with them, to open it again.",
		Note = {
			Author = "Edmund Strake, Corvane site chief",
			Text = "Asset TB-1 is not a monster. It is a resource with a containment problem. It concentrates metal from low-grade ore at a fraction of the cost of smelting. The fatalities are regrettable and, frankly, a matter of procedure. If you encounter it, do not burn it, do not damage the crown, and do not listen to the camp physician. Report its condition to me. You will be compensated.",
		},
	},
}
