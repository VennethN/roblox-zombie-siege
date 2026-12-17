"""Grounded weapons, melee weapons and throwables from docs/ASSETS.md, registered into props.BUILDERS.

Weapon frame (docs/ASSET_CONTRACT.md): `Grip` at the origin (the centre of the right hand), forward along
+Y (`Fwd`), up along +Z (`Up`), the weapon's right along +X. Points are written (s, f, u) = (x, y, z).

Every part has one material. Its custom properties `zs_key` (a material key of docs/ASSETS.md) and `zs_rgb`
(sRGB 0-255) are what export_assets.py writes to src/shared/Generated/ModelStyles.luau, so the game can
colour the untextured meshes. Moving parts (Magazine, Slide, Bolt, Pump, Cover) have their origin at their
own centre. kits_grounded.py and gadgets_grounded.py reuse the helpers here.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import props
from props import bm_box, bm_cylinder, bm_prism, bm_sphere  # noqa: F401
from rig import get_material

# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

# docs/ASSETS.md material keys -> Roblox Enum.Material names. The places use the 2022 material set, where
# SmoothPlastic reads as a toy, so nothing maps to it: polymer is Plastic (matte, fine grain), paint is
# painted metal (most painted parts are steel), flesh is Leather.
ROBLOX_MATERIAL = {
    "gunmetal": "Metal", "steel": "Metal", "blued": "Metal",
    "polymer": "Plastic", "rubber": "Rubber",
    "wood": "Wood",
    "canvas": "Fabric", "cloth": "Fabric", "webbing": "Fabric",
    "leather": "Leather",
    "paint": "Metal", "plate": "Plastic",
    "concrete": "Concrete", "sandbag": "Fabric",
    "glass": "Glass", "lens": "Glass",
    "glow": "Neon",
    "organic": "Leather",
}

# Finishes whose Roblox material isn't their key's (finish name -> Enum.Material name).
FINISH_MATERIAL = {
    # painted, but not painted metal
    "med_white": "Plastic", "br_shells": "Plastic", "vg_helmet": "Plastic", "paint_flare": "Plastic",
    "paper": "Plaster",
    # rust
    "mt_rust": "CorrodedMetal",
    # the infected: bone and crust, roots, fungal shelves, frozen plates
    "rp_bone": "Limestone", "hw_jaw": "Limestone", "hw_skull": "Limestone", "bd_ridge": "Limestone",
    "br_plate": "Limestone", "br_callus": "Limestone", "mt_barnacle": "Limestone",
    "bm_root": "Wood", "bm_shelf": "Slate", "wd_plate": "Slate",
}


def roblox_material(key, finish=None):
    """Roblox Enum.Material name for a part with material key `key` and finish name `finish`."""
    return FINISH_MATERIAL.get(finish) or ROBLOX_MATERIAL[key]

# finish name: (material key, sRGB colour, roughness, metallic)
FINISHES = {
    # metals
    "blued": ("blued", (0.155, 0.165, 0.185), 0.32, 0.85),
    "gunmetal": ("gunmetal", (0.20, 0.205, 0.215), 0.45, 0.75),
    "anodized": ("gunmetal", (0.13, 0.135, 0.14), 0.5, 0.6),
    "black_steel": ("gunmetal", (0.10, 0.105, 0.11), 0.48, 0.7),
    "steel": ("steel", (0.60, 0.61, 0.62), 0.28, 0.95),
    "worn_steel": ("steel", (0.42, 0.43, 0.44), 0.4, 0.9),
    "brass": ("steel", (0.70, 0.54, 0.26), 0.3, 0.9),
    "pipe": ("steel", (0.46, 0.47, 0.48), 0.45, 0.85),
    # polymers and rubber
    "polymer": ("polymer", (0.085, 0.09, 0.095), 0.62, 0.0),
    "polymer_grey": ("polymer", (0.16, 0.165, 0.17), 0.6, 0.0),
    "polymer_fde": ("polymer", (0.52, 0.44, 0.32), 0.62, 0.0),
    "polymer_od": ("polymer", (0.29, 0.32, 0.22), 0.62, 0.0),
    "rubber": ("rubber", (0.055, 0.055, 0.06), 0.9, 0.0),
    # wood and leather
    "wood_walnut": ("wood", (0.36, 0.21, 0.11), 0.55, 0.0),
    "wood_ak": ("wood", (0.46, 0.24, 0.11), 0.5, 0.0),
    "wood_hickory": ("wood", (0.58, 0.43, 0.27), 0.6, 0.0),
    "wood_dark": ("wood", (0.24, 0.16, 0.10), 0.65, 0.0),
    "leather": ("leather", (0.30, 0.19, 0.11), 0.7, 0.0),
    # paint
    "paint_red": ("paint", (0.56, 0.10, 0.07), 0.45, 0.0),
    "paint_od": ("paint", (0.31, 0.34, 0.22), 0.6, 0.0),
    "paint_grey": ("paint", (0.24, 0.26, 0.27), 0.55, 0.0),
    "paint_flare": ("paint", (0.70, 0.16, 0.08), 0.6, 0.0),
    "paper": ("paint", (0.86, 0.84, 0.78), 0.8, 0.0),
    # cloth
    "tape": ("cloth", (0.56, 0.57, 0.58), 0.55, 0.0),
    "fuse": ("cloth", (0.22, 0.19, 0.15), 0.9, 0.0),
    "rag": ("cloth", (0.60, 0.53, 0.40), 0.95, 0.0),
    # glass, lenses and lights
    "glass": ("glass", (0.80, 0.86, 0.88), 0.05, 0.0),
    "bottle": ("glass", (0.42, 0.56, 0.32), 0.08, 0.0),
    "lens": ("lens", (0.20, 0.30, 0.36), 0.05, 0.0),
    "glow_red": ("glow", (1.0, 0.16, 0.10), 0.4, 0.0),
    "glow_green": ("glow", (0.40, 0.95, 0.48), 0.4, 0.0),
    "glow_warm": ("glow", (1.0, 0.82, 0.52), 0.4, 0.0),
    "glow_flare": ("glow", (1.0, 0.36, 0.16), 0.4, 0.0),
    "glow_sick": ("glow", (0.80, 0.95, 0.55), 0.4, 0.0),
    "marker": ("paint", (1.0, 0.0, 1.0), 0.5, 0.0),
}


def add_finish(name, key, rgb, rough=0.6, metal=0.0):
    """Register a finish (kits and gadgets add their own colours)."""
    if key not in ROBLOX_MATERIAL:
        raise ValueError("unknown material key %s" % key)
    FINISHES[name] = (key, rgb, rough, metal)


def gmat(name):
    key, rgb, rough, metal = FINISHES[name]
    glow = key == "glow"
    m = get_material("gr_" + name, rgb, roughness=rough, metallic=metal, emission=rgb if glow else None)
    m["zs_key"] = key
    m["zs_rgb"] = [int(round(c * 255)) for c in rgb]
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    if glow:
        bsdf.inputs["Emission Strength"].default_value = 3.0
    if key in ("glass", "lens"):
        bsdf.inputs["Transmission Weight"].default_value = 0.92 if key == "glass" else 0.6
        bsdf.inputs["IOR"].default_value = 1.45
    return m


# ---------------------------------------------------------------------------
# bmesh helpers (weapon frame: s = +X, f = +Y, u = +Z)
# ---------------------------------------------------------------------------

def _new(bm, before):
    return [v for v in bm.verts if v not in before]


def chamfer(bm, verts, offset, segments=1):
    # Sorted by index: a set's order follows memory addresses, which would change the bevel's output order
    # (and so the FBX) from one build to the next.
    bm.edges.index_update()
    edges = sorted({e for v in verts for e in v.link_edges}, key=lambda e: e.index)
    if offset > 0 and edges:
        bmesh.ops.bevel(bm, geom=edges, offset=offset, segments=segments, affect="EDGES",
                        clamp_overlap=True, profile=0.5)


def xform(bm, verts, matrix):
    bmesh.ops.transform(bm, matrix=matrix, verts=verts)


def about(pivot, rot):
    """4x4 rotation `rot` (3x3 or 4x4) about a pivot point."""
    p = Vector(pivot)
    return Matrix.Translation(p) @ rot.to_4x4() @ Matrix.Translation(-p)


def rx(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def ry(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def box(bm, c, size, bev=0.0, rot=None, seg=1, pivot=None):
    """Box centred at c (size along x, y, z), chamfered by bev; rot (4x4) about pivot (default c)."""
    before = set(bm.verts)
    bm_box(bm, Vector(c), size)
    new = _new(bm, before)
    chamfer(bm, new, bev, seg)
    if rot is not None:
        new = _new(bm, before)
        xform(bm, new, about(c if pivot is None else pivot, rot))


def extrude(bm, pts, axis, t0, t1, bev=0.0, seg=1, rot=None, pivot=(0, 0, 0)):
    """Prism from a 2D outline. axis "X": pts are (f, u) extruded along s; "Y": (s, u) along f;
    "Z": (s, f) along u."""
    before = set(bm.verts)

    def to3(p, t):
        if axis == "X":
            return Vector((t, p[0], p[1]))
        if axis == "Y":
            return Vector((p[0], t, p[1]))
        return Vector((p[0], p[1], t))

    v0 = [bm.verts.new(to3(p, t0)) for p in pts]
    v1 = [bm.verts.new(to3(p, t1)) for p in pts]
    n = len(pts)
    bm.faces.new(list(reversed(v0)))
    bm.faces.new(v1)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((v0[i], v0[j], v1[j], v1[i]))
    new = _new(bm, before)
    chamfer(bm, new, bev, seg)
    if rot is not None:
        xform(bm, _new(bm, before), about(pivot, rot))


def side(bm, pts, s0, s1, bev=0.0, seg=1, rot=None, pivot=(0, 0, 0)):
    """Side profile [(f, u)] extruded across s0..s1."""
    extrude(bm, pts, "X", s0, s1, bev, seg, rot, pivot)


def cyl(bm, p0, p1, r, seg=12, r2=None, bev=0.0):
    before = set(bm.verts)
    bm_cylinder(bm, p0, p1, r, segments=seg, radius2=r2)
    if bev > 0:
        new = _new(bm, before)
        caps = [e for v in new for e in v.link_edges if len(e.link_faces) == 2 and
                any(len(f.verts) > 4 for f in e.link_faces)]
        if caps:
            bm.edges.index_update()
            caps = sorted(set(caps), key=lambda e: e.index)
            bmesh.ops.bevel(bm, geom=caps, offset=bev, segments=1, affect="EDGES", clamp_overlap=True)


def tube(bm, f0, f1, r, s=0.0, u=0.0, seg=12, r2=None, bev=0.0):
    """Cylinder along the forward axis at (s, u)."""
    cyl(bm, (s, f0, u), (s, f1, u), r, seg, r2, bev)


def lathe(bm, prof, seg=16, center=(0, 0, 0), axis="Y", squash=(1.0, 1.0), phase=0.0, power=1.0):
    """Surface of revolution. prof: [(t, r)] along the axis (t increasing). An end with r = 0 closes in a
    point; otherwise it gets a flat cap. squash scales the two cross axes (an oval section); power < 1
    squares the section off (a superellipse, for helmets over blocky heads)."""
    c = Vector(center)
    rings = []
    for t, r in prof:
        ring = []
        for i in range(seg if r > 1e-6 else 1):
            a = phase + 2 * math.pi * i / seg
            ca, sa = math.cos(a), math.sin(a)
            if power != 1.0:
                ca, sa = math.copysign(abs(ca) ** power, ca), math.copysign(abs(sa) ** power, sa)
            x, y = r * ca * squash[0], r * sa * squash[1]
            if axis == "Y":
                p = Vector((x, t, y))
            elif axis == "Z":
                p = Vector((x, y, t))
            else:
                p = Vector((t, x, y))
            ring.append(bm.verts.new(c + p))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for i in range(seg):
                bm.faces.new((a[0], b[(i + 1) % seg], b[i]))
        elif len(b) == 1:
            for i in range(seg):
                bm.faces.new((a[i], a[(i + 1) % seg], b[0]))
        else:
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])


def torus(bm, center, R, r, seg=16, rseg=6, axis="Y", arc=360.0):
    """Ring of tube radius r around `axis` through center (arc < 360 leaves an open, capped arc)."""
    c = Vector(center)
    full = arc >= 359.9
    n = seg if full else seg + 1
    rings = []
    for i in range(n):
        a = math.radians(arc) * i / seg
        ring = []
        for k in range(rseg):
            b = 2 * math.pi * k / rseg
            rr = R + r * math.cos(b)
            z = r * math.sin(b)
            x, y = rr * math.cos(a), rr * math.sin(a)
            if axis == "Y":
                p = Vector((x, z, y))
            elif axis == "Z":
                p = Vector((x, y, z))
            else:
                p = Vector((z, x, y))
            ring.append(bm.verts.new(c + p))
        rings.append(ring)
    pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if full else [])
    for ra, rb in pairs:
        for k in range(rseg):
            j = (k + 1) % rseg
            bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
    if not full:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def band(bm, pts, width, s0, s1, bev=0.0):
    """A strip of the given width following a polyline [(f, u)] in the side plane, extruded across s."""
    left, right = [], []
    n = len(pts)
    for i, p in enumerate(pts):
        p = Vector(p)
        a = Vector(pts[max(i - 1, 0)])
        b = Vector(pts[min(i + 1, n - 1)])
        d = (b - a).normalized()
        nrm = Vector((-d.y, d.x))
        left.append(p + nrm * width / 2)
        right.append(p - nrm * width / 2)
    outline = [tuple(v) for v in left] + [tuple(v) for v in reversed(right)]
    side(bm, outline, s0, s1, bev)


def arc_pts(center, radius, a0, a1, n):
    cx, cy = center
    return [(cx + radius * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + radius * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def rail(bm, f0, f1, u, width=0.1, s=0.0, pitch=0.056, axis="top"):
    """Picatinny-style rail along f: base strip plus cross teeth. axis 'top' faces +u, 'left'/'right'
    face -s/+s, 'bottom' faces -u (base at u, teeth outward)."""
    h, th = 0.022, 0.018
    n = max(1, int((f1 - f0) / pitch))
    if axis in ("top", "bottom"):
        sg = 1 if axis == "top" else -1
        box(bm, (s, (f0 + f1) / 2, u + sg * h / 2), (width * 0.8, f1 - f0, h), 0.004)
        for i in range(n):
            f = f0 + pitch * (i + 0.5)
            box(bm, (s, f, u + sg * (h + th / 2)), (width, pitch * 0.55, th))
    else:
        sg = 1 if axis == "right" else -1
        box(bm, (s + sg * h / 2, (f0 + f1) / 2, u), (h, f1 - f0, width * 0.8), 0.004)
        for i in range(n):
            f = f0 + pitch * (i + 0.5)
            box(bm, (s + sg * (h + th / 2), f, u), (th, pitch * 0.55, width))


def curved_mag(bm, top_f, top_u, length, depth, s0, s1, tilt=8.0, curve=0.0, segs=8, bev=0.01, taper=0.0):
    """Magazine body: its centre line starts at (top_f, top_u) and runs down `length`, leaning forward by
    `tilt` degrees at the top and bending forward by a further `curve` degrees towards the bottom.
    depth is the front-back size, taper shrinks it towards the bottom."""
    centre = []
    f, u = top_f, top_u
    step = length / segs
    for i in range(segs + 1):
        t = i / segs
        a = math.radians(tilt + curve * t)
        centre.append((f, u, a, depth * (1 - taper * t)))
        f += math.sin(a) * step
        u -= math.cos(a) * step
    front = [(f + math.cos(a) * d / 2, u + math.sin(a) * d / 2) for f, u, a, d in centre]
    back = [(f - math.cos(a) * d / 2, u - math.sin(a) * d / 2) for f, u, a, d in centre]
    side(bm, front + list(reversed(back)), s0, s1, bev)
    return centre


def sphere(bm, c, r, scale=(1, 1, 1), subdiv=2):
    bm_sphere(bm, Vector(c), r, scale, subdiv)


# ---------------------------------------------------------------------------
# Objects
# ---------------------------------------------------------------------------

SMOOTH_ANGLE = math.radians(36)


def gpart(name, build, finish, col, center=False, smooth=True):
    """One mesh object with one grounded material. center=True puts the origin at the mesh's centre."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    build(bm)
    # n-gons (prism caps) stay n-gons: the FBX importer triangulates them, as for the older models, and
    # BMesh's beauty triangulation isn't stable between builds.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    offset = Vector((0, 0, 0))
    if center and bm.verts:
        lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
        hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
        offset = (lo + hi) / 2
        bmesh.ops.translate(bm, vec=-offset, verts=bm.verts)
    # Canonical order (BMesh operators order their output by internal pointers, which differ between
    # builds): vertices sorted by position, each face starting at its lowest vertex, faces sorted. The FBX
    # is then the same every build, so unchanged models keep their hash and aren't uploaded again.
    bm.normal_update()
    order = sorted(bm.verts, key=lambda v: (v.co.x, v.co.y, v.co.z, v.normal.x, v.normal.y, v.normal.z))
    new_index = {v: i for i, v in enumerate(order)}
    faces = []
    for f in bm.faces:
        idx = [new_index[v] for v in f.verts]
        k = idx.index(min(idx))
        faces.append(idx[k:] + idx[:k])
    faces.sort()
    mesh.from_pydata([tuple(v.co) for v in order], [], faces)
    mesh.update()
    bm.free()
    if smooth:
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=SMOOTH_ANGLE)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = offset
    obj.data.materials.append(gmat(finish))
    col.objects.link(obj)
    return obj


def marker(prop, name, pos, col):
    return gpart("%s__%s" % (prop, name), lambda bm: bm_box(bm, Vector(pos), (0.12, 0.12, 0.12)), "marker", col,
                 smooth=False)


def markers(prop, col, points=()):
    """Grip, Fwd, Up (1 stud apart) plus named point markers."""
    out = [marker(prop, "Grip", (0, 0, 0), col), marker(prop, "Fwd", (0, 1, 0), col), marker(prop, "Up", (0, 0, 1), col)]
    for name, pos in points:
        out.append(marker(prop, name, pos, col))
    return out


def tri_count(objs):
    n = 0
    for o in objs:
        if o.type == "MESH":
            n += sum(len(p.vertices) - 2 for p in o.data.polygons)
    return n


# Gun data the checks and the IK tools read: marker points (s, f, u) per weapon.
GUN_POINTS = {}


def gun(prop, col, parts, points):
    GUN_POINTS[prop] = dict(points)
    return parts + markers(prop, col, points)


# ---------------------------------------------------------------------------
# P9: 9 mm service pistol (polymer frame, steel slide), 0.9 long
# ---------------------------------------------------------------------------

P9_BORE = 0.30
P9_SIGHT_U = 0.445


def build_p9(col):
    p = "P9"
    bore = P9_BORE
    grip_rot = rx(-20)

    def slide(bm):
        # Left half full height, right half with the ejection port cut down into it.
        top, bot = 0.395, 0.24
        left = [(-0.30, bot), (-0.30, top - 0.012), (-0.288, top), (0.50, top), (0.555, top - 0.04), (0.555, bot)]
        right = [(-0.30, bot), (-0.30, top - 0.012), (-0.288, top), (0.015, top), (0.015, 0.33), (0.215, 0.33),
                 (0.215, top), (0.50, top), (0.555, top - 0.04), (0.555, bot)]
        side(bm, left, -0.062, 0.0, 0.008)
        side(bm, right, 0.0, 0.062, 0.008)
        for i in range(7):                                         # rear serrations, both sides
            f = -0.275 + i * 0.019
            for s in (-0.063, 0.063):
                box(bm, (s, f, 0.315), (0.008, 0.008, 0.1))
        for i in range(4):                                         # front serrations
            f = 0.40 + i * 0.022
            for s in (-0.063, 0.063):
                box(bm, (s, f, 0.322), (0.008, 0.009, 0.08))

    def frame(bm):
        # dust cover and rail
        box(bm, (0, 0.27, 0.205), (0.112, 0.56, 0.075), 0.012)
        for i in range(3):
            box(bm, (0, 0.36 + i * 0.05, 0.163), (0.1, 0.024, 0.014), 0.003)
        # frame rails under the slide, behind the trigger guard
        box(bm, (0, -0.10, 0.215), (0.11, 0.38, 0.06), 0.01)
        # grip, tilted 20 degrees (bottom towards the shooter), with a beavertail at the top
        grip = [(-0.112, -0.245), (0.092, -0.245), (0.102, -0.17), (0.088, -0.09), (0.102, -0.01), (0.088, 0.07),
                (0.102, 0.15), (0.11, 0.23), (-0.07, 0.23), (-0.15, 0.25), (-0.15, 0.21), (-0.118, 0.15),
                (-0.122, -0.08)]
        side(bm, grip, -0.068, 0.068, 0.02, rot=grip_rot)
        # stippling panels (raised) on both sides
        for s in (-0.07, 0.07):
            box(bm, (s, -0.005, -0.03), (0.006, 0.14, 0.2), 0.002, rot=grip_rot, pivot=(0, 0, 0))
        # trigger guard
        guard = [(0.065, 0.165), (0.07, 0.11), (0.09, 0.075), (0.16, 0.065), (0.25, 0.07), (0.285, 0.09),
                 (0.29, 0.135), (0.29, 0.17)]
        band(bm, guard, 0.03, -0.03, 0.03, 0.006)
        # trigger
        band(bm, [(0.165, 0.17), (0.16, 0.135), (0.15, 0.105), (0.13, 0.085)], 0.022, -0.012, 0.012)
        # slide stop and takedown lever, left side
        box(bm, (-0.062, 0.12, 0.248), (0.014, 0.12, 0.022), 0.004)
        box(bm, (-0.06, 0.26, 0.225), (0.012, 0.035, 0.03), 0.004)

    def barrel(bm):
        tube(bm, 0.50, 0.565, 0.034, u=bore, seg=12)                    # muzzle, proud of the slide
        tube(bm, 0.553, 0.566, 0.042, u=bore - 0.0, seg=12, r2=0.036)  # crown
        box(bm, (0, 0.115, 0.36), (0.075, 0.2, 0.06), 0.008)         # chamber hood in the port
        tube(bm, 0.40, 0.556, 0.018, u=0.215, seg=8)                  # recoil spring guide

    def magazine(bm):
        def body(b):
            side(b, [(-0.088, -0.2), (0.068, -0.2), (0.078, 0.17), (-0.078, 0.17)], -0.055, 0.055, 0.006)
            side(b, [(-0.108, -0.275), (0.094, -0.275), (0.102, -0.245), (0.094, -0.2), (-0.102, -0.2),
                     (-0.114, -0.245)], -0.066, 0.066, 0.014)           # base plate
        before = set(bm.verts)
        body(bm)
        xform(bm, _new(bm, before), grip_rot)

    def sights(bm):
        # rear: two blades with a U notch, on a dovetail base
        box(bm, (0, -0.22, 0.405), (0.11, 0.045, 0.02), 0.004)
        for s in (-0.033, 0.033):
            box(bm, (s, -0.22, 0.425), (0.042, 0.04, 0.04), 0.005)
        # front post
        box(bm, (0, 0.505, 0.418), (0.026, 0.03, 0.054), 0.005)

    parts = [
        gpart(p + "__Frame", frame, "polymer_grey", col),
        gpart(p + "__Slide", slide, "black_steel", col, center=True),
        gpart(p + "__Barrel", barrel, "worn_steel", col),
        gpart(p + "__Magazine", magazine, "black_steel", col, center=True),
        gpart(p + "__Sights", sights, "black_steel", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 0.566, bore)),
        ("Sight", (0, -0.22, P9_SIGHT_U)),
        ("Support", (-0.13, -0.02, -0.06)),
        ("Eject", (0.07, 0.115, 0.36)),
    ])


# ---------------------------------------------------------------------------
# Vesper: compact 9 mm SMG with a folding stock, 2.2 long
# ---------------------------------------------------------------------------

def build_vesper(col):
    p = "Vesper"
    bore = 0.32
    sight_u = 0.625
    grip_rot = rx(-16)

    def receiver(bm):
        # upper receiver
        side(bm, [(-0.30, 0.25), (-0.30, 0.44), (-0.27, 0.465), (0.70, 0.465), (0.74, 0.44), (0.74, 0.25)],
             -0.08, 0.08, 0.02)
        # lower (trigger housing and mag well)
        side(bm, [(-0.18, 0.25), (-0.16, 0.13), (0.27, 0.13), (0.29, 0.20), (0.53, 0.20), (0.55, 0.25)],
             -0.072, 0.072, 0.012)
        side(bm, [(0.27, 0.20), (0.27, 0.05), (0.31, 0.02), (0.53, 0.02), (0.55, 0.06), (0.55, 0.20)],
             -0.062, 0.062, 0.012)                                 # mag well
        # trigger guard and trigger
        band(bm, [(0.0, 0.13), (0.0, 0.06), (0.04, 0.03), (0.2, 0.03), (0.245, 0.06), (0.25, 0.13)], 0.03,
             -0.028, 0.028, 0.005)
        band(bm, [(0.1, 0.13), (0.095, 0.09), (0.08, 0.065)], 0.022, -0.012, 0.012)
        # top rail
        rail(bm, -0.24, 0.66, 0.465, width=0.085)
        # rear cap and sling loop
        box(bm, (0, -0.31, 0.36), (0.13, 0.03, 0.2), 0.012)
        # ejection port frame and the charging slot on the left
        box(bm, (0.081, 0.40, 0.37), (0.006, 0.2, 0.08), 0.002)
        box(bm, (-0.081, 0.45, 0.405), (0.006, 0.42, 0.022), 0.002)
        # selector, right and left
        for s in (-0.083, 0.083):
            cyl(bm, (s, 0.02, 0.30), (s * 1.12, 0.02, 0.30), 0.03, 10)
            box(bm, (s * 1.16, 0.045, 0.30), (0.012, 0.07, 0.022), 0.004)
        # mag release
        box(bm, (0, 0.57, 0.10), (0.05, 0.03, 0.05), 0.008)

    def handguard(bm):
        side(bm, [(0.72, 0.21), (0.72, 0.445), (1.24, 0.445), (1.30, 0.42), (1.30, 0.23), (1.26, 0.21)],
             -0.078, 0.078, 0.022)
        # vent slots: raised ribs between them
        for f in (0.82, 0.92, 1.02, 1.12):
            for s in (-0.08, 0.08):
                box(bm, (s, f, 0.33), (0.008, 0.06, 0.12))
        rail(bm, 0.76, 1.24, 0.445, width=0.085)
        rail(bm, 0.80, 1.16, 0.21, width=0.07, axis="bottom")
        # handstop at the front
        side(bm, [(1.17, 0.18), (1.17, 0.21), (1.23, 0.21), (1.23, 0.12), (1.21, 0.1)], -0.04, 0.04, 0.012)

    def barrel(bm):
        tube(bm, 1.28, 1.42, 0.042, u=bore, seg=12)
        tube(bm, 1.40, 1.50, 0.052, u=bore, seg=12, bev=0.008)       # thread protector / compensator
        tube(bm, 1.495, 1.502, 0.03, u=bore, seg=12)

    def stock(bm):
        # folding skeleton stock, extended: hinge block, two struts, butt plate
        box(bm, (0, -0.335, 0.36), (0.12, 0.05, 0.16), 0.012)
        for u in (0.44, 0.26):
            cyl(bm, (0, -0.34, u), (0, -0.66, u + (0.02 if u > 0.3 else -0.05)), 0.022, 8)
        side(bm, [(-0.66, 0.12), (-0.66, 0.50), (-0.63, 0.53), (-0.60, 0.50), (-0.60, 0.16), (-0.63, 0.12)],
             -0.06, 0.06, 0.012)
        box(bm, (0, -0.697, 0.32), (0.13, 0.06, 0.46), 0.02)          # rubber butt pad
        cyl(bm, (0, -0.61, 0.38), (0, -0.40, 0.38), 0.014, 6)          # cross strut

    def grip(bm):
        g = [(-0.11, -0.27), (0.08, -0.27), (0.09, -0.20), (0.075, -0.12), (0.09, -0.04), (0.075, 0.04),
             (0.09, 0.13), (0.09, 0.14), (-0.09, 0.14), (-0.12, -0.08)]
        side(bm, g, -0.062, 0.062, 0.02, rot=grip_rot)

    def magazine(bm):
        c = curved_mag(bm, 0.41, 0.20, 0.78, 0.15, -0.042, 0.042, tilt=4, curve=14, segs=8, bev=0.01)
        f, u, a, _ = c[-1]
        # base plate
        box(bm, (0, f + 0.005, u - 0.015), (0.095, 0.185, 0.04), 0.012, rot=rx(14 + 4), pivot=(0, f, u))
        # ribs along the sides
        for k in (0.35, 0.6):
            i = int(k * (len(c) - 1))
            f2, u2, a2, _ = c[i]
            for s in (-0.044, 0.044):
                box(bm, (s, f2, u2), (0.006, 0.12, 0.012), 0.002, rot=rx(math.degrees(a2)), pivot=(s, f2, u2))

    def bolt(bm):
        # charging handle on the left side, folded forward
        box(bm, (-0.105, 0.62, 0.405), (0.05, 0.04, 0.03), 0.008)
        cyl(bm, (-0.125, 0.62, 0.405), (-0.17, 0.66, 0.405), 0.016, 8)
        box(bm, (-0.175, 0.67, 0.405), (0.03, 0.05, 0.035), 0.01)

    def sights(bm):
        # rear ring aperture on a base
        box(bm, (0, -0.17, 0.51), (0.08, 0.07, 0.05), 0.01)
        box(bm, (0, -0.17, 0.545), (0.035, 0.05, 0.03), 0.006)
        torus(bm, (0, -0.17, sight_u), 0.045, 0.014, seg=12, rseg=4, axis="Y")
        # front: hooded post on a base
        box(bm, (0, 1.165, 0.505), (0.075, 0.07, 0.04), 0.01)
        box(bm, (0, 1.165, 0.555), (0.022, 0.03, 0.14), 0.005)
        torus(bm, (0, 1.165, sight_u - 0.005), 0.05, 0.012, seg=10, rseg=4, axis="Y", arc=180)
        for s in (-0.05, 0.05):
            box(bm, (s, 1.165, 0.56), (0.024, 0.03, 0.09), 0.006)
        box(bm, (0, 1.165, sight_u - 0.03), (0.016, 0.02, 0.06), 0.004)   # the post, tip at sight_u

    parts = [
        gpart(p + "__Receiver", receiver, "anodized", col),
        gpart(p + "__Handguard", handguard, "polymer", col),
        gpart(p + "__Barrel", barrel, "black_steel", col),
        gpart(p + "__Stock", stock, "polymer_grey", col),
        gpart(p + "__PistolGrip", grip, "polymer", col),
        gpart(p + "__Magazine", magazine, "polymer", col, center=True),
        gpart(p + "__Bolt", bolt, "worn_steel", col, center=True),
        gpart(p + "__Sights", sights, "black_steel", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 1.502, bore)),
        ("Sight", (0, -0.17, sight_u)),
        ("Support", (0, 1.05, 0.10)),
        ("Eject", (0.085, 0.40, 0.37)),
    ])


# ---------------------------------------------------------------------------
# R7: 7.62 mm rifle with wooden furniture (curved magazine, gas tube, iron sights), 3.4 long
# ---------------------------------------------------------------------------

R7_SIGHT_U = 0.53


def build_r7(col):
    p = "R7"
    bore = 0.30
    su = R7_SIGHT_U
    grip_rot = rx(-18)

    def receiver(bm):
        # stamped receiver body
        side(bm, [(-0.25, 0.16), (-0.25, 0.40), (0.86, 0.40), (0.86, 0.18), (0.62, 0.15), (0.22, 0.15),
                  (0.0, 0.13), (-0.14, 0.13)], -0.085, 0.085, 0.012)
        # dust cover with its rounded top and the ribs at the back
        side(bm, [(-0.22, 0.40), (-0.24, 0.43), (-0.21, 0.462), (0.72, 0.47), (0.76, 0.44), (0.76, 0.40)],
             -0.08, 0.08, 0.035, seg=2)
        for f in (-0.12, -0.07, -0.02):
            box(bm, (0, f, 0.468), (0.12, 0.018, 0.012), 0.004)
        # trunnion block at the front and the rear sight base
        box(bm, (0, 0.83, 0.31), (0.16, 0.12, 0.24), 0.015)
        side(bm, [(0.76, 0.40), (0.76, 0.44), (0.80, 0.475), (1.02, 0.475), (1.02, 0.40)], -0.06, 0.06, 0.012)
        # rivets
        for f, u in ((0.05, 0.2), (0.75, 0.22), (0.75, 0.33), (-0.18, 0.2), (0.35, 0.18)):
            for s in (-0.088, 0.088):
                cyl(bm, (s, f, u), (s * 1.08, f, u), 0.012, 6)
        # selector lever on the right side
        side(bm, [(0.08, 0.385), (0.68, 0.385), (0.70, 0.37), (0.66, 0.35), (0.12, 0.355), (0.08, 0.32),
                  (0.04, 0.32), (0.04, 0.38)], 0.088, 0.1, 0.004)
        # mag well lip and catch
        box(bm, (0, 0.27, 0.15), (0.14, 0.05, 0.04), 0.008)
        box(bm, (0, 0.22, 0.10), (0.06, 0.04, 0.07), 0.01)
        # trigger guard and trigger
        band(bm, [(0.0, 0.14), (-0.01, 0.06), (0.02, 0.02), (0.18, 0.015), (0.215, 0.05), (0.215, 0.14)], 0.03,
             -0.022, 0.022, 0.005)
        band(bm, [(0.08, 0.14), (0.075, 0.09), (0.055, 0.06)], 0.022, -0.012, 0.012)
        # stock tang
        box(bm, (0, -0.27, 0.30), (0.12, 0.06, 0.18), 0.01)

    def barrel(bm):
        tube(bm, 0.86, 2.0, 0.044, u=bore, seg=12)
        # gas block and gas tube
        side(bm, [(1.50, 0.26), (1.50, 0.465), (1.62, 0.465), (1.62, 0.26)], -0.05, 0.05, 0.012)
        tube(bm, 1.48, 1.60, 0.036, u=0.43, seg=10)
        # front sight block with its hood ears and bayonet lug
        side(bm, [(1.83, 0.25), (1.83, 0.37), (1.86, 0.43), (1.94, 0.43), (1.96, 0.37), (1.96, 0.25)],
             -0.05, 0.05, 0.012)
        for s in (-0.045, 0.045):
            side(bm, [(1.87, 0.43), (1.87, 0.56), (1.89, 0.575), (1.91, 0.56), (1.91, 0.43)], s - 0.009, s + 0.009, 0.004)
        box(bm, (0, 1.9, 0.235), (0.035, 0.1, 0.05), 0.006)
        # slant muzzle brake
        side(bm, [(2.0, 0.255), (2.0, 0.345), (2.14, 0.345), (2.16, 0.30), (2.14, 0.255)], -0.048, 0.048, 0.012)
        # cleaning rod
        cyl(bm, (0, 0.98, 0.225), (0, 1.97, 0.225), 0.011, 6)

    def handguard(bm):
        lower = [(0.92, 0.17), (0.93, 0.33), (1.47, 0.33), (1.48, 0.17), (1.40, 0.155), (1.32, 0.17), (1.22, 0.155),
                 (1.12, 0.17), (1.02, 0.155)]
        side(bm, lower, -0.088, 0.088, 0.03, seg=2)
        side(bm, [(0.98, 0.37), (1.00, 0.47), (1.46, 0.47), (1.48, 0.37)], -0.062, 0.062, 0.03, seg=2)  # upper
        box(bm, (0, 0.905, 0.25), (0.15, 0.04, 0.2), 0.01)            # retainer
        box(bm, (0, 1.495, 0.25), (0.15, 0.04, 0.2), 0.01)

    def stock(bm):
        prof = [(-0.25, 0.39), (-0.55, 0.352), (-0.9, 0.312), (-1.21, 0.282), (-1.235, 0.262), (-1.235, -0.19),
                (-1.21, -0.205), (-0.98, -0.125), (-0.7, -0.03), (-0.45, 0.08), (-0.25, 0.16)]
        side(bm, prof, -0.062, 0.062, 0.035, seg=2)
        side(bm, [(-1.235, 0.27), (-1.235, -0.22), (-1.255, -0.22), (-1.255, 0.27)], -0.065, 0.065, 0.012)  # butt plate

    def grip(bm):
        g = [(-0.11, -0.29), (0.07, -0.29), (0.085, -0.23), (0.07, 0.0), (0.075, 0.13), (-0.08, 0.13), (-0.12, -0.24)]
        side(bm, g, -0.055, 0.055, 0.025, seg=2, rot=grip_rot)

    def magazine(bm):
        c = curved_mag(bm, 0.375, 0.15, 0.82, 0.2, -0.052, 0.052, tilt=6, curve=30, segs=10, bev=0.014)
        for i in (2, 4, 6, 8):                                     # stiffening ribs
            f, u, a, _ = c[i]
            for s in (-0.054, 0.054):
                box(bm, (s, f, u), (0.008, 0.17, 0.016), 0.003, rot=rx(math.degrees(a)), pivot=(s, f, u))
        f, u, a, _ = c[-1]
        box(bm, (0, f, u - 0.01), (0.12, 0.215, 0.035), 0.01, rot=rx(math.degrees(a)), pivot=(0, f, u))
        box(bm, (0, 0.37, 0.145), (0.11, 0.21, 0.03), 0.008)           # lug at the top

    def bolt(bm):
        box(bm, (0.10, 0.66, 0.37), (0.04, 0.07, 0.04), 0.008)
        cyl(bm, (0.11, 0.69, 0.37), (0.19, 0.70, 0.37), 0.017, 8)
        sphere(bm, (0.2, 0.70, 0.37), 0.032, (1, 1.1, 1), 1)

    def sights(bm):
        # tangent leaf with the notch at its rear end, sight line at su
        side(bm, [(0.82, 0.475), (0.82, su - 0.004), (0.84, su - 0.004), (0.84, su - 0.012), (1.0, 0.49), (1.0, 0.475)],
             -0.022, 0.022, 0.003)
        for s in (-0.022, 0.022):
            box(bm, (s, 0.83, su - 0.012), (0.018, 0.03, 0.024), 0.003)
        box(bm, (0, 0.93, 0.49), (0.06, 0.04, 0.03), 0.006)           # slider
        box(bm, (0, 1.90, su - 0.05), (0.018, 0.02, 0.1), 0.004)      # front post, tip at su

    parts = [
        gpart(p + "__Receiver", receiver, "blued", col),
        gpart(p + "__Barrel", barrel, "black_steel", col),
        gpart(p + "__Stock", stock, "wood_ak", col),
        gpart(p + "__PistolGrip", grip, "wood_ak", col),
        gpart(p + "__Handguard", handguard, "wood_ak", col),
        gpart(p + "__Magazine", magazine, "blued", col, center=True),
        gpart(p + "__Bolt", bolt, "worn_steel", col, center=True),
        gpart(p + "__Sights", sights, "black_steel", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.16, bore)),
        ("Sight", (0, 0.83, su)),
        ("Support", (0, 1.15, 0.08)),
        ("Eject", (0.09, 0.50, 0.38)),
    ])


def pipe_y(bm, f0, f1, r_out, r_in, s=0.0, u=0.0, seg=16):
    """Hollow tube along the forward axis (open to look through)."""
    rings = []
    for f, r in ((f0, r_out), (f1, r_out), (f1, r_in), (f0, r_in)):
        rings.append([bm.verts.new((s + r * math.cos(2 * math.pi * i / seg), f, u + r * math.sin(2 * math.pi * i / seg)))
                      for i in range(seg)])
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))


def disc_y(bm, f, r, s=0.0, u=0.0, seg=16, t=0.006):
    tube(bm, f - t / 2, f + t / 2, r, s, u, seg)


def taper_x(bm, verts, fn):
    """Scale the x (s) of verts by fn(vertex) (blades thinning towards the edge)."""
    for v in verts:
        v.co.x *= fn(v)


def oct_section(w, h, cut, u0):
    """Octagon (s, u) w wide, h tall with corner cuts, bottom at u0."""
    return [(-w / 2 + cut, u0), (w / 2 - cut, u0), (w / 2, u0 + cut), (w / 2, u0 + h - cut), (w / 2 - cut, u0 + h),
            (-w / 2 + cut, u0 + h), (-w / 2, u0 + h - cut), (-w / 2, u0 + cut)]


def slotted_guard(bm, f0, f1, w, h, u0, slots=4, slot_h=0.05, depth=0.016):
    """Free-float handguard: an octagonal core with side walls built round recessed slots."""
    extrude(bm, oct_section(w - 2 * depth, h, 0.03, u0), "Y", f0, f1, 0.006)
    uc = u0 + h / 2
    length = f1 - f0
    pitch = length / slots
    slot_len = pitch * 0.62
    for sg in (-1, 1):
        x = sg * (w / 2 - depth / 2)
        for top in (True, False):                                   # long strips above and below the slots
            band_h = (h - 2 * 0.03 - slot_h) / 2
            u = uc + (slot_h / 2 + band_h / 2) * (1 if top else -1)
            box(bm, (x, (f0 + f1) / 2, u), (depth, length, band_h), 0.003)
        for i in range(slots + 1):                                  # posts between the slots
            f = f0 + i * pitch
            fl = min(max(f, f0 + (pitch - slot_len) / 4), f1 - (pitch - slot_len) / 4)
            box(bm, (x, fl, uc), (depth, (pitch - slot_len) / 2 if i in (0, slots) else pitch - slot_len, slot_h + 0.004))


# ---------------------------------------------------------------------------
# C5: 5.56 mm carbine (collapsible stock, railed handguard, closed red dot), 3.1 long
# ---------------------------------------------------------------------------

C5_SIGHT_U = 0.72


def build_c5(col):
    p = "C5"
    bore = 0.32
    su = C5_SIGHT_U
    grip_rot = rx(-20)

    def receiver(bm):
        # upper receiver and its flat-top rail
        side(bm, [(-0.17, 0.27), (-0.17, 0.43), (-0.15, 0.445), (0.76, 0.445), (0.78, 0.43), (0.78, 0.27)],
             -0.072, 0.072, 0.012)
        rail(bm, -0.13, 0.76, 0.445, width=0.09)
        cyl(bm, (0.05, 0.02, 0.36), (0.12, -0.05, 0.36), 0.028, 10)          # forward assist
        sphere(bm, (0.125, -0.055, 0.36), 0.03, (1, 1, 1), 1)
        box(bm, (0.075, 0.34, 0.355), (0.008, 0.25, 0.085), 0.003)           # port cover
        box(bm, (0.085, 0.18, 0.40), (0.03, 0.06, 0.07), 0.008)              # brass deflector
        # lower receiver with the flared mag well
        side(bm, [(-0.17, 0.27), (-0.17, 0.2), (-0.1, 0.14), (0.205, 0.14), (0.205, 0.01), (0.465, 0.01),
                  (0.5, 0.05), (0.52, 0.18), (0.56, 0.27)], -0.066, 0.066, 0.012)
        side(bm, [(0.2, 0.0), (0.2, 0.04), (0.47, 0.04), (0.47, 0.0)], -0.074, 0.074, 0.01)  # well flare
        band(bm, [(0.0, 0.14), (-0.01, 0.075), (0.02, 0.045), (0.17, 0.045), (0.2, 0.08)], 0.024, -0.026, 0.026, 0.005)
        band(bm, [(0.085, 0.14), (0.08, 0.1), (0.06, 0.075)], 0.02, -0.011, 0.011)
        cyl(bm, (-0.067, 0.03, 0.215), (-0.08, 0.03, 0.215), 0.03, 10)       # selector
        box(bm, (-0.085, 0.055, 0.215), (0.012, 0.07, 0.02), 0.004)
        box(bm, (0.07, 0.19, 0.17), (0.014, 0.045, 0.045), 0.005)           # mag release
        box(bm, (-0.07, 0.16, 0.21), (0.012, 0.045, 0.075), 0.004)          # bolt catch
        for f, u in ((-0.12, 0.25), (0.48, 0.25)):                          # takedown pins
            cyl(bm, (-0.071, f, u), (0.071, f, u), 0.016, 8)

    def handguard(bm):
        slotted_guard(bm, 0.80, 1.78, 0.2, 0.2, 0.225, slots=4)
        rail(bm, 0.80, 1.78, 0.425, width=0.09)
        box(bm, (0, 0.79, 0.325), (0.21, 0.03, 0.21), 0.01)                 # barrel nut ring

    def barrel(bm):
        tube(bm, 1.76, 1.92, 0.034, u=bore, seg=12)
        tube(bm, 1.90, 2.0, 0.044, u=bore, seg=12, bev=0.006)               # flash hider
        for a in range(0, 360, 72):
            r = math.radians(a + 90)
            box(bm, (0.046 * math.cos(r), 1.965, bore + 0.046 * math.sin(r)), (0.012, 0.06, 0.012))

    def stock(bm):
        tube(bm, -0.86, -0.17, 0.05, u=bore, seg=14)                       # buffer tube
        tube(bm, -0.215, -0.17, 0.064, u=bore, seg=12, bev=0.008)          # castle nut
        prof = [(-1.11, -0.03), (-1.11, 0.40), (-1.085, 0.43), (-0.78, 0.43), (-0.64, 0.405), (-0.64, 0.24),
                (-0.80, 0.21), (-0.95, 0.10), (-1.0, -0.03)]
        side(bm, prof, -0.062, 0.062, 0.02)
        box(bm, (0, -0.735, 0.235), (0.03, 0.12, 0.03), 0.008)             # adjustment lever
        box(bm, (0, -1.125, 0.19), (0.13, 0.03, 0.44), 0.012)               # butt pad

    def grip(bm):
        g = [(-0.105, -0.25), (0.06, -0.25), (0.075, -0.19), (0.06, -0.12), (0.08, -0.06), (0.068, 0.05),
             (0.075, 0.15), (-0.085, 0.15), (-0.11, 0.0)]
        side(bm, g, -0.056, 0.056, 0.022, seg=2, rot=grip_rot)

    def magazine(bm):
        c = curved_mag(bm, 0.335, 0.13, 0.80, 0.235, -0.044, 0.044, tilt=4, curve=13, segs=8, bev=0.01)
        f, u, a, _ = c[-1]
        box(bm, (0, f, u - 0.012), (0.105, 0.25, 0.032), 0.01, rot=rx(math.degrees(a)), pivot=(0, f, u))
        for i in (2, 5):
            f2, u2, a2, _ = c[i]
            for s in (-0.046, 0.046):
                box(bm, (s, f2, u2), (0.006, 0.17, 0.014), 0.002, rot=rx(math.degrees(a2)), pivot=(s, f2, u2))

    def bolt(bm):
        box(bm, (0, -0.16, 0.42), (0.045, 0.06, 0.028), 0.006)
        box(bm, (0, -0.205, 0.42), (0.19, 0.035, 0.034), 0.01)               # T-handle
        box(bm, (-0.095, -0.19, 0.42), (0.04, 0.05, 0.03), 0.008)           # latch

    def optic(bm):
        box(bm, (0, 0.28, 0.505), (0.11, 0.2, 0.05), 0.01)                  # rail clamp
        box(bm, (0, 0.28, 0.585), (0.07, 0.16, 0.12), 0.012)                # riser
        box(bm, (0.07, 0.28, 0.5), (0.04, 0.07, 0.05), 0.01)                # clamp knob
        pipe_y(bm, 0.13, 0.43, 0.074, 0.058, u=su, seg=16)                 # housing
        tube(bm, 0.12, 0.15, 0.082, u=su, seg=16, r2=0.078)                # rear and front rims (as rings)
        for f in (0.12, 0.40):
            pipe_y(bm, f, f + 0.03, 0.082, 0.058, u=su, seg=16)
        cyl(bm, (0, 0.27, su + 0.06), (0, 0.27, su + 0.11), 0.03, 10)       # turrets
        cyl(bm, (0.06, 0.27, su), (0.11, 0.27, su), 0.03, 10)

    def lens(bm):
        disc_y(bm, 0.15, 0.06, u=su, seg=16)
        disc_y(bm, 0.41, 0.06, u=su, seg=16)

    def glow(bm):
        box(bm, (0, 0.402, su), (0.012, 0.006, 0.012))                      # the red dot (reticle)

    parts = [
        gpart(p + "__Receiver", receiver, "anodized", col),
        gpart(p + "__Barrel", barrel, "black_steel", col),
        gpart(p + "__Stock", stock, "polymer", col),
        gpart(p + "__PistolGrip", grip, "polymer", col),
        gpart(p + "__Handguard", handguard, "anodized", col),
        gpart(p + "__Magazine", magazine, "polymer_grey", col, center=True),
        gpart(p + "__Bolt", bolt, "anodized", col, center=True),
        gpart(p + "__Optic", optic, "polymer", col),
        gpart(p + "__Lens", lens, "lens", col),
        gpart(p + "__Glow", glow, "glow_red", col, smooth=False),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.0, bore)),
        ("Sight", (0, 0.15, su)),
        ("Support", (0, 1.15, 0.08)),
        ("Eject", (0.08, 0.33, 0.355)),
    ])


# ---------------------------------------------------------------------------
# Warden12: pump-action 12 gauge (wooden stock and pump, tube magazine, bead sight), 3.6 long
# ---------------------------------------------------------------------------

WARDEN_SIGHT_U = 0.395


def build_warden12(col):
    p = "Warden12"
    bore = 0.30
    tube_u = 0.205
    su = WARDEN_SIGHT_U

    def receiver(bm):
        side(bm, [(0.11, 0.14), (0.11, 0.335), (0.15, 0.365), (0.94, 0.365), (0.94, 0.13), (0.42, 0.125), (0.30, 0.12)],
             -0.075, 0.075, 0.02, seg=2)
        # ejection port: a raised frame round a dark bolt face
        for c, sz in (((0.077, 0.55, 0.345), (0.006, 0.42, 0.014)), ((0.077, 0.55, 0.255), (0.006, 0.42, 0.014)),
                      ((0.077, 0.345, 0.30), (0.006, 0.014, 0.1)), ((0.077, 0.755, 0.30), (0.006, 0.014, 0.1))):
            box(bm, c, sz, 0.002)
        box(bm, (0.072, 0.47, 0.30), (0.008, 0.18, 0.07), 0.003)             # bolt face in the port
        # matted top: two low ribs
        for s in (-0.035, 0.035):
            box(bm, (s, 0.53, 0.368), (0.012, 0.76, 0.008), 0.002)
        # trigger plate, guard and trigger
        side(bm, [(0.12, 0.13), (0.12, 0.085), (0.43, 0.085), (0.45, 0.13)], -0.055, 0.055, 0.01)
        band(bm, [(0.14, 0.09), (0.13, 0.03), (0.17, 0.0), (0.36, -0.005), (0.41, 0.03), (0.42, 0.09)], 0.03,
             -0.024, 0.024, 0.006)
        band(bm, [(0.27, 0.09), (0.265, 0.05), (0.245, 0.02)], 0.022, -0.011, 0.011)
        cyl(bm, (-0.06, 0.39, 0.11), (0.06, 0.39, 0.11), 0.018, 8)          # cross-bolt safety
        for f in (0.2, 0.75):                                                # trigger group pins
            cyl(bm, (-0.077, f, 0.17), (0.077, f, 0.17), 0.014, 6)
        # loading port lips underneath
        for s in (-0.05, 0.05):
            box(bm, (s, 0.7, 0.13), (0.02, 0.4, 0.02), 0.004)

    def barrel(bm):
        tube(bm, 0.94, 2.41, 0.04, u=bore, seg=14)
        tube(bm, 2.36, 2.41, 0.044, u=bore, seg=14, bev=0.006)
        # ventilated rib: posts and the top strip (top at u 0.378)
        box(bm, (0, 1.67, 0.372), (0.032, 1.44, 0.012), 0.003)
        for i in range(10):
            box(bm, (0, 1.0 + i * 0.15, 0.352), (0.012, 0.02, 0.03))
        # barrel ring clamped to the magazine tube
        side(bm, [(1.93, tube_u - 0.06), (1.93, bore + 0.05), (1.99, bore + 0.05), (1.99, tube_u - 0.06)], -0.05, 0.05, 0.012)

    def mag_tube(bm):
        tube(bm, 0.94, 1.98, 0.045, u=tube_u, seg=14)
        tube(bm, 1.98, 2.07, 0.05, u=tube_u, seg=14, bev=0.012)              # cap
        torus(bm, (0, 2.04, tube_u - 0.08), 0.03, 0.008, seg=10, rseg=4, axis="X")   # sling swivel

    def pump(bm):
        c = (0, 0, tube_u - 0.01)
        lathe(bm, [(0.97, 0.06), (0.985, 0.084), (1.375, 0.084), (1.39, 0.06)], seg=16, center=c, squash=(1.0, 1.06))
        for i in range(8):
            torus(bm, (0, 1.015 + i * 0.05, tube_u - 0.01), 0.083, 0.011, seg=16, rseg=4, axis="Y")
        for s in (-0.035, 0.035):                                            # action bars to the bolt
            box(bm, (s, 0.82, tube_u + 0.035), (0.01, 0.32, 0.03))

    def stock(bm):
        prof = [(0.11, 0.335), (-0.2, 0.332), (-0.6, 0.322), (-1.13, 0.306), (-1.165, 0.29), (-1.17, -0.215),
                (-1.15, -0.235), (-0.75, -0.13), (-0.38, -0.06), (-0.22, -0.1), (-0.13, -0.19), (-0.03, -0.2),
                (0.03, -0.12), (0.07, 0.02), (0.1, 0.11), (0.11, 0.13)]
        side(bm, prof, -0.068, 0.068, 0.035, seg=2)
        torus(bm, (0, -0.95, -0.17), 0.03, 0.008, seg=10, rseg=4, axis="X")    # sling swivel

    def pad(bm):
        side(bm, [(-1.165, 0.30), (-1.2, 0.295), (-1.21, -0.22), (-1.17, -0.225)], -0.07, 0.07, 0.015)

    def sights(bm):
        sphere(bm, (0, 2.37, su - 0.016), 0.016, (1, 1, 1), 1)              # bead, top at su
        sphere(bm, (0, 1.70, 0.384), 0.007, (1, 1, 1), 1)                   # mid bead

    parts = [
        gpart(p + "__Receiver", receiver, "blued", col),
        gpart(p + "__Barrel", barrel, "blued", col),
        gpart(p + "__Tube", mag_tube, "blued", col),
        gpart(p + "__Stock", stock, "wood_walnut", col),
        gpart(p + "__Pad", pad, "rubber", col),
        gpart(p + "__Pump", pump, "wood_walnut", col, center=True),
        gpart(p + "__Sights", sights, "brass", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.41, bore)),
        ("Sight", (0, 0.2, su)),
        ("Support", (0, 1.18, 0.10)),
        ("Eject", (0.08, 0.55, 0.31)),
    ])


# ---------------------------------------------------------------------------
# L308: bolt-action .308 hunting rifle (wooden stock, 4x scope, bolt handle on the right), 4.0 long
# ---------------------------------------------------------------------------

L308_SIGHT_U = 0.47


def scope(bm, f_rear, f_front, su, eye_r=0.068, tube_r=0.047, obj_r=0.085, turret_f=None, rings=(), ring_base_u=0.38):
    """Riflescope along f at height su: ocular bell, main tube, turret saddle, objective bell; rings."""
    length = f_front - f_rear
    e1 = f_rear + 0.2 * length
    o0 = f_rear + 0.68 * length
    o1 = f_rear + 0.78 * length
    # outer shell as a hollow lathe: outer profile then back along the inner radius
    outer = [(f_rear, eye_r * 0.93), (f_rear + 0.01, eye_r), (e1 - 0.03, eye_r), (e1, tube_r * 1.25), (e1 + 0.03, tube_r),
             (o0, tube_r), (o1, obj_r), (f_front - 0.01, obj_r), (f_front, obj_r * 0.95)]
    inner_r = {"rear": eye_r * 0.82, "front": obj_r * 0.85}
    rings_v = []
    seg = 14
    pts = outer + [(f_front, inner_r["front"]), (f_front - 0.02, inner_r["front"]), (f_rear + 0.02, inner_r["rear"]),
                   (f_rear, inner_r["rear"])]
    for f, r in pts:
        rings_v.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), f, su + r * math.sin(2 * math.pi * i / seg)))
                        for i in range(seg)])
    for a, b in zip(rings_v, rings_v[1:] + rings_v[:1]):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
    tf = turret_f if turret_f is not None else (e1 + o0) / 2
    tube(bm, tf - 0.07, tf + 0.07, tube_r * 1.3, u=su, seg=12)             # saddle
    cyl(bm, (0, tf, su + tube_r), (0, tf, su + tube_r + 0.075), 0.036, 10)   # elevation turret
    cyl(bm, (tube_r, tf, su), (tube_r + 0.075, tf, su), 0.036, 10)          # windage turret
    cyl(bm, (-tube_r, tf, su), (-tube_r - 0.045, tf, su), 0.03, 10)         # parallax
    for f in rings:
        torus(bm, (0, f, su), tube_r + 0.012, 0.014, seg=16, rseg=4, axis="Y")
        box(bm, (0, f, (ring_base_u + su - tube_r) / 2), (0.05, 0.035, su - tube_r - ring_base_u + 0.01), 0.006)
        box(bm, (0, f, ring_base_u + 0.012), (0.1, 0.06, 0.03), 0.008)
        box(bm, (0.045, f, ring_base_u + 0.015), (0.03, 0.03, 0.03), 0.006)    # cross bolt nut


def build_l308(col):
    p = "L308"
    bore = 0.30
    su = L308_SIGHT_U

    def receiver(bm):
        tube(bm, 0.14, 1.0, 0.075, u=bore, seg=16)                         # round action
        tube(bm, 0.95, 1.02, 0.08, u=bore, seg=16, bev=0.006)               # recoil lug ring
        box(bm, (0.072, 0.52, 0.335), (0.012, 0.3, 0.05), 0.004)            # ejection port frame
        for f in (0.33, 0.86):                                               # scope bases
            box(bm, (0, f, 0.385), (0.08, 0.14, 0.03), 0.008)
        # bottom metal: trigger guard and the magazine well plate
        side(bm, [(0.06, 0.125), (0.06, 0.105), (0.74, 0.105), (0.76, 0.125)], -0.05, 0.05, 0.008)
        band(bm, [(0.08, 0.11), (0.07, 0.045), (0.11, 0.01), (0.3, 0.005), (0.36, 0.04), (0.37, 0.11)], 0.028,
             -0.022, 0.022, 0.006)
        band(bm, [(0.2, 0.11), (0.195, 0.07), (0.175, 0.04)], 0.02, -0.01, 0.01)
        box(bm, (0.07, 0.12, 0.29), (0.025, 0.05, 0.02), 0.005)               # safety

    def barrel(bm):
        lathe(bm, [(1.0, 0.058), (1.35, 0.05), (2.78, 0.037), (2.79, 0.034)], seg=14, center=(0, 0, bore))

    def stock(bm):
        prof = [(1.78, 0.28), (1.0, 0.29), (0.14, 0.30), (0.0, 0.31), (-0.1, 0.33), (-0.2, 0.37), (-0.35, 0.395),
                (-0.7, 0.39), (-1.19, 0.345), (-1.21, 0.33), (-1.215, -0.19), (-1.19, -0.205), (-0.8, -0.14),
                (-0.32, -0.07), (-0.2, -0.13), (-0.16, -0.21), (-0.06, -0.215), (-0.02, -0.12), (0.04, 0.02),
                (0.08, 0.11), (0.12, 0.12), (0.8, 0.12), (1.2, 0.13), (1.76, 0.16), (1.8, 0.21)]
        side(bm, prof, -0.068, 0.068, 0.038, seg=2)
        box(bm, (0, -0.11, -0.214), (0.1, 0.11, 0.012), 0.004)              # grip cap
        for f, u in ((1.55, 0.12), (-0.95, -0.17)):                         # sling swivel studs
            cyl(bm, (0, f, u), (0, f, u - 0.03), 0.012, 6)
            torus(bm, (0, f, u - 0.055), 0.025, 0.007, seg=10, rseg=4, axis="X")

    def pad(bm):
        side(bm, [(-1.215, 0.335), (-1.255, 0.33), (-1.26, -0.185), (-1.215, -0.19)], -0.072, 0.072, 0.014)

    def magazine(bm):
        box(bm, (0, 0.55, 0.1), (0.09, 0.25, 0.1), 0.012)
        box(bm, (0, 0.55, 0.045), (0.1, 0.27, 0.02), 0.008)

    def bolt(bm):
        tube(bm, 0.03, 0.15, 0.05, u=bore, seg=14, bev=0.01)                # shroud
        tube(bm, 0.15, 0.24, 0.042, u=bore, seg=12)                        # body behind the port
        cyl(bm, (0.04, 0.22, bore), (0.165, 0.21, 0.22), 0.016, 8)          # handle
        sphere(bm, (0.175, 0.205, 0.205), 0.034, (1, 1, 1), 2)              # knob

    def scope_part(bm):
        scope(bm, 0.07, 1.32, su, eye_r=0.068, tube_r=0.047, obj_r=0.085, turret_f=0.6, rings=(0.33, 0.86),
              ring_base_u=0.40)

    def lens(bm):
        disc_y(bm, 0.085, 0.056, u=su, seg=18)
        disc_y(bm, 1.305, 0.072, u=su, seg=18)

    parts = [
        gpart(p + "__Receiver", receiver, "blued", col),
        gpart(p + "__Barrel", barrel, "blued", col),
        gpart(p + "__Stock", stock, "wood_walnut", col),
        gpart(p + "__Pad", pad, "rubber", col),
        gpart(p + "__Bolt", bolt, "steel", col, center=True),
        gpart(p + "__Scope", scope_part, "black_steel", col),
        gpart(p + "__Lens", lens, "lens", col),
        gpart(p + "__Magazine", magazine, "black_steel", col, center=True),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.79, bore)),
        ("Sight", (0, 0.085, su)),
        ("Support", (0, 1.15, 0.08)),
        ("Eject", (0.078, 0.52, 0.335)),
    ])


# ---------------------------------------------------------------------------
# D10: semi-auto .308 marksman rifle (polymer furniture, 20-round magazine, 4x scope), 3.8 long
# ---------------------------------------------------------------------------

D10_SIGHT_U = 0.72


def build_d10(col):
    p = "D10"
    bore = 0.32
    su = D10_SIGHT_U
    grip_rot = rx(-20)

    def receiver(bm):
        side(bm, [(-0.15, 0.27), (-0.15, 0.435), (-0.13, 0.45), (0.85, 0.45), (0.87, 0.435), (0.87, 0.27)],
             -0.078, 0.078, 0.014)
        rail(bm, -0.11, 0.85, 0.45, width=0.095, pitch=0.064)
        cyl(bm, (0.055, 0.04, 0.36), (0.125, -0.03, 0.36), 0.03, 10)          # forward assist
        sphere(bm, (0.13, -0.035, 0.36), 0.032, (1, 1, 1), 1)
        box(bm, (0.081, 0.38, 0.355), (0.008, 0.28, 0.09), 0.003)            # port cover
        box(bm, (0.09, 0.2, 0.405), (0.03, 0.06, 0.07), 0.008)
        side(bm, [(-0.15, 0.27), (-0.15, 0.2), (-0.08, 0.13), (0.215, 0.13), (0.215, 0.0), (0.53, 0.0),
                  (0.56, 0.05), (0.58, 0.18), (0.62, 0.27)], -0.072, 0.072, 0.012)
        side(bm, [(0.21, -0.01), (0.21, 0.035), (0.535, 0.035), (0.535, -0.01)], -0.08, 0.08, 0.01)
        band(bm, [(0.0, 0.13), (-0.01, 0.065), (0.02, 0.035), (0.17, 0.035), (0.205, 0.075)], 0.026, -0.027, 0.027, 0.005)
        band(bm, [(0.085, 0.13), (0.08, 0.09), (0.06, 0.065)], 0.02, -0.011, 0.011)
        cyl(bm, (-0.073, 0.03, 0.205), (-0.086, 0.03, 0.205), 0.03, 10)
        box(bm, (-0.091, 0.055, 0.205), (0.012, 0.07, 0.02), 0.004)
        box(bm, (0.076, 0.2, 0.165), (0.014, 0.045, 0.045), 0.005)
        for f, u in ((-0.1, 0.25), (0.56, 0.25)):
            cyl(bm, (-0.077, f, u), (0.077, f, u), 0.017, 8)

    def handguard(bm):
        slotted_guard(bm, 0.89, 2.04, 0.21, 0.2, 0.225, slots=4)
        rail(bm, 0.89, 2.04, 0.425, width=0.09, pitch=0.064)
        box(bm, (0, 0.88, 0.325), (0.22, 0.03, 0.21), 0.01)

    def barrel(bm):
        lathe(bm, [(2.02, 0.042), (2.44, 0.038)], seg=14, center=(0, 0, bore))
        side(bm, [(2.42, bore - 0.05), (2.42, bore + 0.05), (2.58, bore + 0.05), (2.58, bore - 0.05)],
             -0.05, 0.05, 0.014)                                              # muzzle brake
        for f in (2.47, 2.53):
            for s in (-0.051, 0.051):
                box(bm, (s, f, bore), (0.006, 0.03, 0.07))

    def stock(bm):
        prof = [(-0.15, 0.42), (-0.4, 0.425), (-0.45, 0.455), (-0.95, 0.455), (-1.0, 0.43), (-1.19, 0.425),
                (-1.22, 0.40), (-1.22, -0.04), (-1.19, -0.07), (-0.98, -0.07), (-0.92, 0.04), (-0.78, 0.17),
                (-0.6, 0.2), (-0.38, 0.215), (-0.15, 0.23)]
        side(bm, prof, -0.066, 0.066, 0.025)
        box(bm, (0, -1.235, 0.18), (0.13, 0.03, 0.43), 0.012)               # butt pad

    def grip(bm):
        g = [(-0.11, -0.25), (0.062, -0.25), (0.078, -0.19), (0.062, -0.12), (0.082, -0.06), (0.07, 0.05),
             (0.078, 0.14), (-0.085, 0.14), (-0.115, 0.0)]
        side(bm, g, -0.058, 0.058, 0.022, seg=2, rot=grip_rot)

    def magazine(bm):
        curved_mag(bm, 0.372, 0.13, 0.6, 0.3, -0.052, 0.052, tilt=3, curve=3, segs=4, bev=0.012)
        box(bm, (0, 0.40, -0.475), (0.12, 0.32, 0.035), 0.01)
        for u in (-0.05, -0.25):
            for s in (-0.054, 0.054):
                box(bm, (s, 0.38, u), (0.006, 0.22, 0.016), 0.002)

    def bolt(bm):
        box(bm, (0, -0.14, 0.425), (0.045, 0.06, 0.028), 0.006)
        box(bm, (0, -0.185, 0.425), (0.2, 0.035, 0.034), 0.01)
        box(bm, (-0.1, -0.17, 0.425), (0.045, 0.05, 0.03), 0.008)

    def scope_part(bm):
        scope(bm, -0.07, 1.08, su, eye_r=0.075, tube_r=0.05, obj_r=0.092, turret_f=0.46, rings=(), ring_base_u=0.49)
        # cantilever mount: base on the rail and two rings
        box(bm, (0, 0.35, 0.51), (0.11, 0.6, 0.04), 0.012)
        for f in (0.18, 0.62):
            torus(bm, (0, f, su), 0.064, 0.015, seg=16, rseg=4, axis="Y")
            box(bm, (0, f, 0.575), (0.06, 0.04, 0.1), 0.008)
            box(bm, (0.05, f, 0.52), (0.03, 0.03, 0.03), 0.006)

    def lens(bm):
        disc_y(bm, -0.065, 0.062, u=su, seg=18)
        disc_y(bm, 1.065, 0.078, u=su, seg=18)

    parts = [
        gpart(p + "__Receiver", receiver, "anodized", col),
        gpart(p + "__Barrel", barrel, "black_steel", col),
        gpart(p + "__Stock", stock, "polymer_fde", col),
        gpart(p + "__PistolGrip", grip, "polymer_fde", col),
        gpart(p + "__Handguard", handguard, "anodized", col),
        gpart(p + "__Magazine", magazine, "polymer", col, center=True),
        gpart(p + "__Bolt", bolt, "anodized", col, center=True),
        gpart(p + "__Scope", scope_part, "black_steel", col),
        gpart(p + "__Lens", lens, "lens", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.58, bore)),
        ("Sight", (0, -0.065, su)),
        ("Support", (0, 1.15, 0.08)),
        ("Eject", (0.086, 0.38, 0.355)),
    ])


# ---------------------------------------------------------------------------
# Anvil: belt-fed light machine gun (ammo box, feed cover, folded bipod, carry handle), 3.9 long
# ---------------------------------------------------------------------------

ANVIL_SIGHT_U = 0.64


def build_anvil(col):
    p = "Anvil"
    bore = 0.30
    su = ANVIL_SIGHT_U
    grip_rot = rx(-18)

    def receiver(bm):
        side(bm, [(-0.15, 0.13), (-0.15, 0.50), (-0.12, 0.52), (0.2, 0.52), (0.22, 0.46), (0.94, 0.46), (1.09, 0.42),
                  (1.09, 0.14), (0.85, 0.11), (0.25, 0.11), (0.0, 0.13)], -0.1, 0.1, 0.02)
        for f in (0.0, 0.6):                                                 # side plate rivets
            for u in (0.18, 0.4):
                for s in (-0.102, 0.102):
                    cyl(bm, (s, f, u), (s * 1.06, f, u), 0.012, 6)
        box(bm, (0.104, 0.62, 0.33), (0.008, 0.36, 0.03), 0.003)            # charging slot rim
        box(bm, (0.12, 0.72, 0.33), (0.04, 0.04, 0.04), 0.008)              # charging handle
        box(bm, (0.104, 0.6, 0.18), (0.008, 0.28, 0.06), 0.003)             # ejection port rim
        box(bm, (-0.104, 0.56, 0.41), (0.01, 0.3, 0.06), 0.004)             # feed tray mouth, left
        band(bm, [(0.0, 0.13), (-0.01, 0.06), (0.03, 0.025), (0.2, 0.02), (0.24, 0.06), (0.24, 0.12)], 0.03,
             -0.03, 0.03, 0.006)
        band(bm, [(0.09, 0.13), (0.085, 0.09), (0.065, 0.06)], 0.022, -0.012, 0.012)
        box(bm, (-0.104, 0.05, 0.25), (0.016, 0.06, 0.03), 0.005)            # safety

    def cover(bm):
        side(bm, [(0.22, 0.46), (0.22, 0.52), (0.26, 0.555), (0.92, 0.555), (0.94, 0.52), (0.94, 0.46)], -0.095, 0.095, 0.015)
        for f in (0.4, 0.55, 0.7, 0.85):
            box(bm, (0, f, 0.56), (0.15, 0.025, 0.014), 0.004)
        box(bm, (0, 0.235, 0.53), (0.12, 0.04, 0.05), 0.01)                  # latch
        cyl(bm, (-0.098, 0.92, 0.49), (0.098, 0.92, 0.49), 0.02, 8)          # hinge pin

    def handguard(bm):
        side(bm, [(1.0, 0.14), (1.0, 0.27), (1.55, 0.27), (1.58, 0.22), (1.55, 0.13)], -0.1, 0.1, 0.035, seg=2)
        for f in (1.12, 1.24, 1.36, 1.48):
            for s in (-0.1, 0.1):
                box(bm, (s * 1.02, f, 0.2), (0.008, 0.05, 0.08))
        # heat shield over the barrel
        extrude(bm, [(-0.07, 0.33), (0.07, 0.33), (0.075, 0.36), (0.05, 0.4), (-0.05, 0.4), (-0.075, 0.36)], "Y",
                1.09, 1.78, 0.006)
        for f in (1.2, 1.35, 1.5, 1.65):
            box(bm, (0, f, 0.405), (0.06, 0.06, 0.01), 0.003)

    def barrel(bm):
        tube(bm, 1.09, 2.54, 0.046, u=bore, seg=14)
        lathe(bm, [(2.52, 0.05), (2.54, 0.056), (2.66, 0.056), (2.665, 0.05)], seg=14, center=(0, 0, bore))  # flash hider
        for a in range(0, 360, 60):
            r = math.radians(a)
            box(bm, (0.057 * math.cos(r), 2.61, bore + 0.057 * math.sin(r)), (0.012, 0.08, 0.012))
        tube(bm, 1.45, 1.98, 0.034, u=0.2, seg=12)                          # gas cylinder
        side(bm, [(1.94, 0.16), (1.94, 0.35), (2.02, 0.35), (2.02, 0.16)], -0.045, 0.045, 0.01)   # gas block
        side(bm, [(2.24, 0.26), (2.24, 0.44), (2.27, 0.47), (2.33, 0.47), (2.35, 0.44), (2.35, 0.26)], -0.05, 0.05, 0.012)  # front sight base
        for s in (-0.045, 0.045):
            side(bm, [(2.27, 0.47), (2.27, 0.66), (2.29, 0.675), (2.31, 0.66), (2.31, 0.47)], s - 0.009, s + 0.009, 0.004)

    def bipod(bm):
        tube(bm, 1.86, 1.93, 0.05, u=0.2, seg=12, bev=0.008)                  # clamp
        box(bm, (0, 1.9, 0.14), (0.12, 0.06, 0.05), 0.012)                    # hinge block
        for s in (-0.045, 0.045):
            cyl(bm, (s, 1.93, 0.135), (s, 2.48, 0.155), 0.017, 8)
            box(bm, (s, 2.5, 0.155), (0.03, 0.05, 0.04), 0.01)               # feet

    def handle(bm):
        tube(bm, 1.18, 1.25, 0.056, u=bore, seg=12, bev=0.006)               # clamp round the barrel
        cyl(bm, (-0.05, 1.215, 0.33), (-0.2, 1.215, 0.33), 0.016, 8)
        cyl(bm, (-0.05, 1.215, 0.33), (-0.2, 1.52, 0.33), 0.016, 8)
        cyl(bm, (-0.21, 1.17, 0.33), (-0.21, 1.57, 0.33), 0.034, 10, bev=0.008)   # folded grip bar

    def stock(bm):
        prof = [(-0.15, 0.46), (-0.3, 0.44), (-1.2, 0.43), (-1.24, 0.40), (-1.24, -0.02), (-1.2, -0.05), (-1.05, -0.04),
                (-0.75, 0.06), (-0.4, 0.16), (-0.15, 0.17)]
        side(bm, prof, -0.07, 0.07, 0.025, seg=2)
        box(bm, (0, -1.255, 0.19), (0.15, 0.035, 0.45), 0.012)
        box(bm, (0, -0.85, 0.47), (0.1, 0.4, 0.05), 0.02)                    # cheek rest

    def grip(bm):
        g = [(-0.11, -0.26), (0.065, -0.26), (0.08, -0.2), (0.065, -0.12), (0.085, -0.05), (0.072, 0.06),
             (0.078, 0.13), (-0.09, 0.13), (-0.115, 0.0)]
        side(bm, g, -0.06, 0.06, 0.022, seg=2, rot=grip_rot)

    def magazine(bm):
        side(bm, [(0.32, -0.42), (0.32, 0.08), (0.36, 0.11), (0.80, 0.11), (0.84, 0.08), (0.84, -0.42)], -0.13, 0.085, 0.03)
        box(bm, (-0.022, 0.58, -0.435), (0.2, 0.5, 0.03), 0.01)             # bottom rim
        for f in (0.42, 0.58, 0.74):                                         # ribs
            box(bm, (-0.133, f, -0.16), (0.012, 0.03, 0.42), 0.004)
        box(bm, (-0.022, 0.58, 0.115), (0.2, 0.46, 0.02), 0.008)             # lid

    def belt(bm):
        # rounds and links from the box up into the feed tray on the left
        path = [(-0.115, 0.5, 0.13), (-0.14, 0.52, 0.2), (-0.15, 0.54, 0.27), (-0.14, 0.555, 0.34), (-0.12, 0.565, 0.4)]
        for i, (s, f, u) in enumerate(path):
            cyl(bm, (s, f - 0.09, u), (s, f + 0.06, u), 0.019, 6)           # case
            cyl(bm, (s, f + 0.06, u), (s, f + 0.1, u), 0.019, 6, r2=0.006)  # bullet
            box(bm, (s, f - 0.03, u), (0.045, 0.05, 0.05))                    # link

    def sights(bm):
        box(bm, (0, 0.085, 0.55), (0.1, 0.1, 0.06), 0.012)                   # rear sight base
        for s in (-0.045, 0.045):
            box(bm, (s, 0.085, 0.6), (0.02, 0.06, 0.1), 0.005)
        torus(bm, (0, 0.085, su), 0.022, 0.009, seg=12, rseg=4, axis="Y")    # aperture
        box(bm, (0, 0.085, su - 0.04), (0.02, 0.02, 0.05), 0.004)
        box(bm, (0, 2.29, su - 0.08), (0.018, 0.02, 0.16), 0.004)            # front post, tip at su

    parts = [
        gpart(p + "__Receiver", receiver, "gunmetal", col),
        gpart(p + "__Barrel", barrel, "black_steel", col),
        gpart(p + "__Stock", stock, "polymer", col),
        gpart(p + "__PistolGrip", grip, "polymer", col),
        gpart(p + "__Handguard", handguard, "polymer", col),
        gpart(p + "__Magazine", magazine, "polymer_od", col, center=True),
        gpart(p + "__Belt", belt, "brass", col),
        gpart(p + "__Cover", cover, "gunmetal", col, center=True),
        gpart(p + "__Bipod", bipod, "black_steel", col),
        gpart(p + "__Handle", handle, "polymer", col),
        gpart(p + "__Sights", sights, "black_steel", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0, 2.665, bore)),
        ("Sight", (0, 0.085, su)),
        ("Support", (0, 1.15, 0.08)),
        ("Eject", (0.105, 0.6, 0.18)),
    ])


# ---------------------------------------------------------------------------
# Melee: FireAxe (two-handed), Machete, Knife
# ---------------------------------------------------------------------------

def build_fireaxe(col):
    p = "FireAxe"
    off = -0.13
    # Side profile of the head (f along the handle, u up): a slender pick on the back (+u, the "Up" side)
    # and a flared blade below (-u) whose edge runs along f.
    head = [(2.66, 0.62), (2.70, 0.5), (2.76, 0.3), (2.80, 0.1), (2.83, 0.0), (2.83, -0.1), (2.86, -0.3),
            (2.92, -0.55), (2.88, -0.61), (2.75, -0.635), (2.6, -0.63), (2.47, -0.6), (2.45, -0.55), (2.53, -0.3),
            (2.57, -0.1), (2.57, 0.0), (2.62, 0.1), (2.62, 0.3), (2.645, 0.5)]
    head = [(f + off, u) for f, u in head]

    def thin(v):
        u = v.co.z
        if u < -0.1:
            return max(0.2, 1.0 - (-0.1 - u) / 0.62)
        if u > 0.1:
            return max(0.35, 1.0 - (u - 0.1) / 0.75)
        return 1.0

    def handle(bm):
        lathe(bm, [(-0.15, 0.04), (-0.13, 0.066), (-0.07, 0.07), (0.0, 0.056), (0.6, 0.054), (1.5, 0.056), (2.3, 0.06),
                   (2.66, 0.062)], seg=10, squash=(0.72, 1.0))

    def head_build(bm):
        before = set(bm.verts)
        side(bm, head, -0.07, 0.07, 0.012)
        taper_x(bm, _new(bm, before), thin)
        box(bm, (0, 2.70 + off, 0.0), (0.15, 0.28, 0.22), 0.03)               # eye collar

    def edge(bm):
        e = [(2.45, -0.55), (2.47, -0.6), (2.6, -0.63), (2.75, -0.635), (2.88, -0.61), (2.92, -0.55)]
        e = [(f + off, u + 0.014) for f, u in e]
        before = set(bm.verts)
        band(bm, e, 0.07, -0.02, 0.02)
        taper_x(bm, _new(bm, before), lambda v: max(0.25, min(1.0, (v.co.z + 0.655) / 0.08)))

    parts = [
        gpart(p + "__Handle", handle, "wood_hickory", col),
        gpart(p + "__Head", head_build, "paint_red", col),
        gpart(p + "__Edge", edge, "steel", col),
    ]
    return gun(p, col, parts, [("Support", (0, 1.2, 0))])


def build_machete(col):
    p = "Machete"

    def handle(bm):
        prof = [(-0.25, -0.045), (-0.275, 0.0), (-0.265, 0.055), (-0.2, 0.066), (0.1, 0.056), (0.25, 0.062),
                (0.27, 0.0), (0.25, -0.066), (0.12, -0.072), (0.0, -0.058), (-0.12, -0.072), (-0.22, -0.07)]
        side(bm, prof, -0.036, 0.036, 0.016, seg=2)
        for f in (-0.12, 0.05, 0.2):                                         # rivets
            cyl(bm, (-0.04, f, 0.0), (0.04, f, 0.0), 0.014, 8)

    def blade(bm):
        prof = [(0.24, 0.05), (1.5, 0.062), (1.7, 0.045), (1.765, 0.0), (1.73, -0.11), (1.58, -0.205),
                (1.25, -0.225), (0.7, -0.165), (0.32, -0.1), (0.24, -0.075)]
        before = set(bm.verts)
        side(bm, prof, -0.012, 0.012, 0.004)
        taper_x(bm, _new(bm, before), lambda v: max(0.18, min(1.0, 0.25 + (v.co.z + 0.2) / 0.22)))

    parts = [
        gpart(p + "__Handle", handle, "polymer", col),
        gpart(p + "__Blade", blade, "worn_steel", col),
    ]
    return gun(p, col, parts, [])


def build_knife(col):
    p = "Knife"

    def handle(bm):
        prof = [(-0.22, 0.042)]
        for i in range(9):                                                   # stacked rings
            f = -0.2 + i * 0.046
            prof += [(f, 0.046), (f + 0.023, 0.041)]
        prof += [(0.19, 0.044)]
        lathe(bm, prof, seg=10, squash=(0.78, 1.0))

    def guard(bm):
        box(bm, (0, 0.205, -0.005), (0.06, 0.03, 0.16), 0.008)
        lathe(bm, [(-0.265, 0.03), (-0.255, 0.048), (-0.225, 0.05), (-0.215, 0.044)], seg=10, squash=(0.85, 1.0))  # pommel

    def blade(bm):
        prof = [(0.22, 0.04), (0.56, 0.042), (0.66, 0.025), (0.745, 0.0), (0.7, -0.035), (0.6, -0.065),
                (0.38, -0.07), (0.26, -0.06), (0.22, -0.055)]
        before = set(bm.verts)
        side(bm, prof, -0.013, 0.013, 0.004)
        taper_x(bm, _new(bm, before), lambda v: max(0.2, min(1.0, 0.3 + (v.co.z + 0.06) / 0.09)))

    parts = [
        gpart(p + "__Handle", handle, "leather", col),
        gpart(p + "__Guard", guard, "black_steel", col),
        gpart(p + "__Blade", blade, "steel", col),
    ]
    return gun(p, col, parts, [])


# ---------------------------------------------------------------------------
# Throwables (origin at the centre, no markers)
# ---------------------------------------------------------------------------

def build_frag(col):
    p = "Frag"
    zc = -0.045
    ry_, rz_ = 0.138, 0.152

    def body(bm):
        prof = [(-rz_ + zc, 0.0)]
        for i in range(1, 11):
            a = math.pi * i / 11
            prof.append((zc - rz_ * math.cos(a), ry_ * math.sin(a)))
        prof.append((zc + rz_ * 0.98, 0.03))
        lathe(bm, prof, seg=18, axis="Z")
        lathe(bm, [(zc + 0.135, 0.042), (0.17, 0.04), (0.2, 0.036), (0.215, 0.03)], seg=12, axis="Z")   # fuze
        torus(bm, (0, 0, zc + 0.02), ry_ + 0.002, 0.006, seg=18, rseg=4, axis="Z")                      # seam

    def lever(bm):
        # spoon down the -Y side of the body, from the fuze head
        pts = [(0.0, 0.222), (-0.045, 0.218), (-0.075, 0.19), (-0.115, 0.115), (-0.138, 0.03), (-0.142, -0.05)]
        band(bm, pts, 0.012, -0.026, 0.026)

    def pin(bm):
        cyl(bm, (-0.05, 0.0, 0.195), (0.07, 0.0, 0.195), 0.008, 6)
        torus(bm, (0.1, 0.0, 0.195), 0.035, 0.007, seg=14, rseg=4, axis="Y")

    return [
        gpart(p + "__Body", body, "paint_od", col),
        gpart(p + "__Lever", lever, "worn_steel", col),
        gpart(p + "__Pin", pin, "steel", col),
    ]


def build_pipebomb(col):
    p = "PipeBomb"

    def pipe(bm):
        lathe(bm, [(-0.27, 0.074), (0.27, 0.074)], seg=16)

    def caps(bm):
        for sg in (-1, 1):
            f0, f1 = (0.24, 0.32) if sg > 0 else (-0.32, -0.24)
            lathe(bm, [(f0, 0.088), (f0 + 0.01, 0.092), (f1 - 0.015, 0.092), (f1, 0.078)], seg=6, phase=math.pi / 6)
        tube(bm, 0.32, 0.335, 0.02, seg=8)                                   # fuse hole bush

    def tape(bm):
        for f in (-0.09, 0.08):
            lathe(bm, [(f - 0.05, 0.077), (f + 0.05, 0.077)], seg=16)
        box(bm, (0, -0.005, 0.076), (0.05, 0.38, 0.006))                     # strip along the top

    def fuse(bm):
        pts = [(0, 0.33, 0.0), (0.0, 0.355, 0.015), (0.01, 0.37, 0.04), (0.02, 0.38, 0.065)]
        for a, b in zip(pts, pts[1:]):
            cyl(bm, a, b, 0.009, 6)

    return [
        gpart(p + "__Pipe", pipe, "pipe", col),
        gpart(p + "__Caps", caps, "worn_steel", col),
        gpart(p + "__Tape", tape, "tape", col),
        gpart(p + "__Fuse", fuse, "fuse", col),
    ]


def build_flashbang(col):
    p = "Flashbang"

    def body(bm):
        lathe(bm, [(-0.25, 0.072), (-0.245, 0.078), (-0.2, 0.078), (-0.195, 0.062), (0.115, 0.062), (0.12, 0.078),
                   (0.165, 0.078), (0.17, 0.05), (0.21, 0.04), (0.222, 0.03)], seg=16, axis="Z")
        for i in range(6):                                                   # bars between the ports
            a = math.radians(i * 60 + 30)
            c = (0.07 * math.cos(a), 0.07 * math.sin(a), -0.04)
            box(bm, c, (0.02, 0.026, 0.31), rot=rz(i * 60 + 30), pivot=c)
        torus(bm, (0, 0, -0.04), 0.074, 0.008, seg=16, rseg=4, axis="Z")

    def lever(bm):
        band(bm, [(0.0, 0.226), (-0.04, 0.22), (-0.066, 0.19), (-0.082, 0.12), (-0.086, 0.0), (-0.086, -0.06)],
             0.012, -0.024, 0.024)
        cyl(bm, (-0.04, 0.0, 0.2), (0.06, 0.0, 0.2), 0.008, 6)
        torus(bm, (0.09, 0.0, 0.2), 0.032, 0.007, seg=14, rseg=4, axis="Y")

    return [
        gpart(p + "__Body", body, "paint_grey", col),
        gpart(p + "__Lever", lever, "worn_steel", col),
    ]


def build_molotov(col):
    p = "Molotov"

    def bottle(bm):
        lathe(bm, [(-0.40, 0.0), (-0.40, 0.088), (-0.39, 0.1), (0.02, 0.1), (0.08, 0.088), (0.15, 0.055),
                   (0.19, 0.036), (0.27, 0.034), (0.28, 0.04), (0.29, 0.034)], seg=16, axis="Z")

    def rag(bm):
        lathe(bm, [(0.24, 0.03), (0.3, 0.04), (0.35, 0.045), (0.39, 0.03), (0.405, 0.0)], seg=7, axis="Z",
              squash=(1.15, 0.9), phase=0.3)
        band(bm, [(0.02, 0.35), (0.06, 0.3), (0.08, 0.2), (0.09, 0.08)], 0.05, -0.02, 0.02)   # tail hanging down
        for v in bm.verts:                                                   # crumple
            v.co.x += 0.008 * math.sin(v.co.z * 61.0 + v.co.y * 23.0)

    return [
        gpart(p + "__Bottle", bottle, "bottle", col),
        gpart(p + "__Rag", rag, "rag", col),
    ]


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------

WEAPON_BUILDERS = {
    "P9": build_p9,
    "Vesper": build_vesper,
    "R7": build_r7,
    "C5": build_c5,
    "Warden12": build_warden12,
    "L308": build_l308,
    "D10": build_d10,
    "Anvil": build_anvil,
    "FireAxe": build_fireaxe,
    "Machete": build_machete,
    "Knife": build_knife,
}
THROWABLE_BUILDERS = {
    "Frag": build_frag,
    "PipeBomb": build_pipebomb,
    "Flashbang": build_flashbang,
    "Molotov": build_molotov,
}
# The contract's pistol-grip part "Grip" is named "PistolGrip": "Grip" is the marker at the hand.
WEAPON_PARTS = {
    "P9": ["Frame", "Slide", "Barrel", "Magazine", "Sights"],
    "Vesper": ["Receiver", "Handguard", "Barrel", "Stock", "PistolGrip", "Magazine", "Bolt", "Sights"],
    "R7": ["Receiver", "Barrel", "Stock", "PistolGrip", "Handguard", "Magazine", "Bolt", "Sights"],
    "C5": ["Receiver", "Barrel", "Stock", "PistolGrip", "Handguard", "Magazine", "Bolt", "Optic", "Lens", "Glow"],
    "Warden12": ["Receiver", "Barrel", "Tube", "Stock", "Pad", "Pump", "Sights"],
    "L308": ["Receiver", "Barrel", "Stock", "Pad", "Bolt", "Scope", "Lens", "Magazine"],
    "D10": ["Receiver", "Barrel", "Stock", "PistolGrip", "Handguard", "Magazine", "Bolt", "Scope", "Lens"],
    "Anvil": ["Receiver", "Barrel", "Stock", "PistolGrip", "Handguard", "Magazine", "Belt", "Cover", "Bipod", "Handle",
              "Sights"],
    "FireAxe": ["Handle", "Head", "Edge"],
    "Machete": ["Handle", "Blade"],
    "Knife": ["Handle", "Guard", "Blade"],
    "Frag": ["Body", "Lever", "Pin"],
    "PipeBomb": ["Pipe", "Caps", "Tape", "Fuse"],
    "Flashbang": ["Body", "Lever"],
    "Molotov": ["Bottle", "Rag"],
}
MARKER_NAMES = {"Grip", "Fwd", "Up", "Muzzle", "Sight", "Support", "Eject"}

props.BUILDERS.update(WEAPON_BUILDERS)
props.BUILDERS.update(THROWABLE_BUILDERS)
props.PROP_PARTS.update(WEAPON_PARTS)
props.HAS_MARKERS.update(WEAPON_BUILDERS)
props.MARKER_NAMES = set(props.MARKER_NAMES) | MARKER_NAMES
