#!/usr/bin/env python3
"""Check the fantasy hero animations against the ground (plain Python + numpy, no Blender).

    python3 blender/tools/check_fantasy_anims.py [Name ...]

For every key of the animations in blender/scripts/anim_fantasy.py (resolved the way anim_author.py does: a joint
missing from a key keeps its previous value), prints the lowest point of the feet, the shins and of the whole
body. Full animations should keep both feet on the ground (lowest corner within 0.12 of y = 0) and nothing below
it; the Upper and Arms animations leave the legs to whatever else is playing.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "scripts"))

import anim_defs  # noqa: E402
import anim_fantasy  # noqa: E402
from ik_classes import BOX, corners, fk  # noqa: E402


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
        if spec["name"] not in anim_fantasy.FANTASY or (names and spec["name"] not in names):
            continue
        kind = spec["keys_kind"]
        print("%s (%s, %s)" % (spec["name"], kind, spec["priority"]))
        if kind != "Full":
            print("  legs not keyed")
            continue
        for t, pose in resolved(spec):
            tf = fk(pose)
            low = {p: float(corners(tf, p)[:, 1].min()) for p in ("RightFoot", "LeftFoot", "RightLowerLeg", "LeftLowerLeg")}
            body = min(float(corners(tf, p)[:, 1].min()) for p in BOX)
            feet = max(low["RightFoot"], low["LeftFoot"])
            flag = ""
            if body < -0.12 or feet > 0.12:
                flag = "  <-- check"
                bad += 1
            print("  t=%.3f  feet R %.3f L %.3f  shins R %.2f L %.2f  lowest %.3f%s" % (
                t, low["RightFoot"], low["LeftFoot"], low["RightLowerLeg"], low["LeftLowerLeg"], body, flag))
    print("CHECKED, %d keys to look at" % bad)
    return bad


if __name__ == "__main__":
    sys.exit(1 if main(sys.argv[1:]) else 0)
