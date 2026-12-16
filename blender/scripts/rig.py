"""Build blocky R15 preview rigs (armature + one box mesh per part).

Usage inside Blender:
    import rig; arm = rig.build_rig("HeroRig", rig.HERO_PALETTE)
"""

import bmesh
import bpy
from mathutils import Matrix, Vector

import common as C

HERO_PALETTE = {
    "Head": (0.96, 0.80, 0.19), "Arms": (0.96, 0.80, 0.19), "Hands": (0.96, 0.80, 0.19),
    "Torso": (0.05, 0.41, 0.67), "Legs": (0.29, 0.59, 0.29), "Feet": (0.29, 0.59, 0.29),
    "Eyes": (0.05, 0.05, 0.05), "Mouth": (0.05, 0.05, 0.05),
}
ZOMBIE_PALETTE = {
    "Head": (0.45, 0.62, 0.36), "Arms": (0.45, 0.62, 0.36), "Hands": (0.45, 0.62, 0.36),
    "Torso": (0.42, 0.33, 0.24), "Legs": (0.20, 0.24, 0.36), "Feet": (0.15, 0.13, 0.12),
    "Eyes": (0.92, 0.90, 0.70), "Mouth": (0.12, 0.10, 0.08),
}
DEFENDER_PALETTE = {
    "Head": (0.96, 0.80, 0.19), "Arms": (0.62, 0.56, 0.42), "Hands": (0.96, 0.80, 0.19),
    "Torso": (0.62, 0.56, 0.42), "Legs": (0.36, 0.33, 0.26), "Feet": (0.18, 0.15, 0.12),
    "Eyes": (0.05, 0.05, 0.05), "Mouth": (0.05, 0.05, 0.05),
}


def palette_slot(part):
    if part == "Head":
        return "Head"
    if part.endswith("Hand"):
        return "Hands"
    if "Arm" in part:
        return "Arms"
    if "Torso" in part:
        return "Torso"
    if part.endswith("Foot"):
        return "Feet"
    return "Legs"


def srgb_to_linear(c):
    """Colours in this pipeline are written as sRGB (like Roblox Color3); Blender wants linear."""
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def get_material(name, color, roughness=0.6, metallic=0.0, emission=None):
    color = srgb_to_linear(color)
    if emission is not None:
        emission = srgb_to_linear(emission)
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.0
    mat.diffuse_color = (color[0], color[1], color[2], 1.0)
    return mat


def make_box(name, center_b, size_b, material, collection, bevel=0.0):
    """Axis-aligned box in Blender coords."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size_b[0], v.co.y * size_b[1], v.co.z * size_b[2]))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center_b
    obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj


def bone_parent(obj, arm, bone_name, world=None):
    """Parent obj to a bone of arm (in rest pose), keeping world transform `world`
    (defaults to the object's current matrix_world)."""
    if world is None:
        world = obj.matrix_world.copy()
    bone = arm.data.bones[bone_name]
    obj.parent = arm
    obj.parent_type = "BONE"
    obj.parent_bone = bone_name
    tail_mat = arm.matrix_world @ bone.matrix_local @ Matrix.Translation((0, bone.length, 0))
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = tail_mat.inverted() @ world


def build_rig(name, palette, location=(0, 0, 0), collection=None, with_face=True):
    if collection is None:
        collection = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(collection)

    arm_data = bpy.data.armatures.new(name + "_Armature")
    arm = bpy.data.objects.new(name, arm_data)
    collection.objects.link(arm)
    arm.location = location
    arm_data.display_type = "STICK"

    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = {}
    for part, parent, _joint, pivot, tailp in C.R15:
        eb = arm_data.edit_bones.new(part)
        eb.head = C.r2b_vec(pivot)
        eb.tail = C.r2b_vec(tailp)
        eb.roll = 0.0
        if parent:
            eb.parent = ebones[parent]
            eb.use_connect = False
        ebones[part] = eb
    bpy.ops.object.mode_set(mode="OBJECT")

    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    bpy.context.view_layer.update()
    loc = Vector(location)
    for part in C.PARTS:
        center_r, size_r = C.PART_BOXES[part]
        center_b = C.r2b_vec(center_r) + loc
        size_b = (size_r[0], size_r[2], size_r[1])
        slot = palette_slot(part)
        mat = get_material("%s_%s" % (name, slot), palette[slot])
        box = make_box("%s_%s" % (name, part), center_b, size_b, mat, collection, bevel=0.04)
        bone_parent(box, arm, part, Matrix.Translation(center_b))

    if with_face:
        eye_mat = get_material("%s_Eyes" % name, palette["Eyes"], roughness=0.3)
        mouth_mat = get_material("%s_Mouth" % name, palette["Mouth"], roughness=0.5)
        # Face on the front of the head (Roblox -Z = Blender +Y).
        for side in (-1, 1):
            c = C.r2b_vec((0.25 * side, 4.75, -0.6)) + loc
            eye = make_box("%s_Eye%s" % (name, "R" if side > 0 else "L"), c, (0.16, 0.04, 0.24), eye_mat, collection)
            bone_parent(eye, arm, "Head", Matrix.Translation(c))
        c = C.r2b_vec((0, 4.35, -0.6)) + loc
        mouth = make_box("%s_Mouth" % name, c, (0.5, 0.04, 0.08), mouth_mat, collection)
        bone_parent(mouth, arm, "Head", Matrix.Translation(c))
    return arm


def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
