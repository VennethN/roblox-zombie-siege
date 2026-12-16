"""Sci-fi models from docs/SCIFI_CONTRACT.md, registered into props.BUILDERS.

Same modelling frame as props.py for weapons (Grip at the origin, forward +Y, up +Z) and for armour
(the character's rest pose: feet on the ground at the origin, facing +Y, which is Roblox -Z). Armour
pieces are named after the R15 part they are welded to, so the game can scale each piece to the
player's own body part.
"""

import math

import bmesh
from mathutils import Matrix, Vector

import common as C
import props
from props import bm_box, bm_cylinder, bm_prism, bm_sphere
from rig import get_material

SCIFI_COLORS = {
    # key: (sRGB colour, roughness, metallic, emissive, alpha)
    "gunmetal": ((0.20, 0.22, 0.26), 0.42, 0.65, False, 1.0),
    "armor": ((0.15, 0.16, 0.19), 0.5, 0.55, False, 1.0),
    "armortrim": ((0.36, 0.38, 0.43), 0.38, 0.7, False, 1.0),
    "polymer": ((0.07, 0.075, 0.085), 0.7, 0.05, False, 1.0),
    "steel2": ((0.62, 0.65, 0.70), 0.3, 0.8, False, 1.0),
    "glow_orange": ((1.0, 0.36, 0.03), 0.4, 0.0, True, 1.0),
    "glow_teal": ((0.10, 0.95, 0.90), 0.4, 0.0, True, 1.0),
    "glow_red": ((1.0, 0.16, 0.10), 0.4, 0.0, True, 1.0),
    "concrete": ((0.58, 0.58, 0.56), 0.95, 0.0, False, 1.0),
    "hazard": ((0.95, 0.74, 0.10), 0.6, 0.0, False, 1.0),
    "wire": ((0.50, 0.50, 0.52), 0.4, 0.85, False, 1.0),
    "dome": ((0.55, 0.85, 0.95), 0.05, 0.0, False, 0.22),
}

ACCENT = {"Vanguard": "glow_orange", "Commando": "glow_teal", "Ravager": "glow_red"}
MARKER_NAMES = {"Grip", "Fwd", "Up", "Muzzle", "Sight", "Pivot"}


def smat(key):
    color, rough, metal, emissive, alpha = SCIFI_COLORS[key]
    m = get_material("scifi_" + key, color, roughness=rough, metallic=metal, emission=color if emissive else None)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if emissive:
        bsdf.inputs["Emission Strength"].default_value = 2.2
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    return m


def part(name, build, key, col):
    """Like props.finish, with a sci-fi material."""
    obj = props.finish(name, build, "marker", col)
    obj.data.materials.clear()
    obj.data.materials.append(smat(key))
    return obj


def marker(prop, name, pos, col):
    return props.finish("%s__%s" % (prop, name), lambda bm: bm_box(bm, Vector(pos), (0.12, 0.12, 0.12)), "marker", col)


def weapon_markers(prop, col, extra=()):
    objs = props.add_markers(prop, col)
    for name, pos in extra:
        objs.append(marker(prop, name, pos, col))
    return objs


def bevel_box(bm, center, size, bevel=0.04, rot=None):
    verts = bm_box(bm, Vector(center), size, rot)
    edges = list({e for v in verts for e in v.link_edges})
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES")


def ring(bm, center, r_out, r_in, z0, z1, n=24):
    outer = [(r_out * math.cos(2 * math.pi * i / n), r_out * math.sin(2 * math.pi * i / n)) for i in range(n)]
    inner = [(r_in * math.cos(2 * math.pi * i / n), r_in * math.sin(2 * math.pi * i / n)) for i in range(n)]
    cx, cy = center
    vo0 = [bm.verts.new((cx + x, cy + y, z0)) for x, y in outer]
    vo1 = [bm.verts.new((cx + x, cy + y, z1)) for x, y in outer]
    vi0 = [bm.verts.new((cx + x, cy + y, z0)) for x, y in inner]
    vi1 = [bm.verts.new((cx + x, cy + y, z1)) for x, y in inner]
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vo0[i], vo0[j], vo1[j], vo1[i]))
        bm.faces.new((vi0[j], vi0[i], vi1[i], vi1[j]))
        bm.faces.new((vo1[i], vo1[j], vi1[j], vi1[i]))
        bm.faces.new((vi0[i], vi0[j], vo0[j], vo0[i]))


# ---------------------------------------------------------------------------
# Weapons
# ---------------------------------------------------------------------------

def build_plasma_buster(col):
    p = "PlasmaBuster"
    blade = [(0.75, -0.45), (0.75, 0.62), (4.55, 0.62), (5.45, 0.06), (5.2, -0.45)]
    glow_edge = [(0.85, -0.62), (0.85, -0.42), (5.22, -0.42), (5.46, 0.02), (5.30, 0.02), (5.10, -0.62)]

    def blade_build(bm):
        bm_prism(bm, blade, "X", -0.1, 0.1)
        bevel_box(bm, (0, 2.7, 0.28), (0.26, 3.3, 0.22), 0.03)          # raised spine plate
        for y in (1.15, 4.25):                                           # rivets / emitter housings
            bevel_box(bm, (0, y, -0.05), (0.28, 0.3, 0.42), 0.04)

    def edge_build(bm):
        bm_box(bm, Vector((0, 2.65, 0.64)), (0.22, 3.85, 0.07))           # steel back of the blade

    def glow_build(bm):
        bm_prism(bm, glow_edge, "X", -0.06, 0.06)                        # energy cutting edge
        for y in (1.6, 2.15, 2.7, 3.25, 3.8):                            # vents on both faces
            bm_box(bm, Vector((0.11, y, 0.05)), (0.03, 0.32, 0.08))
            bm_box(bm, Vector((-0.11, y, 0.05)), (0.03, 0.32, 0.08))

    def guard_build(bm):
        bevel_box(bm, (0, 0.64, 0.05), (0.44, 0.24, 1.75), 0.05)
        bevel_box(bm, (0, 0.64, 0.9), (0.5, 0.3, 0.26), 0.05)
        bevel_box(bm, (0, 0.64, -0.82), (0.5, 0.3, 0.26), 0.05)

    parts = [
        part(p + "__Blade", blade_build, "gunmetal", col),
        part(p + "__Edge", edge_build, "steel2", col),
        part(p + "__Glow", glow_build, "glow_orange", col),
        part(p + "__Guard", guard_build, "armortrim", col),
        part(p + "__Grip_Wrap", lambda bm: bm_cylinder(bm, (0, -0.52, 0), (0, 0.52, 0), 0.13, segments=8), "polymer", col),
        part(p + "__Pommel", lambda bm: bevel_box(bm, (0, -0.64, 0), (0.34, 0.24, 0.34), 0.05), "gunmetal", col),
    ]
    return parts + weapon_markers(p, col)


def build_assault_rifle(col):
    p = "AssaultRifle"
    stock = [(-0.42, 0.46), (-1.05, 0.44), (-1.05, 0.02), (-0.9, 0.0), (-0.62, 0.2), (-0.42, 0.26)]
    grip_tilt = Matrix.Rotation(math.radians(-16), 3, "X")
    mag_tilt = Matrix.Rotation(math.radians(14), 3, "X")

    def body(bm):
        bevel_box(bm, (0, 0.15, 0.34), (0.22, 1.2, 0.32), 0.025)            # receiver
        bm_box(bm, Vector((0, -0.02, 0.0)), (0.17, 0.22, 0.44), grip_tilt)  # pistol grip
        bm_box(bm, Vector((0, 0.1, 0.12)), (0.07, 0.3, 0.04))               # trigger guard
        bm_box(bm, Vector((0, 0.24, 0.16)), (0.07, 0.04, 0.1))
        bm_box(bm, Vector((0.115, 0.25, 0.36)), (0.02, 0.32, 0.1))         # ejection port
        bm_box(bm, Vector((0, -0.25, 0.45)), (0.1, 0.12, 0.06))            # charging handle
        bm_cylinder(bm, (0, -0.42, 0.38), (0, -0.95, 0.38), 0.06, segments=8)  # buffer tube

    def handguard(bm):
        bevel_box(bm, (0, 1.25, 0.34), (0.25, 1.0, 0.28), 0.03)
        bm_box(bm, Vector((0, 1.22, 0.505)), (0.1, 1.0, 0.05))             # top rail
        for y in (0.95, 1.2, 1.45):                                       # side slots
            bm_box(bm, Vector((0.13, y, 0.34)), (0.015, 0.14, 0.1))
            bm_box(bm, Vector((-0.13, y, 0.34)), (0.015, 0.14, 0.1))

    def barrel(bm):
        bm_cylinder(bm, (0, 1.75, 0.35), (0, 2.24, 0.35), 0.05, segments=8)
        bm_cylinder(bm, (0, 2.24, 0.35), (0, 2.42, 0.35), 0.075, segments=8)  # muzzle brake
        bm_box(bm, Vector((0, 1.68, 0.5)), (0.05, 0.08, 0.12))                # front sight post

    def magazine(bm):
        bm_box(bm, Vector((0, 0.42, 0.02)), (0.15, 0.24, 0.34), mag_tilt)
        bm_box(bm, Vector((0, 0.49, -0.26)), (0.15, 0.24, 0.3), Matrix.Rotation(math.radians(24), 3, "X"))

    def optic(bm):
        bm_box(bm, Vector((0, 0.28, 0.545)), (0.14, 0.4, 0.07))              # mount
        lens_y = 0.36
        bm_box(bm, Vector((0, lens_y, 0.86)), (0.24, 0.16, 0.04))            # hood top
        bm_box(bm, Vector((0.11, lens_y, 0.72)), (0.03, 0.16, 0.3))          # hood sides
        bm_box(bm, Vector((-0.11, lens_y, 0.72)), (0.03, 0.16, 0.3))
        bm_box(bm, Vector((0, lens_y, 0.6)), (0.24, 0.16, 0.05))             # hood bottom
        bm_box(bm, Vector((0, 0.18, 0.63)), (0.14, 0.12, 0.12))              # emitter

    def glow(bm):
        bm_box(bm, Vector((0.115, 0.0, 0.25)), (0.012, 0.5, 0.035))          # receiver light strips
        bm_box(bm, Vector((-0.115, 0.0, 0.25)), (0.012, 0.5, 0.035))
        bm_box(bm, Vector((0.13, 1.55, 0.25)), (0.012, 0.3, 0.03))
        bm_box(bm, Vector((-0.13, 1.55, 0.25)), (0.012, 0.3, 0.03))
        bm_box(bm, Vector((0, 0.28, 0.72)), (0.03, 0.01, 0.03))              # the red-dot reticle

    parts = [
        part(p + "__Body", body, "gunmetal", col),
        part(p + "__Handguard", handguard, "polymer", col),
        part(p + "__Barrel", barrel, "polymer", col),
        part(p + "__Stock", lambda bm: bm_prism(bm, stock, "X", -0.1, 0.1), "polymer", col),
        part(p + "__Magazine", magazine, "gunmetal", col),
        part(p + "__Optic", optic, "polymer", col),
        part(p + "__Glow", glow, "glow_teal", col),
    ]
    return parts + weapon_markers(p, col, (("Muzzle", (0, 2.42, 0.35)), ("Sight", (0, 0.28, 0.72))))


def build_arc_axe(col):
    p = "ArcAxe"
    head = [(1.52, 0.14), (1.98, 0.14), (2.02, -0.22), (2.34, -0.8), (2.06, -1.0),
            (1.46, -1.0), (1.18, -0.8), (1.5, -0.22)]
    edge = [(1.12, -0.86), (1.44, -1.07), (2.08, -1.07), (2.42, -0.84), (2.34, -0.78), (2.04, -0.98),
            (1.48, -0.98), (1.2, -0.79)]

    def head_build(bm):
        bm_prism(bm, head, "X", -0.08, 0.08)
        bevel_box(bm, (0, 1.76, 0.3), (0.16, 0.34, 0.34), 0.04)        # back hammer
        bm_cylinder(bm, (0, 1.76, 0.46), (0, 1.76, 0.72), 0.09, segments=6, radius2=0.01)  # spike

    def glow_build(bm):
        bm_prism(bm, edge, "X", -0.045, 0.045)
        bm_box(bm, Vector((0.085, 1.76, -0.45)), (0.02, 0.22, 0.22))   # core on the head
        bm_box(bm, Vector((-0.085, 1.76, -0.45)), (0.02, 0.22, 0.22))

    parts = [
        part(p + "__Handle", lambda bm: bm_cylinder(bm, (0, -0.55, 0), (0, 1.95, 0), 0.085, segments=8), "polymer", col),
        part(p + "__Head", head_build, "gunmetal", col),
        part(p + "__Edge", lambda bm: bm_prism(bm, [(1.3, -0.82), (2.2, -0.82), (2.2, -0.9), (1.3, -0.9)], "X", -0.085, 0.085), "steel2", col),
        part(p + "__Glow", glow_build, "glow_teal", col),
        part(p + "__Wrap", lambda bm: bm_cylinder(bm, (0, -0.36, 0), (0, 0.36, 0), 0.11, segments=8), "armortrim", col),
    ]
    return parts + weapon_markers(p, col)


# ---------------------------------------------------------------------------
# Base props (origin at the bottom centre)
# ---------------------------------------------------------------------------

def build_auto_turret(col):
    p = "AutoTurret"
    head_z = 3.25

    def base(bm):
        for i in range(3):
            a = math.radians(90 + 120 * i)
            foot = (1.15 * math.cos(a), 1.15 * math.sin(a), 0.1)
            bm_cylinder(bm, foot, (0.15 * math.cos(a), 0.15 * math.sin(a), 1.4), 0.09, segments=6)
            bevel_box(bm, foot, (0.3, 0.3, 0.2), 0.03)
        bm_cylinder(bm, (0, 0, 1.2), (0, 0, 2.6), 0.24, segments=8)
        bm_cylinder(bm, (0, 0, 2.6), (0, 0, 2.78), 0.55, segments=12)

    def head(bm):
        bevel_box(bm, (0, 0.05, head_z), (1.05, 1.25, 0.85), 0.08)
        bevel_box(bm, (0.68, -0.1, head_z - 0.05), (0.32, 0.8, 0.6), 0.05)   # ammo box
        bevel_box(bm, (0, -0.45, head_z + 0.5), (0.5, 0.3, 0.2), 0.04)       # sensor hump

    def barrel(bm):
        for x in (-0.18, 0.18):
            bm_cylinder(bm, (x, 0.6, head_z), (x, 2.0, head_z), 0.07, segments=8)
            bm_cylinder(bm, (x, 1.75, head_z), (x, 2.05, head_z), 0.1, segments=8)
        bevel_box(bm, (0, 0.85, head_z), (0.6, 0.5, 0.36), 0.04)             # shroud

    def glow(bm):
        bm_box(bm, Vector((0, 0.69, head_z + 0.2)), (0.55, 0.04, 0.12))       # sensor eye
        bm_box(bm, Vector((0.53, 0.05, head_z - 0.25)), (0.02, 0.8, 0.05))    # status strips
        bm_box(bm, Vector((-0.53, 0.05, head_z - 0.25)), (0.02, 0.8, 0.05))

    parts = [
        part(p + "__Base", base, "gunmetal", col),
        part(p + "__Head", head, "armor", col),
        part(p + "__Barrel", barrel, "polymer", col),
        part(p + "__Glow", glow, "glow_teal", col),
        marker(p, "Pivot", (0, 0.05, head_z), col),
        marker(p, "Muzzle", (0, 2.05, head_z), col),
    ]
    return parts


def _dome_mesh(subdiv):
    """Upper half of an icosphere, as (verts, edges, faces) lists."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    verts = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    edges = [(e.verts[0].index, e.verts[1].index) for e in bm.edges]
    bm.free()
    return verts, edges, faces


def build_reactor_dome(col):
    p = "ReactorDome"
    rx, rz, z0 = 6.8, 9.6, 1.4

    def base(bm):
        bm_cylinder(bm, (0, 0, 0), (0, 0, 0.8), 7.0, segments=8)
        bm_cylinder(bm, (0, 0, 0.8), (0, 0, 1.4), 6.75, segments=8)
        for i in range(8):
            a = math.pi / 8 + i * math.pi / 4
            bevel_box(bm, (6.9 * math.cos(a), 6.9 * math.sin(a), 0.7), (0.6, 0.6, 1.4), 0.05)

    def reactor(bm):
        bm_cylinder(bm, (0, 0, 1.4), (0, 0, 2.8), 1.9, segments=10)
        bm_cylinder(bm, (0, 0, 7.8), (0, 0, 8.7), 2.0, segments=10)
        bm_cylinder(bm, (0, 0, 8.7), (0, 0, 9.3), 0.9, segments=10, radius2=0.4)
        for i in range(4):
            a = math.pi / 4 + i * math.pi / 2
            bevel_box(bm, (2.25 * math.cos(a), 2.25 * math.sin(a), 5.3), (0.55, 0.55, 5.0), 0.06)

    def rings(bm):
        ring(bm, (0, 0), 2.75, 2.35, 3.9, 4.25)
        ring(bm, (0, 0), 2.75, 2.35, 6.5, 6.85)

    def glow(bm):
        bm_cylinder(bm, (0, 0, 2.8), (0, 0, 5.3), 0.35, segments=8, radius2=1.05)
        bm_cylinder(bm, (0, 0, 5.3), (0, 0, 7.8), 1.05, segments=8, radius2=0.35)
        ring(bm, (0, 0), 6.0, 5.6, 1.4, 1.48, n=32)

    verts, edges, faces = _dome_mesh(3)

    def dome(bm):
        # Faces that cross the equator are kept and flattened onto the base so the bottom edge is closed.
        bv = [bm.verts.new((v.x * rx, v.y * rx, z0 + max(v.z, 0.0) * rz)) for v in verts]
        for f in faces:
            if any(verts[i].z > 1e-4 for i in f):
                try:
                    bm.faces.new([bv[i] for i in f])
                except ValueError:
                    pass

    fverts, fedges, _ = _dome_mesh(2)

    def frame(bm):
        for a, b in fedges:
            va, vb = fverts[a], fverts[b]
            if va.z < -1e-4 or vb.z < -1e-4:
                continue
            pa = (va.x * rx * 1.01, va.y * rx * 1.01, z0 + va.z * rz * 1.01)
            pb = (vb.x * rx * 1.01, vb.y * rx * 1.01, z0 + vb.z * rz * 1.01)
            if (Vector(pa) - Vector(pb)).length > 1e-3:
                bm_cylinder(bm, pa, pb, 0.07, segments=5)
        ring(bm, (0, 0), rx + 0.15, rx - 0.15, z0, z0 + 0.35, n=32)

    return [
        part(p + "__Base", base, "gunmetal", col),
        part(p + "__Reactor", reactor, "armor", col),
        part(p + "__Ring", rings, "armortrim", col),
        part(p + "__Glow", glow, "glow_teal", col),
        part(p + "__Dome", dome, "dome", col),
        part(p + "__Frame", frame, "gunmetal", col),
    ]


def build_barricade(col):
    p = "Barricade"
    profile = [(-0.9, 0.0), (0.9, 0.0), (0.9, 0.3), (0.36, 0.9), (0.3, 2.4), (-0.3, 2.4), (-0.36, 0.9), (-0.9, 0.3)]

    def stripes(bm):
        tilt = Matrix.Rotation(math.radians(35), 3, "Y")
        for side in (-1, 1):
            for i in range(6):
                x = -3.1 + i * 1.25
                bm_box(bm, Vector((x, side * 0.315, 1.65)), (0.36, 0.03, 1.15), tilt)

    def wire(bm):
        radius, pitch, z = 0.32, 0.6, 2.72
        steps = 10
        n = int(7.6 / pitch * steps)
        pts = []
        for i in range(n + 1):
            x = -3.8 + 7.6 * i / n
            a = 2 * math.pi * x / pitch
            pts.append((x, radius * math.cos(a), z + radius * math.sin(a)))
        for a, b in zip(pts, pts[1:]):
            bm_cylinder(bm, a, b, 0.022, segments=4)
        for i in range(0, n, 3):                                  # barbs
            x, y, zz = pts[i]
            bm_box(bm, Vector((x, y, zz)), (0.14, 0.03, 0.03), Matrix.Rotation(math.radians(45), 3, "Y"))
            bm_box(bm, Vector((x, y, zz)), (0.03, 0.03, 0.14), Matrix.Rotation(math.radians(45), 3, "Y"))
        for x in (-3.4, 0.0, 3.4):                                # stakes holding the coil
            bm_cylinder(bm, (x, 0, 2.35), (x, 0, 3.05), 0.03, segments=4)

    return [
        part(p + "__Barrier", lambda bm: bm_prism(bm, profile, "X", -4.0, 4.0), "concrete", col),
        part(p + "__Stripes", stripes, "hazard", col),
        part(p + "__Wire", wire, "wire", col),
    ]


# ---------------------------------------------------------------------------
# Armour (character rest pose, Roblox boxes from common.PART_BOXES)
# ---------------------------------------------------------------------------

def rb(center):
    """Roblox position -> Blender Vector."""
    return C.r2b_vec(center)


def rbox(bm, center_r, size_r, bevel=0.05, rot=None):
    """Box given in Roblox coordinates (size in Roblox axes)."""
    bevel_box(bm, rb(center_r), (size_r[0], size_r[2], size_r[1]), bevel, rot)


def rcone(bm, base_r, tip_r, radius, segments=6):
    bm_cylinder(bm, rb(base_r), rb(tip_r), radius, segments=segments, radius2=0.005)


def side_parts(side):
    """('Right', +1) or ('Left', -1)."""
    return ("Right" if side > 0 else "Left"), side


def build_armor(hero):
    accent = ACCENT[hero]
    heavy = hero == "Vanguard"
    light = hero == "Ravager"

    def builder(col):
        p = "Armor_" + hero
        objs = []

        def add(part_name, build, key):
            objs.append(part(p + "__" + part_name, build, key, col))

        # Helmet: covers the whole head (1.2 cube at y 4.0..5.2).
        def helmet(bm):
            rbox(bm, (0, 4.63, 0.02), (1.38, 1.34, 1.38), 0.12)
            rbox(bm, (0, 4.42, -0.66), (1.2, 0.62, 0.12), 0.04)            # face plate
            if heavy:
                rbox(bm, (0, 5.36, 0.05), (0.24, 0.16, 1.3), 0.03)         # crest
                rbox(bm, (0.72, 4.55, 0), (0.12, 0.7, 0.9), 0.03)          # ear guards
                rbox(bm, (-0.72, 4.55, 0), (0.12, 0.7, 0.9), 0.03)
            elif light:
                for s in (-1, 1):
                    rcone(bm, (0.55 * s, 5.15, 0.05), (1.05 * s, 5.7, 0.3), 0.14)   # horns
            else:
                rbox(bm, (0.72, 4.8, 0.2), (0.1, 0.5, 0.5), 0.03)          # comms unit
                bm_cylinder(bm, rb((0.74, 5.0, 0.35)), rb((0.74, 5.75, 0.45)), 0.025, segments=4)  # antenna

        def visor(bm):
            if heavy:
                rbox(bm, (0, 4.76, -0.7), (0.9, 0.1, 0.06), 0.01)          # narrow slit
            elif light:
                rbox(bm, (0, 4.78, -0.7), (0.8, 0.1, 0.06), 0.01)          # T-visor
                rbox(bm, (0, 4.55, -0.7), (0.12, 0.4, 0.06), 0.01)
            else:
                rbox(bm, (0, 4.75, -0.7), (1.0, 0.28, 0.06), 0.02)         # wide visor

        add("Head", helmet, "armor")
        add("Glow_Head", visor, accent)

        # Chest (upper torso 2 × 1.6 × 1 at y 2.4..4.0); keeps within x ±1 so it doesn't hit the arms.
        def chest(bm):
            rbox(bm, (0, 3.22, 0), (2.04, 1.5, 1.14), 0.07)                              # shell
            rbox(bm, (0, 3.3, -0.6), (1.8, 1.2, 0.14 if not heavy else 0.24), 0.06)      # front plate
            rbox(bm, (0, 3.3, 0.6), (1.7, 1.1, 0.12), 0.05)                              # back plate
            rbox(bm, (0, 3.95, 0), (1.3, 0.16, 1.1), 0.05)                               # collar
            if heavy:
                for y in (2.7, 2.95):
                    rbox(bm, (0, y, -0.72), (1.2, 0.2, 0.1), 0.03)                        # abdominal plates
            elif light:
                rbox(bm, (0, 3.3, -0.7), (0.5, 0.9, 0.08), 0.03)
            else:
                for x in (-0.55, 0.0, 0.55):                                             # magazine pouches
                    rbox(bm, (x, 2.85, -0.74), (0.42, 0.5, 0.2), 0.04)
            rbox(bm, (0, 3.2, 0.78), (1.1, 1.0, 0.3 if not light else 0.15), 0.06)       # back pack / power unit

        def chest_glow(bm):
            rbox(bm, (0, 3.55, -0.7 if not heavy else -0.74), (0.5, 0.08, 0.04), 0.01)
            rbox(bm, (0.35, 3.2, 0.94), (0.08, 0.6, 0.04), 0.01)
            rbox(bm, (-0.35, 3.2, 0.94), (0.08, 0.6, 0.04), 0.01)

        add("UpperTorso", chest, "armor")
        add("Glow_UpperTorso", chest_glow, accent)

        def belt(bm):
            rbox(bm, (0, 2.22, 0), (2.04, 0.36, 1.08), 0.04)
            rbox(bm, (0.5, 1.92, -0.56), (0.8, 0.42, 0.1), 0.03)          # tassets over the thighs
            rbox(bm, (-0.5, 1.92, -0.56), (0.8, 0.42, 0.1), 0.03)

        add("LowerTorso", belt, "armortrim" if not light else "armor")

        for side in (1, -1):
            name, s = side_parts(side)
            cx = 1.5 * s

            def pauldron(bm, s=s, cx=cx):
                w = 1.25 if heavy else (1.12 if not light else 1.06)
                rbox(bm, (cx, 3.36, 0), (1.08, 0.98, 1.08), 0.05)                        # sleeve
                rbox(bm, (cx + 0.06 * s, 3.83, 0), (w, 0.32, 1.18 if heavy else 1.1), 0.08)
                rbox(bm, (cx + 0.5 * s, 3.5, 0), (0.18, 0.5, 1.08), 0.04)
                if heavy:
                    rbox(bm, (cx + 0.06 * s, 4.02, 0), (1.05, 0.14, 0.95), 0.05)
                if light:
                    for z in (-0.25, 0.25):
                        rcone(bm, (cx + 0.3 * s, 3.98, z), (cx + 0.6 * s, 4.45, z), 0.1)

            def gauntlet(bm, s=s, cx=cx):
                rbox(bm, (cx, 2.45, 0), (1.12, 0.84, 1.12), 0.06)
                rbox(bm, (cx + 0.58 * s, 2.5, 0), (0.08, 0.5, 0.6), 0.02)
                if light:
                    for y in (2.3, 2.6):
                        rcone(bm, (cx + 0.56 * s, y, 0), (cx + 0.9 * s, y + 0.1, 0), 0.08)

            def gauntlet_glow(bm, s=s, cx=cx):
                rbox(bm, (cx + 0.63 * s, 2.5, 0), (0.04, 0.4, 0.14), 0.01)

            def thigh(bm, s=s):
                inner, outer = 0.03 * s, 1.04 * s
                rbox(bm, ((inner + outer) / 2, 1.6, 0), (abs(outer - inner), 0.72, 1.1), 0.05)

            def greave(bm, s=s):
                inner, outer = 0.03 * s, 1.04 * s
                rbox(bm, ((inner + outer) / 2, 0.68, 0), (abs(outer - inner), 0.72, 1.1), 0.05)
                rbox(bm, (0.5 * s, 1.12, -0.58), (0.62, 0.34, 0.16), 0.05)     # knee pad

            add(name + "UpperArm", pauldron, "armor")
            add(name + "LowerArm", gauntlet, "armor")
            add("Glow_" + name + "LowerArm", gauntlet_glow, accent)
            add(name + "UpperLeg", thigh, "armortrim" if heavy else "armor")
            add(name + "LowerLeg", greave, "armor")

        objs += weapon_markers(p, col)
        return objs

    return builder


ARMOR_PARTS = [
    "Head", "Glow_Head", "UpperTorso", "Glow_UpperTorso", "LowerTorso",
    "RightUpperArm", "RightLowerArm", "Glow_RightLowerArm", "RightUpperLeg", "RightLowerLeg",
    "LeftUpperArm", "LeftLowerArm", "Glow_LeftLowerArm", "LeftUpperLeg", "LeftLowerLeg",
]

NEW_BUILDERS = {
    "PlasmaBuster": build_plasma_buster,
    "AssaultRifle": build_assault_rifle,
    "ArcAxe": build_arc_axe,
    "AutoTurret": build_auto_turret,
    "ReactorDome": build_reactor_dome,
    "Barricade": build_barricade,
    "Armor_Vanguard": build_armor("Vanguard"),
    "Armor_Commando": build_armor("Commando"),
    "Armor_Ravager": build_armor("Ravager"),
}
NEW_PARTS = {
    "PlasmaBuster": ["Blade", "Edge", "Glow", "Guard", "Grip_Wrap", "Pommel"],
    "AssaultRifle": ["Body", "Barrel", "Stock", "Magazine", "Handguard", "Optic", "Glow"],
    "ArcAxe": ["Handle", "Head", "Edge", "Glow", "Wrap"],
    "AutoTurret": ["Base", "Head", "Barrel", "Glow"],
    "ReactorDome": ["Base", "Reactor", "Ring", "Glow", "Dome", "Frame"],
    "Barricade": ["Barrier", "Stripes", "Wire"],
    "Armor_Vanguard": ARMOR_PARTS,
    "Armor_Commando": ARMOR_PARTS,
    "Armor_Ravager": ARMOR_PARTS,
}
NEW_MARKERS = {"PlasmaBuster", "AssaultRifle", "ArcAxe", "Armor_Vanguard", "Armor_Commando", "Armor_Ravager"}

props.BUILDERS.update(NEW_BUILDERS)
props.PROP_PARTS.update(NEW_PARTS)
props.HAS_MARKERS.update(NEW_MARKERS)
props.MARKER_NAMES = MARKER_NAMES
