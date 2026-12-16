"""Stage 1: build the asset .blend from scratch.

    blender -b --factory-startup -P blender/scripts/build_scene.py

Creates the props (collection "Props"), the R15 authoring rig "R15Rig" and one
Blender action per animation, then saves blender/build/zombie_siege_assets.blend.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import anim_author  # noqa: E402
import anim_defs  # noqa: E402
import common as C  # noqa: E402
import props  # noqa: E402
import rig  # noqa: E402


def clear_scene():
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for block in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.actions,
                  bpy.data.cameras, bpy.data.lights, bpy.data.curves):
        for item in list(block):
            block.remove(item)


def main():
    C.ensure_dirs()
    n = anim_defs.check_contract()
    clear_scene()
    scene = bpy.context.scene
    scene.render.fps = C.FPS
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    props.build_all_props()
    rigs = bpy.data.collections.new("Rigs")
    scene.collection.children.link(rigs)
    arm = rig.build_rig("R15Rig", rig.HERO_PALETTE, collection=rigs)
    anim_author.author_all(arm, anim_defs.SPECS)

    bpy.ops.wm.save_as_mainfile(filepath=C.BLEND_FILE)
    print("BUILD_OK actions=%d props=%d blend=%s" % (n, len(props.BUILDERS), C.BLEND_FILE))


if __name__ == "__main__":
    main()
