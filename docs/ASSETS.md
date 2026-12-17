# Asset contract for the grounded rebuild (Blender → game)

The rebuild turns Zombie Siege into a grounded first-person co-op survival shooter (see `docs/DESIGN.md`).
This file lists every new Blender-made model, animation and UI image, with the names, sizes, markers and
part names the game code relies on. The conventions of `docs/ASSET_CONTRACT.md` still hold (1 Blender
unit = 1 stud; Roblox (x, y, z) = Blender (x, z, -y); weapon frame with `Grip` at the origin, forward
+Y, up +Z; markers are 0.12-stud cubes the game hides). Old models and animations stay uploaded; the
game simply stops using the sci-fi ones.

Style: grounded, worn, believable. Gunmetal, black polymer, oiled wood, olive and tan canvas, rust,
chipped paint. No sci-fi glow on weapons. No real brand names, logos, insignia, flags or text. No gore
(no blood, open wounds or bones). Medical items use green or white plus signs, never a red cross.

## Generated styles

The FBX files carry no textures, so the game colours each part. Every model's parts get a material key
from this table; the Blender exporter writes `src/shared/Generated/ModelStyles.luau`:

```lua
return { ["R7"] = { Receiver = { 46, 48, 50, "Metal" }, Stock = { 92, 58, 32, "Wood" }, ... }, ... }
```

(part name → sRGB 0-255 and a Roblox `Enum.Material` name). Both places use the 2022 material set
(`MaterialService.Use2022Materials` in the project files), where SmoothPlastic reads as a toy under Future
lighting, so no key maps to it. Material keys and their Roblox material (`ROBLOX_MATERIAL` in
`blender/scripts/props_grounded.py`):

| Key | Use | Roblox material |
| --- | --- | --- |
| gunmetal, steel, blued | receivers, barrels, slides | Metal |
| polymer | grips, stocks, mags, cases, pads | Plastic (matte, fine grain) |
| rubber | recoil pads, fenders, cables, mask, goggle frames | Rubber |
| wood | furniture, handles, crates | Wood |
| canvas, cloth, webbing | slings, pouches, bags, kits | Fabric |
| leather | grips, straps | Leather |
| paint | painted steel: helmets, cans, housings, hulls, axe head | Metal |
| plate | armour plates, hard cases | Plastic |
| concrete, sandbag | props | Concrete / Fabric |
| glass, lens | optics, lamps | Glass |
| glow | lamp lenses, LEDs, indicator lights only | Neon |
| organic | infected flesh, sacs, sinew, kelp | Leather |

A few finishes differ from their key (`FINISH_MATERIAL`, by finish name): the plus signs, shotgun shells,
the firefighter's composite helmet and the flare's tube are Plastic, the journal's paper Plaster, the
Matriarch's anchor and chain (`mt_rust`) CorrodedMetal; the infected's bone, horn, callus and barnacles are
Limestone, the Bloom's roots Wood, its fungal shelves and the Warden's frozen plates Slate.

Changing a material or a colour needs no upload: run the exporter on the existing `.blend`
(`blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/export_assets.py`), which rewrites
`ModelStyles.luau` and leaves the FBX and animation files alone when their content is unchanged.
`AssetLoader.luau` falls back to a guess by part name (Plastic for grips and stocks, Metal for the rest)
for parts the table doesn't list, and its part-built stand-ins use the same materials.

## Weapons (`assets/models/<Name>.fbx`, weapon frame)

Markers on every weapon: `Grip` (where the right hand holds), `Fwd` and `Up` (1 stud from Grip), plus
point markers:

- `Muzzle`: the tip of the barrel.
- `Sight`: the eye point for aiming down sights. It must sit on the sight line: s = 0 (centred over
  the bore), and the line from `Sight` along +Y (Fwd) must pass through the front sight post tip or the
  optic's reticle. For optics it is the centre of the rear lens; for iron sights the rear aperture.
- `Support`: where the left hand's palm centre goes (under the handguard, or wrapped round the
  pistol grip for pistols). For long guns keep it close to (0, 1.15, 0.08) (s, f, u) so the existing
  third-person `Commando_*` holds fit; anywhere within 0.3 studs of that is fine.
- `Eject`: the ejection port on the right side (where casings fly out).

Moving parts are separate objects with these exact names, so the first-person view model can animate
them: `Magazine` (detachable magazine or ammo box), `Slide` (pistol slide), `Bolt` (bolt handle /
charging handle), `Pump` (shotgun fore-end), `Cover` (LMG feed cover). Each moving part's origin should
be at its own centre.

| Model | Real-world type (no real names in game) | Length | Parts | Notes |
| --- | --- | --- | --- | --- |
| `P9` | 9 mm service pistol | 0.9 | Frame, Slide, Barrel, Magazine, Sights | Polymer frame, steel slide. `Support` under/left of the grip where the left hand wraps. |
| `Vesper` | compact 9 mm SMG, folding stock | 2.2 | Receiver, Barrel, Stock, Grip, Handguard, Magazine, Bolt, Sights | Straight or slightly curved 30-round mag. Iron sights (hooded front post, ring rear). |
| `R7` | 7.62 mm rifle with wooden furniture | 3.4 | Receiver, Barrel, Stock, Grip, Handguard, Magazine, Bolt, Sights | Classic curved magazine, wooden stock and handguard, gas tube. Iron sights. |
| `C5` | 5.56 mm carbine | 3.1 | Receiver, Barrel, Stock, Grip, Handguard, Magazine, Bolt, Optic, Lens | Collapsible stock, railed handguard, small closed red-dot optic (`Lens` part is the glass, the dot is a tiny `Glow` part at the reticle). |
| `Warden12` | pump-action 12 gauge | 3.6 | Receiver, Barrel, Tube, Stock, Pump, Sights | Wooden stock and pump, tube magazine under the barrel. No `Magazine`. Bead front sight. |
| `L308` | bolt-action .308 hunting rifle | 4.0 | Receiver, Barrel, Stock, Bolt, Scope, Lens, Magazine | Wooden stock, 4x scope (`Sight` at the scope's rear lens), bolt handle on the right. |
| `D10` | semi-auto .308 marksman rifle | 3.8 | Receiver, Barrel, Stock, Grip, Handguard, Magazine, Bolt, Scope, Lens | Polymer furniture, 20-round box magazine, 4x scope. |
| `Anvil` | belt-fed light machine gun | 3.9 | Receiver, Barrel, Stock, Grip, Handguard, Magazine, Cover, Bipod, Handle, Sights | `Magazine` is the ammo box under the receiver; `Cover` the feed cover on top; folded bipod; carry handle. |
| `FireAxe` | fire axe (two-handed melee) | 3.0 | Handle, Head, Edge | Red-painted head is fine (paint, not blood). `Grip` near the end of the handle; `Support` 1.2 up the handle. No Muzzle/Sight/Eject. |
| `Machete` | machete (one-handed) | 2.0 | Handle, Blade | `Grip` at the handle centre. |
| `Knife` | combat knife | 1.0 | Handle, Blade, Guard | |
| `Frag` | fragmentation grenade | 0.45 tall | Body, Lever, Pin | Thrown; origin at its centre, no markers. |
| `PipeBomb` | pipe bomb with end caps and tape | 0.7 | Pipe, Caps, Tape, Fuse | Thrown, origin at the centre. |
| `Flashbang` | stun grenade (cylinder) | 0.5 | Body, Lever | Thrown. |
| `Molotov` | bottle with a rag | 0.8 | Bottle, Rag | Thrown; `Bottle` is glass. |

## Class gear (worn kits, `assets/models/Kit_<Class>.fbx`)

One kit per class, built like the existing `Armor_<Hero>` sets (one part per R15 body part, named after
it: Head, UpperTorso, LowerTorso, LeftUpperArm, ..., plus optional extra parts named
`<BodyPart>_<Anything>` that belong on that body part, for example `UpperTorso_Pack`). Modelled round the
blocky R15 rest pose with markers `Grip` at the origin, `Fwd` 1 stud forward and `Up` 1 stud up. The
`Head` piece must cover the whole head (balaclava, helmet, goggles or mask), because the game hides the
avatar's face and hats under it. Hands and feet stay bare (the avatar's own show).

| Kit | Class | Look |
| --- | --- | --- |
| `Kit_Rifleman` | Rifleman | Olive drab: combat helmet with goggles over a balaclava, plate carrier with magazine pouches, knee pads. |
| `Kit_Medic` | Field Medic | Light grey and white: soft cap over a balaclava with a clear face shield, vest with green plus patches, big medical backpack (`UpperTorso_Pack`). |
| `Kit_Scout` | Scout | Dark green and brown: hood over a scarf mask and goggles, light chest rig, ghillie-like cloth strips on the shoulders, rangefinder on the hood. |
| `Kit_Breacher` | Breacher | Black and dark grey: heavy helmet with a full face guard, thick plate carrier, shoulder pads, shotgun shell bandolier. |
| `Kit_Gunner` | Gunner | Tan and brown: bump helmet with ear defenders over a balaclava, bulky vest with ammo box pouches, large pack. |
| `Kit_Vanguard` | Vanguard | Worn firefighter style in charcoal and hi-vis yellow stripes: fire helmet with visor over a respirator mask, heavy coat torso, gauntlet-style gloves are NOT modelled (hands bare). |

## Class gadgets and run props (anchored props, origin at the bottom centre, front = the contract's forward)

| Model | Size (studs) | Parts | Notes |
| --- | --- | --- | --- |
| `TraumaStation` | 2.4 wide × 3.2 tall | Case, Legs, Lamp, Glow, Plus | Open field medical case on folding legs with a small green lamp (`Glow`) and white plus signs. |
| `MedPack` | 1.0 × 0.6 × 0.5 | Bag, Plus | Thrown medical bag (the Medic's heal canister): origin at its centre. |
| `Tripwire` | 1.2 × 1.0 tall | Body, Legs, Spool, Glow | Directional mine box on scissor legs with a wire spool and a tiny red `Glow` LED. No lettering. |
| `Flare` | 0.8 long | Stick, Cap, Glow | Road flare; `Glow` is the burning tip. Origin at the centre. |
| `AmmoCrate` | 2.6 × 1.6 × 1.4 | Crate, Lid, Latches, Rounds | Olive crate with the lid open showing ammo boxes. |
| `SandbagWall` | 10 wide × 4 tall × 2 deep | Bags, Post_L, Post_R | Curved stack of sandbags (about 3 rows) between two posts. |
| `Beacon` | 3 × 3 base, 11 tall | Base, Battery, Mast, Lamp, Glow, Antenna, Cable | Portable light-and-signal tower: tripod mast, big lamp head with `Glow` lens, battery box at the foot, whip antenna. The game lights the `Glow` when the beacon is powered. |
| `SupplyCache` | 4 × 3 × 2.6 | Crate, Lid, Straps, Lamp, Glow, Goods | Military supply crate with the lid propped open, straps, goods inside, a small camp lamp clipped to it. |
| `RadioSet` | 1.8 × 1.2 × 1.4 | Body, Handset, Antenna, Dial, Glow | Field radio on a small crate; `Glow` is the dial light. |
| `JournalNote` | 0.9 × 0.1 × 1.2 | Board, Paper, Clip | Clipboard with papers (blank, no text). Origin at the bottom centre lying flat; the game props it up. |
| `Pustule` | 2.2 wide × 3 tall | Stalk, Sac, Glow | Organic growth on a stalk with a sickly glowing sac (`Glow`, pale yellow-green). Boss shroud node. |
| `EvacBoat` | 30 long | Hull, Cabin, Glass, Mast, Rail, Lamp, Glow | Small fishing trawler / harbour tug for the Low Tide campaign's evac. Nose towards +Y. |

## Animations (`assets/animations/<Name>.rbxmx`, keys as in docs/ASSET_CONTRACT.md)

Third-person animations for other players, bots and the infected. Long guns keep using
`Commando_Hold/ADS/Fire/Reload/Sprint`; the fire axe uses `Vanguard_Hold/Swing1/Swing2/Swing3`;
throws use `Gunslinger_Throw`; deployables use `Deploy_Crouch`; downed and revive keep `Downed`/`Revive`.

| Name | Length | Loop | Priority | Keys | Notes |
| --- | --- | --- | --- | --- | --- |
| Pistol_Hold | 1.0 | yes | Action | Upper | Two-handed isosceles grip at chest height, pistol level and pointing ahead; left hand wraps the right. |
| Pistol_Fire | 0.15 | no | Action3 | Arms | Small upward kick of both forearms. |
| Pistol_Reload | 1.4 | no | Action3 | Upper | Mag out (left hand drops it), new mag from the left hip, slap in, rack the slide. |
| Pistol_Sprint | 0.8 | yes | Action | Upper | Pistol low and close to the chest, muzzle down. |
| Melee1H_Hold | 1.0 | yes | Action | Arms | One-handed blade held ready at the right side, left hand loose forward. |
| Melee1H_Swing1 | 0.45 | no | Action2 | Upper | Forehand diagonal slash right→left. Impact 0.18. |
| Melee1H_Swing2 | 0.45 | no | Action2 | Upper | Backhand slash left→right. Impact 0.18. |
| Melee1H_Heavy | 0.8 | no | Action2 | Upper | Big overhead chop. Impact 0.45. |
| Crouch_Idle | 1.0 | yes | Movement | Legs + LowerTorso | LowerTorso down about 1.1 studs, knees bent, feet flat. Upper body untouched. |
| Crouch_Walk | 0.9 | yes | Movement | Legs + LowerTorso | Crouched walk cycle. |
| Slide | 0.7 | no | Action4 | Full | Feet-first slide: lean back, leading leg out, trailing leg tucked, LowerTorso about 1.6 studs down. |
| Use_Bandage | 1.8 | no | Action3 | Upper | Wrap a bandage round the left forearm. |
| Use_Syringe | 0.8 | no | Action3 | Upper | Jab into the thigh. |
| Use_Medkit | 2.0 | yes | Action3 | Full | Kneeling, working on the left arm and torso. |
| Shove_Kick | 0.6 | no | Action3 | Full | Front kick. Impact 0.25. |
| Rally_Shout | 1.0 | no | Action3 | Upper | Fist raised, chest out, head back. |
| Infected_Run | 0.6 | yes | Movement | Full | Frantic sprint, arms flailing behind. |
| Infected_Scream | 1.2 | no | Action2 | Upper | Head thrown back, arms out, chest forward (the Howler). Release 0.45. |
| Infected_Lunge | 0.6 | no | Action2 | Full | Low pounce with both claws forward. Impact 0.3. |
| Infected_Stagger | 0.5 | no | Action3 | Upper | Rocked back by a hit. |
| Brute_Windup | 1.0 | no | Action2 | Full | Both fists raised high, leaning back (an interruptible slam). Impact 0.85. |
| Brute_Charge | 0.7 | yes | Movement | Full | Head-down charge. |
| Shellback_Curl | 1.0 | yes | Action2 | Full | Curled up in a ball, back up. |
| Boss_Roar | 1.6 | no | Action2 | Full | Huge roar, arms wide. |
| Boss_Spew | 1.4 | no | Action2 | Full | Leans forward and spews from the mouth in a cone (fire/bile/spores). Impact 0.5–1.2. |
| Boss_Stomp | 1.2 | no | Action2 | Full | Lifts one leg and stamps, sending a ground shockwave. Impact 0.7. |
| Binder_Tether | 1.0 | yes | Action2 | Upper | Rooted stance, both arms forward pulling an invisible line hand over hand. |
| Leech_Link | 1.2 | yes | Action2 | Upper | Arms spread, head tilted back, swaying (channelling a link to nearby infected). |
| Stalker_Walk | 1.4 | yes | Movement | Full | Slow, long-legged, unhurried stalk with the head tilted. |

## UI images (`assets/ui/<Name>.png`, 256 × 256, transparent background)

Grounded style: desaturated render, soft rim light, thin dark outline (the existing `ui_post.py` look,
without coloured glow).

- Class portraits: `Portrait_Rifleman`, `Portrait_Medic`, `Portrait_Scout`, `Portrait_Breacher`,
  `Portrait_Gunner`, `Portrait_Vanguard` (helmeted head-and-shoulders busts in each kit).
- Item icons `Item_<Model>` for every weapon, melee and throwable above, plus `Item_Bandage`,
  `Item_TraumaPad`, `Item_Splint`, `Item_Medkit`, `Item_Adrenaline`, `Item_Lifeline`, `Item_LightVest`,
  `Item_HeavyVest`, `Item_Helmet`, `Item_GasMask`, `Item_AmmoBox` (small models made just for the icons
  are fine; they don't need FBX exports).
- Ability icons `Ability_<Name>`: FragGrenade, AdrenalShot, MedPack, TraumaStation, Tripwire, Flare,
  PipeBomb, Flashbang, AmmoCrate, SandbagWall, Shove, Rally.
- Codex portraits `Codex_<Enemy>`: Shambler, Runner, Bloater, Howler, Spitter, Binder, Ripper, Brute,
  Leech, Stalker, and the three bosses `Codex_Matriarch`, `Codex_Warden`, `Codex_Bloom` (silhouette-heavy,
  menacing, no gore). Render them from the infected rigs below.
- Fantasy turn (see "Fantasy throwables and UI images" at the end): the hero portraits `Portrait_<Hero>`, the heroes'
  skill icons `Ability_<Id>`, and the item icons above for the remedies, armour, mask, ammo and throwables, redone
  under the same names to show the fantasy items (`Item_Bandage` and `Item_Splint` stay).

## The Hollow's look (R15 rigs built by the game, plus Blender gear) and the dragon

The game builds every kind of the Hollow (docs/FANTASY.md; the code calls them the infected) as an R15 rig with
its Enemies.luau body colours, materials and a face of sunken sockets with an ember in each (`NpcFactory`, then
`InfectedService`). Blender adds a gear set per kind, one FBX each, built like the kits (pieces named after the R15
part they sit on, rest pose, `Grip`/`Fwd`/`Up` markers at the feet). Weathered dark fantasy, not horror: torn
cloth and hoods, rusted armour scraps, leather, stone plates and horns, spectral chains, pale steel; small `Glow`
pieces for eyes, embers and weak points. No blood or open wounds.

| Model | Kind (shown as) | Look |
| --- | --- | --- |
| `Inf_Shambler` | Shambler (Husk) | A hollowed villager or soldier: tattered hood, torn tabard, a rusted pauldron on a strap, a scrap of breastplate, rag wraps, a rope belt. |
| `Inf_Runner` | Runner (Ghoul) | Lean and fast: a ragged mane, a knobbled spine, rag wraps, dark claws, shin wraps. |
| `Inf_Bloater` | Bloater (Rotbelly) | The swollen bile sac with glowing veins (`UpperTorso_Sac`), cinched by leather bands with iron buckles; a sackcloth hood. |
| `Inf_Howler` | Howler (Banshee) | Gaunt: the long dropped jaw and cold-lit throat, a grave veil from the crown to the waist, lank hair. |
| `Inf_Spitter` | Spitter (Wretch) | Hunched under a sackcloth cowl and mantle, bile sacs at the throat and shoulders, cracked lips. |
| `Inf_Binder` | Binder (Wight) | Half-spectral (the rig's skin is ForceField): a deep torn hood and cloak, chains round the chest and forearms, a length hanging from the right hand, spectral light in the links. |
| `Inf_Ripper` | Ripper (Ravager) | Bone claws and a spined back, a hide mantle with fur, a bony brow. |
| `Inf_Brute` | Brute (Troll) | Stone plates (shoulders, forearms, back), horns, tusks, moss; scaled 1.5x. |
| `Inf_Leech` | Leech (Soulleech) | Glowing tendrils from the back, a hood and a robe. |
| `Inf_Stalker` | Stalker (the Pale Knight) | Pale tarnished plate: a closed great helm with a cold eye slit (`Glow_Head`), a torn plume, cuirass, gorget, layered pauldrons, vambraces, faulds, greaves, a long tattered cape; scaled 1.3x. |
| `Boss_Matriarch` | Matriarch (the Drowned Queen) | Bloated and barnacled with kelp hair and an anchor chain, crowned in tarnished gold and coral with sea-pearls (`Glow_Head`), a waterlogged mantle. Scaled 2.8x. |
| `Boss_Warden` | Warden (the Frost Giant) | Rime-crusted iron plates and frost cores (`Glow_UpperTorso`) over furs, a horned iron helm, a frosted beard hung with icicles. Scaled 2.8x. |
| `Boss_Dragon` | Dragon (Cindermaw) | Not gear: the whole dragon (below). |

**`Boss_Dragon` (Cindermaw).** A wyvern of rigid parts for the game's procedural rig
(`src/match/client/Controllers/DragonRig.luau`), about 48 studs from snout to tail and 52 across the wings, in the
rest pose round DragonRig's joints: wings spread flat, neck rising forward at 40°, tail straight back, hind legs
standing. One mesh per segment, named exactly `Torso`, `Hips`, `Neck1`-`Neck3`, `Head`, `Jaw`, `Tail1`-`Tail5`,
`WingL1`-`WingL3`, `WingR1`-`WingR3`, `LegL1`, `LegL2`, `LegR1`, `LegR2`; extra pieces `<Segment>_<Piece>`
(`WingL1_Membrane`, `Torso_Belly`, `Neck2_Spines`, `Head_Horns`, `Head_Teeth`, `Jaw_Teeth`, `WingR2_Claw`,
`LegL2_Claws`, `Tail5_Blade`, ...) and glow pieces `Glow_Head` (eyes), `Glow_Jaw` (the ember in its throat),
`Glow_Torso` (cracks in the chest). A 0.12-stud marker `J_<Segment>` at each joint (where the game puts the
segment's Motor6D) and `Grip`/`Fwd`/`Up` on the ground under the body. Dark basalt scales (Slate), a warm bone
belly (Sandstone), smoke-dark membranes (Leather), bone horns (Limestone), ember glow.

## Priorities

Tier 1 (the game needs these first): all weapons, melee and throwables; the six kits; the class gadgets
and run props; the animations; item, ability and portrait icons. Tier 2: the infected accessories,
codex portraits and `EvacBoat`.

## Notes from building them

Built by `blender/scripts/props_grounded.py` (weapons, melee, throwables), `kits_grounded.py`,
`gadgets_grounded.py` and `anim_grounded.py`; review sheets are `assets/previews/sheet_grounded_*.png`,
`sheet_kits.png` and `ui_sheet_grounded.png`.

- **`PistolGrip`, not `Grip`.** The pistol-grip part of Vesper, R7, C5, D10 and Anvil is named `PistolGrip`:
  `Grip` is the marker at the hand, and two objects can't share the name (Blender renamed one `Grip.001`, and
  the game's marker search would be ambiguous).
- **Extra parts** (they only need a colour from ModelStyles): `Pad` (rubber recoil pad) on Warden12 and L308,
  `Belt` (the rounds from the ammo box into the feed tray) on Anvil, `Glow` (the red dot, at the reticle) and
  `Lens` on C5, `Supplies` (dressings in the open case) on TraumaStation, `Crate` (the box under the radio) on
  RadioSet. Kits use `<BodyPart>_<Anything>` extras as specified.
- The P9's `Sights` sit on the slide: move them with `Slide`. Moving parts (`Slide`, `Magazine`, `Bolt`,
  `Pump`, `Cover`) have their origin at their own centre; every other part's origin is the model origin.
- **Sight lines** (measured): the line from `Sight` along +Y passes through the front post tip, bead or
  reticle of every gun with 0.000 error. C5 and D10 have their optic axis at u 0.72, where `Commando_ADS`
  puts the eye; the others sit lower (R7 0.53 with an AK-style rear notch far forward at f 0.83, Vesper 0.625,
  Warden12 0.395 bead over a low vent rib, L308 0.47 low hunting scope, Anvil 0.64), so in third-person ADS
  those guns ride up to 0.33 studs below the eye.
- **Support**: every long gun's `Support` is within 0.1 of (0, 1.15, 0.08); in `Commando_Hold`/`Commando_ADS`
  the left hand is 0.02-0.10 studs from it. The P9's `Support` (-0.13, -0.02, -0.06) is the palm point for a
  real-sized hand; `Pistol_Hold` puts the blocky 1-stud left hand block 0.36 from it, beside and under the
  right hand (fingers forward and down, palm against it), because two 1-stud blocks can't share a palm point.
  The fire axe's `Support` (1.2 up the handle) is not where `Vanguard_Swing3` puts the left hand (both hands
  close together on the grip, as for the buster sword): 1.18 away at the impact key.
- Throwables: Frag, Flashbang and Molotov stand upright (+Z); PipeBomb lies along +Y with the fuse forward;
  the Flare lies along +Y with the burning tip (`Glow`) forward.
- Kit heads: `Head` is a 1.3-stud wrap (0.1 bevel) so the corners of a 1.2 head never poke through; helmets
  and caps are rounded boxes (superellipsoids) rather than domes, for the same reason.
- AmmoCrate is about 1.7 tall with its lid propped at 30° (the contract says 1.6); RadioSet's antenna is a
  short stub, 1.4 tall overall.
- **Animations**: `Crouch_Idle`/`Crouch_Walk` key "Legs" (LowerTorso and the six leg joints). The crouch
  lowers LowerTorso 1.1 and moves it 0.3 back so both soles stay flat under the body (blocky shins otherwise go
  through the floor). `Crouch_Walk` covers about 1.7 studs per cycle at speed 1 (scale the track speed with
  the walk speed). `Slide` drops LowerTorso 1.57; its tucked leg lies on the ground under the leading one.
  `Boss_Spew`'s impact is 0.5 (the spew runs 0.5-1.2). `Infected_Scream`'s release time is stored as its
  impact (0.45). Every Full and Legs key keeps the feet on the ground and nothing below it
  (`blender/tools/check_grounded_anims.py`).
- UI: `Portrait_Medic` and `Portrait_Vanguard` now hold the grounded class portraits; the sci-fi images stay
  uploaded, their ids kept in `assets/manifest.json` under `previous_ids`.

### Second batch: infected accessories and the evac boat

Built by `blender/scripts/infected_grounded.py` (the eleven `Inf_*`/`Boss_*` sets) and `boat_grounded.py`
(`EvacBoat`), both registered into `props.py`; review sheets are `assets/previews/sheet_grounded_infected_gear.png`
(every set on the blocky rig at its `Enemies.luau` scale, colours and glow, five views, then silhouettes of the
whole roster at game scale) and `sheet_grounded_evacboat.png` (`render_grounded.py -- infected lineup boat`, then
`compose_grounded.py gear boat`).

- **Piece names.** Every piece starts with the R15 part it sits on (hands included: `RightHand_Claw`,
  `LeftHand_Fingers`); `AssetLoader.mountKit` drops anything else. A glow piece must be named exactly
  `Glow_<Part>` (`Glow_UpperTorso`, `Glow_Head`): `Glow_UpperTorso_Veins` would be dropped, so each body part has at
  most one glow piece. No piece is named plain `Head`, so mounting never hides the head's decals or hats.
  InfectedService recolours every `Glow` piece with the kind's `Glow` (bosses) or `Eyes` colour; the Blender
  finishes use the same colours. The pieces named in the table above are all there; the extras are:

  | Set | Tris | Pieces |
  | --- | --- | --- |
  | `Inf_Bloater` | 3684 | `UpperTorso_Sac` (belly, swollen chest and back), `LowerTorso_Sac`, `Glow_UpperTorso` and `Glow_LowerTorso` (acid veins and blisters), `UpperTorso_Neck` (fat roll), `<Side>UpperArm_Swell`, `<Side>LowerArm_Swell` |
  | `Inf_Howler` | 1774 | `Head_Jaw` (the lower jaw dropped to mid-chest, with teeth), `Head_Maw` (the dark open mouth), `Glow_Head` (glowing throat), `Head_Skull` (a swollen, lumpy cranium), `UpperTorso_Throat` |
  | `Inf_Spitter` | 3200 | `UpperTorso_Sacs` (sacs round the neck, a big one behind it), `<Side>UpperArm_Sacs` (shoulders, the left bigger), `Head_Lips` (a cracked, pursed spout of lips), `Glow_Head` (glowing throat), `Glow_UpperTorso`, `Glow_<Side>UpperArm` (gas pores) |
  | `Inf_Binder` | 3274 | `<Side>LowerArm_Coil` (three sinew strands and five hanging tendrils each), `Glow_<Side>LowerArm` (knots), `UpperTorso_Hump`, `UpperTorso_Ridge` (vertebrae) |
  | `Inf_Ripper` | 1720 | `<Side>Hand_Claw` (three bone blades each), `UpperTorso_Spines`, `LowerTorso_Spines`, `<Side>LowerArm_Spur` (elbows), `<Side>UpperArm_Spikes` (shoulders) |
  | `Inf_Brute` | 3988 | `<Side>UpperArm_Plate`, `<Side>UpperArm_Callus` (horned knobs), `<Side>LowerArm_Plate` (plated forearm clubs with knuckle studs), `UpperTorso_Plates` (back), `UpperTorso_Mass` (hunched muscle behind the head), `Head_Brow` |
  | `Inf_Leech` | 3272 | `UpperTorso_Tendrils` (eight), `UpperTorso_Pad` (the fleshy pad they grow from), `Glow_UpperTorso` (tips and nodes) |
  | `Inf_Stalker` | 3568 | `Head_Hood` (open at the face, so the eyes show), `UpperTorso_Shroud`, `<Side>UpperArm_Shroud`, `<Side>Hand_Fingers` |
  | `Boss_Matriarch` | 5652 | `UpperTorso_Bloat`, `LowerTorso_Bloat`, `UpperTorso_Barnacles`, `<Side>UpperArm_Barnacles`, `Head_Barnacles`, `Head_Kelp` (kelp hanging from the head like hair), `UpperTorso_Kelp`, `<Side>LowerArm_Kelp`, `UpperTorso_Chain` (shoulder to hip and round the back), `UpperTorso_Anchor` (on the back), `Glow_UpperTorso` |
  | `Boss_Warden` | 5878 | `UpperTorso_Plates` (a ribcage round the cores, banded back), `Glow_UpperTorso` (the two heat cores, one above the other), `UpperTorso_Ice`, `<Side>UpperArm_Plate`/`_Ice`, `<Side>LowerArm_Plate`/`_Ice`, `<Side>LowerLeg_Plate`, `Head_Plate`, `Head_Ice` |
  | `Boss_Bloom` | 5840 | `Head_Cap`, `Head_Stalks` (six pod husks on stalks round the head), `Head_Crown` (their peeled-back flaps), `Glow_Head` (the spores), `UpperTorso_Shelves`, `<Side>UpperArm_Shelves`, `<Side>LowerArm_Roots`, `<Side>LowerLeg_Roots` (spreading on the ground at the feet) |

  (`<Side>` is `Right` and `Left`.)
- **Materials.** Organic pieces use the `organic` key (Slate). Exceptions, where the look needs them: the Leech's
  tendrils and the Warden's ice use `glass` (the game makes Glass parts 0.45 transparent, which gives the
  "translucent" look), the Matriarch's chain and anchor use `steel` in a rust colour (Metal), and the Stalker's
  shroud uses `cloth` (Fabric).
- **What an accessory can't do.** The Howler's "thin arms" and the Stalker's "thin" body can't be made by adding
  pieces to the game's R15 rig (the arms keep their size); the Howler reads by its head instead (swollen cranium,
  dropped jaw, glowing maw, throat sac) and the Stalker by its height (Scale 1.3), hood and fingers.
- **Hit zones.** Mounted pieces are hittable with the zone of their body part, so the Howler's skull and jaw and the
  Bloom's crown count as `Head`, the big torso pieces (sacs, bloat, shelves) as `Torso` and claws, coils and
  fingers as `Limb`.
- **EvacBoat** (5508 tris) is a 30-stud trawler (beam 9.8, 14.2 tall): `Hull`, `Deck`, `Cabin`, `Glass`, `Mast`,
  `Rail`, `Lamp`, `Glow`, plus `Fenders` (tyres and rubbing strakes), `Gear` (stern gantry, net drum, winch,
  hatch, bollards) and the sidelights `NavPort` (red) and `NavStarboard` (green), which glow in their own colours
  because their names don't contain `Glow` (every `Glow` part of the boat is lit warm white by AssetLoader).
  Its origin is on the waterline amidships, not at the bottom centre like the other props: the hull draws 1.57
  below it. A `Pivot` marker cube sits at the origin (AssetLoader turns it into an attachment named `Pivot` on the
  hull). Like every prop, the bow points along Blender +Y, so the FBX has it at -Z (checked from the file's own
  vertices on the review sheet).
- **Measured on a real server (uploaded models, `AssetLoader.placeProp` with a CFrame looking along -Z):** the
  importer turns every uploaded prop without markers 180 degrees about Y (a rotation, not a mirror). The boat's
  cabin and mast come in 3.4-3.7 studs behind the pivot and its port light on the +X side, and the first batch's
  `RadioSet` dial, `SupplyCache` lamp, `TraumaStation` lamp and `Tripwire` spool are turned round the same way. So
  props face away from the CFrame's LookVector; weapons, kits and the infected sets are not affected, because
  `normaliseFramed` re-orients them from their `Fwd` markers (the mounted gear checks out front and back). Also,
  `AssetLoader.normaliseProp` moves an uploaded prop's pivot to its bounding-box bottom, so the uploaded boat's
  keel sits on the water (it rides 1.57 high; the `Pivot` attachment is 1.57 above the model's pivot). The
  part-built stand-in is right on both counts. **Handled in the loader since:** `AssetLoader.normaliseProp` turns
  every uploaded prop half a turn about Y and uses a `Pivot` attachment, when a model has one, as its pivot. On a
  real server the boat's cabin and mast now sit 3.4-3.7 studs ahead of the pivot with the hull 1.57 below it,
  and the supply cache's lamp and the radio's dial face the LookVector.
- **Uploaded models are nested:** after `InsertService:LoadAsset` the pieces sit in a child Model named after the
  upload (`ZombieSiege_Inf_Bloater`), not directly in the model. The game's code finds them with `GetDescendants`,
  but `tests/check_infected.luau`'s gear step looks them up with a non-recursive
  `kit:FindFirstChild("UpperTorso_Sac")`. As run (`tools/run_luau.py`), the uploads aren't loaded yet when that step
  runs (in a fresh server `Bootstrap.start` first waits up to 20 s for players before `AssetLoader.init`; the roster
  reports `gear false`), so it mounts its own stand-in and passes. With the uploads loaded first, every kind mounts
  its accessory (`gear true`) and that lookup fails. **Handled since:** the test now loads the uploads first and
  looks pieces up recursively; on a real server all 8 sets load and the uploaded Bloater sac sits 0.98 studs
  from the torso, welded, with its glow pieces lit.

### Third batch: the Hollow (fantasy gear) and the dragon Cindermaw

Built by `blender/scripts/hollow_grounded.py` (the gear sets) and `dragon_grounded.py` (`Boss_Dragon`), registered
over the second batch's sets of the same names (`infected_grounded.py` imports `hollow_grounded.py` last, so the
full build, `blender/build_all.sh`, includes them). Where an earlier set already had the right shape it is rebuilt
by the old builder, recoloured and dressed with new pieces (the Rotbelly's sac, the Banshee's jaw, the Wretch's
sacs, the Ravager's claws and spines, the Troll's plates, the Soulleech's tendrils, the Drowned Queen's bloat,
barnacles, kelp and chain, the Frost Giant's plates, cores and ice). Review sheets: `assets/previews/sheet_hollow_gear.png`
(every set on the rig in five views, then silhouettes) and `sheet_hollow_dragon.png` (the dragon in the game's own
procedural poses, three views each, a Husk beside it for scale). Only these sets, without rebuilding everything:

```bash
blender -b --factory-startup -P blender/scripts/build_hollow.py           # -> blender/build/hollow_assets.blend
blender -b blender/build/hollow_assets.blend -P blender/scripts/export_hollow.py   # FBX + build/hollow_styles.json
lune run blender/tools/dragon_poses.luau > blender/build/dragon_poses.json        # DragonRig's poses for the renders
blender -b blender/build/hollow_assets.blend -P blender/scripts/render_hollow.py  # [-- gear lineup dragon]
python3 blender/scripts/compose_hollow.py
```

`export_hollow.py` writes the FBX files but not `src/shared/Generated/ModelStyles.luau` (the full export does, for
every set: run `SKIP_RENDER=1 blender/build_all.sh` (or `build_scene.py` then `export_assets.py`) before uploading,
or the new pieces are coloured by AssetLoader's guess).

| Set | Tris | Pieces |
| --- | --- | --- |
| `Inf_Shambler` | 2827 | `Head_Hood`, `UpperTorso_Tabard` (front and back panels torn into strips), `LeftUpperArm_Pauldron` (rusted, riveted), `UpperTorso_Strap`, `UpperTorso_Plate` (a scrap of breastplate), `RightLowerArm_Wraps`, `LowerTorso_Belt` (rope, a knot and hanging ends) |
| `Inf_Runner` | 2396 | `Head_Mane`, `UpperTorso_Spine` (vertebrae with spurs), `UpperTorso_Rags`, `<Side>Hand_Claws`, `<Side>LowerLeg_Wraps` |
| `Inf_Bloater` | 5326 | the second batch's nine pieces recoloured, plus `UpperTorso_Bands`, `UpperTorso_Buckles`, `Head_Hood` |
| `Inf_Howler` | 2154 | `Head_Jaw`, `Head_Maw`, `Glow_Head` kept; `Head_Veil`, `UpperTorso_Shroud`, `Head_Hair` (the swollen skull and throat sac are gone) |
| `Inf_Spitter` | 4635 | the sacs, lips and glows kept; `Head_Cowl`, `UpperTorso_Mantle`, `UpperTorso_Rope` |
| `Inf_Binder` | 8144 | `Head_Hood`, `UpperTorso_Cloak`, `UpperTorso_Chains` (chest and waist), `<Side>LowerArm_Chains` (the right one with a hanging length), `Glow_UpperTorso`, `Glow_<Side>LowerArm` |
| `Inf_Ripper` | 2492 | the claws, spines, spurs and spikes kept (bone); `UpperTorso_Mantle` (hide), `UpperTorso_Fur`, `Head_Brow` |
| `Inf_Brute` | 5004 | the plates, calluses and mass kept (stone); `Head_Horns`, `Head_Tusks`, `UpperTorso_Moss` |
| `Inf_Leech` | 4912 | the tendrils, pad and glow kept; `Head_Hood`, `UpperTorso_Robe` |
| `Inf_Stalker` | 6814 | `Head_Helm`, `Glow_Head` (the eye slit), `Head_Plume`, `UpperTorso_Cuirass`, `UpperTorso_Gorget`, `<Side>UpperArm_Pauldron`, `<Side>LowerArm_Vambrace`, `LowerTorso_Faulds`, `<Side>LowerLeg_Greave`, `UpperTorso_Cape` |
| `Boss_Matriarch` | 7096 | the second batch's thirteen pieces, plus `Head_Crown`, `Head_Coral`, `Glow_Head` (pearls), `UpperTorso_Mantle` |
| `Boss_Warden` | 8486 | the plates, cores, ice, gauntlets and greaves kept (`Head_Plate` and `Head_Ice` dropped); `Head_Helm`, `Head_Horns`, `Head_Beard`, `Head_Icicles`, `UpperTorso_Furs` |
| `Boss_Dragon` | 13844 | 22 segments, 32 extra pieces (6 membranes, belly scutes, spines, horns, teeth, claws, the tail blade, 3 glows), 22 `J_` markers and the frame markers |

- **Materials.** New finishes `hl_*` and `dr_*` with Roblox materials set in `props_grounded.FINISH_MATERIAL` from the
  scripts: rust and chains CorrodedMetal, the Pale Knight's plate and the Frost Giant's iron Metal, bone, tusk and
  coral Limestone, stone Slate and Rock, moss LeafyGrass, cloth, hair, rope and fur Fabric, hide and membranes
  Leather; the dragon's scales Slate and belly Sandstone. Glow pieces use the game's glow colours.
- **Loading.** AssetLoader's list of models predates `Inf_Shambler`, `Inf_Runner` and `Boss_Dragon`, so
  `src/match/server/Systems/HollowAssets.luau` loads those three once they are uploaded (after AssetLoader's own
  uploads, the same framing and colouring, kept in `ReplicatedStorage.Assets` so `AssetLoader.has`/`mountKit` see
  them; it turns each `J_<Segment>` marker into an Attachment `Joint` on its segment). Adding the three names to
  AssetLoader's list would make HollowAssets a no-op.
- **The dragon in game.** `DragonRig.rig` joins the uploaded parts (or the part-built stand-in, `DragonRig.buildStandIn`,
  until the upload exists) with a Motor6D per segment at its `Joint` and welds the extra pieces to their segment.
  Hit zones follow the segment: `Head`/`Jaw` Head, `Torso`/`Hips`/`Neck*` Torso, the rest Limb (wing pieces carry
  `Wing = true` and take Enemies.Dragon.WingDamage on top).
- **The folded wings.** Rigid membranes can't fold flat from a four-legged stance, so on the ground it stands on its
  hind legs with the wing elbows raised behind the shoulders and the membranes hanging down its flanks like a cape
  (`DragonRig.Poses.Ground`, solved so the folded fingers and membranes stay a few studs clear of the ground).

## Fantasy turn: hero weapons, hero kits, world props and hero animations

The heroes of `docs/FANTASY.md` get their own Blender assets, all generated by `blender/build_all.sh` like the rest:
`blender/scripts/heroes_fantasy.py` (weapons), `kits_fantasy.py` (kits), `props_fantasy.py` (world props), all
registered into `props.py`, and `anim_fantasy.py` (animations, registered into `anim_defs.py`; contact poses from
`blender/tools/ik_fantasy.py` via `ik_poses_fantasy.py`, feet checked by `blender/tools/check_fantasy_anims.py`).
Review sheets: `assets/previews/sheet_fantasy_weapons.png`, `sheet_fantasy_kits.png`, `sheet_fantasy_props.png`
(with a dusk shot, glow lit), `sheet_fantasy_anims.png` and `sheet_fantasy_holds.png` (`render_fantasy.py`, then
`compose_fantasy.py`). Weathered heroic fantasy: worn steel, blackened iron, leather, wood, cord and cloth, a little
gold, runes that glow on the staff, the arcanist and the world props; no blood.

**New material keys** (`ROBLOX_MATERIAL`, registered by `heroes_fantasy.py`): `stone` → Slate (standing stones),
`iron` → CorrodedMetal (brazier, chest bands), `fur` → Carpet (the Breaker's mantle and boot cuffs), `planks` →
WoodPlanks (the chest, the airship's gondola and cabin). Finish overrides (`FINISH_MATERIAL`): `fw_antler`,
`fw_horn`, `kg_horn` → Limestone; `ka_parchment` → Plaster; `fp_plinth` → Cobblestone.

### Hero weapons (weapon frame: `Grip` at the holding hand, `Fwd` +f, `Up` +u)

| Model | Hero | Size (studs) | Tris | Parts | Markers |
| --- | --- | --- | --- | --- | --- |
| `Hero_BusterSword` | Breaker | 6.9 long; blade 5.2 × 1.06, 0.18 thick | 2830 | Blade, Edge, Fuller, Guard, Handle, Pommel, Inlay | `Grip` = the upper hand under the guard; `Support` (0, -0.62, 0) = the lower hand on the grip. Edge down (-u), spine up; two notches in the spine, nicks in the edge, a gold maker's mark |
| `Hero_Longbow` | Ranger | 4.8 tall | 2244 | Riser, Limbs, Nocks, Handle, Bands, Wraps, String | Held in the **left** hand. `Grip` = the middle of the grip; `Fwd` = the arrow's direction; `Up` = the upper limb. `Support` (0, -0.5, 0.33) = the nocking point at brace (where the drawing hand starts); `Muzzle` (0, 0.1, 0.33) = the arrow rest; `Sight` (0, -2.1, 0.33) = the nock at full draw (the sight line runs down the arrow through `Muzzle`). Draw length 2.1 |
| `Hero_Arrow` | Ranger | 2.42 long | 508 | Shaft, Head, Fletching, Nock | `Grip` = the nock (where the drawing hand holds it), `Fwd` along the shaft, `Up` = the cock feather, `Muzzle` = the broadhead's tip |
| `Hero_RuneStaff` | Arcanist | 5.95 long | 3356 | Shaft, Handle, Bands, Prongs, Fittings, Glow | `Grip` = the right hand; `Support` (0, 1.0, 0) = the left hand above it; `Muzzle` (0, 3.62, 0) = the crystal. `Glow` = the crystal and the runes round the collar |
| `Hero_ArmingSword` | Knight | 3.8 long | 1932 | Blade, Edge, Fuller, Guard, Handle, Wire, Pommel | `Grip` at the middle of the grip |
| `Hero_KiteShield` | Knight | 2.0 wide × 3.3 tall | 2876 | Face, Rim, Emblem, Straps | Held on the **left** forearm. `Grip` = the handle (the fist); `Fwd` = along the forearm towards the hand; `Up` = the shield's top; the face points to -s (outward from the left arm, forward when the forearm lies across the chest). The back sits 0.58 out from the arm's axis |
| `Hero_Mace` | Cleric | 3.2 long | 1848 | Shaft, Handle, Head, Fittings | `Grip` at the middle of the grip; seven flanges, a gold sun boss |
| `Hero_HandCrossbow` | Cleric | 1.67 long, prod 1.52 across | 1866 | Stock, Prod, String, Bolt, Fittings, Sights | `Muzzle` (0, 1.33, 0.45) = the bolt's tip; `Sight` (0, -0.02, 0.585) = the rear notch (the line along +f passes the front post's tip); `Support` (0, 0.66, 0.10) = under the fore-stock. Modelled cocked and loaded |
| `Hero_Flintlock` | Gunslinger (one in each hand) | 1.52 long | 2272 | Stock, Barrel, Lock, Hammer, Furniture, Ramrod, Sights | `Muzzle` (0, 1.30, 0.34); `Sight` (0, 0.06, 0.44) = the rear notch on the tang (the line passes the front blade's tip); `Support` (-0.13, -0.02, -0.06) = the palm wrapping the grip, like the P9; `Eject` (0.1, 0.33, 0.37) = the priming pan (where the flash and smoke come out) |
| `Hero_HuntingKnife` | Ranger | 1.39 long | 782 | Blade, Edge, Fuller, Guard, Handle, Pommel | `Grip` at the antler handle |

Moving parts, each with its origin at its own centre: the longbow's and the crossbow's `String`, the crossbow's
`Bolt` and the flintlock's `Hammer` (the cock and its flint). `Edge` (the honed bevels), `Fuller`, `Inlay`, `Wire`,
`Bands`, `Wraps`, `Fittings`, `Furniture` and so on only need their ModelStyles colour.

### Hero kits (`Kit_<Hero>`, built like the grounded kits)

| Kit | Tris | Reads as | Pieces besides the plain body-part sleeves and trousers |
| --- | --- | --- | --- |
| `Kit_Breaker` | 9774 | Heavy bruiser | `Head` (dark padded coif), `Head_Helm` (iron spectacle helm), `Head_Aventail` (mail), `UpperTorso_Plate`, `UpperTorso_Trim`, `UpperTorso_Mantle` (fur), `UpperTorso_Baldric`, `UpperTorso_Buckle`, `LowerTorso` (the big belt), `LowerTorso_Gear` (buckle frame, pouches), `LowerTorso_Sash`, `<Side>UpperArm_Pauldron` and `_Trim` (three lames), `<Side>LowerArm_Bracer` and `_Straps`, `<Side>UpperLeg_Tasset`, `<Side>LowerLeg_Greave`, `<Side>LowerLeg_Fur` |
| `Kit_Ranger` | 4928 | Hooded archer | `Head` (dark wrap), `Head_Hood` (deep, pointed), `Head_Mask` (scarf), `UpperTorso_Mantle` (ragged hooded cape), `UpperTorso_Cloak`, `UpperTorso_Quiver`, `UpperTorso_Fletching`, `UpperTorso_Fittings`, `LowerTorso_Gear` (pouch, knife sheath), `<Side>LowerArm_Bracer` and `_Straps`, `<Side>LowerLeg_Wraps` |
| `Kit_Knight` | 8380 | Plate and tabard | `Head` (padding), `Head_Helm` (closed helm with a visor slit), `Head_Vents`, `Head_Plume`, `UpperTorso_Plate` (breast, back, gorget), `UpperTorso_Trim`, `UpperTorso_Tabard`, `UpperTorso_Device` (the shield's star), `LowerTorso_Tabard`, `LowerTorso_Trim`, `LowerTorso_Belt`, `LowerTorso_Buckle`, `<Side>UpperArm_Pauldron` and `_Trim`, `<Side>LowerArm_Vambrace`, `<Side>UpperLeg_Cuisse`, `<Side>LowerLeg_Greave` |
| `Kit_Arcanist` | 6546 | Robed rune-mage | `Head` (shadow), `Head_Cowl`, `Head_Trim`, `Head_Mask`, `Glow_Head` (rune circlet), `UpperTorso_Mantle`, `UpperTorso_Trim`, `UpperTorso_Stole`, `Glow_UpperTorso` (runes on the stole), `LowerTorso_Skirt`, `LowerTorso_Book`, `LowerTorso_Pages`, `LowerTorso_Clasp`, `<Side>LowerArm_Bracer`, `Glow_<Side>LowerArm` (rune bands), robe legs, `<Side>LowerLeg_Trim` |
| `Kit_Cleric` | 5454 | Cream and gold healer | `Head` (shadow), `Head_Hood`, `Head_Trim` (gold circlet with a sun), `Head_Veil`, `Glow_Head`, `UpperTorso` (mail), `UpperTorso_Vestment`, `UpperTorso_Trim` (gold sun on the chest), `UpperTorso_Stole`, `UpperTorso_StoleTips`, `Glow_UpperTorso`, `LowerTorso_Gear` (satchel, tonic vials, prayer book), `LowerTorso_Vestment`, `LowerTorso_Trim`, `<Side>LowerArm_Cuff` |
| `Kit_Gunslinger` | 4606 | Long coat and wide hat | `Head` (shadow), `Head_Hat`, `Head_Band`, `Head_Feather`, `Head_Mask` (bandana), `UpperTorso` (waistcoat), `UpperTorso_Buttons`, `UpperTorso_Coat`, `UpperTorso_Bandolier`, `UpperTorso_Cartridges`, `UpperTorso_Flask`, `LowerTorso_Coat` (tails), `LowerTorso_Holsters`, `LowerTorso_Brass`, `<Side>LowerArm_Buttons` |

Every kit has the plain `RightUpperArm`, `RightLowerArm`, `LeftUpperArm`, `LeftLowerArm` sleeves for the first-person
arms; hands and feet stay bare. Helmets and hoods are rounded boxes big enough that the 1.3-stud `Head` wrap's
corners stay inside them (checked on the sheet: nothing pokes through).

### World props (replacing the modern ones)

| Model | Replaces | Size (x × front-back × height) | Tris | Parts | Notes |
| --- | --- | --- | --- | --- | --- |
| `Wardfire` | `Beacon` | 3.6 × 3.2 × 10.9 | 2800 | Plinth, Stone, BrazierStem, Brazier, Glow | A rune-cut standing stone (8.55 tall) on a two-step plinth, an iron brazier clamped on top. `Glow` = the column of runes down the front and the coals in the bowl (rim at 10.45, under BeaconService's light anchor at 10.5) plus runes round the rim |
| `WayfarerCache` | `SupplyCache` | 4.0 × 2.9 × 4.45 | 3848 | Chest, Lid, ChestBand, Goods, LanternPost, LanternArm, LanternCap, Glow | An iron-banded chest (lid open backwards on its goods) under a lantern hung from a post behind it; `Glow` = the lantern's flame |
| `SpeakingStone` | `RadioSet` | 2.2 × 2.25 × 2.5 | 1624 | Base, Stone, Glow | A waist-high stone; `Glow` = the sigil on its face (two rings, a seven-point star, runes round it) |
| `Airship` | `Chopper` | 10.8 × 30.1 × 19.7 | 7390 | Envelope, EnvelopeCap, Patches, Fin, Frame, Rope, Gondola, GondolaRail, Cabin, Lamps, Glow, PropellerStarboard, PropellerPort | A patched canvas envelope with leather caps and straps, four tail fins, a keel frame and rigging down to a boat-shaped gondola (railing, a stern cabin, a ship's wheel) and two propellers on outriggers. Origin and a `Pivot` marker on the gondola's deck; the hull hangs 2.1 below it, the envelope's top is 17.6 above. Bow towards Blender +Y |

### Hero animations (R15)

| Name | Length | Loop | Priority | Keys | Impact | Weapons (hand) and notes |
| --- | --- | --- | --- | --- | --- | --- |
| Greatsword_Hold | 1.0 | yes | Action | Upper | | Hero_BusterSword (R): both hands on the grip in front of the chest, the blade flat over the right shoulder |
| Greatsword_Swing1 | 0.6 | no | Action2 | Upper | 0.25 | Wide cleave right to left |
| Greatsword_Swing2 | 0.6 | no | Action2 | Upper | 0.25 | Backhand cleave left to right |
| Greatsword_Heavy | 1.0 | no | Action2 | Full | 0.55 | Overhead chop into the ground ahead (the tip touches down 6.6 ahead), knees bent, soles flat |
| Bow_Hold | 1.0 | yes | Action | Upper | | Hero_Longbow (L): bow low and canted, the right hand on the string |
| Bow_Draw | 0.6 | no | Action2 | Upper | | Ends at full draw: side-on, the right hand flat at the cheek, 2.1 behind the bow. The game holds the last key |
| Bow_Release | 0.25 | no | Action3 | Upper | | The right hand snaps back past the ear, then settles |
| Staff_Hold | 1.0 | yes | Action | Upper | | Hero_RuneStaff (R): diagonal two-handed hold, the crystal up by the left shoulder |
| Staff_Cast | 0.5 | no | Action2 | Upper | 0.2 | The crystal swung to point at the target |
| Staff_Heavy | 0.9 | no | Action2 | Upper | 0.55 | Gathered overhead, then thrust |
| SwordShield_Hold | 1.0 | yes | Action | Upper | | Hero_ArmingSword (R), Hero_KiteShield (L): the shield in guard across the body, the sword ready |
| Sword_Swing1 | 0.45 | no | Action2 | Upper | 0.18 | Forehand, high right to low left; the shield arm keeps its guard |
| Sword_Swing2 | 0.45 | no | Action2 | Upper | 0.18 | Backhand, left to right |
| Shield_Block | 0.3 | no | Action3 | Upper | | Keys the waist, head and left arm only: the shield square in front. The game holds the last key |
| Shield_Bash | 0.5 | no | Action3 | Upper | 0.2 | Waist, head and left arm: a shield punch |
| Crossbow_Hold | 1.0 | yes | Action | Upper | | Hero_HandCrossbow (R): two-handed aim, the left hand under the fore-stock |
| Crossbow_Fire | 0.2 | no | Action3 | Arms | | Kick |
| Crossbow_Reload | 1.6 | no | Action3 | Upper | | Muzzle down; the left hand on the string (0.25), spans it back to the nut (0.55), takes a bolt from the left hip (0.85), lays it in the groove (1.1), pushes it home (1.3) |
| Flintlock_Hold | 1.0 | yes | Action | Upper | | Hero_Flintlock in each hand: both arms out, pistols level |
| Flintlock_Fire | 0.2 | no | Action3 | Arms | | Both forearms kick, the right harder |
| Flintlock_Reload | 1.4 | no | Action3 | Upper | | By the pair: muzzles up at the chest, a tap, up again, cocked muzzle-down, back out |
| Spell_Throw | 0.6 | no | Action3 | Upper | 0.3 | Keys the waist, head and left arm only (the right hand keeps its weapon): an overhand cast or throw with the left hand, released at 0.3 |
| Banner_Plant | 0.8 | no | Action3 | Full | 0.5 | Both hands on a pole raised overhead, driven down into the ground with a crouch (the game spawns the banner) |
| Earth_Slam | 0.9 | no | Action3 | Full | 0.5 | Hero_BusterSword: raised overhead and driven point-first into the ground ahead (the blade sinks about 2 studs), deep crouch, soles flat |

### Notes from building them

- **Left-hand weapons.** `Hero_Longbow` and `Hero_KiteShield` are modelled to be mounted on the LEFT hand
  (`AssetLoader.mountWeapon(character, name, "LeftHand")`); their `Support` (bow) is where the right hand goes. The
  animations above and the review sheets mount them that way. The twin pistols are the same `Hero_Flintlock` model
  mounted on both hands.
- **Moving parts the loader doesn't know yet.** `AssetLoader`'s `MOVING` set (Magazine, Slide, Bolt, Pump, Cover) gives
  moving parts a Motor6D; `String` and `Hammer` need adding there for the view model to animate them (`Bolt` is already
  in). Point markers are only the contract's (`Muzzle`, `Sight`, `Support`, `Eject`, `Pivot`), so nothing else would
  be left visible.
- **The bow string** is one straight part at brace (the limb tips are its two ends along its long axis). To draw it,
  hide it and stretch two copies from its ends to the drawing hand; the third-person animations draw the hand back to
  `Sight` (2.1 behind the grip) without the string following. The arrow (`Hero_Arrow`) goes on the bow's arrow line:
  its `Grip` on the nocking point, `Fwd` along the bow's `Fwd`.
- **The shield's wrist stays straight.** With the hand's -Y along the forearm, the shield lies along the back of the
  forearm only while the wrist is straight; the poses here keep `LeftHand` at identity for the shield. A bent wrist
  pushes the forearm through the boards.
- **Two hands on a greatsword with blocky shoulders 3 studs apart.** In `Greatsword_Hold` the left hand is 0.05 from
  `Support`; in the fast swing frames and the overhead raises it drifts up to 0.25 (it still overlaps the grip). The
  holds are within 0.13 (`HAND_CHECK` lines from `render_fantasy.py`): staff 0.09, crossbow 0.08, bow at full draw
  0.005, bow at rest 0.13.
- **Holding animations.** `Bow_Draw` and `Shield_Block` don't loop; they end on the held pose, which the game keeps
  (pause the track on its last key) until the release or the end of the block.
- **The Earth_Slam blade goes into the ground** at the impact (about 2 studs of the blade below y = 0): it is meant
  to be driven in, the shockwave line starting from it.
- **Prop sizes for AssetLoader.PROP_SIZE**: Wardfire 10.94 tall (11, TALL), WayfarerCache longest side 4.45 (the
  lantern post's height; 4 is within the 35 % band), SpeakingStone 2.5 tall (2.6, TALL), Airship 30.1 long (30). The
  airship's `Pivot` is on the deck, so placing the pivot at the landing zone puts the hull 2.1 into the ground: lift it
  or let it hover.
- **The airship's propellers** are two parts, `PropellerStarboard` and `PropellerPort` (not one `Propeller`), each with
  its origin at its hub so the game can spin them about the ship's long axis.
- **Triangle counts**: the Breaker (9774) and the Knight (8380) are heavier than the grounded kits (about 4k): they're
  the plate heroes, every piece is its own MeshPart well under the 10k limit.
- **Deterministic**: a fresh `build_scene.py` + `export_assets.py` re-exports all 20 models as `unchanged` and rewrites
  no animation (checked twice in a row in a scratch copy).

## Fantasy throwables and UI images

Built by `blender/scripts/throwables_fantasy.py` (the four `Throw_*` models, registered into `props.py`, so
`blender/build_all.sh` builds and exports them with everything else) and `render_ui_fantasy.py` (the images, step 6 of
`build_all.sh`, finished by `ui_post.py grounded` like the grounded images); review sheets
`assets/previews/sheet_fantasy_throwables.png`, `ui_sheet_fantasy_portraits.png`, `ui_sheet_fantasy_skills.png` and
`ui_sheet_fantasy_items.png` (`compose_ui_fantasy.py`). Only the throwables, without rebuilding the asset scene:

```bash
blender -b --factory-startup -P blender/scripts/build_throwables.py              # -> blender/build/throwables_assets.blend
blender -b blender/build/throwables_assets.blend -P blender/scripts/export_throwables.py   # FBX + build/throwables_styles.json
blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_ui_fantasy.py [-- Name ... | throwables]
python3 blender/scripts/ui_post.py grounded && python3 blender/scripts/compose_ui_fantasy.py
```

`render_ui_fantasy.py` builds the `Throw_*` models in place (not saved) when the `.blend` predates them.

### Throwables (`assets/models/Throw_*.fbx`, replacing the modern grenades)

Same conventions as the models they replace: origin at the centre, no markers, every part's origin at the model
origin; the flasks and the pouch stand upright (+Z), the keg lies along +Y with its fuse forward like `PipeBomb`.
`Config/Items.luau` points the four items' `Model` at them; `Frag`, `PipeBomb`, `Flashbang` and `Molotov` stay
uploaded and listed (the old ability icons still render from them).

| Model | Item (shown as) | Replaces | Size (x × y × z, studs) | Tris | Parts |
| --- | --- | --- | --- | --- | --- |
| `Throw_FireFlask` | Frag (Fire Flask) | `Frag` (806 tris) | 0.32 × 0.32 × 0.45 | 1658 | `Flask` (clear glass), `Glow` (the alchemist's fire inside), `Cage` (brass bands and rivets), `Stopper` (cork), `Fuse` |
| `Throw_BlastPowder` | PipeBomb (Blast Powder) | `PipeBomb` (368) | 0.31 × 0.69 × 0.32 | 1790 | `Keg` (ten staves), `Heads`, `Hoops` (four iron bands), `Bung` (brass), `Fuse` |
| `Throw_FlashPowder` | Flashbang (Flash Powder) | `Flashbang` (692) | 0.30 × 0.32 × 0.49 | 1622 | `Pouch` (linen, gathered and pleated), `Cord` (leather thong, knot and ends), `Seal` (wax, a star pressed in), `Fuse` |
| `Throw_OilFlask` | Molotov (Oil Flask) | `Molotov` (368) | 0.28 × 0.29 × 0.79 | 1612 | `Bottle` (green glass), `Oil` (amber, inside), `Stopper` (cork), `Rag` (knotted round the neck, two tails) |

- **Materials** (finishes `ft_*`): glass → Glass (the game makes it 0.45 transparent, so the fire and the oil show
  through), the fire → Neon, brass → Metal, cork, staves and heads → Wood, hoops → CorrodedMetal, linen, rag and fuse →
  Fabric, the thong → Leather, the wax seal → Plastic.
- **Loading.** AssetLoader lists them like the grenades (`PROP_SIZE` 0.45 / 0.7 / 0.5 / 0.8, `CENTRED`), with
  part-built stand-ins (`PROPS`) and stand-in colours (`STANDIN_STYLES`, copied from the export). Without that, the
  new names would never load (AssetLoader only loads the names it lists) and, until uploaded, a thrown item and its
  marker on the ground would be an empty model (`AssetLoader.clone` of an unknown name). The stand-in colours also
  colour the uploads until `src/shared/Generated/ModelStyles.luau` is regenerated by the full export
  (`export_throwables.py` writes `blender/build/throwables_styles.json` but not ModelStyles).
- **Deterministic.** Two full builds in a row (`build_scene.py` + `export_assets.py`, scratch copy) export all 100
  models identically; every model that existed before stays `unchanged` (the legacy sci-fi ones `kept`).
  `build_throwables.py` sets the scene up like `build_scene.py` (60 fps), so its exports match the full build's
  (`fbx_compare.py`) and a later full build leaves the files alone.

### Fantasy UI images (`assets/ui/<Name>.png`, 256 × 256, the grounded finish)

- **Hero portraits** `Portrait_Breaker`, `Portrait_Ranger`, `Portrait_Knight`, `Portrait_Arcanist`, `Portrait_Cleric`,
  `Portrait_Gunslinger`: the kit on the blocky R15 rig (`render_grounded.KIT_PALETTE`) with the hero's weapons mounted
  as the game mounts them, the grounded portraits' camera and framing (ortho 4.3 at the head; the Cleric's is shifted
  0.25 to its right to keep the crossbow in frame). Poses: the Arcanist is `Staff_Hold`; the Knight is
  `SwordShield_Hold` (shield on the left arm) with the sword raised; the others come from a two-bone arm solve in
  `render_ui_fantasy.py` (`pose_arm`: a hand's grip point and the weapon's `Fwd`/`Up`): the Breaker's buster sword
  shouldered with its flat to the view, the Ranger's longbow upright in the left hand, the Cleric's hand crossbow
  raised with its prod across the view, the Gunslinger's two flintlocks (one raised beside the hat, one levelled
  across the chest, both side-on).
- **Skill icons** `Ability_<Id>`: Earthsplitter (the buster sword driven into the ground, a crack and heaved rock
  running ahead), Unbreakable (the Breaker's iron helm between guard arcs), Volley (three arrows falling onto a mark),
  Snare (an iron-jawed trap set open), ShieldCharge (the kite shield in a rush, streaks and impact arcs), RallyBanner
  (the red banner with the gold star, a ring at its foot), Fireball (a white-hot core in layered flame), FrostNova (a
  ring of ice shards round a frost burst), MendingLight (a mote of light with a glint and halo over a ring),
  Sanctuary (the pale ward stone with gold runes and a crystal under an arc of light), PowderBomb (the lit powder keg
  thrown), Quickdraw (a flintlock fired, flash at the muzzle, speed streaks).
- **Item icons**, the existing names redone: `Item_TraumaPad` (Poultice: a folded linen pad bound with twine, sage and
  lavender under it), `Item_Medkit` (Healing Draught: a round red potion flask, corked, a tag at its neck),
  `Item_Adrenaline` (Tonic: a slim green vial), `Item_Lifeline` (Second Wind: a barred feather charm with beads),
  `Item_LightVest` (Leather Jerkin: laced, belted), `Item_HeavyVest` (Mail Hauberk: short sleeves, a brass-ringed hem),
  `Item_Helmet` (Helm: a riveted nasal helm), `Item_GasMask` (Herb Mask: a hemmed cloth mask with a stitched pocket of
  herbs over the mouth), `Item_AmmoBox` (Arrows and Shot: a quiver of arrows and a shot pouch with lead balls), and
  `Item_Frag`, `Item_PipeBomb`, `Item_Flashbang`, `Item_Molotov` rendered from the `Throw_*` models.
- **Notes.** `ui_post.py`'s grounded finish blends every image half way to grey, so the spell icons use saturated
  colours at a low emission strength (a clipped white-hot render would come out pale after it). The Volley's arrows
  are stout icon-only arrows (the real `Hero_Arrow` is too thin to read at 40 px, the HUD's size). The thirteen redone
  item icons are no longer in `render_ui_grounded.py`'s list (its old builders are kept for reference), so a full
  build doesn't render the modern items over them. `ui_post.py grounded` reproduces every other image byte for byte.
