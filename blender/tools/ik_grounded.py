#!/usr/bin/env python3
"""Solve the contact poses of the grounded animations (plain Python + numpy + scipy).

    python3 blender/tools/ik_grounded.py

Writes blender/scripts/ik_poses_grounded.py (joint angles in degrees of Roblox CFrame.Angles, the format
of anim_defs.py) and prints a check line per pose. Same rig and conventions as ik_rifle.py / ik_classes.py:
rest orientations are identity, joints rotate about the docs/ASSET_CONTRACT.md pivots, a weapon's forward
axis is the hand's -Y and its up axis the hand's -Z, the grip point is the centre of the hand block.

Poses solved here:
  * the two-handed pistol hold (isosceles, at chest height): the left hand's block sits beside and a little
    under and ahead of the right one, fingers down and forward, palm against the right hand: it wraps it;
  * the pistol reload (left hand to the magazine well, the hip pouch, the slide), the pistol fire kick and
    the sprint carry;
  * crouch legs: LowerTorso 1.1 down with both feet flat on the ground (staggered), the crouch walk;
  * the bandage wrap (right hand circling the left forearm), the syringe jab into the thigh, the medkit
    kneel.
Weapon points come from blender/scripts/props_grounded.py (the P9 markers).
"""

import math
import os
import sys

import numpy as np
from scipy.optimize import minimize

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ik_classes import (BOX, PIVOT, angles, apply, corners, euler_xyz, fk, grip, inside_depth,  # noqa: E402
                        solve_kneel, weapon_frame, wpoint)

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts", "ik_poses_grounded.py")

# P9 points in its grip frame (s, f, u), from props_grounded.build_p9
P9_MAG_BASE = (0.0, -0.07, -0.27)      # bottom of the magazine (base plate)
P9_SLIDE_REAR = (0.0, -0.24, 0.33)     # rear of the slide (serrations)
P9_SIGHT = (0.0, -0.22, 0.445)

ARMS = ("RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand")
LEGS = ("RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot")


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def hand_axes(tf, hand):
    r, _ = tf[hand]
    return {"-Y": r @ np.array([0, -1.0, 0]), "-Z": r @ np.array([0, 0, -1.0]), "+X": r @ np.array([1.0, 0, 0])}


def unpack_arms(x):
    return {"RightUpperArm": tuple(x[0:3]), "RightLowerArm": (x[3], 0, 0), "RightHand": tuple(x[4:7]),
            "LeftUpperArm": tuple(x[7:10]), "LeftLowerArm": (x[10], 0, 0), "LeftHand": tuple(x[11:14])}


def pack_arms(a):
    return np.array(list(a["RightUpperArm"]) + [a["RightLowerArm"][0]] + list(a["RightHand"]) +
                    list(a["LeftUpperArm"]) + [a["LeftLowerArm"][0]] + list(a["LeftHand"]), float)


def rounded(pose):
    out = {}
    for k, v in pose.items():
        v = tuple(round(float(a), 1) for a in v)
        if k.endswith("LowerArm") or k.endswith("LowerLeg"):
            v = (v[0], 0.0, 0.0)
        out[k] = v
    return out


def solve_arms(body, *, right=None, fwd=None, up=None, left=None, left_gun=None, left_axes=None, left_axes_gun=None,
               right_fixed=None, left_fixed=None, start=None, near=None, near_w=0.5, seed=1, restarts=10,
               left_clear=0.08):
    """Arm angles over a fixed body pose.

    right: world point for the right grip; fwd/up: world directions of the gun (right hand -Y / -Z).
    left: world point for the left grip, or left_gun: (s, f, u) in the gun frame. left_axes: {axis: world dir}
    for the left hand ("-Y", "-Z", "+X"); left_axes_gun: the same in gun coordinates (s, f, u).
    right_fixed: keep the right arm at these angles. near: stay close to these angles (between keys).
    """
    rng = np.random.default_rng(seed)
    fwd_t = unit(fwd) if fwd is not None else None
    up_t = None
    if up is not None:
        up_t = np.asarray(up, float)
        if fwd_t is not None:
            up_t = up_t - fwd_t * up_t.dot(fwd_t)
        up_t = unit(up_t)
    fixed = pack_arms({**right_fixed, "LeftUpperArm": (0, 0, 0), "LeftLowerArm": (0, 0, 0),
                       "LeftHand": (0, 0, 0)})[:7] if right_fixed else None
    near_r = {k: angles(v) for k, v in near.items()} if near else None
    lfixed = pack_arms({"RightUpperArm": (0, 0, 0), "RightLowerArm": (0, 0, 0), "RightHand": (0, 0, 0),
                        **left_fixed})[7:] if left_fixed else None

    def full(x):
        if fixed is not None:
            x = np.concatenate([fixed, x[7:]])
        if lfixed is not None:
            x = np.concatenate([x[:7], lfixed])
        return x

    def cost(x):
        x = full(x)
        p = dict(body)
        p.update(unpack_arms(x))
        tf = fk(p)
        frame = weapon_frame(tf)
        g, wf, wu, ws = frame
        c = 0.0
        if fwd_t is not None:
            c += 300 * np.sum((wf - fwd_t) ** 2)
        if up_t is not None:
            c += 300 * np.sum((wu - up_t) ** 2)
        if right is not None:
            c += 60 * np.sum((g - np.asarray(right)) ** 2)
        lg = grip(tf, "LeftHand")
        if left is not None:
            c += 200 * np.sum((lg - np.asarray(left)) ** 2)
        if left_gun is not None:
            c += 200 * np.sum((lg - wpoint(frame, left_gun)) ** 2)
        ax = hand_axes(tf, "LeftHand")
        for k, d in (left_axes or {}).items():
            c += 25 * np.sum((ax[k] - unit(d)) ** 2)
        for k, (s, f, u) in (left_axes_gun or {}).items():
            d = unit(s * ws + f * wf + u * wu)
            c += 25 * np.sum((ax[k] - d) ** 2)
        c += 200 * inside_depth(tf, "UpperTorso", lg, left_clear) ** 2
        c += 200 * inside_depth(tf, "UpperTorso", grip(tf, "RightHand"), 0.08) ** 2
        for side in ("Right", "Left"):
            el = apply(tf[side + "LowerArm"], PIVOT[side + "LowerArm"])
            c += 200 * inside_depth(tf, "UpperTorso", el, 0.25) ** 2
        for el in (x[3], x[10]):
            if el < 5:
                c += 0.03 * (5 - el) ** 2
            if el > 145:
                c += 0.03 * (el - 145) ** 2
        c += 0.0005 * np.sum(x[4:7] ** 2) + 0.0005 * np.sum(x[11:14] ** 2) + 0.0001 * (x[1] ** 2 + x[8] ** 2)
        if near_r:
            for k in (ARMS if fixed is None else ARMS[3:]) if lfixed is None else ARMS[:3]:
                c += near_w * np.sum((angles(p[k]) - near_r[k]) ** 2)
        return c

    best = None
    for i in range(1 if start else restarts):
        if start:
            x0 = pack_arms(start)
        else:
            x0 = rng.uniform(-60, 60, 14)
            x0[0], x0[7] = rng.uniform(20, 100), rng.uniform(20, 100)
            x0[3], x0[10] = rng.uniform(20, 110), rng.uniform(20, 110)
        if fixed is not None:
            x0[:7] = fixed
        if lfixed is not None:
            x0[7:] = lfixed
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 8000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    arms = rounded(unpack_arms(full(best[1])))
    return arms, best[0]


def report_arms(name, body, arms, left_gun=None, left=None):
    p = dict(body)
    p.update(arms)
    tf = fk(p)
    frame = weapon_frame(tf)
    g, wf, wu, ws = frame
    lg = grip(tf, "LeftHand")
    err = ""
    if left_gun is not None:
        err = " left_err=%.3f" % np.linalg.norm(lg - wpoint(frame, left_gun))
    if left is not None:
        err = " left_err=%.3f" % np.linalg.norm(lg - np.asarray(left))
    print("  %-16s grip=%s fwd=%s up=%s%s" % (name, np.round(g, 2), np.round(wf, 2), np.round(wu, 2), err))
    return tf


# ---------------------------------------------------------------------------
# Legs
# ---------------------------------------------------------------------------

def solve_legs(lt, feet, flat=True, seed=3, restarts=8, knee_out=0.0, toe=None):
    """Leg angles under a LowerTorso pose so each ankle is at the given world point with the sole flat
    (or toe-down by `toe` degrees for the given side). feet: {"Right": (x, y, z), "Left": (...)}."""
    rng = np.random.default_rng(seed)

    def legs_of(x):
        return {"RightUpperLeg": (x[0], x[1], x[2]), "RightLowerLeg": (x[3], 0, 0), "RightFoot": (x[4], 0, 0),
                "LeftUpperLeg": (x[5], x[6], x[7]), "LeftLowerLeg": (x[8], 0, 0), "LeftFoot": (x[9], 0, 0)}

    def cost(x):
        p = {"LowerTorso": lt}
        p.update(legs_of(x))
        tf = fk(p)
        c = 0.0
        for side, target in feet.items():
            ankle = apply(tf[side + "Foot"], PIVOT[side + "Foot"])
            c += 200 * np.sum((ankle - np.asarray(target)) ** 2)
            r = tf[side + "Foot"][0]
            want = 0.0 if not toe or side not in toe else toe[side]
            fwd = r @ np.array([0, 0, -1.0])
            pitch = math.degrees(math.atan2(fwd[1], -fwd[2]))
            if flat or (toe and side in toe):
                c += 0.05 * (pitch + want) ** 2
            c += 2 * (r @ np.array([1.0, 0, 0]))[1] ** 2                 # no roll
        for v in (x[3], x[8]):
            if v > 0:
                c += 0.05 * v ** 2                                         # knees only bend backwards
        c += 0.0005 * (x[1] ** 2 + x[2] ** 2 + x[6] ** 2 + x[7] ** 2)
        if knee_out:
            c += 0.002 * ((x[2] - knee_out) ** 2 + (x[7] + knee_out) ** 2)
        for part in ("RightFoot", "LeftFoot", "RightLowerLeg", "LeftLowerLeg"):
            c += 200 * np.sum(np.minimum(corners(tf, part)[:, 1], 0.0) ** 2)
        return c

    best = None
    for _ in range(restarts):
        x0 = np.array([rng.uniform(20, 80), 0, 0, rng.uniform(-130, -60), rng.uniform(0, 60),
                       rng.uniform(20, 80), 0, 0, rng.uniform(-130, -60), rng.uniform(0, 60)], float)
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 8000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    return rounded(legs_of(best[1])), best[0]


def ground(pose, parts=("RightFoot", "LeftFoot", "RightLowerLeg", "LeftLowerLeg")):
    tf = fk(pose)
    return {p: round(float(corners(tf, p)[:, 1].min()), 3) for p in parts}


def lowest(pose):
    tf = fk(pose)
    return min(float(corners(tf, p)[:, 1].min()) for p in BOX)


def solve_ground(pose, free, contacts=(), targets=None, ref_w=0.002, seed=4, restarts=6, lt_y=False):
    """Adjust the joints in `free` of a full-body pose so the parts in `contacts` rest on the ground (their
    lowest corner at y = 0) and no part goes below it, staying close to the given pose.
    targets: {(part, local point): world point} soft targets. lt_y: also move LowerTorso up/down."""
    rng = np.random.default_rng(seed)
    base = {k: tuple(v) for k, v in pose.items()}
    x_ref = []
    for j in free:
        x_ref += list(base.get(j, (0, 0, 0))[:3])
    if lt_y:
        x_ref.append(base["LowerTorso"][4])
    x_ref = np.array(x_ref, float)

    def pose_of(x):
        p = dict(base)
        for i, j in enumerate(free):
            v = list(x[3 * i:3 * i + 3])
            if j.endswith("LowerLeg") or j.endswith("LowerArm"):
                v = [v[0], 0.0, 0.0]
            p[j] = tuple(v) + tuple(base.get(j, (0, 0, 0, 0, 0, 0))[3:6]) if j == "LowerTorso" else tuple(v)
        if lt_y:
            lt = list(p["LowerTorso"]) + [0.0] * (6 - len(p["LowerTorso"]))
            lt[4] = x[-1]
            p["LowerTorso"] = tuple(lt)
        return p

    def cost(x):
        p = pose_of(x)
        tf = fk(p)
        c = ref_w * np.sum((x - x_ref) ** 2)
        for part in BOX:
            lo = float(corners(tf, part)[:, 1].min())
            if lo < 0:
                c += 300 * lo * lo
        for part in contacts:
            lo = float(corners(tf, part)[:, 1].min())
            c += 100 * lo * lo
        for (part, local), world in (targets or {}).items():
            c += 40 * np.sum((apply(tf[part], np.asarray(local)) - np.asarray(world)) ** 2)
        return c

    best = None
    for k in range(restarts):
        x0 = x_ref + (rng.normal(0, 8, len(x_ref)) if k else 0)
        if lt_y and k:
            x0[-1] = x_ref[-1]
        res = minimize(cost, x0, method="L-BFGS-B", options={"maxiter": 6000})
        if best is None or res.fun < best[0]:
            best = (res.fun, res.x)
    p = pose_of(best[1])
    return {j: tuple(round(float(a), 2 if j == "LowerTorso" else 1) for a in p[j]) for j in list(free) +
            (["LowerTorso"] if lt_y else [])}, best[0]


# ---------------------------------------------------------------------------
# Poses
# ---------------------------------------------------------------------------

def main():
    out = {}
    print("== Pistol (P9): isosceles hold at chest height, left hand wrapping the right")
    p_ut, p_hd = (-6.0, 0.0, 0.0), (3.0, 0.0, 0.0)
    body = {"UpperTorso": p_ut, "Head": p_hd}
    FWD, UP = (0, 0, -1), (0, 1, 0)
    # Left hand block beside the right one, a little lower and ahead; fingers (-Y) forward and down,
    # palm (+X of the left hand) against the right hand.
    wrap = dict(left_gun=(-0.46, 0.06, -0.12), left_axes_gun={"-Y": (0.15, 1.0, -0.55), "+X": (1.0, 0.0, -0.25)})
    hold, c = solve_arms(body, right=(0.12, 3.42, -1.02), fwd=FWD, up=UP, **wrap)
    report_arms("PISTOL_HOLD", body, hold, wrap["left_gun"])
    out["P_TORSO"] = {"UpperTorso": p_ut, "Head": p_hd}
    out["P_HOLD"] = hold
    breath, _ = solve_arms({"UpperTorso": (-7.2, 0, 0), "Head": (4.2, 0, 0)}, right=(0.12, 3.4, -1.02), fwd=FWD,
                           up=UP, start=hold, near=hold, **wrap)
    out["P_HOLD_B"] = breath
    # Fire: both forearms kick up a little (arms only, the torso stays from the hold)
    kick, _ = solve_arms(body, right=(0.12, 3.5, -0.96), fwd=(0, 0.26, -1), up=(0, 1, 0.26), start=hold, near=hold,
                         near_w=0.05, **wrap)
    report_arms("PISTOL_KICK", body, kick, wrap["left_gun"])
    out["P_KICK"] = kick

    # Reload: gun in close, canted; left hand drops the magazine, takes one from the left hip, seats it, racks.
    rl_body = {"UpperTorso": (-8.0, -14.0, 0.0), "Head": (-16.0, 13.0, 0.0)}
    rl = dict(right=(-0.05, 3.22, -0.82), fwd=(-0.2, 0.3, -1.0), up=(-0.45, 1.0, 0.2))
    rl_in, _ = solve_arms(rl_body, left=(-0.75, 3.05, -0.72), left_axes={"-Y": (0.2, -1, -0.3)}, near=hold, near_w=0.1,
                          **rl)
    report_arms("RL_DROP", rl_body, rl_in, left=(-0.75, 3.05, -0.72))
    right_rl = {k: rl_in[k] for k in ARMS[:3]}
    pouch = (-0.95, 2.35, -0.62)
    rl_pouch, _ = solve_arms(rl_body, right_fixed=right_rl, left=pouch, left_axes={"-Y": (0, -1, -0.2)}, start=rl_in,
                             near=rl_in, near_w=0.05)
    report_arms("RL_POUCH", rl_body, rl_pouch, left=pouch)
    rl_bring, _ = solve_arms(rl_body, right_fixed=right_rl, left_gun=(P9_MAG_BASE[0], P9_MAG_BASE[1], P9_MAG_BASE[2] - 0.3),
                             start=rl_pouch, near=rl_pouch, near_w=0.02, left_clear=-0.2)
    report_arms("RL_BRING", rl_body, rl_bring, (P9_MAG_BASE[0], P9_MAG_BASE[1], P9_MAG_BASE[2] - 0.3))
    rl_seat, _ = solve_arms(rl_body, right_fixed=right_rl, left_gun=(P9_MAG_BASE[0], P9_MAG_BASE[1], P9_MAG_BASE[2] - 0.16),
                            start=rl_bring, near=rl_bring, near_w=0.02, left_clear=-0.2)
    report_arms("RL_SEAT", rl_body, rl_seat, (P9_MAG_BASE[0], P9_MAG_BASE[1], P9_MAG_BASE[2] - 0.16))
    rack_at = (P9_SLIDE_REAR[0] - 0.05, P9_SLIDE_REAR[1] + 0.05, P9_SLIDE_REAR[2] + 0.22)
    rl_grab, _ = solve_arms(rl_body, right_fixed=right_rl, left_gun=rack_at, left_axes_gun={"-Y": (0.2, 0.3, -1.0)},
                            start=rl_seat, near=rl_seat, near_w=0.05)
    report_arms("RL_GRAB", rl_body, rl_grab, rack_at)
    rack_to = (rack_at[0] - 0.1, rack_at[1] - 0.32, rack_at[2])
    rl_rack, _ = solve_arms(rl_body, right_fixed=right_rl, left_gun=rack_to, left_axes_gun={"-Y": (0.2, 0.3, -1.0)},
                            start=rl_grab, near=rl_grab, near_w=0.05)
    report_arms("RL_RACK", rl_body, rl_rack, rack_to)
    out.update({"P_RL_BODY": rl_body, "P_RL_DROP": rl_in, "P_RL_POUCH": rl_pouch, "P_RL_BRING": rl_bring,
                "P_RL_SEAT": rl_seat, "P_RL_GRAB": rl_grab, "P_RL_RACK": rl_rack})

    # Sprint: pistol low and close to the chest, muzzle down; the left arm swings free (authored in anim_grounded).
    sp_body = {"UpperTorso": (-10.0, 0.0, 0.0), "Head": (8.0, 0.0, 0.0)}
    sprint_r, _ = solve_arms(sp_body, right=(0.45, 3.05, -0.62), fwd=(-0.25, -0.8, -0.55), up=(-0.1, 0.55, -0.83),
                             left=(-1.3, 2.6, -0.6), near=hold, near_w=0.05)
    report_arms("PISTOL_SPRINT", sp_body, sprint_r)
    out["P_SPRINT_BODY"] = sp_body
    out["P_SPRINT_R"] = {k: sprint_r[k] for k in ARMS[:3]}

    print("\n== Crouch: LowerTorso 1.1 down, both soles flat, left foot ahead")
    crouch_lt = (0.0, 0.0, 0.0, 0.0, -1.1, 0.3)
    feet = {"Right": (0.56, 0.3, -0.12), "Left": (-0.56, 0.3, -0.6)}
    legs, c = solve_legs(crouch_lt, feet, knee_out=6.0)
    pose = {"LowerTorso": crouch_lt}
    pose.update(legs)
    print("  CROUCH legs %s cost %.4f ground %s" % (legs, c, ground(pose)))
    out["CROUCH_LT"] = crouch_lt
    out["CROUCH_LEGS"] = legs
    lt_b = (0.0, 0.0, 0.0, 0.0, -1.13, 0.3)
    legs_b, _ = solve_legs(lt_b, feet, knee_out=6.0)
    out["CROUCH_LEGS_B"] = legs_b
    out["CROUCH_LT_B"] = lt_b
    # Crouch walk: four keys (left contact, passing, right contact, passing), stride about 1.4 studs.
    walk = {}
    for name, lt, f in (
        ("CW_L", (0, 4, 0, 0, -1.1, 0.3), {"Right": (0.56, 0.3, 0.02), "Left": (-0.56, 0.3, -0.82)}),
        ("CW_PASS_R", (0, 0, 0, 0, -1.04, 0.3), {"Right": (0.56, 0.44, -0.42), "Left": (-0.56, 0.3, -0.4)}),
        ("CW_R", (0, -4, 0, 0, -1.1, 0.3), {"Right": (0.56, 0.3, -0.82), "Left": (-0.56, 0.3, 0.02)}),
        ("CW_PASS_L", (0, 0, 0, 0, -1.04, 0.3), {"Right": (0.56, 0.3, -0.4), "Left": (-0.56, 0.44, -0.42)}),
    ):
        lg_, c = solve_legs(lt, f, knee_out=5.0, toe=None)
        p = {"LowerTorso": lt}
        p.update(lg_)
        walk[name] = {"LowerTorso": lt, **lg_}
        print("  %-10s ground %s cost %.4f" % (name, ground(p), c))
    out["CROUCH_WALK"] = walk

    print("\n== Use_Bandage: right hand circling the left forearm")
    bd_body = {"UpperTorso": (-10.0, 24.0, 0.0), "Head": (-22.0, -18.0, 0.0)}
    la, _ = solve_arms(bd_body, left=(0.3, 3.15, -1.15), left_axes={"-Y": (1.0, 0.1, -0.25)}, right=(1.3, 2.2, -0.3),
                       restarts=12)
    left_arm = {k: la[k] for k in ARMS[3:]}
    p = dict(bd_body)
    p.update(left_arm)
    p.update({"RightUpperArm": (0, 0, 0), "RightLowerArm": (0, 0, 0), "RightHand": (0, 0, 0)})
    tf = fk(p)
    fa_c = apply(tf["LeftLowerArm"], np.array([-1.5, 2.4, 0.0]))      # forearm middle (world)
    fa_ax = unit(tf["LeftLowerArm"][0] @ np.array([0, -1.0, 0]))       # along the forearm
    n1 = unit(np.cross(fa_ax, [0, 1, 0]))
    n2 = unit(np.cross(n1, fa_ax))
    print("  forearm centre %s axis %s" % (np.round(fa_c, 2), np.round(fa_ax, 2)))
    wraps = []
    prev = None
    for k, a in enumerate((0, -90, -180, -90, 0, -90)):            # top, front, under, front, top, front
        r = math.radians(a)
        target = fa_c + 0.58 * (math.cos(r) * n2 + math.sin(r) * n1) + fa_ax * (0.1 * k - 0.25)
        arms, c = solve_arms(bd_body, right=target, left_fixed=left_arm, start=prev, near=prev, near_w=0.05,
                             restarts=10)
        wraps.append(arms)
        prev = arms
    # keep the left arm fixed exactly
    fixed_wraps = []
    for arms in wraps:
        a = dict(arms)
        a.update(left_arm)
        fixed_wraps.append(a)
    out["BD_BODY"] = bd_body
    out["BD_LEFT"] = left_arm
    out["BD_WRAPS"] = [{k: v for k, v in a.items() if k.startswith("Right")} for a in fixed_wraps]
    for i, a in enumerate(fixed_wraps):
        q = dict(bd_body)
        q.update(a)
        t2 = fk(q)
        print("  wrap %d right hand at %s" % (i, np.round(grip(t2, "RightHand"), 2)))

    print("\n== Use_Syringe: jab into the right thigh")
    sy_body = {"UpperTorso": (-32.0, 8.0, 0.0), "Head": (-12.0, 0.0, 0.0)}
    thigh = np.array([0.98, 1.88, -0.42])
    jab, c = solve_arms(sy_body, right=thigh, fwd=(-0.2, -0.75, 0.6), left=(-0.95, 1.95, -0.55), restarts=12)
    report_arms("SY_JAB", sy_body, jab, left=(-0.95, 1.95, -0.55))
    raise_, _ = solve_arms(sy_body, right=thigh + np.array([0.15, 0.75, -0.3]), fwd=(-0.2, -0.75, 0.6),
                           left=(-0.95, 2.05, -0.55), start=jab, near=jab, near_w=0.05)
    out["SY_BODY"] = sy_body
    out["SY_JAB"] = jab
    out["SY_RAISE"] = raise_

    print("\n== Use_Medkit: kneeling on the right knee, working on the left arm and the chest")
    mk_lt = (-8.0, 0.0, 0.0, 0.0, -0.95, 0.0)
    kneel, c = solve_kneel(mk_lt, front_z=-0.85)
    kp = {"LowerTorso": mk_lt}
    kp.update(kneel)
    print("  kneel legs %s ground %s" % (kneel, ground(kp)))
    mk_body = {"LowerTorso": mk_lt, "UpperTorso": (-14.0, 10.0, 0.0), "Head": (-20.0, -6.0, 0.0)}
    mk_body.update(kneel)
    la, _ = solve_arms(mk_body, left=(0.25, 2.45, -1.25), left_axes={"-Y": (1.0, 0.0, -0.3)}, right=(1.1, 2.0, -0.5),
                       restarts=12)
    mk_left = {k: la[k] for k in ARMS[3:]}
    q = dict(mk_body)
    q.update(mk_left)
    q.update({"RightUpperArm": (0, 0, 0), "RightLowerArm": (0, 0, 0), "RightHand": (0, 0, 0)})
    tfm = fk(q)
    left_upper = apply(tfm["LeftLowerArm"], np.array([-1.5, 2.75, -0.62]))      # top face of the forearm
    left_fore = apply(tfm["LeftLowerArm"], np.array([-1.5, 2.3, -0.62]))
    chest = apply(tfm["UpperTorso"], np.array([-0.25, 3.0, -0.95]))
    mk = {}
    prev = None
    for name, target in (("MK_ARM", left_fore), ("MK_ARM2", left_upper), ("MK_CHEST", chest),
                         ("MK_CHEST2", chest + np.array([0.25, -0.25, 0.0]))):
        arms, c = solve_arms(mk_body, right=target, left_fixed=mk_left, start=prev, near=prev, near_w=0.05, restarts=10)
        mk[name] = {k: v for k, v in arms.items() if k.startswith("Right")}
        prev = arms
        qq = dict(mk_body)
        qq.update(arms)
        print("  %-9s right hand %s (target %s)" % (name, np.round(grip(fk(qq), "RightHand"), 2), np.round(target, 2)))
    out["MK_LT"] = mk_lt
    out["MK_LEGS"] = kneel
    out["MK_BODY"] = {"UpperTorso": mk_body["UpperTorso"], "Head": mk_body["Head"]}
    out["MK_LEFT"] = mk_left
    out.update(mk)

    print("\n== Slide: leaning back on the ground, right leg out, left leg tucked under it")
    sl = {"LowerTorso": (32.0, 0.0, 0.0, 0.0, -1.6, 0.25), "UpperTorso": (-12.0, 0.0, 0.0), "Head": (-16.0, 0.0, 0.0),
          "RightUpperLeg": (56.0, 0.0, 4.0), "RightLowerLeg": (-6.0, 0.0, 0.0), "RightFoot": (-18.0, 0.0, 0.0),
          "LeftUpperLeg": (52.0, -60.0, -30.0), "LeftLowerLeg": (-100.0, 0.0, 0.0), "LeftFoot": (10.0, 0.0, 0.0),
          "RightUpperArm": (55.0, 0.0, 22.0), "RightLowerArm": (35.0, 0.0, 0.0), "LeftUpperArm": (-35.0, 0.0, -28.0),
          "LeftLowerArm": (12.0, 0.0, 0.0)}
    legs_free = ("RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot")
    slide, c = solve_ground(sl, legs_free + ("LeftUpperArm",), contacts=("RightUpperLeg", "LeftLowerLeg", "LowerTorso"),
                            targets={("LeftFoot", tuple(PIVOT["LeftFoot"])): (0.25, 0.25, -0.75)}, lt_y=True)
    p = dict(sl)
    p.update(slide)
    print("  SLIDE %s cost %.4f lowest %.3f ground %s" % (slide, c, lowest(p), ground(p)))
    out["SLIDE"] = slide

    for name, pose, contacts in (
        ("SLIDE_IN", {"LowerTorso": (14.0, 0.0, 0.0, 0.0, -0.62, 0.1), "UpperTorso": (-6.0, 0.0, 0.0),
                      "RightUpperLeg": (52.0, 0.0, 0.0), "RightLowerLeg": (-30.0, 0.0, 0.0), "RightFoot": (-10.0, 0.0, 0.0),
                      "LeftUpperLeg": (40.0, 0.0, 0.0), "LeftLowerLeg": (-62.0, 0.0, 0.0), "LeftFoot": (22.0, 0.0, 0.0)},
         ("LeftFoot",)),
        ("SLIDE_OUT", {"LowerTorso": (10.0, 0.0, 0.0, 0.0, -0.72, 0.15), "UpperTorso": (-14.0, 0.0, 0.0),
                       "RightUpperLeg": (62.0, 0.0, 0.0), "RightLowerLeg": (-62.0, 0.0, 0.0), "RightFoot": (0.0, 0.0, 0.0),
                       "LeftUpperLeg": (60.0, 0.0, 0.0), "LeftLowerLeg": (-100.0, 0.0, 0.0), "LeftFoot": (40.0, 0.0, 0.0)},
         ("RightFoot", "LeftFoot")),
    ):
        sol, c = solve_ground(pose, legs_free, contacts=contacts, lt_y=True)
        q = dict(pose)
        q.update(sol)
        print("  %s %s lowest %.3f ground %s" % (name, sol, lowest(q), ground(q)))
        out[name] = sol

    print("\n== Shellback_Curl: kneeling ball, back up, arms round the head")
    cu = {"LowerTorso": (-55.0, 0.0, 0.0, 0.0, -1.35, 0.3), "UpperTorso": (-38.0, 0.0, 0.0), "Head": (-35.0, 0.0, 0.0),
          "RightUpperLeg": (130.0, 0.0, 6.0), "RightLowerLeg": (-140.0, 0.0, 0.0), "RightFoot": (40.0, 0.0, 0.0),
          "LeftUpperLeg": (130.0, 0.0, -6.0), "LeftLowerLeg": (-140.0, 0.0, 0.0), "LeftFoot": (40.0, 0.0, 0.0),
          "RightUpperArm": (120.0, 0.0, -35.0), "RightLowerArm": (125.0, 0.0, 0.0),
          "LeftUpperArm": (120.0, 0.0, 35.0), "LeftLowerArm": (125.0, 0.0, 0.0)}
    curl, c = solve_ground(cu, legs_free + ("RightUpperArm", "LeftUpperArm"),
                           contacts=("RightLowerLeg", "LeftLowerLeg", "RightFoot", "LeftFoot"), lt_y=True)
    p = dict(cu)
    p.update(curl)
    print("  CURL %s cost %.4f lowest %.3f ground %s" % (curl, c, lowest(p), ground(p)))
    out["CURL"] = curl

    with open(OUT, "w") as fh:
        fh.write('"""GENERATED by blender/tools/ik_grounded.py: joint angles (degrees of Roblox CFrame.Angles) for the\n'
                 'grounded animations in anim_grounded.py. Re-run the tool instead of editing by hand."""\n\n')
        for k, v in out.items():
            fh.write("%s = %r\n" % (k, v))
    print("\nWROTE", OUT)


if __name__ == "__main__":
    main()
