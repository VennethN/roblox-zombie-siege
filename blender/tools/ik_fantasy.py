#!/usr/bin/env python3
"""Solve the contact poses of the fantasy hero animations (plain Python + numpy + scipy).

    python3 blender/tools/ik_fantasy.py

Writes blender/scripts/ik_poses_fantasy.py (joint angles in degrees of Roblox CFrame.Angles, the format of
anim_defs.py) and prints a check line per pose. Same rig and conventions as ik_grounded.py: rest orientations
are identity, joints rotate about the docs/ASSET_CONTRACT.md pivots, a weapon's forward axis is the holding
hand's -Y and its up axis the hand's -Z, the grip point is the centre of the hand block.

New here: the weapon can be in either hand (the longbow and the kite shield are held in the left), the other
hand goes to a marker in that weapon's frame (the greatsword's and the staff's Support, the bow's nocking point,
the crossbow's fore-stock and string), twin weapons (a flintlock in each hand), an optional free waist (the
upper torso turns so the left hand reaches across the wide blocky shoulders), and weapon points that must stay
out of the body (the greatsword's blade). Legs of the Full animations keep both soles flat on the ground.

Weapon points come from blender/scripts/heroes_fantasy.py (keep in step).
"""

import math
import os
import sys

import numpy as np
from scipy.optimize import minimize

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ik_classes import BOX, PIVOT, R15, angles, apply, corners, fk, grip, head_local, inside_depth, weapon_frame, wpoint  # noqa: E402
from ik_rifle import joint  # noqa: E402
from ik_grounded import ground, lowest, solve_legs  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts", "ik_poses_fantasy.py")

# heroes_fantasy.py marker points (s, f, u)
BUSTER_SUPPORT = (0.0, -0.62, 0.0)
BUSTER_BLADE = [(0.0, f, 0.0) for f in (0.9, 1.9, 3.0, 4.2)]
STAFF_SUPPORT = (0.0, 1.0, 0.0)
STAFF_POINTS = [(0.0, f, 0.0) for f in (-1.5, 2.2, 3.6)]
BOW_ARROW_U, BOW_BRACE, BOW_DRAW = 0.33, -0.50, 2.10
BOW_NOCK = (0.0, BOW_BRACE, BOW_ARROW_U)
XB_SUPPORT = (0.0, 0.66, 0.10)
XB_STRING_REST = (0.0, 0.92, 0.42)       # where the string sits uncocked (in front of the nut)
XB_NUT = (0.0, 0.22, 0.44)
XB_GROOVE = (0.0, 0.72, 0.50)
SWORD_POINTS = [(0.0, f, 0.0) for f in (1.2, 2.6)]

ARMS = ("RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand")
RIGHT, LEFT = ARMS[:3], ARMS[3:]
LEGS = ("RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot")
FEET = {"Right": (0.5, 0.3, 0.0), "Left": (-0.5, 0.3, 0.0)}


UPPER = [r for r in R15 if r[0] in ("LowerTorso", "UpperTorso", "Head") or "Arm" in r[0] or r[0].endswith("Hand")]


def fk_upper(pose):
    """fk() for the torso, head and arms only (the arm solves don't need the legs): about twice as fast."""
    tf = {}
    for name, parent, _ in UPPER:
        v = pose.get(name, (0, 0, 0))
        rot = angles(v[:3])
        if parent is None:
            pv = PIVOT[name]
            pos = np.array(v[3:6], float) if len(v) >= 6 else np.zeros(3)
            tf[name] = (rot, pv - rot @ pv + pos)
        else:
            tf[name] = joint(tf[parent], PIVOT[name], rot)
    return tf


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def ortho(up, fwd):
    up = np.asarray(up, float)
    return unit(up - fwd * up.dot(fwd))


def hand_axes(tf, hand):
    r, _ = tf[hand]
    return {"-Y": r @ np.array([0, -1.0, 0]), "-Z": r @ np.array([0, 0, -1.0]), "+X": r @ np.array([1.0, 0, 0])}


def unpack(x, with_torso):
    out = {"RightUpperArm": tuple(x[0:3]), "RightLowerArm": (x[3], 0.0, 0.0), "RightHand": tuple(x[4:7]),
           "LeftUpperArm": tuple(x[7:10]), "LeftLowerArm": (x[10], 0.0, 0.0), "LeftHand": tuple(x[11:14])}
    if with_torso:
        out["UpperTorso"] = tuple(x[14:17])
    return out


def pack(pose, with_torso):
    v = list(pose["RightUpperArm"]) + [pose["RightLowerArm"][0]] + list(pose["RightHand"]) + \
        list(pose["LeftUpperArm"]) + [pose["LeftLowerArm"][0]] + list(pose["LeftHand"])
    if with_torso:
        v += list(pose.get("UpperTorso", (0, 0, 0)))
    return np.array(v, float)


def rounded(pose):
    out = {}
    for k, v in pose.items():
        v = tuple(round(float(a), 1) for a in v) if k != "LowerTorso" else tuple(round(float(a), 2) for a in v)
        if k.endswith("LowerArm") or k.endswith("LowerLeg"):
            v = (v[0], 0.0, 0.0)
        out[k] = v
    return out


def solve(body, *, hand="RightHand", at=None, fwd=None, up=None, other=None, other_axes=None, other_world=None,
          other_frame=None, clear=(), torso=None, torso_w=(0.012, 0.004, 0.05), fixed=None, start=None, near=None,
          near_w=0.3,
          seed=1, restarts=4, elbow_out=0.0, at_w=80.0):
    """Arm angles (and, with torso=(rx, ry, rz) as a preference, the upper torso's) over a fixed body pose.

    hand: the hand that holds the weapon. at: world point of its grip; fwd/up: world directions of the weapon.
    other: (s, f, u) weapon point for the other hand's grip; other_axes: {"-Y"/"-Z"/"+X": (s, f, u) direction}
    for the other hand in weapon axes; other_world: world point for the other hand instead.
    other_frame: (at, fwd, up) for a second weapon in the other hand (twin pistols).
    clear: weapon points (s, f, u) that must stay out of the torso, head and legs.
    fixed: {joint: angles} kept as given. near: stay close to these angles (between keys).
    """
    rng = np.random.default_rng(seed)
    with_torso = torso is not None
    ohand = "LeftHand" if hand == "RightHand" else "RightHand"
    fwd_t = unit(fwd) if fwd is not None else None
    up_t = ortho(up, fwd_t) if (up is not None and fwd_t is not None) else (unit(up) if up is not None else None)
    of = None
    if other_frame is not None:
        o_at, o_f, o_u = other_frame
        o_f = unit(o_f)
        of = (np.asarray(o_at, float), o_f, ortho(o_u, o_f))
    fixed = fixed or {}
    near_r = {k: angles(v) for k, v in near.items() if k in ARMS or k == "UpperTorso"} if near else None
    torso_ref = np.array(torso, float) if with_torso else None
    tw = np.array(torso_w if isinstance(torso_w, (tuple, list)) else (torso_w * 3, torso_w, torso_w * 12), float)

    def full(x):
        p = dict(body)
        p.update(unpack(x, with_torso))
        p.update(fixed)
        return p

    def cost(x):
        p = full(x)
        tf = fk_upper(p)
        frame = weapon_frame(tf, hand)
        g, wf, wu, ws = frame
        c = 0.0
        if fwd_t is not None:
            c += 300 * np.sum((wf - fwd_t) ** 2)
        if up_t is not None:
            c += 200 * np.sum((wu - up_t) ** 2)
        if at is not None:
            c += at_w * np.sum((g - np.asarray(at)) ** 2)
        og = grip(tf, ohand)
        if other is not None:
            c += 220 * np.sum((og - wpoint(frame, other)) ** 2)
        if other_world is not None:
            c += 220 * np.sum((og - np.asarray(other_world)) ** 2)
        ax = hand_axes(tf, ohand)
        for k, (s, f, u) in (other_axes or {}).items():
            d = unit(s * ws + f * wf + u * wu)
            c += 25 * np.sum((ax[k] - d) ** 2)
        if of is not None:
            o_at, o_f, o_u = of
            oframe = weapon_frame(tf, ohand)
            c += at_w * np.sum((oframe[0] - o_at) ** 2) + 300 * np.sum((oframe[1] - o_f) ** 2) + \
                200 * np.sum((oframe[2] - o_u) ** 2)
        for pt in clear:
            q = wpoint(frame, pt)
            for part in ("UpperTorso", "Head"):
                c += 300 * inside_depth(tf, part, q, 0.12) ** 2
        for h in ("RightHand", "LeftHand"):
            c += 200 * inside_depth(tf, "UpperTorso", grip(tf, h), 0.1) ** 2
            c += 200 * inside_depth(tf, "Head", grip(tf, h), 0.12) ** 2
        for side in ("Right", "Left"):
            el = apply(tf[side + "LowerArm"], PIVOT[side + "LowerArm"])
            c += 200 * inside_depth(tf, "UpperTorso", el, 0.3) ** 2
            if elbow_out:
                sh = apply(tf[side + "UpperArm"], PIVOT[side + "UpperArm"])
                out = (el - sh)[0] * (1 if side == "Right" else -1)
                c += elbow_out * max(0.0, 0.1 - out) ** 2
        for el in (x[3], x[10]):
            if el < 4:
                c += 0.05 * (4 - el) ** 2
            if el > 150:
                c += 0.05 * (el - 150) ** 2
        c += 0.0004 * (np.sum(x[4:7] ** 2) + np.sum(x[11:14] ** 2)) + 0.0001 * (x[1] ** 2 + x[8] ** 2)
        if with_torso:
            c += float(np.sum(tw * (x[14:17] - torso_ref) ** 2))
        if near_r:
            for k, r in near_r.items():
                if k in p:
                    c += near_w * np.sum((angles(p[k]) - r) ** 2)
        return c

    best = None
    for i in range(1 if start is not None else restarts):
        if start is not None:
            x0 = pack({**{k: (0, 0, 0) for k in ARMS}, **start}, with_torso)
            if with_torso and "UpperTorso" not in start:
                x0[14:17] = torso_ref
        else:
            x0 = rng.uniform(-60, 60, 17 if with_torso else 14)
            x0[0], x0[7] = rng.uniform(20, 120), rng.uniform(20, 120)
            x0[3], x0[10] = rng.uniform(20, 110), rng.uniform(20, 110)
            if with_torso:
                x0[14:17] = torso_ref
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 2500})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    pose = unpack(best[1], with_torso)
    pose.update(fixed)
    return rounded(pose), best[0]


def with_head(pose, pitch=0.0, yaw=0.0, roll=0.0):
    """Add the Head angles that keep the head looking ahead (or at pitch/yaw) whatever the upper torso does."""
    ut = pose.get("UpperTorso", (0, 0, 0))
    out = dict(pose)
    out["Head"] = head_local(ut, pitch=pitch, yaw=yaw, roll=roll)
    out.setdefault("UpperTorso", tuple(ut))
    return out


def report(name, body, pose, hand="RightHand", other=None, other_world=None):
    p = dict(body)
    p.update(pose)
    tf = fk(p)
    frame = weapon_frame(tf, hand)
    g, wf, wu, _ws = frame
    ohand = "LeftHand" if hand == "RightHand" else "RightHand"
    err = ""
    if other is not None:
        err = " other_err=%.3f" % np.linalg.norm(grip(tf, ohand) - wpoint(frame, other))
    if other_world is not None:
        err = " other_err=%.3f" % np.linalg.norm(grip(tf, ohand) - np.asarray(other_world))
    print("  %-14s grip=%s fwd=%s up=%s%s  UT=%s" % (name, np.round(g, 2), np.round(wf, 2), np.round(wu, 2), err,
                                                      pose.get("UpperTorso", body.get("UpperTorso"))))
    return tf


def legs_for(lt, feet=None):
    """Legs with both soles flat at the rest footprints (or `feet`) under a LowerTorso pose."""
    legs, c = solve_legs(lt, feet or FEET, knee_out=4.0)
    pose = {"LowerTorso": lt}
    pose.update(legs)
    return legs, ground(pose), c


def horiz(theta, rise=0.0):
    """Unit direction at yaw theta (degrees; 0 = forward, +90 = the character's right) with a little rise."""
    t = math.radians(theta)
    return unit((math.sin(t), rise, -math.cos(t)))


def sagittal(psi):
    """Unit direction in the vertical plane through the body: psi 0 = forward, 90 = up, 180 = back."""
    p = math.radians(psi)
    return unit((0.0, math.sin(p), -math.cos(p)))


# ---------------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------------

def greatsword(out):
    print("== Greatsword (Hero_BusterSword, Grip right hand under the guard, Support the left hand below it)")
    two = dict(other=BUSTER_SUPPORT, other_axes={"-Y": (0, 1, 0), "-Z": (0, 0, 1)}, clear=BUSTER_BLADE)
    # Hold: both hands on the grip in front of the right chest, the blade flat over the right shoulder
    d = unit((0.22, 0.6, 0.77))
    spine = ortho((-0.95, 0.15, 0.3), d)
    hold, c = solve({}, at=(0.42, 3.42, -0.98), fwd=d, up=spine, torso=(0, -32, 0), **two)
    report("G_HOLD", {}, hold, other=BUSTER_SUPPORT)
    out["G_HOLD"] = with_head(hold)
    hold_b, _ = solve({}, at=(0.42, 3.38, -0.98), fwd=unit((0.22, 0.58, 0.78)), up=spine, torso=(-2, -32, 0),
                      start=hold, near=hold, **two)
    out["G_HOLD_B"] = with_head(hold_b)

    # Swing1: wide horizontal cleave right -> left (edge leads: spine = (cos t, 0, sin t))
    keys = [("G_S1_WIND", 102, (0.85, 3.5, -0.2), -50, 0.08), ("G_S1_HIT", 0, (0.15, 3.15, -1.45), 10, 0.04),
            ("G_S1_FOLLOW", -72, (-0.55, 3.0, -1.15), 40, -0.06)]
    prev = hold
    for name, th, at, yaw, rise in keys:
        t = math.radians(th)
        pose, c = solve({}, at=at, fwd=horiz(th, rise), up=(math.cos(t), 0, math.sin(t)), torso=(-4, yaw, 0),
                        torso_w=(0.012, 0.008, 0.05), start=prev, near=prev, near_w=0.05, restarts=6, **two)
        if c > 2.0:
            pose, c = solve({}, at=at, fwd=horiz(th, rise), up=(math.cos(t), 0, math.sin(t)), torso=(-4, yaw, 0),
                            torso_w=(0.012, 0.008, 0.05), restarts=6, **two)
        report(name, {}, pose, other=BUSTER_SUPPORT)
        out[name] = with_head(pose)
        prev = pose
    # Swing2: backhand cleave left -> right (spine = -(cos t, 0, sin t))
    keys = [("G_S2_WIND", -82, (-0.6, 3.5, -0.6), 42, 0.08), ("G_S2_HIT", 0, (0.25, 3.15, -1.45), -8, 0.04),
            ("G_S2_FOLLOW", 80, (0.8, 3.05, -0.95), -40, -0.06)]
    prev = out["G_S1_FOLLOW"]
    for name, th, at, yaw, rise in keys:
        t = math.radians(th)
        pose, c = solve({}, at=at, fwd=horiz(th, rise), up=(-math.cos(t), 0, -math.sin(t)), torso=(-4, yaw, 0),
                        torso_w=(0.012, 0.008, 0.05), start={k: v for k, v in prev.items() if k != "Head"}, near=prev,
                        near_w=0.05, restarts=6, **two)
        if c > 2.0:
            pose, c = solve({}, at=at, fwd=horiz(th, rise), up=(-math.cos(t), 0, -math.sin(t)), torso=(-4, yaw, 0),
                            torso_w=(0.012, 0.008, 0.05), restarts=6, **two)
        report(name, {}, pose, other=BUSTER_SUPPORT)
        out[name] = with_head(pose)
        prev = pose

    # Heavy and Earth_Slam: overhead (spine = (0, cos p, sin p) along the chop), legs bent with the soles flat
    def chop(name, psi, at, ut, lt, head_pitch=0.0):
        p = math.radians(psi)
        legs, gr, _c = legs_for(lt)
        body = {"LowerTorso": lt, **legs}
        pose, c = solve(body, at=at, fwd=sagittal(psi), up=(0, math.cos(p), math.sin(p)), torso=ut, torso_w=0.01,
                        restarts=6, **two)
        report(name, body, pose, other=BUSTER_SUPPORT)
        full = with_head(pose, pitch=head_pitch)
        full["LowerTorso"] = lt
        full.update(legs)
        lo = lowest({**full})
        print("    %s feet %s lowest %.3f" % (name, gr, lo))
        out[name] = full

    chop("G_HV_RAISE", 150, (0.2, 5.55, 0.15), (6, 0, 0), (4, 0, 0, 0, 0.0, 0.0))
    chop("G_HV_HIT", -21, (0.1, 2.05, -1.55), (-30, 0, 0), (-6, 0, 0, 0, -0.55, 0.12), head_pitch=-10)
    chop("G_HV_REC", -15, (0.15, 2.35, -1.4), (-24, 0, 0), (-4, 0, 0, 0, -0.4, 0.1), head_pitch=-6)
    chop("G_SL_RAISE", 160, (0.15, 5.45, 0.3), (8, 0, 0), (-2, 0, 0, 0, -0.35, 0.05))
    chop("G_SL_HIT", -58, (0.05, 2.15, -1.25), (-36, 0, 0), (-8, 0, 0, 0, -0.85, 0.2), head_pitch=-14)
    chop("G_SL_HOLD", -60, (0.05, 2.1, -1.2), (-38, 0, 0), (-8, 0, 0, 0, -0.88, 0.2), head_pitch=-14)


def bow(out):
    print("== Bow (Hero_Longbow in the LEFT hand; the right hand at the nock)")
    nock_axes = {"-Y": (0, 1, 0)}
    # Hold: bow low in front-left, canted, the arrow nocked, the right hand on the string
    hold, c = solve({}, hand="LeftHand", at=(-0.55, 2.85, -1.2), fwd=unit((0.15, -0.3, -1.0)),
                    up=unit((0.55, 0.83, 0.0)), other=BOW_NOCK, other_axes=nock_axes, torso=(0, -18, 0), restarts=6)
    report("B_HOLD", {}, hold, hand="LeftHand", other=BOW_NOCK)
    out["B_HOLD"] = with_head(hold)
    hold_b, _ = solve({}, hand="LeftHand", at=(-0.55, 2.82, -1.2), fwd=unit((0.15, -0.32, -1.0)),
                      up=unit((0.55, 0.83, 0.0)), other=BOW_NOCK, other_axes=nock_axes, torso=(-2, -18, 0), start=hold,
                      near=hold)
    out["B_HOLD_B"] = with_head(hold_b)
    # Full draw: side-on, the bow arm reaching across to the target line beside the right cheek; the right hand
    # flat against the cheek at the nock (BOW_DRAW behind the bow)
    line_x, line_y = 0.8, 4.32
    full, c = solve({}, hand="LeftHand", at=(line_x, line_y - BOW_ARROW_U, -0.18 - BOW_DRAW), fwd=(0, 0, -1),
                    up=(0.12, 1, 0), other=(0.0, -BOW_DRAW, BOW_ARROW_U), other_axes={"-Y": (-1.0, 0.2, 0.0)},
                    torso=(0, -58, 0), torso_w=0.006, restarts=6)
    report("B_FULL", {}, full, hand="LeftHand", other=(0.0, -BOW_DRAW, BOW_ARROW_U))
    out["B_FULL"] = with_head(full)
    mid, c = solve({}, hand="LeftHand", at=(0.35, 3.75, -1.95), fwd=unit((-0.05, 0.05, -1.0)), up=(0.3, 1, 0),
                   other=(0.0, -1.05, BOW_ARROW_U), other_axes={"-Y": (-0.5, 0.6, 0.3)}, torso=(0, -40, 0),
                   start=full, near=full, near_w=0.05)
    report("B_MID", {}, mid, hand="LeftHand", other=(0.0, -1.05, BOW_ARROW_U))
    out["B_MID"] = with_head(mid)
    # Release: the right hand flies back past the ear, the bow arm stays on the line
    left_fixed = {k: full[k] for k in LEFT}
    rel, c = solve({}, hand="LeftHand", fixed={**left_fixed, "UpperTorso": full["UpperTorso"]},
                   other_world=(1.05, 4.42, 0.32), other_axes=None, start=full, near=full, near_w=0.02)
    out["B_RELEASE"] = with_head(rel)
    settle, c = solve({}, hand="LeftHand", fixed={"UpperTorso": (0, -46, 0)}, at=(0.55, 3.9, -1.95),
                      fwd=(0.0, -0.08, -1.0), up=(0.1, 1, 0), other_world=(0.95, 3.75, 0.0), start=rel, near=rel,
                      near_w=0.05)
    out["B_SETTLE"] = with_head(settle)


def staff(out):
    print("== Staff (Hero_RuneStaff, right hand on the grip, the left hand above it at Support)")
    two = dict(other=STAFF_SUPPORT, other_axes={"-Y": (0, 1, 0)}, clear=STAFF_POINTS)
    hold, c = solve({}, at=(0.78, 2.75, -0.95), fwd=unit((-0.42, 0.8, -0.42)), up=(0, 0.45, -0.9), torso=(0, -12, 0),
                    restarts=6, **two)
    report("ST_HOLD", {}, hold, other=STAFF_SUPPORT)
    out["ST_HOLD"] = with_head(hold)
    hold_b, _ = solve({}, at=(0.78, 2.72, -0.95), fwd=unit((-0.42, 0.82, -0.4)), up=(0, 0.45, -0.9), torso=(-2, -12, 0),
                      start=hold, near=hold, **two)
    out["ST_HOLD_B"] = with_head(hold_b)
    cast, c = solve({}, at=(0.45, 3.25, -1.35), fwd=unit((-0.06, 0.12, -1.0)), up=(0, 1, 0.1), torso=(-6, -22, 0),
                    start=hold, near=hold, near_w=0.02, restarts=6, **two)
    report("ST_CAST", {}, cast, other=STAFF_SUPPORT)
    out["ST_CAST"] = with_head(cast)
    gather, c = solve({}, at=(0.55, 4.75, -0.55), fwd=unit((-0.15, 0.96, 0.22)), up=(0, -0.22, -1), torso=(10, -8, 0),
                      restarts=6, **two)
    report("ST_GATHER", {}, gather, other=STAFF_SUPPORT)
    out["ST_GATHER"] = with_head(gather, pitch=6)
    thrust, c = solve({}, at=(0.35, 3.35, -1.6), fwd=unit((-0.05, 0.05, -1.0)), up=(0, 1, 0.05), torso=(-14, -26, 0),
                      start=cast, near=cast, near_w=0.02, restarts=6, **two)
    report("ST_THRUST", {}, thrust, other=STAFF_SUPPORT)
    out["ST_THRUST"] = with_head(thrust)


def shield_frame(normal, top=(0, 1, 0)):
    """Kite shield axes for a face pointing along `normal` (the shield's -s) with its top towards `top`."""
    n = unit(normal)
    up = ortho(top, n)
    s = -n
    f = np.cross(up, s)
    return unit(f), up


def sword_shield(out):
    print("== Sword (right) and kite shield (left)")
    # guard: the shield's face forward-left, the forearm across the body; the sword ready at the right side
    g_f, g_u = shield_frame((-0.45, 0.0, -0.89))
    straight = {"LeftHand": (0.0, 0.0, 0.0)}
    guard_l, c = solve({}, hand="LeftHand", at=(0.05, 3.45, -1.05), fwd=g_f, up=g_u, torso=(0, -8, 0), fixed=straight,
                       restarts=6)
    report("SS_GUARD_L", {}, guard_l, hand="LeftHand")
    left = {k: guard_l[k] for k in LEFT}
    hold, c = solve({}, fixed={**left, "UpperTorso": guard_l["UpperTorso"]}, at=(1.05, 2.95, -0.95),
                    fwd=unit((0.05, 0.6, -0.8)), up=unit((0.0, 0.8, 0.6)), clear=SWORD_POINTS, restarts=6)
    report("SS_HOLD", {}, hold)
    out["SS_HOLD"] = with_head(hold)
    out["SS_HOLD_B"] = with_head({**hold, "UpperTorso": (-2.0, -8.0, 0.0)})
    # forehand diagonal (high right -> low left) and backhand (left -> right); the shield arm keeps its guard
    for name, at, fwd, up, yaw in (
        ("SW_S1_WIND", (1.25, 4.35, -0.2), (0.35, 0.72, 0.6), (-0.6, 0.6, 0.5), -30),
        ("SW_S1_HIT", (0.35, 3.15, -1.45), (-0.55, -0.15, -0.82), (0.8, 0.3, -0.5), 14),
        ("SW_S1_FOLLOW", (-0.45, 2.7, -1.0), (-0.9, -0.35, 0.25), (-0.1, 0.55, -0.8), 30),
        ("SW_S2_WIND", (-0.35, 3.7, -0.75), (-0.85, 0.35, 0.4), (0.2, 0.6, -0.75), 26),
        ("SW_S2_HIT", (0.45, 3.3, -1.45), (0.55, 0.05, -0.84), (-0.8, 0.2, -0.55), -10),
        ("SW_S2_FOLLOW", (1.2, 3.05, -0.55), (0.92, -0.05, 0.38), (-0.35, 0.3, 0.88), -30),
    ):
        pose, c = solve({}, fixed=left, at=at, fwd=unit(fwd), up=unit(up), torso=(-4, yaw, 0), torso_w=0.01,
                        clear=SWORD_POINTS, restarts=6)
        report(name, {}, pose)
        out[name] = with_head(pose)
    # block: the shield square in front (face forward, top up), the forearm level across the chest
    b_f, b_u = shield_frame((0.0, 0.0, -1.0))
    block, c = solve({}, hand="LeftHand", at=(0.32, 3.72, -1.15), fwd=b_f, up=b_u, torso=(-8, 4, 0), fixed=straight,
                     restarts=6)
    report("SH_BLOCK", {}, block, hand="LeftHand")
    out["SH_BLOCK"] = with_head({k: v for k, v in block.items() if k in LEFT or k == "UpperTorso"})
    bash_f, bash_u = shield_frame((0.15, 0.05, -1.0))
    bash, c = solve({}, hand="LeftHand", at=(0.2, 3.6, -1.8), fwd=bash_f, up=bash_u, torso=(-14, 24, 0), start=block,
                    near=block, near_w=0.02, fixed=straight, restarts=5)
    report("SH_BASH", {}, bash, hand="LeftHand")
    out["SH_BASH"] = with_head({k: v for k, v in bash.items() if k in LEFT or k == "UpperTorso"})
    wind, c = solve({}, hand="LeftHand", at=(0.05, 3.55, -0.85), fwd=b_f, up=b_u, torso=(-4, -14, 0), start=block,
                    near=block, near_w=0.02, fixed=straight, restarts=5)
    out["SH_BASH_WIND"] = with_head({k: v for k, v in wind.items() if k in LEFT or k == "UpperTorso"})


def crossbow(out):
    print("== Hand crossbow (right hand; the left under the fore-stock, then on the string and the bolt)")
    two = dict(other=XB_SUPPORT, other_axes={"-Y": (0, 0.3, -1.0)})
    hold, c = solve({}, at=(0.3, 3.42, -1.25), fwd=(0, 0, -1), up=(0, 1, 0), torso=(0, -22, 0), restarts=6, **two)
    report("XB_HOLD", {}, hold, other=XB_SUPPORT)
    out["XB_HOLD"] = with_head(hold)
    hold_b, _ = solve({}, at=(0.3, 3.39, -1.25), fwd=(0, 0, -1), up=(0, 1, 0), torso=(-2, -22, 0), start=hold, near=hold,
                      **two)
    out["XB_HOLD_B"] = with_head(hold_b)
    kick, _ = solve({}, at=(0.3, 3.5, -1.18), fwd=unit((0, 0.28, -1)), up=unit((0, 1, 0.28)), torso=(0, -22, 0),
                    start=hold, near=hold, near_w=0.05, **two)
    out["XB_KICK"] = {k: v for k, v in kick.items() if k in ARMS}
    # reload: muzzle down and canted so the left hand can work the string and the groove
    rl = dict(at=(0.42, 2.85, -0.95), fwd=unit((-0.2, -0.45, -0.88)), up=unit((-0.55, 0.8, -0.2)), torso=(-12, -10, 0))
    seq = [("XB_RL_STRING", dict(other=XB_STRING_REST, other_axes={"-Y": (0, 0, -1)})),
           ("XB_RL_PULL", dict(other=XB_NUT, other_axes={"-Y": (0, 0, -1)})),
           ("XB_RL_POUCH", dict(other_world=(-1.1, 2.35, -0.35))),
           ("XB_RL_SEAT", dict(other=XB_GROOVE, other_axes={"-Y": (0, 0.2, -1)})),
           ("XB_RL_PUSH", dict(other=(0.0, 0.38, 0.5), other_axes={"-Y": (0, 0.2, -1)}))]
    prev = None
    right_fixed = None
    for name, extra in seq:
        if right_fixed is None:
            pose, c = solve({}, restarts=6, **rl, **extra)
            right_fixed = {k: pose[k] for k in RIGHT}
            torso_fixed = pose["UpperTorso"]
        else:
            pose, c = solve({}, fixed={**right_fixed, "UpperTorso": torso_fixed}, at=rl["at"], fwd=rl["fwd"], up=rl["up"],
                            start=prev, near=prev, near_w=0.02, restarts=6, **extra)
        report(name, {}, pose, other=extra.get("other"), other_world=extra.get("other_world"))
        out[name] = with_head(pose, pitch=-18)
        prev = pose


def flintlocks(out):
    print("== Twin flintlocks (one in each hand)")
    up = (0, 1, 0)
    hold, c = solve({}, at=(0.62, 3.48, -1.62), fwd=unit((-0.06, 0, -1)), up=up,
                    other_frame=((-0.62, 3.48, -1.62), unit((0.06, 0, -1)), up), torso=(0, 0, 0), torso_w=0.02,
                    restarts=6)
    report("FL_HOLD", {}, hold)
    out["FL_HOLD"] = with_head(hold)
    hold_b, _ = solve({}, at=(0.62, 3.45, -1.62), fwd=unit((-0.06, 0, -1)), up=up,
                      other_frame=((-0.62, 3.45, -1.62), unit((0.06, 0, -1)), up), torso=(-2, 0, 0), torso_w=0.02,
                      start=hold, near=hold)
    out["FL_HOLD_B"] = with_head(hold_b)
    kick, _ = solve({}, at=(0.64, 3.58, -1.55), fwd=unit((-0.06, 0.32, -1)), up=unit((0, 1, 0.32)),
                    other_frame=((-0.62, 3.5, -1.6), unit((0.06, 0.08, -1)), up), torso=(0, 0, 0), torso_w=0.02,
                    start=hold, near=hold, near_w=0.05)
    out["FL_KICK"] = {k: v for k, v in kick.items() if k in ARMS}
    for name, r_at, r_f, r_u, l_at, l_f, l_u, ut in (
        ("FL_RL_UP", (0.55, 3.35, -0.85), (0.05, 1, 0.05), (0, 0, 1), (-0.55, 3.35, -0.85), (-0.05, 1, 0.05), (0, 0, 1),
         (-6, 0, 0)),
        ("FL_RL_TAP", (0.22, 3.25, -0.95), (-0.3, 1, -0.1), (0, 0.1, 1), (-0.3, 3.55, -0.9), (0.4, 0.9, 0), (0, 0, 1),
         (-10, 0, 0)),
        ("FL_RL_COCK", (0.6, 2.85, -0.95), (0.0, -0.5, -0.86), (0, 0.86, -0.5), (-0.6, 2.85, -0.95), (0.0, -0.5, -0.86),
         (0, 0.86, -0.5), (-8, 0, 0)),
    ):
        pose, c = solve({}, at=r_at, fwd=unit(r_f), up=r_u, other_frame=(l_at, unit(l_f), l_u), torso=ut, torso_w=0.02,
                        start=hold, near=hold, near_w=0.01, restarts=5)
        report(name, {}, pose)
        out[name] = with_head(pose, pitch=-12)


def throw(out):
    print("== Spell_Throw (left arm and torso)")
    for name, world, ut in (("SP_WIND", (-1.45, 4.55, 0.55), (4, 26, 0)), ("SP_RELEASE", (-0.35, 4.05, -1.85), (-8, -24, 0)),
                            ("SP_FOLLOW", (-0.05, 2.75, -1.2), (-14, -30, 0))):
        pose, c = solve({}, other_world=world, torso=ut, torso_w=0.02, restarts=6,
                        other_axes=None, fixed={k: (0, 0, 0) for k in RIGHT})
        tf = report(name, {}, pose, other_world=world)
        del tf
        out[name] = with_head({k: v for k, v in pose.items() if k in LEFT or k == "UpperTorso"})


def banner(out):
    print("== Banner_Plant (both hands on a pole, driven into the ground)")
    pole = dict(other=(0.0, 0.85, 0.0), other_axes={"-Y": (0, 1, 0)})
    for name, at, lt, ut in (("BN_RAISE", (0.15, 5.2, -0.85), (3, 0, 0, 0, 0.0, 0.0), (8, 0, 0)),
                             ("BN_HIT", (0.12, 3.25, -1.15), (-6, 0, 0, 0, -0.6, 0.12), (-18, 0, 0)),
                             ("BN_HOLD", (0.12, 3.2, -1.15), (-6, 0, 0, 0, -0.62, 0.12), (-20, 0, 0))):
        legs, gr, _c = legs_for(lt)
        body = {"LowerTorso": lt, **legs}
        pose, c = solve(body, at=at, fwd=(0, -1, 0), up=(0, 0, -1), torso=ut, torso_w=0.01, restarts=6, **pole)
        report(name, body, pose, other=pole["other"])
        full = with_head(pose, pitch=-6 if name != "BN_RAISE" else 8)
        full["LowerTorso"] = lt
        full.update(legs)
        print("    %s feet %s lowest %.3f" % (name, gr, lowest(full)))
        out[name] = full


def main():
    out = {}
    greatsword(out)
    bow(out)
    staff(out)
    sword_shield(out)
    crossbow(out)
    flintlocks(out)
    throw(out)
    banner(out)
    with open(OUT, "w") as fh:
        fh.write('"""GENERATED by blender/tools/ik_fantasy.py: joint angles (degrees of Roblox CFrame.Angles) for the\n'
                 'fantasy hero animations in anim_fantasy.py. Re-run the tool instead of editing by hand."""\n\n')
        for k, v in out.items():
            fh.write("%s = %r\n" % (k, v))
    print("\nWROTE", OUT)


if __name__ == "__main__":
    main()
_unused = (BOX, corners)
