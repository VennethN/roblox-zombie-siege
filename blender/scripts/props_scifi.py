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
    # Medic / Marksman / Juggernaut (accents are the game's hero colours)
    "glow_green": ((0.353, 0.902, 0.549), 0.4, 0.0, True, 1.0),
    "glow_violet": ((0.667, 0.471, 1.0), 0.4, 0.0, True, 1.0),
    "glow_amber": ((1.0, 0.784, 0.235), 0.4, 0.0, True, 1.0),
    "lightplate": ((0.78, 0.80, 0.83), 0.45, 0.15, False, 1.0),
    "cloth": ((0.21, 0.20, 0.25), 0.9, 0.0, False, 1.0),
    "field": ((1.0, 0.784, 0.235), 0.2, 0.0, True, 0.3),
}

ACCENT = {"Vanguard": "glow_orange", "Commando": "glow_teal", "Ravager": "glow_red",
          "Medic": "glow_green", "Marksman": "glow_violet", "Juggernaut": "glow_amber"}
MARKER_NAMES = {"Grip", "Fwd", "Up", "Muzzle", "Sight", "Pivot", "Spin"}


def smat(key):
    color, rough, metal, emissive, alpha = SCIFI_COLORS[key]
    m = get_material("scifi_" + key, color, roughness=rough, metallic=metal, emission=color if emissive else None)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if emissive:
        bsdf.inputs["Emission Strength"].default_value = 2.2 if alpha >= 1.0 else 0.6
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
    bm.edges.index_update()
    edges = sorted({e for v in verts for e in v.link_edges}, key=lambda e: e.index)   # stable order between builds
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


# ---------------------------------------------------------------------------
# Medic / Marksman / Juggernaut (docs/SCIFI_CONTRACT.md, "New classes")
# ---------------------------------------------------------------------------
# The PulseSMG and RailRifle put the left-hand support point and the sight exactly where the
# AssaultRifle has them (blender/tools/ik_rifle.py: HANDGUARD (0, 1.15, 0.08), SIGHT (0, 0.28, 0.72)),
# so the Commando animations hold them unchanged. The RotaryCannon's side handle and drum positions
# are the ones blender/tools/ik_classes.py solves the Juggernaut poses for.
SUPPORT_POINT = (0.0, 1.15, 0.08)
SIGHT_POINT = (0.0, 0.28, 0.72)
CANNON_AXIS_U = 0.42
CANNON_HANDLE = (-0.56, 0.55, 0.48)


def tube_y(bm, f0, f1, radius, s=0.0, u=0.0, segments=10, radius2=None):
    """Cylinder along the weapon's forward axis (+Y) at (s, u)."""
    bm_cylinder(bm, (s, f0, u), (s, f1, u), radius, segments=segments, radius2=radius2)


def ring_y(bm, f, r_out, r_in, thick, u=0.0, n=16):
    """Flat ring around the forward axis, centred at height u."""
    verts_before = set(bm.verts)
    ring(bm, (0, 0), r_out, r_in, -thick / 2, thick / 2, n)
    new = [v for v in bm.verts if v not in verts_before]
    m = Matrix.Translation((0, f, u)) @ Matrix.Rotation(math.radians(-90), 4, "X")
    bmesh.ops.transform(bm, matrix=m, verts=new)


def plus_sign(bm, center, size, bar, depth, axis="Y"):
    """A plus sign (two bars) facing along `axis` (Blender), centred at `center`."""
    c = Vector(center)
    if axis == "Y":
        bm_box(bm, c, (size, depth, bar))
        bm_box(bm, c, (bar, depth, size))
    else:
        bm_box(bm, c, (depth, size, bar))
        bm_box(bm, c, (depth, bar, size))


def polyline(bm, pts, width):
    """Thin square tube through Blender points (used for glowing lines)."""
    for a, b in zip(pts, pts[1:]):
        bm_cylinder(bm, a, b, width, segments=4)


def build_pulse_smg(col):
    p = "PulseSMG"
    grip_tilt = Matrix.Rotation(math.radians(-14), 3, "X")
    mag_tilt = Matrix.Rotation(math.radians(8), 3, "X")
    axis_u = 0.38

    def body(bm):
        bevel_box(bm, (0, 0.22, 0.36), (0.24, 1.04, 0.34), 0.03)             # receiver, f -0.30..0.74
        bevel_box(bm, (0, 1.0, 0.26), (0.2, 0.62, 0.1), 0.02)                # lower rail for the foregrip
        bm_box(bm, Vector((0, -0.02, 0.0)), (0.16, 0.22, 0.42), grip_tilt)   # pistol grip
        bm_box(bm, Vector((0, 0.12, 0.13)), (0.07, 0.28, 0.04))              # trigger guard
        bm_box(bm, Vector((0, 0.25, 0.17)), (0.07, 0.04, 0.09))
        bm_box(bm, Vector((0, 0.15, 0.545)), (0.1, 0.72, 0.04))              # top rail
        bm_box(bm, Vector((-0.125, -0.12, 0.44)), (0.03, 0.14, 0.06))        # charging handle
        bevel_box(bm, (0, -0.31, 0.36), (0.2, 0.06, 0.28), 0.02)             # rear cap

    def barrel(bm):
        tube_y(bm, 0.7, 1.42, 0.13, u=axis_u, segments=10)                  # vented shroud
        for f in (0.86, 1.06, 1.26):
            bm_box(bm, Vector((0, f, axis_u + 0.13)), (0.05, 0.1, 0.02))
        tube_y(bm, 1.42, 1.5, 0.09, u=axis_u, segments=10)
        tube_y(bm, 1.5, 1.62, 0.075, u=axis_u, segments=8)                  # muzzle device
        bm_box(bm, Vector((0, 1.56, axis_u + 0.09)), (0.05, 0.04, 0.06))

    def stock(bm):
        for x in (-0.07, 0.07):                                              # telescoping rods
            bm_cylinder(bm, (x, -0.3, 0.43), (x, -0.82, 0.43), 0.03, segments=6)
        bm_cylinder(bm, (0, -0.3, 0.27), (0, -0.82, 0.27), 0.03, segments=6)
        bevel_box(bm, (0, -0.86, 0.33), (0.18, 0.08, 0.42), 0.025)          # butt pad

    def magazine(bm):
        bm_box(bm, Vector((0, 0.46, -0.07)), (0.13, 0.2, 0.5), mag_tilt)
        bm_box(bm, Vector((0, 0.5, -0.33)), (0.16, 0.24, 0.05), mag_tilt)  # base plate

    def foregrip(bm):
        bm_box(bm, Vector((0, 1.15, 0.19)), (0.16, 0.26, 0.06))              # rail clamp
        bevel_box(bm, (0, 1.15, 0.0), (0.13, 0.15, 0.36), 0.03)             # grip, u -0.18..0.18
        bevel_box(bm, (0, 1.15, -0.2), (0.16, 0.18, 0.05), 0.015)           # end cap

    def optic(bm):
        bm_box(bm, Vector((0, 0.27, 0.585)), (0.12, 0.34, 0.05))             # mount
        lens_y = 0.3
        bm_box(bm, Vector((0, lens_y, 0.86)), (0.24, 0.12, 0.04))            # hood
        bm_box(bm, Vector((0.105, lens_y, 0.73)), (0.03, 0.12, 0.26))
        bm_box(bm, Vector((-0.105, lens_y, 0.73)), (0.03, 0.12, 0.26))
        bm_box(bm, Vector((0, lens_y, 0.615)), (0.24, 0.12, 0.04))
        bm_box(bm, Vector((0, 0.15, 0.65)), (0.12, 0.1, 0.1))                # emitter

    def glow(bm):
        for x in (0.122, -0.122):
            bm_box(bm, Vector((x, 0.12, 0.3)), (0.012, 0.52, 0.035))          # receiver light strips
        for f in (0.95, 1.2):
            ring_y(bm, f, 0.137, 0.11, 0.035, u=axis_u)                       # shroud rings
        bm_box(bm, Vector((0.068, 0.46, -0.04)), (0.01, 0.08, 0.3), mag_tilt)  # cell window
        bm_box(bm, Vector((-0.068, 0.46, -0.04)), (0.01, 0.08, 0.3), mag_tilt)
        bm_box(bm, Vector(SIGHT_POINT), (0.03, 0.01, 0.03))                  # reticle

    parts = [
        part(p + "__Body", body, "gunmetal", col),
        part(p + "__Barrel", barrel, "polymer", col),
        part(p + "__Stock", stock, "polymer", col),
        part(p + "__Magazine", magazine, "polymer", col),
        part(p + "__Foregrip", foregrip, "polymer", col),
        part(p + "__Optic", optic, "polymer", col),
        part(p + "__Glow", glow, "glow_green", col),
    ]
    return parts + weapon_markers(p, col, (("Muzzle", (0, 1.62, axis_u)), ("Sight", SIGHT_POINT)))


def build_rail_rifle(col):
    p = "RailRifle"
    grip_tilt = Matrix.Rotation(math.radians(-16), 3, "X")
    mag_tilt = Matrix.Rotation(math.radians(8), 3, "X")
    axis_u = 0.36
    stock = [(-0.35, 0.5), (-0.62, 0.48), (-1.1, 0.42), (-1.13, 0.36), (-1.13, 0.02), (-1.02, -0.02),
             (-0.78, 0.16), (-0.35, 0.24)]

    def body(bm):
        bevel_box(bm, (0, 0.2, 0.36), (0.24, 1.1, 0.34), 0.03)               # receiver, f -0.35..0.75
        bm_box(bm, Vector((0, -0.02, 0.0)), (0.17, 0.22, 0.44), grip_tilt)   # pistol grip
        bm_box(bm, Vector((0, 0.1, 0.12)), (0.07, 0.3, 0.04))                # trigger guard
        bm_box(bm, Vector((0, 0.24, 0.16)), (0.07, 0.04, 0.1))
        bm_box(bm, Vector((0, 0.32, 0.55)), (0.1, 0.94, 0.04))               # top rail
        bm_box(bm, Vector((0.125, 0.3, 0.38)), (0.02, 0.3, 0.1))             # ejection port
        bm_cylinder(bm, (0.13, 0.05, 0.46), (0.22, 0.05, 0.46), 0.035, segments=6)  # bolt handle

    def handguard(bm):
        bevel_box(bm, (0, 1.35, axis_u), (0.26, 1.3, 0.3), 0.035)            # f 0.70..2.00, bottom u 0.21
        bm_box(bm, Vector((0, 1.35, 0.525)), (0.1, 1.2, 0.04))               # top rail
        for f in (0.95, 1.25, 1.55, 1.85):
            bm_box(bm, Vector((0.135, f, axis_u)), (0.015, 0.16, 0.12))
            bm_box(bm, Vector((-0.135, f, axis_u)), (0.015, 0.16, 0.12))

    def coils(bm):
        for i in range(5):
            tube_y(bm, 2.04 + 0.22 * i, 2.12 + 0.22 * i, 0.17, u=axis_u, segments=12)
        bm_box(bm, Vector((0, 2.5, axis_u + 0.17)), (0.07, 1.0, 0.04))      # spine over the coils

    def barrel(bm):
        bm_box(bm, Vector((0, 2.72, axis_u + 0.095)), (0.09, 1.44, 0.06))    # twin rails
        bm_box(bm, Vector((0, 2.72, axis_u - 0.095)), (0.09, 1.44, 0.06))
        tube_y(bm, 2.0, 3.3, 0.045, u=axis_u, segments=8)
        bevel_box(bm, (0, 3.4, axis_u), (0.2, 0.12, 0.3), 0.02)              # muzzle block

    def magazine(bm):
        bm_box(bm, Vector((0, 0.42, 0.02)), (0.16, 0.26, 0.38), mag_tilt)    # power cell
        bm_box(bm, Vector((0, 0.45, -0.19)), (0.19, 0.3, 0.05), mag_tilt)

    def scope(bm):
        u = SIGHT_POINT[2]
        tube_y(bm, 0.28, 0.5, 0.11, u=u, segments=12)                       # eyepiece (rear lens at f 0.28)
        tube_y(bm, 0.5, 1.32, 0.08, u=u, segments=12)                       # tube
        tube_y(bm, 1.32, 1.6, 0.085, u=u, segments=12, radius2=0.13)        # objective bell
        bm_cylinder(bm, (0, 0.9, u + 0.07), (0, 0.9, u + 0.16), 0.055, segments=8)   # turrets
        bm_cylinder(bm, (0.07, 0.9, u), (0.16, 0.9, u), 0.055, segments=8)
        for f in (0.6, 1.2):                                                  # mounts
            bm_box(bm, Vector((0, f, 0.6)), (0.1, 0.1, 0.1))

    def glow(bm):
        tube_y(bm, 2.0, 3.0, 0.11, u=axis_u, segments=10)                   # energy core between the coils
        for x in (0.122, -0.122):
            bm_box(bm, Vector((x, 0.05, 0.28)), (0.012, 0.5, 0.035))
        bm_box(bm, Vector((0.132, 1.35, 0.25)), (0.012, 0.9, 0.03))
        bm_box(bm, Vector((-0.132, 1.35, 0.25)), (0.012, 0.9, 0.03))
        bm_box(bm, Vector((0.082, 0.42, 0.02)), (0.01, 0.1, 0.26), mag_tilt)  # cell window
        bm_box(bm, Vector((-0.082, 0.42, 0.02)), (0.01, 0.1, 0.26), mag_tilt)
        tube_y(bm, 1.6, 1.61, 0.11, u=SIGHT_POINT[2], segments=12)          # front lens

    parts = [
        part(p + "__Body", body, "gunmetal", col),
        part(p + "__Barrel", barrel, "polymer", col),
        part(p + "__Coils", coils, "armortrim", col),
        part(p + "__Stock", lambda bm: bm_prism(bm, stock, "X", -0.1, 0.1), "polymer", col),
        part(p + "__Magazine", magazine, "polymer", col),
        part(p + "__Handguard", handguard, "gunmetal", col),
        part(p + "__Scope", scope, "polymer", col),
        part(p + "__Glow", glow, "glow_violet", col),
    ]
    return parts + weapon_markers(p, col, (("Muzzle", (0, 3.46, axis_u)), ("Sight", SIGHT_POINT)))


def build_rotary_cannon(col):
    p = "RotaryCannon"
    ax = CANNON_AXIS_U
    grip_tilt = Matrix.Rotation(math.radians(-12), 3, "X")
    hs, hf, hu = CANNON_HANDLE

    def body(bm):
        bevel_box(bm, (0, 0.27, 0.425), (0.6, 1.44, 0.65), 0.06)             # receiver, f -0.45..0.99
        bevel_box(bm, (0, -0.5, 0.44), (0.5, 0.1, 0.52), 0.03)               # back plate
        tube_y(bm, 0.95, 1.15, 0.34, u=ax, segments=12)                     # front collar
        bevel_box(bm, (0.36, 0.45, 0.45), (0.14, 0.72, 0.42), 0.04)          # motor housing (right side)
        bm_box(bm, Vector((0, -0.02, -0.02)), (0.18, 0.24, 0.46), grip_tilt)  # rear pistol grip
        bm_box(bm, Vector((0, 0.13, 0.08)), (0.08, 0.28, 0.04))              # trigger guard
        for f in (-0.15, 0.05, 0.25, 0.45, 0.65):                            # heat-sink ribs
            bm_box(bm, Vector((0, f, 0.78)), (0.44, 0.07, 0.08))

    def handle(bm):
        tube_y(bm, hf - 0.33, hf + 0.33, 0.075, s=hs, u=hu, segments=8)    # side handle bar
        for f in (hf - 0.27, hf + 0.27):                                     # brackets to the body side
            bevel_box(bm, (hs + 0.14, f, hu), (0.28, 0.1, 0.12), 0.02)
        for f in (hf - 0.36, hf + 0.36):                                     # end caps
            tube_y(bm, f - 0.03, f + 0.03, 0.095, s=hs, u=hu, segments=8)

    def barrels(bm):
        r = 0.17
        for i in range(6):
            a = 2 * math.pi * i / 6 + math.pi / 6
            tube_y(bm, 1.1, 3.62, 0.055, s=r * math.cos(a), u=ax + r * math.sin(a), segments=8)
        tube_y(bm, 1.1, 3.5, 0.09, u=ax, segments=8)                        # hub
        tube_y(bm, 2.22, 2.34, 0.26, u=ax, segments=12)                     # clamps
        tube_y(bm, 3.36, 3.48, 0.255, u=ax, segments=12)

    def drum(bm):
        bm_cylinder(bm, (-0.2, 0.75, -0.12), (0.3, 0.75, -0.12), 0.36, segments=16)   # axis along s
        bm_cylinder(bm, (-0.24, 0.75, -0.12), (-0.2, 0.75, -0.12), 0.28, segments=16)  # lid
        bm_box(bm, Vector((-0.25, 0.75, 0.1)), (0.04, 0.12, 0.08))           # latch
        bevel_box(bm, (0.05, 0.75, 0.2), (0.3, 0.32, 0.2), 0.03)             # feed into the receiver

    def glow(bm):
        for x in (0.305, -0.305):
            bm_box(bm, Vector((x, 0.2, 0.3)), (0.012, 0.9, 0.04))             # side strips
        tube_y(bm, 1.15, 1.17, 0.3, u=ax, segments=12)                      # collar face behind the barrels
        bm_box(bm, Vector((0.435, 0.45, 0.45)), (0.012, 0.5, 0.06))          # motor vent
        bm_box(bm, Vector((-0.245, 0.75, -0.12)), (0.01, 0.3, 0.05))         # drum counter
        bm_box(bm, Vector((hs, hf, hu + 0.08)), (0.05, 0.4, 0.012))         # handle trigger strip

    parts = [
        part(p + "__Body", body, "gunmetal", col),
        part(p + "__Barrels", barrels, "polymer", col),
        part(p + "__Drum", drum, "armortrim", col),
        part(p + "__Handle", handle, "polymer", col),
        part(p + "__Glow", glow, "glow_amber", col),
    ]
    return parts + weapon_markers(p, col, (("Muzzle", (0, 3.62, ax)), ("Spin", (0, 2.3, ax))))


def build_med_canister(col):
    """Thrown like the Grenade: origin at the centre, upright along Z, no markers."""
    p = "MedCanister"

    def body(bm):
        bm_cylinder(bm, (0, 0, -0.36), (0, 0, 0.36), 0.19, segments=12)
        for z in (-0.4, 0.4):
            bm_cylinder(bm, (0, 0, z - 0.06), (0, 0, z + 0.06), 0.22, segments=8)        # end caps
        bm_cylinder(bm, (0, 0, 0.46), (0, 0, 0.53), 0.1, segments=8)                    # nozzle
        for i in range(4):                                                               # ribs
            a = math.pi / 4 + i * math.pi / 2
            bm_box(bm, Vector((0.19 * math.cos(a), 0.19 * math.sin(a), 0)), (0.06, 0.06, 0.6),
                   Matrix.Rotation(a, 3, "Z"))

    def glow(bm):
        bm_cylinder(bm, (0, 0, -0.05), (0, 0, 0.05), 0.2, segments=12)                  # band
        for y in (-0.2, 0.2):
            plus_sign(bm, (0, y, 0.2), 0.16, 0.05, 0.02)
        bm_cylinder(bm, (0, 0, 0.53), (0, 0, 0.55), 0.06, segments=8)                   # nozzle light

    return [part(p + "__Body", body, "lightplate", col), part(p + "__Glow", glow, "glow_green", col)]


def build_med_station(col):
    """Deployable healing pylon, ~3.5 tall, origin at the bottom centre, front towards +Y."""
    p = "MedStation"

    def base(bm):
        bm_cylinder(bm, (0, 0, 0), (0, 0, 0.25), 1.1, segments=8)
        bm_cylinder(bm, (0, 0, 0.25), (0, 0, 0.4), 0.85, segments=8)
        for i in range(4):
            a = math.pi / 4 + i * math.pi / 2
            bevel_box(bm, (1.05 * math.cos(a), 1.05 * math.sin(a), 0.12), (0.4, 0.4, 0.24), 0.03)

    def pylon(bm):
        bevel_box(bm, (0, 0, 1.55), (0.6, 0.6, 2.3), 0.06)                  # column 0.40..2.70
        for i in range(4):                                                    # fins on the corners
            a = math.pi / 4 + i * math.pi / 2
            bm_box(bm, Vector((0.42 * math.cos(a), 0.42 * math.sin(a), 1.4)), (0.06, 0.34, 1.7),
                   Matrix.Rotation(a + math.pi / 2, 3, "Z"))
        bm_cylinder(bm, (0, 0, 2.7), (0, 0, 2.85), 0.42, segments=8)        # top cap
        bm_cylinder(bm, (0, 0, 2.85), (0, 0, 2.95), 0.2, segments=8)

    def emitter(bm):
        ring(bm, (0, 0), 0.55, 0.43, 3.0, 3.1, n=24)                         # floating halo
        bm_cylinder(bm, (0, 0, 2.98), (0, 0, 3.22), 0.04, segments=6, radius2=0.22)   # core crystal
        bm_cylinder(bm, (0, 0, 3.22), (0, 0, 3.5), 0.22, segments=6, radius2=0.02)

    def glow(bm):
        # Heartbeat line on the front and back faces, a green plus on the sides, a ring on the base.
        beat = [(-0.24, 1.6), (-0.1, 1.6), (-0.05, 1.75), (0.02, 1.38), (0.08, 1.85), (0.13, 1.6), (0.24, 1.6)]
        for y in (0.31, -0.31):
            polyline(bm, [Vector((x, y, z)) for x, z in beat], 0.025)
        for x in (0.31, -0.31):
            plus_sign(bm, (x, 0, 1.75), 0.34, 0.1, 0.02, axis="X")
        ring(bm, (0, 0), 0.75, 0.66, 0.4, 0.42, n=24)
        for z in (0.7, 2.45):
            for i in range(4):
                a = i * math.pi / 2
                bm_box(bm, Vector((0.31 * math.cos(a), 0.31 * math.sin(a), z)), (0.2, 0.2, 0.04),
                       Matrix.Rotation(a, 3, "Z"))

    return [
        part(p + "__Base", base, "armortrim", col),
        part(p + "__Pylon", pylon, "lightplate", col),
        part(p + "__Emitter", emitter, "glow_green", col),
        part(p + "__Glow", glow, "glow_green", col),
    ]


def build_shock_mine(col):
    """Deployable disc mine, 1.6 across, 0.4 tall, origin at the bottom centre."""
    p = "ShockMine"

    def body(bm):
        bm_cylinder(bm, (0, 0, 0), (0, 0, 0.16), 0.8, segments=16)
        bm_cylinder(bm, (0, 0, 0.16), (0, 0, 0.22), 0.8, segments=16, radius2=0.68)
        bm_cylinder(bm, (0, 0, 0.22), (0, 0, 0.32), 0.34, segments=12)
        bm_cylinder(bm, (0, 0, 0.32), (0, 0, 0.38), 0.34, segments=12, radius2=0.2)
        for i in range(6):                                                     # electrodes on the rim
            a = 2 * math.pi * i / 6
            bevel_box(bm, (0.7 * math.cos(a), 0.7 * math.sin(a), 0.24), (0.12, 0.12, 0.16), 0.02,
                      Matrix.Rotation(a, 3, "Z"))

    def glow(bm):
        ring(bm, (0, 0), 0.6, 0.5, 0.2, 0.235, n=24)
        bm_cylinder(bm, (0, 0, 0.38), (0, 0, 0.4), 0.12, segments=8)
        for i in range(6):
            a = 2 * math.pi * i / 6
            bm_box(bm, Vector((0.7 * math.cos(a), 0.7 * math.sin(a), 0.33)), (0.06, 0.06, 0.03))

    return [part(p + "__Body", body, "gunmetal", col), part(p + "__Glow", glow, "glow_violet", col)]


def build_barrier_wall(col):
    """Deployable energy wall: ~12 wide (X) x 7 tall x 1 deep, origin at the bottom centre, front +Y."""
    p = "BarrierWall"
    px = 5.6

    def post(side):
        x = px * side

        def build(bm):
            bevel_box(bm, (x, 0, 0.2), (1.2, 1.1, 0.4), 0.05)                 # foot
            bevel_box(bm, (x, 0, 3.6), (0.7, 0.7, 6.4), 0.05)                 # column 0.4..6.8
            bevel_box(bm, (x, 0, 6.9), (0.9, 0.9, 0.2), 0.04)                 # cap
            bevel_box(bm, (x - 0.44 * side, 0, 3.6), (0.18, 0.4, 6.0), 0.03)  # emitter rail facing the field
            for z in (1.2, 3.6, 6.0):
                bevel_box(bm, (x + 0.1 * side, 0, z), (0.9, 0.85, 0.18), 0.03)   # collars
        return build

    def field(bm):
        bm_box(bm, Vector((0, 0, 3.55)), (10.5, 0.12, 6.3))                   # x -5.25..5.25, z 0.4..6.7

    def glow(bm):
        for side in (-1, 1):
            x = px * side
            bm_box(bm, Vector((x - 0.54 * side, 0, 3.6)), (0.03, 0.26, 5.8))  # emitter strip
            for y in (0.355, -0.355):
                bm_box(bm, Vector((x, y, 3.6)), (0.14, 0.02, 4.4))            # front / back light strips
            bm_cylinder(bm, (x, 0, 7.0), (x, 0, 7.08), 0.22, segments=8)       # beacon
        for z in (0.45, 6.65):                                                 # field edges
            bm_box(bm, Vector((0, 0, z)), (10.4, 0.16, 0.06))

    return [
        part(p + "__Post_L", post(-1), "gunmetal", col),
        part(p + "__Post_R", post(1), "gunmetal", col),
        part(p + "__Field", field, "field", col),
        part(p + "__Glow", glow, "glow_amber", col),
    ]


# Wrist computer on the Medic's and Marksman's right gauntlet: on the inner face of the forearm (it faces
# up in Commando_Hold), where Tech_Pulse's left hand taps. Roblox coords, rest pose.
WRIST_DEVICE = ((0.885, 2.32, -0.06), (0.1, 0.34, 0.46))


def build_class_armor(hero):
    """Armor_Medic / Armor_Marksman / Armor_Juggernaut: same piece names as Armor_Commando."""
    accent = ACCENT[hero]
    medic, marksman, jugg = hero == "Medic", hero == "Marksman", hero == "Juggernaut"
    plate = "lightplate" if medic else "armor"

    def builder(col):
        p = "Armor_" + hero
        objs = []

        def add(part_name, build, key):
            objs.append(part(p + "__" + part_name, build, key, col))

        # --- helmet (head 1.2 cube at y 4.0..5.2) -------------------------------------------------
        def helmet(bm):
            if medic:
                rbox(bm, (0, 4.62, 0.03), (1.36, 1.32, 1.36), 0.16)            # rounded shell
                rbox(bm, (0, 5.06, -0.6), (1.22, 0.14, 0.16), 0.05)            # brow
                rbox(bm, (0, 4.2, -0.6), (0.9, 0.2, 0.16), 0.05)               # chin guard
                for s in (-1, 1):
                    bm_cylinder(bm, rb((0.66 * s, 4.6, 0.05)), rb((0.76 * s, 4.6, 0.05)), 0.3, segments=12)
                rbox(bm, (0, 5.3, 0.12), (0.34, 0.06, 0.9), 0.02)              # top ridge
            elif marksman:
                rbox(bm, (0, 4.64, 0.1), (1.46, 1.38, 1.46), 0.22)             # hood over the helmet
                rbox(bm, (0, 4.12, 0.62), (1.34, 0.5, 0.36), 0.12)             # drape over the neck
                rbox(bm, (0, 5.22, -0.6), (1.4, 0.18, 0.34), 0.06)             # hood peak over the visor
                for s in (-1, 1):
                    rbox(bm, (0.64 * s, 4.58, -0.6), (0.2, 1.1, 0.3), 0.05)    # hood sides
                rbox(bm, (0, 4.5, -0.66), (1.12, 0.84, 0.12), 0.05)            # helmet mask (covers the face)
                rbox(bm, (0.3, 4.8, -0.78), (0.34, 0.3, 0.16), 0.03)           # rangefinder over the right eye
                bm_cylinder(bm, rb((0.3, 4.8, -0.84)), rb((0.3, 4.8, -0.98)), 0.11, segments=12)
                rbox(bm, (0.56, 4.86, -0.62), (0.12, 0.08, 0.36), 0.02)        # its arm to the hood
            else:
                rbox(bm, (0, 4.64, 0.0), (1.5, 1.44, 1.5), 0.12)               # heavy shell
                rbox(bm, (0, 4.45, -0.76), (1.32, 0.9, 0.2), 0.06)             # thick face plate
                rbox(bm, (0, 5.38, 0.05), (0.32, 0.14, 1.36), 0.04)            # crest
                rbox(bm, (0, 4.15, 0.62), (1.36, 0.42, 0.32), 0.06)            # neck guard
                for s in (-1, 1):
                    rbox(bm, (0.78 * s, 4.6, -0.05), (0.14, 0.86, 1.1), 0.04)  # side plates
                    rbox(bm, (0.42 * s, 4.18, -0.84), (0.22, 0.3, 0.1), 0.03)  # jaw vents

        def visor(bm):
            if medic:
                rbox(bm, (0, 4.66, -0.69), (1.0, 0.52, 0.06), 0.1)             # full visor
                plus_sign(bm, rb((0.77, 4.62, 0.05)), 0.26, 0.08, 0.02, axis="X")
            elif marksman:
                rbox(bm, (-0.16, 4.8, -0.73), (0.56, 0.09, 0.05), 0.01)        # visor slit (left eye)
                bm_cylinder(bm, rb((0.3, 4.8, -0.98)), rb((0.3, 4.8, -1.0)), 0.08, segments=12)  # lens
                rbox(bm, (0.38, 4.96, -0.8), (0.06, 0.02, 0.06), 0.0)          # status light on top
            else:
                rbox(bm, (0, 4.76, -0.87), (0.96, 0.08, 0.06), 0.01)           # slit
                for s in (-1, 1):
                    rbox(bm, (0.42 * s, 4.18, -0.9), (0.12, 0.05, 0.03), 0.0)  # jaw vent lights

        add("Head", helmet, "cloth" if marksman else plate)
        add("Glow_Head", visor, accent)

        # --- chest (upper torso 2 x 1.6 x 1 at y 2.4..4.0) ------------------------------------------
        def chest(bm):
            if jugg:
                rbox(bm, (0, 3.22, 0), (2.12, 1.56, 1.3), 0.08)                 # shell
                rbox(bm, (0, 3.32, -0.7), (1.9, 1.26, 0.3), 0.08)              # thick front plate
                rbox(bm, (0, 3.32, 0.68), (1.8, 1.2, 0.2), 0.06)
                rbox(bm, (0, 3.98, 0), (1.6, 0.26, 1.3), 0.08)                 # big collar
                for y in (2.66, 2.92):
                    rbox(bm, (0, y, -0.8), (1.3, 0.22, 0.14), 0.04)            # abdominal plates
                rbox(bm, (0, 3.25, 0.95), (1.5, 1.3, 0.45), 0.08)              # power pack
                for x in (-0.45, 0.45):
                    bm_cylinder(bm, rb((x, 3.95, 1.0)), rb((x, 4.25, 1.0)), 0.12, segments=8)  # exhausts
            elif medic:
                rbox(bm, (0, 3.22, 0), (2.04, 1.5, 1.14), 0.08)
                rbox(bm, (0, 3.34, -0.6), (1.76, 1.1, 0.16), 0.1)              # rounded front plate
                rbox(bm, (0, 3.3, 0.6), (1.7, 1.1, 0.12), 0.05)
                rbox(bm, (0, 3.95, 0), (1.3, 0.16, 1.1), 0.05)
                rbox(bm, (0, 3.22, 0.85), (1.3, 1.1, 0.38), 0.1)               # med pack
                for x in (-0.42, 0.42):
                    bm_cylinder(bm, rb((x, 2.75, 1.04)), rb((x, 3.65, 1.04)), 0.13, segments=8)   # canisters
            else:
                rbox(bm, (0, 3.22, 0), (2.02, 1.48, 1.1), 0.07)
                rbox(bm, (0, 3.36, -0.58), (1.6, 1.0, 0.1), 0.05)              # slim front plate
                rbox(bm, (0, 3.95, 0), (1.24, 0.14, 1.06), 0.05)
                strap = Matrix.Rotation(math.radians(38), 3, "Y")           # bandolier, right shoulder to left hip
                bevel_box(bm, rb((0.05, 3.2, -0.66)), (0.24, 0.06, 1.9), 0.02, strap)
                for x, y in ((0.32, 3.62), (-0.04, 3.17), (-0.4, 2.72)):
                    rbox(bm, (x, y, -0.72), (0.26, 0.3, 0.14), 0.03)           # rifle-cell pouches
                rbox(bm, (0, 3.25, 0.68), (1.0, 0.9, 0.22), 0.06)              # slim back unit
                bm_cylinder(bm, rb((-0.38, 3.7, 0.72)), rb((-0.46, 4.45, 0.78)), 0.025, segments=4)  # antenna

        def chest_glow(bm):
            if jugg:
                rbox(bm, (0, 3.5, -0.86), (0.6, 0.12, 0.04), 0.01)
                rbox(bm, (0, 3.32, -0.86), (0.3, 0.12, 0.04), 0.01)
                for x in (-0.45, 0.45):
                    rbox(bm, (x, 3.2, 1.18), (0.1, 0.8, 0.04), 0.01)
            elif medic:
                plus_sign(bm, rb((-0.48, 3.62, -0.69)), 0.3, 0.09, 0.03)
                for x in (-0.42, 0.42):
                    bm_cylinder(bm, rb((x, 2.95, 1.04)), rb((x, 3.45, 1.04)), 0.135, segments=8)
            else:
                rbox(bm, (0.32, 3.62, -0.8), (0.16, 0.04, 0.02), 0.0)
                rbox(bm, (-0.04, 3.17, -0.8), (0.16, 0.04, 0.02), 0.0)
                rbox(bm, (-0.4, 2.72, -0.8), (0.16, 0.04, 0.02), 0.0)
                for x in (-0.3, 0.3):
                    rbox(bm, (x, 3.25, 0.8), (0.08, 0.55, 0.04), 0.01)

        add("UpperTorso", chest, plate)
        add("Glow_UpperTorso", chest_glow, accent)

        def belt(bm):
            if jugg:
                rbox(bm, (0, 2.22, 0), (2.1, 0.4, 1.2), 0.05)
                for s in (-1, 1):
                    rbox(bm, (0.5 * s, 1.86, -0.62), (0.9, 0.56, 0.14), 0.04)  # big tassets
                    rbox(bm, (0.96 * s, 1.95, 0), (0.14, 0.5, 0.9), 0.04)      # hip plates
                rbox(bm, (0, 1.95, 0.6), (1.6, 0.45, 0.14), 0.04)
            else:
                rbox(bm, (0, 2.22, 0), (2.04, 0.36, 1.08), 0.04)
                for s in (-1, 1):
                    rbox(bm, (0.78 * s, 2.18, -0.42), (0.36, 0.34, 0.26), 0.04)  # pouches
                if medic:
                    rbox(bm, (0, 2.18, 0.6), (0.6, 0.34, 0.2), 0.04)
                else:
                    rbox(bm, (0.5, 1.95, -0.56), (0.7, 0.36, 0.08), 0.02)

        add("LowerTorso", belt, "armortrim" if jugg else "armor")

        for side in (1, -1):
            name, s = side_parts(side)
            cx = 1.5 * s

            def pauldron(bm, s=s, cx=cx):
                if jugg:
                    rbox(bm, (cx, 3.36, 0), (1.14, 1.0, 1.14), 0.05)                    # sleeve
                    rbox(bm, (cx + 0.12 * s, 3.86, 0), (1.42, 0.4, 1.36), 0.1)          # pauldron
                    rbox(bm, (cx + 0.12 * s, 4.12, 0), (1.2, 0.22, 1.16), 0.08)         # second layer
                    rbox(bm, (cx + 0.66 * s, 3.5, 0), (0.22, 0.8, 1.3), 0.06)           # outer plate
                    rbox(bm, (cx + 0.12 * s, 3.6, -0.66), (1.1, 0.3, 0.12), 0.04)       # front lip
                elif medic:
                    rbox(bm, (cx, 3.36, 0), (1.08, 0.98, 1.08), 0.05)
                    rbox(bm, (cx + 0.05 * s, 3.87, 0), (1.14, 0.34, 1.12), 0.12)      # top reaches y 4.04
                    rbox(bm, (cx + 0.5 * s, 3.52, 0), (0.16, 0.46, 1.0), 0.06)
                else:
                    rbox(bm, (cx, 3.36, 0), (1.06, 0.98, 1.06), 0.04)
                    rbox(bm, (cx + 0.04 * s, 3.88, 0), (1.08, 0.3, 1.06), 0.06)       # top reaches y 4.03

            def gauntlet(bm, s=s, cx=cx):
                w = 1.24 if jugg else (1.12 if medic else 1.08)
                rbox(bm, (cx, 2.45, 0), (w, 0.84, w), 0.06)
                rbox(bm, (cx + (w / 2 + 0.02) * s, 2.5, 0), (0.08, 0.5, 0.6), 0.02)
                if jugg:
                    rbox(bm, (cx, 2.8, 0), (1.32, 0.16, 1.32), 0.04)                    # cuff
                if s > 0 and not jugg:
                    c, sz = WRIST_DEVICE
                    rbox(bm, c, sz, 0.02)                                                # wrist computer

            def gauntlet_glow(bm, s=s, cx=cx):
                w = 1.24 if jugg else (1.12 if medic else 1.08)
                rbox(bm, (cx + (w / 2 + 0.07) * s, 2.5, 0), (0.04, 0.4, 0.14), 0.01)
                if s > 0 and not jugg:
                    c, sz = WRIST_DEVICE
                    rbox(bm, (c[0] - sz[0] / 2 - 0.005, c[1] + 0.02, c[2]), (0.012, sz[1] - 0.1, sz[2] - 0.12), 0.0)

            def thigh(bm, s=s):
                inner, outer = 0.03 * s, (1.1 if jugg else 1.04) * s
                rbox(bm, ((inner + outer) / 2, 1.6, 0), (abs(outer - inner), 0.72, 1.16 if jugg else 1.1), 0.05)
                if marksman and s > 0:
                    rbox(bm, (1.08, 1.55, 0.05), (0.16, 0.5, 0.5), 0.03)                # thigh pouch
                if jugg:
                    rbox(bm, ((inner + outer) / 2, 1.72, -0.62), (0.8, 0.4, 0.12), 0.04)

            def greave(bm, s=s):
                inner, outer = 0.03 * s, (1.1 if jugg else 1.04) * s
                rbox(bm, ((inner + outer) / 2, 0.68, 0), (abs(outer - inner), 0.72, 1.16 if jugg else 1.1), 0.05)
                pad = (0.74, 0.44, 0.24) if jugg else (0.62, 0.34, 0.16)
                rbox(bm, (0.5 * s, 1.12, -0.6), pad, 0.06)                              # knee pad
                if jugg:
                    rbox(bm, (0.5 * s, 0.55, -0.62), (0.7, 0.5, 0.12), 0.04)            # shin plate

            add(name + "UpperArm", pauldron, plate)
            add(name + "LowerArm", gauntlet, "armor")
            add("Glow_" + name + "LowerArm", gauntlet_glow, accent)
            add(name + "UpperLeg", thigh, "armortrim" if jugg else "armor")
            add(name + "LowerLeg", greave, plate)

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
    # Medic / Marksman / Juggernaut
    "PulseSMG": build_pulse_smg,
    "RailRifle": build_rail_rifle,
    "RotaryCannon": build_rotary_cannon,
    "MedCanister": build_med_canister,
    "MedStation": build_med_station,
    "ShockMine": build_shock_mine,
    "BarrierWall": build_barrier_wall,
    "Armor_Medic": build_class_armor("Medic"),
    "Armor_Marksman": build_class_armor("Marksman"),
    "Armor_Juggernaut": build_class_armor("Juggernaut"),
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
    "PulseSMG": ["Body", "Barrel", "Stock", "Magazine", "Foregrip", "Optic", "Glow"],
    "RailRifle": ["Body", "Barrel", "Coils", "Stock", "Magazine", "Handguard", "Scope", "Glow"],
    "RotaryCannon": ["Body", "Barrels", "Drum", "Handle", "Glow"],
    "MedCanister": ["Body", "Glow"],
    "MedStation": ["Base", "Pylon", "Emitter", "Glow"],
    "ShockMine": ["Body", "Glow"],
    "BarrierWall": ["Post_L", "Post_R", "Field", "Glow"],
    "Armor_Medic": ARMOR_PARTS,
    "Armor_Marksman": ARMOR_PARTS,
    "Armor_Juggernaut": ARMOR_PARTS,
}
NEW_MARKERS = {"PlasmaBuster", "AssaultRifle", "ArcAxe", "Armor_Vanguard", "Armor_Commando", "Armor_Ravager",
               "PulseSMG", "RailRifle", "RotaryCannon", "Armor_Medic", "Armor_Marksman", "Armor_Juggernaut"}

props.BUILDERS.update(NEW_BUILDERS)
props.PROP_PARTS.update(NEW_PARTS)
props.HAS_MARKERS.update(NEW_MARKERS)
props.MARKER_NAMES = MARKER_NAMES
