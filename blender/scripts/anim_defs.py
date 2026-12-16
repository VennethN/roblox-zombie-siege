"""Animation tables, authored in Roblox joint space.

Each key: (time_seconds, {Part: (rx, ry, rz)}) with degrees of Roblox
CFrame.Angles(rx, ry, rz) = that joint's Motor6D.Transform. `LowerTorso` may
add a position (x, y, z) in studs. A joint missing from a key keeps its value
from the previous key. `"_ease": "Linear"` on a key overrides the easing of the
segment that starts at that key.

Sign cheat sheet (Roblox joint space):
  shoulder +X raises the arm forward (90 = horizontal, 180 = straight up)
  right shoulder +Z raises it sideways out, left shoulder -Z does the same
  elbow +X bends the forearm forward, knee -X bends the shin back
  hip +X lifts the thigh forward, waist -X leans forward, neck -X nods down
  +Y on LowerTorso/UpperTorso turns the body to its left (counter-clockwise from above)
Weapons point out of the bottom of the fist (hand -Y), edge/top along hand -Z.

The contract (docs/ASSET_CONTRACT.md) fixes the names, lengths, loop flags,
priorities, keyed joint sets and impact times.
"""

LT, UT, HD = "LowerTorso", "UpperTorso", "Head"
RUA, RLA, RH = "RightUpperArm", "RightLowerArm", "RightHand"
LUA, LLA, LH = "LeftUpperArm", "LeftLowerArm", "LeftHand"
RUL, RLL, RF = "RightUpperLeg", "RightLowerLeg", "RightFoot"
LUL, LLL, LF = "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"

Z0 = (0, 0, 0)
SPECS = []


def anim(name, length, loop, priority, keys_kind, keys, easing="Cubic", impact=None, preview="hero",
         preview_base=None):
    """preview_base: for previews only, an animation posed underneath (this one is an overlay in game)."""
    SPECS.append({
        "name": name, "length": length, "loop": loop, "priority": priority,
        "keys_kind": keys_kind, "keys": keys, "easing": easing, "impact": impact, "preview": preview,
        "preview_base": preview_base,
    })


def merge(*dicts, **extra):
    out = {}
    for d in dicts:
        out.update(d)
    out.update(extra)
    return out


def legs(hip=0, knee=0, ankle=0, drop=0.0, lt=(0, 0, 0)):
    """Symmetric leg pose plus LowerTorso rotation/drop."""
    return {
        LT: (lt[0], lt[1], lt[2], 0, drop, 0),
        RUL: (hip, 0, 0), RLL: (knee, 0, 0), RF: (ankle, 0, 0),
        LUL: (hip, 0, 0), LLL: (knee, 0, 0), LF: (ankle, 0, 0),
    }


STAND = legs()

# ---------------------------------------------------------------------------
# Vanguard: buster sword in the right hand
# ---------------------------------------------------------------------------
V_HOLD = {RUA: (30, 0, 15), RLA: (100, 0, 0), RH: (105, 0, 0)}
V_HOLD_B = {RUA: (33, 0, 15), RLA: (103, 0, 0), RH: (105, 0, 0)}
L_REST = {LUA: Z0, LLA: (10, 0, 0), LH: Z0}
TORSO0 = {UT: Z0, HD: Z0}

anim("Vanguard_Hold", 1.0, True, "Action", "Arms", [
    (0.0, V_HOLD),
    (0.5, V_HOLD_B),
], preview="vanguard")

anim("Vanguard_Swing1", 0.55, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, V_HOLD, L_REST)),
    (0.10, {UT: (0, -35, 0), HD: (0, 15, 0), RUA: (0, -40, 85), RLA: (20, 0, 0), RH: (0, 180, 0),
            LUA: (20, 0, -30), LLA: (20, 0, 0), LH: Z0}),
    (0.20, {UT: (-5, 25, 0), HD: (0, -10, 0), RUA: (0, 75, 85), RLA: (5, 0, 0), RH: (0, 180, 0),
            LUA: (10, 0, -45), LLA: (10, 0, 0)}),
    (0.32, {UT: (-5, 45, 0), HD: (0, -20, 0), RUA: (0, 110, 80), RLA: (15, 0, 0)}),
    (0.55, merge(TORSO0, V_HOLD, L_REST)),
], impact=0.20, preview="vanguard")

anim("Vanguard_Swing2", 0.55, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, V_HOLD, L_REST)),
    (0.10, {UT: (0, 40, 0), HD: (0, -15, 0), RUA: (0, 130, 85), RLA: (30, 0, 0), RH: Z0,
            LUA: (10, 0, -40), LLA: (20, 0, 0), LH: Z0}),
    (0.20, {UT: (-5, -15, 0), HD: (0, 10, 0), RUA: (0, 95, 85), RLA: (5, 0, 0),
            LUA: (15, 0, -35), LLA: (10, 0, 0)}),
    (0.32, {UT: (-5, -35, 0), HD: (0, 20, 0), RUA: (0, 30, 85), RLA: (10, 0, 0)}),
    (0.55, merge(TORSO0, V_HOLD, L_REST)),
], impact=0.20, preview="vanguard")

anim("Vanguard_Swing3", 0.75, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, V_HOLD, L_REST)),
    (0.18, {UT: (8, 0, 0), HD: (5, 0, 0), RUA: (195, 0, -38), RLA: (25, 0, 0), RH: Z0,
            LUA: (195, 0, 38), LLA: (25, 0, 0), LH: Z0}),
    (0.35, {UT: (-25, 0, 0), HD: (-10, 0, 0), RUA: (95, 0, -30), RLA: (5, 0, 0),
            LUA: (95, 0, 30), LLA: (5, 0, 0)}),
    (0.50, {UT: (-30, 0, 0), HD: (-10, 0, 0), RUA: (80, 0, -25), LUA: (80, 0, 25)}),
    (0.75, merge(TORSO0, V_HOLD, L_REST)),
], impact=0.35, preview="vanguard")

V_OVERHEAD = {RUA: (195, 0, -38), RLA: (25, 0, 0), RH: Z0, LUA: (195, 0, 38), LLA: (25, 0, 0), LH: Z0}
anim("Vanguard_Slam", 0.9, False, "Action3", "Full", [
    (0.0, merge(STAND, TORSO0, V_HOLD, L_REST)),
    (0.25, merge(legs(35, -70, 35, -0.35), {UT: (10, 0, 0), HD: (5, 0, 0)}, V_OVERHEAD)),
    (0.40, merge(legs(10, -15, 5, 0.25), {UT: (12, 0, 0), HD: (8, 0, 0)},
                 V_OVERHEAD, {RUA: (205, 0, -38), LUA: (205, 0, 38)})),
    (0.50, merge(legs(50, -100, 50, -0.55), {UT: (-35, 0, 0), HD: (-5, 0, 0),
                                              RUA: (100, 0, -30), RLA: (5, 0, 0), RH: Z0,
                                              LUA: (100, 0, 30), LLA: (5, 0, 0), LH: Z0})),
    (0.65, merge(legs(48, -96, 48, -0.52), {UT: (-32, 0, 0), RUA: (98, 0, -30), LUA: (98, 0, 30)})),
    (0.90, merge(STAND, TORSO0, V_HOLD, L_REST)),
], impact=0.50, preview="vanguard")


def spin_keys(length, pose, drop):
    """Five keys turning LowerTorso a full 360 degrees (yaw), linear."""
    keys = []
    for i in range(5):
        k = dict(pose)
        k[LT] = (0, 90 * i, 0, 0, drop, 0)
        k["_ease"] = "Linear"
        keys.append((round(length * i / 4, 4), k))
    return keys


SPIN_POSE = merge(legs(15, -30, 15, -0.2), {UT: (-10, 0, 0), HD: Z0,
                                            RUA: (0, 0, 90), RLA: Z0, RH: (0, 180, 0),
                                            LUA: (0, 0, -80), LLA: (10, 0, 0), LH: Z0})
anim("Vanguard_Spin", 0.6, True, "Action3", "Full",
     spin_keys(0.6, SPIN_POSE, -0.2), easing="Linear", preview="vanguard")

V_GUARD = {UT: (-5, 0, 0), HD: (-5, 0, 0), RUA: (40, 0, -20), RLA: (110, 0, 0), RH: (30, 90, 0),
           LUA: (45, 0, 25), LLA: (100, 0, 0), LH: Z0}
anim("Vanguard_Guard", 1.0, True, "Action3", "Upper", [
    (0.0, V_GUARD),
    (0.5, merge(V_GUARD, {UT: (-7, 0, 0), RUA: (42, 0, -20), LUA: (47, 0, 25)})),
], preview="vanguard")

# ---------------------------------------------------------------------------
# Gunslinger: a pistol in each hand
# ---------------------------------------------------------------------------
G_AIM = {RUA: (80, 0, -10), RLA: (10, 0, 0), RH: Z0, LUA: (80, 0, 10), LLA: (10, 0, 0), LH: Z0}
G_AIM_B = {RUA: (82, 0, -10), RLA: (10, 0, 0), RH: Z0, LUA: (82, 0, 10), LLA: (10, 0, 0), LH: Z0}

anim("Gunslinger_Hold", 1.0, True, "Action", "Arms", [
    (0.0, G_AIM),
    (0.5, G_AIM_B),
], preview="gunslinger")

anim("Gunslinger_FireR", 0.15, False, "Action2", "Arms", [
    (0.0, {RUA: (80, 0, -10), RLA: (10, 0, 0), RH: Z0}),
    (0.05, {RUA: (100, 0, -10), RLA: (25, 0, 0), RH: (10, 0, 0)}),
    (0.15, {RUA: (80, 0, -10), RLA: (10, 0, 0), RH: Z0}),
], preview="gunslinger")

anim("Gunslinger_FireL", 0.15, False, "Action2", "Arms", [
    (0.0, {LUA: (80, 0, 10), LLA: (10, 0, 0), LH: Z0}),
    (0.05, {LUA: (100, 0, 10), LLA: (25, 0, 0), LH: (10, 0, 0)}),
    (0.15, {LUA: (80, 0, 10), LLA: (10, 0, 0), LH: Z0}),
], preview="gunslinger")

G_UP = {RUA: (30, 0, 10), RLA: (130, 0, 0), RH: (20, 0, 0), LUA: (30, 0, -10), LLA: (130, 0, 0), LH: (20, 0, 0)}
anim("Gunslinger_Reload", 1.2, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, G_AIM)),
    (0.25, merge({UT: (3, 0, 0), HD: (-10, 0, 0)}, G_UP)),
    (0.50, merge({UT: (3, 0, 0), HD: (-12, 0, 0)}, G_UP, {RH: (20, 0, 45), LH: (20, 0, -45)})),
    (0.70, merge({UT: (3, 0, 0), HD: (-10, 0, 0)}, G_UP)),
    (0.95, merge(TORSO0, G_AIM)),
    (1.2, merge(TORSO0, G_AIM)),
], preview="gunslinger")

R_AIM = {RUA: (80, 0, -10), RLA: (10, 0, 0), RH: Z0}
anim("Gunslinger_Throw", 0.6, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, G_AIM)),
    (0.15, merge({UT: (5, -25, 0), HD: (0, 20, 0)}, R_AIM, {LUA: (200, 0, 0), LLA: (60, 0, 0), LH: Z0})),
    (0.30, merge({UT: (-10, 20, 0), HD: (0, -10, 0)}, R_AIM, {LUA: (110, 0, 0), LLA: (10, 0, 0)})),
    (0.42, merge({UT: (-15, 25, 0), HD: (0, -15, 0)}, R_AIM, {LUA: (60, 0, 0), LLA: (10, 0, 0)})),
    (0.60, merge(TORSO0, G_AIM)),
], impact=0.30, preview="gunslinger")

TUCK_ARMS = {RUA: (60, 0, 0), RLA: (90, 0, 0), RH: Z0, LUA: (60, 0, 0), LLA: (90, 0, 0), LH: Z0}
TUCK = merge(TUCK_ARMS, {UT: (-40, 0, 0), HD: (-30, 0, 0),
                         RUL: (100, 0, 0), RLL: (-120, 0, 0), RF: (20, 0, 0),
                         LUL: (100, 0, 0), LLL: (-120, 0, 0), LF: (20, 0, 0)})
anim("Gunslinger_Roll", 0.5, False, "Action4", "Full", [
    (0.0, merge(STAND, TORSO0, G_AIM)),
    (0.08, merge(TUCK, {LT: (-30, 0, 0, 0, -0.6, 0)})),
    (0.16, merge(TUCK, {LT: (-120, 0, 0, 0, -0.7, 0)})),
    (0.24, merge(TUCK, {LT: (-210, 0, 0, 0, -0.6, 0)})),
    (0.32, merge(TUCK, {LT: (-300, 0, 0, 0, -0.6, 0)})),
    (0.40, merge(legs(40, -70, 30, -0.4, (-360, 0, 0)), {UT: (-20, 0, 0), HD: (-10, 0, 0)}, TUCK_ARMS)),
    (0.50, merge(legs(0, 0, 0, 0, (-360, 0, 0)), TORSO0, G_AIM)),
], easing="Linear", preview="gunslinger")

# ---------------------------------------------------------------------------
# Ravager: a battle axe in each hand
# ---------------------------------------------------------------------------
X_HOLD = {RUA: (25, 0, 20), RLA: (50, 0, 0), RH: Z0, LUA: (25, 0, -20), LLA: (50, 0, 0), LH: Z0}
X_HOLD_B = {RUA: (28, 0, 20), RLA: (55, 0, 0), RH: Z0, LUA: (28, 0, -20), LLA: (55, 0, 0), LH: Z0}
X_HOLD_R = {RUA: (25, 0, 20), RLA: (50, 0, 0), RH: Z0}
X_HOLD_L = {LUA: (25, 0, -20), LLA: (50, 0, 0), LH: Z0}

anim("Ravager_Hold", 1.0, True, "Action", "Arms", [
    (0.0, X_HOLD),
    (0.5, X_HOLD_B),
], preview="ravager")

anim("Ravager_Chop1", 0.4, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, X_HOLD)),
    (0.08, merge({UT: (5, -30, 0), HD: (0, 15, 0), RUA: (160, 0, 40), RLA: (60, 0, 0), RH: Z0}, X_HOLD_L)),
    (0.15, merge({UT: (-15, 25, 0), HD: (-10, -10, 0), RUA: (65, 0, -25), RLA: (15, 0, 0)}, X_HOLD_L)),
    (0.25, merge({UT: (-18, 30, 0), HD: (-10, -10, 0), RUA: (40, 0, -35), RLA: (15, 0, 0)}, X_HOLD_L)),
    (0.40, merge(TORSO0, X_HOLD)),
], impact=0.15, preview="ravager")

anim("Ravager_Chop2", 0.4, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, X_HOLD)),
    (0.08, merge({UT: (5, 30, 0), HD: (0, -15, 0), LUA: (160, 0, -40), LLA: (60, 0, 0), LH: Z0}, X_HOLD_R)),
    (0.15, merge({UT: (-15, -25, 0), HD: (-10, 10, 0), LUA: (65, 0, 25), LLA: (15, 0, 0)}, X_HOLD_R)),
    (0.25, merge({UT: (-18, -30, 0), HD: (-10, 10, 0), LUA: (40, 0, 35), LLA: (15, 0, 0)}, X_HOLD_R)),
    (0.40, merge(TORSO0, X_HOLD)),
], impact=0.15, preview="ravager")

anim("Ravager_Throw", 0.5, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, X_HOLD)),
    (0.10, merge({UT: (8, -25, 0), HD: (0, 15, 0), RUA: (200, 0, 15), RLA: (70, 0, 0), RH: Z0}, X_HOLD_L)),
    (0.20, merge({UT: (-12, 20, 0), HD: (0, -10, 0), RUA: (120, 0, 5), RLA: (10, 0, 0)}, X_HOLD_L)),
    (0.30, merge({UT: (-15, 25, 0), HD: (0, -10, 0), RUA: (70, 0, 0), RLA: (10, 0, 0)}, X_HOLD_L)),
    (0.50, merge(TORSO0, X_HOLD)),
], impact=0.20, preview="ravager")

WHIRL_POSE = merge(legs(18, -36, 18, -0.25), {UT: (-5, 0, 0), HD: Z0,
                                              RUA: (0, 0, 90), RLA: Z0, RH: (0, 180, 0),
                                              LUA: (0, 0, -90), LLA: Z0, LH: Z0})
anim("Ravager_Whirlwind", 0.5, True, "Action3", "Full",
     spin_keys(0.5, WHIRL_POSE, -0.25), easing="Linear", preview="ravager")

X_RAISE = {UT: (12, 0, 0), HD: (15, 0, 0), RUA: (0, 0, 150), RLA: (20, 0, 0), RH: Z0,
           LUA: (0, 0, -150), LLA: (20, 0, 0), LH: Z0}
anim("Ravager_Rage", 1.0, False, "Action3", "Upper", [
    (0.0, merge(TORSO0, X_HOLD)),
    (0.25, X_RAISE),
    (0.45, merge(X_RAISE, {UT: (15, 0, 0), HD: (22, 0, 0), RUA: (0, 0, 158), LUA: (0, 0, -158)})),
    (0.70, merge(X_RAISE, {UT: (14, 0, 0), HD: (18, 0, 0), RUA: (0, 0, 152), LUA: (0, 0, -152)})),
    (1.0, merge(TORSO0, X_HOLD)),
], preview="ravager")

# ---------------------------------------------------------------------------
# Zombies
# ---------------------------------------------------------------------------
Z_UPPER = {UT: (-12, 0, 5), HD: (-10, 0, 15),
           RUA: (85, 0, -5), RLA: (5, 0, 0), RH: (-10, 0, 0),
           LUA: (80, 0, 5), LLA: (8, 0, 0), LH: (-10, 0, 0)}

_ZWALK = {
    0.0: dict(lt=(0, 5, -4, 0, -0.10, 0), rul=25, rll=-10, rf=-5, lul=-20, lll=-25, lf=10, arm=0),
    0.25: dict(lt=(0, 0, 0, 0, 0.0, 0), rul=0, rll=-5, rf=0, lul=12, lll=-40, lf=15, arm=4),
    0.5: dict(lt=(0, -5, 4, 0, -0.12, 0), rul=-20, rll=-20, rf=10, lul=18, lll=-5, lf=-5, arm=0),
    0.75: dict(lt=(0, 0, 0, 0, 0.0, 0), rul=18, rll=-55, rf=15, lul=0, lll=-5, lf=0, arm=-4),
}


def zwalk(phase):
    """Zombie walk key: right foot forward at phase 0, left at 0.5; the left step drags."""
    p = _ZWALK[phase]
    k = dict(Z_UPPER)
    k[LT] = p["lt"]
    k[RUL], k[RLL], k[RF] = (p["rul"], 0, 0), (p["rll"], 0, 0), (p["rf"], 0, 0)
    k[LUL], k[LLL], k[LF] = (p["lul"], 0, 0), (p["lll"], 0, 0), (p["lf"], 0, 0)
    k[RUA] = (85 + p["arm"], 0, -5)
    k[LUA] = (80 - p["arm"], 0, 5)
    k[HD] = (-10, 0, 15 + p["arm"])
    return k


anim("Zombie_Walk", 1.0, True, "Movement", "Full", [
    (0.0, zwalk(0.0)), (0.25, zwalk(0.25)), (0.5, zwalk(0.5)), (0.75, zwalk(0.75)),
], preview="zombie")

Z_IDLE = merge(legs(5, -10, 5, -0.05), {UT: (-15, 0, 5), HD: (-10, 0, 20),
                                        RUA: (20, 0, 5), RLA: (10, 0, 0), RH: Z0,
                                        LUA: (15, 0, -5), LLA: (15, 0, 0), LH: Z0})
anim("Zombie_Idle", 2.0, True, "Idle", "Full", [
    (0.0, merge(Z_IDLE, {LT: (0, 0, -3, 0, -0.05, 0)})),
    (1.0, merge(Z_IDLE, {LT: (0, 0, 3, 0, -0.05, 0), UT: (-15, 0, -5), HD: (-10, 0, 10)})),
], preview="zombie")

anim("Zombie_Attack", 0.7, False, "Action", "Upper", [
    (0.0, Z_UPPER),
    (0.20, {UT: (8, 0, 0), HD: (10, 0, 0), RUA: (165, 0, 10), RLA: (20, 0, 0), RH: Z0,
            LUA: (165, 0, -10), LLA: (20, 0, 0), LH: Z0}),
    (0.35, {UT: (-30, 0, 0), HD: (-5, 0, 0), RUA: (60, 0, -10), RLA: (10, 0, 0),
            LUA: (60, 0, 10), LLA: (10, 0, 0)}),
    (0.50, {UT: (-32, 0, 0), RUA: (45, 0, -10), LUA: (45, 0, 10)}),
    (0.70, Z_UPPER),
], impact=0.35, preview="zombie")

anim("Zombie_Spit", 0.6, False, "Action", "Upper", [
    (0.0, Z_UPPER),
    (0.18, merge(Z_UPPER, {UT: (12, 0, 0), HD: (20, 0, 0), RUA: (40, 0, 5), LUA: (40, 0, -5)})),
    (0.30, merge(Z_UPPER, {UT: (-35, 0, 0), HD: (-25, 0, 0), RUA: (20, 0, 20), LUA: (20, 0, -20)})),
    (0.42, merge(Z_UPPER, {UT: (-30, 0, 0), HD: (-15, 0, 0), RUA: (25, 0, 15), LUA: (25, 0, -15)})),
    (0.60, Z_UPPER),
], impact=0.30, preview="zombie")

B_STANCE = merge(legs(8, -16, 8, -0.08), {UT: (-10, 0, 0), HD: (-5, 0, 0),
                                          RUA: (20, 0, 10), RLA: (15, 0, 0), RH: Z0,
                                          LUA: (20, 0, -10), LLA: (15, 0, 0), LH: Z0})
anim("Boss_Slam", 1.4, False, "Action2", "Full", [
    (0.0, B_STANCE),
    (0.45, merge(legs(-5, 0, -10, 0.15), {UT: (15, 0, 0), HD: (15, 0, 0),
                                           RUA: (175, 0, -30), RLA: (20, 0, 0), RH: Z0,
                                           LUA: (175, 0, 30), LLA: (20, 0, 0), LH: Z0})),
    (0.65, merge(legs(20, -40, 20, -0.2), {UT: (-10, 0, 0), HD: (5, 0, 0),
                                            RUA: (130, 0, -28), LUA: (130, 0, 28)})),
    (0.80, merge(legs(45, -90, 45, -0.5), {UT: (-50, 0, 0), HD: (-10, 0, 0),
                                            RUA: (80, 0, -25), RLA: (5, 0, 0), LUA: (80, 0, 25), LLA: (5, 0, 0)})),
    (1.0, merge(legs(45, -90, 45, -0.5), {UT: (-48, 0, 0), RUA: (78, 0, -25), LUA: (78, 0, 25)})),
    (1.4, B_STANCE),
], impact=0.80, preview="zombie")

# ---------------------------------------------------------------------------
# Shared
# ---------------------------------------------------------------------------
KNEEL = {LT: (0, 0, 0, 0, -0.65, 0),
         RUL: Z0, RLL: (-90, 0, 0), RF: (30, 0, 0),
         LUL: Z0, LLL: (-90, 0, 0), LF: (30, 0, 0)}
DOWN = merge(KNEEL, {UT: (-30, 0, 10), HD: (-30, 0, 10),
                     RUA: (40, 0, 10), RLA: (10, 0, 0), RH: Z0,
                     LUA: (20, 0, -5), LLA: (40, 0, 0), LH: Z0})
anim("Downed", 1.0, True, "Action4", "Full", [
    (0.0, DOWN),
    (0.5, merge(DOWN, {UT: (-33, 0, 10), HD: (-35, 0, 10)})),
], preview="plain")

ONE_KNEE = {LT: (0, 0, 0, 0, -0.65, 0),
            RUL: Z0, RLL: (-90, 0, 0), RF: (30, 0, 0),
            LUL: (90, 0, 0), LLL: (-90, 0, 0), LF: Z0}
REV = merge(ONE_KNEE, {UT: (-25, 0, 0), HD: (-15, 0, 0),
                       RUA: (60, 0, -10), RLA: (10, 0, 0), RH: Z0,
                       LUA: (60, 0, 10), LLA: (10, 0, 0), LH: Z0})
REV_PUSH = merge(REV, {UT: (-30, 0, 0), RUA: (50, 0, -10), LUA: (50, 0, 10)})
anim("Revive", 1.0, True, "Action3", "Full", [
    (0.0, REV), (0.25, REV_PUSH), (0.5, REV), (0.75, REV_PUSH),
], preview="plain")

CHEER_ARMS = {RUA: (0, 0, 150), RLA: (10, 0, 0), RH: Z0, LUA: (0, 0, -150), LLA: (10, 0, 0), LH: Z0}
anim("Victory", 1.2, True, "Action4", "Full", [
    (0.0, merge(STAND, TORSO0, CHEER_ARMS)),
    (0.3, merge(legs(25, -50, 25, -0.3), TORSO0, CHEER_ARMS,
                {RUA: (0, 0, 130), RLA: (40, 0, 0), LUA: (0, 0, -130), LLA: (40, 0, 0)})),
    (0.6, merge(legs(0, -5, -15, 0.5), {UT: (5, 0, 0), HD: (10, 0, 0)}, CHEER_ARMS,
                {RUA: (0, 0, 165), LUA: (0, 0, -165)})),
    (0.9, merge(legs(20, -40, 20, -0.25), TORSO0, CHEER_ARMS,
                {RUA: (0, 0, 140), RLA: (30, 0, 0), LUA: (0, 0, -140), LLA: (30, 0, 0)})),
], preview="plain")

# ---------------------------------------------------------------------------
# Defenders
# ---------------------------------------------------------------------------
RIFLE = {RUA: (30, 0, -30), RLA: (60, 0, 0), RH: Z0, LUA: (70, 0, 35), LLA: (25, 0, 0), LH: Z0}
anim("Defender_Rifle_Hold", 1.0, True, "Action", "Arms", [
    (0.0, RIFLE),
    (0.5, merge(RIFLE, {RUA: (31, 0, -30), LUA: (72, 0, 35)})),
], preview="rifle")

anim("Defender_Rifle_Fire", 0.2, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, RIFLE)),
    (0.05, merge({UT: (5, 0, 0), HD: (3, 0, 0)}, RIFLE, {RUA: (40, 0, -30), RLA: (65, 0, 0), LUA: (78, 0, 35)})),
    (0.2, merge(TORSO0, RIFLE)),
], preview="rifle")

KNIGHT = {RUA: (20, 0, 10), RLA: (70, 0, 0), RH: (20, 0, 0), LUA: (25, 0, 20), LLA: (65, 0, 0), LH: Z0}
KNIGHT_L = {LUA: (25, 0, 20), LLA: (65, 0, 0), LH: Z0}
anim("Defender_Knight_Hold", 1.0, True, "Action", "Arms", [
    (0.0, KNIGHT),
    (0.5, merge(KNIGHT, {RUA: (22, 0, 10), LUA: (27, 0, 20)})),
], preview="knight")

anim("Defender_Knight_Strike", 0.6, False, "Action2", "Upper", [
    (0.0, merge(TORSO0, KNIGHT)),
    (0.12, merge({UT: (5, -20, 0), HD: (0, 10, 0), RUA: (160, 0, 25), RLA: (40, 0, 0), RH: Z0}, KNIGHT_L)),
    (0.25, merge({UT: (-15, 20, 0), HD: (-5, -10, 0), RUA: (80, 0, -15), RLA: (10, 0, 0), RH: Z0}, KNIGHT_L)),
    (0.38, merge({UT: (-15, 22, 0), HD: (-5, -10, 0), RUA: (55, 0, -20), RLA: (10, 0, 0)}, KNIGHT_L)),
    (0.6, merge(TORSO0, KNIGHT)),
], impact=0.25, preview="knight")

MEDIC = {RUA: (20, 0, -10), RLA: (70, 0, 0), RH: Z0, LUA: (75, 0, 15), LLA: (20, 0, 0), LH: Z0}
anim("Defender_Medic_Heal", 1.0, True, "Action", "Arms", [
    (0.0, MEDIC),
    (0.5, merge(MEDIC, {RUA: (25, 0, -10), RLA: (72, 0, 0), LUA: (80, 0, 15)})),
], preview="medic")

# ---------------------------------------------------------------------------
# Sci-fi update (docs/SCIFI_CONTRACT.md)
# ---------------------------------------------------------------------------
ARMS_REST = {RUA: Z0, RLA: (10, 0, 0), RH: Z0, LUA: Z0, LLA: (10, 0, 0), LH: Z0}


anim("Dodge_Roll", 0.6, False, "Action4", "Full", [
    (0.0, merge(STAND, TORSO0, ARMS_REST)),
    (0.07, merge(TUCK, {LT: (-25, 0, 0, 0, -0.6, 0)})),
    (0.15, merge(TUCK, {LT: (-110, 0, 0, 0, -0.75, 0)})),
    (0.23, merge(TUCK, {LT: (-200, 0, 0, 0, -0.7, 0)})),
    (0.31, merge(TUCK, {LT: (-290, 0, 0, 0, -0.65, 0)})),
    (0.40, merge(legs(40, -70, 30, -0.45, (-360, 0, 0)), {UT: (-20, 0, 0), HD: (-10, 0, 0)}, TUCK_ARMS)),
    (0.50, merge(legs(10, -15, 5, -0.1, (-360, 0, 0)), TORSO0, ARMS_REST)),
    (0.60, merge(legs(0, 0, 0, 0, (-360, 0, 0)), TORSO0, ARMS_REST)),
], easing="Linear", preview="commando")

anim("Hit_Flinch", 0.35, False, "Action3", "Upper", [
    (0.0, {UT: Z0, HD: Z0}),
    (0.08, {UT: (14, 8, -5), HD: (20, -10, 0)}),
    (0.20, {UT: (6, 3, -2), HD: (8, -4, 0)}),
    (0.35, {UT: Z0, HD: Z0}),
], preview="vanguard_sci", preview_base="Vanguard_Hold")

anim("Vanguard_Heavy", 1.0, False, "Action2", "Full", [
    (0.0, merge(STAND, TORSO0, V_HOLD, L_REST)),
    (0.30, merge(legs(18, -36, 18, -0.22), {UT: (15, 0, 0), HD: (8, 0, 0)},
                 V_OVERHEAD, {RUA: (215, 0, -38), LUA: (215, 0, 38), RLA: (35, 0, 0), LLA: (35, 0, 0)})),
    (0.45, merge(legs(20, -40, 20, -0.2), {UT: (0, 0, 0), HD: (0, 0, 0)},
                 V_OVERHEAD, {RUA: (175, 0, -35), LUA: (175, 0, 35)})),
    (0.55, merge(legs(48, -96, 48, -0.52), {UT: (-40, 0, 0), HD: (-10, 0, 0),
                                                          RUA: (95, 0, -30), RLA: (5, 0, 0), RH: Z0,
                                                          LUA: (95, 0, 30), LLA: (5, 0, 0), LH: Z0})),
    (0.72, merge(legs(46, -92, 46, -0.5), {UT: (-36, 0, 0), RUA: (92, 0, -30), LUA: (92, 0, 30)})),
    (1.0, merge(STAND, TORSO0, V_HOLD, L_REST)),
], impact=0.55, preview="vanguard_sci")

anim("Ravager_Heavy", 0.9, False, "Action2", "Full", [
    (0.0, merge(STAND, TORSO0, X_HOLD)),
    (0.25, merge(legs(15, -30, 15, -0.18), {UT: (15, 0, 0), HD: (10, 0, 0),
                                             RUA: (200, 0, -25), RLA: (40, 0, 0), RH: Z0,
                                             LUA: (200, 0, 25), LLA: (40, 0, 0), LH: Z0})),
    (0.45, merge(legs(44, -88, 44, -0.48), {UT: (-38, 0, 0), HD: (-8, 0, 0),
                                                        RUA: (80, 0, -20), RLA: (10, 0, 0),
                                                        LUA: (80, 0, 20), LLA: (10, 0, 0)})),
    (0.60, merge(legs(42, -84, 42, -0.46), {UT: (-34, 0, 0), RUA: (76, 0, -20), LUA: (76, 0, 20)})),
    (0.90, merge(STAND, TORSO0, X_HOLD)),
], impact=0.45, preview="ravager_sci")

# Commando: assault rifle in the right hand, left hand under the handguard. Arm angles come from
# blender/tools/ik_rifle.py. The torso is bladed 50 degrees to the right (left shoulder forward) so the
# left hand can reach across the wide blocky shoulders; the head turns back to face forward. Every
# Commando pose uses the same torso yaw, so Commando_Fire can kick the torso alone and works over
# both the hip-fire hold and aiming down sights.
C_TORSO = {UT: (0, -50, 0), HD: (0, 50, 0)}
C_HOLD = {RUA: (17.0, -5.5, -60.8), RLA: (14.7, 0, 0), RH: (40.2, 58.4, -25.3),
          LUA: (24.5, 18.4, 36.5), LLA: (57.4, 0, 0), LH: (-18.9, 19.4, 1.8)}
C_ADS = {RUA: (87.5, -2.7, -63.6), RLA: (14.6, 0, 0), RH: (-19.4, 3.6, 13.2),
         LUA: (47.8, 33.5, 47.2), LLA: (53.4, 0, 0), LH: (-20.0, 20.8, 2.8)}
C_SPRINT = {RUA: (35.4, -0.1, -53.9), RLA: (14.6, 0, 0), RH: (-32.4, 23.6, -6.9),
            LUA: (-9.4, 22.0, 35.3), LLA: (49.7, 0, 0), LH: (-10.3, 35.3, 0.5)}
C_MAG = {RUA: (36.4, 2.8, -63.0), RLA: (14.6, 0, 0), RH: (-14.7, 66.3, 24.7),
         LUA: (9.1, 15.3, 51.1), LLA: (28.3, 0, 0), LH: (-4.4, 19.1, 2.3)}
C_MAG_OUT = {RUA: (29.3, -2.4, -68.1), RLA: (14.5, 0, 0), RH: (-27.1, 75.8, 36.9),
             LUA: (-6.8, 13.4, 32.6), LLA: (14.4, 0, 0), LH: (-2.5, 17.4, 0.5)}
C_CHARGE = {RUA: (29.1, -1.0, -60.4), RLA: (14.5, 0, 0), RH: (18.9, 61.8, -4.6),
            LUA: (7.5, -11.9, 78.1), LLA: (55.3, 0, 0), LH: (2.6, 10.5, 4.5)}
C_STIM_L = {LUA: (43.9, -28.7, 61.7), LLA: (72.6, 0, 0), LH: Z0}

anim("Commando_Hold", 1.0, True, "Action", "Upper", [
    (0.0, merge(C_TORSO, C_HOLD)),
    (0.5, merge(C_TORSO, C_HOLD, {UT: (1.5, -50, 0), LUA: (25.5, 18.4, 36.5)})),
], preview="commando")

anim("Commando_ADS", 1.0, True, "Action2", "Upper", [
    (0.0, merge({UT: (0, -50, 0), HD: (-4, 50, -8)}, C_ADS)),
    (0.5, merge({UT: (0.8, -50, 0), HD: (-4, 50, -8)}, C_ADS)),
], preview="commando")

anim("Commando_Fire", 0.12, False, "Action3", "Upper", [
    (0.0, {UT: (0, -50, 0)}),
    (0.03, {UT: (7, -48.5, 1.5)}),
    (0.12, {UT: (0, -50, 0)}),
], preview="commando", preview_base="Commando_ADS")

anim("Commando_Reload", 2.2, False, "Action3", "Upper", [
    (0.0, merge(C_TORSO, C_HOLD)),
    (0.3, merge({UT: (0, -50, 0), HD: (-15, 50, 0)}, C_MAG)),
    (0.6, merge({UT: (0, -50, 0), HD: (-20, 45, 0)}, C_MAG_OUT)),
    (1.0, merge({UT: (0, -50, 0), HD: (-20, 45, 0)}, C_MAG_OUT)),
    (1.3, merge({UT: (0, -50, 0), HD: (-15, 50, 0)}, C_MAG)),
    (1.45, merge({UT: (0, -50, 0), HD: (-15, 50, 0)}, C_MAG, {LUA: (15.1, 15.3, 51.1)})),
    (1.75, merge({UT: (0, -50, 0), HD: (-8, 50, 0)}, C_CHARGE)),
    (1.95, merge({UT: (0, -50, 0), HD: (-8, 50, 0)}, C_CHARGE, {LUA: (7.5, -11.9, 70.0)})),
    (2.2, merge(C_TORSO, C_HOLD)),
], preview="commando")

anim("Commando_Sprint", 0.8, True, "Action", "Upper", [
    (0.0, merge(C_TORSO, C_SPRINT)),
    (0.4, merge(C_TORSO, C_SPRINT, {UT: (2, -50, 0), RUA: (38.4, -0.1, -53.9), LUA: (-6.4, 22.0, 35.3)})),
], preview="commando")

anim("Commando_Stim", 0.6, False, "Action3", "Upper", [
    (0.0, merge(C_TORSO, C_HOLD)),
    (0.2, merge(C_TORSO, C_HOLD, {LUA: (60.0, -28.7, 61.7), LLA: (85.0, 0, 0), LH: Z0})),
    (0.3, merge(C_TORSO, C_HOLD, C_STIM_L)),
    (0.42, merge(C_TORSO, C_HOLD, C_STIM_L)),
    (0.6, merge(C_TORSO, C_HOLD)),
], preview="commando")

EXPECTED = {
    # name: (length, loop, priority, keys_kind, impact)  -- from docs/ASSET_CONTRACT.md
    "Vanguard_Hold": (1.0, True, "Action", "Arms", None),
    "Vanguard_Swing1": (0.55, False, "Action2", "Upper", 0.20),
    "Vanguard_Swing2": (0.55, False, "Action2", "Upper", 0.20),
    "Vanguard_Swing3": (0.75, False, "Action2", "Upper", 0.35),
    "Vanguard_Slam": (0.9, False, "Action3", "Full", 0.50),
    "Vanguard_Spin": (0.6, True, "Action3", "Full", None),
    "Vanguard_Guard": (1.0, True, "Action3", "Upper", None),
    "Gunslinger_Hold": (1.0, True, "Action", "Arms", None),
    "Gunslinger_FireR": (0.15, False, "Action2", "Arms", None),
    "Gunslinger_FireL": (0.15, False, "Action2", "Arms", None),
    "Gunslinger_Reload": (1.2, False, "Action2", "Upper", None),
    "Gunslinger_Throw": (0.6, False, "Action3", "Upper", 0.30),
    "Gunslinger_Roll": (0.5, False, "Action4", "Full", None),
    "Ravager_Hold": (1.0, True, "Action", "Arms", None),
    "Ravager_Chop1": (0.4, False, "Action2", "Upper", 0.15),
    "Ravager_Chop2": (0.4, False, "Action2", "Upper", 0.15),
    "Ravager_Throw": (0.5, False, "Action3", "Upper", 0.20),
    "Ravager_Whirlwind": (0.5, True, "Action3", "Full", None),
    "Ravager_Rage": (1.0, False, "Action3", "Upper", None),
    "Zombie_Walk": (1.0, True, "Movement", "Full", None),
    "Zombie_Idle": (2.0, True, "Idle", "Full", None),
    "Zombie_Attack": (0.7, False, "Action", "Upper", 0.35),
    "Zombie_Spit": (0.6, False, "Action", "Upper", 0.30),
    "Boss_Slam": (1.4, False, "Action2", "Full", 0.80),
    "Downed": (1.0, True, "Action4", "Full", None),
    "Revive": (1.0, True, "Action3", "Full", None),
    "Victory": (1.2, True, "Action4", "Full", None),
    "Defender_Rifle_Hold": (1.0, True, "Action", "Arms", None),
    "Defender_Rifle_Fire": (0.2, False, "Action2", "Upper", None),
    "Defender_Knight_Hold": (1.0, True, "Action", "Arms", None),
    "Defender_Knight_Strike": (0.6, False, "Action2", "Upper", 0.25),
    "Defender_Medic_Heal": (1.0, True, "Action", "Arms", None),
    # docs/SCIFI_CONTRACT.md
    "Dodge_Roll": (0.6, False, "Action4", "Full", None),
    "Hit_Flinch": (0.35, False, "Action3", "Upper", None),
    "Vanguard_Heavy": (1.0, False, "Action2", "Full", 0.55),
    "Ravager_Heavy": (0.9, False, "Action2", "Full", 0.45),
    "Commando_Hold": (1.0, True, "Action", "Upper", None),
    "Commando_ADS": (1.0, True, "Action2", "Upper", None),
    "Commando_Fire": (0.12, False, "Action3", "Upper", None),
    "Commando_Reload": (2.2, False, "Action3", "Upper", None),
    "Commando_Sprint": (0.8, True, "Action", "Upper", None),
    "Commando_Stim": (0.6, False, "Action3", "Upper", None),
}


def check_contract():
    names = [s["name"] for s in SPECS]
    assert len(names) == len(set(names)), "duplicate animation names"
    assert set(names) == set(EXPECTED), set(names) ^ set(EXPECTED)
    for s in SPECS:
        want = EXPECTED[s["name"]]
        got = (s["length"], s["loop"], s["priority"], s["keys_kind"], s["impact"])
        assert got == want, (s["name"], got, want)
        times = [t for t, _ in s["keys"]]
        assert times == sorted(times) and times[0] == 0, (s["name"], times)
    return len(SPECS)
