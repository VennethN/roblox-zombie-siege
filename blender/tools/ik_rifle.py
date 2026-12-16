#!/usr/bin/env python3
"""Solve R15 arm angles for two-handed rifle poses (plain Python + numpy, no Blender).

    python3 blender/tools/ik_rifle.py

Prints Roblox joint angles (degrees of CFrame.Angles) for the Commando poses, which are pasted into
blender/scripts/anim_defs.py. The rig matches docs/ASSET_CONTRACT.md: rest orientations are identity,
joints rotate about the contract pivots, a weapon's forward axis is the hand's -Y and its up axis the
hand's -Z, and the grip point is 0.15 below the wrist pivot.

Each pose fixes the upper-torso yaw (a bladed stance, so the left hand can reach the handguard across
the wide blocky shoulders) and asks for: the rifle pointing at a direction, its grip (or its optic)
at a point, and the left hand under the handguard. The solver adjusts both arms.
"""

import math

import numpy as np

# Rifle geometry in its modelling frame (f = forward along the barrel, u = up, s = right), studs.
HANDGUARD = (0.0, 1.15, 0.08)   # (s, f, u) under the handguard, where the left hand grips
SIGHT = (0.0, 0.28, 0.72)       # centre of the optic lens
MAGWELL = (0.0, 0.42, -0.30)    # magazine, for the reload
CHARGE = (0.0, -0.25, 0.42)     # charging handle, rear top

WAIST = np.array([0.0, 2.4, 0.0])
NECK = np.array([0.0, 4.0, 0.0])
ARM = {
    "R": [np.array([1.5, 3.75, 0.0]), np.array([1.5, 2.85, 0.0]), np.array([1.5, 2.05, 0.0])],
    "L": [np.array([-1.5, 3.75, 0.0]), np.array([-1.5, 2.85, 0.0]), np.array([-1.5, 2.05, 0.0])],
}
GRIP_OFFSET = np.array([0.0, -0.15, 0.0])


def rx(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def angles(deg):
    """Roblox CFrame.Angles(x, y, z) = Rx * Ry * Rz."""
    x, y, z = (math.radians(d) for d in deg)
    return rx(x) @ ry(y) @ rz(z)


def joint(parent, pivot, rot):
    """World transform (R, t) of a child part: parent ∘ rotation about the rest pivot."""
    pr, pt = parent
    r = pr @ rot
    t = pr @ (pivot - rot @ pivot) + pt
    return r, t


def apply(tf, p):
    r, t = tf
    return r @ p + t


def arm_chain(torso, side, shoulder, elbow, wrist):
    s, e, w = ARM[side]
    t_upper = joint(torso, s, angles(shoulder))
    t_lower = joint(t_upper, e, angles(elbow))
    t_hand = joint(t_lower, w, angles(wrist))
    grip = apply(t_hand, w + GRIP_OFFSET)
    return t_hand, grip


def torso_transform(yaw):
    return joint((np.eye(3), np.zeros(3)), WAIST, angles((0, yaw, 0)))


def weapon_point(hand_tf, grip, point):
    """World position of a rifle point (s, f, u) for a rifle held in `hand_tf`."""
    r, _ = hand_tf
    fwd = r @ np.array([0, -1.0, 0])
    up = r @ np.array([0, 0, -1.0])
    side = np.cross(fwd, up)
    s, f, u = point
    return grip + f * fwd + u * up + s * side


def unpack(x):
    return x[0:3], (x[3], 0, 0), x[4:7], x[7:10], (x[10], 0, 0), x[11:14]


def solve(yaw, fwd_target, up_target, right_target=None, sight_target=None, left_point=HANDGUARD,
          left_offset=(0, 0, 0), seed=0, iters=2500):
    rng = np.random.default_rng(seed)
    torso = torso_transform(yaw)
    fwd_target = np.array(fwd_target, float) / np.linalg.norm(fwd_target)
    up_target = np.array(up_target, float)
    up_target = up_target - fwd_target * up_target.dot(fwd_target)
    up_target /= np.linalg.norm(up_target)

    def cost(x):
        rs, re, rw, ls, le, lw = unpack(x)
        rh, rgrip = arm_chain(torso, "R", rs, re, rw)
        lh, lgrip = arm_chain(torso, "L", ls, le, lw)
        r, _ = rh
        fwd = r @ np.array([0, -1.0, 0])
        up = r @ np.array([0, 0, -1.0])
        c = 30 * np.sum((fwd - fwd_target) ** 2) + 30 * np.sum((up - up_target) ** 2)
        if right_target is not None:
            c += 40 * np.sum((rgrip - np.array(right_target)) ** 2)
        if sight_target is not None:
            c += 40 * np.sum((weapon_point(rh, rgrip, SIGHT) - np.array(sight_target)) ** 2)
        if left_point is not None:
            target = weapon_point(rh, rgrip, left_point) + np.array(left_offset)
            c += 40 * np.sum((lgrip - target) ** 2)
            # The support hand's knuckles face the rifle's forward direction.
            lr, _ = lh
            c += 2 * np.sum((lr @ np.array([0, 0, -1.0]) - fwd_target) ** 2)
        # Comfort: keep elbows bent between 15 and 140 degrees, wrists and twists small.
        for el in (x[3], x[10]):
            if el < 15:
                c += 0.02 * (15 - el) ** 2
            if el > 140:
                c += 0.02 * (el - 140) ** 2
        c += 0.0004 * np.sum(np.asarray(x[7:10]) ** 2) + 0.0004 * np.sum(np.asarray(x[11:14]) ** 2)
        c += 0.0002 * np.sum(np.asarray(x[11:14]) ** 2) + 0.0001 * (x[1] ** 2 + x[8] ** 2)
        return c

    best = None
    for restart in range(8):
        x = rng.uniform(-60, 60, 14)
        x[0] = rng.uniform(20, 100)
        x[7] = rng.uniform(20, 100)
        x[3] = rng.uniform(30, 100)
        x[10] = rng.uniform(30, 100)
        m = np.zeros(14)
        v = np.zeros(14)
        lr = 1.5
        for i in range(1, iters + 1):
            base = cost(x)
            g = np.zeros(14)
            for k in range(14):
                d = np.zeros(14)
                d[k] = 0.01
                g[k] = (cost(x + d) - base) / 0.01
            m = 0.9 * m + 0.1 * g
            v = 0.999 * v + 0.001 * g * g
            x = x - lr * (m / (1 - 0.9 ** i)) / (np.sqrt(v / (1 - 0.999 ** i)) + 1e-8)
            if i % 800 == 0:
                lr *= 0.4
        c = cost(x)
        if best is None or c < best[0]:
            best = (c, x.copy())
    c, x = best
    rs, re, rw, ls, le, lw = unpack(x)
    rh, rgrip = arm_chain(torso, "R", rs, re, rw)
    lh, lgrip = arm_chain(torso, "L", ls, le, lw)
    report = {
        "cost": c,
        "right_grip": rgrip,
        "rifle_fwd": rh[0] @ np.array([0, -1.0, 0]),
        "sight": weapon_point(rh, rgrip, SIGHT),
        "left_error": (np.linalg.norm(lgrip - (weapon_point(rh, rgrip, left_point) + np.array(left_offset)))
                       if left_point is not None else 0.0),
    }
    return {"RUA": rs, "RLA": re, "RH": rw, "LUA": ls, "LLA": le, "LH": lw}, report


def fmt(pose):
    out = []
    for k in ("RUA", "RLA", "RH", "LUA", "LLA", "LH"):
        a = tuple(round(float(v), 1) for v in pose[k])
        out.append("%s: %s" % (k, a))
    return "{" + ", ".join(out) + "}"


YAW = -50.0
FWD = (0, 0, -1)   # straight ahead (Roblox -Z)
UP = (0, 1, 0)

POSES = {
    # hip-fire ready: rifle level at chest height, straight ahead
    "HOLD": dict(right_target=(0.45, 3.05, -0.55)),
    # aim down sights: optic in front of the right eye
    "ADS": dict(sight_target=(0.55, 4.72, -1.05)),
    # sprint: muzzle down-left across the chest
    "SPRINT": dict(fwd=(-0.55, -0.55, -0.6), up=(0.2, 0.6, -0.6), right_target=(0.55, 2.95, -0.55)),
    # reload: rifle canted, left hand on the magazine / pulled away / on the charging handle
    "RELOAD_MAG": dict(fwd=(0, -0.25, -1), up=(-0.45, 1, 0), right_target=(0.4, 3.15, -0.6), left_point=MAGWELL),
    "RELOAD_OUT": dict(fwd=(0, -0.25, -1), up=(-0.45, 1, 0), right_target=(0.4, 3.15, -0.6), left_point=MAGWELL,
                       left_offset=(-0.6, -0.9, 0.3)),
    "RELOAD_CHARGE": dict(fwd=(0, -0.1, -1), up=(-0.2, 1, 0), right_target=(0.45, 3.1, -0.6), left_point=CHARGE),
}


def main():
    for name, spec in POSES.items():
        pose, rep = solve(YAW, spec.get("fwd", FWD), spec.get("up", UP), spec.get("right_target"),
                          spec.get("sight_target"), spec.get("left_point", HANDGUARD), spec.get("left_offset", (0, 0, 0)))
        print("%s = %s" % (name, fmt(pose)))
        print("   cost=%.4f grip=%s fwd=%s sight=%s left_err=%.3f" % (
            rep["cost"], np.round(rep["right_grip"], 2), np.round(rep["rifle_fwd"], 2),
            np.round(rep["sight"], 2), rep["left_error"]))


if __name__ == "__main__":
    main()
