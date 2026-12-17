"""Hero animations of the fantasy turn (docs/ASSETS.md, "Fantasy turn"), registered into anim_defs.SPECS.

Same conventions as anim_defs.py (Roblox joint space, degrees of CFrame.Angles; only LowerTorso moves). The
contact poses (both hands on the greatsword's and the staff's grips, the bow drawn to the cheek, the shield in
guard and block, the crossbow's string and bolt, twin flintlocks, the overhead chops and the banner with the
soles flat) come from blender/tools/ik_fantasy.py via ik_poses_fantasy.py; blender/tools/check_fantasy_anims.py
checks the feet of the Full animations.

Weapons as AssetLoader.mountWeapon mounts them (Fwd = hand -Y, Up = hand -Z): Hero_BusterSword, Hero_RuneStaff,
Hero_ArmingSword, Hero_HandCrossbow and one Hero_Flintlock in the right hand; Hero_Longbow, Hero_KiteShield and
the second Hero_Flintlock in the left hand.

Holding animations: Bow_Draw ends at full draw and Shield_Block ends with the shield up; the game holds them on
their last key (they don't loop) until the release or the end of the block.
"""

import anim_defs as D
import ik_poses_fantasy as IK
from anim_defs import HD, LH, LLA, LUA, RH, RLA, RUA, STAND, TORSO0, UT, Z0, anim, merge

ARM_KEYS = (RUA, RLA, RH, LUA, LLA, LH)
UPPER_KEYS = (UT, HD) + ARM_KEYS
LEFT_KEYS = (UT, HD, LUA, LLA, LH)
ARMS_LOW = {RUA: (8, 0, 6), RLA: (18, 0, 0), RH: Z0, LUA: (8, 0, -6), LLA: (18, 0, 0), LH: Z0}
LEFT_LOOSE = {LUA: (10, 0, -6), LLA: (22, 0, 0), LH: Z0}


def upper(pose):
    return {k: v for k, v in pose.items() if k in UPPER_KEYS}


def arms(pose):
    return {k: v for k, v in pose.items() if k in ARM_KEYS}


def left(pose):
    return {k: v for k, v in pose.items() if k in LEFT_KEYS}


def full(pose, base=None):
    """A Full key: the pose over the standing legs (and a torso and arms default)."""
    return merge(STAND, TORSO0, ARMS_LOW, base or {}, pose)


# ---------------------------------------------------------------------------
# Greatsword (the Breaker's Hero_BusterSword): two hands on the grip, the blade flat over the right shoulder
# ---------------------------------------------------------------------------
G_HOLD = upper(IK.G_HOLD)

anim("Greatsword_Hold", 1.0, True, "Action", "Upper", [
    (0.0, G_HOLD),
    (0.5, upper(IK.G_HOLD_B)),
], preview="greatsword")

anim("Greatsword_Swing1", 0.6, False, "Action2", "Upper", [          # wide cleave, right to left
    (0.0, G_HOLD),
    (0.14, upper(IK.G_S1_WIND)),
    (0.25, upper(IK.G_S1_HIT)),
    (0.38, upper(IK.G_S1_FOLLOW)),
    (0.6, G_HOLD),
], impact=0.25, preview="greatsword")

anim("Greatsword_Swing2", 0.6, False, "Action2", "Upper", [          # backhand cleave, left to right
    (0.0, G_HOLD),
    (0.15, upper(IK.G_S2_WIND)),
    (0.25, upper(IK.G_S2_HIT)),
    (0.38, upper(IK.G_S2_FOLLOW)),
    (0.6, G_HOLD),
], impact=0.25, preview="greatsword")

anim("Greatsword_Heavy", 1.0, False, "Action2", "Full", [            # overhead chop into the ground ahead
    (0.0, full(G_HOLD)),
    (0.32, full(IK.G_HV_RAISE)),
    (0.55, full(IK.G_HV_HIT)),
    (0.72, full(IK.G_HV_REC)),
    (1.0, full(G_HOLD)),
], impact=0.55, preview="greatsword")

anim("Earth_Slam", 0.9, False, "Action3", "Full", [                  # the Breaker's Earthsplitter: blade driven in
    (0.0, full(G_HOLD)),
    (0.28, full(IK.G_SL_RAISE)),
    (0.5, full(IK.G_SL_HIT)),
    (0.68, full(IK.G_SL_HOLD)),
    (0.9, full(G_HOLD)),
], impact=0.5, preview="greatsword")

# ---------------------------------------------------------------------------
# Longbow (the Ranger): bow in the left hand, the right hand on the string
# ---------------------------------------------------------------------------
B_HOLD = upper(IK.B_HOLD)
B_FULL = upper(IK.B_FULL)

anim("Bow_Hold", 1.0, True, "Action", "Upper", [
    (0.0, B_HOLD),
    (0.5, upper(IK.B_HOLD_B)),
], preview="bow")

anim("Bow_Draw", 0.6, False, "Action2", "Upper", [                   # ends at full draw (the game holds it)
    (0.0, B_HOLD),
    (0.26, upper(IK.B_MID)),
    (0.6, B_FULL),
], preview="bow")

anim("Bow_Release", 0.25, False, "Action3", "Upper", [
    (0.0, B_FULL),
    (0.05, upper(IK.B_RELEASE)),
    (0.25, upper(IK.B_SETTLE)),
], preview="bow")

# ---------------------------------------------------------------------------
# Rune staff (the Arcanist): both hands, the left above the right
# ---------------------------------------------------------------------------
ST_HOLD = upper(IK.ST_HOLD)

anim("Staff_Hold", 1.0, True, "Action", "Upper", [
    (0.0, ST_HOLD),
    (0.5, upper(IK.ST_HOLD_B)),
], preview="staff")

anim("Staff_Cast", 0.5, False, "Action2", "Upper", [                 # point the crystal and loose a bolt
    (0.0, ST_HOLD),
    (0.2, upper(IK.ST_CAST)),
    (0.3, upper(IK.ST_CAST)),
    (0.5, ST_HOLD),
], impact=0.2, preview="staff")

anim("Staff_Heavy", 0.9, False, "Action2", "Upper", [                # gather overhead, then thrust a charged bolt
    (0.0, ST_HOLD),
    (0.36, upper(IK.ST_GATHER)),
    (0.55, upper(IK.ST_THRUST)),
    (0.7, upper(IK.ST_THRUST)),
    (0.9, ST_HOLD),
], impact=0.55, preview="staff")

# ---------------------------------------------------------------------------
# Arming sword and kite shield (the Knight)
# ---------------------------------------------------------------------------
SS_HOLD = upper(IK.SS_HOLD)

anim("SwordShield_Hold", 1.0, True, "Action", "Upper", [
    (0.0, SS_HOLD),
    (0.5, upper(IK.SS_HOLD_B)),
], preview="swordshield")

anim("Sword_Swing1", 0.45, False, "Action2", "Upper", [              # forehand, high right to low left
    (0.0, SS_HOLD),
    (0.09, upper(IK.SW_S1_WIND)),
    (0.18, upper(IK.SW_S1_HIT)),
    (0.29, upper(IK.SW_S1_FOLLOW)),
    (0.45, SS_HOLD),
], impact=0.18, preview="swordshield")

anim("Sword_Swing2", 0.45, False, "Action2", "Upper", [              # backhand, left to right
    (0.0, SS_HOLD),
    (0.09, upper(IK.SW_S2_WIND)),
    (0.18, upper(IK.SW_S2_HIT)),
    (0.29, upper(IK.SW_S2_FOLLOW)),
    (0.45, SS_HOLD),
], impact=0.18, preview="swordshield")

anim("Shield_Block", 0.3, False, "Action3", "Upper", [               # the shield up; the game holds the last key
    (0.0, left(SS_HOLD)),
    (0.3, left(IK.SH_BLOCK)),
], preview="swordshield", preview_base="SwordShield_Hold")

anim("Shield_Bash", 0.5, False, "Action3", "Upper", [                # a shield punch (the Knight's heavy)
    (0.0, left(SS_HOLD)),
    (0.1, left(IK.SH_BASH_WIND)),
    (0.2, left(IK.SH_BASH)),
    (0.3, left(IK.SH_BASH)),
    (0.5, left(SS_HOLD)),
], impact=0.2, preview="swordshield", preview_base="SwordShield_Hold")

# ---------------------------------------------------------------------------
# Hand crossbow (the Cleric): two-handed aim, spanning the string and seating a bolt
# ---------------------------------------------------------------------------
XB_HOLD = upper(IK.XB_HOLD)

anim("Crossbow_Hold", 1.0, True, "Action", "Upper", [
    (0.0, XB_HOLD),
    (0.5, upper(IK.XB_HOLD_B)),
], preview="crossbow")

anim("Crossbow_Fire", 0.2, False, "Action3", "Arms", [
    (0.0, arms(XB_HOLD)),
    (0.04, arms(IK.XB_KICK)),
    (0.2, arms(XB_HOLD)),
], preview="crossbow", preview_base="Crossbow_Hold")

anim("Crossbow_Reload", 1.6, False, "Action3", "Upper", [
    (0.0, XB_HOLD),
    (0.25, upper(IK.XB_RL_STRING)),     # muzzle down, the left hand on the string
    (0.55, upper(IK.XB_RL_PULL)),       # spanned back to the nut
    (0.85, upper(IK.XB_RL_POUCH)),      # a bolt from the left hip
    (1.1, upper(IK.XB_RL_SEAT)),        # laid in the groove
    (1.3, upper(IK.XB_RL_PUSH)),        # pushed home
    (1.6, XB_HOLD),
], preview="crossbow")

# ---------------------------------------------------------------------------
# Twin flintlocks (the Gunslinger)
# ---------------------------------------------------------------------------
FL_HOLD = upper(IK.FL_HOLD)

anim("Flintlock_Hold", 1.0, True, "Action", "Upper", [
    (0.0, FL_HOLD),
    (0.5, upper(IK.FL_HOLD_B)),
], preview="flintlock")

anim("Flintlock_Fire", 0.2, False, "Action3", "Arms", [
    (0.0, arms(FL_HOLD)),
    (0.04, arms(IK.FL_KICK)),
    (0.2, arms(FL_HOLD)),
], preview="flintlock", preview_base="Flintlock_Hold")

anim("Flintlock_Reload", 1.4, False, "Action3", "Upper", [           # reloaded by the pair, muzzles up
    (0.0, FL_HOLD),
    (0.26, upper(IK.FL_RL_UP)),
    (0.52, upper(IK.FL_RL_TAP)),
    (0.78, upper(IK.FL_RL_UP)),
    (1.04, upper(IK.FL_RL_COCK)),
    (1.4, FL_HOLD),
], preview="flintlock")

# ---------------------------------------------------------------------------
# Skills: a one-handed cast or throw with the left hand (Q/F), the banner, the earth slam (above)
# ---------------------------------------------------------------------------
anim("Spell_Throw", 0.6, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, LEFT_LOOSE)),
    (0.2, left(IK.SP_WIND)),
    (0.3, left(IK.SP_RELEASE)),
    (0.42, left(IK.SP_FOLLOW)),
    (0.6, merge(TORSO0, LEFT_LOOSE)),
], impact=0.3, preview="spell", preview_base="Staff_Hold")

anim("Banner_Plant", 0.8, False, "Action3", "Full", [                # the Knight's rally banner, driven in
    (0.0, full({})),
    (0.25, full(IK.BN_RAISE)),
    (0.5, full(IK.BN_HIT)),
    (0.62, full(IK.BN_HOLD)),
    (0.8, full({})),
], impact=0.5, preview="banner")


D.EXPECTED.update({
    # docs/ASSETS.md, "Fantasy turn": (length, loop, priority, keys, impact)
    "Greatsword_Hold": (1.0, True, "Action", "Upper", None),
    "Greatsword_Swing1": (0.6, False, "Action2", "Upper", 0.25),
    "Greatsword_Swing2": (0.6, False, "Action2", "Upper", 0.25),
    "Greatsword_Heavy": (1.0, False, "Action2", "Full", 0.55),
    "Bow_Hold": (1.0, True, "Action", "Upper", None),
    "Bow_Draw": (0.6, False, "Action2", "Upper", None),
    "Bow_Release": (0.25, False, "Action3", "Upper", None),
    "Staff_Hold": (1.0, True, "Action", "Upper", None),
    "Staff_Cast": (0.5, False, "Action2", "Upper", 0.2),
    "Staff_Heavy": (0.9, False, "Action2", "Upper", 0.55),
    "SwordShield_Hold": (1.0, True, "Action", "Upper", None),
    "Sword_Swing1": (0.45, False, "Action2", "Upper", 0.18),
    "Sword_Swing2": (0.45, False, "Action2", "Upper", 0.18),
    "Shield_Block": (0.3, False, "Action3", "Upper", None),
    "Shield_Bash": (0.5, False, "Action3", "Upper", 0.2),
    "Crossbow_Hold": (1.0, True, "Action", "Upper", None),
    "Crossbow_Fire": (0.2, False, "Action3", "Arms", None),
    "Crossbow_Reload": (1.6, False, "Action3", "Upper", None),
    "Flintlock_Hold": (1.0, True, "Action", "Upper", None),
    "Flintlock_Fire": (0.2, False, "Action3", "Arms", None),
    "Flintlock_Reload": (1.4, False, "Action3", "Upper", None),
    "Spell_Throw": (0.6, False, "Action3", "Upper", 0.3),
    "Banner_Plant": (0.8, False, "Action3", "Full", 0.5),
    "Earth_Slam": (0.9, False, "Action3", "Full", 0.5),
})
FANTASY = [s["name"] for s in D.SPECS if s["preview"] in
           ("greatsword", "bow", "staff", "swordshield", "crossbow", "flintlock", "spell", "banner")]
