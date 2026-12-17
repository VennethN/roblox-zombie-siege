"""Review renders for the fantasy turn (docs/FANTASY.md, docs/ASSETS.md "Fantasy turn"), Cycles on the CPU.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_fantasy.py [-- what ...]

what: weapons[:Name,...], kits[:Kit_X,...], props, anims[:Name,...], holds. Nothing = everything.
Raw renders and blender/build/previews_fantasy/layout.json go to blender/build/previews_fantasy/;
compose_fantasy.py turns them into the labelled sheets in assets/previews/ (sheet_fantasy_*.png).

Reuses render_grounded.py's scene set-up, camera and mounting helpers. Prints one MARKERS line per weapon and
HAND_CHECK lines (each hand against the weapon's Grip and Support markers in the holds), like the grounded
renders.
"""

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402
import props_grounded as PG  # noqa: E402
import render_grounded as RG  # noqa: E402
import rig  # noqa: E402

RAW_DIR = os.path.join(C.BUILD_DIR, "previews_fantasy")

WEAPONS = ["Hero_BusterSword", "Hero_ArmingSword", "Hero_KiteShield", "Hero_Longbow", "Hero_Arrow", "Hero_RuneStaff",
           "Hero_Mace", "Hero_HandCrossbow", "Hero_Flintlock", "Hero_HuntingKnife"]
# Views per weapon: (label, direction the camera looks along, Blender axes). Default: the right side and a
# three-quarter view from behind; the shield shows its face (-s) and its back.
WEAPON_VIEWS = {
    "default": [("right side", (-1.0, 0.0, 0.0)), ("three-quarter", (-0.62, 0.52, -0.42))],
    "Hero_KiteShield": [("face (left of the arm)", (1.0, 0.0, 0.0)), ("back, three-quarter", (-0.7, 0.45, -0.3)),
                        ("edge-on from the front", (0.0, -1.0, 0.0))],
    "Hero_Longbow": [("right side", (-1.0, 0.0, 0.0)), ("three-quarter from behind", (-0.55, 0.6, -0.3)),
                     ("from the archer", (0.0, 1.0, -0.05))],
    "Hero_RuneStaff": [("right side", (-1.0, 0.0, 0.0)), ("three-quarter", (-0.62, 0.52, -0.42)),
                       ("head, close", (-0.62, 0.52, -0.42))],
}
KITS = ["Kit_Breaker", "Kit_Ranger", "Kit_Knight", "Kit_Arcanist", "Kit_Cleric", "Kit_Gunslinger"]


def render_weapons(cam, layout, only=()):
    scene = bpy.context.scene
    for prop in WEAPONS:
        if prop not in props.BUILDERS or (only and prop not in only):
            continue
        coll = RG.new_collection("FW_" + prop)
        objs = RG.copies(prop, coll, Matrix.Identity(4))
        pts = RG.gun_report(prop)
        lo, hi = RG.bbox(objs)
        size = hi - lo
        centre = (lo + hi) / 2
        entry = {"name": prop, "tris": PG.tri_count(objs), "length": round(max(size.y, size.z), 3), "markers": pts,
                 "views": [], "size": [round(size.x, 3), round(size.y, 3), round(size.z, 3)]}
        coll.hide_render = False
        views = WEAPON_VIEWS.get(prop, WEAPON_VIEWS["default"])
        for view, d in views:
            d = Vector(d).normalized()
            up = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((0, 1, 0))
            right = d.cross(up).normalized()
            up2 = right.cross(d).normalized()
            lo_v, hi_v, c_v = lo, hi, centre
            if view == "head, close":
                lo_v, hi_v = Vector((lo.x, 2.7, lo.z)), Vector((hi.x, hi.y, hi.z))
                c_v = (lo_v + hi_v) / 2
            corners = [Vector((x, y, z)) for x in (lo_v.x, hi_v.x) for y in (lo_v.y, hi_v.y) for z in (lo_v.z, hi_v.z)]
            w = max(c.dot(right) for c in corners) - min(c.dot(right) for c in corners)
            h = max(c.dot(up2) for c in corners) - min(c.dot(up2) for c in corners)
            aspect = scene.render.resolution_x / scene.render.resolution_y
            RG.aim(cam, c_v, d, max(w * 1.12, h * 1.12 * aspect))
            if up.z < 0.5:
                cam.rotation_euler = d.to_track_quat("-Z", "Z").to_euler()
            bpy.context.view_layer.update()
            path = os.path.join(RAW_DIR, "weapon_%s_%d.png" % (prop, len(entry["views"])))
            RG.render_to(path)
            proj = {k: RG.screen(cam, Vector(v)) for k, v in pts.items()}
            line = None
            if "Sight" in pts:
                s = Vector(pts["Sight"])
                line = [RG.screen(cam, s), RG.screen(cam, s + Vector((0, hi.y - s.y, 0)))]
            entry["views"].append({"view": view, "file": path, "markers": proj, "sight_line": line})
        if "Sight" in pts and prop != "Hero_Longbow":
            s = Vector(pts["Sight"])
            RG.aim(cam, s + Vector((0, 1, 0)), (0, 1, 0), distance=1.5, lens=38)
            bpy.context.view_layer.update()
            path = os.path.join(RAW_DIR, "weapon_%s_sight.png" % prop)
            RG.render_to(path)
            entry["views"].append({"view": "sight picture", "file": path, "markers": {}, "sight_line": None,
                                   "crosshair": True})
        coll.hide_render = True
        layout["weapons"] = [e for e in layout["weapons"] if e["name"] != prop]
        layout["weapons"].append(entry)
        print("RENDERED weapon", prop, entry["tris"], "tris", entry["size"])


KIT_VIEWS = [("front", 0), ("three-quarter", 35), ("right", 90), ("back", 180), ("left", 270)]


def render_kits(cam, layout, only=()):
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 560
    spacing = 4.4
    for kit in KITS:
        if kit not in props.BUILDERS or (only and kit not in only):
            continue
        coll = RG.new_collection("FK_" + kit)
        for i, (label, yaw) in enumerate(KIT_VIEWS):
            arm = rig.build_rig("FK_%s_%d" % (kit, i), RG.KIT_PALETTE, location=(-i * spacing, 0, 0), collection=coll)
            bpy.context.view_layer.update()
            RG.mount_kit(kit, arm, coll)
            arm.rotation_euler = (0, 0, math.radians(yaw))
        bpy.context.view_layer.update()
        coll.hide_render = False
        n = len(KIT_VIEWS)
        mid = -(n - 1) / 2 * spacing
        aspect = scene.render.resolution_x / scene.render.resolution_y
        RG.aim(cam, (mid, 0, 2.95), (0.0, -1.0, -0.1), max(n * spacing + 0.4, 6.4 * aspect))
        path = os.path.join(RAW_DIR, "kit_%s.png" % kit)
        RG.render_to(path)
        objs = [o for o in props.prop_objects(kit) if RG.part_of(o) not in props.MARKER_NAMES]
        tris = PG.tri_count(objs)
        labels = [(label, RG.screen(cam, (-i * spacing, 0, 0))[0]) for i, (label, _y) in enumerate(KIT_VIEWS)]
        layout["kits"] = [e for e in layout["kits"] if e["name"] != kit]
        layout["kits"].append({"name": kit, "file": path, "title": "%s   %d tris   %d pieces" % (kit, tris, len(objs)),
                               "labels": labels, "tris": tris})
        coll.hide_render = True
        print("RENDERED kit", kit, tris, "tris")
    layout["kits"].sort(key=lambda e: KITS.index(e["name"]))
    scene.render.resolution_x, scene.render.resolution_y = old


# ---------------------------------------------------------------------------
# World props: four views each with a figure for scale, and a dusk shot with the glow lit
# ---------------------------------------------------------------------------

PROPS = ["Wardfire", "WayfarerCache", "SpeakingStone", "Airship"]
PROP_VIEWS = [("front", 0), ("three-quarter", 40), ("side", 90), ("back", 180)]


def render_props(cam, layout):
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    layout["props"] = []
    for name in PROPS:
        if name not in props.BUILDERS:
            continue
        objs0 = [o for o in props.prop_objects(name) if RG.part_of(o) not in props.MARKER_NAMES]
        lo, hi = RG.bbox(objs0)
        size = hi - lo
        big = name == "Airship"
        scene.render.resolution_x, scene.render.resolution_y = (1500, 620) if not big else (1500, 520)
        coll = RG.new_collection("FP_" + name)
        views = PROP_VIEWS if not big else [("starboard side (bow right)", 90), ("three-quarter from the bow", 40),
                                             ("bow-on", 0)]
        reach = max(size.x, size.y) if not big else 32.0
        spacing = reach + 4.4
        for i, (_label, yaw) in enumerate(views):
            x = -i * spacing
            RG.copies(name, coll, Matrix.Translation((x, 0, 0)) @ RG.rz4(yaw), "FP%d_" % i)
            if not big:
                arm = rig.build_rig("FP_ref_%s_%d" % (name, i), RG.KIT_PALETTE, location=(x + reach / 2 + 2.5, 0.4, 0),
                                    collection=coll)
                arm.rotation_euler = (0, 0, math.radians(yaw))
        if big:
            rig.build_rig("FP_ref_ship", RG.KIT_PALETTE, location=(0.0, 3.0, 0.0), collection=coll)
        bpy.context.view_layer.update()
        coll.hide_render = False
        n = len(views)
        height = max(hi.z + 0.6, 5.6) - min(lo.z, 0)
        aspect = scene.render.resolution_x / scene.render.resolution_y
        width = max(n * spacing + 0.5, (height + 1.0) * aspect)
        mid = -(n - 1) / 2 * spacing
        zc = (max(hi.z, 5.4) + min(lo.z, 0)) / 2
        RG.aim(cam, (mid, 0, zc), (0.0, -1.0, -0.12), width, distance=90.0)
        path = os.path.join(RAW_DIR, "props_%s.png" % name)
        RG.render_to(path)
        tris = PG.tri_count(objs0)
        labels = [(label, RG.screen(cam, (-i * spacing, 0, 0))[0]) for i, (label, _y) in enumerate(views)]
        parts = [RG.part_of(o) for o in objs0]
        layout["props"].append({"name": name, "file": path, "labels": labels, "tris": tris,
                                "title": "%s   %.1f x %.1f x %.1f studs (x, front-back, height)   %d tris   parts: %s" % (
                                    name, size.x, size.y, size.z, tris, ", ".join(parts))})
        coll.hide_render = True
        print("RENDERED props", name, tris, "tris", [round(v, 2) for v in size], "min z %.2f" % lo.z)
    scene.render.resolution_x, scene.render.resolution_y = old


def render_mood(cam, layout):
    """The three ground props at dusk with their Glow parts lit, a figure beside each."""
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 700
    world = scene.world
    bg = world.node_tree.nodes.get("Background")
    old_bg = (tuple(bg.inputs["Color"].default_value), bg.inputs["Strength"].default_value)
    bg.inputs["Color"].default_value = (0.05, 0.06, 0.11, 1.0)
    bg.inputs["Strength"].default_value = 0.6
    suns = [o for o in bpy.data.objects if o.name in ("GrKey", "GrFill", "GrRim")]
    old_energy = {o.name: o.data.energy for o in suns}
    for o in suns:
        o.data.energy = {"GrKey": 0.25, "GrFill": 0.15, "GrRim": 0.5}[o.name]
        o.data.color = (0.55, 0.62, 1.0)
    coll = RG.new_collection("FM")
    lights = []
    x = 0.0
    for name, lift, power in (("Wardfire", 10.5, 900.0), ("WayfarerCache", 3.3, 140.0), ("SpeakingStone", 1.5, 60.0)):
        if name not in props.BUILDERS:
            continue
        objs = RG.copies(name, coll, Matrix.Translation((x, 0, 0)) @ RG.rz4(25), "FM_")
        for o in objs:
            if "Glow" in o.name:
                m = o.data.materials[0].copy()
                bsdf = next(nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
                bsdf.inputs["Emission Strength"].default_value = 12.0
                o.data.materials[0] = m
        lo, hi = RG.bbox(objs)
        rig.build_rig("FM_ref_%s" % name, RG.KIT_PALETTE, location=(x - (hi.x - lo.x) / 2 - 1.2, 1.2, 0), collection=coll)
        light = bpy.data.objects.new("FM_L_" + name, bpy.data.lights.new("FM_L_" + name, "POINT"))
        light.data.energy = power
        light.data.color = (1.0, 0.62, 0.32) if name != "SpeakingStone" else (0.45, 0.8, 1.0)
        light.data.shadow_soft_size = 0.4
        light.location = (x, -0.4 if name == "WayfarerCache" else 0.9, lift)
        coll.objects.link(light)
        lights.append(light)
        x += (hi.x - lo.x) + 5.5
    ground = bpy.data.meshes.new("FM_ground")
    import bmesh
    bm = bmesh.new()
    props.bm_box(bm, Vector((x / 2 - 3, 0, -0.05)), (x + 30, 30, 0.1))
    bm.to_mesh(ground)
    bm.free()
    g = bpy.data.objects.new("FM_ground", ground)
    g.data.materials.append(rig.get_material("FM_ground_mat", (0.20, 0.21, 0.17), roughness=0.95))
    coll.objects.link(g)
    bpy.context.view_layer.update()
    coll.hide_render = False
    RG.aim(cam, (x / 2 - 4.5, 0, 5.2), (0.15, -1.0, -0.2), None, distance=34.0, lens=32)
    path = os.path.join(RAW_DIR, "mood.png")
    RG.render_to(path)
    layout["mood"] = [{"file": path, "title": "At dusk, lit: Wardfire (kindled), WayfarerCache, SpeakingStone",
                       "labels": []}]
    coll.hide_render = True
    bg.inputs["Color"].default_value = old_bg[0]
    bg.inputs["Strength"].default_value = old_bg[1]
    for o in suns:
        o.data.energy = old_energy[o.name]
        o.data.color = (1.0, 1.0, 1.0)
    scene.render.resolution_x, scene.render.resolution_y = old
    print("RENDERED mood")


# ---------------------------------------------------------------------------
# Animations: five frames each with the hero's kit and weapons mounted as the game mounts them
# ---------------------------------------------------------------------------

ANIM_LOADOUT = {
    # preview kind: (kit, [(prop, hand)])
    "greatsword": ("Kit_Breaker", [("Hero_BusterSword", "RightHand")]),
    "bow": ("Kit_Ranger", [("Hero_Longbow", "LeftHand")]),
    "staff": ("Kit_Arcanist", [("Hero_RuneStaff", "RightHand")]),
    "spell": ("Kit_Arcanist", [("Hero_RuneStaff", "RightHand")]),
    "swordshield": ("Kit_Knight", [("Hero_ArmingSword", "RightHand"), ("Hero_KiteShield", "LeftHand")]),
    "crossbow": ("Kit_Cleric", [("Hero_HandCrossbow", "RightHand")]),
    "flintlock": ("Kit_Gunslinger", [("Hero_Flintlock", "RightHand"), ("Hero_Flintlock", "LeftHand")]),
    "banner": ("Kit_Knight", [("pole", "RightHand")]),
}
ANIM_VIEW = Vector((-1.0, -0.62, -0.22))
ROW_AXIS = Vector((ANIM_VIEW.y, -ANIM_VIEW.x, 0)).normalized()
SPACING = 7.4
N_FRAMES = 5
BOW_BRACE, BOW_DRAW, BOW_ARROW_U = -0.5, 2.1, 0.33


def pole(arm, hand, coll):
    """A preview-only banner pole along the hand's weapon axis (the game spawns its own banner)."""
    import bmesh
    bone = arm.data.bones[hand]
    grip = arm.matrix_world @ (bone.head_local + C.r2b_vec(C.HAND_GRIP_OFFSET))
    world = Matrix.Translation(grip) @ arm.matrix_world.to_3x3().to_4x4() @ RG.MOUNT_ROT
    mesh = bpy.data.meshes.new("pole")
    bm = bmesh.new()
    props.bm_cylinder(bm, (0, -2.4, 0), (0, 2.3, 0), 0.07, segments=8)
    props.bm_box(bm, Vector((0.0, -2.0, -0.6)), (0.04, 0.9, 1.1))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("%s_pole" % arm.name, mesh)
    obj.data.materials.append(rig.get_material("pole_mat", (0.35, 0.25, 0.15), roughness=0.7))
    coll.objects.link(obj)
    rig.bone_parent(obj, arm, hand, world)
    return [obj]


def hero_figure(name, kind, coll, location=(0, 0, 0)):
    kit, loadout = ANIM_LOADOUT[kind]
    arm = rig.build_rig(name, RG.KIT_PALETTE, location=location, collection=coll)
    bpy.context.view_layer.update()
    weapons = {}
    for prop, hand in loadout:
        weapons[(prop, hand)] = pole(arm, hand, coll) if prop == "pole" else RG.mount(prop, arm, hand, coll)
    RG.mount_kit(kit, arm, coll)
    return arm, weapons


def frame_of(weapon_objs, prop):
    """World matrix of a mounted weapon's modelling frame (from one of its parts)."""
    src = [o for o in props.prop_objects(prop) if RG.part_of(o) not in props.MARKER_NAMES][0]
    w = [o for o in weapon_objs if o.name.endswith("_" + RG.part_of(src))][0]
    return w.matrix_world @ src.matrix_world.inverted()


def place_arrow(arm, weapons, coll, cache):
    """For the bow: an arrow on the bow's arrow line, its nock where the right hand pulls the string."""
    if ("Hero_Longbow", "LeftHand") not in weapons or "Hero_Arrow" not in props.BUILDERS:
        return
    bow_frame = frame_of(weapons[("Hero_Longbow", "LeftHand")], "Hero_Longbow")
    rh = RG.hand_point(arm, "RightHand")
    local = bow_frame.inverted() @ rh
    f = max(-BOW_DRAW, min(BOW_BRACE, local.y))
    if (local - Vector((0, f, BOW_ARROW_U))).length > 0.6:
        f = BOW_BRACE
    m = bow_frame @ Matrix.Translation((0, f, BOW_ARROW_U))
    key = arm.name
    if key not in cache:
        cache[key] = RG.copies("Hero_Arrow", coll, Matrix.Identity(4), "AR_%s_" % arm.name)
        cache[key + "_base"] = [o.matrix_world.copy() for o in cache[key]]
    for o, base in zip(cache[key], cache[key + "_base"]):
        o.matrix_world = m @ base


def render_anims(cam, layout, only=()):
    import anim_fantasy
    import render_previews as RP
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 470
    names = [n for n in anim_fantasy.FANTASY if not only or n in only]
    span = (N_FRAMES - 1) * SPACING
    mid = ROW_AXIS * (span / 2)
    groups = {}
    arrows = {}
    for name in names:
        action = bpy.data.actions.get(name)
        if action is None:
            continue
        kind = action["preview"]
        if kind not in groups:
            coll = RG.new_collection("FA_" + kind)
            figs = []
            for i in range(N_FRAMES):
                figs.append(hero_figure("FA_%s_%d" % (kind, i), kind, coll, tuple(ROW_AXIS * (i * SPACING))))
            groups[kind] = (coll, figs)
        coll, figs = groups[kind]
        for c, _f in groups.values():
            c.hide_render = c is not coll
        times = RP.sample_times(action)
        for (arm, weapons), t in zip(figs, times):
            RP.pose_at(arm, action, t)
        bpy.context.view_layer.update()
        if kind == "bow":
            for arm, weapons in figs:
                place_arrow(arm, weapons, coll, arrows)
            bpy.context.view_layer.update()
        full_body = action["keys_kind"] == "Full"
        RG.aim(cam, (mid.x, mid.y, 3.6 if not full_body else 3.3), ANIM_VIEW, span + 7.6)
        path = os.path.join(RAW_DIR, "anim_%s.png" % name)
        RG.render_to(path)
        base = action.get("preview_base") or ""
        layout["anims"] = [e for e in layout["anims"] if e["name"] != name]
        layout["anims"].append({
            "name": name, "file": path, "length": float(action["length"]), "loop": bool(action["loop"]),
            "priority": action["priority"], "keys": "Legs + LowerTorso" if action["keys_kind"] == "Legs" else action["keys_kind"],
            "impact": float(action.get("impact", -1)), "times": times,
            "label_x": [RG.screen(cam, ROW_AXIS * (i * SPACING))[0] for i in range(N_FRAMES)],
            "note": ("over " + base if base else "") + ("   (%s)" % ", ".join(p for p, _h in ANIM_LOADOUT[kind][1])),
        })
        print("RENDERED anim", name)
    for c, _f in groups.values():
        c.hide_render = True
    order = {n: i for i, n in enumerate(anim_fantasy.FANTASY)}
    layout["anims"].sort(key=lambda e: order.get(e["name"], 999))
    scene.render.resolution_x, scene.render.resolution_y = old


_HOLDS_A = [("greatsword", "Greatsword_Hold", 0.0), ("bow", "Bow_Hold", 0.0), ("bow", "Bow_Draw", 0.6),
            ("staff", "Staff_Hold", 0.0)]
_HOLDS_B = [("swordshield", "SwordShield_Hold", 0.0), ("swordshield", "Shield_Block", 0.3),
            ("crossbow", "Crossbow_Hold", 0.0), ("flintlock", "Flintlock_Hold", 0.0)]
_FEET = [("greatsword", "Greatsword_Heavy", 0.32), ("greatsword", "Greatsword_Heavy", 0.55),
         ("greatsword", "Earth_Slam", 0.5), ("banner", "Banner_Plant", 0.5)]
HOLD_ROWS = [
    ("Holds from the front left (the other hand to the weapon's Support or the bow's nock, studs)", (0.55, -1.0, -0.15),
     _HOLDS_A),
    ("The same from the right side", (-1.0, -0.3, -0.12), _HOLDS_A),
    ("Sword and shield, crossbow, twin flintlocks, from the front left", (0.55, -1.0, -0.15), _HOLDS_B),
    ("The same from the right side", (-1.0, -0.3, -0.12), _HOLDS_B),
    ("Feet on the ground: the Full animations at their key frames, from the right side", (-1.0, -0.05, -0.06), _FEET),
]
SUPPORT_OF = {"greatsword": ("Hero_BusterSword", "RightHand", "Support"), "staff": ("Hero_RuneStaff", "RightHand", "Support"),
              "crossbow": ("Hero_HandCrossbow", "RightHand", "Support"), "bow": ("Hero_Longbow", "LeftHand", "Sight")}


def render_holds(cam, layout):
    import render_previews as RP
    scene = bpy.context.scene
    old = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = 1500, 640
    layout["holds"] = []
    sets = HOLD_ROWS
    arrows = {}
    for r, (title, view, poses) in enumerate(sets):
        coll = RG.new_collection("FH_%d" % r)
        d = Vector(view).normalized()
        row_axis = Vector((d.y, -d.x, 0)).normalized()
        spacing = 7.0
        labels = []
        figs = []
        for i, (kind, action_name, t) in enumerate(poses):
            loc = row_axis * ((i - (len(poses) - 1) / 2) * spacing)
            arm, weapons = hero_figure("FH_%d_%d" % (r, i), kind, coll, tuple(loc))
            RP.pose_at(arm, bpy.data.actions[action_name], t)
            figs.append((arm, weapons, kind, action_name, t, loc))
        bpy.context.view_layer.update()
        for arm, weapons, kind, action_name, t, loc in figs:
            if kind == "bow":
                place_arrow(arm, weapons, coll, arrows)
        bpy.context.view_layer.update()
        for arm, weapons, kind, action_name, t, loc in figs:
            label = "%s %.2f" % (action_name, t)
            if kind in SUPPORT_OF:
                prop, hand, mk = SUPPORT_OF[kind]
                pts = RG.marker_points(prop)
                fr = frame_of(weapons[(prop, hand)], prop)
                other = "LeftHand" if hand == "RightHand" else "RightHand"
                if kind == "bow":
                    target = fr @ Vector((0, -BOW_DRAW if t > 0.5 else BOW_BRACE, BOW_ARROW_U))
                else:
                    target = fr @ pts[mk]
                dist = (RG.hand_point(arm, other) - target).length
                label += " (%.2f)" % dist
                print("HAND_CHECK %-18s t=%.2f %s to %s %s: %.3f studs" % (action_name, t, other, prop,
                                                                         "nock" if kind == "bow" else mk, dist))
            labels.append((label, RG.screen(cam, loc)[0] if False else None, loc))
        coll.hide_render = False
        RG.aim(cam, (0, 0, 3.0), view, spacing * len(poses) + 0.6)
        bpy.context.view_layer.update()
        path = os.path.join(RAW_DIR, "holds_%d.png" % r)
        RG.render_to(path)
        layout["holds"].append({"file": path, "title": title,
                                "labels": [(lab, RG.screen(cam, loc)[0]) for lab, _x, loc in labels]})
        coll.hide_render = True
        print("RENDERED holds", r)
    scene.render.resolution_x, scene.render.resolution_y = old


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    args = C.script_args()
    path = os.path.join(RAW_DIR, "layout.json")
    layout = {"weapons": [], "kits": [], "props": [], "anims": [], "holds": [], "mood": []}
    if os.path.exists(path):
        with open(path) as fh:
            old = json.load(fh)
        layout.update({k: v for k, v in old.items() if k in layout})
    what = {}
    for a in args or ["weapons", "kits", "props", "anims", "holds"]:
        key, _, names = a.partition(":")
        what[key] = tuple(n for n in names.split(",") if n)
    cam = RG.setup()
    if "weapons" in what:
        render_weapons(cam, layout, what["weapons"])
        order = {n: i for i, n in enumerate(WEAPONS)}
        layout["weapons"].sort(key=lambda e: order.get(e["name"], 99))
    if "kits" in what:
        render_kits(cam, layout, what["kits"])
    if "props" in what:
        render_props(cam, layout)
        render_mood(cam, layout)
    if "anims" in what:
        render_anims(cam, layout, what["anims"])
    if "holds" in what:
        render_holds(cam, layout)
    with open(path, "w") as fh:
        json.dump(layout, fh, indent=1)
    print("RENDER_OK")


if __name__ == "__main__":
    main()
