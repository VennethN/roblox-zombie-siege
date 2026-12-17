"""Model the weapons and props listed in docs/ASSET_CONTRACT.md.

Modelling frame for every prop with markers:
  * `Grip` at the origin,
  * `Fwd`  = Blender +Y (one stud from Grip),
  * `Up`   = Blender +Z (one stud from Grip).
Objects are named "<Prop>__<Part>" in the .blend so several props can share
part names; the FBX exporter strips the prefix.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import common as C
from rig import get_material

PROP_COLLECTION = "Props"

COLORS = {
    "steel": ((0.70, 0.72, 0.76), 0.4, 0.35),
    "darksteel": ((0.30, 0.32, 0.35), 0.45, 0.3),
    "leather": ((0.30, 0.18, 0.10), 0.8, 0.0),
    "wood": ((0.45, 0.28, 0.14), 0.7, 0.0),
    "brass": ((0.80, 0.60, 0.22), 0.4, 0.4),
    "black": ((0.08, 0.08, 0.09), 0.5, 0.2),
    "teal": ((0.10, 0.85, 0.80), 0.3, 0.0),
    "blue": ((0.10, 0.25, 0.65), 0.5, 0.0),
    "gold": ((0.95, 0.75, 0.20), 0.35, 0.4),
    "green": ((0.12, 0.58, 0.30), 0.5, 0.0),
    "white": ((0.95, 0.95, 0.95), 0.5, 0.0),
    "olive": ((0.33, 0.38, 0.20), 0.6, 0.0),
    "orange": ((0.95, 0.52, 0.10), 0.45, 0.0),
    "glass": ((0.55, 0.80, 0.95), 0.1, 0.0),
    "crystal": ((0.20, 0.95, 1.00), 0.1, 0.0),
    "marker": ((1.00, 0.00, 1.00), 0.5, 0.0),
}


def mat(key):
    color, rough, metal = COLORS[key]
    emission = color if key in ("crystal", "teal") else None
    return get_material("prop_" + key, color, roughness=rough, metallic=metal, emission=emission)


# ---------------------------------------------------------------------------
# bmesh helpers (all coordinates in the prop's modelling frame, Blender axes)
# ---------------------------------------------------------------------------

def bm_box(bm, center, size, rot=None):
    geom = bmesh.ops.create_cube(bm, size=1.0)
    verts = geom["verts"]
    m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    if rot is not None:
        m = rot.to_4x4() @ m
    m = Matrix.Translation(center) @ m
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    return verts


def bm_cylinder(bm, p0, p1, radius, segments=8, radius2=None):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    length = axis.length
    geom = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments,
        radius1=radius, radius2=radius if radius2 is None else radius2, depth=length,
    )
    verts = geom["verts"]
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    m = Matrix.Translation((p0 + p1) / 2) @ rot
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    return verts


def bm_prism(bm, outline, axis, t0, t1):
    """Extrude a 2D polygon. axis 'X': outline is (y, z), extruded along X from t0 to t1.
    axis 'Y': outline is (x, z), extruded along Y."""
    def to3(p, t):
        if axis == "X":
            return Vector((t, p[0], p[1]))
        return Vector((p[0], t, p[1]))

    v0 = [bm.verts.new(to3(p, t0)) for p in outline]
    v1 = [bm.verts.new(to3(p, t1)) for p in outline]
    n = len(outline)
    bm.faces.new(list(reversed(v0)))
    bm.faces.new(v1)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((v0[i], v0[j], v1[j], v1[i]))
    return v0 + v1


def bm_sphere(bm, center, radius, scale=(1, 1, 1), subdiv=2):
    geom = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    m = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=geom["verts"])


def finish(name, build, material_key, collection):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    build(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat(material_key))
    collection.objects.link(obj)
    return obj


def add_markers(prop, collection):
    objs = []
    for marker, pos in (("Grip", (0, 0, 0)), ("Fwd", (0, 1, 0)), ("Up", (0, 0, 1))):
        objs.append(finish("%s__%s" % (prop, marker),
                           lambda bm, p=pos: bm_box(bm, Vector(p), (0.12, 0.12, 0.12)), "marker", collection))
    return objs


def octagon(radius, n=8, phase=math.pi / 8):
    return [(radius * math.cos(phase + 2 * math.pi * i / n), radius * math.sin(phase + 2 * math.pi * i / n))
            for i in range(n)]


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------

def build_buster_sword(col):
    p = "BusterSword"
    blade = [(0.75, -0.55), (0.75, 0.55), (4.75, 0.55), (5.30, -0.05), (5.05, -0.55)]
    parts = [
        finish(p + "__Blade", lambda bm: bm_prism(bm, blade, "X", -0.09, 0.09), "steel", col),
        finish(p + "__Guard", lambda bm: bm_box(bm, Vector((0, 0.62, 0.05)), (0.36, 0.26, 1.6)), "brass", col),
        finish(p + "__Grip_Wrap", lambda bm: bm_cylinder(bm, (0, -0.5, 0), (0, 0.5, 0), 0.13), "leather", col),
        finish(p + "__Pommel", lambda bm: bm_box(bm, Vector((0, -0.62, 0)), (0.34, 0.26, 0.34)), "brass", col),
    ]
    return parts + add_markers(p, col)


def build_pistol(col):
    p = "Pistol"
    tilt = Matrix.Rotation(math.radians(-15), 3, "X")

    def frame(bm):
        bm_box(bm, Vector((0, 0.28, 0.28)), (0.2, 0.95, 0.18))
        # trigger guard
        bm_box(bm, Vector((0, 0.18, 0.12)), (0.12, 0.32, 0.05))
        bm_box(bm, Vector((0, 0.33, 0.19)), (0.12, 0.05, 0.16))

    parts = [
        finish(p + "__Slide", lambda bm: bm_box(bm, Vector((0, 0.32, 0.46)), (0.24, 1.15, 0.2)), "darksteel", col),
        finish(p + "__Frame", frame, "black", col),
        finish(p + "__Handle", lambda bm: bm_box(bm, Vector((0, -0.08, -0.02)), (0.22, 0.3, 0.62), tilt), "wood", col),
        finish(p + "__Accent", lambda bm: bm_box(bm, Vector((0, 0.36, 0.46)), (0.26, 0.75, 0.05)), "teal", col),
    ]
    return parts + add_markers(p, col)


def build_battle_axe(col):
    p = "BattleAxe"
    head = [(1.58, 0.12), (1.94, 0.12), (1.98, -0.25), (2.25, -0.78), (2.02, -0.95),
            (1.50, -0.95), (1.25, -0.78), (1.54, -0.25)]

    def head_build(bm):
        bm_prism(bm, head, "X", -0.07, 0.07)
        bm_box(bm, Vector((0, 1.76, 0.24)), (0.12, 0.26, 0.26))  # back spike

    parts = [
        finish(p + "__Handle", lambda bm: bm_cylinder(bm, (0, -0.6, 0), (0, 2.0, 0), 0.1), "wood", col),
        finish(p + "__Head", head_build, "steel", col),
        finish(p + "__Wrap", lambda bm: bm_cylinder(bm, (0, -0.35, 0), (0, 0.35, 0), 0.125), "leather", col),
    ]
    return parts + add_markers(p, col)


def build_rifle(col):
    p = "Rifle"
    tilt = Matrix.Rotation(math.radians(-12), 3, "X")
    stock = [(-0.25, 0.42), (-1.3, 0.40), (-1.3, -0.05), (-0.95, 0.05), (-0.25, 0.22)]

    def body(bm):
        bm_box(bm, Vector((0, 0.35, 0.33)), (0.22, 1.2, 0.3))     # receiver
        bm_box(bm, Vector((0, 1.2, 0.33)), (0.24, 0.65, 0.22))    # handguard
        bm_box(bm, Vector((0, -0.02, 0.0)), (0.18, 0.26, 0.5), tilt)  # pistol grip
        bm_box(bm, Vector((0, 0.3, 0.55)), (0.08, 0.5, 0.1))      # sight rail

    parts = [
        finish(p + "__Stock", lambda bm: bm_prism(bm, stock, "X", -0.1, 0.1), "wood", col),
        finish(p + "__Body", body, "darksteel", col),
        finish(p + "__Barrel", lambda bm: bm_cylinder(bm, (0, 1.4, 0.36), (0, 2.1, 0.36), 0.065), "black", col),
        finish(p + "__Magazine", lambda bm: bm_box(bm, Vector((0, 0.6, 0.0)), (0.15, 0.22, 0.45),
                                                    Matrix.Rotation(math.radians(10), 3, "X")), "black", col),
    ]
    return parts + add_markers(p, col)


def build_knight_sword(col):
    p = "KnightSword"
    blade = [(0.42, -0.16), (0.42, 0.16), (2.55, 0.16), (2.85, 0.0), (2.55, -0.16)]
    parts = [
        finish(p + "__Blade", lambda bm: bm_prism(bm, blade, "X", -0.05, 0.05), "steel", col),
        finish(p + "__Guard", lambda bm: bm_box(bm, Vector((0, 0.36, 0)), (0.2, 0.12, 0.9)), "brass", col),
        finish(p + "__Grip_Wrap", lambda bm: bm_cylinder(bm, (0, -0.25, 0), (0, 0.3, 0), 0.09), "leather", col),
        finish(p + "__Pommel", lambda bm: bm_sphere(bm, Vector((0, -0.32, 0)), 0.12, subdiv=1), "brass", col),
    ]
    return parts + add_markers(p, col)


def build_knight_shield(col):
    p = "KnightShield"
    # Heater shield outline in (x, z); front face towards +Y, top towards +Z.
    outline = [(-1.1, 1.2), (1.1, 1.2), (1.1, -0.1), (0.85, -0.85), (0.4, -1.35), (0.0, -1.6),
               (-0.4, -1.35), (-0.85, -0.85), (-1.1, -0.1)]
    rim = [(x * 1.07, z * 1.05 + (0.02 if z > 0 else -0.03)) for x, z in outline]
    emblem = [(0.0, 0.75), (0.42, 0.05), (0.0, -0.65), (-0.42, 0.05)]

    def handle(bm):
        bm_box(bm, Vector((0, 0.05, 0)), (0.5, 0.1, 0.12))
    parts = [
        finish(p + "__Face", lambda bm: bm_prism(bm, outline, "Y", 0.22, 0.42), "blue", col),
        finish(p + "__Rim", lambda bm: (bm_prism(bm, rim, "Y", 0.18, 0.40), handle(bm)), "steel", col),
        finish(p + "__Emblem", lambda bm: bm_prism(bm, emblem, "Y", 0.41, 0.46), "gold", col),
    ]
    return parts + add_markers(p, col)


def build_medkit(col):
    p = "Medkit"

    def handle(bm):
        bm_box(bm, Vector((0, 0, 0.0)), (0.55, 0.12, 0.08))
        bm_box(bm, Vector((0.24, 0, -0.08)), (0.08, 0.12, 0.2))
        bm_box(bm, Vector((-0.24, 0, -0.08)), (0.08, 0.12, 0.2))

    def cross(bm):
        bm_box(bm, Vector((0, 0.265, -0.55)), (0.5, 0.04, 0.15))
        bm_box(bm, Vector((0, 0.265, -0.55)), (0.15, 0.04, 0.5))

    parts = [
        finish(p + "__Box", lambda bm: bm_box(bm, Vector((0, 0, -0.55)), (1.2, 0.5, 0.8)), "green", col),
        finish(p + "__Cross", cross, "white", col),
        finish(p + "__Handle", handle, "darksteel", col),
    ]
    return parts + add_markers(p, col)


def build_grenade(col):
    p = "Grenade"

    def cap(bm):
        bm_box(bm, Vector((0, 0, 0.2)), (0.12, 0.12, 0.08))
        bm_box(bm, Vector((0, -0.06, 0.12)), (0.05, 0.03, 0.18))  # lever
        bm_cylinder(bm, (0.07, 0, 0.21), (0.16, 0, 0.21), 0.035, segments=6)  # pin

    parts = [
        finish(p + "__Body", lambda bm: bm_sphere(bm, Vector((0, 0, 0)), 0.17, (1, 1, 1.15)), "olive", col),
        finish(p + "__Cap", cap, "darksteel", col),
    ]
    return parts


def build_power_core(col):
    p = "PowerCore"

    def base_build(bm):
        bm_cylinder(bm, (0, 0, 0), (0, 0, 1.2), 4.0, segments=8)
        bm_cylinder(bm, (0, 0, 1.2), (0, 0, 2.0), 3.0, segments=8)

    def pillars(bm):
        for i in range(4):
            a = math.pi / 4 + i * math.pi / 2
            c = Vector((2.6 * math.cos(a), 2.6 * math.sin(a), 5.0))
            bm_box(bm, c, (0.6, 0.6, 6.0), Matrix.Rotation(a, 3, "Z"))

    def ring(bm):
        n = 16
        r_out, r_in = 2.95, 2.45
        outer = [(r_out * math.cos(2 * math.pi * i / n), r_out * math.sin(2 * math.pi * i / n)) for i in range(n)]
        inner = [(r_in * math.cos(2 * math.pi * i / n), r_in * math.sin(2 * math.pi * i / n)) for i in range(n)]
        z0, z1 = 4.8, 5.3
        vo0 = [bm.verts.new((x, y, z0)) for x, y in outer]
        vo1 = [bm.verts.new((x, y, z1)) for x, y in outer]
        vi0 = [bm.verts.new((x, y, z0)) for x, y in inner]
        vi1 = [bm.verts.new((x, y, z1)) for x, y in inner]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((vo0[i], vo0[j], vo1[j], vo1[i]))
            bm.faces.new((vi0[j], vi0[i], vi1[i], vi1[j]))
            bm.faces.new((vo1[i], vo1[j], vi1[j], vi1[i]))
            bm.faces.new((vi0[i], vi0[j], vo0[j], vo0[i]))

    def crystal(bm):
        bm_cylinder(bm, (0, 0, 2.0), (0, 0, 5.0), 0.15, segments=6, radius2=1.2)
        bm_cylinder(bm, (0, 0, 5.0), (0, 0, 7.6), 1.2, segments=6, radius2=0.05)

    def cap(bm):
        bm_cylinder(bm, (0, 0, 8.0), (0, 0, 8.8), 3.2, segments=8)
        bm_cylinder(bm, (0, 0, 8.8), (0, 0, 9.9), 0.9, segments=8, radius2=0.2)

    return [
        finish(p + "__Base", base_build, "darksteel", col),
        finish(p + "__Ring", ring, "brass", col),
        finish(p + "__Pillar", pillars, "steel", col),
        finish(p + "__Crystal", crystal, "crystal", col),
        finish(p + "__Cap", cap, "darksteel", col),
    ]


def build_chopper(col):
    p = "Chopper"

    def body(bm):
        bm_box(bm, Vector((0, 0.5, 2.9)), (4.0, 7.0, 3.4))                       # cabin
        nose = [(-1.7, 4.0, 1.4), (1.7, 4.0, 1.4), (1.7, 4.0, 4.4), (-1.7, 4.0, 4.4)]
        tip = [(-1.0, 5.6, 1.9), (1.0, 5.6, 1.9), (1.0, 5.6, 3.2), (-1.0, 5.6, 3.2)]
        a = [bm.verts.new(v) for v in nose]
        b = [bm.verts.new(v) for v in tip]
        bm.faces.new(list(reversed(a)))
        bm.faces.new(b)
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
        bm_box(bm, Vector((0, -6.5, 3.6)), (0.9, 7.5, 0.9))                      # tail boom
        bm_box(bm, Vector((0, -10.0, 4.6)), (0.3, 1.4, 2.4))                     # fin
        bm_box(bm, Vector((0, -9.6, 3.6)), (3.0, 0.8, 0.2))                      # stabiliser
        bm_box(bm, Vector((0, 0.3, 4.85)), (1.6, 2.4, 0.5))                       # engine hump

    def glass(bm):
        bm_box(bm, Vector((0, 4.3, 3.6)), (3.2, 0.9, 1.3))
        bm_box(bm, Vector((2.02, 1.8, 3.5)), (0.06, 2.0, 1.2))
        bm_box(bm, Vector((-2.02, 1.8, 3.5)), (0.06, 2.0, 1.2))

    def rotor(bm):
        bm_cylinder(bm, (0, 0.3, 5.1), (0, 0.3, 5.7), 0.35, segments=8)
        bm_box(bm, Vector((0, 0.3, 5.6)), (0.5, 16.0, 0.08))
        bm_box(bm, Vector((0, 0.3, 5.6)), (16.0, 0.5, 0.08))

    def tail_rotor(bm):
        bm_cylinder(bm, (0.2, -10.3, 4.6), (0.5, -10.3, 4.6), 0.15, segments=8)
        bm_box(bm, Vector((0.45, -10.3, 4.6)), (0.06, 0.3, 3.0))
        bm_box(bm, Vector((0.45, -10.3, 4.6)), (0.06, 3.0, 0.3))

    def skids(bm):
        for s in (-1, 1):
            bm_cylinder(bm, (1.9 * s, -3.2, 0.12), (1.9 * s, 3.8, 0.12), 0.12, segments=6)
            for y in (-1.8, 2.2):
                bm_box(bm, Vector((1.6 * s, y, 0.7)), (0.15, 0.15, 1.2), Matrix.Rotation(math.radians(-15 * s), 3, "Y"))

    return [
        finish(p + "__Body", body, "orange", col),
        finish(p + "__Glass", glass, "glass", col),
        finish(p + "__Rotor", rotor, "darksteel", col),
        finish(p + "__TailRotor", tail_rotor, "darksteel", col),
        finish(p + "__Skids", skids, "steel", col),
    ]


BUILDERS = {
    "BusterSword": build_buster_sword,
    "Pistol": build_pistol,
    "BattleAxe": build_battle_axe,
    "Rifle": build_rifle,
    "KnightSword": build_knight_sword,
    "KnightShield": build_knight_shield,
    "Medkit": build_medkit,
    "Grenade": build_grenade,
    "PowerCore": build_power_core,
    "Chopper": build_chopper,
}

PROP_PARTS = {
    "BusterSword": ["Blade", "Guard", "Grip_Wrap", "Pommel"],
    "Pistol": ["Slide", "Frame", "Handle", "Accent"],
    "BattleAxe": ["Handle", "Head", "Wrap"],
    "Rifle": ["Stock", "Body", "Barrel", "Magazine"],
    "KnightSword": ["Blade", "Guard", "Grip_Wrap", "Pommel"],
    "KnightShield": ["Face", "Rim", "Emblem"],
    "Medkit": ["Box", "Cross", "Handle"],
    "Grenade": ["Body", "Cap"],
    "PowerCore": ["Base", "Ring", "Pillar", "Crystal", "Cap"],
    "Chopper": ["Body", "Glass", "Rotor", "TailRotor", "Skids"],
}
HAS_MARKERS = {"BusterSword", "Pistol", "BattleAxe", "Rifle", "KnightSword", "KnightShield", "Medkit"}
MARKER_NAMES = {"Grip", "Fwd", "Up"}


def build_all_props():
    col = bpy.data.collections.get(PROP_COLLECTION)
    if col is None:
        col = bpy.data.collections.new(PROP_COLLECTION)
        bpy.context.scene.collection.children.link(col)
    out = {}
    for name, fn in BUILDERS.items():
        objs = fn(col)
        for o in objs:
            o["prop"] = name
        out[name] = objs
    return out


def prop_objects(prop):
    return [o for o in bpy.data.objects if o.get("prop") == prop and o.name.startswith(prop + "__")]


def export_fbx(prop, filepath):
    """Export one prop with bare part names (prefix stripped)."""
    objs = prop_objects(prop)
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    renamed = []
    for o in objs:
        bare = o.name.split("__", 1)[1]
        renamed.append((o, o.name, o.data.name))
        o.name = bare
        o.data.name = bare
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    try:
        bpy.ops.export_scene.fbx(
            filepath=filepath,
            use_selection=True,
            object_types={"MESH"},
            use_mesh_modifiers=True,
            mesh_smooth_type="FACE",
            apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_UNITS",
            global_scale=1.0,
            axis_forward="-Z",
            axis_up="Y",
            bake_space_transform=True,
            add_leaf_bones=False,
            use_custom_props=False,
            path_mode="AUTO",
        )
    finally:
        for o, name, dname in renamed:
            o.name = name
            o.data.name = dname
    return [o.name.split("__", 1)[1] for o in objs]


# The sci-fi models (docs/SCIFI_CONTRACT.md) register themselves into BUILDERS, PROP_PARTS,
# HAS_MARKERS and MARKER_NAMES.
import props_scifi  # noqa: E402,F401
# Models uploaded before the grounded rebuild. export_assets.py keeps their committed FBX files (a rebuild
# with another Blender version reorders some polygons, which would upload them again for nothing).
LEGACY_MODELS = list(BUILDERS)
# The grounded rebuild (docs/ASSETS.md): weapons and throwables, class kits, gadgets and run props.
import props_grounded  # noqa: E402,F401
import kits_grounded  # noqa: E402,F401
import gadgets_grounded  # noqa: E402,F401
# The second grounded batch: the infected and boss accessories (Inf_*, Boss_*) and the evac boat.
import infected_grounded  # noqa: E402,F401
import boat_grounded  # noqa: E402,F401
# The fantasy turn (docs/FANTASY.md): hero weapons, hero kits and the world props that replace the modern ones.
import heroes_fantasy  # noqa: E402,F401
import kits_fantasy  # noqa: E402,F401
import props_fantasy  # noqa: E402,F401
# The fantasy throwables (Throw_*) that replace the modern grenades.
import throwables_fantasy  # noqa: E402,F401
