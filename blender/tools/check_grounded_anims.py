#!/usr/bin/env python3
"""Check the grounded animations against the ground (plain Python + numpy, no Blender).

    python3 blender/tools/check_grounded_anims.py [Name ...]

For every key of the animations in blender/scripts/anim_grounded.py (resolved the way anim_author.py does:
a joint missing from a key keeps its previous value), prints the lowest point of the feet, the shins and of
the whole body. Full and Legs animations should keep the lowest point near 0 (feet on the ground, nothing
below it); the walk and run cycles show which foot is planted.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "scripts"))

import types  # noqa: E402

# anim_defs imports nothing from Blender, but its package neighbours do: stub mathutils-free import path.
import anim_defs  # noqa: E402
import anim_grounded  # noqa: E402,F401
from ik_classes import BOX, corners, fk  # noqa: E402

KEY_SETS = {
    "Arms": ["RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand"],
    "Upper": ["UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm",
              "LeftHand"],
    "Legs": ["LowerTorso", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"],
}


def resolved(spec):
    current = {}
    out = []
    for t, pose in spec["keys"]:
        for j, v in pose.items():
            if not j.startswith("_"):
                current[j] = v
        out.append((t, dict(current)))
    return out


def main(names):
    bad = 0
    for spec in anim_defs.SPECS:
        if spec["name"] not in anim_grounded.GROUNDED or (names and spec["name"] not in names):
            continue
        kind = spec["keys_kind"]
        print("%s (%s, %s)" % (spec["name"], kind, spec["priority"]))
        for t, pose in resolved(spec):
            tf = fk(pose)
            low = {p: float(corners(tf, p)[:, 1].min()) for p in ("RightFoot", "LeftFoot", "RightLowerLeg", "LeftLowerLeg")}
            body = min(float(corners(tf, p)[:, 1].min()) for p in BOX)
            feet = min(low["RightFoot"], low["LeftFoot"])
            flag = ""
            if kind in ("Full", "Legs") and (body < -0.12 or feet > 0.2):
                flag = "  <-- check"
                bad += 1
            print("  t=%.3f  feet R %.2f L %.2f  shins R %.2f L %.2f  lowest %.2f%s" % (
                t, low["RightFoot"], low["LeftFoot"], low["RightLowerLeg"], low["LeftLowerLeg"], body, flag))
    print("CHECKED, %d keys to look at" % bad)


if __name__ == "__main__":
    main(sys.argv[1:])
