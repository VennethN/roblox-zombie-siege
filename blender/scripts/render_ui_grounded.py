"""UI images of the grounded rebuild (docs/ASSETS.md, "UI images"): class portraits, item icons and ability
icons, rendered from the real models (and a few small models made only for the icons).

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_ui_grounded.py [-- Name ...]
    python3 blender/scripts/ui_post.py grounded

Writes 256 x 256 transparent renders to blender/build/ui_grounded/; ui_post.py (grounded mode) desaturates
them, adds the thin dark outline (no coloured glow) and writes assets/ui/<Name>.png and
assets/previews/ui_sheet_grounded.png. Lighting: a warm key, a cool fill and a strong rim light from behind.
Icons are laid out in the X/Z plane and seen by an orthographic camera looking along +Y, like render_ui.py.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402
import props_grounded as PG  # noqa: E402
import rig  # noqa: E402
from props_grounded import add_finish, box, cyl, lathe, sphere, torus, tube, band  # noqa: E402
from render_ui import diagonal, frame_camera  # noqa: E402
from gadgets_grounded import plus_face  # noqa: E402

RAW_DIR = os.path.join(C.BUILD_DIR, "ui_grounded")
SIZE = 256

for name, key, rgb, rough in (
    ("ui_bandage", "cloth", (0.86, 0.85, 0.80), 0.9), ("ui_pack_od", "canvas", (0.33, 0.36, 0.24), 0.8),
    ("ui_splint", "polymer", (0.42, 0.44, 0.38), 0.7), ("ui_strap", "webbing", (0.16, 0.17, 0.15), 0.8),
    ("ui_injector", "polymer", (0.55, 0.56, 0.55), 0.5), ("ui_injector_cap", "polymer", (0.80, 0.62, 0.18), 0.5),
    ("ui_cord", "cloth", (0.40, 0.42, 0.30), 0.85), ("ui_vest_tan", "canvas", (0.55, 0.47, 0.33), 0.85),
    ("ui_vest_od", "canvas", (0.30, 0.33, 0.22), 0.85), ("ui_helmet", "paint", (0.32, 0.35, 0.24), 0.6),
    ("ui_mask", "rubber", (0.09, 0.09, 0.095), 0.8), ("ui_mask_lens", "lens", (0.30, 0.36, 0.40), 0.05),
    ("ui_boot", "leather", (0.20, 0.15, 0.11), 0.7), ("ui_sole", "rubber", (0.06, 0.06, 0.06), 0.9),
    ("ui_skin", "cloth", (0.66, 0.52, 0.40), 0.7), ("ui_lines", "paint", (0.82, 0.82, 0.80), 0.6),
    ("ui_smoke", "cloth", (0.55, 0.55, 0.55), 0.95),
):
    add_finish(name, key, rgb, rough)


def setup():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 28
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.get("UIGroundedWorld") or bpy.data.worlds.new("UIGroundedWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.55, 0.56, 0.58, 1.0)
    bg.inputs["Strength"].default_value = 0.55
    scene.world = world
    for name, energy, rot, color in (("UIGKey", 3.4, (42, 12, 205), (1.0, 0.95, 0.88)),
                                     ("UIGFill", 1.0, (62, -18, 25), (0.85, 0.9, 1.0)),
                                     ("UIGRim", 5.0, (118, 0, 180), (1.0, 1.0, 1.0))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy = energy
        light.data.color = color
        light.rotation_euler = tuple(math.radians(a) for a in rot)
        scene.collection.objects.link(light)
    cam = bpy.data.objects.new("UIGCam", bpy.data.cameras.new("UIGCam"))
    cam.data.type = "ORTHO"
    scene.collection.objects.link(cam)
    scene.camera = cam
    for coll in bpy.data.collections:
        coll.hide_render = True
    return cam


def new_collection(name):
    coll = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(coll)
    return coll


def shape(coll, name, build, finish):
    obj = PG.gpart("UIG_" + name, build, finish, coll)
    return obj


def copy_model(coll, prop, matrix):
    out = []
    for src in props.prop_objects(prop):
        if src.name.split("__", 1)[1] in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.name = "UIG_" + src.name
        coll.objects.link(obj)
        obj.matrix_world = matrix @ src.matrix_world
        out.append(obj)
    return out


def turned(yaw=-35, tilt=0, scale=1.0, offset=(0, 0, 0)):
    """Props (front +Y, up +Z) turned towards the camera (which looks along +Y from -Y)."""
    return (Matrix.Translation(offset) @ Matrix.Rotation(math.radians(tilt), 4, "X") @
            Matrix.Rotation(math.radians(180 + yaw), 4, "Z") @ Matrix.Scale(scale, 4))


# ---------------------------------------------------------------------------
# Small models made only for the icons (X right, Z up, facing -Y = the camera)
# ---------------------------------------------------------------------------

def m_bandage(coll):
    def roll(bm):
        lathe(bm, [(-0.45, 0.42), (-0.44, 0.45), (0.44, 0.45), (0.45, 0.42)], seg=24, axis="Y")
        for i in range(4):
            torus(bm, (0, -0.45 + i * 0.3, 0), 0.452, 0.012, seg=24, rseg=4, axis="Y")
    def tail(bm):
        band(bm, [(0.0, -0.45), (0.0, -0.75), (-0.2, -1.05), (-0.25, -1.25)], 0.012, -0.4, 0.4)
    o1 = shape(coll, "roll", roll, "ui_bandage")
    o2 = shape(coll, "tail", lambda bm: box(bm, (0.42, -0.1, -0.55), (0.6, 0.02, 0.7), 0.01), "ui_bandage")
    for o in (o1, o2):
        o.matrix_world = Matrix.Rotation(math.radians(70), 4, "Z") @ Matrix.Rotation(math.radians(25), 4, "X")
    del tail


def m_trauma_pad(coll):
    shape(coll, "pack", lambda bm: box(bm, (0, 0, 0), (1.6, 0.25, 1.1), 0.12, seg=2), "ui_pack_od")
    shape(coll, "seal", lambda bm: box(bm, (0, 0, 0.62), (1.66, 0.12, 0.14), 0.03), "ui_pack_od")
    shape(coll, "plus", lambda bm: plus_face(bm, (0, -0.14, -0.05), 0.5, 0.15, 0.03), "med_white")
    shape(coll, "tear", lambda bm: box(bm, (0.72, -0.13, 0.62), (0.1, 0.03, 0.1), 0.01), "ui_strap")


def m_splint(coll):
    def pad(bm):
        box(bm, (0, 0, 0.0), (0.5, 0.12, 1.6), 0.04)
        box(bm, (0, 0.33, -0.78), (0.5, 0.78, 0.12), 0.04)
        box(bm, (0, 0.66, 0.0), (0.5, 0.12, 1.6), 0.04)
    shape(coll, "splint", pad, "ui_splint")
    shape(coll, "straps", lambda bm: [box(bm, (0, 0.33, z), (0.54, 0.82, 0.12), 0.02) for z in (-0.3, 0.45)], "ui_strap")
    for o in coll.objects:
        o.matrix_world = Matrix.Rotation(math.radians(-35), 4, "Z") @ Matrix.Rotation(math.radians(15), 4, "Y")


def m_medkit(coll):
    shape(coll, "case", lambda bm: box(bm, (0, 0, 0), (1.6, 0.6, 1.1), 0.08, seg=2), "case_olive")
    shape(coll, "handle", lambda bm: torus(bm, (0, 0, 0.56), 0.28, 0.05, seg=14, rseg=6, axis="Y", arc=180), "polymer")
    shape(coll, "latches", lambda bm: [box(bm, (x, -0.31, 0.38), (0.14, 0.04, 0.16), 0.01) for x in (-0.5, 0.5)],
          "frame_steel")
    shape(coll, "plus", lambda bm: plus_face(bm, (0, -0.315, -0.08), 0.5, 0.15, 0.03), "med_white")


def m_injector(coll, angle=-40):
    def body(bm):
        lathe(bm, [(-0.9, 0.1), (-0.85, 0.13), (0.55, 0.13), (0.6, 0.11)], seg=16, axis="Z")
        box(bm, (0.0, -0.12, 0.0), (0.12, 0.03, 0.6), 0.01)                        # window
    def cap(bm):
        lathe(bm, [(0.58, 0.12), (0.6, 0.14), (0.95, 0.14), (1.0, 0.1)], seg=16, axis="Z")
    def tip(bm):
        lathe(bm, [(-1.1, 0.06), (-1.05, 0.11), (-0.9, 0.12)], seg=16, axis="Z")
    objs = [shape(coll, "inj", body, "ui_injector"), shape(coll, "cap", cap, "ui_injector_cap"),
            shape(coll, "tip", tip, "polymer")]
    for o in objs:
        o.matrix_world = Matrix.Rotation(math.radians(angle), 4, "Y")
    return objs


def m_lifeline(coll):
    def coil(bm):
        for i in range(4):
            torus(bm, (0, 0.02 * i, 0.04 * i), 0.55 + 0.03 * i, 0.05, seg=24, rseg=5, axis="Y")
    shape(coll, "coil", coil, "ui_cord")
    def biner(bm):
        torus(bm, (0.72, -0.05, -0.45), 0.2, 0.035, seg=16, rseg=5, axis="Y")
        box(bm, (0.92, -0.05, -0.45), (0.05, 0.05, 0.3), 0.01)
    shape(coll, "biner", biner, "worn_steel")
    shape(coll, "tag", lambda bm: box(bm, (-0.62, -0.08, -0.55), (0.34, 0.04, 0.44), 0.04), "case_grey")
    shape(coll, "plus", lambda bm: plus_face(bm, (-0.62, -0.11, -0.55), 0.22, 0.07, 0.02), "md_plus")


def m_vest(coll, heavy):
    fin = "ui_vest_od" if heavy else "ui_vest_tan"
    def vest(bm):
        w, h = (1.5, 1.35) if heavy else (1.35, 1.25)
        box(bm, (0, 0, 0), (w, 0.2 if heavy else 0.14, h), 0.1, seg=2)
        for x in (-0.42, 0.42):                                                       # shoulder straps
            box(bm, (x, 0.05, h / 2 + 0.12), (0.28, 0.12, 0.34), 0.04)
        box(bm, (0, 0.02, -h / 2 + 0.15), (w + 0.3, 0.16, 0.3), 0.06)                # cummerbund
    shape(coll, "vest", vest, fin)
    if heavy:
        shape(coll, "pouches", lambda bm: [box(bm, (x, -0.2, -0.2), (0.4, 0.2, 0.48), 0.04) for x in (-0.45, 0.0, 0.45)],
              "ui_vest_tan")
    else:
        shape(coll, "flap", lambda bm: box(bm, (0, -0.1, 0.2), (0.7, 0.05, 0.4), 0.04), "ui_strap")


def m_helmet(coll):
    import kits_grounded as K

    def shell(bm):
        # rounder than the kit's (that one must cover a blocky head's corners), with a lip at the rim
        K.dome(bm, 4.5, 5.42, 0.74, 0.8, flare=0.06, back_drop=0.16, front_lift=0.3, q_profile=0.75, q_plan=0.85)
        rim = [f for f in bm.faces if len(f.verts) > 8]                   # open the flat bottom: a shell
        bmesh.ops.delete(bm, geom=rim, context="FACES_ONLY")
        bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=0.04)
    o = shape(coll, "helmet", shell, "ui_helmet")
    rails = shape(coll, "rails", lambda bm: (K.rbox(bm, (0.74, 4.78, 0.02), (0.06, 0.1, 0.7), 0.015),
                                             K.rbox(bm, (-0.74, 4.78, 0.02), (0.06, 0.1, 0.7), 0.015),
                                             K.rbox(bm, (0, 5.02, -0.76), (0.3, 0.2, 0.1), 0.03),
                                             K.rbox(bm, (0.7, 4.35, -0.1), (0.04, 0.5, 0.06), 0.01),
                                             K.rbox(bm, (-0.7, 4.35, -0.1), (0.04, 0.5, 0.06), 0.01)), "polymer")
    for ob in (o, rails):
        ob.matrix_world = (Matrix.Rotation(math.radians(-14), 4, "X") @ Matrix.Rotation(math.radians(125), 4, "Z") @
                           Matrix.Translation((0, 0, -4.9)))


def m_gasmask(coll):
    def mask(bm):
        box(bm, (0, 0, 0), (1.1, 0.5, 1.3), 0.25, seg=2)
        box(bm, (0, -0.2, -0.45), (0.6, 0.4, 0.45), 0.12)                             # snout
        for x in (-0.62, 0.62):
            box(bm, (x, 0.3, 0.2), (0.12, 0.6, 0.12), 0.03)                          # head straps
    shape(coll, "mask", mask, "ui_mask")
    shape(coll, "lenses", lambda bm: [cyl(bm, (x, -0.24, 0.22), (x, -0.3, 0.22), 0.22, 18) for x in (-0.27, 0.27)],
          "ui_mask_lens")
    shape(coll, "filter", lambda bm: (cyl(bm, (0.45, -0.45, -0.5), (0.75, -0.7, -0.62), 0.24, 18),
                                      cyl(bm, (0.42, -0.42, -0.48), (0.48, -0.48, -0.51), 0.17, 18)), "vg_filters")
    for o in coll.objects:
        o.matrix_world = Matrix.Rotation(math.radians(-20), 4, "Z")


def m_ammo_box(coll):
    shape(coll, "can", lambda bm: box(bm, (0, 0, 0), (1.5, 0.6, 1.0), 0.04), "ammo_can")
    shape(coll, "lid", lambda bm: (box(bm, (0, 0, 0.54), (1.54, 0.64, 0.1), 0.02),
                                   torus(bm, (0, 0, 0.62), 0.22, 0.04, seg=12, rseg=5, axis="Y", arc=180)), "ammo_can")
    shape(coll, "latch", lambda bm: box(bm, (0.6, -0.33, 0.4), (0.2, 0.06, 0.25), 0.02), "frame_steel")
    for o in coll.objects:
        o.matrix_world = Matrix.Rotation(math.radians(-28), 4, "Z") @ Matrix.Rotation(math.radians(12), 4, "X")


# ---------------------------------------------------------------------------
# Effect shapes for the ability icons (no glow: plain light-grey strokes)
# ---------------------------------------------------------------------------

def streaks(coll, pts, length=0.8, width=0.06, angle=0.0, name="streaks"):
    def build(bm):
        a = math.radians(angle)
        for x, z in pts:
            box(bm, (x, -0.5, z), (length, 0.02, width), 0.015, rot=Matrix.Rotation(-a, 4, "Y"), pivot=(x, -0.5, z))
    shape(coll, name, build, "ui_lines")


def burst(coll, c, r0, r1, n=10, width=0.06, name="burst"):
    def build(bm):
        for i in range(n):
            a = 2 * math.pi * i / n + 0.15
            mid = (c[0] + (r0 + r1) / 2 * math.cos(a), -0.6, c[1] + (r0 + r1) / 2 * math.sin(a))
            box(bm, mid, (r1 - r0, 0.02, width), 0.012, rot=Matrix.Rotation(-a, 4, "Y"), pivot=mid)
    shape(coll, name, build, "ui_lines")


def arcs(coll, c, radii, a0, a1, width=0.06, name="arcs"):
    def build(bm):
        for r in radii:
            n = 14
            for i in range(n):
                t0 = math.radians(a0 + (a1 - a0) * i / n)
                t1 = math.radians(a0 + (a1 - a0) * (i + 1) / n)
                p0 = Vector((c[0] + r * math.cos(t0), -0.6, c[1] + r * math.sin(t0)))
                p1 = Vector((c[0] + r * math.cos(t1), -0.6, c[1] + r * math.sin(t1)))
                cyl(bm, p0, p1, width / 2, 5)
    shape(coll, name, build, "ui_lines")


def m_boot(coll):
    def upper(bm):
        box(bm, (-0.25, 0, 0.55), (0.55, 0.5, 1.0), 0.1, seg=2)
        box(bm, (0.25, 0, 0.12), (0.8, 0.5, 0.38), 0.12, seg=2)
    shape(coll, "boot", upper, "ui_boot")
    shape(coll, "sole", lambda bm: box(bm, (0.05, 0, -0.1), (1.25, 0.54, 0.14), 0.04), "ui_sole")
    shape(coll, "laces", lambda bm: [box(bm, (0.0, -0.26, z), (0.25, 0.02, 0.04)) for z in (0.25, 0.45, 0.65, 0.85)],
          "ui_strap")


def m_fist(coll):
    def fist(bm):
        box(bm, (0, 0, 0), (0.9, 0.8, 0.95), 0.14, seg=2)
        for i in range(4):
            box(bm, (-0.3 + i * 0.2, -0.42, 0.25), (0.17, 0.1, 0.32), 0.05)          # knuckles
        box(bm, (0.38, -0.3, -0.12), (0.22, 0.3, 0.45), 0.08)                        # thumb
        box(bm, (0, 0, -0.85), (0.7, 0.7, 0.9), 0.08)                                 # wrist / sleeve
    shape(coll, "fist", fist, "ui_skin")
    shape(coll, "sleeve", lambda bm: box(bm, (0, 0, -1.2), (0.86, 0.86, 0.6), 0.08), "vg_coat")
    shape(coll, "stripe", lambda bm: box(bm, (0, 0, -1.05), (0.9, 0.9, 0.1), 0.02), "vg_stripes")


# ---------------------------------------------------------------------------
# Image list
# ---------------------------------------------------------------------------

def weapon_icon(prop, angle, scale=1.0, flip=False):
    def build(coll):
        m = diagonal(angle, scale)
        if flip:
            m = Matrix.Scale(-1, 4, Vector((1, 0, 0))) @ m
        copy_model(coll, prop, m)
    return build


def throwable_icon(prop, rot):
    def build(coll):
        copy_model(coll, prop, rot)
    return build


def model_icon(fn, *args):
    return lambda coll: fn(coll, *args)


def ability_frag(coll):
    copy_model(coll, "Frag", Matrix.Rotation(math.radians(-20), 4, "Y") @ Matrix.Rotation(math.radians(200), 4, "Z"))
    streaks(coll, [(-0.32, 0.1), (-0.36, -0.05), (-0.3, -0.2)], length=0.25, width=0.025)


def ability_adrenal(coll):
    m_injector(coll, -48)
    burst(coll, (-0.75, -0.72), 0.2, 0.42, n=6, width=0.06)


def ability_medpack(coll):
    copy_model(coll, "MedPack", turned(-30, 12))
    arcs(coll, (-0.15, -0.55), (0.85,), 110, 175, width=0.05)


def ability_station(coll):
    copy_model(coll, "TraumaStation", turned(-28, 0))


def ability_tripwire(coll):
    copy_model(coll, "Tripwire", turned(-35, 6))


def ability_flare(coll):
    copy_model(coll, "Flare", Matrix.Rotation(math.radians(30), 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "X") @
               Matrix.Scale(1.4, 4))

    def smoke(bm):
        r = random.Random(4)
        for i in range(6):
            sphere(bm, (0.5 + 0.1 * i + r.uniform(-0.05, 0.05), 0.2, 0.62 + 0.12 * i), 0.06 + 0.02 * i, (1, 1, 1), 1)
    shape(coll, "smoke", smoke, "ui_smoke")


def ability_pipebomb(coll):
    copy_model(coll, "PipeBomb", Matrix.Rotation(math.radians(30), 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "Z") @
               Matrix.Scale(1.2, 4))
    burst(coll, (0.42, 0.33), 0.05, 0.16, n=7, width=0.02, name="spark")


def ability_flashbang(coll):
    copy_model(coll, "Flashbang", Matrix.Rotation(math.radians(-25), 4, "Y"))
    burst(coll, (0.0, -0.02), 0.32, 0.55, n=12, width=0.03)


def ability_crate(coll):
    copy_model(coll, "AmmoCrate", turned(-30, 8))


def ability_sandbags(coll):
    copy_model(coll, "SandbagWall", turned(-22, 6, offset=(0, 0, 0)))


def ability_shove(coll):
    m_boot(coll)
    for o in coll.objects:
        o.matrix_world = Matrix.Rotation(math.radians(-15), 4, "Y") @ o.matrix_world
    streaks(coll, [(-0.95, 0.75), (-1.05, 0.4), (-0.95, 0.05)], length=0.55, width=0.07)
    arcs(coll, (0.95, 0.1), (0.35, 0.6), -60, 60, width=0.07)


def ability_rally(coll):
    m_fist(coll)
    arcs(coll, (0, 0.05), (0.8, 1.1), 25, 155, width=0.08)


def portrait(kit):
    def build(coll):
        import render_grounded as RG
        arm = rig.build_rig("UIG_P_" + kit, RG.KIT_PALETTE, location=(0, 0, 0), collection=coll)
        bpy.context.view_layer.update()
        RG.mount_kit(kit, arm, coll)
        return "portrait"
    return build


ICONS = [
    ("Portrait_Rifleman", portrait("Kit_Rifleman")), ("Portrait_Medic", portrait("Kit_Medic")),
    ("Portrait_Scout", portrait("Kit_Scout")), ("Portrait_Breacher", portrait("Kit_Breacher")),
    ("Portrait_Gunner", portrait("Kit_Gunner")), ("Portrait_Vanguard", portrait("Kit_Vanguard")),
    ("Item_P9", weapon_icon("P9", 15)), ("Item_Vesper", weapon_icon("Vesper", 18)), ("Item_R7", weapon_icon("R7", 14)),
    ("Item_C5", weapon_icon("C5", 14)), ("Item_Warden12", weapon_icon("Warden12", 12)),
    ("Item_L308", weapon_icon("L308", 12)), ("Item_D10", weapon_icon("D10", 13)), ("Item_Anvil", weapon_icon("Anvil", 14)),
    ("Item_FireAxe", weapon_icon("FireAxe", 50)), ("Item_Machete", weapon_icon("Machete", 45)),
    ("Item_Knife", weapon_icon("Knife", 40)),
    ("Item_Frag", throwable_icon("Frag", Matrix.Rotation(math.radians(200), 4, "Z"))),
    ("Item_PipeBomb", throwable_icon("PipeBomb", Matrix.Rotation(math.radians(30), 4, "Y") @
                                     Matrix.Rotation(math.radians(90), 4, "Z"))),
    ("Item_Flashbang", throwable_icon("Flashbang", Matrix.Rotation(math.radians(200), 4, "Z"))),
    ("Item_Molotov", throwable_icon("Molotov", Matrix.Rotation(math.radians(-12), 4, "Y"))),
    ("Item_Bandage", model_icon(m_bandage)), ("Item_TraumaPad", model_icon(m_trauma_pad)),
    ("Item_Splint", model_icon(m_splint)), ("Item_Medkit", model_icon(m_medkit)),
    ("Item_Adrenaline", model_icon(m_injector, -40)), ("Item_Lifeline", model_icon(m_lifeline)),
    ("Item_LightVest", model_icon(m_vest, False)), ("Item_HeavyVest", model_icon(m_vest, True)),
    ("Item_Helmet", model_icon(m_helmet)), ("Item_GasMask", model_icon(m_gasmask)),
    ("Item_AmmoBox", model_icon(m_ammo_box)),
    ("Ability_FragGrenade", ability_frag), ("Ability_AdrenalShot", ability_adrenal), ("Ability_MedPack", ability_medpack),
    ("Ability_TraumaStation", ability_station), ("Ability_Tripwire", ability_tripwire), ("Ability_Flare", ability_flare),
    ("Ability_PipeBomb", ability_pipebomb), ("Ability_Flashbang", ability_flashbang), ("Ability_AmmoCrate", ability_crate),
    ("Ability_SandbagWall", ability_sandbags), ("Ability_Shove", ability_shove), ("Ability_Rally", ability_rally),
]


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    cam = setup()
    only = C.script_args()
    for name, build in ICONS:
        if only and name not in only:
            continue
        coll = new_collection("UIG_" + name)
        kind = build(coll)
        objs = [o for o in coll.objects if o.type == "MESH"]
        if kind == "portrait":
            d = Vector((0.42, -1.0, -0.1)).normalized()
            target = Vector((0, 0, 4.55))
            cam.location = target - d * 60
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            cam.data.ortho_scale = 4.3
            cam.data.clip_end = 200
        else:
            frame_camera(cam, objs, margin=1.16 if name.startswith("Item_") else 1.2)
        coll.hide_render = False
        render(os.path.join(RAW_DIR, name + ".png"))
        coll.hide_render = True
        print("UI", name)
    print("UI_OK")


if __name__ == "__main__":
    main()
