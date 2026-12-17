"""Build only the Hollow's sets (hollow_grounded.py: the Inf_*/Boss_* gear and Boss_Dragon) into
blender/build/hollow_assets.blend, for their review renders and their export, without rebuilding the whole asset
scene (the full build, build_scene.py, includes them too: infected_grounded.py imports hollow_grounded.py).

    blender -b --factory-startup -P blender/scripts/build_hollow.py [-- Inf_X,Boss_Y,...]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402,F401  (registers every set; ours override the grounded infected ones)
import hollow_grounded as HG  # noqa: E402

BLEND = os.path.join(C.BUILD_DIR, "hollow_assets.blend")


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for block in (bpy.data.meshes, bpy.data.materials):
        for item in list(block):
            block.remove(item)


def main():
    C.ensure_dirs()
    args = C.script_args()
    only = set(args[0].split(",")) if args else None
    clear_scene()
    col = bpy.data.collections.new(props.PROP_COLLECTION)
    bpy.context.scene.collection.children.link(col)
    built = []
    for name, fn in HG.HOLLOW_BUILDERS.items():
        if only and name not in only:
            continue
        objs = fn(col)
        for o in objs:
            o["prop"] = name
        built.append(name)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("HOLLOW_BUILD_OK %s -> %s" % (",".join(built), BLEND))


if __name__ == "__main__":
    main()
