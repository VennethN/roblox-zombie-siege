"""The six class kits of docs/ASSETS.md (Kit_<Class>), registered into props.BUILDERS.

Built like the Armor_<Hero> sets of props_scifi.py: modelled round the blocky R15 rest pose (feet on the
ground at the origin, facing Blender +Y = Roblox -Z), one part per R15 body part named after it, plus extra
parts named <BodyPart>_<Anything> that belong on that body part (UpperTorso_Pack, Head_Helmet, ...). Markers
Grip (origin), Fwd (1 stud forward) and Up (1 stud up). The Head piece covers the whole head; hands and feet
are left bare. Coordinates below are Roblox (x right, y up, z back) like common.PART_BOXES.
"""

import math
import random

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import props
import props_grounded as PG
from props_grounded import add_finish, box, cyl, extrude, gpart, lathe, markers, torus

R15_PARTS = ("Head", "UpperTorso", "LowerTorso", "RightUpperArm", "RightLowerArm", "LeftUpperArm", "LeftLowerArm",
             "RightUpperLeg", "RightLowerLeg", "LeftUpperLeg", "LeftLowerLeg")

# Colours (sRGB) per kit
for name, key, rgb, rough in (
    # Rifleman: olive drab
    ("rf_cloth", "cloth", (0.34, 0.36, 0.25), 0.9), ("rf_trousers", "cloth", (0.38, 0.38, 0.28), 0.9),
    ("rf_canvas", "canvas", (0.31, 0.34, 0.22), 0.85), ("rf_webbing", "webbing", (0.25, 0.27, 0.18), 0.85),
    ("rf_balaclava", "cloth", (0.20, 0.21, 0.18), 0.95), ("rf_helmet", "paint", (0.30, 0.33, 0.22), 0.7),
    ("rf_pads", "polymer", (0.12, 0.125, 0.11), 0.7), ("goggle_frame", "rubber", (0.07, 0.07, 0.075), 0.85),
    ("goggle_lens", "lens", (0.45, 0.38, 0.22), 0.05),
    # Medic: light grey and white, green plus signs
    ("md_cloth", "cloth", (0.62, 0.64, 0.65), 0.9), ("md_trousers", "cloth", (0.46, 0.48, 0.49), 0.9),
    ("md_vest", "canvas", (0.84, 0.85, 0.83), 0.85), ("md_balaclava", "cloth", (0.70, 0.72, 0.73), 0.95),
    ("md_cap", "cloth", (0.88, 0.89, 0.87), 0.9), ("md_pack", "canvas", (0.66, 0.68, 0.69), 0.85),
    ("md_plus", "cloth", (0.16, 0.56, 0.28), 0.8), ("md_shield", "glass", (0.85, 0.92, 0.95), 0.03),
    ("md_pads", "polymer", (0.36, 0.38, 0.39), 0.7), ("md_straps", "webbing", (0.40, 0.42, 0.43), 0.85),
    # Scout: dark green and brown
    ("sc_jacket", "cloth", (0.21, 0.27, 0.18), 0.92), ("sc_trousers", "cloth", (0.33, 0.27, 0.19), 0.92),
    ("sc_scarf", "cloth", (0.38, 0.29, 0.19), 0.95), ("sc_hood", "cloth", (0.18, 0.23, 0.15), 0.95),
    ("sc_rig", "webbing", (0.42, 0.34, 0.22), 0.85), ("sc_strips", "cloth", (0.30, 0.33, 0.20), 0.95),
    ("sc_strips2", "cloth", (0.40, 0.34, 0.22), 0.95), ("sc_device", "polymer", (0.13, 0.14, 0.13), 0.6),
    # Breacher: black and dark grey
    ("br_cloth", "cloth", (0.09, 0.095, 0.10), 0.92), ("br_trousers", "cloth", (0.15, 0.155, 0.16), 0.92),
    ("br_balaclava", "cloth", (0.07, 0.07, 0.075), 0.95), ("br_helmet", "plate", (0.17, 0.18, 0.19), 0.55),
    ("br_guard", "plate", (0.24, 0.25, 0.26), 0.5), ("br_visor", "lens", (0.12, 0.14, 0.16), 0.05),
    ("br_carrier", "canvas", (0.13, 0.135, 0.14), 0.85), ("br_pads", "plate", (0.21, 0.22, 0.23), 0.55),
    ("br_shells", "paint", (0.45, 0.12, 0.09), 0.5), ("br_webbing", "webbing", (0.08, 0.08, 0.085), 0.85),
    # Gunner: tan and brown
    ("gn_cloth", "cloth", (0.60, 0.52, 0.38), 0.9), ("gn_trousers", "cloth", (0.50, 0.42, 0.30), 0.9),
    ("gn_balaclava", "cloth", (0.46, 0.39, 0.28), 0.95), ("gn_helmet", "polymer", (0.56, 0.48, 0.35), 0.65),
    ("gn_ears", "polymer", (0.23, 0.24, 0.20), 0.6), ("gn_glasses", "lens", (0.18, 0.16, 0.12), 0.05),
    ("gn_vest", "canvas", (0.45, 0.36, 0.23), 0.85), ("gn_pouches", "canvas", (0.35, 0.27, 0.17), 0.85),
    ("gn_pack", "canvas", (0.40, 0.31, 0.20), 0.85), ("gn_pads", "polymer", (0.30, 0.25, 0.18), 0.7),
    # Vanguard: worn firefighter, charcoal with hi-vis yellow stripes
    ("vg_coat", "cloth", (0.20, 0.195, 0.19), 0.95), ("vg_trousers", "cloth", (0.18, 0.175, 0.17), 0.95),
    ("vg_hood", "cloth", (0.26, 0.25, 0.24), 0.95), ("vg_stripes", "cloth", (0.86, 0.82, 0.20), 0.6),
    ("vg_helmet", "paint", (0.13, 0.13, 0.135), 0.55), ("vg_visor", "lens", (0.55, 0.42, 0.18), 0.05),
    ("vg_mask", "rubber", (0.06, 0.06, 0.065), 0.85), ("vg_filters", "polymer", (0.30, 0.31, 0.30), 0.6),
):
    add_finish(name, key, rgb, rough)


# ---------------------------------------------------------------------------
# Roblox-coordinate helpers
# ---------------------------------------------------------------------------

def rb(c):
    """Roblox (x, y, z) -> Blender (x, -z, y)."""
    return Vector((c[0], -c[2], c[1]))


def rbox(bm, c, size, bev=0.04, rot=None, seg=1):
    """Box centred at Roblox c with Roblox size (x, y, z). rot: 4x4 Blender rotation about c."""
    box(bm, rb(c), (size[0], size[2], size[1]), bev, rot, seg)


def rcyl(bm, a, b, r, seg=12, r2=None):
    cyl(bm, rb(a), rb(b), r, seg, r2)


def plus_outline(size, bar):
    a, b = size / 2, bar / 2
    return [(-b, -a), (b, -a), (b, -b), (a, -b), (a, b), (b, b), (b, a), (-b, a), (-b, b), (-a, b), (-a, -b), (-b, -b)]


def plus_r(bm, c, size, bar, depth, facing="front"):
    """Plus sign (one cross-shaped prism) on a surface. facing: front (-z), back (+z), right (+x), left (-x)."""
    pc = rb(c)
    pts = plus_outline(size, bar)
    if facing in ("front", "back"):
        extrude(bm, [(pc.x + x, pc.z + y) for x, y in pts], "Y", pc.y - depth / 2, pc.y + depth / 2, 0.004)
    else:
        extrude(bm, [(pc.y + x, pc.z + y) for x, y in pts], "X", pc.x - depth / 2, pc.x + depth / 2, 0.004)


def dome(bm, y_rim, y_top, rx_, rz_, cz=0.0, seg=20, rings=8, flare=0.0, back_drop=0.0, front_lift=0.0,
         yc=4.62, q_profile=0.35, q_plan=0.3):
    """Helmet shell over a blocky head: the upper part of a rounded box (a superellipsoid centred on the
    head at yc, half sizes rx (sides), rz (front-back) and y_top - yc (up)), from the rim height y_rim
    up. Square enough to cover the corners of a 1.3-stud head wrap. flare widens the rim; back_drop lowers
    the rim at the back and front_lift raises it at the front (to leave the face open)."""
    hy = y_top - yc
    lo = max(-1.0, min(1.0, (y_rim - yc) / hy))
    a_rim = math.copysign(math.asin(abs(lo) ** (1 / q_profile)), lo)
    prof = []
    for i in range(rings + 1):
        a = a_rim + (math.pi / 2 - a_rim) * i / rings
        sa = math.sin(a)
        y = yc + hy * math.copysign(abs(sa) ** q_profile, sa)
        r = max(0.0, math.cos(a)) ** q_profile
        prof.append((y, r * (1 + (flare if i == 0 else 0))))
    prof[-1] = (y_top, 0.0)
    before = set(bm.verts)
    lathe(bm, prof, seg=seg, axis="Z", squash=(rx_, rz_), power=q_plan)
    for v in bm.verts:
        if v in before:
            continue
        v.co.y += -cz
        front = max(0.0, v.co.y / rz_)                  # Blender +y is the front
        back = max(0.0, -v.co.y / rz_)
        mid = (y_rim + y_top) / 2
        if v.co.z < mid:
            k = 1.0 - (v.co.z - y_rim) / (mid - y_rim)
            v.co.z += k * (front_lift * front ** 4 - back_drop * back ** 4)


def strip_band(bm, y, h, w, d, cz=0.0, t=0.02, bev=0.01):
    """A band round the torso (hollow rectangle) at height y: outer size w x d, thickness t."""
    rbox(bm, (0, y, cz - d / 2 + t / 2), (w, h, t), bev)
    rbox(bm, (0, y, cz + d / 2 - t / 2), (w, h, t), bev)
    rbox(bm, (-w / 2 + t / 2, y, cz), (t, h, d - 2 * t), bev)      # sides between the front and back strips
    rbox(bm, (w / 2 - t / 2, y, cz), (t, h, d - 2 * t), bev)


def sheet_arc(bm, cx, cz, r, a0, a1, y0, y1, thick=0.025, n=10):
    """Curved sheet (a piece of a vertical cylinder, axis through Roblox (cx, cz)) from angle a0 to a1
    (degrees, 0 = +x, 90 = -z i.e. the front) between heights y0 and y1."""
    rings = []
    for rr in (r, r + thick):
        row = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            x, z = cx + rr * math.cos(a), cz - rr * math.sin(a)
            row.append((bm.verts.new(rb((x, y0, z))), bm.verts.new(rb((x, y1, z)))))
        rings.append(row)
    inner, outer = rings
    for i in range(n):
        a0v, a1v = inner[i], inner[i + 1]
        b0v, b1v = outer[i], outer[i + 1]
        bm.faces.new((a0v[0], a1v[0], a1v[1], a0v[1]))
        bm.faces.new((b0v[1], b1v[1], b1v[0], b0v[0]))
        bm.faces.new((a0v[1], a1v[1], b1v[1], b0v[1]))
        bm.faces.new((b0v[0], b1v[0], a1v[0], a0v[0]))
    for row_i in (0, n):
        a, b = inner[row_i], outer[row_i]
        bm.faces.new((a[0], a[1], b[1], b[0]))


# ---------------------------------------------------------------------------
# Shared garment shapes (slightly larger than the R15 boxes so they cover the avatar)
# ---------------------------------------------------------------------------

def head_wrap(bm, size=1.3, bev=0.1):
    """Balaclava / hood base layer: covers the whole 1.2-stud head, corners included."""
    rbox(bm, (0, 4.61, 0.0), (size, size, size), bev, seg=2)


def shirt(bm, collar=True, bulk=0.0):
    rbox(bm, (0, 3.2, 0), (2.07 + bulk, 1.63, 1.08 + bulk), 0.08, seg=2)
    if collar:
        rbox(bm, (0, 3.98, 0.02), (1.3 + bulk, 0.12, 1.0 + bulk), 0.05)


def belt_trousers(bm, bulk=0.0):
    rbox(bm, (0, 2.2, 0), (2.07 + bulk, 0.44, 1.09 + bulk), 0.06)


def upper_sleeve(bm, s, bulk=0.0, pocket=False):
    rbox(bm, (1.5 * s, 3.43, 0), (1.08 + bulk, 1.17, 1.08 + bulk), 0.07, seg=2)
    if pocket:
        rbox(bm, (1.5 * s + (0.55 + bulk / 2) * s, 3.35, -0.02), (0.06, 0.42, 0.5), 0.02)


def lower_sleeve(bm, s, bulk=0.0, cuff=True):
    rbox(bm, (1.5 * s, 2.47, 0), (1.06 + bulk, 0.8, 1.06 + bulk), 0.06, seg=2)
    if cuff:
        rbox(bm, (1.5 * s, 2.1, 0), (1.1 + bulk, 0.08, 1.1 + bulk), 0.03)


def trouser_upper(bm, s, bulk=0.0, pocket=False):
    rbox(bm, (0.515 * s, 1.58, 0), (1.04 + bulk, 0.88, 1.08 + bulk), 0.06, seg=2)
    if pocket:
        rbox(bm, (0.515 * s + (0.53 + bulk / 2) * s, 1.5, -0.04), (0.08, 0.42, 0.46), 0.03)
        rbox(bm, (0.515 * s + (0.55 + bulk / 2) * s, 1.73, -0.04), (0.08, 0.06, 0.48), 0.02)


def trouser_lower(bm, s, bulk=0.0):
    rbox(bm, (0.515 * s, 0.74, 0), (1.04 + bulk, 0.86, 1.08 + bulk), 0.06, seg=2)


def knee_pad(bm, s, w=0.64, h=0.42, d=0.2):
    rbox(bm, (0.515 * s, 1.04, -0.6), (w, h, d), 0.07, seg=2)
    rbox(bm, (0.515 * s, 1.04, 0.0), (1.08, 0.08, 1.12), 0.02)                  # strap round the leg


def pouch(bm, c, size, flap=True):
    rbox(bm, c, size, 0.035)
    if flap:
        x, y, z = c
        w, h, d = size
        rbox(bm, (x, y + h / 2 - 0.05, z - 0.012), (w + 0.03, 0.12, d + 0.02), 0.025)


def goggles(bm, y=4.8, z=-0.69, w=0.98, strap=True):
    rbox(bm, (0, y, z), (w, 0.32, 0.14), 0.05)
    rbox(bm, (0, y - 0.14, z - 0.02), (0.18, 0.08, 0.1), 0.03)                   # nose bridge
    if strap:
        strip_band(bm, y, 0.1, 1.34, 1.36, t=0.03, bev=0.012)


def goggle_lenses(bm, y=4.8, z=-0.765, w=0.98):
    for s in (-1, 1):
        rbox(bm, (s * w * 0.24, y + 0.01, z), (w * 0.4, 0.22, 0.03), 0.04)


def plate_carrier(bm, thick=0.12, w=1.7, h=1.15, y=3.18, z_front=-0.6, cummer=True, straps=True):
    rbox(bm, (0, y, z_front - thick / 2), (w, h, thick), 0.06, seg=2)           # front plate bag
    rbox(bm, (0, y, -z_front + thick / 2), (w, h, thick), 0.06, seg=2)          # back plate bag
    if cummer:
        strip_band(bm, y - 0.35, 0.42, w + 0.36, 1.12 + 2 * thick, t=0.07, bev=0.02)
    if straps:
        for s in (-1, 1):
            rbox(bm, (0.55 * s, 3.92, 0.0), (0.3, 0.12, 1.2 + 2 * thick), 0.04)


def backpack(bm, w=1.4, h=1.35, d=0.6, y=3.15, z0=0.62, pockets=True):
    rbox(bm, (0, y, z0 + d / 2), (w, h, d), 0.14, seg=2)
    rbox(bm, (0, y + h / 2 - 0.06, z0 + d / 2), (w + 0.04, 0.16, d + 0.04), 0.07)   # lid
    if pockets:
        rbox(bm, (0, y - 0.18, z0 + d + 0.12), (w * 0.7, h * 0.45, 0.22), 0.07)
        for s in (-1, 1):
            rbox(bm, (s * (w / 2 + 0.1), y - 0.1, z0 + d / 2), (0.2, h * 0.55, d * 0.7), 0.06)


def pack_straps(bm, z0=0.62):
    for s in (-1, 1):
        rbox(bm, (0.5 * s, 3.95, 0.05), (0.24, 0.1, 1.15), 0.03)
        rbox(bm, (0.5 * s, 3.3, -0.6), (0.24, 1.2, 0.06), 0.02)


def kit_parts(kit, col, spec):
    """spec: list of (part name, build, finish)."""
    objs = []
    for name, build, finish in spec:
        base = name.split("_")[0]
        assert base in R15_PARTS, name
        objs.append(gpart("Kit_%s__%s" % (kit, name), build, finish, col))
    return objs + markers("Kit_" + kit, col)


def limbs(spec, sleeve_fin, lower_fin, trouser_fin, bulk=0.0, pocket_arm=False, pocket_leg=False, cuff=True):
    for side, s in (("Right", 1), ("Left", -1)):
        spec.append((side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, bulk, pocket_arm), sleeve_fin))
        spec.append((side + "LowerArm", lambda bm, s=s: lower_sleeve(bm, s, bulk, cuff), lower_fin))
        spec.append((side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, bulk, pocket_leg), trouser_fin))
        spec.append((side + "LowerLeg", lambda bm, s=s: trouser_lower(bm, s, bulk), trouser_fin))


def knee_pads(spec, finish):
    for side, s in (("Right", 1), ("Left", -1)):
        spec.append((side + "LowerLeg_KneePad", lambda bm, s=s: knee_pad(bm, s), finish))


# ---------------------------------------------------------------------------
# Kits
# ---------------------------------------------------------------------------

def build_rifleman(col):
    def helmet(bm):
        dome(bm, 4.52, 5.47, 0.76, 0.8, flare=0.03, back_drop=0.1, front_lift=0.5)
        rbox(bm, (0, 5.08, -0.74), (0.3, 0.2, 0.1), 0.03)                       # NVG shroud
        for s in (-1, 1):
            rbox(bm, (0.73 * s, 4.82, 0.02), (0.06, 0.1, 0.7), 0.015)           # side rails
        strip_band(bm, 4.95, 0.12, 1.5, 1.62, t=0.025, bev=0.01)                 # cover band

    def head_goggles(bm):
        goggles(bm, y=4.78, z=-0.66)

    def carrier(bm):
        plate_carrier(bm, thick=0.12)
        rbox(bm, (0, 3.6, -0.75), (0.8, 0.3, 0.1), 0.03)                        # admin pouch

    def pouches(bm):
        for x in (-0.55, 0.0, 0.55):
            pouch(bm, (x, 2.92, -0.8), (0.44, 0.5, 0.2))
        pouch(bm, (-0.52, 3.45, 0.82), (0.42, 0.55, 0.22))                       # radio pouch on the back
        rcyl(bm, (-0.6, 3.7, 0.85), (-0.66, 4.55, 0.9), 0.018, 6)              # whip antenna (short)

    def belt(bm):
        belt_trousers(bm)
        rbox(bm, (0, 2.32, 0), (2.12, 0.14, 1.14), 0.03)

    def belt_pouches(bm):
        pouch(bm, (0.82, 2.16, -0.45), (0.34, 0.38, 0.26))
        pouch(bm, (-0.8, 2.12, 0.42), (0.36, 0.42, 0.3))

    spec = [
        ("Head", lambda bm: head_wrap(bm), "rf_balaclava"),
        ("Head_Helmet", helmet, "rf_helmet"),
        ("Head_Goggles", head_goggles, "goggle_frame"),
        ("Head_Lens", lambda bm: goggle_lenses(bm, y=4.79, z=-0.74), "goggle_lens"),
        ("UpperTorso", lambda bm: shirt(bm), "rf_cloth"),
        ("UpperTorso_Carrier", carrier, "rf_canvas"),
        ("UpperTorso_Pouches", pouches, "rf_webbing"),
        ("LowerTorso", belt, "rf_trousers"),
        ("LowerTorso_Pouches", belt_pouches, "rf_webbing"),
    ]
    limbs(spec, "rf_cloth", "rf_cloth", "rf_trousers", pocket_arm=True, pocket_leg=True)
    knee_pads(spec, "rf_pads")
    return kit_parts("Rifleman", col, spec)


def build_medic(col):
    def cap(bm):
        dome(bm, 4.96, 5.42, 0.74, 0.76, rings=6)
        rbox(bm, (0, 4.99, -0.84), (0.92, 0.05, 0.36), 0.02)                     # bill
        rbox(bm, (0, 5.0, 0.0), (1.46, 0.06, 1.5), 0.02)                          # band
        rbox(bm, (0, 5.0, -0.66), (0.5, 0.12, 0.08), 0.02)                       # shield hinge

    def shield(bm):
        sheet_arc(bm, 0, 0.05, 0.78, 25, 155, 4.06, 5.0, thick=0.02, n=12)

    def vest(bm):
        rbox(bm, (0, 3.15, -0.6), (1.72, 1.2, 0.1), 0.05, seg=2)
        rbox(bm, (0, 3.15, 0.6), (1.72, 1.2, 0.1), 0.05, seg=2)
        strip_band(bm, 2.85, 0.4, 2.12, 1.24, t=0.05, bev=0.02)
        for s in (-1, 1):
            rbox(bm, (0.55 * s, 3.92, 0.0), (0.3, 0.12, 1.24), 0.04)
            pouch(bm, (0.55 * s, 2.85, -0.7), (0.46, 0.44, 0.16))
        pouch(bm, (0.45, 3.5, -0.7), (0.4, 0.32, 0.12))

    def pack(bm):
        backpack(bm, w=1.6, h=1.45, d=0.72, y=3.1, z0=0.66)

    def plus_patches(bm):
        plus_r(bm, (-0.5, 3.52, -0.66), 0.3, 0.09, 0.03)                      # left chest
        plus_r(bm, (0, 3.18, 1.75), 0.6, 0.18, 0.03, "back")                   # big plus on the pack
        for s in (-1, 1):
            plus_r(bm, (s * 0.92, 3.1, 1.02), 0.3, 0.09, 0.03, "right" if s > 0 else "left")   # pack sides

    def arm_plus(s):
        return lambda bm: plus_r(bm, (1.5 * s + 0.555 * s, 3.4, 0.0), 0.34, 0.1, 0.03, "right" if s > 0 else "left")

    spec = [
        ("Head", lambda bm: head_wrap(bm), "md_balaclava"),
        ("Head_Cap", cap, "md_cap"),
        ("Head_Shield", shield, "md_shield"),
        ("UpperTorso", lambda bm: shirt(bm), "md_cloth"),
        ("UpperTorso_Vest", vest, "md_vest"),
        ("UpperTorso_Pack", pack, "md_pack"),
        ("UpperTorso_Straps", lambda bm: pack_straps(bm), "md_straps"),
        ("UpperTorso_Plus", plus_patches, "md_plus"),
        ("LowerTorso", lambda bm: belt_trousers(bm), "md_trousers"),
        ("LowerTorso_Pouch", lambda bm: pouch(bm, (0.75, 2.14, -0.5), (0.4, 0.4, 0.26)), "md_straps"),
        ("RightUpperArm_Plus", arm_plus(1), "md_plus"),
        ("LeftUpperArm_Plus", arm_plus(-1), "md_plus"),
    ]
    limbs(spec, "md_cloth", "md_cloth", "md_trousers")
    knee_pads(spec, "md_pads")
    return kit_parts("Medic", col, spec)


def build_scout(col):
    rng = random.Random(7)

    def hood(bm):
        rbox(bm, (0, 4.66, 0.1), (1.44, 1.4, 1.34), 0.28, seg=2)                 # crown and back
        for s in (-1, 1):
            rbox(bm, (0.64 * s, 4.52, -0.52), (0.18, 1.16, 0.34), 0.07)         # face opening sides
        rbox(bm, (0, 5.24, -0.6), (1.38, 0.2, 0.36), 0.08)                      # peak over the brow
        rbox(bm, (0, 4.0, 0.42), (1.4, 0.38, 0.6), 0.14)                        # drape on the neck

    def scarf(bm):
        head_wrap(bm, 1.26, 0.2)
        rbox(bm, (0, 4.3, -0.62), (1.1, 0.5, 0.14), 0.07)                       # wrap over the mouth
        rbox(bm, (0, 4.02, -0.5), (1.3, 0.22, 0.42), 0.09)

    def device(bm):
        rbox(bm, (0.36, 5.05, -0.78), (0.3, 0.2, 0.26), 0.04)                    # rangefinder on the hood
        rcyl(bm, (0.36, 5.05, -0.9), (0.36, 5.05, -1.0), 0.07, 12)
        rbox(bm, (0.56, 5.08, -0.62), (0.1, 0.06, 0.36), 0.02)                    # arm to the hood

    def device_lens(bm):
        rcyl(bm, (0.36, 5.05, -1.0), (0.36, 5.05, -1.02), 0.055, 12)

    def rig(bm):
        rbox(bm, (0, 3.0, -0.66), (1.5, 0.42, 0.16), 0.05)
        for x in (-0.54, -0.18, 0.18, 0.54):
            pouch(bm, (x, 3.0, -0.8), (0.32, 0.46, 0.14))
        for s in (-1, 1):                                                        # X harness
            rbox(bm, (0.42 * s, 3.55, -0.6), (0.18, 0.8, 0.05), 0.02)
            rbox(bm, (0.5 * s, 3.94, 0.0), (0.2, 0.1, 1.14), 0.03)
            rbox(bm, (0.0, 3.3, 0.58 + 0.03 * (s + 1)), (0.2, 1.2, 0.05), 0.02,
                 rot=Matrix.Rotation(math.radians(32 * s), 4, "Y"))
        strip_band(bm, 2.82, 0.12, 2.12, 1.14, t=0.03)

    def strips(seed, finish_side):
        def build(bm):
            r = random.Random(seed)
            for s in (-1, 1):
                for i in range(9):
                    x = s * (0.35 + 0.95 * r.random()) + (0.6 * s if finish_side else 0)
                    z = -0.5 + r.random() * 1.0
                    y = 4.0 + 0.06 * r.random()
                    ln = 0.35 + 0.3 * r.random()
                    tilt = Matrix.Rotation(math.radians(r.uniform(-25, 25)), 4, "Y") @ \
                        Matrix.Rotation(math.radians(r.uniform(-12, 12)), 4, "X")
                    rbox(bm, (x, y - ln / 2, z), (0.09, ln, 0.02), 0.0, rot=tilt)
        return build

    def cape(bm):
        rbox(bm, (0, 3.95, 0.05), (2.12, 0.1, 1.14), 0.04)                       # netting over the shoulders
        strips(11, False)(bm)

    def arm_strips(s):
        def build(bm):
            r = random.Random(20 + s)
            rbox(bm, (1.5 * s, 3.98, 0.0), (1.12, 0.08, 1.12), 0.03)
            for i in range(10):
                a = r.uniform(0, 2 * math.pi)
                x = 1.5 * s + 0.56 * math.cos(a)
                z = 0.56 * math.sin(a)
                ln = 0.3 + 0.35 * r.random()
                rot = Matrix.Rotation(-a + math.pi / 2, 4, "Z") @ Matrix.Rotation(math.radians(r.uniform(-15, 15)), 4, "X")
                rbox(bm, (x, 3.96 - ln / 2, z), (0.09, ln, 0.02), 0.0, rot=rot)
        return build

    spec = [
        ("Head", scarf, "sc_scarf"),
        ("Head_Hood", hood, "sc_hood"),
        ("Head_Goggles", lambda bm: goggles(bm, y=4.78, z=-0.67, strap=False), "goggle_frame"),
        ("Head_Lens", lambda bm: goggle_lenses(bm, y=4.79, z=-0.75), "goggle_lens"),
        ("Head_Rangefinder", device, "sc_device"),
        ("Head_RangefinderLens", device_lens, "goggle_lens"),
        ("UpperTorso", lambda bm: shirt(bm), "sc_jacket"),
        ("UpperTorso_Rig", rig, "sc_rig"),
        ("UpperTorso_Strips", cape, "sc_strips"),
        ("LowerTorso", lambda bm: belt_trousers(bm), "sc_trousers"),
        ("LowerTorso_Pouch", lambda bm: pouch(bm, (-0.8, 2.14, 0.4), (0.34, 0.4, 0.28)), "sc_rig"),
        ("RightUpperArm_Strips", arm_strips(1), "sc_strips2"),
        ("LeftUpperArm_Strips", arm_strips(-1), "sc_strips2"),
    ]
    limbs(spec, "sc_jacket", "sc_jacket", "sc_trousers", pocket_leg=True)
    del rng
    return kit_parts("Scout", col, spec)


def build_breacher(col):
    def helmet(bm):
        dome(bm, 4.45, 5.5, 0.8, 0.84, flare=0.04, back_drop=0.14, front_lift=0.22)
        for s in (-1, 1):
            rbox(bm, (0.76 * s, 4.75, 0.05), (0.08, 0.5, 0.9), 0.03)            # side plates
            rbox(bm, (0.78 * s, 4.95, -0.1), (0.06, 0.1, 0.6), 0.015)           # rails
        rbox(bm, (0, 5.17, -0.76), (0.34, 0.16, 0.12), 0.03)                     # shroud

    def guard(bm):
        sheet_arc(bm, 0, 0.0, 0.76, 20, 160, 4.0, 4.48, thick=0.06, n=12)        # mandible guard
        for s in (-1, 1):
            rbox(bm, (0.72 * s, 4.42, -0.18), (0.1, 0.36, 0.42), 0.03)          # hinges to the helmet
        for i in range(4):
            rbox(bm, (-0.18 + i * 0.12, 4.22, -0.8), (0.05, 0.2, 0.03), 0.01)   # vents

    def visor(bm):
        sheet_arc(bm, 0, 0.0, 0.8, 22, 158, 4.46, 5.06, thick=0.03, n=12)

    def carrier(bm):
        plate_carrier(bm, thick=0.2, w=1.86, h=1.25, y=3.15)
        rbox(bm, (0, 2.62, -0.82), (1.2, 0.3, 0.12), 0.04)                      # groin flap
        for x in (-0.5, 0.0, 0.5):
            pouch(bm, (x, 2.95, -0.86), (0.4, 0.42, 0.16))

    # Bandolier over the left shoulder: front and back straps run from the left shoulder down to the right hip.
    strap_dir = Vector((-math.sin(math.radians(36)), 0, math.cos(math.radians(36))))   # Blender (x, ., z), going up
    shell_dir = Vector((strap_dir.z, 0, -strap_dir.x))                                  # across the strap

    def bandolier(bm):
        strap = Matrix.Rotation(math.radians(-36), 4, "Y")
        box(bm, rb((0.05, 3.25, -0.86)), (0.26, 0.05, 2.0), 0.02, rot=strap)
        box(bm, rb((0.05, 3.25, 0.86)), (0.26, 0.05, 2.0), 0.02, rot=strap)

    def shells(bm):
        for i in range(9):
            t = -0.75 + i * 0.19
            c = rb((0.05, 3.25, -0.905)) + strap_dir * t
            cyl(bm, c - shell_dir * 0.1, c + shell_dir * 0.08, 0.045, 8)

    def pads(s):
        return lambda bm: (rbox(bm, (1.5 * s + 0.08 * s, 3.86, 0), (1.26, 0.32, 1.22), 0.12, seg=2),
                           rbox(bm, (1.5 * s + 0.58 * s, 3.52, 0), (0.16, 0.56, 1.1), 0.06))

    spec = [
        ("Head", lambda bm: head_wrap(bm), "br_balaclava"),
        ("Head_Helmet", helmet, "br_helmet"),
        ("Head_Guard", guard, "br_guard"),
        ("Head_Visor", visor, "br_visor"),
        ("UpperTorso", lambda bm: shirt(bm), "br_cloth"),
        ("UpperTorso_Carrier", carrier, "br_carrier"),
        ("UpperTorso_Bandolier", bandolier, "br_webbing"),
        ("UpperTorso_Shells", shells, "br_shells"),
        ("LowerTorso", lambda bm: (belt_trousers(bm), rbox(bm, (0, 2.32, 0), (2.12, 0.14, 1.14), 0.03)), "br_trousers"),
        ("RightUpperArm_Pad", pads(1), "br_pads"),
        ("LeftUpperArm_Pad", pads(-1), "br_pads"),
    ]
    limbs(spec, "br_cloth", "br_cloth", "br_trousers", pocket_leg=True)
    knee_pads(spec, "br_pads")
    return kit_parts("Breacher", col, spec)


def build_gunner(col):
    def helmet(bm):
        dome(bm, 4.62, 5.44, 0.75, 0.79, flare=0.02, back_drop=0.06, front_lift=0.24)
        for i in range(3):                                                       # vents on top
            rbox(bm, (-0.25 + i * 0.25, 5.33, 0.0), (0.1, 0.04, 0.5), 0.015)
        for s in (-1, 1):
            rbox(bm, (0.72 * s, 4.85, 0.0), (0.06, 0.12, 0.8), 0.015)            # rails

    def ears(bm):
        for s in (-1, 1):
            rcyl(bm, (0.66 * s, 4.58, 0.02), (0.86 * s, 4.58, 0.02), 0.3, 14)    # cups
            rcyl(bm, (0.62 * s, 4.58, 0.02), (0.68 * s, 4.58, 0.02), 0.27, 14)   # cushions
            rbox(bm, (0.8 * s, 4.86, 0.02), (0.06, 0.36, 0.12), 0.02)            # arms up to the rails

    def glasses(bm):
        for s in (-1, 1):
            rbox(bm, (0.24 * s, 4.76, -0.66), (0.42, 0.2, 0.04), 0.04)
        rbox(bm, (0, 4.82, -0.67), (0.98, 0.05, 0.05), 0.015)

    def vest(bm):
        plate_carrier(bm, thick=0.18, w=1.84, h=1.2, y=3.15)

    def pouches(bm):
        for x in (-0.48, 0.48):
            pouch(bm, (x, 2.88, -0.92), (0.66, 0.56, 0.3))                      # ammo box pouches
        pouch(bm, (0, 3.55, -0.82), (0.7, 0.3, 0.14))
        for s in (-1, 1):
            pouch(bm, (1.08 * s, 2.95, 0.0), (0.2, 0.5, 0.5))

    def pack(bm):
        backpack(bm, w=1.7, h=1.6, d=0.9, y=3.05, z0=0.72)
        rcyl(bm, (-0.75, 3.98, 1.15), (0.75, 3.98, 1.15), 0.17, 12)              # rolled mat on top

    spec = [
        ("Head", lambda bm: head_wrap(bm), "gn_balaclava"),
        ("Head_Helmet", helmet, "gn_helmet"),
        ("Head_Ears", ears, "gn_ears"),
        ("Head_Glasses", glasses, "gn_glasses"),
        ("UpperTorso", lambda bm: shirt(bm), "gn_cloth"),
        ("UpperTorso_Vest", vest, "gn_vest"),
        ("UpperTorso_Pouches", pouches, "gn_pouches"),
        ("UpperTorso_Pack", pack, "gn_pack"),
        ("UpperTorso_Straps", lambda bm: pack_straps(bm), "gn_pouches"),
        ("LowerTorso", lambda bm: (belt_trousers(bm), rbox(bm, (0, 2.32, 0), (2.12, 0.14, 1.14), 0.03)), "gn_trousers"),
        ("LowerTorso_Pouches", lambda bm: (pouch(bm, (0.8, 2.15, -0.45), (0.36, 0.4, 0.28)),
                                           pouch(bm, (-0.8, 2.15, -0.45), (0.36, 0.4, 0.28))), "gn_pouches"),
    ]
    limbs(spec, "gn_cloth", "gn_cloth", "gn_trousers", pocket_arm=True, pocket_leg=True)
    knee_pads(spec, "gn_pads")
    return kit_parts("Gunner", col, spec)


def build_vanguard(col):
    def helmet(bm):
        dome(bm, 4.86, 5.56, 0.77, 0.82, rings=7, q_plan=0.42)
        lathe(bm, [(4.82, 1.08), (4.86, 1.1), (4.92, 0.76), (4.96, 0.74)], seg=18, axis="Z", squash=(0.9, 1.0))  # brim
        for v in bm.verts:                                       # long brim at the back, short at the front
            if v.co.z < 4.97 and abs(v.co.y) > 0.6:
                v.co.y *= 1.25 if v.co.y < 0 else 0.86
                if v.co.y < -0.8:
                    v.co.z -= 0.12 * (-v.co.y - 0.8)
        rbox(bm, (0, 5.4, 0.0), (0.1, 0.16, 1.3), 0.03)                         # comb ridge
        rbox(bm, (0, 5.15, -0.82), (0.36, 0.42, 0.06), 0.04)                    # front holder (plain)

    def visor(bm):
        sheet_arc(bm, 0, 0.0, 0.84, 42, 138, 4.52, 4.98, thick=0.025, n=10)

    def mask(bm):
        rbox(bm, (0, 4.42, -0.66), (0.86, 0.66, 0.26), 0.12, seg=2)
        rbox(bm, (0, 4.75, -0.68), (0.9, 0.24, 0.16), 0.06)                       # seal round the eyes
        strip_band(bm, 4.55, 0.1, 1.34, 1.36, t=0.03, bev=0.012)

    def filters(bm):
        for s in (-1, 1):
            rcyl(bm, (0.3 * s, 4.28, -0.78), (0.42 * s, 4.2, -0.98), 0.14, 14)
        rbox(bm, (0, 4.2, -0.82), (0.22, 0.16, 0.12), 0.03)                       # exhale valve

    def coat(bm):
        shirt(bm, collar=False, bulk=0.14)
        rbox(bm, (0, 4.0, 0.04), (1.46, 0.22, 1.2), 0.08)                          # high collar
        rbox(bm, (0.02, 3.2, -0.62), (0.08, 1.6, 0.04), 0.01)                     # closure flap
        for y in (2.75, 3.25, 3.7):
            rbox(bm, (0.08, y, -0.645), (0.14, 0.06, 0.03), 0.01)                 # clasps

    def coat_skirt(bm):
        rbox(bm, (0, 2.08, 0), (2.24, 0.7, 1.24), 0.08, seg=2)

    def stripes(bm):
        strip_band(bm, 2.9, 0.12, 2.24, 1.24, t=0.025, bev=0.01)
        strip_band(bm, 2.75, 0.06, 2.24, 1.24, t=0.03, bev=0.01)
        rbox(bm, (0, 3.55, 0.63), (1.8, 0.12, 0.03), 0.01)                        # across the back

    def skirt_stripes(bm):
        strip_band(bm, 1.82, 0.12, 2.26, 1.26, t=0.025, bev=0.01)

    def limb_stripe(part, s, y, w):
        def build(bm):
            x = 1.5 * s if "Arm" in part else 0.515 * s
            strip_band_x(bm, x, y, w)
        return build

    def strip_band_x(bm, x, y, w):
        for dz in (-w / 2, w / 2):
            rbox(bm, (x, y, dz), (w, 0.12, 0.03), 0.01)
        for dx in (-w / 2, w / 2):
            rbox(bm, (x + dx, y, 0), (0.03, 0.12, w - 0.04), 0.01)

    spec = [
        ("Head", lambda bm: head_wrap(bm), "vg_hood"),
        ("Head_Helmet", helmet, "vg_helmet"),
        ("Head_Visor", visor, "vg_visor"),
        ("Head_Mask", mask, "vg_mask"),
        ("Head_Filters", filters, "vg_filters"),
        ("UpperTorso", coat, "vg_coat"),
        ("UpperTorso_Stripes", stripes, "vg_stripes"),
        ("LowerTorso", coat_skirt, "vg_coat"),
        ("LowerTorso_Stripes", skirt_stripes, "vg_stripes"),
    ]
    limbs(spec, "vg_coat", "vg_coat", "vg_trousers", bulk=0.1, cuff=False)
    for side, s in (("Right", 1), ("Left", -1)):
        spec.append((side + "LowerArm_Stripe", limb_stripe("Arm", s, 2.35, 1.2), "vg_stripes"))
        spec.append((side + "UpperArm_Stripe", limb_stripe("Arm", s, 3.3, 1.22), "vg_stripes"))
        spec.append((side + "LowerLeg_Stripe", limb_stripe("Leg", s, 0.55, 1.18), "vg_stripes"))
    return kit_parts("Vanguard", col, spec)


KIT_BUILDERS = {
    "Kit_Rifleman": build_rifleman,
    "Kit_Medic": build_medic,
    "Kit_Scout": build_scout,
    "Kit_Breacher": build_breacher,
    "Kit_Gunner": build_gunner,
    "Kit_Vanguard": build_vanguard,
}

props.BUILDERS.update(KIT_BUILDERS)
props.HAS_MARKERS.update(KIT_BUILDERS)
# Part lists are filled in after the build (they depend on the spec above): see kit_part_names().


def kit_part_names(kit):
    return [o.name.split("__", 1)[1] for o in props.prop_objects(kit) if o.name.split("__", 1)[1] not in props.MARKER_NAMES]


PG.KIT_NAMES = list(KIT_BUILDERS)
