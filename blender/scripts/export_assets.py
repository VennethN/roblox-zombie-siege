"""Stage 2: export props (FBX) and animations (rbxmx + Luau) from the .blend.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/export_assets.py

Animation data is read back from the Blender actions, so hand edits in Blender
are exported. Prints the round-trip error against anim_defs.py; when the
actions were edited by hand that error is expected to be non-zero.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import anim_defs  # noqa: E402
import anim_export  # noqa: E402
import common as C  # noqa: E402
import props  # noqa: E402


def main():
    C.ensure_dirs()
    report = {"models": {}, "animations": []}
    for name in props.BUILDERS:
        path = os.path.join(C.MODELS_DIR, name + ".fbx")
        parts = props.export_fbx(name, path)
        report["models"][name] = {"file": os.path.relpath(path, C.REPO_DIR), "parts": parts}
        print("FBX", name, parts)

    arm = bpy.data.objects["R15Rig"]
    results = anim_export.write_all(arm)
    for data in results:
        report["animations"].append({
            "name": data["name"], "length": data["length"], "loop": data["loop"],
            "priority": data["priority"], "keyed": data["keyed"], "keyframes": len(data["keyframes"]),
        })
    rot, pos, where = anim_export.round_trip_error(results, anim_defs.SPECS)
    report["round_trip"] = {"max_rotation_error_deg": rot, "max_position_error_studs": pos, "worst": where}
    with open(os.path.join(C.BUILD_DIR, "export_report.json"), "w") as fh:
        json.dump(report, fh, indent=1)
    print("ROUND_TRIP max_rot_err_deg=%.6f max_pos_err=%.6f at %s" % (rot, pos, where))
    print("EXPORT_OK models=%d animations=%d" % (len(report["models"]), len(results)))


if __name__ == "__main__":
    main()
