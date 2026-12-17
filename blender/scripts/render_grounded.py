"""Review renders for the grounded rebuild (docs/ASSETS.md), Cycles on the CPU.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_grounded.py [-- what ...]

what: weapons[:Name,...], kits[:Kit_X,...], props, anims[:Name,...], holds. Nothing = everything.
Raw renders and blender/build/previews_grounded/layout.json go to blender/build/previews_grounded/;
compose_grounded.py turns them into the labelled sheets in assets/previews/ (marker crosses and the sight
line are drawn there from the projected marker positions recorded here).

Also prints one MARKERS line per gun (marker positions in the grip frame) and HAND_CHECK lines (where
the hands are against the gun's Grip and Support markers in the holds).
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

RAW_DIR = os.path.join(C.BUILD_DIR, "previews_grounded")
SAMPLES = 24

# Weapon modelling frame -> hand frame (Blender axes, hand at rest): Fwd (+Y) -> Blender -Z, Up (+Z) -> +Y.
MOUNT_ROT = Matrix.Rotation(math.radians(-90), 4, "X")


def setup(res=(960, 400)):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.cycles.transmission_bounces = 4
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = False
    world = bpy.data.worlds.get("GroundedWorld") or bpy.data.worlds.new("GroundedWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.42, 0.44, 0.47, 1.0)
    bg.inputs["Strength"].default_value = 0.8
    scene.world = world
    for name, energy, rot in (("GrKey", 3.2, (48, 8, 150)), ("GrFill", 0.9, (65, -10, -40)), ("GrRim", 1.6, (110, 0, 10))):
        if bpy.data.objects.get(name) is None:
            light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
            light.data.energy = energy
            light.rotation_euler = tuple(math.radians(a) for a in rot)
            scene.collection.objects.link(light)
    cam = bpy.data.objects.get("GrCam")
    if cam is None:
        cam = bpy.data.objects.new("GrCam", bpy.data.cameras.new("GrCam"))
        scene.collection.objects.link(cam)
    scene.camera = cam
    for coll in bpy.data.collections:
        coll.hide_render = True
    return cam


def new_collection(name):
    coll = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(coll)
    return coll


def aim(cam, target, direction, ortho_scale=None, distance=40.0, lens=None):
    d = Vector(direction).normalized()
    cam.location = Vector(target) - d * distance
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    if lens is None:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho_scale
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens
    cam.data.clip_start = 0.01
    cam.data.clip_end = 500


def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def screen(cam, point):
    v = world_to_camera_view(bpy.context.scene, cam, Vector(point))
    return [round(float(v.x), 5), round(float(1 - v.y), 5)]


def part_of(obj):
    return obj.name.split("__", 1)[1]


def copies(prop, coll, matrix, prefix="G_", with_markers=False):
    out = []
    for src in props.prop_objects(prop):
        if not with_markers and part_of(src) in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = prefix + src.name
        coll.objects.link(obj)
        obj.matrix_world = matrix @ src.matrix_world
        out.append(obj)
    return out


def marker_points(prop):
    """Marker name -> position in the weapon frame (from the marker cubes' centres)."""
    pts = {}
    for src in props.prop_objects(prop):
        name = part_of(src)
        if name in props.MARKER_NAMES:
            vs = [src.matrix_world @ v.co for v in src.data.vertices]
            pts[name] = sum(vs, Vector()) / len(vs)
    return pts


def bbox(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


# ---------------------------------------------------------------------------
# Weapons: right side, three-quarter view from behind, and the sight picture
# ---------------------------------------------------------------------------

import props_grounded as PG  # noqa: E402

WEAPONS = ["P9", "Vesper", "R7", "C5", "Warden12", "L308", "D10", "Anvil",
           "FireAxe", "Machete", "Knife", "Frag", "PipeBomb", "Flashbang", "Molotov"]


def gun_report(prop):
    pts = marker_points(prop)
    line = "MARKERS %-9s" % prop + "".join(
        " %s=(%.3f, %.3f, %.3f)" % (k, pts[k].x, pts[k].y, pts[k].z)
        for k in ("Sight", "Support", "Muzzle", "Eject") if k in pts)
    print(line)
    return {k: [round(v.x, 4), round(v.y, 4), round(v.z, 4)] for k, v in pts.items()}


def render_weapons(cam, layout, only=()):
    for prop in WEAPONS:
        if prop not in props.BUILDERS or (only and prop not in only):
            continue
        coll = new_collection("GW_" + prop)
        objs = copies(prop, coll, Matrix.Identity(4))
        pts = gun_report(prop)
        lo, hi = bbox(objs)
        size = hi - lo
        centre = (lo + hi) / 2
        entry = {"name": prop, "tris": PG.tri_count(objs), "length": round(size.y, 3), "markers": pts, "views": []}
        coll.hide_render = False
        views = [("side", (-1.0, 0.0, 0.0)), ("three-quarter", (-0.62, 0.52, -0.42))]
        for view, d in views:
            d = Vector(d).normalized()
            # fit: project the bbox corners on the camera plane
            up = Vector((0, 0, 1))
            right = d.cross(up).normalized()
            up2 = right.cross(d).normalized()
            corners = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
            w = max(c.dot(right) for c in corners) - min(c.dot(right) for c in corners)
            h = max(c.dot(up2) for c in corners) - min(c.dot(up2) for c in corners)
            aspect = bpy.context.scene.render.resolution_x / bpy.context.scene.render.resolution_y
            aim(cam, centre, d, max(w * 1.12, h * 1.12 * aspect))
            bpy.context.view_layer.update()
            path = os.path.join(RAW_DIR, "weapon_%s_%s.png" % (prop, view))
            render_to(path)
            proj = {k: screen(cam, Vector(v)) for k, v in pts.items()}
            line = None
            if "Sight" in pts:
                s = Vector(pts["Sight"])
                line = [screen(cam, s), screen(cam, s + Vector((0, hi.y - s.y, 0)))]
            entry["views"].append({"view": view, "file": path, "markers": proj, "sight_line": line})
        if "Sight" in pts:
            # Sight picture: eye 0.5 behind the Sight marker, looking along Fwd.
            s = Vector(pts["Sight"])
            aim(cam, s + Vector((0, 1, 0)), (0, 1, 0), distance=1.5, lens=38)
            bpy.context.view_layer.update()
            path = os.path.join(RAW_DIR, "weapon_%s_sight.png" % prop)
            render_to(path)
            entry["views"].append({"view": "sight picture", "file": path, "markers": {}, "sight_line": None,
                                   "crosshair": True})
        coll.hide_render = True
        layout["weapons"].append(entry)
        print("RENDERED weapon", prop)


# ---------------------------------------------------------------------------
# Kits on the blocky rig from four sides
# ---------------------------------------------------------------------------

KITS = ["Kit_Rifleman", "Kit_Medic", "Kit_Scout", "Kit_Breacher", "Kit_Gunner", "Kit_Vanguard"]
KIT_PALETTE = {
    "Head": (0.80, 0.66, 0.52), "Arms": (0.80, 0.66, 0.52), "Hands": (0.80, 0.66, 0.52),
    "Torso": (0.30, 0.32, 0.36), "Legs": (0.25, 0.27, 0.30), "Feet": (0.16, 0.14, 0.12),
    "Eyes": (0.05, 0.05, 0.05), "Mouth": (0.05, 0.05, 0.05),
}


def kit_bone(part):
    if part.startswith("Glow_"):
        return part[5:]
    base = part.split("_", 1)[0]
    return base if base in C.PARTS else part


def mount_kit(kit, arm, coll):
    """Kit pieces (modelled in the rest pose) parented to the bone of the body part they belong on."""
    loc = arm.matrix_world.copy()
    out = []
    for src in props.prop_objects(kit):
        part = part_of(src)
        if part in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = "%s_kit_%s" % (arm.name, part)
        coll.objects.link(obj)
        rig.bone_parent(obj, arm, kit_bone(part), loc @ src.matrix_world)
        out.append(obj)
    return out


def mount(prop, arm, hand, coll):
    """Weapon parts (no markers) parented to the hand bone, grip at the hand's grip point."""
    bone = arm.data.bones[hand]
    grip = arm.matrix_world @ (bone.head_local + C.r2b_vec(C.HAND_GRIP_OFFSET))
    world = Matrix.Translation(grip) @ arm.matrix_world.to_3x3().to_4x4() @ MOUNT_ROT
    out = []
    for src in props.prop_objects(prop):
        part = part_of(src)
        if part in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = "%s_%s_%s" % (arm.name, hand, part)
        coll.objects.link(obj)
        rig.bone_parent(obj, arm, hand, world @ src.matrix_world)
        out.append(obj)
    return out


def render_kits(cam, layout, only=()):
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1200, 520
    views = [("front", 0), ("right", 90), ("back", 180), ("left", 270)]
    spacing = 3.4
    for kit in KITS:
        if kit not in props.BUILDERS or (only and kit not in only):
            continue
        coll = new_collection("GK_" + kit)
        objs = []
        for i, (label, yaw) in enumerate(views):
            arm = rig.build_rig("GK_%s_%d" % (kit, i), KIT_PALETTE, location=(-i * spacing, 0, 0), collection=coll)
            bpy.context.view_layer.update()
            objs += mount_kit(kit, arm, coll)
            arm.rotation_euler = (0, 0, math.radians(yaw))
        bpy.context.view_layer.update()
        coll.hide_render = False
        mid = -1.5 * spacing
        aim(cam, (mid, 0, 2.75), (0.0, -1.0, -0.12), 4 * spacing + 0.6)
        path = os.path.join(RAW_DIR, "kit_%s.png" % kit)
        render_to(path)
        tris = PG.tri_count([o for o in props.prop_objects(kit) if part_of(o) not in props.MARKER_NAMES])
        labels = [(label, screen(cam, (-i * spacing, 0, 0))[0]) for i, (label, _y) in enumerate(views)]
        layout["kits"].append({"name": kit, "file": path, "title": "%s   %d tris" % (kit, tris), "labels": labels})
        coll.hide_render = True
        print("RENDERED kit", kit)
    scene.render.resolution_x, scene.render.resolution_y = old


# ---------------------------------------------------------------------------
# Gadgets and run props, with a figure for scale
# ---------------------------------------------------------------------------

PROP_ROWS = [
    ("Medical and deployables", ["TraumaStation", "MedPack", "Tripwire", "Flare", "AmmoCrate", "RadioSet",
                                  "JournalNote"], -35, (0.0, -1.0, -0.42)),
    ("Large props", ["SandbagWall", "SupplyCache", "Pustule", "Beacon"], -20, (0.0, -1.0, -0.3)),
]


def place_prop(name, coll, x, yaw, prefix):
    objs = copies(name, coll, rz4(yaw), prefix)
    bpy.context.view_layer.update()
    lo, hi = bbox(objs)
    for o in objs:
        o.matrix_world = Matrix.Translation((x - (lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)) @ o.matrix_world
    return objs, hi - lo


def rz4(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def render_props(cam, layout):
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 560
    for r, (title, names, yaw, view) in enumerate(PROP_ROWS):
        coll = new_collection("GP_%d" % r)
        rig.build_rig("GP_ref_%d" % r, KIT_PALETTE, location=(0, 0, 0), collection=coll)
        labels = [("R15", 0.0)]
        x = -1.6
        placed = []
        for name in names:
            objs, size = place_prop(name, coll, 0.0, yaw, "GP%d_" % r)
            w = max(size.x, 0.6)
            for o in objs:
                o.matrix_world = Matrix.Translation((x - w / 2, 0, 0)) @ o.matrix_world
            placed.append((name, x - w / 2, size))
            x -= w + 0.7
        bpy.context.view_layer.update()
        left, right = x + 0.7, 1.2
        height = max([5.3] + [s.z for _n, _x, s in placed])
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(right - left + 0.8, (height + 1.0) * aspect)
        aim(cam, ((left + right) / 2, 0, height / 2 + 0.2), view, width)
        coll.hide_render = False
        path = os.path.join(RAW_DIR, "props_%d.png" % r)
        render_to(path)
        labels = [("R15 (5.2)", screen(cam, (0, 0, 0))[0])]
        for name, px, size in placed:
            tris = PG.tri_count([o for o in props.prop_objects(name)])
            labels.append(("%s %.1fx%.1fx%.1f %dt" % (name, size.x, size.y, size.z, tris), screen(cam, (px, 0, 0))[0]))
        layout["props"].append({"file": path, "title": title, "labels": labels})
        coll.hide_render = True
        print("RENDERED props", r)
    scene.render.resolution_x, scene.render.resolution_y = old


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    args = C.script_args()
    path = os.path.join(RAW_DIR, "layout.json")
    layout = {"weapons": [], "kits": [], "props": [], "anims": [], "holds": []}
    if os.path.exists(path):
        with open(path) as fh:
            old = json.load(fh)
        layout.update({k: v for k, v in old.items() if k in layout})
    what = {}
    for a in args or ["weapons", "kits", "props", "anims", "holds"]:
        key, _, names = a.partition(":")
        what[key] = tuple(n for n in names.split(",") if n)
    cam = setup()
    if "weapons" in what:
        keep = [e for e in layout["weapons"] if what["weapons"] and e["name"] not in what["weapons"]]
        layout["weapons"] = keep
        render_weapons(cam, layout, what["weapons"])
        order = {n: i for i, n in enumerate(WEAPONS)}
        layout["weapons"].sort(key=lambda e: order.get(e["name"], 99))
    if "kits" in what:
        layout["kits"] = [e for e in layout["kits"] if what["kits"] and e["name"] not in what["kits"]]
        render_kits(cam, layout, what["kits"])
        layout["kits"].sort(key=lambda e: KITS.index(e["name"]))
    if "props" in what:
        layout["props"] = []
        render_props(cam, layout)
    with open(path, "w") as fh:
        json.dump(layout, fh, indent=1)
    print("RENDER_OK")


if __name__ == "__main__":
    main()
