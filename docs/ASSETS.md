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

## Infected look (R15 rigs built by the game, plus Blender accessories)

The game builds every infected as an R15 rig with body colours and a face (`NpcFactory`). Blender adds
accessories, one FBX per enemy, built like the kits (parts named after the R15 part they sit on, rest
pose, `Grip`/`Fwd`/`Up` markers at the feet). Organic shapes (lumpy spheres, sinew tubes, plates) in
the `organic` key with dull greys, bruise purples and sickly yellows; small `Glow` spots allowed for
weak points. No blood or open wounds.

| Model | Enemy | Look |
| --- | --- | --- |
| `Inf_Bloater` | Bloater | Huge swollen belly sac on the torso (`UpperTorso_Sac`, `LowerTorso_Sac`) with glowing acid veins. |
| `Inf_Howler` | Howler | Elongated jaw and a throat sac (`Head_Jaw`, `UpperTorso_Throat`), thin arms. |
| `Inf_Spitter` | Spitter | Gas sacs on the neck and shoulders, cracked lips. |
| `Inf_Binder` | Binder | Sinew tendrils coiled round both forearms (`LeftLowerArm_Coil`, `RightLowerArm_Coil`), a hunched back ridge. |
| `Inf_Ripper` | Ripper | Long bony claws on both hands (`LeftHand_Claw`, `RightHand_Claw`), spine spikes. |
| `Inf_Brute` | Brute | Bone and callus plates on shoulders, forearms and back; the game scales the rig 1.5x. |
| `Inf_Leech` | Leech | Translucent tendrils from the back (`UpperTorso_Tendrils`) with glowing tips (`Glow`). |
| `Inf_Stalker` | Stalker | Tall, thin, a tattered shroud over head and shoulders, long fingers. The game scales it 1.3x. |
| `Boss_Matriarch` | Low Tide boss | Barnacle crust, kelp and a rusted anchor chain wrapped round the torso; bloated. Scaled 2.8x. |
| `Boss_Warden` | Cold Iron boss | Ice-crusted plates and two glowing heat cores (`Glow`) in the chest. Scaled 2.8x. |
| `Boss_Bloom` | Green Silence boss | Fungal shelves, roots and a flowering crown of spore pods (`Glow`). Scaled 2.8x. |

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
