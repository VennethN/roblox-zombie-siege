--!strict
-- The bestiary of the Hollow: one entry per kind and boss (docs/CODE_CONTRACT.md "Story data").
-- Description is a factual gameplay hint (it matches the infected table in docs/DESIGN.md); Note is a
-- note by a character from one of the three campaigns. Plain data. Keys are the internal infected ids
-- (Config.Enemies); Name is what players see (docs/FANTASY.md "The Hollow").

return {
	Shambler = {
		Name = "Husk",
		Threat = "Low",
		Description = "The commonest of the Hollow: they walk, then lurch into a jog when they smell you, and their claws hit for little. They come in numbers and close in from every side outside the light. Headshots drop them fastest; keep moving so they can't box you in.",
		Note = {
			Author = "Hazel Abley, fish market ice house, Harrowmouth",
			Text = "We had a rule in the ice house: you can be sad about who they were later. When they come up the alley there's no later, just the next one. Most of them are slow, and they don't plan, and they never stop. You might know every face on that street. I did. Aim for the head and keep your feet moving. Grieve at breakfast.",
		},
	},
	Runner = {
		Name = "Ghoul",
		Threat = "Moderate",
		Description = "Lean and crouched, it sprints straight at you and swipes fast for light damage, but goes down to a few hits. Kill it early, before it reaches the line, because a pack arriving at once breaks a squad apart.",
		Note = {
			Author = "Jonas Ried, plough driver, Stellhorn",
			Text = "Some of them still run like they're late for the last sledge. You hear the snow squeak fast, then faster. Young ones, mostly. Fit people, before. They don't stop for anything, they just keep coming through you. I knocked one over with the plough board once, by accident, and felt bad about it for a week. Then another came. Don't wait for them to arrive. Strike when you hear the squeak.",
		},
	},
	Bloater = {
		Name = "Rotbelly",
		Threat = "Moderate",
		Description = "Slow and swollen with bile, it soaks up a lot of punishment. When it dies it bursts into a pool of acid that burns for about six seconds and finishes downed heroes fast. Kill it away from the squad, and never revive anyone inside the pool.",
		Note = {
			Author = "Anwen Marsh, town healer, Harrowmouth",
			Text = "The ones who went into the harbour swell. The Blight loves salt water as much as it loves damp, and what builds up inside them is caustic and under pressure. When the body gives out, it bursts. Please understand that the person inside was gone long before. Don't stand near one, don't drag anyone through the puddle, and don't let it reach anyone lying hurt on the ground.",
		},
	},
	Howler = {
		Name = "Banshee",
		Threat = "High",
		Description = "It stops, throws its head back and shrieks: everyone close by takes damage and blurred vision, and the shriek calls more Hollow in. Bring it down fast, or keep your distance once it plants its feet.",
		Note = {
			Author = "Greta Imhof, schoolmistress, Stellhorn",
			Text = "The voice is the first thing the Blight takes. With some of them it comes back, wrong, all at once. On the mountain you hear it across the whole valley, and then you hear the answers from every drift. The children call them the singers. I told them singers need an audience. So the grown-ups deal with the singer first, before the audience arrives.",
		},
	},
	Spitter = {
		Name = "Wretch",
		Threat = "High",
		Description = "It crouches at range and spits bile that bursts into a choking cloud, and the cloud keeps hurting anyone standing in it. An herb mask keeps the fumes out while its herbs last; otherwise get out of the cloud and break line of sight before you strike back.",
		Note = {
			Author = "Ruma Teral, boat keeper, Tamarind Ridge",
			Text = "In the village we know these by the cough before the spit. They sit low in the reeds with their throats swollen like frogs, and they spit the green breath at anything warm. My grandmother said never fight a smell. Get out of the cloud, go round, come back from where it isn't looking. Or wear the strangers' herb masks. The masks are very ugly, but they work.",
		},
	},
	Binder = {
		Name = "Wight",
		Threat = "High",
		Description = "Half shadow and wrapped in chains, it roots itself and lashes a chain onto a hero, dragging them to a crawl; if they aren't freed within four seconds they are flung for 40 damage. Strike the Wight itself to snap the chain, and bandage the bleeding its claws leave.",
		Note = {
			Author = "Sister Edda Kroll, Stellhorn Hospice",
			Text = "We had a patient who would not let go of her daughter's hand, even asleep. When the Blight takes the person, some of that grip stays. These ones hold on. Their chains are the Dark itself, gone cold and heavy. If one gets you, don't pull against it. Shout. Your friends must strike the one holding, not the chain. And then, please, let someone bandage you.",
		},
	},
	Ripper = {
		Name = "Ravager",
		Threat = "Severe",
		Description = "It hunts heads: after a red flash it winds up and lunges on bone claws, and the hit lands on the head hard enough to crack it. Its claws make you bleed. Strike it during the wind-up to cancel the lunge, and wear a helm if you can buy one.",
		Note = {
			Author = "Peg Rook, salthouse healer, Harrowmouth",
			Text = "The salthouse had a gutting table. The fastest hands on it were the first to go quiet, and they came back fast. They look for your face. Always your face. There's a moment before they jump, a sort of red flinch, like they've just remembered something. That's your moment, not theirs. Strike then. If you miss, duck. If you don't duck, the helm was a good idea.",
		},
	},
	Brute = {
		Name = "Troll",
		Threat = "Severe",
		Description = "Huge, slow and stone-skinned, it glows through a 3.5-second wind-up and then slams the ground, dazing everyone in reach: no jumping or reloading for 3 seconds. Get behind cover or out of reach while it glows; heavy staggers can break the wind-up, and it needs ten seconds before it can slam again.",
		Note = {
			Author = "Captain Esi Okoro, airship captain, Tamarind Ridge",
			Text = "I've flown through crosswinds that hit softer than these things. They're the ones the Blight has turned to stone and gristle, with shoulders like a hay cart. When they start to glow, that's your boarding call: leave. Don't be brave in the circle, be somewhere else. Then turn round and give it everything while it gets its breath back. Ten seconds. I've trimmed a whole airship in ten seconds.",
		},
	},
	Leech = {
		Name = "Soulleech",
		Threat = "Extreme",
		Description = "It only appears on Veteran and Nightmare. Its glowing tendrils link the Hollow around it, giving them 80% damage resistance while the link holds. Kill it first, and parry its grab.",
		Note = {
			Author = "Hana Saal, healer, Tamarind survey camp",
			Text = "The Blight behaves like one creature spread over many bodies, and the Soulleech is where that shows. Its tendrils reach the Hollow around it, and they stop flinching, stop slowing, stop caring. I don't fully understand how. I do understand the remedy: find the one with the glowing threads on its back and kill it before anything else. If it reaches for you, block at the last moment. It hates that.",
		},
	},
	Stalker = {
		Name = "The Pale Knight",
		Threat = "Extreme",
		Description = "It comes for a squad that leaves the next wardfire dark after the Dark has risen. It cannot be killed: damage only staggers it. Kindle the next wardfire to burn it away.",
		Note = {
			Author = "Tamsin Orrin, Kiln night dispatcher",
			Text = "Every hero learns one rule from me before they learn the stone-calls: don't be late to the next light. What comes for the late ones, we call the Pale Knight. Tall, slow, patient, armour like frost and nobody inside. Firelight hurts it, and nothing else does. I've had heroes empty everything they carry into it and watch it stand up again. So don't fight it. Kindle the wardfire. Then come home and tell me all about it.",
		},
	},
	Matriarch = {
		Name = "The Drowned Queen",
		Threat = "Catastrophic",
		Description = "The Low Tide boss, chained at the Ferry Slip: she spews brine in a cone, lobs sacs that home in on you, stomps out a shockwave you must jump, and raises water spouts and chain snares under your feet. Every 20% of her health she pulls the Dark round herself and three sacs grow round the slip. Burst them, or clear the wave that comes with them, to break the shroud.",
		Note = {
			Author = "Amos Kerrow, master of the Patience",
			Text = "Maud Kerrow ran the Harrowmouth ferry for thirty years and never once let me steer. When the Blight caught her, she chained herself at the slip so she couldn't follow anyone up into town. The tide did the rest: three weeks of salt and dark. The Hollow gathered round her like gulls round a trawler. If you meet her, she isn't Maud. Maud's on the tally board. Be quick about it.",
		},
	},
	Warden = {
		Name = "The Frost Giant",
		Threat = "Catastrophic",
		Description = "The Cold Iron boss, awake in the Avalanche Gallery: it breathes a cone of freezing mist, hurls ice that homes in on you, stomps out a shockwave you must jump, and bursts frost vents and frozen snares from the ground. Every 20% of its health it freezes over and three ice growths rise round the gallery. Destroy them, or clear the wave that comes with them, to crack it open.",
		Note = {
			Author = "Annika Falk, Stellhorn Watch",
			Text = "Captain Konrad Lenz taught me to read a weather glass and never to send a message I didn't understand. He broke his own rule with Order Seven, so I keep it for both of us. The cold should have put him to sleep. Instead the Blight in his chest burned, and the ice grew round it, and so did he. If you see the two lights in his chest, don't stand in front of him. He'd tell you that too.",
		},
	},
	Dragon = {
		Name = "Cindermaw",
		Threat = "Catastrophic",
		Description = "The Green Silence boss, the dragon under the Mine Mouth: she circles the wardfire, sweeps fire in a cone, rains fireballs that home in on you, lands with a shockwave you must jump, and lashes her tail on the ground. Every 20% of her health she climbs out of reach while three egg sacs of her brood swell round the mine mouth. Destroy them, or clear the wave that comes with them, to bring her back down.",
		Note = {
			Author = "Edmund Strake, Corvane Company factor",
			Text = "Claim 114 is not a monster. She is a resource with a containment problem. Where she sleeps, poor rock gives up its silver at a fraction of the cost of smelting. The deaths are regrettable and, frankly, a matter of procedure. If you encounter her, do not wake her, do not burn the brood, and do not listen to the camp healer. Report her condition to me. You will be compensated.",
		},
	},
}
