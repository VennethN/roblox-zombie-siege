"""Stage 3: render preview images for content review (Cycles, CPU).

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_previews.py

Writes raw renders to blender/build/previews/ plus a layout JSON; then
compose_sheets.py (plain Python + Pillow) turns them into labelled sheets in
assets/previews/.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402
import rig  # noqa: E402
from anim_author import ANIM_TAG, action_fcurves  # noqa: E402

RAW_DIR = os.path.join(C.BUILD_DIR, "previews")
RES = (1300, 440)
SPACING = 8.0
N_FRAMES = 5

LOADOUT = {
    "vanguard": (rig.HERO_PALETTE, [("BusterSword", "RightHand")]),
    "gunslinger": (rig.HERO_PALETTE, [("Pistol", "RightHand"), ("Pistol", "LeftHand")]),
    "ravager": (rig.HERO_PALETTE, [("BattleAxe", "RightHand"), ("BattleAxe", "LeftHand")]),
    "zombie": (rig.ZOMBIE_PALETTE, []),
    "plain": (rig.HERO_PALETTE, []),
    "rifle": (rig.DEFENDER_PALETTE, [("Rifle", "RightHand")]),
    "knight": (rig.DEFENDER_PALETTE, [("KnightSword", "RightHand"), ("KnightShield", "LeftHand")]),
    "medic": (rig.DEFENDER_PALETTE, [("Medkit", "RightHand")]),
    # sci-fi update
    "vanguard_sci": (rig.HERO_PALETTE, [("PlasmaBuster", "RightHand")]),
    "commando": (rig.HERO_PALETTE, [("AssaultRifle", "RightHand")]),
    "ravager_sci": (rig.HERO_PALETTE, [("ArcAxe", "RightHand"), ("ArcAxe", "LeftHand")]),
}
ARMOR = {"vanguard_sci": "Armor_Vanguard", "commando": "Armor_Commando", "ravager_sci": "Armor_Ravager"}

# Anim camera: from the character's front-right, mostly side-on so weapons that
# point forward are seen in profile.
ANIM_VIEW = Vector((-1.0, -0.55, -0.24))
ROW_AXIS = Vector((ANIM_VIEW.y, -ANIM_VIEW.x, 0)).normalized()  # screen right on the ground


def slot(i):
    return ROW_AXIS * (i * SPACING)


# Weapon modelling frame -> hand frame (Blender axes, hand at rest):
# Fwd (+Y) -> hand -Y(roblox) = Blender -Z ; Up (+Z) -> hand -Z(roblox) = Blender +Y
MOUNT_ROT = Matrix.Rotation(math.radians(-90), 4, "X")


def setup_render():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.resolution_x, scene.render.resolution_y = RES
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = False

    world = bpy.data.worlds.get("PreviewWorld") or bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.78, 0.83, 0.90, 1.0)
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world

    sun_data = bpy.data.lights.new("PreviewSun", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("PreviewSun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(15), math.radians(150))
    scene.collection.objects.link(sun)

    floor_mat = rig.get_material("PreviewFloor", (0.55, 0.57, 0.6), roughness=0.9)
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    floor = bpy.context.object
    floor.name = "PreviewFloor"
    floor.data.materials.append(floor_mat)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    # Hide the library objects (props at the origin, authoring rig).
    for name in ("Props", "Rigs"):
        coll = bpy.data.collections.get(name)
        if coll:
            coll.hide_render = True
    return cam


def aim_camera(cam, target, direction, ortho_scale, distance=80.0):
    d = Vector(direction).normalized()
    cam.location = Vector(target) - d * distance
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = ortho_scale
    cam.data.clip_end = 500


def mount(prop, arm, hand, collection):
    """Linked copies of a prop's visible parts, parented to the hand bone."""
    bone = arm.data.bones[hand]
    wrist = arm.matrix_world @ bone.head_local
    grip = wrist + C.r2b_vec(C.HAND_GRIP_OFFSET)
    world = Matrix.Translation(grip) @ MOUNT_ROT
    out = []
    for src in props.prop_objects(prop):
        part = src.name.split("__", 1)[1]
        if part in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = "%s_%s_%s" % (arm.name, hand, part)
        collection.objects.link(obj)
        rig.bone_parent(obj, arm, hand, world)
        out.append(obj)
    return out


def mount_armor(prop, arm, collection):
    """Armour pieces (modelled in the rest pose) parented to the bone of the part they cover."""
    loc = Matrix.Translation(arm.matrix_world.translation)
    out = []
    for src in props.prop_objects(prop):
        part = src.name.split("__", 1)[1]
        if part in props.MARKER_NAMES:
            continue
        bone = part[5:] if part.startswith("Glow_") else part
        obj = src.copy()
        obj.name = "%s_armor_%s" % (arm.name, part)
        collection.objects.link(obj)
        rig.bone_parent(obj, arm, bone, loc @ src.matrix_world)
        out.append(obj)
    return out


def build_group(kind, count):
    palette, loadout = LOADOUT[kind]
    coll = bpy.data.collections.new("Preview_" + kind)
    bpy.context.scene.collection.children.link(coll)
    arms = []
    for i in range(count):
        # Figures are lined up along the camera's screen-right axis so time runs left to right.
        arm = rig.build_rig("P_%s_%d" % (kind, i), palette, location=tuple(slot(i)), collection=coll)
        for prop, hand in loadout:
            mount(prop, arm, hand, coll)
        if kind in ARMOR:
            mount_armor(ARMOR[kind], arm, coll)
        arms.append(arm)
    return coll, arms


def pose_at(arm, action, t, reset=True):
    frame = t * C.FPS
    if reset:
        rig.reset_pose(arm)
        base = bpy.data.actions.get(action.get("preview_base", "") or "")
        if base is not None:
            pose_at(arm, base, 0.0)
            reset = False
    for fc in action_fcurves(action):
        dp = fc.data_path
        if not dp.startswith('pose.bones["'):
            continue
        bone = dp.split('"')[1]
        prop = dp.rsplit(".", 1)[1]
        pb = arm.pose.bones.get(bone)
        if pb is None:
            continue
        getattr(pb, prop)[fc.array_index] = fc.evaluate(frame)
    for pb in arm.pose.bones:
        pb.rotation_quaternion.normalize()


def sample_times(action):
    length = float(action["length"])
    impact = float(action.get("impact", -1))
    if impact > 0:
        return [0.0, impact * 0.5, impact, impact + 0.4 * (length - impact), length]
    if action["loop"]:
        return [length * i / N_FRAMES for i in range(N_FRAMES)]
    return [length * i / (N_FRAMES - 1) for i in range(N_FRAMES)]


def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def screen_x(cam, point):
    v = world_to_camera_view(bpy.context.scene, cam, Vector(point))
    return float(v.x), float(1 - v.y)


def render_animations(cam, layout, kinds_filter=None):
    actions = sorted((a for a in bpy.data.actions if a.get(ANIM_TAG)), key=lambda a: a.name)
    kinds = sorted({a["preview"] for a in actions})
    if kinds_filter:
        kinds = [k for k in kinds if k in kinds_filter]
    span = (N_FRAMES - 1) * SPACING
    mid = slot((N_FRAMES - 1) / 2)
    aim_camera(cam, (mid.x, mid.y, 4.6), ANIM_VIEW, span + 8.0)
    for kind in kinds:
        coll, arms = build_group(kind, N_FRAMES)
        for action in actions:
            if action["preview"] != kind:
                continue
            times = sample_times(action)
            for arm, t in zip(arms, times):
                pose_at(arm, action, t)
            bpy.context.view_layer.update()
            path = os.path.join(RAW_DIR, "anim_%s.png" % action.name)
            render_to(path)
            layout["animations"].append({
                "name": action.name, "file": path, "kind": kind,
                "length": float(action["length"]), "loop": bool(action["loop"]),
                "priority": action["priority"], "keys": action["keys_kind"],
                "impact": float(action.get("impact", -1)),
                "times": times,
                "label_x": [screen_x(cam, slot(i))[0] for i in range(N_FRAMES)],
            })
            print("RENDERED", action.name)
        coll.hide_render = True


def render_props(cam, layout):
    coll = bpy.data.collections.new("Preview_props")
    bpy.context.scene.collection.children.link(coll)
    upright = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # X->Y, Y->Z, Z->X
    row = [
        ("BusterSword", upright, 1.8), ("KnightSword", upright, 1.4), ("BattleAxe", upright, 1.8),
        ("Rifle", upright, 1.4), ("Pistol", upright, 1.4), ("KnightShield", Matrix.Identity(4), 2.8),
        ("Medkit", Matrix.Identity(4), 1.8), ("Grenade", Matrix.Identity(4), 1.2),
    ]
    labels = []
    x = 0.0
    # Reference figure and 1-stud cube first (left of screen = +X side, camera looks -Y).
    figure = rig.build_rig("P_props_ref", rig.HERO_PALETTE, location=(x, 0, 0), collection=coll)
    labels.append(("R15 (5.2 studs)", (x, 0, 0)))
    x -= 3.0
    cube_mat = rig.get_material("RefCube", (0.9, 0.9, 0.9))
    rig.make_box("RefCube", (x, 0, 0.5), (1, 1, 1), cube_mat, coll)
    labels.append(("1 stud", (x, 0, 0)))
    x -= 2.6
    for name, rot, width in row:
        objs = props.prop_objects(name)
        lowest = None
        for src in objs:
            part = src.name.split("__", 1)[1]
            if part in props.MARKER_NAMES:
                continue
            obj = src.copy()
            obj.name = "PP_" + src.name
            coll.objects.link(obj)
            obj.matrix_world = rot
            bpy.context.view_layer.update()
            zs = [(obj.matrix_world @ Vector(c)).z for c in obj.bound_box]
            lowest = min(zs) if lowest is None else min(lowest, min(zs))
            obj["_pending"] = True
        for obj in coll.objects:
            if obj.get("_pending"):
                obj.matrix_world = Matrix.Translation((x, 0, 0.05 - lowest)) @ rot
                del obj["_pending"]
        labels.append((name, (x, 0, 0)))
        x -= width + 0.6
    bpy.context.view_layer.update()
    left, right = x + 0.6, 1.5
    width = right - left
    aim_camera(cam, ((left + right) / 2, 0, 3.4), (0.0, -1.0, -0.12), width + 1.5)
    path = os.path.join(RAW_DIR, "props_small.png")
    render_to(path)
    layout["props"].append({"file": path, "labels": [(n, screen_x(cam, p)[0]) for n, p in labels]})
    coll.hide_render = True

    # Large props: PowerCore and Chopper with a figure for scale.
    coll2 = bpy.data.collections.new("Preview_props_large")
    bpy.context.scene.collection.children.link(coll2)
    labels = []
    rig.build_rig("P_props_ref2", rig.HERO_PALETTE, location=(0, 0, 0), collection=coll2)
    labels.append(("R15 (5.2 studs)", (0, 0, 0)))
    side = Matrix.Rotation(math.radians(90), 4, "Z")
    placements = [("PowerCore", Matrix.Translation((-7.0, 0, 0)), -7.0),
                  ("Chopper", Matrix.Translation((-22.0, 0, 0)) @ side, -22.0)]
    for name, m, px in placements:
        for src in props.prop_objects(name):
            obj = src.copy()
            obj.name = "PL_" + src.name
            coll2.objects.link(obj)
            obj.matrix_world = m
        labels.append((name, (px, 0, 0)))
    aim_camera(cam, (-12.5, 0, 5.5), (0.25, -1.0, -0.2), 36)
    path = os.path.join(RAW_DIR, "props_large.png")
    render_to(path)
    layout["props"].append({"file": path, "labels": [(n, screen_x(cam, p)[0]) for n, p in labels]})
    coll2.hide_render = True


UPRIGHT = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # weapon forward -> up


def place_copies(name, coll, m, prefix):
    lowest = None
    objs = []
    for src in props.prop_objects(name):
        part = src.name.split("__", 1)[1]
        if part in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = prefix + src.name
        coll.objects.link(obj)
        obj.matrix_world = m
        objs.append(obj)
    bpy.context.view_layer.update()
    for obj in objs:
        zs = [(obj.matrix_world @ Vector(c)).z for c in obj.bound_box]
        lowest = min(zs) if lowest is None else min(lowest, min(zs))
    return objs, lowest or 0.0


def render_scifi_props(cam, layout):
    coll = bpy.data.collections.new("Preview_scifi_props")
    bpy.context.scene.collection.children.link(coll)
    labels = []
    rig.build_rig("P_scifi_ref", rig.HERO_PALETTE, location=(0, 0, 0), collection=coll)
    labels.append(("R15 (5.2 studs)", (0, 0, 0)))
    x = -3.2
    row = [("PlasmaBuster", UPRIGHT, 2.0), ("AssaultRifle", UPRIGHT, 1.4), ("ArcAxe", UPRIGHT, 1.8),
           ("AutoTurret", Matrix.Rotation(math.radians(-60), 4, "Z"), 3.0),
           ("Barricade", Matrix.Rotation(math.radians(-25), 4, "Z"), 7.6)]
    for name, rot, width in row:
        objs, lowest = place_copies(name, coll, rot, "PS_")
        for obj in objs:
            obj.matrix_world = Matrix.Translation((x - width / 2, 0, 0.02 - lowest)) @ rot
        labels.append((name, (x - width / 2, 0, 0)))
        x -= width + 0.8
    bpy.context.view_layer.update()
    left, right = x + 0.8, 1.5
    aim_camera(cam, ((left + right) / 2, 0, 3.2), (0.0, -1.0, -0.16), (right - left) + 1.5)
    path = os.path.join(RAW_DIR, "scifi_props_small.png")
    render_to(path)
    layout["scifi_props"].append({"file": path, "labels": [(n, screen_x(cam, pt)[0]) for n, pt in labels]})
    coll.hide_render = True

    coll2 = bpy.data.collections.new("Preview_scifi_large")
    bpy.context.scene.collection.children.link(coll2)
    rig.build_rig("P_scifi_ref2", rig.HERO_PALETTE, location=(0, 0, 0), collection=coll2)
    place_copies("ReactorDome", coll2, Matrix.Translation((-10.0, 0, 0)), "PD_")
    aim_camera(cam, (-6.5, 0, 6.2), (0.35, -1.0, -0.3), 33)
    path = os.path.join(RAW_DIR, "scifi_props_large.png")
    render_to(path)
    labels = [("R15 (5.2 studs)", (0, 0, 0)), ("ReactorDome", (-10.0, 0, 0))]
    layout["scifi_props"].append({"file": path, "labels": [(n, screen_x(cam, pt)[0]) for n, pt in labels]})
    coll2.hide_render = True


def render_heroes(cam, layout):
    """The three heroes in armour, posed with their hold animation, from the front and from behind."""
    heroes = [("vanguard_sci", "Vanguard_Hold", "Vanguard"), ("commando", "Commando_Hold", "Commando"),
              ("ravager_sci", "Ravager_Hold", "Ravager")]
    coll = bpy.data.collections.new("Preview_heroes")
    bpy.context.scene.collection.children.link(coll)
    arms = []
    for i, (kind, action_name, _label) in enumerate(heroes):
        palette, loadout = LOADOUT[kind]
        arm = rig.build_rig("P_hero_%d" % i, palette, location=(-i * 6.5, 0, 0), collection=coll)
        for prop, hand in loadout:
            mount(prop, arm, hand, coll)
        mount_armor(ARMOR[kind], arm, coll)
        action = bpy.data.actions.get(action_name)
        if action:
            pose_at(arm, action, 0.0)
        arms.append(arm)
    bpy.context.view_layer.update()
    for view, direction in (("front", (0.55, -1.0, -0.22)), ("back", (-0.55, 1.0, -0.22))):
        aim_camera(cam, (-6.5, 0, 3.0), direction, 19)
        path = os.path.join(RAW_DIR, "heroes_%s.png" % view)
        render_to(path)
        labels = [(label, screen_x(cam, (-i * 6.5, 0, 0))[0]) for i, (_k, _a, label) in enumerate(heroes)]
        layout["heroes"].append({"file": path, "labels": labels, "view": view})
    coll.hide_render = True


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    only = C.script_args()
    cam = setup_render()
    layout = {"resolution": RES, "animations": [], "props": [], "scifi_props": [], "heroes": []}
    if not only or "props" in only:
        render_props(cam, layout)
    if not only or "scifi" in only:
        render_scifi_props(cam, layout)
        render_heroes(cam, layout)
    kinds = [a.split(":", 1)[1] for a in only if a.startswith("anims:")]
    if not only or "anims" in only or kinds:
        render_animations(cam, layout, kinds)
    with open(os.path.join(RAW_DIR, "layout.json"), "w") as fh:
        json.dump(layout, fh, indent=1)
    print("RENDER_OK animations=%d props=%d" % (len(layout["animations"]), len(layout["props"])))


if __name__ == "__main__":
    main()
