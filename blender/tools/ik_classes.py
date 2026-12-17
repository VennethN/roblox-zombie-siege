#!/usr/bin/env python3
"""Solve the poses of the Medic / Marksman / Juggernaut animations (plain Python + numpy + scipy).

    python3 blender/tools/ik_classes.py

Same rig and conventions as ik_rifle.py (rest orientations identity, joints rotate about the
docs/ASSET_CONTRACT.md pivots, a weapon's forward axis is the hand's -Y and its up axis the hand's -Z,
the grip point is 0.15 below the wrist pivot). Prints Roblox joint angles (degrees of CFrame.Angles)
that are pasted into blender/scripts/anim_defs.py, and checks them: hand-to-handle distances, the
feet and knee against the ground, and the weapons against the torso.

The Medic and Marksman reuse the Commando animations: their weapons put the left-hand support point
and the sight exactly where the AssaultRifle has them (HANDGUARD and SIGHT in ik_rifle.py), which the
first check below confirms with the Commando angles from anim_defs.py.
"""

import math
import os
import sys

import numpy as np
from scipy.optimize import minimize

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ik_rifle import GRIP_OFFSET, HANDGUARD, SIGHT, angles, apply, joint  # noqa: E402

# ---------------------------------------------------------------------------
# Rig (Roblox coordinates, feet on y = 0)
# ---------------------------------------------------------------------------
R15 = [
    ("LowerTorso", None, (0, 2.2, 0)),
    ("UpperTorso", "LowerTorso", (0, 2.4, 0)),
    ("Head", "UpperTorso", (0, 4.0, 0)),
    ("RightUpperArm", "UpperTorso", (1.5, 3.75, 0)),
    ("RightLowerArm", "RightUpperArm", (1.5, 2.85, 0)),
    ("RightHand", "RightLowerArm", (1.5, 2.05, 0)),
    ("LeftUpperArm", "UpperTorso", (-1.5, 3.75, 0)),
    ("LeftLowerArm", "LeftUpperArm", (-1.5, 2.85, 0)),
    ("LeftHand", "LeftLowerArm", (-1.5, 2.05, 0)),
    ("RightUpperLeg", "LowerTorso", (0.5, 2.0, 0)),
    ("RightLowerLeg", "RightUpperLeg", (0.5, 1.15, 0)),
    ("RightFoot", "RightLowerLeg", (0.5, 0.3, 0)),
    ("LeftUpperLeg", "LowerTorso", (-0.5, 2.0, 0)),
    ("LeftLowerLeg", "LeftUpperLeg", (-0.5, 1.15, 0)),
    ("LeftFoot", "LeftLowerLeg", (-0.5, 0.3, 0)),
]
PIVOT = {n: np.array(p, float) for n, _, p in R15}
PARENT = {n: par for n, par, _ in R15}
BOX = {  # centre, size (rest pose)
    "UpperTorso": ((0, 3.2, 0), (2.0, 1.6, 1.0)),
    "LowerTorso": ((0, 2.2, 0), (2.0, 0.4, 1.0)),
    "Head": ((0, 4.6, 0), (1.2, 1.2, 1.2)),
    "RightLowerLeg": ((0.5, 0.725, 0), (1.0, 0.85, 1.0)),
    "LeftLowerLeg": ((-0.5, 0.725, 0), (1.0, 0.85, 1.0)),
    "RightUpperLeg": ((0.5, 1.575, 0), (1.0, 0.85, 1.0)),
    "LeftUpperLeg": ((-0.5, 1.575, 0), (1.0, 0.85, 1.0)),
    "RightFoot": ((0.5, 0.15, 0), (1.0, 0.3, 1.0)),
    "LeftFoot": ((-0.5, 0.15, 0), (1.0, 0.3, 1.0)),
}
ARM_KEYS = ("RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand")
SHORT = {"RightUpperArm": "RUA", "RightLowerArm": "RLA", "RightHand": "RH",
         "LeftUpperArm": "LUA", "LeftLowerArm": "LLA", "LeftHand": "LH"}


def fk(pose):
    """World transforms (R, t) of every part. pose: {part: (rx, ry, rz[, px, py, pz])} in degrees."""
    tf = {}
    for name, parent, _ in R15:
        v = pose.get(name, (0, 0, 0))
        rot = angles(v[:3])
        if parent is None:
            p = PIVOT[name]
            pos = np.array(v[3:6], float) if len(v) >= 6 else np.zeros(3)
            tf[name] = (rot, p - rot @ p + pos)
        else:
            tf[name] = joint(tf[parent], PIVOT[name], rot)
    return tf


def grip(tf, hand):
    return apply(tf[hand], PIVOT[hand] + GRIP_OFFSET)


def weapon_frame(tf, hand="RightHand"):
    r, _ = tf[hand]
    fwd = r @ np.array([0, -1.0, 0])
    up = r @ np.array([0, 0, -1.0])
    return grip(tf, hand), fwd, up, np.cross(fwd, up)


def wpoint(frame, point):
    g, fwd, up, side = frame
    s, f, u = point
    return g + s * side + f * fwd + u * up


def corners(tf, part, center=None, size=None):
    c, sz = BOX[part] if center is None else (center, size)
    c, sz = np.array(c, float), np.array(sz, float)
    out = []
    for dx in (-0.5, 0.5):
        for dy in (-0.5, 0.5):
            for dz in (-0.5, 0.5):
                out.append(apply(tf[part], c + sz * np.array([dx, dy, dz])))
    return np.array(out)


def to_local(tf, part, p):
    r, t = tf[part]
    return r.T @ (np.asarray(p) - t)


def inside_depth(tf, part, p, margin=0.0):
    """How far point p is inside the part's rest box (grown by margin); 0 when outside."""
    c, sz = BOX[part]
    q = to_local(tf, part, p) - np.array(c)
    half = np.array(sz) / 2 + margin
    d = half - np.abs(q)
    return max(0.0, float(d.min()))


def euler_xyz(r):
    """Roblox CFrame.Angles(x, y, z) (degrees) of a rotation matrix: R = Rx Ry Rz."""
    b = math.asin(max(-1.0, min(1.0, r[0, 2])))
    a = math.atan2(-r[1, 2], r[2, 2])
    c = math.atan2(-r[0, 1], r[0, 0])
    return tuple(round(math.degrees(v), 1) for v in (a, b, c))


def head_local(ut, pitch=0.0, roll=0.0, yaw=0.0):
    """Head joint angles that make the head look along world (pitch, yaw, roll) under an UpperTorso pose."""
    want = angles((0, yaw, 0)) @ angles((pitch, 0, 0)) @ angles((0, 0, roll))
    return euler_xyz(angles(ut).T @ want)


# ---------------------------------------------------------------------------
# Weapons, in their modelling frame (s = right, f = forward, u = up), studs. Keep in step with
# blender/scripts/props_scifi.py.
# ---------------------------------------------------------------------------
SMG_SUPPORT = (0.0, 1.15, 0.08)        # PulseSMG: middle of the vertical foregrip
RAIL_SUPPORT = (0.0, 1.15, 0.08)       # RailRifle: under the handguard
SMG_SIGHT = RAIL_SIGHT = (0.0, 0.28, 0.72)
RAIL_SCOPE_REAR = (0.0, 0.28, 0.72)    # rear end of the scope (eyepiece)
RAIL_STOCK_END = (0.0, -1.1, 0.3)

CANNON_HANDLE = (-0.24, 1.0, 1.02)     # RotaryCannon: middle of the top handle bar
CANNON_DRUM = (-0.06, 0.62, -0.1)      # drum centre (axis along s)
CANNON_DRUM_FACE = (-0.36, 0.62, -0.1)  # centre of the drum's left face (the lid)
CANNON_REAR = [(sx, -0.45, u) for sx in (-0.3, 0.3) for u in (0.1, 0.72)]
CANNON_BODY_FRONT = [(sx, 1.05, u) for sx in (-0.3, 0.3) for u in (0.1, 0.72)]
CANNON_MUZZLE = (0.0, 3.62, 0.42)
CANNON_DRUM_LOW = (-0.06, 0.62, -0.48)

# Commando angles from anim_defs.py (unchanged; the Medic and Marksman use them).
C_TORSO = {"UpperTorso": (0, -50, 0), "Head": (0, 50, 0)}
C_HOLD = {"RightUpperArm": (17.0, -5.5, -60.8), "RightLowerArm": (14.7, 0, 0), "RightHand": (40.2, 58.4, -25.3),
          "LeftUpperArm": (24.5, 18.4, 36.5), "LeftLowerArm": (57.4, 0, 0), "LeftHand": (-18.9, 19.4, 1.8)}
C_ADS = {"RightUpperArm": (87.5, -2.7, -63.6), "RightLowerArm": (14.6, 0, 0), "RightHand": (-19.4, 3.6, 13.2),
         "LeftUpperArm": (47.8, 33.5, 47.2), "LeftLowerArm": (53.4, 0, 0), "LeftHand": (-20.0, 20.8, 2.8)}
C_ADS_HEAD = {"UpperTorso": (0, -50, 0), "Head": (-4, 50, -8)}

# Wrist computer on the Medic's and Marksman's right gauntlet (rest pose, Roblox coords): on the inner
# face of the right forearm, which faces up in Commando_Hold. TAP is where the left hand's centre goes.
WRIST_DEVICE = np.array([0.89, 2.32, -0.06])
WRIST_TAP = np.array([0.62, 2.34, -0.06])


# ---------------------------------------------------------------------------
# Arm solver
# ---------------------------------------------------------------------------

def unpack(x):
    return {
        "RightUpperArm": tuple(x[0:3]), "RightLowerArm": (x[3], 0, 0), "RightHand": tuple(x[4:7]),
        "LeftUpperArm": tuple(x[7:10]), "LeftLowerArm": (x[10], 0, 0), "LeftHand": tuple(x[11:14]),
    }


def pack(arms):
    x = np.zeros(14)
    x[0:3] = arms["RightUpperArm"]
    x[3] = arms["RightLowerArm"][0]
    x[4:7] = arms["RightHand"]
    x[7:10] = arms["LeftUpperArm"]
    x[10] = arms["LeftLowerArm"][0]
    x[11:14] = arms["LeftHand"]
    return x


def solve(body, fwd=None, up=None, right=None, right_w=40.0, left_weapon=None, left_world=None,
          left_knuckles=None, right_fixed=None, avoid=(), sight=None, seed=1, restarts=12):
    """Solve both arms over a fixed body pose.

    body: pose of LowerTorso/UpperTorso/Head/legs. fwd/up: weapon direction targets (world).
    right: grip target (world) or None. left_weapon: weapon point (s, f, u) for the left hand centre;
    left_world: world point instead. left_knuckles: world direction for the left hand's -Z axis.
    right_fixed: keep the right arm at these angles. avoid: weapon points kept out of the torso.
    """
    rng = np.random.default_rng(seed)
    fixed = pack(right_fixed) if right_fixed else None
    fwd_t = None if fwd is None else np.array(fwd, float) / np.linalg.norm(fwd)
    up_t = None
    if up is not None:
        up_t = np.array(up, float)
        if fwd_t is not None:
            up_t = up_t - fwd_t * up_t.dot(fwd_t)
        up_t /= np.linalg.norm(up_t)

    def pose_of(x):
        if fixed is not None:
            x = np.concatenate([fixed[:7], x[7:]])
        p = dict(body)
        p.update(unpack(x))
        return p

    def cost(x):
        tf = fk(pose_of(x))
        frame = weapon_frame(tf)
        g, wf, wu, _ = frame
        c = 0.0
        if fwd_t is not None:
            c += 30 * np.sum((wf - fwd_t) ** 2)
        if up_t is not None:
            c += 30 * np.sum((wu - up_t) ** 2)
        if right is not None:
            c += right_w * np.sum((g - np.array(right)) ** 2)
        if sight is not None:
            c += 40 * np.sum((wpoint(frame, sight[0]) - np.array(sight[1])) ** 2)
        lg = grip(tf, "LeftHand")
        if left_weapon is not None:
            c += 60 * np.sum((lg - wpoint(frame, left_weapon)) ** 2)
        if left_world is not None:
            c += 60 * np.sum((lg - np.array(left_world)) ** 2)
        if left_knuckles is not None:
            k = np.array(left_knuckles, float) / np.linalg.norm(left_knuckles)
            c += 2 * np.sum((tf["LeftHand"][0] @ np.array([0, 0, -1.0]) - k) ** 2)
        for p in avoid:
            c += 400 * inside_depth(tf, "UpperTorso", wpoint(frame, p), 0.12) ** 2
        # Elbows out of the torso, elbows bent 10..140 degrees, small wrist angles.
        for side in ("Right", "Left"):
            e = apply(tf[side + "LowerArm"], PIVOT[side + "LowerArm"])
            c += 200 * inside_depth(tf, "UpperTorso", e, 0.3) ** 2
        for el in (x[3], x[10]):
            if el < 10:
                c += 0.02 * (10 - el) ** 2
            if el > 140:
                c += 0.02 * (el - 140) ** 2
        c += 0.0004 * np.sum(x[4:7] ** 2) + 0.0006 * np.sum(x[11:14] ** 2)
        c += 0.0001 * (x[1] ** 2 + x[8] ** 2)
        return c

    best = None
    for _ in range(restarts):
        x0 = rng.uniform(-60, 60, 14)
        x0[0], x0[7] = rng.uniform(0, 100), rng.uniform(0, 100)
        x0[3], x0[10] = rng.uniform(20, 110), rng.uniform(20, 110)
        if fixed is not None:
            x0[:7] = fixed[:7]
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 4000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    c, x = best
    if fixed is not None:
        x = np.concatenate([fixed[:7], x[7:]])
    arms = {k: tuple(round(float(a), 1) for a in v) for k, v in unpack(x).items()}
    arms["RightLowerArm"] = (arms["RightLowerArm"][0], 0, 0)
    arms["LeftLowerArm"] = (arms["LeftLowerArm"][0], 0, 0)
    return arms, c


def fmt(arms):
    return "{" + ", ".join("%s: %s" % (SHORT[k], tuple(arms[k])) for k in ARM_KEYS) + "}"


def report(name, body, arms, left_weapon=None, left_world=None, extra=()):
    p = dict(body)
    p.update(arms)
    tf = fk(p)
    frame = weapon_frame(tf)
    g, wf, wu, _ = frame
    lg = grip(tf, "LeftHand")
    err = ""
    if left_weapon is not None:
        err = " left_err=%.3f" % np.linalg.norm(lg - wpoint(frame, left_weapon))
    if left_world is not None:
        err = " left_err=%.3f" % np.linalg.norm(lg - np.array(left_world))
    print("%s = %s" % (name, fmt(arms)))
    print("    grip=%s fwd=%s up=%s%s" % (np.round(g, 2), np.round(wf, 2), np.round(wu, 2), err))
    for label, pts in extra:
        depth = max(inside_depth(tf, "UpperTorso", wpoint(frame, q)) for q in pts)
        print("    %s inside torso by %.3f" % (label, depth))
    return tf


def ground_report(name, pose):
    tf = fk(pose)
    lows = {part: corners(tf, part)[:, 1].min() for part in ("RightFoot", "LeftFoot", "RightLowerLeg", "LeftLowerLeg")}
    print("    %s ground: %s" % (name, ", ".join("%s %.2f" % (k, v) for k, v in lows.items())))
    return tf


# ---------------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------------
J_UT = (-5.0, -40.0, 0.0)      # Juggernaut torso in Hold, Brace and Fire (Fire keys only this joint)
J_HEAD = head_local(J_UT)
J_HEAD_BRACE = head_local(J_UT, pitch=-10.0)
J_BODY = {"UpperTorso": J_UT, "Head": J_HEAD}
FWD, UP = (0, 0, -1), (0, 1, 0)
LEFT_ON_HANDLE = dict(left_weapon=CANNON_HANDLE, left_knuckles=(0.3, 0.2, -1))
CANNON_AVOID = CANNON_REAR + CANNON_BODY_FRONT

# Deploy_Crouch: right knee down, left foot forward, torso leaning forward.
DEPLOY_LT = (-14.0, -8.0, 0.0, 0.0, -0.78, -0.05)
DEPLOY_LEGS = {"RightUpperLeg": (14.0, 8.0, 0.0), "RightLowerLeg": (-90.0, 0, 0), "RightFoot": (0.0, 0, 0),
               "LeftUpperLeg": (84.0, 8.0, 0.0), "LeftLowerLeg": (-70.0, 0, 0), "LeftFoot": (0.0, 0, 0)}
DEPLOY_UT = (-26.0, -10.0, 0.0)


def main():
    print("== Commando poses with the new guns (support point and sight shared with the AssaultRifle)")
    for label, torso, arms in (("HOLD", C_TORSO, C_HOLD), ("ADS", C_ADS_HEAD, C_ADS)):
        p = dict(torso)
        p.update(arms)
        tf = fk(p)
        frame = weapon_frame(tf)
        lg = grip(tf, "LeftHand")
        print("  %s: left hand to AssaultRifle handguard %.3f, PulseSMG foregrip %.3f, RailRifle handguard %.3f;"
              " sight %s" % (label, np.linalg.norm(lg - wpoint(frame, HANDGUARD)),
                             np.linalg.norm(lg - wpoint(frame, SMG_SUPPORT)),
                             np.linalg.norm(lg - wpoint(frame, RAIL_SUPPORT)), np.round(wpoint(frame, SIGHT), 2)))
        head = tf["Head"]
        for nm, q in (("scope rear", RAIL_SCOPE_REAR), ("stock end", RAIL_STOCK_END)):
            w = wpoint(frame, q)
            loc = to_local(tf, "Head", w) - np.array(BOX["Head"][0])
            print("    RailRifle %s %s, in head space %s (helmet half size ~0.69)" % (nm, np.round(w, 2), np.round(loc, 2)))
        dev = apply(tf["RightLowerArm"], WRIST_DEVICE)
        print("    wrist device at %s" % np.round(dev, 2))
        del head

    print("\n== Juggernaut (RotaryCannon at the right hip; torso %s, head %s, brace head %s)" % (J_UT, J_HEAD, J_HEAD_BRACE))
    hold, _ = solve(J_BODY, FWD, UP, right=(0.62, 2.62, -1.0), avoid=CANNON_AVOID, **LEFT_ON_HANDLE)
    report("J_HOLD", J_BODY, hold, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))
    brace_body = {"UpperTorso": J_UT, "Head": J_HEAD_BRACE}
    brace, _ = solve(brace_body, FWD, UP, right=(0.5, 2.45, -1.15), avoid=CANNON_AVOID, **LEFT_ON_HANDLE)
    report("J_BRACE", brace_body, brace, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))

    sprint_ut = (-6.0, -30.0, 0.0)
    sprint_body = {"UpperTorso": sprint_ut, "Head": head_local(sprint_ut)}
    sprint, _ = solve(sprint_body, (-0.55, -0.55, -0.62), (-0.1, 0.75, -0.6), right=(0.8, 2.75, -0.55),
                      avoid=CANNON_AVOID, **LEFT_ON_HANDLE)
    report("J_SPRINT", sprint_body, sprint, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))
    print("    J_SPRINT_UT = %s, head %s" % (sprint_ut, head_local(sprint_ut)))

    # Reload: gun rolled to its right so the drum's left face (the lid) faces up-left, held a bit higher.
    rl_fwd, rl_up = (0.0, -0.12, -1.0), (0.55, 0.85, 0.0)
    rl = dict(fwd=rl_fwd, up=rl_up, right=(0.65, 2.8, -1.0), avoid=CANNON_AVOID)
    head_down = {"UpperTorso": J_UT, "Head": head_local(J_UT, pitch=-22.0, yaw=8.0)}
    print("    reload head %s" % (head_local(J_UT, pitch=-22.0, yaw=8.0),))
    lid, _ = solve(head_down, left_weapon=(-0.55, 0.62, -0.05), left_knuckles=(0.2, -0.5, -1), **rl)
    report("J_RL_LID", head_down, lid, (-0.55, 0.62, -0.05))
    p = dict(head_down)
    p.update(lid)
    frame = weapon_frame(fk(p))
    lid_pt = wpoint(frame, (-0.55, 0.62, -0.05))
    right_rl = {k: lid[k] for k in ARM_KEYS[:3]}
    flip, _ = solve(head_down, left_world=lid_pt + np.array([-0.35, 0.45, 0.05]), left_knuckles=(0, 1, -0.5),
                    right_fixed=right_rl, **rl)
    report("J_RL_FLIP", head_down, flip, left_world=lid_pt + np.array([-0.35, 0.45, 0.05]))
    inside, _ = solve(head_down, left_weapon=(-0.42, 0.62, 0.1), left_knuckles=(0.3, -1, -0.3),
                      right_fixed=right_rl, **rl)
    report("J_RL_IN", head_down, inside, (-0.42, 0.62, 0.1))
    out_pt = wpoint(frame, (-0.42, 0.62, 0.1)) + np.array([-0.55, -0.35, 0.35])
    pull, _ = solve(head_down, left_world=out_pt, left_knuckles=(0, -1, 0), right_fixed=right_rl, **rl)
    report("J_RL_OUT", head_down, pull, left_world=out_pt)
    pouch = np.array([-1.05, 2.45, -0.35])
    belt, _ = solve(head_down, left_world=pouch, left_knuckles=(0, -1, -0.3), right_fixed=right_rl, **rl)
    report("J_RL_POUCH", head_down, belt, left_world=pouch)
    slap_pt = wpoint(frame, (-0.5, 0.62, 0.32)) + np.array([0, 0.25, 0])
    slap_up, _ = solve(head_down, left_world=slap_pt, left_knuckles=(0, 0, -1), right_fixed=right_rl, **rl)
    report("J_RL_SLAP_UP", head_down, slap_up, left_world=slap_pt)
    slap_pt2 = wpoint(frame, (-0.5, 0.62, 0.3))
    slap, _ = solve(head_down, left_world=slap_pt2, left_knuckles=(0, 0, -1), right_fixed=right_rl, **rl)
    report("J_RL_SLAP", head_down, slap, left_world=slap_pt2)

    print("\n== Tech_Pulse (Commando stance, right arm stays in C_HOLD)")
    p = dict(C_TORSO)
    p.update(C_HOLD)
    tf = fk(p)
    tap = apply(tf["RightLowerArm"], WRIST_TAP)
    right_hold = {k: C_HOLD[k] for k in ARM_KEYS[:3]}
    t_tap, _ = solve(C_TORSO, left_world=tap, left_knuckles=(0.3, -1, 0), right_fixed=right_hold)
    report("TP_TAP", C_TORSO, t_tap, left_world=tap)
    tap_in = apply(tf["RightLowerArm"], WRIST_TAP + np.array([0.12, 0, 0]))
    t_press, _ = solve(C_TORSO, left_world=tap_in, left_knuckles=(0.3, -1, 0), right_fixed=right_hold)
    report("TP_PRESS", C_TORSO, t_press, left_world=tap_in)
    lsh = apply(tf["UpperTorso"], PIVOT["LeftUpperArm"])
    push_pt = lsh + np.array([0.25, -0.05, -1.78])
    t_push, _ = solve(C_TORSO, left_world=push_pt, left_knuckles=(0, 1, 0), right_fixed=right_hold)
    report("TP_PUSH", C_TORSO, t_push, left_world=push_pt)
    cock_pt = lsh + np.array([0.35, 0.05, -0.9])
    t_cock, _ = solve(C_TORSO, left_world=cock_pt, left_knuckles=(0, 1, 0), right_fixed=right_hold)
    report("TP_COCK", C_TORSO, t_cock, left_world=cock_pt)

    print("\n== Deploy_Crouch (right knee down, left foot forward)")
    body = {"LowerTorso": DEPLOY_LT, "UpperTorso": DEPLOY_UT, "Head": head_local(np.add(DEPLOY_UT, (0, 0, 0)), pitch=-30)}
    body.update(DEPLOY_LEGS)
    print("    DEPLOY head %s" % (body["Head"],))
    tf = ground_report("DEPLOY", body)
    knee = apply(tf["LeftLowerLeg"], PIVOT["LeftLowerLeg"])
    print("    left knee %s" % np.round(knee, 2))
    place = (0.85, 0.78, -1.85)
    dep, _ = solve(body, FWD, UP, right=place, right_w=60, left_world=knee + np.array([0.0, 0.55, -0.1]),
                   left_knuckles=(0, 0, -1))
    tf = report("DEPLOY_PLACE", body, dep, left_world=knee + np.array([0.0, 0.55, -0.1]))
    frame = weapon_frame(tf)
    for label, pts in (("SMG mag bottom", [(0, 0.45, -0.45)]), ("rail stock", [(0, -1.1, 0.05)]),
                       ("cannon drum", [CANNON_DRUM_LOW]), ("cannon muzzle", [CANNON_MUZZLE])):
        print("    %s at %s" % (label, [np.round(wpoint(frame, q), 2) for q in pts]))
    print("    rail stock vs right thigh inside %.3f" % inside_depth(tf, "RightUpperLeg", wpoint(frame, (0, -1.1, 0.3))))
    # Start / end: standing, weapon at low ready, left hand relaxed.
    st_ut = (0.0, -20.0, 0.0)
    st_body = {"UpperTorso": st_ut, "Head": head_local(st_ut)}
    low, _ = solve(st_body, (0.05, -0.42, -0.9), UP, right=(0.75, 2.85, -0.85),
                   left_world=(-1.25, 2.05, -0.35), left_knuckles=(0, 0, -1))
    report("DEPLOY_LOW", st_body, low)
    print("    DEPLOY_LOW head %s" % (st_body["Head"],))

    print("\n== Juggernaut_Stomp legs")
    for name, pose in (
        ("RAISE", {"LowerTorso": (0, 0, 0, 0, -0.08, 0), "RightUpperLeg": (105, 0, 0), "RightLowerLeg": (-100, 0, 0),
                   "RightFoot": (5, 0, 0), "LeftUpperLeg": (12, 0, 0), "LeftLowerLeg": (-24, 0, 0), "LeftFoot": (12, 0, 0)}),
        ("IMPACT", {"LowerTorso": (0, 0, 0, 0, -0.42, 0), "RightUpperLeg": (52, 0, 0), "RightLowerLeg": (-75, 0, 0),
                    "RightFoot": (23, 0, 0), "LeftUpperLeg": (40, 0, 0), "LeftLowerLeg": (-80, 0, 0), "LeftFoot": (40, 0, 0)}),
    ):
        ground_report(name, pose)


if __name__ == "__main__":
    main()
