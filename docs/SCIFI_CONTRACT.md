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
