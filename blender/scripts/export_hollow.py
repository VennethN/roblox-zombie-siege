"""Export the Hollow's sets from blender/build/hollow_assets.blend (build_hollow.py):

    blender -b blender/build/hollow_assets.blend -P blender/scripts/export_hollow.py

writes assets/models/<Name>.fbx for each set (a file whose content is unchanged keeps its bytes, so
tools/upload_assets.py doesn't upload it again) and blender/build/hollow_styles.json (each part's colour, Roblox
material and material key: what export_assets.py writes into src/shared/Generated/ModelStyles.luau when the full
pipeline runs) with the triangle counts.
"""

import json
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import common as C  # noqa: E402
import props  # noqa: E402  (first: it imports every builder module in order)
import export_assets as EA  # noqa: E402
import hollow_grounded as HG  # noqa: E402
import props_grounded as PG  # noqa: E402


def main():
    report = {}
    with tempfile.TemporaryDirectory() as tmpdir:
        for name in HG.HOLLOW_BUILDERS:
            if not props.prop_objects(name):
                continue
            path, parts, status = EA.export_model(name, tmpdir)
            objs = [o for o in props.prop_objects(name) if o.name.split("__", 1)[1] not in props.MARKER_NAMES]
            styles = EA.model_styles(name)
            report[name] = {
                "file": os.path.relpath(path, C.REPO_DIR), "status": status, "triangles": PG.tri_count(objs),
                "parts": sorted(parts),
                "styles": {k: [list(v[0]), v[1], v[2]] for k, v in styles.items()},
            }
            print("FBX %-16s %-10s %6d tris  %d parts" % (name, status.split(" ")[0], PG.tri_count(objs), len(parts)))
    with open(os.path.join(C.BUILD_DIR, "hollow_styles.json"), "w") as fh:
        json.dump(report, fh, indent=1, sort_keys=True)
    print("HOLLOW_EXPORT_OK %d" % len(report))


if __name__ == "__main__":
    main()
