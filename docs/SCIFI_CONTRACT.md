# Sci-fi update: contract between the asset, UI and gameplay work

Reference: the user's concept image (armoured soldiers, glowing weapons, reactor core under a glass
dome, turrets, barbed-wire barricades, sandbags, overgrown jungle with glowing plants, teal/orange
HUD). Enemies stay normal zombies. Title stays "ZOMBIE SIEGE" (never "Garden Ops").

## Heroes

| Hero | Replaces | Weapons (model, hand) | Notes |
| --- | --- | --- | --- |
| Vanguard | Vanguard | `PlasmaBuster`, RightHand | Heavy armour. RMB = heavy attack. |
| Commando | Gunslinger | `AssaultRifle`, RightHand (left hand supports it in the animations) | Realistic-ish rifle: RMB = aim down sights. |
| Ravager | Ravager | `ArcAxe`, RightHand and LeftHand | RMB = heavy attack. |

Everyone: Space tap = dodge roll (stamina), Space hold = sprint (stamina), no jumping in the match.
Every hero wears an armour set `Armor_<Hero>` over their own R15 avatar.

## New models (Blender → `assets/models/<Name>.fbx`)

Weapon conventions as in `docs/ASSET_CONTRACT.md` (Grip/Fwd/Up markers, Fwd → hand -Y, Up → hand -Z).
Glowing parts are named `Glow` (the game makes them Neon and adds a light).

| Model | Parts | Notes |
| --- | --- | --- |
| PlasmaBuster | Blade, Edge, Glow, Guard, Grip_Wrap, Pommel | Sci-fi buster sword, ~6 studs, dark metal blade with an orange energy edge (`Glow`). |
| AssaultRifle | Body, Barrel, Stock, Magazine, Handguard, Optic, Glow | Sci-fi but realistic-ish carbine, ~3.4 studs, reflex/red-dot optic. Extra markers: `Muzzle` (barrel tip) and `Sight` (centre of the optic lens). |
| ArcAxe | Handle, Head, Edge, Glow, Wrap | One-handed sci-fi axe, ~2.6 studs, glowing teal edge. |
| AutoTurret | Base, Head, Barrel, Glow | Defender sentry, ~4 studs tall. Origin at the bottom centre. Markers: `Pivot` (centre of the head's yaw rotation) and `Muzzle`. Head and Barrel turn together around Pivot. |
| ReactorDome | Base, Reactor, Ring, Glow, Dome, Frame | The core: reactor with a glowing teal centre inside a glass dome with a metal frame, ~14 wide × 12 tall. Origin at the bottom centre. `Dome` is glass. |
| Barricade | Barrier, Stripes, Wire | Concrete jersey barrier with hazard stripes and a coil of barbed wire on top, ~8 long × 3 tall. Origin at the bottom centre, long side along X. |
| Armor_Vanguard / Armor_Commando / Armor_Ravager | one part per R15 body part, named after it: Head (helmet), UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm, LeftLowerArm, RightLowerArm, LeftUpperLeg, RightUpperLeg, LeftLowerLeg, RightLowerLeg, plus any `Glow` parts named `Glow_<BodyPart>` | Modelled around the blocky R15 rest pose of `docs/ASSET_CONTRACT.md` (feet on the ground at the origin, facing the contract's forward). Markers `Grip` at the origin, `Fwd` 1 stud forward, `Up` 1 stud up. The helmet must cover the whole head (visor, no face). Vanguard heavy plates, Commando tactical, Ravager lighter with spikes. Dark gunmetal with hero accent glows (Vanguard orange, Commando teal, Ravager red). |

## New animations

| Name | Length | Loop | Priority | Keys | Notes |
| --- | --- | --- | --- | --- | --- |
| Dodge_Roll | 0.6 | no | Action4 | Full | Heavy forward roll, back on the feet by 0.5. |
| Hit_Flinch | 0.35 | no | Action3 | Upper | Stagger back from a hit. |
| Vanguard_Heavy | 1.0 | no | Action2 | Full | Two-handed overhead smash, big wind-up. Impact 0.55. |
| Ravager_Heavy | 0.9 | no | Action2 | Full | Both axes overhead, chop down together. Impact 0.45. |
| Commando_Hold | 1.0 | yes | Action | Upper | Rifle level at chest height pointing straight ahead (hip fire), left hand under the handguard. |
| Commando_ADS | 1.0 | yes | Action2 | Upper | Rifle shouldered and raised, optic at eye level, head tilted to it. |
| Commando_Fire | 0.12 | no | Action3 | Upper | Small recoil kick that keys only UpperTorso, so it works over both Hold and ADS. |
| Commando_Reload | 2.2 | no | Action3 | Upper | Magazine out, new one in, charge. |
| Commando_Sprint | 0.8 | yes | Action | Upper | Rifle held across the chest, pointing down-left. |
| Commando_Stim | 0.6 | no | Action3 | Upper | Left hand jabs a stim into the left side of the chest. |

The existing `Gunslinger_Throw` is reused for the Commando's grenade.

Notes from building them:

- Every Commando pose blades the torso: UpperTorso yaw -50° (left shoulder forward) and Head yaw +50°
  (still looking ahead). The blocky shoulders are 3 studs apart, so without this the left hand can't
  reach the handguard. That is why Commando_Hold and Commando_Sprint key Upper, not Arms. Arm angles
  come from `blender/tools/ik_rifle.py` (left hand within 3 cm of the handguard; optic at y 4.68 in ADS).
- Commando_Fire keys only UpperTorso at that same yaw, so it adds a kick on top of Hold or ADS.
- The stim goes into the chest: in the bladed stance the right arm is out of the left hand's reach.
- Hit_Flinch keys only UpperTorso and Head, so weapon holds stay on the arms. It sets the torso yaw to
  0, so on the Commando the torso un-blades for 0.35 s (skip it while aiming if that looks wrong).
- Armour covers head, torso, belt, arms and legs; hands and feet are left bare (the avatar shows).
- The AssaultRifle's `Glow` part also holds the small reticle dot inside the optic.

## UI images (Blender renders → `assets/ui/<Name>.png`, uploaded as asset type Image)

256 × 256 PNG with transparent background, consistent sci-fi style (flat-shaded with a soft glow):
`Portrait_Vanguard`, `Portrait_Commando`, `Portrait_Ravager` (helmet busts), and ability icons
`Icon_<Hero>_<Slot>` for Slot = Primary, Heavy (Commando: ADS), Q, E, F, plus `Icon_Dodge`,
`Icon_Sprint`, `Icon_Turret`, `Icon_Rifleman`, `Icon_Knight`, `Icon_Medic`. Ids land in
`AssetIds.Images[name]`; the UI must work (text fallbacks) when an id is missing.

## Replicated state the HUD reads

Player attributes: `Hero`, `Coins`, `Cards`, `Downed`, `DownedUntil`, `Stamina`, `MaxStamina`, `Shield`,
`MaxShield`, `Ammo`, `MaxAmmo`, `ReserveAmmo`, `FireMode` ("Auto"/"Semi"), `Reloading`, `CD_Q`, `CD_E`,
`CD_F`, `OverdriveUntil`, `Stat_*`. Humanoid health as before.
Bots: models in `workspace.Bots` with attributes `Bot`, `Hero`, `Shield`, `MaxShield`, `Downed` and their
humanoid health; display name from the model name ("Bot Ace").
Client-only: `ClientState.ADS`, `ClientState.Sprinting`, `ClientState.HitMarker` (BindableEvent firing
`{Kill: boolean, Headshot: boolean}`).
GameState attributes as before (Phase, Wave, TotalWaves, BossWave, ZombiesRemaining, CoreHealth,
CoreMaxHealth, PhaseEndsAt, ...).

## New classes: Medic, Marksman, Juggernaut

| Hero | Weapon (model, hand) | Accent | Holds with | Notes |
| --- | --- | --- | --- | --- |
| Medic | `PulseSMG`, RightHand | green (90, 230, 140) | `Commando_Hold` / `Commando_ADS` / `Commando_Sprint` / `Commando_Reload` / `Commando_Fire` | RMB = aim down sights. Q throws `MedCanister` (`Gunslinger_Throw`), E `Deploy_Crouch` + `MedStation`, F `Tech_Pulse`. |
| Marksman | `RailRifle`, RightHand | violet (170, 120, 255) | the Commando animations, but `Marksman_Fire` | RMB = scope. Q `Deploy_Crouch` + `ShockMine`, E `Tech_Pulse`. |
| Juggernaut | `RotaryCannon`, RightHand | amber (255, 200, 60) | `Juggernaut_Hold` / `_Brace` / `_Fire` / `_Reload` / `_Sprint` | RMB = brace. Q `Deploy_Crouch` + `BarrierWall`, E `Juggernaut_Stomp`. |

### Models (`assets/models/<Name>.fbx`)

Weapon conventions as above (Grip/Fwd/Up markers 1 stud apart, Fwd → hand -Y, Up → hand -Z). Points are
given in the weapon's grip frame as (s, f, u): s to the weapon's right, f forward along Fwd, u up along Up.
Glowing parts are named `Glow` (`Glow_<BodyPart>` on armour).

| Model | Parts | Size (studs) | Notes |
| --- | --- | --- | --- |
| PulseSMG | Body, Barrel, Stock, Magazine, Foregrip, Optic, Glow | 2.5 long | Compact SMG with a telescoping stock, vented shroud and a vertical foregrip. Markers `Muzzle` (0, 1.62, 0.38) and `Sight` (0, 0.28, 0.72), the centre of the holo sight. The foregrip's middle, where the left hand's centre goes, is at (0, 1.15, 0.08): exactly the AssaultRifle's handguard support point. Magazine at f 0.46 (the Commando_Reload magazine point is f 0.42). |
| RailRifle | Body, Barrel, Coils, Stock, Magazine, Handguard, Scope, Glow | 4.6 long | Rail rifle: handguard f 0.70..2.00 (bottom at u 0.21), five coils and a glowing core round the twin rails, a power-cell magazine, a 1.3-stud scope. Markers `Muzzle` (0, 3.46, 0.36) and `Sight` (0, 0.28, 0.72), the centre of the scope's rear lens. Left-hand support point (0, 1.15, 0.08), under the handguard, as on the AssaultRifle. |
| RotaryCannon | Body, Barrels, Drum, Handle, Glow | 4.2 long | Minigun. `Grip` is the rear pistol grip. `Handle` is a bar on the left side of the receiver (centre (-0.56, 0.55, 0.48), along Fwd) for the left hand. `Barrels` (six barrels, hub and clamps) is centred on the axis u 0.42 so it can spin round Fwd: marker `Spin` (0, 2.3, 0.42) is on that axis, `Muzzle` (0, 3.62, 0.42) at the tip of the cluster. `Drum` hangs under the receiver with its lid on its left face. |
| MedCanister | Body, Glow | 1.0 tall, 0.44 wide | Thrown like the Grenade: origin at the centre, no markers. Light plate canister with a green band and green plus signs. |
| MedStation | Base, Pylon, Emitter, Glow | 3.5 tall, 2.2 across | Origin at the bottom centre, front towards the contract's forward. Light pylon with a green heartbeat line on the front and back, green plus signs on the sides (no red cross), a floating green halo and crystal on top (`Emitter`). |
| ShockMine | Body, Glow | 1.6 across, 0.4 tall | Origin at the bottom centre. Disc with six rim electrodes and a violet ring. |
| BarrierWall | Post_L, Post_R, Field, Glow | 12.4 wide × 7.1 tall × 1.1 deep | Origin at the bottom centre, wall along X, front towards the contract's forward. `Field` is one translucent slab (10.5 × 6.3 × 0.12) between the posts; the game renders it as ForceField. Amber emitter strips face the field and the front. |
| Armor_Medic | as Armor_Commando: Head, Glow_Head, UpperTorso, Glow_UpperTorso, LowerTorso, Right/Left UpperArm, LowerArm, UpperLeg, LowerLeg, Glow_Right/LeftLowerArm; markers Grip/Fwd/Up | | Light-grey plates over a dark undersuit (one material per piece, so helmet, chest, upper arms and shins are light, belt, forearms and thighs dark). Rounded helmet with a full green visor, green plus on the left chest and on the helmet's side, med pack with two canisters on the back. |
| Armor_Marksman | same | | Dark recon armour: a hood over a helmet mask (Head, in a dark cloth colour), a violet visor slit over the left eye and a rangefinder with a violet lens over the right eye, bandolier with cell pouches, slim back unit with an antenna, thigh pouch. |
| Armor_Juggernaut | same | | The bulkiest set: heavy helmet with a thick face plate and a slit visor, big two-layer pauldrons with outer plates, thick chest plate (2.12 wide), big power pack with exhausts, big tassets, heavy gauntlets with cuffs, thick knee and shin plates. Amber glows. |

The Medic's and Marksman's right gauntlet carries a wrist computer on the inner face of the forearm (housing in
`RightLowerArm`, screen in `Glow_RightLowerArm`): that face points up in Commando_Hold, and Tech_Pulse taps it.

### Animations (`assets/animations/<Name>.rbxmx`, `build/<Name>.rbxm`, `AnimationData.luau`)

| Name | Length | Loop | Priority | Keys | Notes |
| --- | --- | --- | --- | --- | --- |
| Marksman_Fire | 0.35 | no | Action3 | Upper (UpperTorso only) | Heavier single-shot kick: UpperTorso at the Commando yaw -50, kick 11° back at 0.04, slow recovery. Works over Commando_Hold and Commando_ADS. |
| Deploy_Crouch | 0.7 | no | Action2 | Full | Step (0.1) and drop (0.2) onto the right knee, left foot forward; at 0.4 (impact) the right hand is low in front, about 1 stud off the ground, the gun level; the left forearm rests by the left knee; hold to 0.5, stand up by 0.7. Starts and ends in a low-ready stance (torso yaw -20). |
| Tech_Pulse | 0.8 | no | Action3 | Upper | Right arm stays in the Commando hold (gun on target). The left hand goes up and round (0.07), lands on the wrist computer (0.14, press 0.21), draws back (0.28) and pushes the palm forward at 0.35 (impact), held to 0.55, back to the hold at 0.8. |
| Juggernaut_Hold | 1.0 | yes | Action | Upper | RotaryCannon level, pointing straight ahead at the right hip (grip about (1.2, 3.0, -0.7)), right hand on Grip, left hand on Handle. |
| Juggernaut_Brace | 1.0 | yes | Action2 | Upper | Same torso as Hold (see notes); chin down over the gun, left elbow raised on the handle, right elbow out; gun level. |
| Juggernaut_Fire | 0.1 | no | Action3 | Upper (UpperTorso only) | Small shudder round the shared Juggernaut torso (-8, -38, 0); works over Hold and Brace. |
| Juggernaut_Reload | 3.6 | no | Action3 | Upper | Gun lifted and rolled ~50° to its right so the drum's lid comes up in front of the chest; left hand: unlatch (0.35-0.6), flip the lid (0.85), into the drum (1.15), old belt out (1.45) and away (1.65), new belt from the left hip pouch (1.9-2.05), brought round (2.25), fed in (2.45-2.75), slap shut (3.0-3.12), back to Hold (3.6). |
| Juggernaut_Sprint | 0.8 | yes | Action | Upper | Gun carried lowered across the body, muzzle down-left, both hands on it. |
| Juggernaut_Stomp | 0.9 | no | Action2 | Full | Right knee up high (0.3), stamp down into a crouch at 0.5 (impact), recover by 0.9; both hands stay on the gun. |

`Commando_*` and `Gunslinger_Throw` are reused unchanged by the Medic and Marksman.

### UI images (`assets/ui/<Name>.png`, 256 × 256 transparent)

`Portrait_Medic`, `Portrait_Marksman`, `Portrait_Juggernaut` (helmet busts) and `Icon_<Hero>_<Slot>`:

| Hero | Primary | Heavy | Q | E | F |
| --- | --- | --- | --- | --- | --- |
| Medic | PulseSMG | holo sight with a plus | canister with a burst and a plus | MedStation | heartbeat line in pulse rings |
| Marksman | RailRifle | scope view with mil dots | ShockMine with sparks | radar rings with a target marker | slug piercing three plates, energy bolt |
| Juggernaut | RotaryCannon | corner brackets on a planted stand | BarrierWall | boot stamping on shockwave rings | shield with an infinity sign |

Review sheets: `assets/previews/sheet_new_classes.png` (the three heroes in Hold/ADS/Brace from four sides,
Deploy_Crouch, Tech_Pulse, Commando reload and sprint with the new guns), `props_new_classes.png`,
`sheet_class_moves.png`, `sheet_juggernaut.png` and `ui_sheet.png`.

Notes from building them:

- The PulseSMG and RailRifle put the left-hand support point and the sight at the AssaultRifle's
  (0, 1.15, 0.08) and (0, 0.28, 0.72): offset (0, 0, 0) from it, so the Commando angles hold them as they
  hold the rifle. Measured in Blender: left hand 2.2 cm from the foregrip/handguard point in Commando_Hold,
  3.1 cm in Commando_ADS, 1.5 cm in Commando_Sprint. The rail rifle's scope starts at the sight point, so in
  ADS its eyepiece is about 0.2 studs in front of the helmet.
- Juggernaut arm angles come from `blender/tools/ik_classes.py` (numpy + scipy, about 2 minutes); it reuses
  the rig of `ik_rifle.py`, solves each key close to the one before it so arms don't spin about their own
  axis between keys, and checks hands, feet and guns against the body and the ground. Left hand 3 cm from
  the handle in Hold, Brace and Sprint; gun level within 1°.
- Blocky R15 arms reach 1.85 studs and the shoulders are 3 studs apart, so like the Commando the Juggernaut
  blades his torso (yaw -38°, pitch -8°) to get the left hand onto the side handle; with the gun level the
  grip can't go lower than about y 3.0. Hold, Brace and Fire share that UpperTorso because Fire keys only
  UpperTorso; so Brace leans in with the head and arms only and is close to Hold. The game can add its own
  brace cue (camera, slower walk).
- Deploy_Crouch is Full, so it replaces the hold while it plays. Feet stay within 8 cm of the ground through
  the move; the lowest point of any of the three guns stays 0.3 studs above it (the cannon's drum).
- Tech_Pulse keeps the UpperTorso near the Commando yaw (-46 at the push) so the right arm's gun stays on
  target.
- Medical symbols are green (plus signs, heartbeat lines); there is no red cross anywhere.
- `Spin` is a new point marker (RotaryCannon), alongside Muzzle, Sight and Pivot.
