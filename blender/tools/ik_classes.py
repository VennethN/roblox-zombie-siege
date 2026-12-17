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

CANNON_HANDLE = (-0.56, 0.55, 0.48)   # RotaryCannon: middle of the side handle bar (left of the body)
CANNON_DRUM = (0.05, 0.75, -0.12)      # drum centre (axis along s), under the body
CANNON_LID = (-0.42, 0.75, -0.12)      # hand centre on the drum's left face (the lid)
CANNON_REAR = [(sx, -0.45, u) for sx in (-0.3, 0.3) for u in (0.1, 0.75)]
CANNON_BODY_FRONT = [(sx, 1.0, u) for sx in (-0.3, 0.3) for u in (0.1, 0.75)]
CANNON_MUZZLE = (0.0, 3.62, 0.42)
CANNON_DRUM_LOW = (0.05, 0.75, -0.48)

# Commando angles from anim_defs.py (unchanged; the Medic and Marksman use them).
C_TORSO = {"UpperTorso": (0, -50, 0), "Head": (0, 50, 0)}
C_HOLD = {"RightUpperArm": (17.0, -5.5, -60.8), "RightLowerArm": (14.7, 0, 0), "RightHand": (40.2, 58.4, -25.3),
          "LeftUpperArm": (24.5, 18.4, 36.5), "LeftLowerArm": (57.4, 0, 0), "LeftHand": (-18.9, 19.4, 1.8)}
C_ADS = {"RightUpperArm": (87.5, -2.7, -63.6), "RightLowerArm": (14.6, 0, 0), "RightHand": (-19.4, 3.6, 13.2),
         "LeftUpperArm": (47.8, 33.5, 47.2), "LeftLowerArm": (53.4, 0, 0), "LeftHand": (-20.0, 20.8, 2.8)}
C_ADS_HEAD = {"UpperTorso": (0, -50, 0), "Head": (-4, 50, -8)}

# Wrist computer on the Medic's and Marksman's right gauntlet (rest pose, Roblox coords): on the inner
# face of the right forearm, which faces up in Commando_Hold. TAP is where the left hand's centre goes: just
# over the screen, a little towards the elbow, which the left arm reaches without twisting much.
WRIST_DEVICE = np.array([0.885, 2.32, -0.06])
WRIST_TAP = WRIST_DEVICE + np.array([-0.35, 0.15, 0.0])


# ---------------------------------------------------------------------------
# Arm solver
# ---------------------------------------------------------------------------

def unpack(x):
    return {
        "RightUpperArm": tuple(x[0:3]), "RightLowerArm": (x[3], 0, 0), "RightHand": tuple(x[4:7]),
        "LeftUpperArm": tuple(x[7:10]), "LeftLowerArm": (x[10], 0, 0), "LeftHand": tuple(x[11:14]),
    }


def pack_right(arms):
    x = np.zeros(7)
    x[0:3] = arms["RightUpperArm"]
    x[3] = arms["RightLowerArm"][0]
    x[4:7] = arms["RightHand"]
    return x


def elbow(tf, side):
    return apply(tf[side + "LowerArm"], PIVOT[side + "LowerArm"])


def twist_cost(ra, rb):
    """1 - cos of the twist about the limb's own axis (-Y) taking rotation ra to rb."""
    ya, yb = ra @ np.array([0, -1.0, 0]), rb @ np.array([0, -1.0, 0])
    axis = np.cross(ya, yb)
    s = np.linalg.norm(axis)
    c = float(np.clip(ya @ yb, -1.0, 1.0))
    if s < 1e-9:
        swing = np.eye(3)
    else:
        k = axis / s
        kx = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
        swing = np.eye(3) + s * kx + (1 - c) * (kx @ kx)
    xa = swing @ ra @ np.array([1.0, 0, 0])
    xb = rb @ np.array([1.0, 0, 0])
    return 1.0 - float(np.clip(xa @ xb, -1.0, 1.0))


def solve(body, fwd=None, up=None, right=None, right_w=40.0, left_weapon=None, left_world=None,
          left_knuckles=None, right_fixed=None, avoid=(), sight=None, seed=1, restarts=12, dir_w=300.0,
          left_w=200.0, elbows=None, elbow_w=3.0, start=None, near=None, near_w=2.0, left_clear=0.1, twist_ref=None, twist_w=0.0):
    """Solve both arms over a fixed body pose.

    body: pose of LowerTorso/UpperTorso/Head/legs. fwd/up: weapon direction targets (world).
    right: grip target (world) or None. left_weapon: weapon point (s, f, u) for the left hand centre;
    left_world: world point instead. left_knuckles: world direction for the left hand's -Z axis.
    right_fixed: keep the right arm at these angles. avoid: weapon points kept out of the torso.
    elbows: {"Right"/"Left": world point} soft targets for the elbows.
    start: arm angles to start from (one local solve instead of random restarts), so consecutive keys of
    an animation stay on the same arm configuration and the elbows don't swing between them.
    near: arm angles of the previous key; the solve stays close to their joint rotations (weight near_w), so
    an arm doesn't twist around its own axis between keys. left_clear: how far the left hand's centre stays
    out of the chest (negative lets it sink in, for touching the right forearm in the bladed stance).
    twist_ref: (body, arms) of the previous key; twist_w penalises the left upper arm and forearm turning
    about their own axes relative to it (a square arm visibly spins when that happens).
    """
    ref_tf = None
    if twist_ref is not None:
        rp = dict(twist_ref[0])
        rp.update(twist_ref[1])
        ref_tf = fk(rp)
    near_r = {k: angles(v) for k, v in near.items()} if near else {}
    rng = np.random.default_rng(seed)
    fixed = pack_right(right_fixed) if right_fixed else None
    fwd_t = None if fwd is None else np.array(fwd, float) / np.linalg.norm(fwd)
    up_t = None
    if up is not None:
        up_t = np.array(up, float)
        if fwd_t is not None:
            up_t = up_t - fwd_t * up_t.dot(fwd_t)
        up_t /= np.linalg.norm(up_t)

    def full(x):
        return np.concatenate([fixed, x[7:]]) if fixed is not None else x

    def cost(x):
        x = full(x)
        p = dict(body)
        p.update(unpack(x))
        tf = fk(p)
        frame = weapon_frame(tf)
        g, wf, wu, _ = frame
        c = 0.0
        if fwd_t is not None:
            c += dir_w * np.sum((wf - fwd_t) ** 2)
        if up_t is not None:
            c += dir_w * np.sum((wu - up_t) ** 2)
        if right is not None:
            c += right_w * np.sum((g - np.array(right)) ** 2)
        if sight is not None:
            c += 40 * np.sum((wpoint(frame, sight[0]) - np.array(sight[1])) ** 2)
        lg = grip(tf, "LeftHand")
        if left_weapon is not None:
            c += left_w * np.sum((lg - wpoint(frame, left_weapon)) ** 2)
        if left_world is not None:
            c += left_w * np.sum((lg - np.array(left_world)) ** 2)
        if left_knuckles is not None:
            k = np.array(left_knuckles, float) / np.linalg.norm(left_knuckles)
            c += 2 * np.sum((tf["LeftHand"][0] @ np.array([0, 0, -1.0]) - k) ** 2)
        for q in avoid:
            c += 400 * inside_depth(tf, "UpperTorso", wpoint(frame, q), 0.12) ** 2
        lg_in = inside_depth(tf, "UpperTorso", lg, left_clear)
        c += 200 * lg_in ** 2
        if ref_tf is not None:
            for k in ("LeftUpperArm", "LeftLowerArm"):
                c += twist_w * twist_cost(ref_tf[k][0], tf[k][0])
        if near_r:
            for k in ARM_KEYS if fixed is None else ARM_KEYS[3:]:
                c += near_w * np.sum((angles(p[k]) - near_r[k]) ** 2)
        for side, target in (elbows or {}).items():
            c += elbow_w * np.sum((elbow(tf, side) - np.array(target)) ** 2)
        # Elbows out of the torso, elbows bent 10..140 degrees, small wrist angles.
        for side in ("Right", "Left"):
            c += 200 * inside_depth(tf, "UpperTorso", elbow(tf, side), 0.3) ** 2
        for el in (x[3], x[10]):
            if el < 10:
                c += 0.02 * (10 - el) ** 2
            if el > 140:
                c += 0.02 * (el - 140) ** 2
        c += 0.0004 * np.sum(x[4:7] ** 2) + 0.0006 * np.sum(x[11:14] ** 2)
        c += 0.0001 * (x[1] ** 2 + x[8] ** 2)
        return c

    best = None
    for _ in range(1 if start else restarts):
        if start:
            x0 = np.concatenate([pack_right(start), pack_right({"RightUpperArm": start["LeftUpperArm"],
                                                                "RightLowerArm": start["LeftLowerArm"],
                                                                "RightHand": start["LeftHand"]})])
        else:
            x0 = rng.uniform(-60, 60, 14)
            x0[0], x0[7] = rng.uniform(0, 100), rng.uniform(0, 100)
            x0[3], x0[10] = rng.uniform(20, 110), rng.uniform(20, 110)
        if fixed is not None:
            x0[:7] = fixed
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 6000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    c, x = best
    x = full(x)
    arms = {k: tuple(round(float(a), 1) for a in v) for k, v in unpack(x).items()}
    arms["RightLowerArm"] = (arms["RightLowerArm"][0], 0, 0)
    arms["LeftLowerArm"] = (arms["LeftLowerArm"][0], 0, 0)
    return arms, c


LEG_KEYS = ("RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot")


def solve_kneel(lt, front_z=-0.95, knee_y=None, seed=2, restarts=10):
    """Legs for kneeling on the right knee with the left foot forward, under a LowerTorso pose.

    The right shin rests on the ground with the toes down (or, with knee_y, the right knee is at that
    height on the way down), the left foot is flat on the ground at about front_z, and nothing goes
    below the ground.
    """
    rng = np.random.default_rng(seed)

    def legs_of(x):
        return {"RightUpperLeg": (x[0], x[1], 0), "RightLowerLeg": (x[2], 0, 0), "RightFoot": (x[3], 0, 0),
                "LeftUpperLeg": (x[4], x[5], 0), "LeftLowerLeg": (x[6], 0, 0), "LeftFoot": (x[7], x[8], x[9])}

    def cost(x):
        p = {"LowerTorso": lt}
        p.update(legs_of(x))
        tf = fk(p)
        c = 0.0
        lf = corners(tf, "LeftFoot")
        c += 200 * np.sum(np.minimum(lf[:, 1], 0.0) ** 2)
        bottom = lf[np.argsort(lf[:, 1])[:4]]
        c += 100 * np.sum(bottom[:, 1] ** 2)                       # left sole flat on the ground
        c += 50 * (1.0 - (tf["LeftFoot"][0] @ np.array([0, 1.0, 0]))[1]) ** 2   # ... the right way up
        ankle = apply(tf["LeftFoot"], PIVOT["LeftFoot"])
        c += 10 * (ankle[2] - front_z) ** 2
        rl = corners(tf, "RightLowerLeg")
        c += 200 * np.sum(np.minimum(rl[:, 1], 0.0) ** 2)
        if knee_y is None:
            c += 100 * rl[:, 1].min() ** 2                                          # knee on the ground
        else:
            c += 100 * (apply(tf["RightLowerLeg"], PIVOT["RightLowerLeg"])[1] - knee_y) ** 2
        rf = corners(tf, "RightFoot")
        c += 200 * np.sum(np.minimum(rf[:, 1], 0.0) ** 2) + 50 * rf[:, 1].min() ** 2    # toes on the ground
        for part in ("RightUpperLeg", "LeftUpperLeg", "LeftLowerLeg"):
            c += 200 * np.sum(np.minimum(corners(tf, part)[:, 1], 0.0) ** 2)
        knee_r = apply(tf["RightLowerLeg"], PIVOT["RightLowerLeg"])
        c += 2 * (knee_r[2] - 0.05) ** 2                         # right knee under the hip
        c += 0.0002 * (x[1] ** 2 + x[5] ** 2 + x[8] ** 2 + x[9] ** 2)
        if x[2] > 0:
            c += 0.05 * x[2] ** 2
        if x[6] > 0:
            c += 0.05 * x[6] ** 2
        return c

    best = None
    for _ in range(restarts):
        x0 = np.array([rng.uniform(-10, 30), 0, rng.uniform(-110, -70), rng.uniform(-10, 40),
                       rng.uniform(60, 100), 0, rng.uniform(-100, -50), 0, 0, 0], float)
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 6000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    legs = {k: tuple(round(float(a), 1) for a in v) for k, v in legs_of(best[1]).items()}
    return legs, best[0]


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
J_UT = (-8.0, -38.0, 0.0)      # Juggernaut torso in Hold, Brace and Fire (Fire keys only this joint)
J_HEAD = head_local(J_UT)
J_HEAD_BRACE = head_local(J_UT, pitch=-14.0, roll=-5.0)
J_BODY = {"UpperTorso": J_UT, "Head": J_HEAD}
FWD, UP = (0, 0, -1), (0, 1, 0)
LEFT_ON_HANDLE = dict(left_weapon=CANNON_HANDLE, left_knuckles=(0.3, 0.2, -1))
CANNON_AVOID = CANNON_REAR + CANNON_BODY_FRONT

# Deploy_Crouch: right knee down, left foot forward, torso leaning forward.
DEPLOY_LT = (-22.0, -8.0, 0.0, 0.0, -0.9, 0.0)
DEPLOY_UT = (-40.0, -10.0, 0.0)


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
        for nm, q in (("scope rear", RAIL_SCOPE_REAR), ("stock end", RAIL_STOCK_END)):
            w = wpoint(frame, q)
            loc = to_local(tf, "Head", w) - np.array(BOX["Head"][0])
            print("    RailRifle %s %s, in head space %s (helmet half size ~0.69)" % (nm, np.round(w, 2), np.round(loc, 2)))
        print("    wrist device at %s" % np.round(apply(tf["RightLowerArm"], WRIST_DEVICE), 2))

    print("\n== Juggernaut (RotaryCannon at the right hip; torso %s, head %s, brace head %s)" % (J_UT, J_HEAD, J_HEAD_BRACE))
    hold, _ = solve(J_BODY, FWD, UP, right=(1.1, 2.88, -0.75), avoid=CANNON_AVOID, **LEFT_ON_HANDLE)
    tf = report("J_HOLD", J_BODY, hold, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))
    el_r, el_l = elbow(tf, "Right"), elbow(tf, "Left")
    print("    elbows R %s L %s" % (np.round(el_r, 2), np.round(el_l, 2)))
    brace_body = {"UpperTorso": J_UT, "Head": J_HEAD_BRACE}
    brace, _ = solve(brace_body, FWD, UP, right=(1.12, 2.9, -0.7), avoid=CANNON_AVOID, elbow_w=30.0, near=hold,
                     elbows={"Right": el_r + np.array([0.3, -0.1, 0.0]), "Left": el_l + np.array([-0.25, 0.35, 0.1])},
                     **LEFT_ON_HANDLE)
    tf = report("J_BRACE", brace_body, brace, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))
    print("    elbows R %s L %s" % (np.round(elbow(tf, "Right"), 2), np.round(elbow(tf, "Left"), 2)))

    sprint_ut = (-8.0, -28.0, 0.0)
    sprint_body = {"UpperTorso": sprint_ut, "Head": head_local(sprint_ut)}
    sprint, _ = solve(sprint_body, (-0.5, -0.55, -0.67), (0.05, 0.8, -0.6), right=(0.95, 2.8, -0.6),
                      avoid=CANNON_AVOID, near=hold, **LEFT_ON_HANDLE)
    report("J_SPRINT", sprint_body, sprint, CANNON_HANDLE, extra=(("rear", CANNON_REAR),))
    print("    J_SPRINT torso %s head %s" % (sprint_ut, head_local(sprint_ut)))

    # Reload: gun lifted, turned a little inwards and rolled ~50 degrees to its right, so the lid on the drum's
    # left face comes up in front of the chest where the left hand can work on it.
    rl = dict(fwd=(-0.25, 0.25, -0.94), up=(0.8, 0.6, 0.0), right=(0.8, 3.25, -0.75), avoid=CANNON_AVOID)
    rl_head = head_local(J_UT, pitch=-25.0, yaw=6.0)
    head_down = {"UpperTorso": J_UT, "Head": rl_head}
    print("    reload head %s" % (rl_head,))
    lid, _ = solve(head_down, left_weapon=CANNON_LID, left_knuckles=(0.3, -0.3, -1), near=hold, **rl)
    tf = report("J_RL_LID", head_down, lid, CANNON_LID, extra=(("rear", CANNON_REAR),))
    frame = weapon_frame(tf)
    right_rl = {k: lid[k] for k in ARM_KEYS[:3]}
    lid_pt = wpoint(frame, CANNON_LID)
    out_n = -frame[3]                               # the lid faces the gun's left side
    world_up = np.array([0.0, 1.0, 0.0])
    # Each key is solved close to the key before it in the animation, so the arm doesn't twist between them.
    targets = (
        ("J_RL_FLIP", lid_pt + 0.35 * out_n + 0.3 * world_up, (0, 1, -0.3)),          # lid flipped open
        ("J_RL_IN", wpoint(frame, (-0.3, 0.75, -0.1)), (0.3, -0.3, -1)),             # hand in the drum
        ("J_RL_OUT", lid_pt + 0.6 * out_n - 0.45 * world_up, (0, -1, -0.3)),         # old belt pulled out
        ("J_RL_TOSS", np.array([-1.45, 2.85, -1.05]), (0, -1, -0.3)),                # tossed away to the left
        ("J_RL_POUCH", np.array([-1.1, 2.35, -0.45]), (0, -1, -0.3)),                # new belt from the hip pouch
        # back into the drum with J_RL_IN (the waypoint before it is solved from that end)
        ("J_RL_BRING", np.array([-1.3, 3.1, -1.15]), (0.3, -0.3, -1), "J_RL_IN"),    # brought up round the chest
        ("J_RL_SLAP_UP", lid_pt + 0.5 * out_n + 0.15 * world_up, (0.3, -0.3, -1), "J_RL_IN"),  # wind up
        ("J_RL_SLAP", lid_pt, (0.3, -0.3, -1)),                                      # slapped shut
    )
    prev = lid
    solved = {"J_RL_LID": lid}
    for target in targets:
        name, pt, knuckles = target[:3]
        ref = solved[target[3]] if len(target) > 3 else prev
        arms, _ = solve(head_down, left_world=pt, left_knuckles=knuckles, right_fixed=right_rl, near=ref,
                        twist_ref=(head_down, ref), twist_w=10.0, **rl)
        report(name, head_down, arms, left_world=pt)
        solved[name] = prev = arms

    print("\n== Tech_Pulse (Commando stance, right arm stays in C_HOLD)")
    p = dict(C_TORSO)
    p.update(C_HOLD)
    tf = fk(p)
    tap = apply(tf["RightLowerArm"], WRIST_TAP)
    right_hold = {k: C_HOLD[k] for k in ARM_KEYS[:3]}
    t_tap, _ = solve(C_TORSO, left_world=tap, left_knuckles=(0.3, -1, 0), right_fixed=right_hold, near=C_HOLD, near_w=0.2,
                     left_clear=-0.3, twist_ref=(C_TORSO, C_HOLD), twist_w=15.0)
    report("TP_TAP", C_TORSO, t_tap, left_world=tap)
    # On the way from the handguard to the wrist the hand goes up and out, round the bladed chest.
    hold_frame = weapon_frame(tf)
    lift_pt = (wpoint(hold_frame, HANDGUARD) + tap) / 2 + np.array([0.1, 0.5, -0.9])
    t_lift, _ = solve(C_TORSO, left_world=lift_pt, left_knuckles=(0.3, -1, 0), right_fixed=right_hold, near=t_tap,
                      near_w=0.2, twist_ref=(C_TORSO, t_tap), twist_w=15.0)
    report("TP_LIFT", C_TORSO, t_lift, left_world=lift_pt)
    tap_in = apply(tf["RightLowerArm"], WRIST_TAP + np.array([0.1, 0, 0]))
    t_press, _ = solve(C_TORSO, left_world=tap_in, left_knuckles=(0.3, -1, 0), right_fixed=right_hold, near=t_tap, near_w=0.5, left_clear=-0.3,
                       twist_ref=(C_TORSO, t_tap), twist_w=20.0)
    report("TP_PRESS", C_TORSO, t_press, left_world=tap_in)
    lsh = apply(tf["UpperTorso"], PIVOT["LeftUpperArm"])
    cock_pt = lsh + np.array([0.3, 0.1, -0.8])
    t_cock, _ = solve(C_TORSO, left_world=cock_pt, left_knuckles=(0, 1, 0), right_fixed=right_hold, near=t_press, near_w=0.2,
                      twist_ref=(C_TORSO, t_press), twist_w=20.0)
    report("TP_COCK", C_TORSO, t_cock, left_world=cock_pt)
    push_pt = lsh + np.array([0.2, -0.05, -1.8])
    t_push, _ = solve(C_TORSO, left_world=push_pt, left_knuckles=(0, 1, 0), right_fixed=right_hold, near=t_cock, near_w=0.2,
                      twist_ref=(C_TORSO, t_cock), twist_w=20.0)
    report("TP_PUSH", C_TORSO, t_push, left_world=push_pt)

    print("\n== Deploy_Crouch (right knee down, left foot forward)")
    legs, _ = solve_kneel(DEPLOY_LT)
    print("    DEPLOY_LEGS = %s" % (legs,))
    mid_lt = (-10.0, -4.0, 0.0, 0.0, -0.45, 0.0)
    mid_legs, _ = solve_kneel(mid_lt, front_z=-0.55, knee_y=0.7)
    print("    DEPLOY_MID LT %s legs %s" % (mid_lt, mid_legs))
    mid = {"LowerTorso": mid_lt, "UpperTorso": (-20.0, -15.0, 0.0), "Head": (16.0, 14.0, -3.0)}
    mid.update(mid_legs)
    ground_report("DEPLOY_MID", mid)
    tf_mid = fk(mid)
    mid_knee = apply(tf_mid["LeftLowerLeg"], PIVOT["LeftLowerLeg"])
    mid_arms, _ = solve(mid, (0.0, -0.35, -0.94), UP, right=(0.9, 2.2, -0.95), right_w=20,
                        left_world=mid_knee + np.array([-0.5, 0.45, 0.0]), left_knuckles=(0, 0, -1))
    tf = report("DEPLOY_MID_ARMS", mid, mid_arms)
    frame = weapon_frame(tf)
    print("    lowest gun point at the mid key: %.2f" % min(wpoint(frame, q)[1] for q in (
        (0, 0.5, -0.36), (0, 3.46, 0.36), CANNON_DRUM_LOW, (0, 3.62, 0.17), (0, -1.13, 0.0))))
    body = {"LowerTorso": DEPLOY_LT, "UpperTorso": DEPLOY_UT}
    body.update(legs)
    tf0 = fk(body)
    torso_world = tf0["UpperTorso"][0]
    body["Head"] = euler_xyz(torso_world.T @ angles((-20, 0, 0)))
    print("    DEPLOY head %s" % (body["Head"],))
    tf = ground_report("DEPLOY", body)
    knee = apply(tf["LeftLowerLeg"], PIVOT["LeftLowerLeg"])
    print("    left knee %s" % np.round(knee, 2))
    # Start / end: standing, weapon at low ready, left hand relaxed at the side.
    st_ut = (0.0, -20.0, 0.0)
    st_body = {"UpperTorso": st_ut, "Head": head_local(st_ut)}
    low, _ = solve(st_body, (0.05, -0.42, -0.9), UP, right=(0.85, 2.85, -0.8),
                   left_world=(-1.3, 2.0, -0.35), left_knuckles=(0.3, 0, -1))
    report("DEPLOY_LOW", st_body, low)
    print("    DEPLOY_LOW head %s" % (st_body["Head"],))
    place = (0.9, 0.85, -1.7)
    knee_pt = knee + np.array([-0.55, 0.4, -0.1])
    dep, _ = solve(body, FWD, UP, right=place, right_w=60, left_world=knee_pt, left_knuckles=(0, 0, -1),
                   near=low, near_w=0.2)
    tf = report("DEPLOY_PLACE", body, dep, left_world=knee_pt)
    frame = weapon_frame(tf)
    for label, q in (("SMG mag bottom", (0, 0.45, -0.45)), ("rail stock low", (0, -1.1, 0.05)),
                     ("cannon drum low", CANNON_DRUM_LOW), ("cannon muzzle", CANNON_MUZZLE), ("cannon rear", (0, -0.45, 0.1))):
        print("    %s at %s" % (label, np.round(wpoint(frame, q), 2)))
    print("    rail stock vs right thigh inside %.3f, cannon rear vs right thigh %.3f, left hand in torso %.3f" % (
        inside_depth(tf, "RightUpperLeg", wpoint(frame, (0, -1.1, 0.3))),
        inside_depth(tf, "RightUpperLeg", wpoint(frame, (0.3, -0.45, 0.1))),
        inside_depth(tf, "UpperTorso", grip(tf, "LeftHand"))))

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
