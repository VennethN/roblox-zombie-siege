"""UI images of the fantasy turn (docs/FANTASY.md; docs/ASSETS.md, "Fantasy UI images"), in the style of
render_ui_grounded.py (same lights, orthographic camera, 256 x 256 size and the same finish from ui_post.py):

* hero portraits `Portrait_<Hero>`: the hero's kit on the blocky R15 rig with the hero's weapon (the Ranger's bow in
  the left hand, the Knight's shield on the left arm, the Gunslinger's two flintlocks), framed like the grounded
  class portraits;
* skill icons `Ability_<Id>` for the heroes' Q and F skills (src/shared/Config/Classes.luau);
* item icons for the fantasy items of src/shared/Config/Items.luau under the existing names (`Item_TraumaPad` is the
  poultice, `Item_Frag` the fire flask, ...), from the Throw_* models and small models made only for the icons.

    blender -b blender/build/zombie_siege_assets.blend -P blender/scripts/render_ui_fantasy.py [-- Name ... | throwables]
    python3 blender/scripts/ui_post.py grounded          # -> assets/ui/<Name>.png
    python3 blender/scripts/compose_ui_fantasy.py         # -> assets/previews/ui_sheet_fantasy_*.png and
                                                          #    sheet_fantasy_throwables.png

Writes the raw renders to blender/build/ui_grounded/ (ui_post.py's grounded mode desaturates them and adds the thin
dark outline). `throwables` renders the Throw_* models' review views instead (four views each, beside the modern
model each replaces) into blender/build/previews_fantasy_ui/. A .blend built before throwables_fantasy.py existed
still works: the Throw_* models are built in place (not saved). Icons are laid out in the X/Z plane and seen by a
camera looking along +Y, as in render_ui_grounded.py; portraits use its portrait camera. The image names and the
review sheets' captions are in compose_ui_fantasy.py.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import common as C  # noqa: E402
import props  # noqa: E402
import props_grounded as PG  # noqa: E402
import render_grounded as RG  # noqa: E402
import render_ui_grounded as UG  # noqa: E402
import rig  # noqa: E402
import throwables_fantasy as TF  # noqa: E402
from heroes_fantasy import loft, rune, strip, sweep_b  # noqa: E402
from infected_grounded import Lumps, spline  # noqa: E402
from props_grounded import add_finish, box, cyl, lathe, sphere, torus  # noqa: E402
from compose_ui_fantasy import PORTRAITS, RAW_THROW, THROWABLES  # noqa: E402
from render_ui import frame_camera  # noqa: E402
from throwables_fantasy import band_ring  # noqa: E402

RAW_DIR = UG.RAW_DIR
V = Vector

for _name, _key, _rgb, _rough, _metal in (
    # cloth, herbs and remedies
    ("uf_linen", "cloth", (0.80, 0.76, 0.64), 0.92, 0.0), ("uf_linen_shade", "cloth", (0.68, 0.63, 0.52), 0.92, 0.0),
    ("uf_twine", "cloth", (0.55, 0.42, 0.26), 0.9, 0.0), ("uf_sage", "cloth", (0.42, 0.52, 0.31), 0.8, 0.0),
    ("uf_leaf_dark", "cloth", (0.25, 0.37, 0.19), 0.8, 0.0), ("uf_lavender", "cloth", (0.47, 0.38, 0.62), 0.8, 0.0),
    ("uf_stem", "cloth", (0.33, 0.38, 0.20), 0.8, 0.0),
    ("uf_glass", "glass", (0.84, 0.88, 0.90), 0.04, 0.0), ("uf_cork", "wood", (0.58, 0.44, 0.29), 0.9, 0.0),
    ("uf_potion", "glow", (0.66, 0.04, 0.05), 0.4, 0.0), ("uf_tonic", "glow", (0.30, 0.62, 0.30), 0.4, 0.0),
    ("uf_parchment", "cloth", (0.84, 0.78, 0.62), 0.9, 0.0),
    # feather charm
    ("uf_feather", "cloth", (0.86, 0.83, 0.76), 0.85, 0.0), ("uf_feather_bar", "cloth", (0.33, 0.24, 0.17), 0.85, 0.0),
    ("uf_quill", "cloth", (0.92, 0.88, 0.78), 0.6, 0.0), ("uf_bead_bone", "cloth", (0.86, 0.81, 0.68), 0.5, 0.0),
    ("uf_bead_teal", "polymer", (0.18, 0.46, 0.46), 0.35, 0.0),
    # leather, mail, iron
    ("uf_leather", "leather", (0.44, 0.27, 0.14), 0.72, 0.0), ("uf_leather_dark", "leather", (0.22, 0.14, 0.09), 0.75, 0.0),
    ("uf_leather_red", "leather", (0.38, 0.17, 0.10), 0.72, 0.0), ("uf_leather_light", "leather", (0.54, 0.37, 0.20), 0.72, 0.0),
    ("uf_brass", "steel", (0.68, 0.52, 0.26), 0.32, 0.95), ("uf_mail", "steel", (0.52, 0.53, 0.55), 0.35, 0.9),
    ("uf_steel", "steel", (0.56, 0.57, 0.59), 0.45, 0.9), ("uf_iron", "iron", (0.26, 0.25, 0.24), 0.6, 0.7),
    ("uf_lead", "steel", (0.38, 0.39, 0.41), 0.5, 0.8), ("uf_iron_worn", "steel", (0.40, 0.39, 0.38), 0.5, 0.85), ("uf_canvas", "canvas", (0.62, 0.56, 0.44), 0.9, 0.0),
    ("uf_canvas_dark", "canvas", (0.40, 0.35, 0.28), 0.9, 0.0),
    ("uf_wood", "wood", (0.38, 0.25, 0.14), 0.7, 0.0),
    # stone and earth
    ("uf_stone_pale", "stone", (0.74, 0.71, 0.64), 0.9, 0.0), ("uf_earth", "stone", (0.36, 0.30, 0.24), 0.95, 0.0),
    ("uf_rock", "stone", (0.46, 0.44, 0.40), 0.9, 0.0), ("uf_crack", "stone", (0.10, 0.08, 0.07), 0.95, 0.0),
    # the banner
    ("uf_banner", "cloth", (0.55, 0.13, 0.11), 0.85, 0.0), ("uf_gold", "steel", (0.82, 0.64, 0.30), 0.3, 1.0),
    # spells (lit)
    ("uf_fire_core", "glow", (1.0, 0.80, 0.34), 0.4, 0.0), ("uf_fire_mid", "glow", (1.0, 0.42, 0.05), 0.4, 0.0),
    ("uf_fire_out", "glow", (0.78, 0.15, 0.03), 0.4, 0.0), ("uf_frost", "glow", (0.36, 0.76, 1.0), 0.4, 0.0),
    ("uf_ice", "glass", (0.50, 0.78, 0.96), 0.08, 0.0), ("uf_light", "glow", (1.0, 0.86, 0.52), 0.4, 0.0),
    ("uf_rune_gold", "glow", (1.0, 0.68, 0.22), 0.4, 0.0), ("uf_spark", "glow", (1.0, 0.62, 0.18), 0.4, 0.0),
):
    add_finish(_name, _key, _rgb, _rough, _metal)

# Emission strength per lit finish in these renders (the game shows Glow parts as Neon).
GLOW_STRENGTH = {"uf_potion": 0.3, "uf_tonic": 0.4, "uf_fire_core": 2.6, "uf_fire_mid": 1.5, "uf_fire_out": 1.1,
                 "uf_frost": 1.1, "uf_light": 2.4, "uf_rune_gold": 1.5, "uf_spark": 2.5, "ft_fire": 2.0}


def glow_strengths():
    for name, strength in GLOW_STRENGTH.items():
        m = bpy.data.materials.get("gr_" + name)
        if m is not None:
            bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            bsdf.inputs["Emission Strength"].default_value = strength


# ---------------------------------------------------------------------------
# Scene helpers
# ---------------------------------------------------------------------------

def ensure_throwables():
    """Build the Throw_* models in place when the open .blend predates them (not saved)."""
    col = None
    for name, fn in TF.THROWABLE_BUILDERS.items():
        if props.prop_objects(name):
            continue
        if col is None:
            col = bpy.data.collections.new("UIF_Throwables")
            bpy.context.scene.collection.children.link(col)
            col.hide_render = True
        for o in fn(col):
            o["prop"] = name


def part(coll, name, build, finish, angle=36):
    """One icon-only mesh with a grounded finish; angle: the smooth-shading angle (degrees)."""
    obj = PG.gpart("UIF_" + name, build, finish, coll, smooth=False)
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(angle))
    return obj


def transform(objs, m):
    for o in objs:
        o.matrix_world = m @ o.matrix_world


def copy_parts(coll, prop, matrix, only=None, skip=()):
    """Copies of a model's parts (no markers), optionally only some of them."""
    out = []
    for src in props.prop_objects(prop):
        name = src.name.split("__", 1)[1]
        if name in props.MARKER_NAMES or name in skip or (only is not None and name not in only):
            continue
        obj = src.copy()
        obj.name = "UIF_" + src.name
        coll.objects.link(obj)
        obj.matrix_world = matrix @ src.matrix_world
        out.append(obj)
    return out


def weapon_frame(origin, fwd, up, scale=1.0):
    """Matrix taking a weapon's modelling frame (Fwd +Y, Up +Z) to `origin` with Fwd along fwd and Up near up."""
    f = V(fwd).normalized()
    u = V(up) - f * V(up).dot(f)
    u.normalize()
    s = f.cross(u)
    rot = Matrix((s, f, u)).transposed().to_4x4()
    return Matrix.Translation(origin) @ rot @ Matrix.Scale(scale, 4)


def lines(coll, segments, width=0.06, name="lines", finish="ui_lines", depth=-0.6):
    """Light strokes between 2D points (x, z) in the icon plane, a little in front of the subject."""
    def build(bm):
        for (x0, z0), (x1, z1) in segments:
            cyl(bm, (x0, depth, z0), (x1, depth, z1), width / 2, 6)
    part(coll, name, build, finish)


def arc_pts(c, rx, rz, a0, a1, n=16):
    return [(c[0] + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             c[1] + rz * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def polyline(coll, pts, width=0.06, name="stroke", finish="ui_lines", depth=-0.6):
    lines(coll, list(zip(pts, pts[1:])), width, name, finish, depth)


def leaf(bm, base, direction, length, width, normal=(0, -1, 0), bend=0.0, thick=0.012):
    """A pointed leaf: a lofted blade from its stalk end along `direction`, flat across, a little cupped."""
    d = V(direction).normalized()
    n = V(normal)
    n = (n - d * n.dot(d)).normalized()
    side = d.cross(n).normalized()
    rings = []
    steps = 6
    for i in range(steps + 1):
        t = i / steps
        w = width * math.sin(math.pi * (0.08 + 0.92 * t)) ** 0.8 * (1.0 - 0.15 * t)
        c = V(base) + d * (length * t) + n * (bend * length * t * t)
        rings.append([c - side * w / 2 + n * 0.01 * w, c - n * thick / 2, c + side * w / 2 + n * 0.01 * w,
                      c + n * thick / 2])
    loft(bm, rings, tip1=V(base) + d * length * 1.04 + n * bend * length)


# ---------------------------------------------------------------------------
# Portraits: the kit on the rig, the hero's weapons in hand, posed by a hold animation or by the arm solver
# ---------------------------------------------------------------------------

MOUNT3 = RG.MOUNT_ROT.to_3x3()
PORTRAIT_VIEW = V((0.42, -1.0, -0.1))      # render_ui_grounded's portrait camera
PORTRAIT_TARGET = V((0, 0, 4.55))
PORTRAIT_SCALE = 4.3
UPPER_ARM, LOWER_ARM = 0.9, 0.8          # shoulder to elbow, elbow to wrist (common.R15)


def frame3(fwd, up):
    f = V(fwd).normalized()
    u = V(up) - f * V(up).dot(f)
    u.normalize()
    return Matrix((f.cross(u), f, u)).transposed()


def along(direction, x_hint):
    """Bone rotation (columns X, Y, Z) with Y along direction and X as close as possible to x_hint."""
    y = V(direction).normalized()
    x = V(x_hint) - y * V(x_hint).dot(y)
    if x.length < 1e-4:
        x = y.orthogonal()
    x.normalize()
    return Matrix((x, y, x.cross(y))).transposed()


def set_bone(arm, name, head, rot3):
    arm.pose.bones[name].matrix = Matrix.Translation(head) @ rot3.to_4x4()
    bpy.context.view_layer.update()


def pose_arm(arm, side, grip, fwd, up, pole):
    """Two-bone arm solve: the hand's grip point (where render_grounded.mount puts a weapon's Grip) at `grip`, the
    mounted weapon's Fwd and Up along fwd and up, the elbow bent towards `pole` (armature space). The forearm and
    upper arm take the hand's twist, so the blocky boxes stay square to each other."""
    hand_rest = arm.data.bones[side + "Hand"].matrix_local.to_3x3()
    r_hand = frame3(fwd, up) @ MOUNT3.inverted() @ hand_rest
    off = r_hand @ hand_rest.inverted() @ C.r2b_vec(C.HAND_GRIP_OFFSET)
    target = V(grip) - off
    sh = arm.pose.bones[side + "UpperArm"].head.copy()
    d = target - sh
    dist = max(abs(UPPER_ARM - LOWER_ARM) + 1e-3, min(UPPER_ARM + LOWER_ARM - 1e-3, d.length))
    dn = d.normalized()
    a = math.acos(max(-1.0, min(1.0, (UPPER_ARM ** 2 + dist ** 2 - LOWER_ARM ** 2) / (2 * UPPER_ARM * dist))))
    p = V(pole) - dn * V(pole).dot(dn)
    p.normalize()
    elbow = sh + (dn * math.cos(a) + p * math.sin(a)) * UPPER_ARM
    wrist = elbow + (sh + dn * dist - elbow).normalized() * LOWER_ARM
    lower = along(wrist - elbow, r_hand.col[0])
    upper = along(elbow - sh, lower.col[0])
    set_bone(arm, side + "UpperArm", sh, upper)
    set_bone(arm, side + "LowerArm", elbow, lower)
    set_bone(arm, side + "Hand", wrist, r_hand)
    return (wrist + off - V(grip)).length


def pose_breaker(arm):
    # the buster sword shouldered: the right hand low on the grip in front of the chest, the blade's flat to the
    # view, rising past the right shoulder
    f = V((0.3, -0.06, 0.95)).normalized()
    to_cam = -PORTRAIT_VIEW.normalized()
    s = (to_cam - f * to_cam.dot(f)).normalized()
    pose_arm(arm, "Right", (0.92, 0.85, 3.05), f, s.cross(f) * -1.0, (0.3, 1.0, -0.8))


def pose_ranger(arm):
    # the longbow upright in the left hand in front of the left shoulder, its back turned to the right
    pose_arm(arm, "Left", (-1.05, 0.95, 3.5), (0.92, 0.39, 0.0), (0.0, 0.0, 1.0), (-0.8, -0.2, -1.0))


def pose_knight(arm):
    # the shield held in guard (SwordShield_Hold's left arm), the sword raised upright beside the helm
    pose_arm(arm, "Right", (1.45, 0.7, 3.65), (0.08, 0.12, 1.0), (0.0, 1.0, 0.0), (0.5, 0.2, -1.0))


def pose_cleric(arm):
    # the hand crossbow raised beside the hood, its prod across the view
    s = V((-0.92, -0.39, 0.0))
    f = V((0.0, 0.0, 1.0))
    pose_arm(arm, "Right", (1.25, 0.65, 3.7), f, s.cross(f), (0.6, 0.0, -1.0))


def pose_gunslinger(arm):
    # one flintlock raised beside the hat, the other levelled across the chest (both side-on to the view)
    pose_arm(arm, "Right", (1.35, 0.5, 4.2), (0.22, 0.04, 0.97), (0.97, 0.0, -0.22), (0.5, 0.3, -1.0))
    pose_arm(arm, "Left", (-0.9, 1.1, 3.2), (0.92, 0.39, 0.05), (0.0, 0.0, 1.0), (-0.5, 0.0, -1.0))


# hero: (kit, [(weapon, hand)], hold animation and time (or None), pose function (or None), camera offset (screen
# x, z in studs: + moves the view right and up))
HEROES = {
    "Breaker": ("Kit_Breaker", [("Hero_BusterSword", "RightHand")], None, pose_breaker, (0.0, 0.0)),
    "Ranger": ("Kit_Ranger", [("Hero_Longbow", "LeftHand")], None, pose_ranger, (0.0, 0.0)),
    "Knight": ("Kit_Knight", [("Hero_ArmingSword", "RightHand"), ("Hero_KiteShield", "LeftHand")],
               ("SwordShield_Hold", 0.0), pose_knight, (0.0, 0.0)),
    "Arcanist": ("Kit_Arcanist", [("Hero_RuneStaff", "RightHand")], ("Staff_Hold", 0.0), None, (0.0, 0.0)),
    "Cleric": ("Kit_Cleric", [("Hero_HandCrossbow", "RightHand")], None, pose_cleric, (-0.25, 0.0)),
    "Gunslinger": ("Kit_Gunslinger", [("Hero_Flintlock", "RightHand"), ("Hero_Flintlock", "LeftHand")], None,
                   pose_gunslinger, (0.0, 0.0)),
}


def portrait(hero):
    kit, loadout, hold, pose, offset = HEROES[hero]

    def build(coll):
        import render_previews as RP
        arm = rig.build_rig("UIF_P_" + hero, RG.KIT_PALETTE, location=(0, 0, 0), collection=coll)
        bpy.context.view_layer.update()
        for prop, hand in loadout:
            RG.mount(prop, arm, hand, coll)
        RG.mount_kit(kit, arm, coll)
        rig.reset_pose(arm)
        if hold is not None:
            RP.pose_at(arm, bpy.data.actions[hold[0]], hold[1])
        bpy.context.view_layer.update()
        if pose is not None:
            pose(arm)
        bpy.context.view_layer.update()
        return ("portrait", offset)
    return build


# ---------------------------------------------------------------------------
# Item icons: small models made only for the icons (X right, Z up, facing -Y = the camera)
# ---------------------------------------------------------------------------

def m_poultice(coll):
    """A folded linen pad bound with twine, a sprig of sage and lavender tucked under the twine."""
    objs = []
    w, d, t = 1.6, 1.12, 0.075

    def pad(bm):
        box(bm, (0, 0, t / 2), (w, d, t), 0.03, seg=2)
        box(bm, (-0.01, 0, t * 1.5 + 0.004), (w - 0.04, d - 0.03, t), 0.03, seg=2)

    def fold(bm):
        cyl(bm, (w / 2 - 0.02, -d / 2 + 0.03, t + 0.002), (w / 2 - 0.02, d / 2 - 0.03, t + 0.002), t * 1.02, 12)

    def stitches(bm):
        for i in range(9):
            x = -w / 2 + 0.16 + i * (w - 0.36) / 8
            box(bm, (x, -d / 2 + 0.06, 2 * t + 0.008), (0.07, 0.016, 0.008))
            box(bm, (x, d / 2 - 0.06, 2 * t + 0.008), (0.07, 0.016, 0.008))

    def twine(bm):
        for x in (-0.38, 0.42):
            box(bm, (x, 0, 2 * t + 0.012), (0.045, d + 0.02, 0.018), 0.008)
            box(bm, (x, 0, -0.006), (0.045, d + 0.02, 0.012), 0.004)
            for sy in (-1, 1):
                box(bm, (x, sy * (d / 2 + 0.008), t), (0.045, 0.02, 2 * t + 0.03), 0.006)
        box(bm, (0.0, 0.0, 2 * t + 0.03), (w + 0.02, 0.045, 0.018), 0.008)
        for sx in (-1, 1):
            box(bm, (sx * (w / 2 + 0.02), 0.0, t), (0.02, 0.045, 2 * t + 0.05), 0.006)
        sphere(bm, (0.0, 0.0, 2 * t + 0.055), 0.05, scale=(1.3, 1.0, 0.7), subdiv=1)     # the knot
        for a in (-35, 25):                                                                   # its ends
            r = math.radians(a)
            cyl(bm, (0.0, 0.0, 2 * t + 0.06), (0.32 * math.sin(r), -0.34 * math.cos(r), 2 * t + 0.03), 0.014, 6)

    objs += [part(coll, "pad", pad, "uf_linen", 40), part(coll, "fold", fold, "uf_linen_shade", 40),
             part(coll, "stitches", stitches, "uf_linen_shade"), part(coll, "twine", twine, "uf_twine")]

    def sage(bm):
        base = V((-0.25, 0.18, 2 * t + 0.05))
        for i, (ang, ln, wd) in enumerate(((-150, 0.62, 0.22), (-120, 0.72, 0.24), (-95, 0.6, 0.2), (-170, 0.5, 0.18),
                                           (-60, 0.48, 0.17))):
            a = math.radians(ang)
            leaf(bm, base + V((0.02 * i, 0, 0.004 * i)), (math.cos(a), math.sin(a), 0.05), ln, wd, normal=(0, 0, 1),
                 bend=-0.08)

    def leaves_dark(bm):
        base = V((0.12, 0.05, 2 * t + 0.06))
        for ang, ln, wd in ((-20, 0.42, 0.15), (10, 0.36, 0.13), (-45, 0.34, 0.12)):
            a = math.radians(ang)
            leaf(bm, base, (math.cos(a), math.sin(a), 0.08), ln, wd, normal=(0, 0, 1), bend=-0.06)

    def stems(bm):
        for (x0, y0), (x1, y1) in (((-0.2, 0.16), (0.55, -0.32)), ((-0.15, 0.2), (0.62, -0.1))):
            cyl(bm, (x0, y0, 2 * t + 0.07), (x1, y1, 2 * t + 0.1), 0.014, 6)

    def lavender(bm):
        for (x1, y1) in ((0.55, -0.32), (0.62, -0.1)):
            for k in range(7):
                c = V((x1 + 0.05 * k * 0.9, y1 - 0.05 * k * 0.55, 2 * t + 0.1 + 0.012 * k))
                sphere(bm, c, 0.034 - 0.002 * k, scale=(1.3, 1.0, 1.0), subdiv=1)

    objs += [part(coll, "sage", sage, "uf_sage", 60), part(coll, "leaves", leaves_dark, "uf_leaf_dark", 60),
             part(coll, "stems", stems, "uf_stem"), part(coll, "lavender", lavender, "uf_lavender", 60)]
    transform(objs, Matrix.Rotation(math.radians(55), 4, "X") @ Matrix.Rotation(math.radians(-16), 4, "Z"))


def flask(coll, name, prof, liquid_prof, liquid_finish, neck_top, neck_r, tie=True, tag=False):
    """A corked glass vessel (a lathe along Z) with a liquid inside, twine round the neck and an optional tag."""
    objs = [part(coll, name + "_glass", lambda bm: lathe(bm, prof, seg=28, axis="Z"), "uf_glass", 50),
            part(coll, name + "_liquid", lambda bm: lathe(bm, liquid_prof, seg=24, axis="Z"), liquid_finish, 50),
            part(coll, name + "_cork", lambda bm: lathe(bm, [(neck_top - 0.12, 0.0), (neck_top - 0.12, neck_r * 0.92),
                                                                  (neck_top + 0.04, neck_r * 0.98),
                                                                  (neck_top + 0.16, neck_r * 1.12),
                                                                  (neck_top + 0.2, neck_r * 1.05),
                                                                  (neck_top + 0.215, 0.0)], seg=16, axis="Z"),
                 "uf_cork", 50)]
    if tie:
        def twine(bm):
            for k in range(3):
                torus(bm, (0, 0, neck_top - 0.2 - 0.045 * k), neck_r + 0.015, 0.018, seg=18, rseg=5, axis="Z")
            if tag:
                cyl(bm, (0.0, -neck_r - 0.02, neck_top - 0.25), (0.06, -neck_r - 0.1, neck_top - 0.5), 0.012, 5)
        objs.append(part(coll, name + "_twine", twine, "uf_twine"))
    if tag:
        def tagp(bm):
            c = V((0.1, -neck_r - 0.14, neck_top - 0.62))
            box(bm, c, (0.2, 0.02, 0.26), 0.03, rot=PG.ry(-12), pivot=c)
        objs.append(part(coll, name + "_tag", tagp, "uf_parchment"))
    return objs


def round_belly(r, zc, z_from, z_to, n=14):
    a0 = math.acos(max(-1.0, min(1.0, (zc - z_from) / r)))
    a1 = math.acos(max(-1.0, min(1.0, (zc - z_to) / r)))
    return [(zc - r * math.cos(a0 + (a1 - a0) * i / n), r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def m_draught(coll):
    """A round red healing draught: a round-bellied flask, corked, twine and a little tag at the neck."""
    belly = round_belly(0.55, 0.0, -0.53, 0.5, 16)
    prof = [(-0.53, 0.0)] + belly + [(0.6, 0.15), (0.86, 0.14), (0.9, 0.18), (0.98, 0.18), (1.0, 0.15)]
    inner = round_belly(0.5, 0.0, -0.48, 0.16, 12)
    liquid = [(-0.48, 0.0)] + inner
    objs = flask(coll, "draught", prof, liquid, "uf_potion", 1.0, 0.15, tie=True, tag=True)
    transform(objs, Matrix.Rotation(math.radians(-8), 4, "Y"))


def m_tonic(coll):
    """A slim green vial of tonic, corked, tilted."""
    prof = [(-0.86, 0.0), (-0.85, 0.07), (-0.8, 0.12), (-0.72, 0.15), (0.62, 0.15), (0.68, 0.13), (0.74, 0.13),
            (0.78, 0.17), (0.84, 0.17), (0.87, 0.14)]
    liquid = [(-0.8, 0.0), (-0.79, 0.07), (-0.74, 0.115), (-0.68, 0.125), (0.36, 0.125)]
    objs = flask(coll, "tonic", prof, liquid, "uf_tonic", 0.87, 0.13, tie=True)
    transform(objs, Matrix.Rotation(math.radians(-38), 4, "Y"))


def m_feather_charm(coll):
    """Second Wind: a barred hawk feather bound with a leather thong, beads hanging from its loop."""
    tip = V((1.05, -0.02, 1.25))
    root = V((-0.55, 0.0, -0.75))
    rach = spline([root, root.lerp(tip, 0.3) + V((0.05, 0, -0.06)), root.lerp(tip, 0.65) + V((0.07, 0, -0.07)), tip],
                  n=8)
    n_pts = len(rach)

    def at(t):
        """Point and direction along the quill at t (0 root, 1 tip)."""
        x = t * (n_pts - 1)
        i = min(n_pts - 2, int(x))
        k = x - i
        return rach[i].lerp(rach[i + 1], k), (rach[i + 1] - rach[i]).normalized()

    def vane_rings(t0, t1, notch=(), lift=0.0):
        rings = []
        steps = max(2, int(round((t1 - t0) * 40)))
        for i in range(steps + 1):
            t = t0 + (t1 - t0) * i / steps
            p, d = at(t)
            nrm = V((0, -1, 0))
            side = d.cross(nrm).normalized()
            w = 0.36 * math.sin(math.pi * min(1.0, t)) ** 0.7
            wl, wr = w, w * 0.62
            for tn, depth in notch:
                if abs(t - tn) < 0.025:
                    wl *= depth
            back = -d * 0.12 * (wl + wr)
            p = p + nrm * lift
            rings.append([p, p + side * wl + back, p + nrm * 0.008, p - side * wr + back * 0.6])
        return rings

    part(coll, "vane", lambda bm: loft(bm, vane_rings(0.14, 0.985, notch=((0.55, 0.45), (0.72, 0.5)))), "uf_feather", 50)

    def bars(bm):
        for t0, t1 in ((0.34, 0.42), (0.6, 0.67), (0.84, 0.985)):
            loft(bm, vane_rings(t0, t1, lift=0.006))
    part(coll, "bars", bars, "uf_feather_bar", 50)
    part(coll, "quill", lambda bm: sweep_b(bm, rach, lambda t: 0.035 * (1.0 - 0.8 * t), seg=6), "uf_quill", 50)

    def binding(bm):
        d = (rach[3] - rach[1]).normalized()
        cyl(bm, rach[0] - d * 0.04, rach[0] + d * 0.22, 0.06, 10)
        loop = spline([rach[0], rach[0] + V((-0.25, -0.02, -0.15)), rach[0] + V((-0.32, -0.03, -0.42)),
                       rach[0] + V((-0.1, -0.03, -0.52)), rach[0] + V((0.08, -0.02, -0.25)), rach[0]], n=5)
        sweep_b(bm, loop, 0.022, seg=6)
    part(coll, "binding", binding, "uf_leather_dark", 50)
    part(coll, "bead_brass", lambda bm: sphere(bm, rach[0] + V((-0.3, -0.05, -0.3)), 0.075, subdiv=2), "uf_brass", 50)

    def bead_bone(bm):
        c = rach[0] + V((-0.27, -0.05, -0.18))
        cyl(bm, c + V((0.02, 0, 0.05)), c - V((0.02, 0, 0.06)), 0.055, 10)
    part(coll, "bead_bone", bead_bone, "uf_bead_bone", 50)
    part(coll, "bead_teal", lambda bm: sphere(bm, rach[0] + V((-0.22, -0.05, -0.48)), 0.065, subdiv=2), "uf_bead_teal", 50)


def bulge(x, z, k=0.18):
    """The y offset that rounds a garment's front towards the camera."""
    return -k * (1.0 - min(1.0, (x / 1.0) ** 2))


def garment(bm, outline, thick, k=0.16, nx=12, rows=None):
    """A garment panel: a 2D outline (x, z) given as left/right edges per row [(z, x_left, x_right)], curved round
    the body (its middle nearer the camera) and `thick` deep."""
    rings = []
    for z, xl, xr in outline:
        front, back = [], []
        for i in range(nx + 1):
            x = xl + (xr - xl) * i / nx
            y = bulge(x, z, k)
            front.append(V((x, y - thick / 2, z)))
            back.append(V((x, y + thick / 2, z)))
        rings.append(front + list(reversed(back)))
    loft(bm, rings)


JERKIN = [  # z, x left, x right (the jerkin's outline, open at the neck)
    (-1.05, -0.82, 0.82), (-0.85, -0.8, 0.8), (-0.6, -0.74, 0.74), (-0.3, -0.7, 0.7), (0.0, -0.72, 0.72),
    (0.3, -0.76, 0.76), (0.55, -0.74, 0.74), (0.75, -0.66, 0.66), (0.95, -0.62, 0.62), (1.1, -0.6, 0.6),
]


def m_jerkin(coll):
    """Leather Jerkin: a sleeveless laced leather jerkin with a belt."""
    def body(bm):
        # two halves either side of the laced front opening
        for sx in (-1, 1):
            outline = []
            for z, xl, xr in JERKIN:
                inner = 0.06 + max(0.0, z - 0.35) * 0.32         # the V of the neck opening
                outline.append((z, inner * sx if sx > 0 else xl, xr if sx > 0 else -inner))
            garment(bm, outline, 0.16)
        # shoulder straps over to the back
        for sx in (-1, 1):
            pts = [V((sx * 0.44, bulge(0.44, 1.0) - 0.02, 1.04)), V((sx * 0.45, -0.02, 1.2)), V((sx * 0.46, 0.18, 1.18)),
                   V((sx * 0.46, 0.3, 1.05))]
            sweep_b(bm, pts, 0.17, seg=6, flat=0.42, up=V((1, 0, 0)))

    def trim(bm):
        # the dark welt round the hem, the armholes and the neck
        for sx in (-1, 1):
            pts = [(sx * x, z) for z, _xl, x in [(z, xl, xr) for z, xl, xr in JERKIN]]
            for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
                cyl(bm, (x0, bulge(x0, z0) - 0.07, z0), (x1, bulge(x1, z1) - 0.07, z1), 0.035, 6)
            nk = [(sx * (0.06 + max(0.0, z - 0.35) * 0.32), z) for z, _a, _b in JERKIN if z >= 0.2]
            for (x0, z0), (x1, z1) in zip(nk, nk[1:]):
                cyl(bm, (x0, bulge(x0, z0) - 0.07, z0), (x1, bulge(x1, z1) - 0.07, z1), 0.03, 6)
        cyl(bm, (-0.82, bulge(0.82, 0) - 0.06, -1.05), (0.82, bulge(0.82, 0) - 0.06, -1.05), 0.04, 6)
        for x in (-0.82, -0.3, 0.3, 0.82):                     # stitched panel seams
            cyl(bm, (x * 0.8, bulge(x * 0.8, 0) - 0.085, -1.0), (x * 0.86, bulge(x * 0.86, 0) - 0.085, 0.5), 0.012, 4)

    def laces(bm):
        zs = [-0.05, 0.12, 0.29, 0.46, 0.63]
        for i, z in enumerate(zs):
            w = 0.06 + max(0.0, z - 0.35) * 0.32 + 0.06
            for sx in (-1, 1):
                torus(bm, (sx * w, bulge(w, z) - 0.085, z), 0.028, 0.01, seg=10, rseg=4, axis="Y")
            if i + 1 < len(zs):
                z1 = zs[i + 1]
                w1 = 0.06 + max(0.0, z1 - 0.35) * 0.32 + 0.06
                cyl(bm, (-w, -0.29, z), (w1, -0.29, z1), 0.013, 5)
                cyl(bm, (w, -0.3, z), (-w1, -0.3, z1), 0.013, 5)

    def belt(bm):
        garment(bm, [(-0.42, -0.74, 0.74), (-0.26, -0.73, 0.73)], 0.2, nx=12)

    def buckle(bm):
        box(bm, (0.0, -0.32, -0.34), (0.24, 0.04, 0.2), 0.02)

    for o in (part(coll, "body", body, "uf_leather", 30), part(coll, "trim", trim, "uf_leather_dark"),
              part(coll, "laces", laces, "uf_leather_dark"), part(coll, "belt", belt, "uf_leather_dark"),
              part(coll, "buckle", buckle, "uf_brass")):
        o.matrix_world = Matrix.Rotation(math.radians(-16), 4, "Z")


HAUBERK = [  # z, half width of the mail shirt's body (the sleeves are separate tubes)
    (-1.15, 0.86), (-0.85, 0.83), (-0.5, 0.78), (-0.2, 0.76), (0.15, 0.78), (0.5, 0.8), (0.8, 0.78), (0.98, 0.66),
    (1.08, 0.46),
]


def hauberk_half(z):
    for (z0, w0), (z1, w1) in zip(HAUBERK, HAUBERK[1:]):
        if z0 <= z <= z1:
            return w0 + (w1 - w0) * (z - z0) / (z1 - z0)
    return HAUBERK[-1][1]


def m_hauberk(coll):
    """Mail Hauberk: a short-sleeved mail shirt (rows of rings over a darker ground), a brass-ringed hem, a leather
    collar and belt."""
    body_rows = [(z, -w, w) for z, w in HAUBERK]
    thick, k = 0.5, 0.22

    def body(bm):
        garment(bm, body_rows, thick, k=k, nx=14)

    def sleeve_axis(sx):
        return V((sx * 0.6, 0.02, 0.84)), V((sx * 1.3, -0.02, 0.3))

    def sleeves(bm):
        for sx in (-1, 1):
            a, b = sleeve_axis(sx)
            sweep_b(bm, [a.lerp(b, t) for t in (0.0, 0.35, 0.7, 1.0)], lambda t: 0.27 + 0.07 * t, seg=14)

    def rows(bm):
        pitch = 0.068
        z = -1.08
        i = 0
        while z < 1.0:
            w = hauberk_half(z) - 0.03
            n = 14
            pts = [V((-w + 2 * w * j / n, bulge(-w + 2 * w * j / n, z, k) - thick / 2 - 0.006, z)) for j in range(n + 1)]
            sweep_b(bm, pts, 0.026, seg=4, phase=math.pi / 4 if i % 2 else 0.0)
            z += pitch
            i += 1
        for sx in (-1, 1):                                  # rings round the sleeves
            a, b = sleeve_axis(sx)
            for j in range(1, 8):
                t = j / 8
                c = a.lerp(b, t)
                d = (b - a).normalized()
                r = 0.27 + 0.07 * t + 0.008
                ring = [c + (d.orthogonal().normalized() * math.cos(2 * math.pi * q / 14) +
                             d.cross(d.orthogonal().normalized()) * math.sin(2 * math.pi * q / 14)) * r for q in range(15)]
                sweep_b(bm, ring, 0.022, seg=4)

    def hem(bm):
        w = hauberk_half(-1.12) + 0.02
        pts = [V((-w + 2 * w * j / 14, bulge(-w + 2 * w * j / 14, -1.12, k) - thick / 2 - 0.01, -1.12)) for j in range(15)]
        sweep_b(bm, pts, 0.045, seg=6)

    def collar(bm):
        torus(bm, (0, 0.02, 1.06), 0.36, 0.07, seg=24, rseg=6, axis="Z")

    def belt(bm):
        garment(bm, [(-0.5, -0.86, 0.86), (-0.36, -0.85, 0.85)], thick + 0.08, k=k, nx=14)

    def buckle(bm):
        box(bm, (0.1, -0.52, -0.43), (0.22, 0.05, 0.18), 0.02)

    objs = [part(coll, "body", body, "uf_iron", 40), part(coll, "sleeves", sleeves, "uf_iron", 50),
            part(coll, "rows", rows, "uf_mail", 50), part(coll, "hem", hem, "uf_brass", 50),
            part(coll, "collar", collar, "uf_leather_dark", 50), part(coll, "belt", belt, "uf_leather_dark"),
            part(coll, "buckle", buckle, "uf_brass")]
    transform(objs, Matrix.Rotation(math.radians(-16), 4, "Z"))


def helm_r(z, top=1.06, r0=0.74):
    """The helm's radius at height z: a slightly pointed dome."""
    t = max(0.0, min(1.0, z / top))
    return r0 * (1.0 - t ** 2.1) ** 0.55


def m_helm(coll):
    """Helm: a riveted nasal helm of iron strips over a steel dome, a leather liner showing at the rim."""
    def dome(bm):
        prof = [(0.0, helm_r(0.0))] + [(z, helm_r(z)) for z in (0.1, 0.25, 0.4, 0.55, 0.7, 0.82, 0.92, 1.0)] + [(1.06, 0.0)]
        lathe(bm, prof, seg=36, axis="Z")

    def liner(bm):
        lathe(bm, [(-0.07, 0.0), (-0.07, 0.68), (0.02, 0.72)], seg=36, axis="Z")

    def bands(bm):
        band_ring(bm, (0, 0, 0.07), "Z", helm_r(0.07) - 0.02, helm_r(0.07) + 0.03, 0.15, seg=36)
        for k in range(4):                                   # the spangen strips from the band to the top
            a = math.pi / 4 + k * math.pi / 2
            prof = [(z, helm_r(z)) for z in (0.12, 0.3, 0.48, 0.64, 0.78, 0.9, 0.99, 1.04)]
            pts = TF.surface_points(prof, a, out=0.012)
            sweep_b(bm, pts, 0.07, seg=4, flat=0.35, up=V((-math.sin(a), math.cos(a), 0.0)), phase=math.pi / 4)
        # the nasal down the front (-Y)
        nas = [V((0.0, -helm_r(z) - 0.03, z)) for z in (0.16, 0.06)] + [V((0.0, -0.8, -0.12)), V((0.0, -0.82, -0.36))]
        sweep_b(bm, nas, lambda t: 0.075 + 0.03 * t, seg=4, flat=0.35, up=V((1, 0, 0)), phase=math.pi / 4)
        sphere(bm, (0, 0, 1.09), 0.06, scale=(1, 1, 0.7), subdiv=1)

    def rivets(bm):
        for k in range(16):
            a = 2 * math.pi * k / 16
            c = V((math.cos(a), math.sin(a), 0)) * (helm_r(0.07) + 0.035) + V((0, 0, 0.07))
            sphere(bm, c, 0.028, subdiv=1)
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            for z in (0.36, 0.66):
                c = V((math.cos(a), math.sin(a), 0)) * (helm_r(z) + 0.03) + V((0, 0, z))
                sphere(bm, c, 0.026, subdiv=1)

    objs = [part(coll, "dome", dome, "uf_steel", 40), part(coll, "liner", liner, "uf_leather_dark"),
            part(coll, "bands", bands, "uf_iron", 40), part(coll, "rivets", rivets, "uf_iron", 60)]
    transform(objs, Matrix.Rotation(math.radians(12), 4, "X") @ Matrix.Rotation(math.radians(-28), 4, "Z"))


def m_herb_mask(coll):
    """Herb Mask: a hemmed linen mask over the nose and mouth (a peak over the bridge of the nose), a stuffed pocket of
    herbs stitched over the mouth with sage and lavender showing at its top, leather straps back round the head."""
    span = math.radians(150)

    def mask_pt(i, n, z, out=0.0):
        a = -math.pi / 2 + (i / n - 0.5) * span
        r = 0.62 - 0.16 * ((z + 0.05) / 0.5) ** 2 + out
        c = math.cos((i / n - 0.5) * math.pi)
        lift = 0.2 * c ** 3 if z > 0.25 else 0.0                     # the peak over the nose
        tuck = -0.1 * c ** 2 if z < -0.45 else 0.0                    # under the chin
        return V((r * math.cos(a), r * math.sin(a) * (1.0 + 0.18 * c), z + lift + tuck))

    zs = (-0.52, -0.42, -0.26, -0.08, 0.1, 0.24, 0.32)

    def shell(bm):
        rings = []
        for z in zs:
            front = [mask_pt(i, 20, z) for i in range(21)]
            back = [mask_pt(i, 20, z, out=-0.05) for i in range(21)]
            rings.append(front + list(reversed(back)))
        loft(bm, rings)

    def hem(bm):
        top = [mask_pt(i, 20, zs[-1], out=0.012) for i in range(21)]
        bottom = [mask_pt(i, 20, zs[0], out=0.012) for i in range(21)]
        sweep_b(bm, top, 0.03, seg=5)
        sweep_b(bm, bottom, 0.03, seg=5)
        mid = [mask_pt(10, 20, z, out=0.012) for z in zs]               # the seam down the middle
        sweep_b(bm, mid, 0.014, seg=4)

    def pocket_pt(u, v, out):
        """A point on the herb pocket sewn over the mouth: u across (0..1), v up (0..1)."""
        z = -0.42 + 0.5 * v
        puff = math.sin(math.pi * u) * math.sin(math.pi * min(1.0, v * 1.1)) ** 0.6
        return mask_pt(5.5 + 9.0 * u, 20, z, out=0.012 + out * puff)

    def pocket(bm):
        rings = []
        for vi in range(9):
            v = vi / 8
            front = [pocket_pt(ui / 10, v, 0.16) for ui in range(11)]
            back = [pocket_pt(ui / 10, v, 0.0) for ui in range(11)]
            rings.append(front + list(reversed(back)))
        loft(bm, rings)

    def stitches(bm):
        border = ([(ui / 10, 0.02) for ui in range(11)] + [(0.98, vi / 8) for vi in range(9)] +
                  [(1 - ui / 10, 0.98) for ui in range(11)] + [(0.02, 1 - vi / 8) for vi in range(9)])
        for k, (u, v) in enumerate(border):
            if k % 2:
                continue
            p = pocket_pt(u, v, 0.16) + V((0.0, -0.012, 0.0))
            sphere(bm, p, 0.016, subdiv=1)

    def herbs(bm):
        for k in range(6):
            u = 0.12 + 0.76 * k / 5
            base = pocket_pt(u, 0.92, 0.1)
            ang = math.radians(115 - 50 * k / 5)
            leaf(bm, base, (math.cos(ang), -0.35, math.sin(ang)), 0.34 + 0.06 * (k % 2), 0.12, normal=(0, -1, 0.2),
                 bend=0.12)

    def lavender(bm):
        for u, ang in ((0.3, 100), (0.7, 78)):
            base = pocket_pt(u, 0.95, 0.06)
            d = V((math.cos(math.radians(ang)), -0.2, math.sin(math.radians(ang)))).normalized()
            for k in range(6):
                sphere(bm, base + d * (0.14 + 0.055 * k), 0.032 - 0.002 * k, subdiv=1)

    def straps(bm):
        for sx in (-1, 1):
            for z, zz in ((0.2, 0.34), (-0.36, -0.44)):
                i = 0 if sx < 0 else 20
                p = mask_pt(i, 20, z)
                pts = [p, p + V((sx * 0.05, 0.3, (zz - z) * 0.5)), p + V((-sx * 0.02, 0.6, zz - z))]
                sweep_b(bm, pts, 0.05, seg=4, flat=0.3, up=V((0, 0, 1)), phase=math.pi / 4)

    objs = [part(coll, "shell", shell, "uf_canvas", 50), part(coll, "hem", hem, "uf_leather_dark", 50),
            part(coll, "pocket", pocket, "uf_linen_shade", 60), part(coll, "stitches", stitches, "uf_twine", 60),
            part(coll, "herbs", herbs, "uf_sage", 60), part(coll, "lavender", lavender, "uf_lavender", 60),
            part(coll, "straps", straps, "uf_leather_dark")]
    transform(objs, Matrix.Rotation(math.radians(-4), 4, "X") @ Matrix.Rotation(math.radians(-24), 4, "Z"))


def m_quiver_shot(coll):
    """Arrows and Shot: a stout leather quiver of fletched arrows and, in front of it, a round shot pouch with lead
    balls."""
    axis = V((0.24, 0.0, 1.0)).normalized()
    base = V((0.3, 0.3, -0.9))
    length = 1.5

    def ring_at(t, r, sq=0.85):
        c = base + axis * (length * t)
        u = V((1, 0, 0)) - axis * axis.x
        u.normalize()
        w = axis.cross(u)
        return [c + (u * math.cos(2 * math.pi * i / 18) + w * math.sin(2 * math.pi * i / 18) * sq) * r for i in range(18)]

    def quiver(bm):
        loft(bm, [ring_at(t, r) for t, r in ((0.0, 0.25), (0.03, 0.29), (0.5, 0.3), (1.0, 0.33))])

    def rims(bm):
        for t, r in ((0.95, 0.35), (0.06, 0.31)):
            loft(bm, [ring_at(t - 0.04, r - 0.02), ring_at(t - 0.04, r), ring_at(t + 0.04, r), ring_at(t + 0.04, r - 0.02)])
        strap = [base + axis * 0.15 + V((0.0, 0.3, 0.0)), base + axis * 0.75 + V((0.0, 0.33, 0.0)),
                 base + axis * 1.35 + V((0.0, 0.36, 0.0))]
        sweep_b(bm, strap, 0.09, seg=4, flat=0.25, up=V((1, 0, 0)), phase=math.pi / 4)

    def stitches(bm):
        for k in range(9):
            p = ring_at(0.12 + 0.09 * k, 0.305)[13]
            sphere(bm, p, 0.02, subdiv=1)

    part(coll, "quiver", quiver, "uf_leather", 40)
    part(coll, "rims", rims, "uf_leather_dark", 40)
    part(coll, "stitches", stitches, "uf_twine", 60)
    top = base + axis * length
    for dx, dy, tilt in ((-0.13, 0.02, -9), (0.1, -0.05, 6), (-0.01, 0.1, 13), (0.15, 0.09, -2)):
        d = (axis + V((math.radians(tilt), 0, 0))).normalized()
        icon_arrow(coll, top + V((dx, dy, 0)) + d * 0.55, -d, length=1.75)

    c = V((-0.62, -0.42, -0.66))

    def pouch(bm):
        box(bm, c, (0.62, 0.34, 0.5), 0.12, seg=3)

    def flap(bm):
        # the flap over the top, curving down the front to a brass stud
        rings = []
        for k in range(7):
            t = k / 6
            ang = math.radians(-10 + 105 * t)
            y = c.y + 0.02 - 0.19 * math.sin(ang)
            z = c.z + 0.25 * math.cos(ang) + 0.02 - 0.08 * t
            w = 0.29 - 0.07 * t ** 2
            rings.append([V((c.x + x, y - 0.015 * math.sin(ang), z + 0.015 * math.cos(ang))) for x in (-w, 0.0, w)] +
                         [V((c.x + x, y + 0.012 * math.sin(ang), z - 0.012 * math.cos(ang))) for x in (w, 0.0, -w)])
        loft(bm, rings)

    def stud(bm):
        sphere(bm, V((c.x, c.y - 0.205, c.z - 0.04)), 0.045, subdiv=1)

    def balls(bm):
        for p in (V((0.05, -0.75, -0.86)), V((0.28, -0.62, -0.88)), V((-0.16, -0.9, -0.88))):
            sphere(bm, p, 0.1, subdiv=2)

    part(coll, "pouch", pouch, "uf_leather_light", 40)
    part(coll, "flap", flap, "uf_leather_dark", 40)
    part(coll, "stud", stud, "uf_brass", 60)
    part(coll, "balls", balls, "uf_lead", 60)


def throwable(name, m):
    return lambda coll: copy_parts(coll, name, m)


# ---------------------------------------------------------------------------
# Skill icons
# ---------------------------------------------------------------------------

def ability_earthsplitter(coll):
    """The buster sword driven point-first into the ground; ahead of it the ground splits and rock shards heave up
    along the crack."""
    copy_parts(coll, "Hero_BusterSword", weapon_frame(V((-0.95, 0.3, 3.05)), (0.08, 0.02, -1.0), (1.0, 0.0, 0.1), 0.58))
    noise = Lumps(31, 1.3)
    path = [V((-0.95, 0.3, 0.0)), V((-0.55, 0.05, 0.0)), V((-0.1, -0.05, 0.0)), V((0.35, -0.3, 0.0)), V((0.8, -0.38, 0.0)),
            V((1.3, -0.62, 0.0)), V((1.8, -0.72, 0.0))]

    def ground(bm):
        # a broken slab of earth along the crack, wider near the blade
        rings = []
        for z, sc in ((-0.3, 1.0), (0.0, 0.96)):
            ring = []
            for i in range(36):
                a = 2 * math.pi * i / 36
                k = 1.0 + 0.16 * noise(V((math.cos(a) * 2.5, math.sin(a) * 2.5, 0.0)))
                ring.append(V((0.35 + 1.85 * sc * k * math.cos(a), -0.2 + 0.95 * sc * k * math.sin(a), z)))
            rings.append(ring)
        loft(bm, rings)
    part(coll, "ground", ground, "uf_earth", 30)

    def crack(bm):
        for a, b in zip(path, path[1:]):
            strip(bm, a + V((0, 0, 0.004)), b + V((0, 0, 0.004)), 0.16, 0.012, V((0, 0, 1)))
    part(coll, "crack", crack, "uf_crack")
    r = random.Random(7)

    def shards(bm):
        for i, (a, b) in enumerate(zip(path[1:], path[2:])):
            d = (b - a).normalized()
            n = V((-d.y, d.x, 0.0))
            for sg in (-1, 1):
                c = a.lerp(b, 0.5) + n * sg * 0.17
                h = 0.62 - 0.07 * i + r.uniform(-0.05, 0.08)
                lean = (n * sg * 0.45 + V((0, 0, 1))).normalized()
                tip = c + lean * h + d * r.uniform(-0.05, 0.05)
                w = 0.15 + r.uniform(0.0, 0.05)
                ring = [c + d * w, c + n * sg * 0.08, c - d * w, c - n * sg * 0.1]
                loft(bm, [ring], cap0=True, cap1=False, tip1=tip)
        for i in range(7):                                   # chips flung up
            c = V((-0.4 + 0.36 * i + r.uniform(-0.1, 0.1), -0.25 - 0.1 * i, 0.75 + r.uniform(0.0, 0.4)))
            box(bm, c, (0.1, 0.09, 0.09), 0.015, rot=PG.rz(r.uniform(0, 90)) @ PG.rx(r.uniform(0, 90)), pivot=c)
    part(coll, "shards", shards, "uf_rock", 15)
    for o in coll.objects:
        o.matrix_world = Matrix.Rotation(math.radians(30), 4, "X") @ o.matrix_world
    lines(coll, [((0.45, 0.95), (1.05, 0.78)), ((1.0, 1.3), (1.75, 1.05)), ((-1.75, 0.6), (-2.25, 0.42))], width=0.075)


def ability_unbreakable(coll):
    """The Breaker's iron helm, square to the view, with guard arcs on both sides."""
    m = Matrix.Rotation(math.radians(180 - 14), 4, "Z") @ Matrix.Translation((0, 0, -4.6))
    copy_parts(coll, "Kit_Breaker", m, only=("Head", "Head_Helm", "Head_Aventail"))
    for sx in (-1, 1):
        for r, w in ((1.25, 0.08), (1.55, 0.07)):
            pts = arc_pts((0.0, 0.05), r, r * 1.05, 180 - 48 if sx < 0 else -48, 180 + 48 if sx < 0 else 48, 14)
            polyline(coll, pts, width=w, name="guard")


def icon_arrow(coll, nock, d, length=2.2):
    """A stout arrow for the small icons (the real Hero_Arrow is too thin to read at 40 px): shaft, broadhead and
    three fletching vanes, its nock at `nock` pointing along d."""
    d = V(d).normalized()
    side = d.cross(V((0, -1, 0))).normalized()
    head_base = V(nock) + d * (length - 0.34)

    def shaft(bm):
        cyl(bm, V(nock), head_base + d * 0.04, 0.045, 8)

    def head(bm):
        n = side.cross(d)
        loft(bm, [[head_base + side * 0.05, head_base + n * 0.03, head_base - side * 0.05, head_base - n * 0.03],
                  [head_base + d * 0.12 + side * 0.15, head_base + d * 0.12 + n * 0.03, head_base + d * 0.12 - side * 0.15,
                   head_base + d * 0.12 - n * 0.03]], tip1=head_base + d * 0.36)

    def fletching(bm):
        n = side.cross(d)
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2
            out = side * math.cos(a) + n * math.sin(a)
            p0 = V(nock) + d * 0.1
            p1 = V(nock) + d * 0.55
            vane = [p0 + out * 0.03, p1 + out * 0.03, p1 + out * 0.05 - d * 0.04, p0 + out * 0.17 + d * 0.06]
            thin = out.cross(d).normalized() * 0.012
            loft(bm, [[q - thin for q in vane], [q + thin for q in vane]])

    part(coll, "shaft", shaft, "uf_wood", 30)
    part(coll, "head", head, "uf_steel", 20)
    part(coll, "fletching", fletching, "uf_feather", 20)


def ability_volley(coll):
    """Arrows falling steeply in a close volley, streaks behind them, onto a marked spot."""
    d = V((0.42, 0.0, -1.0)).normalized()
    for i, (x, z) in enumerate(((-0.62, 1.55), (0.05, 1.8), (0.62, 1.38))):
        nock = V((x, -0.05 * i, z))
        icon_arrow(coll, nock, d)
        tail = nock - d * 0.2
        lines(coll, [((tail.x, tail.z), ((tail - d * 0.55).x, (tail - d * 0.55).z))], width=0.09, name="trail")
    polyline(coll, arc_pts((0.95, -0.72), 0.78, 0.22, 0, 360, 24), width=0.08, name="mark")


def ability_snare(coll):
    """An iron-jawed snare set open on the ground: a ring of teeth round the pan, the springs out to both sides,
    a short chain."""
    R = 0.85

    def frame(bm):
        box(bm, (0, 0, 0.02), (1.8, 0.16, 0.05), 0.02)
        for sx in (-1, 1):
            pts = [V((sx * 0.88, 0.0, 0.07)), V((sx * 1.12, 0.0, 0.13)), V((sx * 1.36, 0.0, 0.11)), V((sx * 1.46, 0.0, 0.04))]
            sweep_b(bm, pts, 0.11, seg=4, flat=0.3, up=V((0, 1, 0)), phase=math.pi / 4)
            torus(bm, (sx * 0.88, 0, 0.08), 0.16, 0.045, seg=12, rseg=4, axis="X")

    def jaws(bm):
        for sy in (-1, 1):
            pts = [V((R * math.cos(a), sy * R * math.sin(a), 0.08)) for a in (math.pi * i / 16 for i in range(17))]
            sweep_b(bm, pts, 0.085, seg=6, flat=0.6, up=V((0, 0, 1)))

    def teeth(bm):
        for sy in (-1, 1):
            for i in range(1, 10):
                a = math.pi * i / 10
                base = V((R * math.cos(a), sy * R * math.sin(a), 0.1))
                inward = V((-math.cos(a), -sy * math.sin(a), 0.0))
                tangent = V((-math.sin(a), sy * math.cos(a), 0.0))
                tip = base + V((0, 0, 0.46)) + inward * 0.12
                vs = [bm.verts.new(base + tangent * 0.085), bm.verts.new(base - tangent * 0.085),
                      bm.verts.new(base - inward * 0.035), bm.verts.new(tip)]
                bm.faces.new((vs[0], vs[1], vs[2]))
                bm.faces.new((vs[0], vs[3], vs[1]))
                bm.faces.new((vs[1], vs[3], vs[2]))
                bm.faces.new((vs[2], vs[3], vs[0]))

    def pan(bm):
        cyl(bm, (0, 0, 0.04), (0, 0, 0.12), 0.34, 20)
        box(bm, (0.0, -0.48, 0.1), (0.09, 0.4, 0.04), 0.01)                 # the dog that holds the jaws down

    def chain(bm):
        start = V((0.0, 0.92, 0.05))
        for i in range(4):
            torus(bm, start + V((0.05 * i, 0.15 * i, 0.0)), 0.08, 0.026, seg=10, rseg=4, axis="X" if i % 2 else "Z")

    objs = [part(coll, "frame", frame, "uf_iron_worn"), part(coll, "jaws", jaws, "uf_iron_worn", 50),
            part(coll, "teeth", teeth, "uf_steel", 10), part(coll, "pan", pan, "uf_iron"),
            part(coll, "chain", chain, "uf_iron_worn", 50)]
    transform(objs, Matrix.Rotation(math.radians(62), 4, "X") @ Matrix.Rotation(math.radians(-8), 4, "Z"))


def ability_shield_charge(coll):
    """The kite shield leaning into a rush, speed streaks behind it and impact arcs ahead."""
    # The shield's face looks along -s (its frame): turn s away from the camera (+Y) so the face looks at us, its
    # top (f is along the forearm, u the shield's top) tipped forward into the rush.
    s = V((0.15, 1.0, 0.08)).normalized()
    f = V((-0.2, 0.05, 0.98))
    f = (f - s * f.dot(s)).normalized()
    rot = Matrix.Rotation(math.radians(-14), 4, "Y") @ Matrix((s, f, s.cross(f))).transposed().to_4x4()
    copy_parts(coll, "Hero_KiteShield", rot)
    lines(coll, [((-1.55, 0.9), (-2.45, 0.9)), ((-1.75, 0.2), (-2.85, 0.2)), ((-1.6, -0.5), (-2.5, -0.5))], width=0.09)
    for r in (0.5, 0.82):
        polyline(coll, arc_pts((1.0, 0.1), r, r * 1.3, -55, 55, 12), width=0.08, name="impact")


def ability_rally_banner(coll):
    """The Knight's red banner with the gold star on a planted pole, a ring of rally round its foot."""
    def pole(bm):
        cyl(bm, (0, 0, -1.9), (0, 0, 1.7), 0.055, 10)
        cyl(bm, (-0.72, 0, 1.52), (0.72, 0, 1.52), 0.04, 8)               # the crossbar

    def finial(bm):
        lathe(bm, [(1.68, 0.0), (1.68, 0.07), (1.76, 0.09), (1.86, 0.05), (2.08, 0.0)], seg=8, axis="Z", phase=math.pi / 8)
        for sx in (-1, 1):
            sphere(bm, (sx * 0.76, 0, 1.52), 0.06, subdiv=1)

    def cloth(bm):
        cols = 9
        rows_z = [1.46, 1.1, 0.6, 0.1, -0.35, -0.6]
        rings = []
        for k, z in enumerate(rows_z):
            ring_f, ring_b = [], []
            for i in range(cols + 1):
                x = -0.64 + 1.28 * i / cols
                zz = z
                if k == len(rows_z) - 1:                  # swallow-tailed hem
                    zz = -0.62 + 0.36 * (1.0 - abs(x) / 0.64)
                wave = 0.05 * math.sin(x * 5.0 + 0.5 * k)
                ring_f.append(V((x, wave - 0.02, zz)))
                ring_b.append(V((x, wave + 0.02, zz)))
            rings.append(ring_f + list(reversed(ring_b)))
        loft(bm, rings)

    def star(bm):
        c = V((0.0, -0.075, 0.55))
        for k in range(8):
            a = math.pi / 2 + k * math.pi / 4
            ln = 0.42 if k % 2 == 0 else 0.25
            tip = c + V((math.cos(a) * ln, 0, math.sin(a) * ln))
            side = V((-math.sin(a), 0, math.cos(a))) * 0.07
            vs = [bm.verts.new(c + side), bm.verts.new(tip), bm.verts.new(c - side), bm.verts.new(c + V((0, -0.03, 0)))]
            bm.faces.new((vs[0], vs[1], vs[3]))
            bm.faces.new((vs[1], vs[2], vs[3]))
            bm.faces.new((vs[2], vs[0], vs[3]))
            bm.faces.new((vs[0], vs[2], vs[1]))
        torus(bm, c, 0.13, 0.025, seg=16, rseg=4, axis="Y")

    def trim(bm):
        cyl(bm, (-0.66, -0.03, 1.4), (0.66, -0.03, 1.4), 0.03, 6)

    objs = [part(coll, "pole", pole, "uf_wood"), part(coll, "finial", finial, "uf_gold"),
            part(coll, "cloth", cloth, "uf_banner", 50), part(coll, "star", star, "uf_gold", 10),
            part(coll, "trim", trim, "uf_gold")]
    transform(objs, Matrix.Rotation(math.radians(-22), 4, "Z"))
    pts = arc_pts((0.0, -1.95), 1.1, 0.3, 200, 340, 14)
    polyline(coll, pts, width=0.07, name="ring")


def ability_fireball(coll):
    """A fireball streaking down to the right: a white-hot core in layered flames that tear into tongues behind it,
    a few embers trailing."""
    d = V((0.72, 0.0, -0.62)).normalized()
    side = d.cross(V((0, -1, 0))).normalized()
    noise = Lumps(13, 2.2)

    def flame(bm, length, radius, seed, y):
        nz = Lumps(seed, 2.6)
        rings = []
        n = 10
        for i in range(n + 1):
            t = i / n                                        # 0 at the head, 1 at the tail
            c = -d * (length * t) + V((0, y, 0))
            rr = radius * (math.cos(t * math.pi / 2) ** 0.7) * (1.0 if t > 0 else 0.85)
            ring = []
            for j in range(14):
                a = 2 * math.pi * j / 14
                off = side * math.cos(a) + V((0, -1, 0)) * math.sin(a)
                k = 1.0 + 0.32 * nz(c * 2.0 + off) * t + 0.12 * noise(off * 3.0)
                ring.append(c + off * rr * k)
            rings.append(ring)
        loft(bm, rings, tip0=d * radius * 0.95 + V((0, y, 0)), tip1=-d * (length * 1.12) + V((0, y, 0)))

    def tongues(bm, y, scale):
        for k, (spread, ln) in enumerate(((0.55, 1.9), (0.0, 2.5), (-0.5, 1.8), (0.28, 2.2), (-0.25, 2.0))):
            base = -d * 0.4 + side * spread * 0.55 * scale + V((0, y, 0))
            tip = base - d * ln * scale + side * spread * 0.6 * scale
            mid = base.lerp(tip, 0.5) + side * 0.12 * math.sin(k * 1.7) * scale
            pts = spline([base, mid, tip], n=4)
            sweep_b(bm, pts, lambda t, s=scale: 0.22 * s * (1.0 - t) ** 0.8, seg=8, tip=True)

    part(coll, "outer", lambda bm: (flame(bm, 2.0, 0.82, 3, 0.25), tongues(bm, 0.3, 1.0)), "uf_fire_out", 60)
    part(coll, "mid", lambda bm: (flame(bm, 1.4, 0.62, 7, 0.0), tongues(bm, 0.05, 0.7)), "uf_fire_mid", 60)
    part(coll, "core", lambda bm: sphere(bm, d * 0.1 + V((0, -0.45, 0)), 0.38, scale=(1, 1, 1), subdiv=3),
         "uf_fire_core", 60)

    def embers(bm):
        r = random.Random(2)
        for i in range(7):
            c = -d * r.uniform(1.4, 2.8) + V((r.uniform(-0.6, 0.6), -0.5, r.uniform(-0.5, 0.6)))
            sphere(bm, c, r.uniform(0.045, 0.075), subdiv=1)
    part(coll, "embers", embers, "uf_spark", 60)


def ability_frost_nova(coll):
    """A ring of ice shards bursting out round the caster's feet, frost on the ground and a burst at the middle."""
    def shards(bm):
        r = random.Random(17)
        for i in range(11):
            a = 2 * math.pi * i / 11 + 0.2
            out = V((math.cos(a), math.sin(a), 0))
            base = out * 1.05
            ln = r.uniform(0.65, 1.05)
            dirv = (out * 0.75 + V((0, 0, 1.0))).normalized()
            seg = 5
            rings = []
            for t, rr in ((0.0, 0.11), (0.08, 0.14), (0.62, 0.12)):
                c = base + dirv * (ln * t)
                u = dirv.orthogonal().normalized()
                w = dirv.cross(u)
                rings.append([c + (u * math.cos(2 * math.pi * j / seg + a) + w * math.sin(2 * math.pi * j / seg + a)) * rr
                              for j in range(seg)])
            loft(bm, rings, tip1=base + dirv * ln)
            small = base * 0.82 + out.cross(V((0, 0, 1))) * 0.22
            dirs = (out * 0.5 + V((0, 0, 1.0))).normalized()
            loft(bm, [[small + (dirs.orthogonal().normalized() * math.cos(2 * math.pi * j / 4) +
                                dirs.cross(dirs.orthogonal().normalized()) * math.sin(2 * math.pi * j / 4)) * 0.06
                       for j in range(4)]], cap1=False, tip1=small + dirs * 0.38)

    def frost(bm):
        band_ring(bm, (0, 0, 0.0), "Z", 0.62, 1.32, 0.03, seg=44)

    def burst(bm):
        for k in range(6):
            a = 2 * math.pi * k / 6
            d = V((math.cos(a), math.sin(a), 0))
            strip(bm, d * 0.12, d * 0.52, 0.07, 0.03, V((0, 0, 1)))
            for sgn in (-1, 1):
                b = d.cross(V((0, 0, 1))) * sgn
                strip(bm, d * 0.34, d * 0.34 + (d + b).normalized() * 0.14, 0.045, 0.03, V((0, 0, 1)))

    objs = [part(coll, "shards", shards, "uf_frost", 15), part(coll, "frost", frost, "uf_ice", 40),
            part(coll, "burst", burst, "uf_frost", 10)]
    transform(objs, Matrix.Rotation(math.radians(58), 4, "X"))


def ability_mending_light(coll):
    """A warm mote of light with a four-pointed glint and a halo, over a soft ring on the ground."""
    part(coll, "orb", lambda bm: sphere(bm, (0, 0, 0.35), 0.42, subdiv=3), "uf_light", 60)

    def glint(bm):
        c = V((0, 0.1, 0.35))
        for a, ln in ((90, 1.25), (0, 1.0), (180, 1.0), (270, 0.9), (45, 0.5), (135, 0.5), (225, 0.5), (315, 0.5)):
            r = math.radians(a)
            d = V((math.cos(r), 0, math.sin(r)))
            side = V((-d.z, 0, d.x)) * (0.09 if ln > 0.6 else 0.05)
            vs = [bm.verts.new(c + side), bm.verts.new(c + d * ln), bm.verts.new(c - side), bm.verts.new(c + V((0, 0.04, 0)))]
            bm.faces.new((vs[0], vs[1], vs[2]))
            bm.faces.new((vs[0], vs[3], vs[1]))
            bm.faces.new((vs[1], vs[3], vs[2]))
            bm.faces.new((vs[2], vs[3], vs[0]))
    part(coll, "glint", glint, "uf_rune_gold", 10)

    def halo(bm):
        torus(bm, (0, 0, 0.35), 0.72, 0.028, seg=36, rseg=4, axis="Z")
    h = part(coll, "halo", halo, "uf_rune_gold", 30)
    h.matrix_world = (Matrix.Translation((0, 0, 0.35)) @ Matrix.Rotation(math.radians(68), 4, "X") @
                      Matrix.Translation((0, 0, -0.35)))

    def motes(bm):
        for c, rr in (((-0.95, -0.2, 1.05), 0.06), ((0.9, -0.2, 1.25), 0.05), ((1.05, -0.2, -0.15), 0.055),
                      ((-0.8, -0.2, -0.4), 0.045)):
            sphere(bm, c, rr, subdiv=1)
    part(coll, "motes", motes, "uf_light", 60)
    polyline(coll, arc_pts((0.0, -1.1), 1.25, 0.32, 0, 360, 28), width=0.07, name="ring", finish="uf_rune_gold")


def ability_sanctuary(coll):
    """The Cleric's ward stone with glowing runes and a crystal, under an arc of light."""
    def plinth(bm):
        box(bm, (0, 0, 0.12), (1.5, 1.1, 0.24), 0.05)
        box(bm, (0, 0, 0.32), (1.1, 0.85, 0.18), 0.04)

    def stone(bm):
        rings = []
        for z, w, dd in ((0.38, 0.72, 0.5), (1.2, 0.7, 0.48), (2.0, 0.64, 0.45), (2.5, 0.52, 0.4), (2.75, 0.3, 0.3)):
            rings.append([V((w / 2 * math.cos(2 * math.pi * i / 12) * (1.12 if abs(math.cos(2 * math.pi * i / 12)) > 0.7 else 1.0),
                             dd / 2 * math.sin(2 * math.pi * i / 12), z)) for i in range(12)])
        loft(bm, rings)

    def runes(bm):
        for k, z in enumerate((2.18, 1.8, 1.42, 1.04, 0.68)):
            rune(bm, k * 3 + 1, V((0.0, -0.235 - 0.004, z)), V((1, 0, 0)), V((0, 0, 1)), V((0, -1, 0)), 0.3,
                 width=0.05, depth=0.02)

    def crystal(bm):
        lathe(bm, [(2.68, 0.0), (2.76, 0.13), (3.1, 0.12), (3.32, 0.0)], seg=6, axis="Z", phase=0.3)

    objs = [part(coll, "plinth", plinth, "uf_rock"), part(coll, "stone", stone, "uf_stone_pale", 40),
            part(coll, "runes", runes, "uf_rune_gold", 10), part(coll, "crystal", crystal, "uf_light", 10)]
    transform(objs, Matrix.Rotation(math.radians(-18), 4, "Z") @ Matrix.Translation((0, 0, -1.6)))
    polyline(coll, arc_pts((0.0, -1.2), 1.55, 2.6, 8, 172, 18), width=0.08, name="ward", finish="uf_rune_gold")


def ability_powder_bomb(coll):
    """The lit powder keg in flight: a spark at the fuse and the arc of its throw."""
    m = Matrix.Rotation(math.radians(-34), 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "Z") @ Matrix.Scale(3.0, 4)
    copy_parts(coll, "Throw_BlastPowder", m)
    tip = m @ V((0.026, 0.334, 0.118))
    part(coll, "spark", lambda bm: sphere(bm, tip + V((0, -0.08, 0)), 0.09, subdiv=2), "uf_spark", 60)
    segs = []
    for k in range(8):
        a = math.radians(k * 45 + 20)
        r0, r1 = 0.17, 0.38 if k % 2 == 0 else 0.3
        segs.append(((tip.x + r0 * math.cos(a), tip.z + r0 * math.sin(a)), (tip.x + r1 * math.cos(a), tip.z + r1 * math.sin(a))))
    lines(coll, segs, width=0.045, name="sparks")
    polyline(coll, arc_pts((-0.2, -0.9), 1.25, 0.85, 160, 205, 8), width=0.07, name="arc")


def ability_quickdraw(coll):
    """A flintlock snapped up and fired: speed streaks behind it, the flash at the muzzle."""
    m = weapon_frame(V((0.0, 0.0, 0.0)), (1.0, 0.0, 0.5), (-0.45, 0.0, 1.0), 1.0)
    copy_parts(coll, "Hero_Flintlock", m)
    muzzle = m @ V((0.0, 1.3, 0.34))
    d = V((1.0, 0.0, 0.5)).normalized()
    part(coll, "flash", lambda bm: sphere(bm, muzzle + d * 0.1 + V((0.0, -0.1, 0.0)), 0.1, scale=(1.3, 1, 1.3), subdiv=2),
         "uf_spark", 60)
    segs = []
    base = math.degrees(math.atan2(d.z, d.x))
    for k in range(7):
        a = math.radians(base - 60 + k * 20)
        r1 = 0.34 if k % 2 == 0 else 0.27
        c = muzzle + d * 0.16
        segs.append(((c.x + 0.14 * math.cos(a), c.z + 0.14 * math.sin(a)), (c.x + r1 * math.cos(a), c.z + r1 * math.sin(a))))
    lines(coll, segs, width=0.04, name="flash_lines")
    back = V((-d.x, 0, -d.z))
    side = V((-d.z, 0, d.x))
    streaks = []
    for off, ln in ((0.28, 0.5), (0.0, 0.62), (-0.28, 0.46)):
        a = V((0.0, 0, 0.1)) + side * off + back * 0.3
        b = a + back * ln
        streaks.append(((a.x, a.z), (b.x, b.z)))
    lines(coll, streaks, width=0.05, name="speed")


# ---------------------------------------------------------------------------
# Image list
# ---------------------------------------------------------------------------

ICONS = [(name, portrait(name.split("_", 1)[1])) for name in PORTRAITS] + [
    ("Ability_Earthsplitter", ability_earthsplitter), ("Ability_Unbreakable", ability_unbreakable),
    ("Ability_Volley", ability_volley), ("Ability_Snare", ability_snare),
    ("Ability_ShieldCharge", ability_shield_charge), ("Ability_RallyBanner", ability_rally_banner),
    ("Ability_Fireball", ability_fireball), ("Ability_FrostNova", ability_frost_nova),
    ("Ability_MendingLight", ability_mending_light), ("Ability_Sanctuary", ability_sanctuary),
    ("Ability_PowderBomb", ability_powder_bomb), ("Ability_Quickdraw", ability_quickdraw),
    ("Item_TraumaPad", m_poultice), ("Item_Medkit", m_draught), ("Item_Adrenaline", m_tonic),
    ("Item_Lifeline", m_feather_charm), ("Item_LightVest", m_jerkin), ("Item_HeavyVest", m_hauberk),
    ("Item_Helmet", m_helm), ("Item_GasMask", m_herb_mask), ("Item_AmmoBox", m_quiver_shot),
    ("Item_Frag", throwable("Throw_FireFlask", Matrix.Rotation(math.radians(200), 4, "Z"))),
    ("Item_PipeBomb", throwable("Throw_BlastPowder", weapon_frame(V((0, 0, 0)), (0.72, -0.35, 0.6),
                                                                  (-0.55, -0.25, 0.8)))),
    ("Item_Flashbang", throwable("Throw_FlashPowder", Matrix.Rotation(math.radians(-14), 4, "Z"))),
    ("Item_Molotov", throwable("Throw_OilFlask", Matrix.Rotation(math.radians(-10), 4, "Y") @
                               Matrix.Rotation(math.radians(-20), 4, "Z"))),
]


# ---------------------------------------------------------------------------
# Review renders of the Throw_* models (compose_ui_fantasy.py lays them out)
# ---------------------------------------------------------------------------

THROW_VIEWS = [("front (-Y)", (0.0, 1.0, -0.1)), ("three-quarter", (-0.65, 0.65, -0.4)), ("side (+X)", (-1.0, 0.0, -0.1)),
               ("top", (0.0, 0.25, -1.0))]


def origin_cross(coll, c):
    def build(bm):
        for axis in ((0.09, 0, 0), (0, 0.09, 0), (0, 0, 0.09)):
            cyl(bm, V(c) - V(axis), V(c) + V(axis), 0.006, 6)
    return part(coll, "origin", build, "marker")


def render_throwables(cam):
    import json
    scene = bpy.context.scene
    old_res = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x = scene.render.resolution_y = 360
    os.makedirs(RAW_THROW, exist_ok=True)
    layout = {"throwables": []}
    for name in THROWABLES:
        old = TF.REPLACES[name][0]
        new_objs = [o for o in props.prop_objects(name) if o.name.split("__", 1)[1] not in props.MARKER_NAMES]
        lo, hi = RG.bbox(new_objs)
        size = hi - lo
        entry = {"name": name, "views": [],
                 "title": "%s (was %s)   %.2f x %.2f x %.2f studs (x, y, z)   %d tris   parts: %s" % (
                     name, old, size.x, size.y, size.z, PG.tri_count(new_objs),
                     ", ".join(o.name.split("__", 1)[1] for o in new_objs))}
        for i, (label, d) in enumerate(THROW_VIEWS):
            d = V(d).normalized()
            up = V((0, 0, 1)) if abs(d.z) < 0.9 else V((0, 1, 0))
            right = d.cross(up).normalized()
            coll = UG.new_collection("UIF_T_%s_%d" % (name, i))
            copy_parts(coll, old, Matrix.Translation(-right * 0.45))
            copy_parts(coll, name, Matrix.Translation(right * 0.45))
            origin_cross(coll, right * 0.45)
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = 1.7
            cam.location = -d * 30
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            cam.data.clip_end = 100
            coll.hide_render = False
            path = os.path.join(RAW_THROW, "%s_%d.png" % (name, i))
            UG.render(path)
            coll.hide_render = True
            entry["views"].append({"label": label + ("   (%s left)" % old if i == 0 else ""), "file": path})
        layout["throwables"].append(entry)
        print("THROW", entry["title"])
    with open(os.path.join(RAW_THROW, "layout.json"), "w") as fh:
        json.dump(layout, fh, indent=1)
    scene.render.resolution_x, scene.render.resolution_y = old_res


def main():
    os.makedirs(RAW_DIR, exist_ok=True)
    cam = UG.setup()
    ensure_throwables()
    only = C.script_args()
    if only == ["throwables"]:
        render_throwables(cam)
        print("UI_OK")
        return
    for name, build in ICONS:
        if only and name not in only:
            continue
        coll = UG.new_collection("UIF_" + name)
        kind = build(coll)
        glow_strengths()
        objs = [o for o in coll.objects if o.type == "MESH"]
        if isinstance(kind, tuple) and kind[0] == "portrait":
            d = PORTRAIT_VIEW.normalized()
            right = d.cross(V((0, 0, 1))).normalized()
            up = right.cross(d).normalized()
            target = PORTRAIT_TARGET + right * kind[1][0] + up * kind[1][1]
            cam.location = target - d * 60
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            cam.data.ortho_scale = PORTRAIT_SCALE
            cam.data.clip_end = 200
        else:
            frame_camera(cam, objs, margin=1.16 if name.startswith("Item_") else 1.2)
        coll.hide_render = False
        UG.render(os.path.join(RAW_DIR, name + ".png"))
        coll.hide_render = True
        print("UI", name)
    print("UI_OK")


if __name__ == "__main__":
    main()
