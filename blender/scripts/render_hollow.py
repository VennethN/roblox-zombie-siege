"""Review renders of the Hollow's sets (hollow_grounded.py) and the dragon Cindermaw (dragon_grounded.py), Cycles on
the CPU:

    lune run blender/tools/dragon_poses.luau > blender/build/dragon_poses.json
    blender -b blender/build/hollow_assets.blend -P blender/scripts/render_hollow.py [-- gear[:Inf_X,...] lineup dragon]

gear: each set on the blocky R15 rig at its Enemies.luau scale and colours, five views (as the grounded sheets).
lineup: silhouettes of the roster at game scale, front and side. dragon: the dragon posed exactly as the game poses
it (the procedural poses of DragonRig.luau, dumped by dragon_poses.luau), from three sides, a Husk beside it for
scale. Raw renders and blender/build/previews_hollow/layout.json; compose_hollow.py makes the sheets.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402  (first: it imports every builder module in order)
import hollow_grounded as HG  # noqa: E402
import props_grounded as PG  # noqa: E402
import render_grounded as RG  # noqa: E402

RAW = os.path.join(C.BUILD_DIR, "previews_hollow")
POSES = os.path.join(C.BUILD_DIR, "dragon_poses.json")
GEAR = [n for n in HG.HOLLOW_BUILDERS if n != "Boss_Dragon"]

# Roblox (x, y, z) -> Blender (x, -z, y)
R2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def render_gear(cam, layout, only=()):
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 1500, 600
    cfgs = RG.enemy_config()
    for gear in GEAR:
        if only and gear not in only:
            continue
        kind, shown = HG.HOLLOW_KIND[gear]
        cfg = cfgs[kind]
        scale = cfg["Scale"]
        lo, hi = RG.gear_extent(gear)
        reach = max(abs(lo.x), abs(hi.x), abs(lo.y), abs(hi.y), 2.0)
        spacing = (2 * reach + 0.7) * scale
        coll = RG.new_collection("HG_" + gear)
        for i, (_label, yaw) in enumerate(RG.INFECTED_VIEWS):
            RG.infected_figure("HG_%s_%d" % (gear, i), gear, cfg, coll, (-i * spacing, 0, 0), yaw)
        bpy.context.view_layer.update()
        coll.hide_render = False
        n = len(RG.INFECTED_VIEWS)
        height = max(hi.z, 5.3) * scale
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(n * spacing, (height + 0.8 * scale) * aspect)
        mid = -(n - 1) / 2 * spacing
        RG.aim(cam, (mid, 0, height / 2 + 0.1 * scale), (0.0, -1.0, -0.1), width)
        path = os.path.join(RAW, "gear_%s.png" % gear)
        RG.render_to(path)
        objs = [o for o in props.prop_objects(gear) if RG.part_of(o) not in props.MARKER_NAMES]
        tris = PG.tri_count(objs)
        labels = [(label, RG.screen(cam, (-i * spacing, 0, 0))[0]) for i, (label, _y) in enumerate(RG.INFECTED_VIEWS)]
        layout["gear"] = [e for e in layout["gear"] if e["name"] != gear]
        layout["gear"].append({
            "name": gear, "file": path, "labels": labels, "tris": tris,
            "title": "%s   %s (%s, scale %.2f)   %d tris   %d pieces" % (gear, shown, kind, scale, tris, len(objs)),
        })
        coll.hide_render = True
        print("RENDERED gear", gear, tris)
    layout["gear"].sort(key=lambda e: GEAR.index(e["name"]))


def render_lineup(cam, layout):
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 1500, 420
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = "RGBA"
    cfgs = RG.enemy_config()
    rows = [("The Hollow, front", GEAR[:10], 0), ("The Hollow, side", GEAR[:10], 90),
            ("The Drowned Queen and the Frost Giant, front and side", GEAR[10:] + GEAR[10:], None)]
    layout["lineup"] = []
    for r, (title, names, yaw) in enumerate(rows):
        coll = RG.new_collection("HL_%d" % r)
        x = 0.0
        placed = []
        for i, gear in enumerate(names):
            kind, shown = HG.HOLLOW_KIND[gear]
            cfg = cfgs[kind]
            view = yaw if yaw is not None else (0 if i < len(names) // 2 else 90)
            lo, hi = RG.gear_extent(gear)
            w = max(4.0 if view == 0 else 1.4, (hi.x - lo.x) if view == 0 else (hi.y - lo.y))
            x -= w * cfg["Scale"] / 2
            RG.infected_figure("HL_%d_%d" % (r, i), gear, cfg, coll, (x, 0, 0), view)
            placed.append((shown, x))
            x -= w * cfg["Scale"] / 2 + 0.8
        bpy.context.view_layer.update()
        coll.hide_render = False
        height = 7.6 * 1.5 if yaw is not None else 6.6 * 2.8
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(-x + 0.8, height * aspect)
        RG.aim(cam, (x / 2, 0, height / 2), (0.0, -1.0, 0.0), width)
        path = os.path.join(RAW, "lineup_%d.png" % r)
        RG.render_to(path)
        layout["lineup"].append({"file": path, "title": title,
                                 "labels": [(n, RG.screen(cam, (px, 0, 0))[0]) for n, px in placed]})
        coll.hide_render = True
    scene.render.film_transparent = False
    scene.render.image_settings.color_mode = "RGB"


def segment_of(name):
    """DragonRig.segmentOf: "Head", "Head_Horns", "Glow_Head" -> "Head"."""
    key = name[5:] if name.startswith("Glow_") else name
    best = None
    for seg in DRAGON_SEGMENTS:
        if key == seg or key.startswith(seg + "_"):
            if best is None or len(seg) > len(best):
                best = seg
    return best


DRAGON_SEGMENTS = []


def pose_matrices(data, shot):
    """Each segment's delta transform (Roblox space) for a pose: parent's * J * T * J^-1."""
    joints, parents, tf = data["Joints"], data["Parents"], shot["Transforms"]
    delta = {"HumanoidRootPart": Matrix.Identity(4)}
    pending = list(joints)
    while pending:
        for name in list(pending):
            parent = parents[name]
            if parent in delta:
                c = tf.get(name)
                t = Matrix.Identity(4)
                if c:
                    t = Matrix(((c[0], c[1], c[2], c[9]), (c[3], c[4], c[5], c[10]), (c[6], c[7], c[8], c[11]),
                                (0, 0, 0, 1)))
                j = Matrix.Translation(Vector(joints[name]))
                delta[name] = delta[parent] @ j @ t @ j.inverted()
                pending.remove(name)
    return delta


DRAGON_VIEWS = [("three-quarter", (0.62, 0.72, 0.34), 42), ("side", (1.0, 0.0, 0.0), None),
                ("front", (0.0, 1.0, 0.0), None)]


def posed_dragon(data, shot, coll, offset):
    delta = pose_matrices(data, shot)
    out = []
    for src in props.prop_objects("Boss_Dragon"):
        part = RG.part_of(src)
        if part in props.MARKER_NAMES:
            continue
        seg = segment_of(part)
        obj = src.copy()
        obj.name = "HD_%s_%s" % (shot["Pose"], part)
        coll.objects.link(obj)
        m = R2B @ delta.get(seg, Matrix.Identity(4)) @ R2B.inverted()
        obj.matrix_world = Matrix.Translation(offset) @ m @ src.matrix_world
        out.append(obj)
    return out


def render_dragon(cam, layout):
    global DRAGON_SEGMENTS
    with open(POSES) as fh:
        data = json.load(fh)
    DRAGON_SEGMENTS = list(data["Joints"])
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 760, 470
    cfgs = RG.enemy_config()
    layout["dragon"] = []
    # A Husk beside it for scale.
    for k, shot in enumerate(data["Shots"]):
        coll = RG.new_collection("HD_%d" % k)
        objs = posed_dragon(data, shot, coll, Vector((0, 0, 0)))
        husk, _ = RG.infected_figure("HD_Husk_%d" % k, "Inf_Shambler", cfgs["Shambler"], coll, (-9.0, -8.0, 0), 20)
        bpy.context.view_layer.update()
        coll.hide_render = False
        lo, hi = RG.bbox(objs)
        centre = (lo + hi) / 2
        size = hi - lo
        views = []
        for label, direction, lens in DRAGON_VIEWS:
            d = Vector(direction).normalized()
            look = Vector((-d.x, -d.y, -d.z))
            if lens:
                RG.aim(cam, centre, look, None, distance=78, lens=lens)
            else:
                span = max(size.y if label == "side" else size.x, size.z * 1.62) * 1.1 + 4
                RG.aim(cam, centre, look, span)
            path = os.path.join(RAW, "dragon_%02d_%s.png" % (k, label.replace(" ", "")))
            RG.render_to(path)
            views.append({"file": path, "view": label})
        layout["dragon"].append({
            "pose": shot["Pose"], "time": shot["Time"], "views": views,
            "size": [round(size.x, 1), round(size.y, 1), round(size.z, 1)],
        })
        coll.hide_render = True
        print("RENDERED dragon", shot["Pose"], shot["Time"])
    objs = [o for o in props.prop_objects("Boss_Dragon") if RG.part_of(o) not in props.MARKER_NAMES]
    layout["dragon_info"] = {"tris": PG.tri_count(objs), "pieces": len(objs)}


def main():
    os.makedirs(RAW, exist_ok=True)
    args = C.script_args()
    path = os.path.join(RAW, "layout.json")
    layout = {"gear": [], "lineup": [], "dragon": [], "dragon_info": {}}
    if os.path.exists(path):
        with open(path) as fh:
            layout.update(json.load(fh))
    what = {}
    for a in args or ["gear", "lineup", "dragon"]:
        key, _, names = a.partition(":")
        what[key] = tuple(n for n in names.split(",") if n)
    cam = RG.setup()
    if "gear" in what:
        render_gear(cam, layout, what["gear"])
    if "lineup" in what:
        render_lineup(cam, layout)
    if "dragon" in what:
        render_dragon(cam, layout)
    with open(path, "w") as fh:
        json.dump(layout, fh, indent=1)
    print("HOLLOW_RENDER_OK")


if __name__ == "__main__":
    main()
