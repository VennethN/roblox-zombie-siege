"""Class gadgets and run props of docs/ASSETS.md, registered into props.BUILDERS.

Anchored props: origin at the bottom centre, front towards Blender +Y (the contract's forward), up +Z.
MedPack and Flare are thrown: their origin is at their centre (the flare lies along +Y with the burning
tip forward). JournalNote lies flat (origin at the bottom centre). No markers, like the older props.
"""

import math
import random

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import props
from props_grounded import (add_finish, band, box, cyl, extrude, gpart, lathe, rx, rz, sphere, torus,
                            tube, _new, xform, about)

for name, key, rgb, rough in (
    ("case_olive", "plate", (0.27, 0.30, 0.22), 0.6), ("case_grey", "plate", (0.33, 0.35, 0.36), 0.55),
    ("med_white", "paint", (0.92, 0.92, 0.90), 0.5), ("med_bag", "canvas", (0.20, 0.33, 0.22), 0.85),
    ("supplies", "cloth", (0.82, 0.80, 0.74), 0.85), ("frame_steel", "gunmetal", (0.28, 0.29, 0.30), 0.5),
    ("mine_od", "polymer", (0.30, 0.33, 0.22), 0.65), ("wire", "steel", (0.40, 0.40, 0.38), 0.5),
    ("crate_wood", "wood", (0.33, 0.35, 0.22), 0.7), ("crate_batten", "wood", (0.27, 0.29, 0.18), 0.7),
    ("ammo_can", "paint", (0.25, 0.28, 0.19), 0.55), ("sandbag", "sandbag", (0.55, 0.49, 0.36), 0.95),
    ("post_wood", "wood", (0.36, 0.27, 0.18), 0.8), ("battery", "polymer", (0.17, 0.18, 0.17), 0.6),
    ("cable", "rubber", (0.06, 0.06, 0.06), 0.8), ("lamp_housing", "paint", (0.62, 0.55, 0.20), 0.5),
    ("mast", "steel", (0.52, 0.53, 0.54), 0.4), ("goods", "cloth", (0.52, 0.45, 0.32), 0.9),
    ("straps_tan", "webbing", (0.55, 0.47, 0.30), 0.85), ("lantern", "polymer", (0.14, 0.15, 0.14), 0.6),
    ("radio_od", "paint", (0.29, 0.31, 0.22), 0.6), ("knobs", "polymer", (0.06, 0.06, 0.065), 0.5),
    ("board", "wood", (0.40, 0.29, 0.18), 0.7), ("clip_steel", "steel", (0.62, 0.63, 0.64), 0.3),
    ("stalk", "organic", (0.33, 0.28, 0.33), 0.8), ("sac", "organic", (0.60, 0.60, 0.38), 0.5),
):
    add_finish(name, key, rgb, rough)


def noise(x, y, z, seed=0.0):
    """Cheap deterministic value noise in -1..1."""
    return (math.sin(x * 3.1 + y * 1.7 + seed) * math.sin(y * 2.3 - z * 1.3 + seed * 0.7) +
            0.5 * math.sin(z * 4.7 + x * 2.9 + seed * 1.3)) / 1.5


def pillow(bm, c, size, yaw=0.0, n=5, squash=0.35):
    """Sandbag: a squarish rounded cushion of the given size, turned by yaw degrees round Z."""
    before = set(bm.verts)
    rows = []
    for i in range(n + 1):
        th = math.pi * i / n - math.pi / 2
        ring = []
        for j in range(2 * n if 0 < i < n else 1):
            ph = 2 * math.pi * j / (2 * n)
            x, y, z = math.cos(th) * math.cos(ph), math.cos(th) * math.sin(ph), math.sin(th)
            e = squash
            x = math.copysign(abs(x) ** e, x)
            y = math.copysign(abs(y) ** e, y)
            z = math.copysign(abs(z) ** 0.6, z)
            ring.append(bm.verts.new((x * size[0] / 2, y * size[1] / 2, z * size[2] / 2)))
        rows.append(ring)
    m = 2 * n
    for i in range(n):
        a, b = rows[i], rows[i + 1]
        for j in range(m):
            k = (j + 1) % m
            if len(a) == 1:
                bm.faces.new((a[0], b[k], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[j], a[k], b[0]))
            else:
                bm.faces.new((a[j], a[k], b[k], b[j]))
    new = _new(bm, before)
    for v in new:                                  # sag the top a little and make the ends lumpy
        v.co.z -= 0.08 * size[2] * (1 - abs(v.co.x) / (size[0] / 2)) ** 2 * (1 if v.co.z > 0 else 0)
    xform(bm, new, Matrix.Translation(Vector(c)) @ rz(yaw))


def arc_slab(bm, cy, r, a0, a1, z0, z1, thick, n=8):
    """Curved slab: part of a vertical cylinder shell, axis through (0, cy), from angle a0 to a1 (degrees,
    90 = +Y), outer radius r, thickness thick, between heights z0 and z1."""
    rows = []
    for rr in (r - thick, r):
        row = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            row.append((bm.verts.new((rr * math.cos(a), cy + rr * math.sin(a), z0)),
                        bm.verts.new((rr * math.cos(a), cy + rr * math.sin(a), z1))))
        rows.append(row)
    inner, outer = rows
    for i in range(n):
        a0v, a1v, b0v, b1v = inner[i], inner[i + 1], outer[i], outer[i + 1]
        bm.faces.new((a0v[0], a0v[1], a1v[1], a1v[0]))
        bm.faces.new((b0v[0], b1v[0], b1v[1], b0v[1]))
        bm.faces.new((a0v[1], b0v[1], b1v[1], a1v[1]))
        bm.faces.new((a0v[0], a1v[0], b1v[0], b0v[0]))
    for i in (0, n):
        a, b = inner[i], outer[i]
        bm.faces.new((a[0], b[0], b[1], a[1]))


def plus_face(bm, c, size, bar, depth, axis="Y"):
    """Plus sign (one cross-shaped prism, no overlapping faces) facing along Blender axis Y (front/back),
    X (sides) or Z (up)."""
    a, b = size / 2, bar / 2
    cross = [(-b, -a), (b, -a), (b, -b), (a, -b), (a, b), (b, b), (b, a), (-b, a), (-b, b), (-a, b), (-a, -b), (-b, -b)]
    x, y, z = c
    if axis == "Y":
        extrude(bm, [(x + p, z + q) for p, q in cross], "Y", y - depth / 2, y + depth / 2, 0.004)
    elif axis == "X":
        extrude(bm, [(y + p, z + q) for p, q in cross], "X", x - depth / 2, x + depth / 2, 0.004)
    else:
        extrude(bm, [(x + p, y + q) for p, q in cross], "Z", z - depth / 2, z + depth / 2, 0.004)


def hollow_box(bm, c, size, t, bev=0.02, floor=True):
    """Open-topped box: floor and four walls of thickness t."""
    x, y, z = c
    w, d, h = size
    if floor:
        box(bm, (x, y, z - h / 2 + t / 2), (w, d, t), bev)
    box(bm, (x, y - d / 2 + t / 2, z), (w, t, h), bev)
    box(bm, (x, y + d / 2 - t / 2, z), (w, t, h), bev)
    box(bm, (x - w / 2 + t / 2, y, z), (t, d - 2 * t, h), bev)
    box(bm, (x + w / 2 - t / 2, y, z), (t, d - 2 * t, h), bev)


def polyline(bm, pts, r, seg=6):
    for a, b in zip(pts, pts[1:]):
        cyl(bm, a, b, r, seg)
    for p in pts[1:-1]:
        sphere(bm, p, r, (1, 1, 1), 1)


# ---------------------------------------------------------------------------

def build_trauma_station(col):
    p = "TraumaStation"
    cz0, cz1 = 1.6, 2.02            # case tray bottom/top

    def legs(bm):
        for x in (-0.95, 0.95):
            cyl(bm, (x, -0.42, 0.04), (x, 0.42, cz0 - 0.03), 0.035, 8)
            cyl(bm, (x, 0.42, 0.04), (x, -0.42, cz0 - 0.03), 0.035, 8)
            for y in (-0.42, 0.42):
                box(bm, (x, y, 0.03), (0.1, 0.18, 0.06), 0.02)
            cyl(bm, (x - 0.05, 0, 0.8), (x + 0.05, 0, 0.8), 0.05, 10)
        for y in (-0.42, 0.42):
            cyl(bm, (-1.0, y, cz0 - 0.03), (1.0, y, cz0 - 0.03), 0.03, 8)
        cyl(bm, (-0.95, 0.42, 0.04), (0.95, 0.42, 0.04), 0.025, 6)

    def case(bm):
        hollow_box(bm, (0, 0, (cz0 + cz1) / 2), (2.2, 1.0, cz1 - cz0), 0.06, 0.02)
        box(bm, (0, 0, cz1 - 0.01), (2.24, 1.04, 0.03), 0.01)                       # rim
        # lid standing open at the back with an organiser panel
        box(bm, (0, -0.56, cz1 + 0.5), (2.2, 0.08, 1.0), 0.03)
        box(bm, (0, -0.5, cz1 + 0.5), (2.0, 0.04, 0.86), 0.01)
        for x in (-0.6, 0.0, 0.6):
            box(bm, (x, -0.46, cz1 + 0.3), (0.5, 0.06, 0.3), 0.02)                  # pockets
        for x in (-1.12, 1.12):                                                      # side handles
            torus(bm, (x * 1.02, 0, cz0 + 0.3), 0.12, 0.02, seg=10, rseg=4, axis="X", arc=180)
        for x in (-0.7, 0.7):                                                        # latches
            box(bm, (x, 0.51, cz1 - 0.06), (0.12, 0.04, 0.1), 0.01)

    def supplies(bm):
        for i in range(4):                                                           # bandage rolls
            cyl(bm, (-0.85 + i * 0.22, -0.18, cz0 + 0.2), (-0.85 + i * 0.22, 0.18, cz0 + 0.2), 0.1, 10)
        box(bm, (0.15, -0.15, cz0 + 0.2), (0.4, 0.5, 0.25), 0.02)                    # dressing packs
        box(bm, (0.15, 0.25, cz0 + 0.18), (0.4, 0.25, 0.2), 0.02)
        box(bm, (0.7, 0.0, cz0 + 0.22), (0.5, 0.7, 0.3), 0.03)
        for i in range(3):                                                           # tubes / vials
            cyl(bm, (0.55 + i * 0.12, -0.3, cz0 + 0.37), (0.55 + i * 0.12, -0.3, cz0 + 0.5), 0.035, 8)

    def lamp(bm):
        cyl(bm, (0.95, -0.56, cz1 + 1.0), (0.95, -0.52, cz1 + 1.12), 0.025, 6)
        cyl(bm, (0.95, -0.52, cz1 + 1.12), (0.9, -0.4, cz1 + 1.16), 0.025, 6)
        box(bm, (0.88, -0.32, cz1 + 1.12), (0.22, 0.18, 0.12), 0.03, rot=rx(-30))

    def glow(bm):
        box(bm, (0.88, -0.25, cz1 + 1.08), (0.16, 0.03, 0.08), 0.01, rot=rx(-30), pivot=(0.88, -0.32, cz1 + 1.12))

    def plus(bm):
        plus_face(bm, (0, -0.47, cz1 + 0.68), 0.36, 0.11, 0.02)                     # on the open lid
        plus_face(bm, (-0.5, 0.515, (cz0 + cz1) / 2), 0.26, 0.08, 0.02)              # case front
        plus_face(bm, (0.5, 0.515, (cz0 + cz1) / 2), 0.26, 0.08, 0.02)

    return [
        gpart(p + "__Case", case, "case_olive", col),
        gpart(p + "__Supplies", supplies, "supplies", col),
        gpart(p + "__Legs", legs, "frame_steel", col),
        gpart(p + "__Lamp", lamp, "lantern", col),
        gpart(p + "__Glow", glow, "glow_green", col),
        gpart(p + "__Plus", plus, "med_white", col),
    ]


def build_medpack(col):
    p = "MedPack"

    def bag(bm):
        box(bm, (0, 0, 0), (0.92, 0.46, 0.5), 0.12, seg=2)
        for x in (-0.49, 0.49):                                                      # end pockets
            box(bm, (x, 0, -0.05), (0.08, 0.32, 0.3), 0.04)
        box(bm, (0, 0, 0.255), (0.86, 0.05, 0.02), 0.008)                            # zipper
        for x in (-0.25, 0.25):                                                      # compression straps
            box(bm, (x, 0, 0), (0.07, 0.49, 0.53), 0.01)
        torus(bm, (0, 0, 0.27), 0.16, 0.022, seg=12, rseg=4, axis="Y", arc=180)      # handle

    def plus(bm):
        plus_face(bm, (0, 0.24, 0.0), 0.26, 0.08, 0.02)
        plus_face(bm, (0, -0.24, 0.0), 0.26, 0.08, 0.02)
        plus_face(bm, (-0.15, 0.0, 0.258), 0.2, 0.06, 0.015, axis="Z")

    return [gpart(p + "__Bag", bag, "med_bag", col), gpart(p + "__Plus", plus, "med_white", col)]


def build_tripwire(col):
    p = "Tripwire"
    z0, z1 = 0.36, 0.88

    def body(bm):
        arc_slab(bm, -1.5, 1.62, 70, 110, z0, z1, 0.2, n=8)
        for zz in (z0 + 0.01, z1 - 0.01):                                            # rims
            arc_slab(bm, -1.5, 1.635, 69.5, 110.5, zz - 0.015, zz + 0.015, 0.23, n=8)
        box(bm, (0.0, 0.08, z1 + 0.035), (0.08, 0.1, 0.07), 0.015)                  # slit sight
        for x in (-0.3, 0.3):                                                        # fuse wells
            cyl(bm, (x, 0.03, z1), (x, 0.03, z1 + 0.06), 0.045, 8)

    def legs(bm):
        for x in (-0.35, 0.35):
            cyl(bm, (x, -0.06, z0 + 0.02), (x, 0.2, 0.02), 0.022, 6)
            cyl(bm, (x, 0.06, z0 + 0.02), (x, -0.2, 0.02), 0.022, 6)
            cyl(bm, (x - 0.03, 0.0, z0 - 0.1), (x + 0.03, 0.0, z0 - 0.1), 0.03, 8)
            for y in (0.2, -0.2):
                cyl(bm, (x, y, 0.03), (x, y, -0.0), 0.03, 6, r2=0.008)

    def spool(bm):
        cyl(bm, (-0.07, -0.25, 0.62), (0.07, -0.25, 0.62), 0.08, 12)
        for x in (-0.075, 0.075):
            cyl(bm, (x - 0.01, -0.25, 0.62), (x + 0.01, -0.25, 0.62), 0.11, 12)
        box(bm, (0, -0.2, 0.62), (0.05, 0.08, 0.05), 0.01)
        polyline(bm, [(0.08, -0.26, 0.56), (0.3, -0.3, 0.25), (0.45, -0.32, 0.03), (0.58, -0.3, 0.01)], 0.007, 5)

    def glow(bm):
        box(bm, (0.2, 0.06, z1 + 0.012), (0.03, 0.03, 0.025))

    return [
        gpart(p + "__Body", body, "mine_od", col),
        gpart(p + "__Legs", legs, "frame_steel", col),
        gpart(p + "__Spool", spool, "wire", col),
        gpart(p + "__Glow", glow, "glow_red", col, smooth=False),
    ]


def build_flare(col):
    p = "Flare"

    def stick(bm):
        lathe(bm, [(-0.31, 0.048), (0.28, 0.048), (0.285, 0.044)], seg=12)

    def cap(bm):
        lathe(bm, [(-0.4, 0.04), (-0.395, 0.055), (-0.3, 0.055), (-0.295, 0.05)], seg=12)
        box(bm, (0, -0.35, 0.058), (0.03, 0.06, 0.012), 0.004)                      # striker tab

    def glow(bm):
        lathe(bm, [(0.28, 0.046), (0.32, 0.05), (0.36, 0.045), (0.39, 0.03), (0.405, 0.0)], seg=10)
        r = random.Random(5)
        for i in range(5):
            a = r.uniform(0, 2 * math.pi)
            c = (0.06 * math.cos(a), 0.35 + r.uniform(-0.03, 0.04), 0.06 * math.sin(a))
            box(bm, c, (0.012, 0.03, 0.012), rot=rz(r.uniform(0, 90)))

    return [
        gpart(p + "__Stick", stick, "paint_flare", col),
        gpart(p + "__Cap", cap, "polymer", col),
        gpart(p + "__Glow", glow, "glow_flare", col),
    ]


def build_ammo_crate(col):
    p = "AmmoCrate"
    w, d, h = 2.6, 1.4, 0.95
    lid_angle = 30

    def crate(bm):
        hollow_box(bm, (0, 0, h / 2), (w, d, h), 0.08, 0.015)
        for x in (-w / 2 + 0.05, w / 2 - 0.05):                                      # corner battens
            for y in (-d / 2 + 0.05, d / 2 - 0.05):
                box(bm, (x * 1.01, y * 1.01, h / 2), (0.12, 0.12, h + 0.02), 0.015)
        for zz in (0.32, 0.64):                                                      # plank seams
            for y in (-d / 2 - 0.004, d / 2 + 0.004):
                box(bm, (0, y, zz), (w - 0.2, 0.012, 0.02))
        for x in (-w / 2 - 0.03, w / 2 + 0.03):                                      # rope handles
            torus(bm, (x, 0, 0.62), 0.16, 0.025, seg=10, rseg=4, axis="X", arc=180)
            for y in (-0.16, 0.16):
                box(bm, (x * 0.995, y, 0.62), (0.05, 0.06, 0.08), 0.01)
        # ammo cans inside
        for i in range(4):
            x = -0.9 + i * 0.6
            box(bm, (x, 0.0, 0.47), (0.5, 1.1, 0.72), 0.03)
            box(bm, (x, 0.0, 0.85), (0.54, 1.14, 0.05), 0.015)                       # can lids
            torus(bm, (x, 0.0, 0.875), 0.1, 0.018, seg=8, rseg=4, axis="X", arc=180)  # handles

    def lid(bm):
        before = set(bm.verts)
        box(bm, (0, d / 2, 0.04), (w, d, 0.08), 0.015)
        for x in (-1.0, 0.0, 1.0):
            box(bm, (x, d / 2, 0.1), (0.12, d - 0.1, 0.05), 0.01)
        box(bm, (0, d / 2, -0.035), (w - 0.25, d - 0.25, 0.04), 0.01)                # inner lip
        xform(bm, _new(bm, before), Matrix.Translation((0, -d / 2, h)) @ rx(lid_angle))
        # prop stick from the front rim to the lid
        cyl(bm, (0.9, d / 2 - 0.12, h - 0.02), (0.9, d / 2 - 0.4, h + 0.62), 0.025, 6)

    def latches(bm):
        for x in (-0.8, 0.8):
            box(bm, (x, d / 2 + 0.02, h - 0.1), (0.14, 0.03, 0.16), 0.008)
            box(bm, (x, -d / 2 - 0.02, h - 0.05), (0.2, 0.03, 0.1), 0.008)           # hinges
        for x in (-w / 2, w / 2):                                                    # corner caps
            box(bm, (x, d / 2, h - 0.04), (0.14, 0.14, 0.08), 0.01)

    def rounds(bm):
        # an open can of belted rounds and two loose belts across the cans
        for row in range(3):
            for i in range(9):
                x = -0.3 + i * 0.07
                y = -0.12 + row * 0.12
                cyl(bm, (x, y, 0.88), (x, y, 1.02), 0.02, 6)
                cyl(bm, (x, y, 1.02), (x, y, 1.07), 0.02, 6, r2=0.006)
        for k, y in enumerate((-0.38, 0.36)):
            for i in range(10):
                x = -1.05 + i * 0.09 + k * 1.1
                cyl(bm, (x, y - 0.1, 0.9), (x, y + 0.08, 0.9), 0.02, 6)

    return [
        gpart(p + "__Crate", crate, "crate_wood", col),
        gpart(p + "__Lid", lid, "crate_wood", col),
        gpart(p + "__Latches", latches, "frame_steel", col),
        gpart(p + "__Rounds", rounds, "brass", col),
    ]


def build_sandbag_wall(col):
    p = "SandbagWall"
    R = 14.0
    cy = -R + 0.4                         # centre of curvature behind the wall: front is convex

    def on_arc(x, depth):
        a = math.asin(max(-1.0, min(1.0, x / R)))
        r = R + depth
        return r * math.sin(a), cy + r * math.cos(a), math.degrees(-a)

    def bags(bm):
        rows = [(0.42, [(-0.45, 0.0), (0.45, 0.5)]), (1.24, [(0.0, 0.25)]), (2.06, [(0.0, 0.0)]),
                (2.88, [(0.0, 0.3)])]
        for zi, (z, layers) in enumerate(rows):
            for depth, shift in layers:
                n = 7 if zi < 3 else 6
                span = 9.0 if zi < 3 else 8.0
                for i in range(n):
                    x = -span / 2 + (i + 0.5) * span / n + (shift - 0.25) * 0.6
                    px, py, yaw = on_arc(x, depth)
                    sx = span / n + 0.12
                    pillow(bm, (px, py, z), (sx, 0.95, 0.88), yaw + (5 if (i + zi) % 2 else -4), n=5)

    def post(sign):
        def build(bm):
            px, py, yaw = on_arc(4.85 * sign, 0.0)
            box(bm, (px, py, 2.0), (0.32, 0.32, 4.0), 0.03, rot=rz(yaw))
            box(bm, (px, py, 4.0), (0.36, 0.36, 0.08), 0.02, rot=rz(yaw))
            for z in (1.2, 2.5):
                box(bm, (px - 0.2 * sign, py, z), (0.12, 0.36, 0.06), 0.01, rot=rz(yaw))  # wire ties
        return build

    return [
        gpart(p + "__Bags", bags, "sandbag", col),
        gpart(p + "__Post_L", post(-1), "post_wood", col),
        gpart(p + "__Post_R", post(1), "post_wood", col),
    ]


def build_beacon(col):
    p = "Beacon"
    hub = 2.2
    top = 9.3

    def base(bm):
        cyl(bm, (0, 0, hub - 0.15), (0, 0, hub + 0.15), 0.18, 12)
        for k in range(3):
            a = math.radians(90 + 120 * k)
            foot = (1.38 * math.cos(a), 1.38 * math.sin(a), 0.05)
            cyl(bm, (0.16 * math.cos(a), 0.16 * math.sin(a), hub), foot, 0.055, 8)
            box(bm, foot, (0.26, 0.26, 0.08), 0.02, rot=rz(math.degrees(a)))
            mid = (0.75 * math.cos(a), 0.75 * math.sin(a), 1.0)
            cyl(bm, mid, (0, 0, 1.65), 0.03, 6)                                       # braces to the mast
        cyl(bm, (0, 0, 1.55), (0, 0, 1.75), 0.15, 10)

    def mast(bm):
        cyl(bm, (0, 0, 1.4), (0, 0, 4.9), 0.11, 12)
        cyl(bm, (0, 0, 4.7), (0, 0, 7.6), 0.085, 12)
        cyl(bm, (0, 0, 7.4), (0, 0, top), 0.065, 12)
        for z in (4.8, 7.5):
            cyl(bm, (0, 0, z - 0.08), (0, 0, z + 0.08), 0.14, 12)                    # clamp collars
            box(bm, (0.15, 0, z), (0.12, 0.05, 0.05), 0.01)
        box(bm, (0, -0.2, 2.6), (0.3, 0.22, 0.4), 0.03)                              # junction box

    def lamp(bm):
        box(bm, (0, 0, top + 0.05), (1.3, 1.3, 0.08), 0.02)                          # head frame
        cyl(bm, (0, 0, top - 0.1), (0, 0, top + 0.05), 0.12, 10)
        for k in range(4):
            yaw = 90 * k
            m = rz(yaw)
            c = m @ Vector((0, 0.62, top + 0.36))
            box(bm, c, (0.62, 0.26, 0.44), 0.04, rot=rz(yaw) @ rx(-18))
            for f in range(3):                                                        # fins on the back
                cc = m @ Vector((-0.2 + f * 0.2, 0.45, top + 0.36))
                box(bm, cc, (0.04, 0.1, 0.36), 0.0, rot=rz(yaw) @ rx(-18), pivot=c)
            cc = m @ Vector((0, 0.5, top + 0.1))
            box(bm, cc, (0.08, 0.12, 0.2), 0.01, rot=rz(yaw))                          # yoke

    def glow(bm):
        for k in range(4):
            yaw = 90 * k
            c = rz(yaw) @ Vector((0, 0.62, top + 0.36))
            lens_c = rz(yaw) @ Vector((0, 0.755, top + 0.36))
            box(bm, lens_c, (0.5, 0.03, 0.34), 0.02, rot=rz(yaw) @ rx(-18), pivot=c)

    def antenna(bm):
        cyl(bm, (0.5, -0.5, top + 0.09), (0.5, -0.5, top + 0.25), 0.04, 8)
        cyl(bm, (0.5, -0.5, top + 0.25), (0.5, -0.5, 11.0), 0.012, 6)

    def battery(bm):
        box(bm, (0.85, -0.75, 0.3), (0.95, 0.6, 0.6), 0.04)
        for x in (0.6, 1.1):                                                         # terminals and handle
            cyl(bm, (x, -0.75, 0.6), (x, -0.75, 0.68), 0.04, 8)
        torus(bm, (0.85, -0.75, 0.6), 0.2, 0.02, seg=10, rseg=4, axis="Y", arc=180)
        box(bm, (0.85, -0.44, 0.35), (0.5, 0.02, 0.25), 0.01)                        # label plate (blank)

    def cable(bm):
        pts = []
        a, b = Vector((1.1, -0.75, 0.68)), Vector((0.0, -0.32, 2.5))
        for i in range(9):
            t = i / 8
            pt = a.lerp(b, t)
            pt.z -= 0.55 * math.sin(math.pi * t) * (1 - t)
            pts.append(tuple(pt))
        polyline(bm, pts, 0.025, 6)

    return [
        gpart(p + "__Base", base, "frame_steel", col),
        gpart(p + "__Battery", battery, "battery", col),
        gpart(p + "__Mast", mast, "mast", col),
        gpart(p + "__Lamp", lamp, "lamp_housing", col),
        gpart(p + "__Glow", glow, "glow_warm", col),
        gpart(p + "__Antenna", antenna, "black_steel", col),
        gpart(p + "__Cable", cable, "cable", col),
    ]


def build_supply_cache(col):
    p = "SupplyCache"
    w, d, h = 4.0, 2.6, 1.45
    lid_angle = 38

    def crate(bm):
        hollow_box(bm, (0, 0, h / 2 + 0.12), (w, d, h - 0.24 + 0.24), 0.1, 0.02)
        for y in (-0.9, 0.9):                                                        # skids
            box(bm, (0, y, 0.06), (w + 0.1, 0.22, 0.12), 0.02)
        for x in (-w / 2 + 0.06, w / 2 - 0.06):
            for y in (-d / 2 + 0.06, d / 2 - 0.06):
                box(bm, (x * 1.01, y * 1.01, h / 2 + 0.12), (0.14, 0.14, h + 0.02), 0.02)
        for x in (-0.7, 0.7):
            for y in (-d / 2 - 0.01, d / 2 + 0.01):
                box(bm, (x, y, h / 2 + 0.12), (0.12, 0.03, h - 0.1), 0.01)

    def lid(bm):
        before = set(bm.verts)
        box(bm, (0, d / 2, 0.05), (w, d, 0.1), 0.02)
        for x in (-1.4, 0.0, 1.4):
            box(bm, (x, d / 2, 0.12), (0.14, d - 0.1, 0.05), 0.01)
        xform(bm, _new(bm, before), Matrix.Translation((0, -d / 2, h + 0.12)) @ rx(lid_angle))
        cyl(bm, (-1.5, d / 2 - 0.15, h + 0.1), (-1.5, -d / 2 + 0.55, h + 1.45), 0.03, 6)   # prop stick

    def straps(bm):
        for x in (-1.0, 1.0):
            box(bm, (x, d / 2 + 0.03, h / 2 + 0.12), (0.12, 0.02, h + 0.05), 0.004)
            box(bm, (x, -d / 2 - 0.03, h / 2 + 0.12), (0.12, 0.02, h + 0.05), 0.004)
            box(bm, (x, 0, 0.0), (0.12, d + 0.06, 0.02), 0.004)
            box(bm, (x, d / 2 + 0.045, h * 0.6), (0.16, 0.02, 0.12), 0.006)          # buckles
            band(bm, [(d / 2 + 0.03, h + 0.12), (d / 2 + 0.12, h + 0.02), (d / 2 + 0.14, h - 0.45)], 0.02,
                 x - 0.06, x + 0.06)                                                  # loose ends

    def goods(bm):
        for i, (x, y, sx, sy, sz) in enumerate(((-1.3, -0.5, 0.9, 0.8, 0.7), (-1.3, 0.45, 0.9, 0.9, 0.55),
                                                 (-0.25, -0.4, 0.9, 1.1, 0.95), (0.75, 0.4, 0.8, 1.0, 0.75),
                                                 (1.35, -0.55, 0.9, 0.9, 0.6))):
            box(bm, (x, y, 0.22 + sz / 2 + (0.5 if i == 2 else 0.6)), (sx, sy, sz), 0.03)
        for x in (0.45, 0.7):                                                        # water jugs
            cyl(bm, (x, -0.65, 0.8), (x, -0.65, 1.55), 0.12, 10)
            cyl(bm, (x, -0.65, 1.55), (x, -0.65, 1.62), 0.05, 8)
        box(bm, (-0.25, 0.5, 1.3), (0.8, 0.5, 0.35), 0.08)                           # duffel

    def lamp(bm):
        cyl(bm, (1.75, d / 2 + 0.12, h + 0.12), (1.75, d / 2 + 0.12, h + 0.2), 0.11, 10)
        cyl(bm, (1.75, d / 2 + 0.12, h + 0.42), (1.75, d / 2 + 0.12, h + 0.48), 0.1, 10)
        for a in (0, 120, 240):
            r = math.radians(a)
            cyl(bm, (1.75 + 0.09 * math.cos(r), d / 2 + 0.12 + 0.09 * math.sin(r), h + 0.2),
                (1.75 + 0.09 * math.cos(r), d / 2 + 0.12 + 0.09 * math.sin(r), h + 0.42), 0.012, 4)
        torus(bm, (1.75, d / 2 + 0.12, h + 0.5), 0.08, 0.012, seg=10, rseg=4, axis="X", arc=180)
        box(bm, (1.75, d / 2 + 0.02, h + 0.08), (0.08, 0.1, 0.12), 0.01)             # clip on the rim

    def glow(bm):
        cyl(bm, (1.75, d / 2 + 0.12, h + 0.2), (1.75, d / 2 + 0.12, h + 0.42), 0.075, 10)

    return [
        gpart(p + "__Crate", crate, "crate_wood", col),
        gpart(p + "__Lid", lid, "crate_wood", col),
        gpart(p + "__Straps", straps, "straps_tan", col),
        gpart(p + "__Goods", goods, "goods", col),
        gpart(p + "__Lamp", lamp, "lantern", col),
        gpart(p + "__Glow", glow, "glow_warm", col),
    ]


def build_radio_set(col):
    p = "RadioSet"
    ct = 0.6           # crate top

    def crate(bm):
        box(bm, (0, 0, ct / 2), (1.7, 1.3, ct), 0.03)
        for zz in (0.2, 0.4):
            for y in (-0.655, 0.655):
                box(bm, (0, y, zz), (1.6, 0.012, 0.02))
        for x in (-0.82, 0.82):
            for y in (-0.62, 0.62):
                box(bm, (x, y, ct / 2), (0.1, 0.1, ct + 0.01), 0.01)

    def body(bm):
        box(bm, (-0.15, -0.05, ct + 0.28), (1.0, 0.56, 0.56), 0.04)
        box(bm, (-0.15, -0.42, ct + 0.22), (0.9, 0.2, 0.44), 0.03)                   # battery box behind
        for x in (-0.68, 0.38):                                                      # side handles
            torus(bm, (x, -0.05, ct + 0.3), 0.14, 0.02, seg=8, rseg=4, axis="X", arc=180)
        box(bm, (-0.15, 0.235, ct + 0.3), (0.94, 0.02, 0.48), 0.01)                  # front panel

    def dial(bm):
        cyl(bm, (-0.4, 0.24, ct + 0.32), (-0.4, 0.3, ct + 0.32), 0.09, 14)           # tuning knob
        for x in (0.05, 0.2):
            cyl(bm, (x, 0.24, ct + 0.18), (x, 0.29, ct + 0.18), 0.045, 10)
        for x in (-0.05, 0.1, 0.25):                                                 # toggle switches
            cyl(bm, (x, 0.24, ct + 0.44), (x, 0.31, ct + 0.48), 0.012, 6)
        cyl(bm, (-0.2, 0.24, ct + 0.12), (-0.2, 0.3, ct + 0.12), 0.05, 10)            # handset socket

    def glow(bm):
        box(bm, (0.12, 0.248, ct + 0.33), (0.26, 0.012, 0.09), 0.006)                # dial window

    def handset(bm):
        hx, hy = 0.62, 0.12
        box(bm, (hx, hy, ct + 0.05), (0.12, 0.42, 0.07), 0.03)
        for y in (-0.2, 0.2):
            cyl(bm, (hx, hy + y, ct + 0.03), (hx, hy + y, ct + 0.12), 0.07, 10)
        pts = [(-0.2, 0.3, ct + 0.12), (0.0, 0.42, ct + 0.04), (0.3, 0.4, ct + 0.02), (0.55, 0.3, ct + 0.05)]
        polyline(bm, pts, 0.015, 5)

    def antenna(bm):
        cyl(bm, (-0.55, -0.12, ct + 0.56), (-0.55, -0.12, ct + 0.62), 0.04, 8)
        cyl(bm, (-0.55, -0.12, ct + 0.62), (-0.62, -0.2, ct + 0.82), 0.012, 5)

    return [
        gpart(p + "__Crate", crate, "crate_batten", col),
        gpart(p + "__Body", body, "radio_od", col),
        gpart(p + "__Dial", dial, "knobs", col),
        gpart(p + "__Glow", glow, "glow_warm", col),
        gpart(p + "__Handset", handset, "knobs", col),
        gpart(p + "__Antenna", antenna, "black_steel", col),
    ]


def build_journal_note(col):
    p = "JournalNote"

    def board(bm):
        box(bm, (0, 0, 0.015), (0.9, 1.2, 0.03), 0.02)

    def paper(bm):
        for i, (dx, dy, yaw) in enumerate(((0.0, -0.06, 0.0), (0.015, -0.07, 2.5), (-0.01, -0.05, -1.5))):
            box(bm, (dx, dy, 0.034 + i * 0.006), (0.78, 1.02, 0.004), rot=rz(yaw))
        # curled corner on the top sheet
        box(bm, (0.33, -0.52, 0.06), (0.14, 0.12, 0.004), rot=rx(25) @ rz(10), pivot=(0.33, -0.52, 0.05))

    def clip(bm):
        box(bm, (0, 0.5, 0.05), (0.36, 0.12, 0.03), 0.01)
        box(bm, (0, 0.55, 0.075), (0.3, 0.06, 0.03), 0.01, rot=rx(-15))
        torus(bm, (0, 0.6, 0.06), 0.06, 0.01, seg=10, rseg=4, axis="Z")
        for x in (-0.14, 0.14):                                                      # rivets
            cyl(bm, (x, 0.47, 0.03), (x, 0.47, 0.07), 0.015, 6)

    return [
        gpart(p + "__Board", board, "board", col),
        gpart(p + "__Paper", paper, "paper", col, smooth=False),
        gpart(p + "__Clip", clip, "clip_steel", col),
    ]


def build_pustule(col):
    p = "Pustule"
    sac_c = Vector((0.0, 0.05, 2.35))

    def stalk(bm):
        before = set(bm.verts)
        prof = [(0.0, 0.42), (0.15, 0.36), (0.6, 0.3), (1.1, 0.26), (1.5, 0.24), (1.85, 0.26), (2.0, 0.3)]
        lathe(bm, prof, seg=12, axis="Z")
        for v in _new(bm, before):
            k = noise(v.co.x * 2, v.co.y * 2, v.co.z * 1.5, 1.0)
            v.co.x *= 1 + 0.22 * k
            v.co.y *= 1 + 0.22 * noise(v.co.y * 2, v.co.z, v.co.x * 2, 2.0)
            v.co.x += 0.06 * math.sin(v.co.z * 2.2)
        r = random.Random(3)
        for k in range(6):                                                           # roots
            a = 2 * math.pi * k / 6 + r.uniform(-0.3, 0.3)
            ln = r.uniform(0.75, 1.05)
            pts = [(0.25 * math.cos(a), 0.25 * math.sin(a), 0.35),
                   ((0.25 + ln * 0.5) * math.cos(a), (0.25 + ln * 0.5) * math.sin(a), 0.12),
                   ((0.25 + ln) * math.cos(a + 0.15), (0.25 + ln) * math.sin(a + 0.15), 0.03)]
            for (a0, a1), rr in zip(zip(pts, pts[1:]), (0.12, 0.08)):
                cyl(bm, a0, a1, rr, 7, r2=rr * 0.6)
        for k in range(4):                                                           # sinews up the sac
            a = 2 * math.pi * k / 4 + 0.4
            pts = [(0.22 * math.cos(a), 0.22 * math.sin(a), 1.7),
                   (0.42 * math.cos(a), 0.05 + 0.42 * math.sin(a), 2.0),
                   (0.55 * math.cos(a), 0.05 + 0.55 * math.sin(a), 2.35),
                   (0.38 * math.cos(a), 0.05 + 0.38 * math.sin(a), 2.72)]
            polyline(bm, pts, 0.045, 6)

    def sac(bm):
        before = set(bm.verts)
        sphere(bm, sac_c, 0.6, (1.0, 1.0, 1.08), 3)
        for v in _new(bm, before):
            d = v.co - sac_c
            k = 1 + 0.1 * noise(d.x * 4, d.y * 4, d.z * 4, 4.0)
            v.co = sac_c + d * k

    def glow(bm):
        r = random.Random(9)
        for i in range(9):                                                            # glowing nodules
            a, b = r.uniform(0, 2 * math.pi), r.uniform(-0.6, 1.1)
            d = Vector((math.cos(a) * math.cos(b), math.sin(a) * math.cos(b), math.sin(b) * 1.08))
            sphere(bm, sac_c + d * 0.6, r.uniform(0.07, 0.12), (1, 1, 1), 1)
        lathe(bm, [(2.86, 0.16), (2.93, 0.12), (2.99, 0.0)], seg=8, axis="Z", center=(0, 0.05, 0))   # crown pore

    return [
        gpart(p + "__Stalk", stalk, "stalk", col),
        gpart(p + "__Sac", sac, "sac", col),
        gpart(p + "__Glow", glow, "glow_sick", col),
    ]


GADGET_BUILDERS = {
    "TraumaStation": build_trauma_station,
    "MedPack": build_medpack,
    "Tripwire": build_tripwire,
    "Flare": build_flare,
    "AmmoCrate": build_ammo_crate,
    "SandbagWall": build_sandbag_wall,
    "Beacon": build_beacon,
    "SupplyCache": build_supply_cache,
    "RadioSet": build_radio_set,
    "JournalNote": build_journal_note,
    "Pustule": build_pustule,
}
GADGET_PARTS = {
    "TraumaStation": ["Case", "Supplies", "Legs", "Lamp", "Glow", "Plus"],
    "MedPack": ["Bag", "Plus"],
    "Tripwire": ["Body", "Legs", "Spool", "Glow"],
    "Flare": ["Stick", "Cap", "Glow"],
    "AmmoCrate": ["Crate", "Lid", "Latches", "Rounds"],
    "SandbagWall": ["Bags", "Post_L", "Post_R"],
    "Beacon": ["Base", "Battery", "Mast", "Lamp", "Glow", "Antenna", "Cable"],
    "SupplyCache": ["Crate", "Lid", "Straps", "Goods", "Lamp", "Glow"],
    "RadioSet": ["Crate", "Body", "Dial", "Glow", "Handset", "Antenna"],
    "JournalNote": ["Board", "Paper", "Clip"],
    "Pustule": ["Stalk", "Sac", "Glow"],
}

props.BUILDERS.update(GADGET_BUILDERS)
props.PROP_PARTS.update(GADGET_PARTS)
_unused = (tube, about)
