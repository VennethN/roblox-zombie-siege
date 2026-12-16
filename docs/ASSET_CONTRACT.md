# Asset contract: Blender pipeline ⇄ game code

This file fixes the names, sizes and conventions that the Blender scripts in
`blender/` produce and that the Luau code in `src/` relies on. Change both sides
together.

## Coordinates and units

- 1 Blender unit = 1 Roblox stud.
- Roblox `(x, y, z)` = Blender `(x, z, -y)`. Blender Z is up, Roblox Y is up.
- In Blender the character faces **+Y** (that is Roblox **-Z**, the direction a
  Roblox character looks). The character's right hand is on Blender **+X**.
- Conversion matrix from Blender armature space to Roblox space:
  `M = [[1,0,0],[0,0,1],[0,-1,0]]`, so `R_roblox = M · R_blender · Mᵀ`.

## R15 rig

Pose names are the R15 part names. The joint (Motor6D) that drives each part is
in brackets. Pivot positions are the approximate blocky-R15 positions used for
the preview rig (Roblox coordinates, feet on y = 0).

| Part (pose name) | Parent part | Joint | Pivot (x, y, z) |
| --- | --- | --- | --- |
| LowerTorso | HumanoidRootPart | Root | (0, 2.2, 0) |
| UpperTorso | LowerTorso | Waist | (0, 2.4, 0) |
| Head | UpperTorso | Neck | (0, 4.0, 0) |
| RightUpperArm | UpperTorso | RightShoulder | (1.5, 3.75, 0) |
| RightLowerArm | RightUpperArm | RightElbow | (1.5, 2.85, 0) |
| RightHand | RightLowerArm | RightWrist | (1.5, 2.05, 0) |
| LeftUpperArm | UpperTorso | LeftShoulder | (-1.5, 3.75, 0) |
| LeftLowerArm | LeftUpperArm | LeftElbow | (-1.5, 2.85, 0) |
| LeftHand | LeftLowerArm | LeftWrist | (-1.5, 2.05, 0) |
| RightUpperLeg | LowerTorso | RightHip | (0.5, 2.0, 0) |
| RightLowerLeg | RightUpperLeg | RightKnee | (0.5, 1.15, 0) |
| RightFoot | RightLowerLeg | RightAnkle | (0.5, 0.3, 0) |
| LeftUpperLeg | LowerTorso | LeftHip | (-0.5, 2.0, 0) |
| LeftLowerLeg | LeftUpperLeg | LeftKnee | (-0.5, 1.15, 0) |
| LeftFoot | LeftLowerLeg | LeftAnkle | (-0.5, 0.3, 0) |

Part sizes for the preview mesh: torso 2 wide × 1 deep (LowerTorso 0.4 tall,
UpperTorso 1.6 tall), head 1.2 cube, arms and legs 1 × 1 cross-section, hands
and feet 0.3 tall.

A pose's CFrame is the joint's `Motor6D.Transform`: the part's rotation relative
to its parent part, in the parent's axes at rest (all R15 rest orientations are
identity). Only `LowerTorso` carries a translation (bobbing, crouching, rolling).

For a Blender bone with rest rotation `C` (armature space) and posed rotation
`P`, the accumulated world-aligned rotation is `W = P · C⁻¹`. The transform of a
child bone is `T = W_parent⁻¹ · W_child`, then converted with `M`.

## Weapon grip convention

Each weapon is one FBX with several mesh objects. Besides the visible parts,
every weapon has three tiny cube markers (0.12 studs) that the game hides and
uses to mount the weapon whatever rotation or scale the importer applies:

- `Grip`: the point the hand holds.
- `Fwd`: `Grip` + 1 stud along the weapon's forward axis (blade, barrel, handle
  towards the axe head).
- `Up`: `Grip` + 1 stud along the weapon's up axis (top of a gun, spine of a
  blade opposite its cutting edge, back of an axe head).

In game, weapon `Fwd` maps to the hand's **-Y** axis (out of the bottom of the
fist, along the forearm when the wrist is straight) and weapon `Up` maps to the
hand's **-Z** axis. So when the forearm points forward the weapon points
forward, edge down, the classic Roblox tool hold. Animations are authored with
this hold in mind.

The game colours parts by their object names, so keep these names:

| Model | Parts (object names) | Approx. size (studs) | Held by |
| --- | --- | --- | --- |
| BusterSword | Blade, Guard, Grip_Wrap, Pommel | 6.0 long, blade 1.1 wide, 0.18 thick | RightHand |
| Pistol | Slide, Frame, Handle, Accent | 1.3 long, 0.8 tall | RightHand and LeftHand (same model twice) |
| BattleAxe | Handle, Head, Wrap | 2.6 long, head 1.0 × 0.9 | RightHand and LeftHand |
| Rifle | Stock, Body, Barrel, Magazine | 3.4 long | RightHand (Defender: Rifleman) |
| KnightSword | Blade, Guard, Grip_Wrap, Pommel | 3.2 long | RightHand (Defender: Knight) |
| KnightShield | Face, Rim, Emblem | 2.2 wide × 2.8 tall × 0.25 | LeftHand (Defender: Knight). Held with the forearm forward: `Fwd` = out of the front face, `Up` = towards the top of the shield |
| Medkit | Box, Cross, Handle | 1.2 × 0.8 × 0.5 | RightHand (Defender: Medic). Held with the forearm forward: `Fwd` = out of the front face, `Up` = from the box up through the handle. Green box, white cross (no red cross) |
| Grenade | Body, Cap | 0.45 tall | thrown projectile, no markers needed |
| PowerCore | Base, Ring, Pillar, Crystal, Cap | ~8 wide × 10 tall | the base objective; origin at the bottom centre |
| Chopper | Body, Glass, Rotor, TailRotor, Skids | ~18 long | extraction helicopter; origin at the bottom centre, nose towards Blender +Y |

## Animations

Names are exact. "Upper" means key only UpperTorso, Head and arms so the
default walk keeps the legs; "Arms" means only arms; "Full" means every joint.
Impact times are what the server code waits for before applying damage.

| Name | Length (s) | Loop | Priority | Keys | Notes |
| --- | --- | --- | --- | --- | --- |
| Vanguard_Hold | 1.0 | yes | Action | Arms | Buster sword resting on right shoulder, blade pointing up-back. Left hand loose. |
| Vanguard_Swing1 | 0.55 | no | Action2 | Upper | Horizontal slash right→left. Impact 0.20. |
| Vanguard_Swing2 | 0.55 | no | Action2 | Upper | Backhand slash left→right. Impact 0.20. |
| Vanguard_Swing3 | 0.75 | no | Action2 | Upper | Overhead downward chop, both hands. Impact 0.35. |
| Vanguard_Slam | 0.9 | no | Action3 | Full | Crouch, raise sword overhead, slam it into the ground in front. Impact 0.50. |
| Vanguard_Spin | 0.6 | yes | Action3 | Full | Sword held out to the right, LowerTorso yaws a full 360° per loop (keys every 90°, linear). |
| Vanguard_Guard | 1.0 | yes | Action3 | Upper | Sword held vertically in front of the body as a shield, slight crouch allowed. |
| Gunslinger_Hold | 1.0 | yes | Action | Arms | Both arms extended forward aiming the pistols, slight breathing motion. |
| Gunslinger_FireR | 0.15 | no | Action2 | Arms | Right arm recoil kick. |
| Gunslinger_FireL | 0.15 | no | Action2 | Arms | Left arm recoil kick. |
| Gunslinger_Reload | 1.2 | no | Action2 | Upper | Pistols tipped up, flick, back to aim. |
| Gunslinger_Throw | 0.6 | no | Action3 | Upper | Overhand throw with the left arm. Release 0.30. |
| Gunslinger_Roll | 0.5 | no | Action4 | Full | Forward roll: crouch, LowerTorso pitches 360° (keys every 90°, linear), back up. |
| Ravager_Hold | 1.0 | yes | Action | Arms | Axes held low and forward, aggressive stance. |
| Ravager_Chop1 | 0.4 | no | Action2 | Upper | Right axe diagonal chop. Impact 0.15. |
| Ravager_Chop2 | 0.4 | no | Action2 | Upper | Left axe diagonal chop. Impact 0.15. |
| Ravager_Throw | 0.5 | no | Action3 | Upper | Right arm overhand throw. Release 0.20. |
| Ravager_Whirlwind | 0.5 | yes | Action3 | Full | Arms out with axes, LowerTorso yaws 360° per loop (keys every 90°, linear). |
| Ravager_Rage | 1.0 | no | Action3 | Upper | Battle cry: both axes raised overhead, chest out. |
| Zombie_Walk | 1.0 | yes | Movement | Full | Shamble: arms raised forward, uneven steps, head tilted. |
| Zombie_Idle | 2.0 | yes | Idle | Full | Swaying, arms hanging forward. |
| Zombie_Attack | 0.7 | no | Action | Upper | Both arms swipe down at the target. Impact 0.35. |
| Zombie_Spit | 0.6 | no | Action | Upper | Head and torso lurch forward. Release 0.30. |
| Boss_Slam | 1.4 | no | Action2 | Full | Both arms overhead then smash the ground. Impact 0.80. |
| Downed | 1.0 | yes | Action4 | Full | Kneeling, slumped, one hand on the ground. |
| Revive | 1.0 | yes | Action3 | Full | Kneeling, both hands forward pumping. |
| Victory | 1.2 | yes | Action4 | Full | Cheer: arms up, small hop. |
| Defender_Rifle_Hold | 1.0 | yes | Action | Arms | Rifle shouldered and aimed forward, left hand under the barrel. |
| Defender_Rifle_Fire | 0.2 | no | Action2 | Upper | Recoil. |
| Defender_Knight_Hold | 1.0 | yes | Action | Arms | Shield forward (left forearm forward), sword ready at the right side. |
| Defender_Knight_Strike | 0.6 | no | Action2 | Upper | Forward sword strike. Impact 0.25. |
| Defender_Medic_Heal | 1.0 | yes | Action | Arms | Medkit raised forward, gentle bob. |

Keyframe easing is cubic in-out (Roblox `EasingStyle.Cubic`, `EasingDirection.InOut`),
except full-turn spins and rolls, which use linear. A looping animation's last
keyframe repeats its first.

## Outputs

| Path | What |
| --- | --- |
| `assets/models/<Model>.fbx` | Weapon and prop meshes for upload (asset type Model). |
| `assets/animations/<Name>.rbxmx` | One KeyframeSequence per animation (XML). |
| `assets/animations/build/<Name>.rbxm` | Binary version built with Rojo, for upload (asset type Animation). |
| `assets/previews/*.png` | Renders used to check the content before upload. |
| `src/shared/Generated/AnimationData.luau` | The same keyframes as Luau data, used when uploaded animations cannot play (for example when the experience is owned by a different account than the animations). |
| `src/shared/Generated/AssetIds.luau` | Written by `tools/upload_assets.py` after upload. |

`AnimationData.luau` format:

```lua
return {
	["Vanguard_Swing1"] = {
		Length = 0.55,
		Looped = false,
		Priority = "Action2",
		Keyframes = {
			{ Time = 0, Easing = "Cubic", Poses = { RightUpperArm = { x, y, z, qx, qy, qz, qw }, ... } },
			...
		},
	},
}
```

Each pose is a position and a quaternion, ready for
`CFrame.new(x, y, z, qx, qy, qz, qw)`. `Easing` is `"Cubic"` (in-out) or
`"Linear"`.
