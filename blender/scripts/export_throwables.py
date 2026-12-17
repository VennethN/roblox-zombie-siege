"""Export the fantasy throwables from blender/build/throwables_assets.blend (build_throwables.py):

    blender -b blender/build/throwables_assets.blend -P blender/scripts/export_throwables.py

writes assets/models/<Name>.fbx for each (a file whose content is unchanged keeps its bytes, so
tools/upload_assets.py doesn't upload it again) and blender/build/throwables_styles.json (each part's colour, Roblox
material and material key: what export_assets.py writes into src/shared/Generated/ModelStyles.luau when the full
pipeline runs, and what AssetLoader's stand-in colours copy) with the sizes and triangle counts. Prints one line per
model: its status, size against the contract size of the model it replaces, triangles and parts.
"""

import json
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from mathutils import Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402  (first: it imports every builder module in order)
import export_assets as EA  # noqa: E402
import props_grounded as PG  # noqa: E402
import throwables_fantasy as TF  # noqa: E402


def extent(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def main():
    report = {}
    with tempfile.TemporaryDirectory() as tmpdir:
        for name in TF.THROWABLE_BUILDERS:
            if not props.prop_objects(name):
                continue
            path, parts, status = EA.export_model(name, tmpdir)
            objs = [o for o in props.prop_objects(name) if o.name.split("__", 1)[1] not in props.MARKER_NAMES]
            styles = EA.model_styles(name)
            lo, hi = extent(objs)
            size = hi - lo
            old, contract = TF.REPLACES[name]
            report[name] = {
                "file": os.path.relpath(path, C.REPO_DIR), "status": status, "triangles": PG.tri_count(objs),
                "parts": sorted(parts), "replaces": old,
                "size": [round(size.x, 3), round(size.y, 3), round(size.z, 3)],
                "centre": [round((lo.x + hi.x) / 2, 3), round((lo.y + hi.y) / 2, 3), round((lo.z + hi.z) / 2, 3)],
                "styles": {k: [list(v[0]), v[1], v[2]] for k, v in styles.items()},
            }
            print("FBX %-18s %-10s longest %.3f (contract %.2f, was %s)  %5d tris  %s" % (
                name, status.split(" ")[0], max(size), contract, old, PG.tri_count(objs), ", ".join(parts)))
    with open(os.path.join(C.BUILD_DIR, "throwables_styles.json"), "w") as fh:
        json.dump(report, fh, indent=1, sort_keys=True)
    print("THROWABLES_EXPORT_OK %d" % len(report))


if __name__ == "__main__":
    main()
