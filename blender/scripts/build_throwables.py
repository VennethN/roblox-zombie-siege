"""Build only the fantasy throwables (throwables_fantasy.py: Throw_FireFlask, Throw_BlastPowder, Throw_FlashPowder,
Throw_OilFlask) into blender/build/throwables_assets.blend, for their export without rebuilding the whole asset scene
(the full build, build_scene.py, includes them too: props.py imports throwables_fantasy.py).

    blender -b --factory-startup -P blender/scripts/build_throwables.py [-- Throw_X,Throw_Y,...]
    blender -b blender/build/throwables_assets.blend -P blender/scripts/export_throwables.py
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402,F401  (registers every model, ours included)
import throwables_fantasy as TF  # noqa: E402

BLEND = os.path.join(C.BUILD_DIR, "throwables_assets.blend")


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
    # The scene settings build_scene.py uses: the FBX header records the frame rate, so the files then match the
    # full build's byte for byte (apart from the parts fbx_compare.py ignores).
    scene = bpy.context.scene
    scene.render.fps = C.FPS
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    col = bpy.data.collections.new(props.PROP_COLLECTION)
    bpy.context.scene.collection.children.link(col)
    built = []
    for name, fn in TF.THROWABLE_BUILDERS.items():
        if only and name not in only:
            continue
        objs = fn(col)
        for o in objs:
            o["prop"] = name
        built.append(name)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("THROWABLES_BUILD_OK %s -> %s" % (",".join(built), BLEND))


if __name__ == "__main__":
    main()
