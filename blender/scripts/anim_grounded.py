"""Animations of the grounded rebuild (docs/ASSETS.md, "Animations"), registered into anim_defs.SPECS.

Same conventions as anim_defs.py (Roblox joint space, degrees of CFrame.Angles; only LowerTorso moves).
Contact poses (the two-handed pistol grip, the reload, crouch legs with flat feet, the bandage wrap, the
syringe jab, the medkit kneel) come from blender/tools/ik_grounded.py via ik_poses_grounded.py; the rest are
authored here and checked with blender/tools/check_grounded_anims.py (feet on the ground, nothing below it).

Keys "Legs" = LowerTorso and the six leg joints (the contract's "Legs + LowerTorso").
"""

import anim_defs as D
import ik_poses_grounded as IK
from anim_defs import (HD, LF, LH, LLA, LLL, LT, LUA, LUL, RF, RH, RLA, RLL, RUA, RUL, STAND, TORSO0, UT, Z0,
                       Z_UPPER, anim, legs, merge)

ARMS_LOW = {RUA: (8, 0, 6), RLA: (18, 0, 0), RH: Z0, LUA: (8, 0, -6), LLA: (18, 0, 0), LH: Z0}

# ---------------------------------------------------------------------------
# Pistol (P9): isosceles two-handed hold, the left hand wrapping the right
# ---------------------------------------------------------------------------
anim("Pistol_Hold", 1.0, True, "Action", "Upper", [
    (0.0, merge(IK.P_TORSO, IK.P_HOLD)),
    (0.5, merge({UT: (-7.2, 0, 0), HD: (4.2, 0, 0)}, IK.P_HOLD_B)),
], preview="pistol")

anim("Pistol_Fire", 0.15, False, "Action3", "Arms", [
    (0.0, IK.P_HOLD),
    (0.04, IK.P_KICK),
    (0.15, IK.P_HOLD),
], preview="pistol", preview_base="Pistol_Hold")

anim("Pistol_Reload", 1.4, False, "Action3", "Upper", [
    (0.0, merge(IK.P_TORSO, IK.P_HOLD)),
    (0.14, merge(IK.P_RL_BODY, IK.P_RL_DROP)),      # magazine out, the left hand drops it
    (0.38, merge(IK.P_RL_BODY, IK.P_RL_POUCH)),     # a new one from the left hip
    (0.6, merge(IK.P_RL_BODY, IK.P_RL_BRING)),      # under the grip
    (0.72, merge(IK.P_RL_BODY, IK.P_RL_SEAT)),      # slap it in
    (0.92, merge(IK.P_RL_BODY, IK.P_RL_GRAB)),      # over the slide
    (1.04, merge(IK.P_RL_BODY, IK.P_RL_RACK)),      # rack it
    (1.4, merge(IK.P_TORSO, IK.P_HOLD)),
], preview="pistol")

SPR_L_BACK = {LUA: (-38, 0, -6), LLA: (72, 0, 0), LH: Z0}
SPR_L_FWD = {LUA: (50, 0, -8), LLA: (96, 0, 0), LH: Z0}
anim("Pistol_Sprint", 0.8, True, "Action", "Upper", [
    (0.0, merge({UT: (-10, 5, 0), HD: (8, -5, 0)}, IK.P_SPRINT_R, SPR_L_BACK)),
    (0.4, merge({UT: (-10, -5, 0), HD: (8, 5, 0)}, IK.P_SPRINT_R, SPR_L_FWD)),
], preview="pistol")

# ---------------------------------------------------------------------------
# One-handed blade (Machete, Knife): blade forward and up at the right side, edge down
# ---------------------------------------------------------------------------
M_HOLD_R = {RUA: (22, 0, 10), RLA: (72, 0, 0), RH: (10, 0, 0)}
M_HOLD_L = {LUA: (36, 0, -12), LLA: (42, 0, 0), LH: Z0}
M_HOLD = merge(M_HOLD_R, M_HOLD_L)

anim("Melee1H_Hold", 1.0, True, "Action", "Arms", [
    (0.0, M_HOLD),
    (0.5, merge(M_HOLD, {RUA: (24, 0, 10), LUA: (38, 0, -12)})),
], preview="melee")

anim("Melee1H_Swing1", 0.45, False, "Action2", "Upper", [            # forehand, high right to low left
    (0.0, merge(TORSO0, M_HOLD)),
    (0.09, {UT: (4, -30, 0), HD: (0, 22, 0), RUA: (165, -10, 55), RLA: (60, 0, 0), RH: (-20, 0, 0),
            LUA: (45, 0, -25), LLA: (35, 0, 0), LH: Z0}),
    (0.18, {UT: (-12, 28, 0), HD: (-6, -22, 0), RUA: (82, 0, -35), RLA: (14, 0, 0), RH: (0, 0, 0),
            LUA: (22, 0, -30), LLA: (25, 0, 0)}),
    (0.29, {UT: (-15, 38, 0), HD: (-6, -30, 0), RUA: (40, 0, -50), RLA: (25, 0, 0), RH: (-10, 0, 0),
            LUA: (12, 0, -35)}),
    (0.45, merge(TORSO0, M_HOLD)),
], impact=0.18, preview="melee")

anim("Melee1H_Swing2", 0.45, False, "Action2", "Upper", [            # backhand, left to right
    (0.0, merge(TORSO0, M_HOLD)),
    (0.09, {UT: (2, 32, 0), HD: (0, -24, 0), RUA: (95, 0, -75), RLA: (95, 0, 0), RH: (0, -90, 0),
            LUA: (30, 0, -20), LLA: (40, 0, 0), LH: Z0}),
    (0.18, {UT: (-8, -20, 0), HD: (-4, 15, 0), RUA: (88, 0, 25), RLA: (10, 0, 0), RH: (0, -90, 0)}),
    (0.29, {UT: (-10, -32, 0), HD: (-4, 25, 0), RUA: (70, 0, 55), RLA: (20, 0, 0), RH: (0, -60, 0)}),
    (0.45, merge(TORSO0, M_HOLD)),
], impact=0.18, preview="melee")

anim("Melee1H_Heavy", 0.8, False, "Action2", "Upper", [              # big overhead chop
    (0.0, merge(TORSO0, M_HOLD)),
    (0.25, {UT: (12, -8, 0), HD: (8, 6, 0), RUA: (200, 0, -15), RLA: (70, 0, 0), RH: (-25, 0, 0),
            LUA: (75, 0, -10), LLA: (20, 0, 0), LH: Z0}),
    (0.36, {UT: (0, -4, 0), HD: (2, 3, 0), RUA: (170, 0, -12), RLA: (35, 0, 0), RH: (-10, 0, 0)}),
    (0.45, {UT: (-28, 5, 0), HD: (-12, 0, 0), RUA: (75, 0, -12), RLA: (5, 0, 0), RH: (5, 0, 0),
            LUA: (15, 0, -25), LLA: (35, 0, 0)}),
    (0.6, {UT: (-30, 5, 0), RUA: (55, 0, -12), RLA: (10, 0, 0)}),
    (0.8, merge(TORSO0, M_HOLD)),
], impact=0.45, preview="melee")

# ---------------------------------------------------------------------------
# Crouch (legs and LowerTorso only; the upper body plays whatever hold is on)
# ---------------------------------------------------------------------------
anim("Crouch_Idle", 1.0, True, "Movement", "Legs", [
    (0.0, merge({LT: IK.CROUCH_LT}, IK.CROUCH_LEGS)),
    (0.5, merge({LT: IK.CROUCH_LT_B}, IK.CROUCH_LEGS_B)),
], preview="crouch", preview_base="Commando_Hold")

_cw = IK.CROUCH_WALK
anim("Crouch_Walk", 0.9, True, "Movement", "Legs", [
    (0.0, _cw["CW_L"]), (0.225, _cw["CW_PASS_R"]), (0.45, _cw["CW_R"]), (0.675, _cw["CW_PASS_L"]),
], preview="crouch", preview_base="Commando_Hold")

# ---------------------------------------------------------------------------
# Slide: feet first, leaning back, leading (right) leg out, trailing leg tucked
# ---------------------------------------------------------------------------
SL_ARMS = {RUA: (55, 0, 22), RLA: (35, 0, 0), RH: Z0, LLA: (12, 0, 0), LH: Z0}
SL_POSE = merge({UT: (-12, 0, 0), HD: (-16, 0, 0)}, IK.SLIDE)       # LowerTorso 1.57 down, from ik_grounded
anim("Slide", 0.7, False, "Action4", "Full", [
    (0.0, merge(STAND, TORSO0, ARMS_LOW)),
    (0.08, merge({UT: (-6, 0, 0), HD: (-8, 0, 0)}, IK.SLIDE_IN, SL_ARMS, {LUA: (-20, 0, -20)})),
    (0.18, merge(SL_POSE, SL_ARMS)),
    (0.5, merge(SL_POSE, SL_ARMS, {RUA: (58, 0, 24)})),
    (0.62, merge({UT: (-14, 0, 0), HD: (-6, 0, 0)}, IK.SLIDE_OUT, ARMS_LOW)),
    (0.7, merge(legs(12, -24, 12, -0.1), TORSO0, ARMS_LOW)),
], preview="slide")

# ---------------------------------------------------------------------------
# Medical
# ---------------------------------------------------------------------------
_w = IK.BD_WRAPS
anim("Use_Bandage", 1.8, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, ARMS_LOW)),
    (0.25, merge(IK.BD_BODY, IK.BD_LEFT, _w[0])),
    (0.45, merge(IK.BD_BODY, IK.BD_LEFT, _w[1])),
    (0.65, merge(IK.BD_BODY, IK.BD_LEFT, _w[2])),
    (0.85, merge(IK.BD_BODY, IK.BD_LEFT, _w[3])),
    (1.05, merge(IK.BD_BODY, IK.BD_LEFT, _w[4])),
    (1.25, merge(IK.BD_BODY, IK.BD_LEFT, _w[5])),
    (1.45, merge(IK.BD_BODY, IK.BD_LEFT, _w[0])),
    (1.8, merge(TORSO0, ARMS_LOW)),
], preview="kit")

anim("Use_Syringe", 0.8, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, ARMS_LOW)),
    (0.2, merge(IK.SY_BODY, IK.SY_RAISE)),
    (0.35, merge(IK.SY_BODY, IK.SY_JAB)),
    (0.5, merge(IK.SY_BODY, IK.SY_JAB)),
    (0.8, merge(TORSO0, ARMS_LOW)),
], preview="kit")

MK = merge({LT: IK.MK_LT}, IK.MK_LEGS, IK.MK_BODY, IK.MK_LEFT)
anim("Use_Medkit", 2.0, True, "Action3", "Full", [
    (0.0, merge(MK, IK.MK_ARM)),
    (0.5, merge(MK, IK.MK_ARM2)),
    (1.0, merge(MK, IK.MK_CHEST)),
    (1.5, merge(MK, IK.MK_CHEST2)),
], preview="kit")

# ---------------------------------------------------------------------------
# Vanguard moves: shove kick and rally
# ---------------------------------------------------------------------------
GUARD = {RUA: (62, 0, -12), RLA: (92, 0, 0), RH: Z0, LUA: (62, 0, 12), LLA: (92, 0, 0), LH: Z0}
CHAMBER = {LT: (-5, 0, 0, 0, -0.0, 0), UT: (6, 0, 0), HD: (-4, 0, 0),
           RUL: (100, 0, 0), RLL: (-110, 0, 0), RF: (25, 0, 0), LUL: (8, 0, 0), LLL: (-16, 0, 0), LF: (8, 0, 0)}
anim("Shove_Kick", 0.6, False, "Action3", "Full", [
    (0.0, merge(STAND, TORSO0, GUARD)),
    (0.12, merge(CHAMBER, GUARD)),
    (0.25, {LT: (8, 0, 0, 0, -0.04, -0.15), UT: (10, 0, 0), HD: (-12, 0, 0),
            RUL: (88, 0, 0), RLL: (-8, 0, 0), RF: (-35, 0, 0), LUL: (-6, 0, 0), LLL: (-18, 0, 0), LF: (16, 0, 0),
            RUA: (22, 0, 22), RLA: (40, 0, 0), RH: Z0, LUA: (32, 0, -25), LLA: (50, 0, 0), LH: Z0}),
    (0.38, merge(CHAMBER, GUARD)),
    (0.6, merge(STAND, TORSO0, GUARD)),
], impact=0.25, preview="kit")

anim("Rally_Shout", 1.0, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, ARMS_LOW)),
    (0.22, {UT: (10, 8, 0), HD: (22, -6, 0), RUA: (170, 0, -18), RLA: (25, 0, 0), RH: Z0,
            LUA: (25, 0, -30), LLA: (60, 0, 0), LH: Z0}),
    (0.4, {UT: (12, 8, 0), HD: (26, -6, 0), RUA: (178, 0, -15), RLA: (12, 0, 0)}),
    (0.6, {RUA: (168, 0, -18), RLA: (28, 0, 0)}),
    (0.78, {RUA: (176, 0, -15), RLA: (14, 0, 0)}),
    (1.0, merge(TORSO0, ARMS_LOW)),
], preview="kit")

# ---------------------------------------------------------------------------
# Infected
# ---------------------------------------------------------------------------
Z_STANCE = merge(legs(10, -20, 10, -0.1), Z_UPPER)


def run_key(phase, lt_y, yaw):
    """Infected sprint key. phase 0: right foot contact, 1: right push / left swing (mirrored for 2, 3)."""
    if phase in (0, 2):
        front, back = (50, -25, -8), (-40, -45, 22)
    else:
        front, back = (0, -18, 6), (62, -112, 12)
    r, l = (front, back) if phase in (0, 1) else (back, front)
    if phase in (1, 3):
        r, l = (front, back) if phase == 1 else (back, front)
    s = 1 if phase in (0, 1) else -1
    return {LT: (-12, 8 * s, 0, 0, lt_y, 0), UT: (-28, -6 * s, 0), HD: (24, 0, 0),
            RUL: (r[0], 0, 0), RLL: (r[1], 0, 0), RF: (r[2], 0, 0),
            LUL: (l[0], 0, 0), LLL: (l[1], 0, 0), LF: (l[2], 0, 0),
            RUA: (-58 if s > 0 else -22, 0, 30), RLA: (55 if s > 0 else 35, 0, 0), RH: (0, 0, 10),
            LUA: (-22 if s > 0 else -58, 0, -30), LLA: (35 if s > 0 else 55, 0, 0), LH: (0, 0, -10)}


anim("Infected_Run", 0.6, True, "Movement", "Full", [
    (0.0, run_key(0, -0.16, 0)), (0.15, run_key(1, 0.04, 0)), (0.3, run_key(2, -0.16, 0)),
    (0.45, run_key(3, 0.04, 0)),
], preview="infected")

anim("Infected_Scream", 1.2, False, "Action2", "Upper", [
    (0.0, Z_UPPER),
    (0.3, {UT: (-30, 0, 0), HD: (-25, 0, 0), RUA: (30, 0, 15), RLA: (80, 0, 0), RH: Z0,
           LUA: (30, 0, -15), LLA: (80, 0, 0), LH: Z0}),
    (0.45, {UT: (18, 0, 0), HD: (35, 0, 0), RUA: (25, 0, 85), RLA: (20, 0, 0), RH: (0, 0, 20),
            LUA: (25, 0, -85), LLA: (20, 0, 0), LH: (0, 0, -20)}),
    (0.6, {UT: (20, 0, 2), HD: (38, 0, -3), RUA: (28, 0, 88), LUA: (28, 0, -88)}),
    (0.75, {UT: (17, 0, -2), HD: (34, 0, 3), RUA: (24, 0, 84), LUA: (24, 0, -84)}),
    (0.9, {UT: (19, 0, 1), HD: (37, 0, -2), RUA: (27, 0, 87), LUA: (27, 0, -87)}),
    (1.2, Z_UPPER),
], impact=0.45, preview="infected")

anim("Infected_Lunge", 0.6, False, "Action2", "Full", [
    (0.0, Z_STANCE),
    (0.12, merge(legs(58, -104, 46, -0.56, (-14, 0, 0)), {UT: (-24, 0, 0), HD: (22, 0, 0),
                 RUA: (-40, 0, 20), RLA: (30, 0, 0), RH: Z0, LUA: (-40, 0, -20), LLA: (30, 0, 0), LH: Z0})),
    (0.3, {LT: (-30, 0, 0, 0, -0.42, -0.9), UT: (-8, 0, 0), HD: (26, 0, 0),
           RUL: (-22, 0, 0), RLL: (-20, 0, 0), RF: (35, 0, 0), LUL: (-2, 0, 0), LLL: (-35, 0, 0), LF: (30, 0, 0),
           RUA: (165, 0, -10), RLA: (10, 0, 0), RH: (-15, 0, 0), LUA: (165, 0, 10), LLA: (10, 0, 0), LH: (-15, 0, 0)}),
    (0.45, {LT: (-20, 0, 0, 0, -0.58, -0.6), UT: (-20, 0, 0), HD: (18, 0, 0),
            RUL: (70, 0, 0), RLL: (-110, 0, 0), RF: (40, 0, 0), LUL: (40, 0, 0), LLL: (-100, 0, 0), LF: (55, 0, 0),
            RUA: (60, 0, -10), RLA: (20, 0, 0), RH: Z0, LUA: (60, 0, 10), LLA: (20, 0, 0), LH: Z0}),
    (0.6, Z_STANCE),
], impact=0.3, preview="infected")

anim("Infected_Stagger", 0.5, False, "Action3", "Upper", [
    (0.0, Z_UPPER),
    (0.08, {UT: (22, 12, -8), HD: (28, -10, 6), RUA: (50, 0, 40), RLA: (30, 0, 0), RH: Z0,
            LUA: (35, 0, -50), LLA: (40, 0, 0), LH: Z0}),
    (0.22, {UT: (12, 6, -4), HD: (14, -4, 3), RUA: (60, 0, 20), LUA: (55, 0, -25)}),
    (0.5, Z_UPPER),
], preview="infected")

BR_STANCE = merge({LT: (0, 0, 0, 0, -0.05, 0), RUL: (10, 0, 8), RLL: (-20, 0, 0), RF: (10, 0, -8),
                   LUL: (10, 0, -8), LLL: (-20, 0, 0), LF: (10, 0, 8)},
                  {UT: (-14, 0, 0), HD: (-4, 0, 0), RUA: (22, 0, 18), RLA: (25, 0, 0), RH: Z0,
                   LUA: (22, 0, -18), LLA: (25, 0, 0), LH: Z0})
BR_LOW = {LT: (-15, 0, 0, 0, -0.42, -0.2), UT: (-40, 0, 0), HD: (-5, 0, 0),
          RUA: (70, 0, -25), RLA: (10, 0, 0), RH: Z0, LUA: (70, 0, 25), LLA: (10, 0, 0), LH: Z0,
          RUL: (58, 0, 8), RLL: (-88, 0, 0), RF: (45, 0, -8), LUL: (58, 0, -8), LLL: (-88, 0, 0), LF: (45, 0, 8)}
anim("Brute_Windup", 1.0, False, "Action2", "Full", [
    (0.0, BR_STANCE),
    (0.45, merge(BR_STANCE, {LT: (6, 0, 0, 0, 0.02, 0), UT: (16, 0, 0), HD: (12, 0, 0),
                             RUA: (178, 0, -22), RLA: (35, 0, 0), LUA: (178, 0, 22), LLA: (35, 0, 0),
                             RUL: (-2, 0, 8), RLL: (-8, 0, 0), RF: (4, 0, -8),
                             LUL: (-2, 0, -8), LLL: (-8, 0, 0), LF: (4, 0, 8)})),
    (0.75, merge(BR_STANCE, {LT: (8, 0, 0, 0, 0.04, 0), UT: (20, 0, 0), HD: (14, 0, 0),
                             RUA: (188, 0, -20), RLA: (30, 0, 0), LUA: (188, 0, 20), LLA: (30, 0, 0),
                             RUL: (-4, 0, 8), RLL: (-6, 0, 0), RF: (4, 0, -8),
                             LUL: (-4, 0, -8), LLL: (-6, 0, 0), LF: (4, 0, 8)})),
    (0.85, BR_LOW),
    (1.0, merge(BR_LOW, {LT: (-14, 0, 0, 0, -0.4, -0.2), UT: (-38, 0, 0)})),
], impact=0.85, preview="brute")


def charge_key(phase):
    s = 1 if phase in (0, 1) else -1
    if phase in (0, 2):
        front, back = (42, -30, -6), (-28, -40, 20)
        y = -0.08
    else:
        front, back = (4, -20, 6), (55, -100, 12)
        y = 0.04
    r, l = (front, back) if s > 0 else (back, front)
    return {LT: (-10, 6 * s, 0, 0, y, 0), UT: (-38, -4 * s, 0), HD: (-10, 0, 0),
            RUL: (r[0], 0, 6), RLL: (r[1], 0, 0), RF: (r[2], 0, -6),
            LUL: (l[0], 0, -6), LLL: (l[1], 0, 0), LF: (l[2], 0, 6),
            RUA: (10 - 18 * s, 0, 22), RLA: (30, 0, 0), RH: Z0, LUA: (10 + 18 * s, 0, -22), LLA: (30, 0, 0), LH: Z0}


anim("Brute_Charge", 0.7, True, "Movement", "Full", [
    (0.0, charge_key(0)), (0.175, charge_key(1)), (0.35, charge_key(2)), (0.525, charge_key(3)),
], preview="brute")

CURL = merge({UT: (-38, 0, 0), HD: (-35, 0, 0), RLA: (125, 0, 0), RH: Z0, LLA: (125, 0, 0), LH: Z0}, IK.CURL)
anim("Shellback_Curl", 1.0, True, "Action2", "Full", [
    (0.0, CURL),
    (0.5, merge(CURL, {LT: (IK.CURL[LT][0] + 2, 0, 0, 0, IK.CURL[LT][4] + 0.03, IK.CURL[LT][5]), UT: (-36, 0, 0)})),
], preview="infected")

BOSS_STANCE = merge({LT: (0, 0, 0, 0, -0.08, 0), RUL: (14, 0, 10), RLL: (-28, 0, 0), RF: (14, 0, -10),
                     LUL: (14, 0, -10), LLL: (-28, 0, 0), LF: (14, 0, 10)},
                    {UT: (-12, 0, 0), HD: (-4, 0, 0), RUA: (25, 0, 20), RLA: (30, 0, 0), RH: Z0,
                     LUA: (25, 0, -20), LLA: (30, 0, 0), LH: Z0})
anim("Boss_Roar", 1.6, False, "Action2", "Full", [
    (0.0, BOSS_STANCE),
    (0.35, merge(BOSS_STANCE, {LT: (-10, 0, 0, 0, -0.2, 0), UT: (-24, 0, 0), HD: (-20, 0, 0),
                               RUA: (40, 0, 20), RLA: (90, 0, 0), LUA: (40, 0, -20), LLA: (90, 0, 0),
                               RUL: (26, 0, 10), RLL: (-50, 0, 0), RF: (24, 0, -10),
                               LUL: (26, 0, -10), LLL: (-50, 0, 0), LF: (24, 0, 10)})),
    (0.6, merge(BOSS_STANCE, {LT: (5, 0, 0, 0, -0.03, 0), UT: (18, 0, 0), HD: (28, 0, 0),
                              RUA: (35, 0, 80), RLA: (25, 0, 0), LUA: (35, 0, -80), LLA: (25, 0, 0),
                              RUL: (6, 0, 14), RF: (8, 0, -14), LUL: (6, 0, -14), LF: (8, 0, 14),
                              RLL: (-14, 0, 0), LLL: (-14, 0, 0)})),
    (0.85, {UT: (21, 0, 2), HD: (31, 0, -2), RUA: (38, 0, 84), LUA: (38, 0, -84)}),
    (1.1, {UT: (17, 0, -2), HD: (27, 0, 2), RUA: (33, 0, 78), LUA: (33, 0, -78)}),
    (1.3, {UT: (19, 0, 0), HD: (29, 0, 0), RUA: (36, 0, 82), LUA: (36, 0, -82)}),
    (1.6, BOSS_STANCE),
], preview="boss")

SPEW = merge(BOSS_STANCE, {LT: (-12, 0, 0, 0, -0.18, 0), UT: (-32, 0, 0), HD: (-6, 0, 0),
                           RUA: (35, 0, 50), RLA: (40, 0, 0), LUA: (35, 0, -50), LLA: (40, 0, 0),
                           RUL: (30, 0, 10), RLL: (-50, 0, 0), RF: (20, 0, -10),
                           LUL: (30, 0, -10), LLL: (-50, 0, 0), LF: (20, 0, 10)})
anim("Boss_Spew", 1.4, False, "Action2", "Full", [
    (0.0, BOSS_STANCE),
    (0.3, merge(BOSS_STANCE, {LT: (4, 0, 0, 0, -0.1, 0), UT: (15, 0, 0), HD: (22, 0, 0),
                              RUA: (-20, 0, 30), LUA: (-20, 0, -30)})),
    (0.5, SPEW),
    (0.85, merge(SPEW, {UT: (-32, 18, 0), HD: (-6, 8, 0)})),
    (1.2, merge(SPEW, {UT: (-32, -18, 0), HD: (-6, -8, 0)})),
    (1.4, BOSS_STANCE),
], impact=0.5, preview="boss")

anim("Boss_Stomp", 1.2, False, "Action2", "Full", [
    (0.0, BOSS_STANCE),
    (0.45, merge(BOSS_STANCE, {LT: (4, 0, 0, 0, 0.0, 0), UT: (6, 0, 0), HD: (0, 0, 0),
                               RUL: (100, 0, 6), RLL: (-85, 0, 0), RF: (15, 0, -6),
                               LUL: (2, 0, -6), LLL: (-6, 0, 0), LF: (4, 0, 6),
                               RUA: (50, 0, 45), RLA: (30, 0, 0), LUA: (50, 0, -45), LLA: (30, 0, 0)})),
    (0.7, merge(BOSS_STANCE, {LT: (-6, 0, 0, 0, -0.28, 0), UT: (-22, 0, 0), HD: (-8, 0, 0),
                              RUL: (40, 0, 10), RLL: (-60, 0, 0), RF: (26, 0, -10),
                              LUL: (40, 0, -10), LLL: (-74, 0, 0), LF: (40, 0, 10),
                              RUA: (20, 0, 25), RLA: (30, 0, 0), LUA: (20, 0, -25), LLA: (30, 0, 0)})),
    (0.9, merge(BOSS_STANCE, {LT: (-4, 0, 0, 0, -0.22, 0), UT: (-18, 0, 0),
                              RUL: (34, 0, 10), RLL: (-54, 0, 0), RF: (24, 0, -10),
                              LUL: (34, 0, -10), LLL: (-64, 0, 0), LF: (34, 0, 10)})),
    (1.2, BOSS_STANCE),
], impact=0.7, preview="boss")

anim("Binder_Tether", 1.0, True, "Action2", "Upper", [
    (0.0, {UT: (8, 6, 0), HD: (-6, -4, 0), RUA: (95, 0, -8), RLA: (10, 0, 0), RH: Z0,
           LUA: (45, 0, 15), LLA: (110, 0, 0), LH: Z0}),
    (0.5, {UT: (8, -6, 0), HD: (-6, 4, 0), RUA: (45, 0, -15), RLA: (110, 0, 0), RH: Z0,
           LUA: (95, 0, 8), LLA: (10, 0, 0), LH: Z0}),
], preview="infected")

anim("Leech_Link", 1.2, True, "Action2", "Upper", [
    (0.0, {UT: (6, 0, 5), HD: (24, 0, 8), RUA: (25, 0, 78), RLA: (20, 0, 0), RH: (0, 0, 15),
           LUA: (25, 0, -72), LLA: (25, 0, 0), LH: (0, 0, -15)}),
    (0.6, {UT: (8, 0, -5), HD: (26, 0, -8), RUA: (28, 0, 72), RLA: (25, 0, 0), RH: (0, 0, 15),
           LUA: (28, 0, -78), LLA: (20, 0, 0), LH: (0, 0, -15)}),
], preview="infected")


def stalk_key(phase):
    s = 1 if phase in (0, 1) else -1
    if phase in (0, 2):
        front, back, y = (32, -8, -12), (-28, -25, 18), -0.12
    else:
        front, back, y = (0, -6, 0), (22, -58, 10), -0.0
    r, l = (front, back) if s > 0 else (back, front)
    return {LT: (0, -5 * s, 0, 0, y, 0), UT: (-14, 5 * s, 0), HD: (-8, -5 * s, 22),
            RUL: (r[0], 0, 0), RLL: (r[1], 0, 0), RF: (r[2], 0, 0),
            LUL: (l[0], 0, 0), LLL: (l[1], 0, 0), LF: (l[2], 0, 0),
            RUA: (-12 * s, 0, 6), RLA: (12, 0, 0), RH: Z0, LUA: (12 * s, 0, -6), LLA: (12, 0, 0), LH: Z0}


anim("Stalker_Walk", 1.4, True, "Movement", "Full", [
    (0.0, stalk_key(0)), (0.35, stalk_key(1)), (0.7, stalk_key(2)), (1.05, stalk_key(3)),
], preview="infected")


D.EXPECTED.update({
    # docs/ASSETS.md: (length, loop, priority, keys, impact)
    "Pistol_Hold": (1.0, True, "Action", "Upper", None),
    "Pistol_Fire": (0.15, False, "Action3", "Arms", None),
    "Pistol_Reload": (1.4, False, "Action3", "Upper", None),
    "Pistol_Sprint": (0.8, True, "Action", "Upper", None),
    "Melee1H_Hold": (1.0, True, "Action", "Arms", None),
    "Melee1H_Swing1": (0.45, False, "Action2", "Upper", 0.18),
    "Melee1H_Swing2": (0.45, False, "Action2", "Upper", 0.18),
    "Melee1H_Heavy": (0.8, False, "Action2", "Upper", 0.45),
    "Crouch_Idle": (1.0, True, "Movement", "Legs", None),
    "Crouch_Walk": (0.9, True, "Movement", "Legs", None),
    "Slide": (0.7, False, "Action4", "Full", None),
    "Use_Bandage": (1.8, False, "Action3", "Upper", None),
    "Use_Syringe": (0.8, False, "Action3", "Upper", None),
    "Use_Medkit": (2.0, True, "Action3", "Full", None),
    "Shove_Kick": (0.6, False, "Action3", "Full", 0.25),
    "Rally_Shout": (1.0, False, "Action3", "Upper", None),
    "Infected_Run": (0.6, True, "Movement", "Full", None),
    "Infected_Scream": (1.2, False, "Action2", "Upper", 0.45),
    "Infected_Lunge": (0.6, False, "Action2", "Full", 0.3),
    "Infected_Stagger": (0.5, False, "Action3", "Upper", None),
    "Brute_Windup": (1.0, False, "Action2", "Full", 0.85),
    "Brute_Charge": (0.7, True, "Movement", "Full", None),
    "Shellback_Curl": (1.0, True, "Action2", "Full", None),
    "Boss_Roar": (1.6, False, "Action2", "Full", None),
    "Boss_Spew": (1.4, False, "Action2", "Full", 0.5),
    "Boss_Stomp": (1.2, False, "Action2", "Full", 0.7),
    "Binder_Tether": (1.0, True, "Action2", "Upper", None),
    "Leech_Link": (1.2, True, "Action2", "Upper", None),
    "Stalker_Walk": (1.4, True, "Movement", "Full", None),
})
GROUNDED = [s["name"] for s in D.SPECS if s["name"] in D.EXPECTED and s["preview"] in
            ("pistol", "melee", "crouch", "slide", "kit", "infected", "brute", "boss")]
