"""Stage 6: render the UI images (portraits and ability icons) from docs/SCIFI_CONTRACT.md.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_ui.py
    python3 blender/scripts/ui_post.py

Writes 256 x 256 transparent renders to blender/build/ui/; ui_post.py adds the outline and glow and
writes assets/ui/<Name>.png plus a review sheet. Icons are composed in the X/Z plane (X to the right,
Z up) and seen by an orthographic camera looking along +Y; portraits are armoured busts.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402
import rig  # noqa: E402
from props import bm_box, bm_cylinder, bm_prism  # noqa: E402

RAW_DIR = os.path.join(C.BUILD_DIR, "ui")
SIZE = 256

ACCENTS = {
    "Vanguard": (1.0, 0.42, 0.06),
    "Commando": (0.12, 0.92, 0.88),
    "Ravager": (1.0, 0.2, 0.14),
    "Generic": (0.45, 0.78, 1.0),
    "Medic": (0.35, 0.90, 0.55),
    "Marksman": (0.67, 0.47, 1.0),
    "Juggernaut": (1.0, 0.78, 0.24),
}

DARK_PARTS = {"Grip_Wrap", "Handle", "Stock", "Wrap", "Barrel", "Optic", "Magazine", "Handguard", "Base", "Pommel",
              "Foregrip", "Scope", "Barrels", "Drum"}
ACCENT_PARTS = ("Crystal", "Accent", "Emblem", "Cross", "Emitter", "Field")


def mats(accent):
    body = rig.get_material("ui_body", (0.86, 0.89, 0.94), roughness=0.55, emission=(0.86, 0.89, 0.94))
    body.node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 0.35
    dark = rig.get_material("ui_dark", (0.24, 0.26, 0.31), roughness=0.5)
    key = "ui_accent_%d_%d_%d" % tuple(int(c * 255) for c in accent)
    acc = rig.get_material(key, accent, roughness=0.4, emission=accent)
    acc.node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 2.5
    return body, dark, acc


def setup():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.get("UIWorld") or bpy.data.worlds.new("UIWorld")
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.6
    scene.world = world
    for name, energy, rot in (("UIKey", 3.5, (40, 10, 200)), ("UIFill", 1.2, (60, -20, 20))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy = energy
        light.rotation_euler = tuple(math.radians(a) for a in rot)
        scene.collection.objects.link(light)
    cam = bpy.data.objects.new("UICam", bpy.data.cameras.new("UICam"))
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


def shape(coll, name, build, material):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    build(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(material)
    coll.objects.link(obj)
    return obj


def copy_prop(coll, prop, matrix, body, dark, acc):
    """Copy a prop's visible parts with icon materials (Glow parts in the accent colour)."""
    out = []
    for src in props.prop_objects(prop):
        part = src.name.split("__", 1)[1]
        if part in props.MARKER_NAMES:
            continue
        obj = src.copy()
        obj.data = src.data.copy()
        obj.data.materials.clear()
        if part.startswith("Glow") or part in ACCENT_PARTS:
            obj.data.materials.append(acc)
        elif part in DARK_PARTS:
            obj.data.materials.append(dark)
        else:
            obj.data.materials.append(body)
        obj.matrix_world = matrix
        coll.objects.link(obj)
        out.append(obj)
    return out


def diagonal(angle_deg, scale=1.0, offset=(0, 0, 0)):
    """Weapon modelling frame -> icon plane: forward along `angle_deg` in X/Z, side towards the camera."""
    a = math.radians(angle_deg)
    c, s = math.cos(a), math.sin(a)
    rot = Matrix(((0, c, -s, 0), (-1, 0, 0, 0), (0, s, c, 0), (0, 0, 0, 1)))
    return Matrix.Translation(offset) @ rot @ Matrix.Scale(scale, 4)


# --- flat shapes in the X/Z plane -------------------------------------------------------------

def poly(bm, outline, t=0.15):
    bm_prism(bm, outline, "Y", -t, t)


def annulus(bm, r_out, r_in, a0=0.0, a1=360.0, n=48, t=0.12, center=(0, 0), squash=1.0):
    cx, cz = center
    steps = max(2, int(n * (a1 - a0) / 360.0))
    pts = []
    for i in range(steps + 1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        pts.append((math.cos(a), math.sin(a)))
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        quad = [(cx + x0 * r_out, cz + z0 * r_out * squash), (cx + x1 * r_out, cz + z1 * r_out * squash),
                (cx + x1 * r_in, cz + z1 * r_in * squash), (cx + x0 * r_in, cz + z0 * r_in * squash)]
        poly(bm, quad, t)


def arrow_head(bm, tip, direction, size, t=0.12):
    d = Vector((direction[0], direction[1])).normalized()
    n = Vector((-d.y, d.x))
    tip = Vector(tip)
    base = tip - d * size
    poly(bm, [tuple(tip), tuple(base + n * size * 0.7), tuple(base - n * size * 0.7)], t)


def arc_arrow(bm, r, a0, a1, width=0.22):
    annulus(bm, r + width / 2, r - width / 2, a0, a1)
    a = math.radians(a1)
    tip_dir = (-math.sin(a), math.cos(a)) if a1 > a0 else (math.sin(a), -math.cos(a))
    end = (r * math.cos(a), r * math.sin(a))
    arrow_head(bm, (end[0] + tip_dir[0] * 0.35, end[1] + tip_dir[1] * 0.35), tip_dir, 0.5)


def disc(bm, center, r, t=0.12, n=32):
    pts = [(center[0] + r * math.cos(2 * math.pi * i / n), center[1] + r * math.sin(2 * math.pi * i / n)) for i in range(n)]
    poly(bm, pts, t)


def bar(bm, center, w, h, angle=0.0, t=0.12):
    a = math.radians(angle)
    c, s = math.cos(a), math.sin(a)
    pts = []
    for x, z in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)):
        pts.append((center[0] + x * c - z * s, center[1] + x * s + z * c))
    poly(bm, pts, t)


# --- icons ---------------------------------------------------------------------------------------

def icon_weapon(prop, angle=45):
    def build(coll, body, dark, acc):
        copy_prop(coll, prop, diagonal(angle), body, dark, acc)
    return build


def icon_crossed(prop):
    def build(coll, body, dark, acc):
        copy_prop(coll, prop, diagonal(55), body, dark, acc)
        copy_prop(coll, prop, Matrix.Scale(-1, 4, Vector((1, 0, 0))) @ diagonal(55), body, dark, acc)
    return build


def icon_heavy_sword(coll, body, dark, acc):
    copy_prop(coll, "PlasmaBuster", diagonal(-90, offset=(0, 0, 4.2)), body, dark, acc)
    shape(coll, "wave1", lambda bm: annulus(bm, 2.6, 2.2, squash=0.32, center=(0, -1.3)), acc)
    shape(coll, "wave2", lambda bm: annulus(bm, 1.7, 1.4, squash=0.32, center=(0, -1.3)), acc)


def icon_slam(coll, body, dark, acc):
    def arrow(bm):
        bar(bm, (0, 1.4), 0.8, 2.0)
        arrow_head(bm, (0, -0.4), (0, -1), 1.0)
    shape(coll, "arrow", arrow, body)
    shape(coll, "wave1", lambda bm: annulus(bm, 2.9, 2.5, squash=0.3, center=(0, -1.0)), acc)
    shape(coll, "wave2", lambda bm: annulus(bm, 1.9, 1.55, squash=0.3, center=(0, -1.0)), acc)


def icon_cyclone(coll, body, dark, acc):
    shape(coll, "arc1", lambda bm: arc_arrow(bm, 2.0, 200, 470, 0.36), acc)
    copy_prop(coll, "PlasmaBuster", diagonal(30, 0.55, (-1.6, 0, -0.9)), body, dark, acc)


def icon_guard(coll, body, dark, acc):
    outline = [(-1.7, 1.9), (1.7, 1.9), (1.7, 0.2), (0.9, -1.3), (0, -2.1), (-0.9, -1.3), (-1.7, 0.2)]
    inner = [(x * 0.7, z * 0.7 + 0.05) for x, z in outline]
    shape(coll, "shield", lambda bm: poly(bm, outline, 0.12), body)
    shape(coll, "inner", lambda bm: poly(bm, inner, 0.18), acc)


def icon_reticle(coll, body, dark, acc):
    def build(bm):
        annulus(bm, 2.0, 1.72)
        for angle in (0, 90, 180, 270):
            a = math.radians(angle)
            bar(bm, (2.3 * math.cos(a), 2.3 * math.sin(a)), 0.25 if angle in (90, 270) else 1.0,
                1.0 if angle in (90, 270) else 0.25)
    shape(coll, "ring", build, body)
    shape(coll, "dot", lambda bm: disc(bm, (0, 0), 0.3, 0.18), acc)


def icon_grenade(coll, body, dark, acc):
    def bodyshape(bm):
        n = 32
        pts = [(1.45 * math.cos(2 * math.pi * i / n), -0.3 + 1.75 * math.sin(2 * math.pi * i / n)) for i in range(n)]
        poly(bm, pts)
        for z in (-1.0, -0.2, 0.6):
            pass
    shape(coll, "body", bodyshape, body)
    shape(coll, "bands", lambda bm: [bar(bm, (0, z), 2.6 - abs(z + 0.3) * 0.6, 0.16, t=0.18) for z in (-1.0, -0.3, 0.4)], dark)
    shape(coll, "cap", lambda bm: (bar(bm, (0, 1.65), 1.0, 0.55), bar(bm, (0.85, 1.4), 0.3, 1.2, -25)), dark)
    shape(coll, "pin", lambda bm: annulus(bm, 0.45, 0.3, center=(-0.75, 1.95), t=0.14), acc)


def icon_stim(coll, body, dark, acc):
    # Long axis along +45 degrees (up and to the right): bar() rotates its height axis by -angle.
    def syringe(bm):
        bar(bm, (0, 0), 0.9, 2.6, -45)
        bar(bm, (0.98, 0.98), 1.3, 0.25, -45)
        bar(bm, (1.35, 1.35), 0.28, 0.9, -45)
        bar(bm, (1.72, 1.72), 0.9, 0.22, -45)
    shape(coll, "syringe", syringe, body)
    shape(coll, "fluid", lambda bm: bar(bm, (-0.15, -0.15), 0.6, 1.7, -45, t=0.18), acc)
    shape(coll, "needle", lambda bm: bar(bm, (-1.38, -1.38), 0.12, 1.1, -45), dark)


def icon_deadeye(coll, body, dark, acc):
    n = 24
    top = [(2.4 * math.cos(math.pi * i / n), 1.25 * math.sin(math.pi * i / n)) for i in range(n + 1)]
    bottom = [(x, -z) for x, z in reversed(top[1:-1])]
    shape(coll, "eye", lambda bm: poly(bm, top + bottom, 0.1), body)
    shape(coll, "iris", lambda bm: disc(bm, (0, 0), 0.95, 0.16), acc)
    shape(coll, "pupil", lambda bm: (disc(bm, (0, 0), 0.38, 0.2), bar(bm, (0, 0), 3.2, 0.12, t=0.22), bar(bm, (0, 0), 0.12, 2.6, t=0.22)), dark)


def icon_axe_throw(coll, body, dark, acc):
    copy_prop(coll, "ArcAxe", diagonal(30, 1.35, (0.4, 0, -0.6)), body, dark, acc)
    shape(coll, "lines", lambda bm: [bar(bm, (-1.7, z), 1.3, 0.2) for z in (-0.4, 0.25, 0.9)], acc)


def icon_whirlwind(coll, body, dark, acc):
    def build(bm):
        for i, (w, z) in enumerate(((3.6, 1.6), (2.8, 0.8), (2.0, 0.0), (1.3, -0.8), (0.7, -1.5))):
            annulus(bm, w / 2, w / 2 - 0.26, 0, 360, center=(0.15 * (i % 2), z), squash=0.28)
    shape(coll, "tornado", build, acc)


def icon_rage(coll, body, dark, acc):
    flame = [(0.0, 2.6), (0.7, 1.2), (1.5, 1.9), (1.6, 0.2), (1.2, -1.2), (0.0, -2.0), (-1.2, -1.2), (-1.6, 0.2),
             (-1.1, 1.0), (-0.6, 0.4)]
    inner = [(x * 0.55, z * 0.55 - 0.6) for x, z in flame]
    shape(coll, "flame", lambda bm: poly(bm, flame, 0.12), acc)
    shape(coll, "core", lambda bm: poly(bm, inner, 0.18), body)


def icon_dodge(coll, body, dark, acc):
    shape(coll, "roll", lambda bm: arc_arrow(bm, 1.9, 120, 400, 0.4), acc)
    shape(coll, "dot", lambda bm: disc(bm, (0, 0), 0.7, 0.16), body)


def icon_sprint(coll, body, dark, acc):
    def chevrons(bm):
        for i in range(3):
            x = -1.6 + i * 1.3
            poly(bm, [(x, 1.4), (x + 0.6, 1.4), (x + 1.5, 0), (x + 0.6, -1.4), (x, -1.4), (x + 0.9, 0)])
    shape(coll, "chevrons", chevrons, acc)


def icon_prop(prop, rot_z=-35, tilt=0.0):
    def build(coll, body, dark, acc):
        m = Matrix.Rotation(math.radians(tilt), 4, "X") @ Matrix.Rotation(math.radians(rot_z), 4, "Z")
        copy_prop(coll, prop, m, body, dark, acc)
    return build


# --- Medic / Marksman / Juggernaut icons -------------------------------------------------------

def plus(bm, center, size, thick, t=0.14):
    bar(bm, center, size, thick, t=t)
    bar(bm, center, thick, size, t=t)


def polyline2d(bm, pts, width, t=0.14):
    """Thick line through 2D points (X/Z plane)."""
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        dx, dz = x1 - x0, z1 - z0
        length = math.hypot(dx, dz)
        angle = math.degrees(math.atan2(dz, dx))
        bar(bm, ((x0 + x1) / 2, (z0 + z1) / 2), length + width * 0.9, width, angle, t)


HEARTBEAT = [(-2.4, 0.0), (-1.0, 0.0), (-0.6, 0.8), (-0.1, -1.3), (0.45, 1.6), (0.95, -0.45), (1.3, 0.0), (2.4, 0.0)]


def icon_holo(coll, body, dark, acc):
    """Medic ADS: a holographic sight, four arcs and a small plus in the middle."""
    def arcs(bm):
        for a0 in (20, 110, 200, 290):
            annulus(bm, 2.1, 1.82, a0, a0 + 50)
        for a in (65, 155, 245, 335):
            r = math.radians(a)
            bar(bm, (1.62 * math.cos(r), 1.62 * math.sin(r)), 0.5, 0.18, a)
    shape(coll, "arcs", arcs, body)
    shape(coll, "dot", lambda bm: plus(bm, (0, 0), 0.9, 0.3, t=0.18), acc)


def icon_heal_canister(coll, body, dark, acc):
    m = Matrix.Translation((0.5, 0, -0.4)) @ Matrix.Rotation(math.radians(-25), 4, "Y") @ Matrix.Scale(2.6, 4)
    copy_prop(coll, "MedCanister", m, body, dark, acc)
    shape(coll, "burst1", lambda bm: annulus(bm, 2.5, 2.2, 95, 175, center=(0.3, -0.6)), acc)
    shape(coll, "burst2", lambda bm: annulus(bm, 2.5, 2.2, 275, 355, center=(0.3, -0.6)), acc)
    shape(coll, "plus", lambda bm: plus(bm, (-1.5, 1.5), 1.0, 0.34), acc)


def icon_revive(coll, body, dark, acc):
    """Medic F: a heartbeat line through pulse rings."""
    shape(coll, "ring1", lambda bm: annulus(bm, 2.5, 2.2), body)
    shape(coll, "ring2", lambda bm: annulus(bm, 1.75, 1.55, 30, 150), body)
    shape(coll, "ring3", lambda bm: annulus(bm, 1.75, 1.55, 210, 330), body)
    shape(coll, "beat", lambda bm: polyline2d(bm, HEARTBEAT, 0.3, t=0.2), acc)


def icon_scope(coll, body, dark, acc):
    """Marksman scope: thick ring, thin crosshair with mil dots, a dot in the middle."""
    def frame(bm):
        annulus(bm, 2.3, 1.85)
        for a in (0, 90, 180, 270):
            r = math.radians(a)
            w, h = (0.75, 0.16) if a in (0, 180) else (0.16, 0.75)
            bar(bm, (1.55 * math.cos(r), 1.55 * math.sin(r)), w, h)
    shape(coll, "frame", frame, body)

    def cross(bm):
        bar(bm, (0, 0), 2.4, 0.07, t=0.16)
        bar(bm, (0, 0), 0.07, 2.4, t=0.16)
        for d in (-0.8, -0.45, 0.45, 0.8):
            disc(bm, (d, 0), 0.07, 0.17)
            disc(bm, (0, d), 0.07, 0.17)
    shape(coll, "cross", cross, body)
    shape(coll, "dot", lambda bm: disc(bm, (0, 0), 0.2, 0.2), acc)


def bolt(bm, center, scale, t=0.14):
    cx, cz = center
    pts = [(0.25, 1.0), (-0.45, -0.1), (-0.02, -0.1), (-0.3, -1.0), (0.5, 0.2), (0.06, 0.2), (0.35, 1.0)]
    poly(bm, [(cx + x * scale, cz + z * scale) for x, z in pts], t)


def icon_shock_mine(coll, body, dark, acc):
    m = Matrix.Translation((0, 0, -0.9)) @ Matrix.Rotation(math.radians(52), 4, "X") @ Matrix.Scale(2.6, 4)
    copy_prop(coll, "ShockMine", m, body, dark, acc)
    shape(coll, "bolts", lambda bm: (bolt(bm, (-1.3, 1.1), 0.75), bolt(bm, (1.3, 1.1), 0.75), bolt(bm, (0, 1.6), 0.9)), acc)


def icon_recon(coll, body, dark, acc):
    """Marksman E: radar rings with a target marker."""
    shape(coll, "rings", lambda bm: (annulus(bm, 2.4, 2.15), annulus(bm, 1.6, 1.4, 0, 360)), body)
    shape(coll, "sweep", lambda bm: poly(bm, [(0, 0), (2.1, 0.9), (2.1, -0.2)], 0.12), dark)
    shape(coll, "marker", lambda bm: (poly(bm, [(-0.45, 1.05), (0.45, 1.05), (0, 0.35)], 0.18),
                                        disc(bm, (0, 0), 0.3, 0.18)), acc)


def icon_overcharge(coll, body, dark, acc):
    """Marksman F: a rail slug piercing three plates, with an energy bolt."""
    def plates(bm):
        for x in (-0.6, 0.4, 1.4):
            bar(bm, (x, -0.3), 0.22, 2.6)
    shape(coll, "plates", plates, dark)
    shape(coll, "slug", lambda bm: (bar(bm, (-0.4, -0.3), 4.0, 0.34, t=0.2), arrow_head(bm, (2.45, -0.3), (1, 0), 0.6, t=0.2)), body)
    shape(coll, "bolt", lambda bm: bolt(bm, (-1.6, 1.25), 1.0, t=0.2), acc)


def icon_brace(coll, body, dark, acc):
    """Juggernaut brace: corner brackets on a planted stand."""
    def brackets(bm):
        for sx in (-1, 1):
            for sz in (-1, 1):
                cx, cz = 1.6 * sx, 0.3 + 1.5 * sz              # corner
                bar(bm, (cx, cz - 0.35 * sz), 0.22, 0.92)      # vertical arm of the L
                bar(bm, (cx - 0.35 * sx, cz), 0.92, 0.22)      # horizontal arm
    shape(coll, "brackets", brackets, body)
    shape(coll, "legs", lambda bm: (bar(bm, (-1.0, -2.1), 0.25, 1.4, -30), bar(bm, (1.0, -2.1), 0.25, 1.4, 30),
                                    bar(bm, (0, -2.75), 3.6, 0.25)), dark)
    shape(coll, "dot", lambda bm: disc(bm, (0, 0.3), 0.42, 0.18), acc)


def icon_ground_pound(coll, body, dark, acc):
    """Juggernaut E: an armoured boot stamping, shockwave and cracks."""
    boot = [(-0.9, 2.3), (0.5, 2.3), (0.5, 0.6), (1.5, 0.35), (1.6, -0.35), (-0.9, -0.35)]
    shape(coll, "boot", lambda bm: poly(bm, boot, 0.14), body)
    shape(coll, "sole", lambda bm: bar(bm, (0.35, -0.5), 2.6, 0.3), dark)
    shape(coll, "wave1", lambda bm: annulus(bm, 2.7, 2.35, squash=0.28, center=(0.2, -1.0)), acc)
    shape(coll, "wave2", lambda bm: annulus(bm, 1.75, 1.45, squash=0.28, center=(0.2, -1.0)), acc)
    shape(coll, "cracks", lambda bm: (polyline2d(bm, [(-2.2, -1.9), (-1.6, -1.5), (-1.3, -1.8)], 0.12),
                                      polyline2d(bm, [(2.4, -1.85), (1.9, -1.55), (1.6, -1.95)], 0.12)), acc)


def icon_siege(coll, body, dark, acc):
    """Juggernaut F: a shield with an infinity sign (endless ammo, less damage)."""
    outline = [(-1.9, 2.0), (1.9, 2.0), (1.9, 0.1), (1.0, -1.5), (0, -2.3), (-1.0, -1.5), (-1.9, 0.1)]
    shape(coll, "shield", lambda bm: poly(bm, outline, 0.12), body)
    shape(coll, "inf", lambda bm: (annulus(bm, 0.8, 0.52, center=(-0.62, 0.15), t=0.2),
                                   annulus(bm, 0.8, 0.52, center=(0.62, 0.15), t=0.2)), acc)


ICONS = [
    ("Icon_Vanguard_Primary", "Vanguard", icon_weapon("PlasmaBuster", 45)),
    ("Icon_Vanguard_Heavy", "Vanguard", icon_heavy_sword),
    ("Icon_Vanguard_Q", "Vanguard", icon_slam),
    ("Icon_Vanguard_E", "Vanguard", icon_cyclone),
    ("Icon_Vanguard_F", "Vanguard", icon_guard),
    ("Icon_Commando_Primary", "Commando", icon_weapon("AssaultRifle", 20)),
    ("Icon_Commando_Heavy", "Commando", icon_reticle),
    ("Icon_Commando_Q", "Commando", icon_grenade),
    ("Icon_Commando_E", "Commando", icon_stim),
    ("Icon_Commando_F", "Commando", icon_deadeye),
    ("Icon_Ravager_Primary", "Ravager", icon_weapon("ArcAxe", 50)),
    ("Icon_Ravager_Heavy", "Ravager", icon_crossed("ArcAxe")),
    ("Icon_Ravager_Q", "Ravager", icon_axe_throw),
    ("Icon_Ravager_E", "Ravager", icon_whirlwind),
    ("Icon_Ravager_F", "Ravager", icon_rage),
    ("Icon_Dodge", "Generic", icon_dodge),
    ("Icon_Sprint", "Generic", icon_sprint),
    ("Icon_Turret", "Commando", icon_prop("AutoTurret", -35, 0)),
    ("Icon_Rifleman", "Commando", icon_weapon("Rifle", 25)),
    ("Icon_Knight", "Commando", icon_prop("KnightShield", 180, 0)),
    ("Icon_Medic", "Commando", icon_prop("Medkit", 180, 0)),
    # Medic / Marksman / Juggernaut
    ("Icon_Medic_Primary", "Medic", icon_weapon("PulseSMG", 22)),
    ("Icon_Medic_Heavy", "Medic", icon_holo),
    ("Icon_Medic_Q", "Medic", icon_heal_canister),
    ("Icon_Medic_E", "Medic", icon_prop("MedStation", -30, 0)),
    ("Icon_Medic_F", "Medic", icon_revive),
    ("Icon_Marksman_Primary", "Marksman", icon_weapon("RailRifle", 18)),
    ("Icon_Marksman_Heavy", "Marksman", icon_scope),
    ("Icon_Marksman_Q", "Marksman", icon_shock_mine),
    ("Icon_Marksman_E", "Marksman", icon_recon),
    ("Icon_Marksman_F", "Marksman", icon_overcharge),
    ("Icon_Juggernaut_Primary", "Juggernaut", icon_weapon("RotaryCannon", 20)),
    ("Icon_Juggernaut_Heavy", "Juggernaut", icon_brace),
    ("Icon_Juggernaut_Q", "Juggernaut", icon_prop("BarrierWall", -40, 0)),
    ("Icon_Juggernaut_E", "Juggernaut", icon_ground_pound),
    ("Icon_Juggernaut_F", "Juggernaut", icon_siege),
]
PORTRAIT_HEROES = ("Vanguard", "Commando", "Ravager", "Medic", "Marksman", "Juggernaut")


def frame_camera(cam, objs, view=(0.0, 1.0, 0.0), margin=1.28):
    """Fit an orthographic camera looking along `view` around the objects."""
    bpy.context.view_layer.update()
    d = Vector(view).normalized()
    up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((0, 1, 0))
    right = d.cross(up).normalized()
    up = right.cross(d).normalized()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    xs = [p.dot(right) for p in pts]
    ys = [p.dot(up) for p in pts]
    zs = [p.dot(d) for p in pts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    extent = max(max(xs) - min(xs), max(ys) - min(ys))
    center = right * cx + up * cy + d * ((min(zs) + max(zs)) / 2)
    cam.location = center - d * 60
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = extent * margin
    cam.data.clip_end = 200


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_portraits(cam, only=()):
    for hero in PORTRAIT_HEROES:
        if only and "Portrait_" + hero not in only:
            continue
        coll = new_collection("UI_Portrait_" + hero)
        arm = rig.build_rig("UIP_" + hero, rig.HERO_PALETTE, location=(0, 0, 0), collection=coll)
        from render_previews import mount_armor  # noqa: E402  (shares the armour mounting)
        mount_armor("Armor_" + hero, arm, coll)
        bpy.context.view_layer.update()
        # Head and shoulders, three-quarter view from the front (the rig faces +Y).
        d = Vector((0.45, -1.0, -0.12)).normalized()
        target = Vector((0, 0, 4.35))
        cam.location = target - d * 60
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = 4.3
        coll.hide_render = False
        render(os.path.join(RAW_DIR, "Portrait_%s.png" % hero))
        coll.hide_render = True
        print("UI", "Portrait_" + hero)


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    cam = setup()
    only = C.script_args()
    for name, accent_key, build in ICONS:
        if only and name not in only:
            continue
        coll = new_collection("UI_" + name)
        body, dark, acc = mats(ACCENTS[accent_key])
        build(coll, body, dark, acc)
        frame_camera(cam, list(coll.objects))
        coll.hide_render = False
        render(os.path.join(RAW_DIR, name + ".png"))
        coll.hide_render = True
        print("UI", name)
    if not only or any(o.startswith("Portrait") for o in only):
        render_portraits(cam, only)
    print("UI_OK")


if __name__ == "__main__":
    main()
