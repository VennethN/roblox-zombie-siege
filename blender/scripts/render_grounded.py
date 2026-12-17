"""Review renders for the grounded rebuild (docs/ASSETS.md), Cycles on the CPU.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_grounded.py [-- what ...]

what: weapons[:Name,...], kits[:Kit_X,...], props, anims[:Name,...], holds, infected[:Inf_X,...], lineup,
boat. Nothing = everything.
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
# Infected and boss accessories on the blocky rig at the enemy's scale and colours
# ---------------------------------------------------------------------------

INFECTED = ["Inf_Bloater", "Inf_Howler", "Inf_Spitter", "Inf_Binder", "Inf_Ripper", "Inf_Brute", "Inf_Leech",
            "Inf_Stalker", "Boss_Matriarch", "Boss_Warden", "Boss_Bloom"]
INFECTED_VIEWS = [("front", 0), ("three-quarter", 35), ("right side", 90), ("back three-quarter", 215),
                  ("back", 180)]


def enemy_config():
    """Scale and colours of every kind, read from src/shared/Config/Enemies.luau (the game's own values)."""
    import re
    with open(os.path.join(C.REPO_DIR, "src", "shared", "Config", "Enemies.luau"), encoding="utf-8") as fh:
        text = fh.read()
    out = {}
    for m in re.finditer(r"^Enemies\.(\w+) = \{\n(.*?)^\}", text, re.S | re.M):
        kind, body = m.group(1), m.group(2)

        def rgb(field):
            mm = re.search(r"\b%s = rgb\((\d+), (\d+), (\d+)\)" % field, body)
            return tuple(int(v) / 255.0 for v in mm.groups()) if mm else None
        scale = re.search(r"^\tScale = ([\d.]+)", body, re.M)
        acc = re.search(r'^\tAccessory = "(\w+)"', body, re.M)
        glow = re.search(r"^\tGlow = rgb\((\d+), (\d+), (\d+)\)", body, re.M)
        out[kind] = {
            "Scale": float(scale.group(1)) if scale else 1.0, "Skin": rgb("Skin"), "Shirt": rgb("Shirt"),
            "Pants": rgb("Pants"), "Eyes": rgb("Eyes"),
            "Glow": tuple(int(v) / 255.0 for v in glow.groups()) if glow else None,
            "Accessory": acc.group(1) if acc else None,
        }
    return out


def enemy_palette(cfg):
    """NpcFactory's description rig: head and arms in Skin, torso in Shirt, legs and feet in Pants."""
    return {"Head": cfg["Skin"], "Arms": cfg["Skin"], "Hands": cfg["Skin"], "Torso": cfg["Shirt"],
            "Legs": cfg["Pants"], "Feet": cfg["Pants"], "Eyes": cfg["Eyes"], "Mouth": (0.14, 0.10, 0.10)}


def glowing_eyes(arm, cfg):
    mat = bpy.data.materials.get("%s_Eyes" % arm.name)
    if mat is not None:
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        lin = rig.srgb_to_linear(cfg["Eyes"])
        bsdf.inputs["Emission Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.5


def infected_figure(name, gear, cfg, coll, location, yaw, palette=None):
    """A blocky R15 rig in the kind's colours with its accessory pieces bone-parented, scaled as in game."""
    arm = rig.build_rig(name, palette or enemy_palette(cfg), location=location, collection=coll)
    glowing_eyes(arm, cfg)
    bpy.context.view_layer.update()
    objs = mount_kit(gear, arm, coll) if gear else []
    arm.rotation_euler = (0, 0, math.radians(yaw))
    arm.scale = (cfg["Scale"],) * 3
    return arm, objs


def gear_extent(gear):
    objs = [o for o in props.prop_objects(gear) if part_of(o) not in props.MARKER_NAMES]
    lo, hi = bbox(objs)
    return lo, hi


def render_infected(cam, layout, only=()):
    import infected_grounded as IG
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 600
    cfgs = enemy_config()
    for gear in INFECTED:
        if gear not in props.BUILDERS or (only and gear not in only):
            continue
        kind = IG.INFECTED_KIND[gear]
        cfg = cfgs[kind]
        scale = cfg["Scale"]
        lo, hi = gear_extent(gear)
        reach = max(abs(lo.x), abs(hi.x), abs(lo.y), abs(hi.y), 2.0)       # widest half-extent of the gear
        spacing = (2 * reach + 0.7) * scale
        coll = new_collection("GI_" + gear)
        for i, (_label, yaw) in enumerate(INFECTED_VIEWS):
            infected_figure("GI_%s_%d" % (gear, i), gear, cfg, coll, (-i * spacing, 0, 0), yaw)
        bpy.context.view_layer.update()
        coll.hide_render = False
        n = len(INFECTED_VIEWS)
        height = max(hi.z, 5.3) * scale
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(n * spacing, (height + 0.8 * scale) * aspect)
        mid = -(n - 1) / 2 * spacing
        aim(cam, (mid, 0, height / 2 + 0.1 * scale), (0.0, -1.0, -0.1), width)
        path = os.path.join(RAW_DIR, "infected_%s.png" % gear)
        render_to(path)
        tris = PG.tri_count([o for o in props.prop_objects(gear) if part_of(o) not in props.MARKER_NAMES])
        parts = sorted(part_of(o) for o in props.prop_objects(gear) if part_of(o) not in props.MARKER_NAMES)
        labels = [(label, screen(cam, (-i * spacing, 0, 0))[0]) for i, (label, _y) in enumerate(INFECTED_VIEWS)]
        layout["infected"] = [e for e in layout["infected"] if e["name"] != gear]
        layout["infected"].append({
            "name": gear, "file": path, "labels": labels, "tris": tris, "parts": parts,
            "title": "%s   (%s, scale %.2f)   %d tris   %d pieces" % (gear, kind, scale, tris, len(parts)),
        })
        coll.hide_render = True
        print("RENDERED infected", gear, tris, "tris")
    layout["infected"].sort(key=lambda e: INFECTED.index(e["name"]))
    scene.render.resolution_x, scene.render.resolution_y = old


LINEUPS = [
    ("Regular infected, front", ["Shambler"] + INFECTED[:8], 0),
    ("Regular infected, side", ["Shambler"] + INFECTED[:8], 90),
    ("Bosses, front and side", ["Shambler", "Boss_Matriarch", "Boss_Warden", "Boss_Bloom",
                                "Boss_Matriarch", "Boss_Warden", "Boss_Bloom"], None),
]


def render_lineup(cam, layout):
    """Silhouettes at game scale (alpha only; compose_grounded.py fills them), the plain Shambler for reference."""
    import infected_grounded as IG
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y, scene.render.film_transparent)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 420
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = "RGBA"
    cfgs = enemy_config()
    layout["lineup"] = []
    for r, (title, names, yaw) in enumerate(LINEUPS):
        coll = new_collection("GL_%d" % r)
        x = 0.0
        placed = []
        for i, gear in enumerate(names):
            kind = "Shambler" if gear == "Shambler" else IG.INFECTED_KIND[gear]
            cfg = cfgs[kind]
            view = yaw if yaw is not None else (0 if i <= 3 else 90)
            scale = cfg["Scale"]
            w = 4.0 if view == 0 else 1.4                    # the rig: arms out to +-2, 1 deep
            if gear != "Shambler":
                lo, hi = gear_extent(gear)
                w = max(w, (hi.x - lo.x) if view == 0 else (hi.y - lo.y))
            x -= w * scale / 2
            infected_figure("GL_%d_%d" % (r, i), None if gear == "Shambler" else gear, cfg, coll, (x, 0, 0), view)
            placed.append(("%s%s" % (kind, "" if yaw is not None or i == 0 else (" front" if view == 0 else " side")),
                           x))
            x -= w * scale / 2 + 0.8
        bpy.context.view_layer.update()
        coll.hide_render = False
        height = max(6.6 * cfgs["Matriarch"]["Scale"] if yaw is None else 7.6 * 1.5, 5.5)
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(-x + 0.8, height * aspect)
        aim(cam, (x / 2, 0, height / 2), (0.0, -1.0, 0.0), width)
        path = os.path.join(RAW_DIR, "lineup_%d.png" % r)
        render_to(path)
        labels = [(name, screen(cam, (px, 0, 0))[0]) for name, px in placed]
        layout["lineup"].append({"file": path, "title": title, "labels": labels})
        coll.hide_render = True
        print("RENDERED lineup", r)
    scene.render.resolution_x, scene.render.resolution_y, scene.render.film_transparent = old
    scene.render.image_settings.color_mode = "RGB"


# ---------------------------------------------------------------------------
# EvacBoat: waterline, draught and the bow direction in Roblox axes
# ---------------------------------------------------------------------------

def arrow(coll, name, start, direction, length, colour, radius=0.12):
    """An emissive arrow (shaft and head) from start along direction (Blender axes); returns its tip."""
    import bmesh
    d = Vector(direction).normalized()
    start = Vector(start)
    end = start + d * length
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    head = min(0.9, length * 0.3)
    props.bm_cylinder(bm, start, end - d * head, radius, segments=10)
    props.bm_cylinder(bm, end - d * head, end, radius * 2.8, segments=10, radius2=0.0)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(rig.get_material(name + "_mat", colour, roughness=0.5, emission=colour))
    coll.objects.link(obj)
    return end


def water_plane(coll, size=44.0):
    import bmesh
    mesh = bpy.data.meshes.new("GB_Water")
    bm = bmesh.new()
    props.bm_box(bm, Vector((0, 0, -0.01)), (size, size, 0.02))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("GB_Water", mesh)
    mat = bpy.data.materials.new("GB_WaterMat")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.03, 0.09, 0.12, 1.0)
    bsdf.inputs["Alpha"].default_value = 0.62
    bsdf.inputs["Roughness"].default_value = 0.65
    obj.data.materials.append(mat)
    coll.objects.link(obj)
    return obj


def render_boat(cam, layout):
    """The boat as the game places it: pivot (origin) on the waterline, bow along Roblox -Z (Blender +Y)."""
    name = "EvacBoat"
    if name not in props.BUILDERS:
        return
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    coll = new_collection("GB_" + name)
    objs = copies(name, coll, Matrix.Identity(4), "GB_")
    pivot = marker_points(name).get("Pivot", Vector((0, 0, 0)))
    lo, hi = bbox(objs)
    water = water_plane(coll)
    # a blocky R15 figure on the aft deck for scale
    import boat_grounded as BG
    rig.build_rig("GB_ref", KIT_PALETTE, location=(1.2, -7.6, BG.deck_z(-7.6) + 0.06), collection=coll)
    tips = {
        "R15 figure (5.2 studs)": Vector((1.2, -7.6, BG.deck_z(-7.6) + 5.4)),
        "Roblox -Z (LookVector): bow": arrow(coll, "GB_ArrowZ", (0, hi.y + 0.4, 1.0), (0, 1, 0), 5.0, (0.15, 0.45, 1.0)),
        "Roblox +X": arrow(coll, "GB_ArrowX", (0, 0, 0), (1, 0, 0), 7.5, (1.0, 0.2, 0.15), radius=0.1),
        "Roblox +Y": arrow(coll, "GB_ArrowY", (0, 0, 0), (0, 0, 1), 15.5, (0.2, 0.9, 0.3), radius=0.1),
    }
    bpy.context.view_layer.update()
    coll.hide_render = False
    views = [
        ("starboard side (bow right)", (-1.0, 0.0, 0.0), (1500, 600), None),
        ("plan from above (bow right, starboard down)", None, (1500, 600), None),
        ("three-quarter from the starboard bow", (-0.62, -0.62, -0.42), (1000, 640), None),
        ("bow-on (looking aft)", (0.0, -1.0, -0.04), (760, 640), None),
    ]
    layout["boat"] = []
    for i, (label, d, res, _x) in enumerate(views):
        scene.render.resolution_x, scene.render.resolution_y = res
        aspect = res[0] / res[1]
        water.hide_render = d is None                         # plan view: no water so the hull shows
        if d is None:
            cam.data.type = "ORTHO"
            cam.location = Vector((0, 0, 60))
            cam.rotation_euler = (0, 0, math.radians(90))
            cam.data.ortho_scale = max(hi.y - lo.y + 6.0, (hi.x - lo.x + 6.0) * aspect)
            cam.data.clip_start, cam.data.clip_end = 0.01, 500
        else:
            dv = Vector(d).normalized()
            up = Vector((0, 0, 1))
            right = dv.cross(up).normalized()
            up2 = right.cross(dv).normalized()
            pts = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y - 0.5, hi.y + 6.0) for z in (lo.z, hi.z + 3.5)]
            w = max(p.dot(right) for p in pts) - min(p.dot(right) for p in pts)
            h = max(p.dot(up2) for p in pts) - min(p.dot(up2) for p in pts)
            centre = sum(pts, Vector()) / len(pts)
            aim(cam, centre, dv, max(w * 1.08, h * 1.12 * aspect), distance=80.0)
        bpy.context.view_layer.update()
        path = os.path.join(RAW_DIR, "boat_%d.png" % i)
        render_to(path)
        marks = {k: screen(cam, v) for k, v in tips.items()}
        marks["pivot (waterline)"] = screen(cam, pivot)
        lines = {"waterline": [screen(cam, (0, lo.y - 2.0, 0)), screen(cam, (0, hi.y + 2.0, 0))],
                 "keel": [screen(cam, (0, lo.y, lo.z)), screen(cam, (0, hi.y, lo.z))]}
        layout["boat"].append({"file": path, "label": label, "marks": marks, "lines": lines if i == 0 else {},
                               "size": list(res)})
        print("RENDERED boat", label)
    tris = PG.tri_count([o for o in props.prop_objects(name) if part_of(o) not in props.MARKER_NAMES])
    layout["boat_info"] = {
        "tris": tris, "length": round(hi.y - lo.y, 2), "beam": round(hi.x - lo.x, 2), "height": round(hi.z - lo.z, 2),
        "draught": round(-lo.z, 2), "pivot": [round(v, 3) for v in pivot],
        "parts": [part_of(o) for o in props.prop_objects(name) if part_of(o) not in props.MARKER_NAMES],
    }
    coll.hide_render = True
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


# ---------------------------------------------------------------------------
# Animations (key frames with the new weapons and kits) and holds
# ---------------------------------------------------------------------------

ANIM_LOADOUT = {
    # preview kind: (kit or None for an infected rig, [(prop, hand)])
    "pistol": ("Kit_Rifleman", [("P9", "RightHand")]),
    "melee": ("Kit_Scout", [("Machete", "RightHand")]),
    "crouch": ("Kit_Rifleman", [("R7", "RightHand")]),
    "slide": ("Kit_Breacher", []),
    "kit": ("Kit_Medic", []),
    "infected": (None, []),
    "brute": (None, []),
    "boss": (None, []),
}
KIT_FOR = {"Shove_Kick": "Kit_Vanguard", "Rally_Shout": "Kit_Vanguard"}
INFECTED_PALETTE = {
    "Head": (0.46, 0.52, 0.40), "Arms": (0.46, 0.52, 0.40), "Hands": (0.40, 0.45, 0.35),
    "Torso": (0.30, 0.28, 0.26), "Legs": (0.22, 0.23, 0.27), "Feet": (0.15, 0.13, 0.12),
    "Eyes": (0.85, 0.82, 0.62), "Mouth": (0.10, 0.08, 0.07),
}
ANIM_VIEW = Vector((-1.0, -0.55, -0.24))
ROW_AXIS = Vector((ANIM_VIEW.y, -ANIM_VIEW.x, 0)).normalized()
SPACING = 8.0
N_FRAMES = 5


def figure(name, kit, loadout, coll, location=(0, 0, 0), palette=None):
    arm = rig.build_rig(name, palette or (KIT_PALETTE if kit else INFECTED_PALETTE), location=location, collection=coll)
    bpy.context.view_layer.update()
    weapons = []
    for prop, hand in loadout:
        weapons += mount(prop, arm, hand, coll)
    if kit:
        mount_kit(kit, arm, coll)
    return arm, weapons


def render_anims(cam, layout, only=()):
    import anim_grounded
    import render_previews as RP
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1300, 440
    names = [n for n in anim_grounded.GROUNDED if not only or n in only]
    span = (N_FRAMES - 1) * SPACING
    mid = ROW_AXIS * (span / 2)
    aim(cam, (mid.x, mid.y, 4.0), ANIM_VIEW, span + 8.0)
    groups = {}
    for name in names:
        action = bpy.data.actions[name]
        kind = action["preview"]
        kit, loadout = ANIM_LOADOUT[kind]
        kit = KIT_FOR.get(name, kit)
        key = (kit, tuple(loadout), kind in ("brute", "boss"))
        if key not in groups:
            coll = new_collection("GA_%d" % len(groups))
            arms = []
            for i in range(N_FRAMES):
                arm, _w = figure("GA_%d_%d" % (len(groups), i), kit, loadout, coll, tuple(ROW_AXIS * (i * SPACING)))
                if kind in ("brute", "boss"):
                    arm.scale = (1.0, 1.0, 1.0)
                arms.append(arm)
            groups[key] = (coll, arms)
        coll, arms = groups[key]
        for c, _a in groups.values():
            c.hide_render = c is not coll
        times = RP.sample_times(action)
        for arm, t in zip(arms, times):
            RP.pose_at(arm, action, t)
        bpy.context.view_layer.update()
        path = os.path.join(RAW_DIR, "anim_%s.png" % name)
        render_to(path)
        group = "infected" if kind in ("infected", "brute", "boss") else "player"
        layout["anims"] = [e for e in layout["anims"] if e["name"] != name]
        layout["anims"].append({
            "name": name, "file": path, "group": group, "length": float(action["length"]), "loop": bool(action["loop"]),
            "priority": action["priority"], "keys": "Legs + LowerTorso" if action["keys_kind"] == "Legs" else action["keys_kind"],
            "impact": float(action.get("impact", -1)), "times": times,
            "label_x": [screen(cam, ROW_AXIS * (i * SPACING))[0] for i in range(N_FRAMES)],
            "note": ("over Commando_Hold" if action.get("preview_base") == "Commando_Hold" else
                     "over Pistol_Hold" if action.get("preview_base") == "Pistol_Hold" else ""),
        })
        print("RENDERED anim", name)
    for c, _a in groups.values():
        c.hide_render = True
    order = {n: i for i, n in enumerate(anim_grounded.GROUNDED)}
    layout["anims"].sort(key=lambda e: order.get(e["name"], 999))
    scene.render.resolution_x, scene.render.resolution_y = old


HOLD_ROWS = [
    ("Long guns in Commando_Hold / Commando_ADS (third person), from the front left", (0.6, -1.0, -0.18), "long"),
    ("The same from the right side", (-1.0, -0.25, -0.12), "long"),
    ("Pistol_Hold and Pistol_Reload (seat, rack), Melee1H_Hold, fire axe in Vanguard_Hold and Vanguard_Swing3",
     (0.55, -1.0, -0.2), "close"),
    ("The same from the right side", (-1.0, -0.3, -0.15), "close"),
    ("Leg poses from the right side: Crouch_Idle, Crouch_Walk, Slide (0.18, 0.62), Shove_Kick, Use_Medkit, Shellback_Curl",
     (-1.0, 0.0, -0.08), "legs"),
]
HOLD_SETS = {
    "long": [("Kit_Rifleman", "R7", "Commando_Hold", 0.0, "R7 hold"), ("Kit_Rifleman", "C5", "Commando_ADS", 0.0, "C5 ADS"),
             ("Kit_Medic", "Vesper", "Commando_Hold", 0.0, "Vesper hold"),
             ("Kit_Breacher", "Warden12", "Commando_Hold", 0.0, "Warden12 hold"),
             ("Kit_Scout", "L308", "Commando_ADS", 0.0, "L308 ADS"), ("Kit_Scout", "D10", "Commando_Hold", 0.0, "D10 hold"),
             ("Kit_Gunner", "Anvil", "Commando_Hold", 0.0, "Anvil hold")],
    "close": [("Kit_Rifleman", "P9", "Pistol_Hold", 0.0, "Pistol_Hold"), ("Kit_Breacher", "P9", "Pistol_Reload", 0.72, "Reload seat"),
              ("Kit_Breacher", "P9", "Pistol_Reload", 1.04, "Reload rack"), ("Kit_Scout", "Machete", "Melee1H_Hold", 0.0, "Machete hold"),
              ("Kit_Rifleman", "Knife", "Melee1H_Swing1", 0.18, "Knife slash"),
              ("Kit_Vanguard", "FireAxe", "Vanguard_Hold", 0.0, "Axe hold"),
              ("Kit_Vanguard", "FireAxe", "Vanguard_Swing3", 0.35, "Axe chop")],
    "legs": [("Kit_Rifleman", "R7", "Crouch_Idle", 0.0, "Crouch_Idle"), ("Kit_Rifleman", "R7", "Crouch_Walk", 0.0, "Crouch_Walk"),
             ("Kit_Breacher", None, "Slide", 0.18, "Slide 0.18"), ("Kit_Breacher", None, "Slide", 0.62, "Slide 0.62"),
             ("Kit_Vanguard", None, "Shove_Kick", 0.25, "Shove_Kick"), ("Kit_Medic", None, "Use_Medkit", 0.0, "Use_Medkit"),
             (None, None, "Shellback_Curl", 0.0, "Shellback_Curl")],
}
HOLD_BASE = {"Crouch_Idle": "Commando_Hold", "Crouch_Walk": "Commando_Hold"}


def hand_point(arm, hand):
    bone = arm.pose.bones[hand]
    m = arm.matrix_world @ bone.matrix
    rest = arm.data.bones[hand]
    local = rest.matrix_local.inverted() @ (rest.head_local + C.r2b_vec(C.HAND_GRIP_OFFSET))
    return m @ local


def render_holds(cam, layout):
    import render_previews as RP
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 520
    figures = {}
    for set_name, poses in HOLD_SETS.items():
        coll = new_collection("GH_" + set_name)
        for i, (kit, prop, action_name, t, label) in enumerate(poses):
            arm, weapon = figure("GH_%s_%d" % (set_name, i), kit, [(prop, "RightHand")] if prop else [], coll, (0, 0, -60))
            RP.pose_at(arm, bpy.data.actions[action_name], t)
            if action_name in HOLD_BASE:                      # legs-only animation over a hold
                RP.pose_at(arm, bpy.data.actions[HOLD_BASE[action_name]], 0.0)
                RP.pose_at(arm, bpy.data.actions[action_name], t, reset=False)
            figures[(set_name, i)] = (arm, weapon, prop, action_name, t, label, coll)
    bpy.context.view_layer.update()
    checks = {}
    for (set_name, i), (arm, weapon, prop, action_name, t, label, coll) in sorted(figures.items()):
        pts = marker_points(prop) if prop else {}
        if "Support" not in pts or not weapon:
            continue
        # world position of the Support marker: the mounted parts carry the weapon frame in their parent chain
        src = [o for o in props.prop_objects(prop) if part_of(o) not in props.MARKER_NAMES][0]
        w = [o for o in weapon if o.name.endswith("_" + part_of(src))][0]
        world_of_frame = w.matrix_world @ src.matrix_world.inverted()
        support = world_of_frame @ pts["Support"]
        lh = hand_point(arm, "LeftHand")
        dist = (lh - support).length
        checks[(set_name, i)] = dist
        print("HAND_CHECK %-14s %-16s t=%.2f left hand to %s Support: %.3f studs" % (label, action_name, t, prop, dist))
    for r, (title, view, set_name) in enumerate(HOLD_ROWS):
        d = Vector(view).normalized()
        row_axis = Vector((d.y, -d.x, 0)).normalized()
        poses = HOLD_SETS[set_name]
        spacing = 4.8
        for (sn, i), fig in figures.items():
            fig[0].location = row_axis * ((i - (len(poses) - 1) / 2) * spacing) if sn == set_name else (0, 0, -60)
            fig[6].hide_render = sn != set_name
        bpy.context.view_layer.update()
        aim(cam, tuple(Vector((0, 0, 2.7))), view, spacing * len(poses) + 1.0)
        path = os.path.join(RAW_DIR, "holds_%d.png" % r)
        render_to(path)
        labels = []
        for i, p in enumerate(poses):
            txt = p[4]
            if (set_name, i) in checks and p[2] in ("Commando_Hold", "Commando_ADS", "Pistol_Hold", "Vanguard_Swing3"):
                txt += " (%.2f)" % checks[(set_name, i)]
            labels.append((txt, screen(cam, row_axis * ((i - (len(poses) - 1) / 2) * spacing))[0]))
        layout["holds"] = [e for e in layout["holds"] if e["file"] != path]
        layout["holds"].append({"file": path, "title": title, "labels": labels})
        print("RENDERED holds", r)
    for fig in figures.values():
        fig[6].hide_render = True
    layout["holds"].sort(key=lambda e: e["file"])
    scene.render.resolution_x, scene.render.resolution_y = old


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    args = C.script_args()
    path = os.path.join(RAW_DIR, "layout.json")
    layout = {"weapons": [], "kits": [], "props": [], "anims": [], "holds": [], "infected": [], "lineup": [],
              "boat": [], "boat_info": {}}
    if os.path.exists(path):
        with open(path) as fh:
            old = json.load(fh)
        layout.update({k: v for k, v in old.items() if k in layout})
    what = {}
    for a in args or ["weapons", "kits", "props", "anims", "holds", "infected", "lineup", "boat"]:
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
    if "anims" in what:
        render_anims(cam, layout, what["anims"])
    if "holds" in what:
        render_holds(cam, layout)
    if "infected" in what:
        render_infected(cam, layout, what["infected"])
    if "lineup" in what:
        render_lineup(cam, layout)
    if "boat" in what:
        render_boat(cam, layout)
    with open(path, "w") as fh:
        json.dump(layout, fh, indent=1)
    print("RENDER_OK")


if __name__ == "__main__":
    main()
