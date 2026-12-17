"""World props of the fantasy turn (docs/FANTASY.md), registered into props.BUILDERS. They replace the modern ones
at the same contract sizes:

| Model | Replaces | Size (studs) | Parts |
| Wardfire | Beacon | 3 x 3 base, 11 tall | Plinth, Stone, BrazierStem, Brazier, Glow (the runes down the stone and the coals) |
| WayfarerCache | SupplyCache | 3.6 x 2.4, 4.3 tall (the lantern post) | Chest, ChestBand, Lid, Goods, LanternPost, LanternArm, LanternCap, Glow |
| SpeakingStone | RadioSet | 1.6 x 1.3, 2.5 tall (waist-high) | Base, Stone, Glow (the sigil) |
| Airship | Chopper | 30 long | Envelope, EnvelopeCap, Fin, Rope, Frame, Gondola, GondolaRail, Cabin, PropellerPort, PropellerStarboard, Glow |

Props frame as gadgets_grounded.py: origin at the bottom centre, the front towards Blender +Y (the FBX export maps
it to Roblox -Z, AssetLoader.normaliseProp turns uploaded props to face the placement CFrame's LookVector), up +Z,
no markers. The airship, like the evac boat, has its origin and a `Pivot` marker on the gondola's deck (the
hull hangs 2.1 below it) and its bow towards +Y; its two propellers are separate parts with their origin at their
hubs, so the game can spin them. Glow parts are lit by the game (BeaconService: warm when the wardfire burns,
dark glass when it doesn't). Deterministic: seeded noise only.
"""

import math
import random

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import props
from heroes_fantasy import RUNES, loft, rune, strip  # noqa: F401
from infected_grounded import Lumps, spline
from props_grounded import FINISH_MATERIAL, add_finish, box, cyl, gpart, lathe, marker, rx, ry, rz, sphere, torus, \
    _new, xform

for _name, _key, _rgb, _rough in (
    ("fp_plinth", "stone", (0.45, 0.43, 0.39), 0.95), ("fp_stone", "stone", (0.34, 0.355, 0.37), 0.9),
    ("fp_stone_warm", "stone", (0.41, 0.39, 0.36), 0.9), ("fp_iron", "iron", (0.21, 0.20, 0.19), 0.75),
    ("fp_glow_ward", "glow", (1.0, 0.75, 0.45), 0.4),
    ("fp_chest", "planks", (0.44, 0.30, 0.18), 0.8), ("fp_lid", "planks", (0.40, 0.27, 0.16), 0.8),
    ("fp_band", "iron", (0.25, 0.23, 0.21), 0.7), ("fp_goods", "cloth", (0.55, 0.47, 0.34), 0.9),
    ("fp_post", "wood", (0.31, 0.22, 0.14), 0.85), ("fp_lantern", "steel", (0.17, 0.16, 0.15), 0.55),
    ("fp_glow_lantern", "glow", (1.0, 0.78, 0.50), 0.4),
    ("fp_sigil_stone", "stone", (0.36, 0.37, 0.40), 0.9), ("fp_glow_sigil", "glow", (0.47, 0.84, 1.0), 0.4),
    ("fp_envelope", "canvas", (0.72, 0.64, 0.50), 0.9), ("fp_cap", "leather", (0.38, 0.25, 0.15), 0.75),
    ("fp_hull", "planks", (0.38, 0.26, 0.16), 0.8), ("fp_rail", "wood", (0.29, 0.20, 0.12), 0.8),
    ("fp_rope", "cloth", (0.54, 0.46, 0.32), 0.9), ("fp_fin", "canvas", (0.46, 0.17, 0.12), 0.9),
    ("fp_prop", "wood", (0.33, 0.22, 0.13), 0.7), ("fp_frame", "wood", (0.26, 0.18, 0.11), 0.8),
    ("fp_cabin", "planks", (0.33, 0.23, 0.15), 0.85), ("fp_glow_ship", "glow", (1.0, 0.72, 0.42), 0.4),
):
    add_finish(_name, _key, _rgb, _rough)
FINISH_MATERIAL.setdefault("fp_plinth", "Cobblestone")


def noise3(seed, freq=1.6):
    n = Lumps(seed, freq)
    return lambda p: n(p)


def hewn(bm, rings_spec, seed, rough=0.05, freq=1.4):
    """A rough-hewn stone: lofted rings [(z, [(x, y), ...])] (same point count, CCW seen from above), the points
    pushed in and out a little by deterministic noise; a flat-ish cap at the top."""
    noise = noise3(seed, freq)
    rings = []
    for z, pts in rings_spec:
        front = max(q[1] for q in pts)
        ring = []
        for x, y in pts:
            p = Vector((x, y, z))
            d = Vector((x, y, 0.0))
            d = d.normalized() if d.length > 1e-6 else Vector((0, 0, 0))
            k = 0.15 if y > front - 1e-6 else 1.0                       # the carved front face stays flat
            ring.append(p + d * (rough * k * noise(p)))
        rings.append(ring)
    loft(bm, rings)


def section(w, d, chamfer, ox=0.0, oy=0.0):
    """Plan section of a cut stone (x across, y front-back, the front at +y): a rectangle w x d with chamfered
    corners, CCW. chamfer: one value, or four (back-right, front-right, front-left, back-left) for a hewn,
    uneven stone; (ox, oy) shifts the ring (a lean)."""
    hw, hd = w / 2, d / 2
    br, fr, fl, bl = chamfer if isinstance(chamfer, (tuple, list)) else (chamfer,) * 4
    pts = [(hw - br, -hd), (hw, -hd + br), (hw, hd - fr), (hw - fr, hd), (-hw + fl, hd), (-hw, hd - fl), (-hw, -hd + bl),
           (-hw + bl, -hd)]
    return [(x + ox, y + oy) for x, y in pts]


# ---------------------------------------------------------------------------
# Wardfire: a rune-cut standing stone on a two-step plinth, an iron brazier clamped on its top. The runes down
# its front and the coals in the bowl are the Glow part (lit when the wardfire is kindled).
# ---------------------------------------------------------------------------

WF_STONE_TOP = 8.55
WF_BOWL_RIM = 10.45


def build_wardfire(col):
    p = "Wardfire"

    def plinth(bm):
        r = random.Random(101)
        for k in range(8):                                       # lower ring of eight cut blocks
            a = 2 * math.pi * (k + 0.5) / 8
            c = Vector((1.12 * math.cos(a), 1.12 * math.sin(a), 0.13))
            box(bm, c, (0.92, 0.58, 0.26 + r.uniform(-0.03, 0.03)), 0.06, rot=rz(math.degrees(a) + 90 + r.uniform(-4, 4)),
                seg=1)
        box(bm, (0, 0, 0.13), (1.55, 1.55, 0.26), 0.06)          # core
        for k in range(4):                                       # upper step: four slabs round the stone's foot
            a = 2 * math.pi * k / 4 + math.pi / 4
            c = Vector((0.66 * math.cos(a), 0.66 * math.sin(a), 0.36))
            box(bm, c, (0.86, 0.86, 0.22 + 0.02 * (k % 2)), 0.05, rot=rz(math.degrees(a) + r.uniform(-6, 6)))
        for k in range(5):                                       # loose stones on the ground
            a = r.uniform(0, 2 * math.pi)
            rr = r.uniform(1.55, 1.8)
            c = Vector((rr * math.cos(a), rr * math.sin(a), 0.09))
            box(bm, c, (r.uniform(0.25, 0.42), r.uniform(0.2, 0.35), 0.18), 0.05, rot=rz(r.uniform(0, 90)))

    stone_rings = []
    for z, w, d, ch, ox in ((0.3, 1.44, 1.06, (0.26, 0.2, 0.3, 0.22), 0.0), (1.3, 1.4, 1.02, (0.3, 0.2, 0.26, 0.3), 0.02),
                            (2.7, 1.32, 0.97, (0.24, 0.18, 0.22, 0.34), 0.05), (4.3, 1.27, 0.93, (0.2, 0.18, 0.2, 0.26), 0.07),
                            (5.8, 1.17, 0.87, (0.26, 0.17, 0.19, 0.2), 0.06), (7.0, 1.08, 0.81, (0.22, 0.16, 0.18, 0.3), 0.04),
                            (8.0, 1.0, 0.76, (0.2, 0.15, 0.16, 0.24), 0.02), (WF_STONE_TOP, 0.88, 0.66, (0.24, 0.2, 0.2, 0.26), 0.0)):
        stone_rings.append((z, section(w, d, ch, ox)))

    def stone(bm):
        hewn(bm, stone_rings, 102, rough=0.085, freq=1.7)

    def front_y(z):
        """y of the stone's front face (+y) at height z (its flat middle)."""
        for (z0, pts0), (z1, pts1) in zip(stone_rings, stone_rings[1:]):
            if z0 <= z <= z1:
                d0 = max(q[1] for q in pts0)
                d1 = max(q[1] for q in pts1)
                return d0 + (d1 - d0) * (z - z0) / (z1 - z0)
        return max(q[1] for q in stone_rings[-1][1])

    def glow(bm):
        # a column of runes down the front face, framed by two carved lines
        zs = [7.35, 6.6, 5.85, 5.1, 4.35, 3.6, 2.85, 2.1]
        for k, z in enumerate(zs):
            y = front_y(z) + 0.014
            rune(bm, (k * 5 + 2) % len(RUNES), Vector((0.06, y, z)), Vector((1, 0, 0)), Vector((0, 0.05, 1)),
                 Vector((0, 1, 0)), 0.52, width=0.075, depth=0.03)
        for x in (-0.3, 0.36):
            strip(bm, Vector((x + 0.05, front_y(1.7) + 0.014, 1.7)), Vector((x + 0.03, front_y(7.8) + 0.014, 7.8)), 0.04,
                  0.025, Vector((0, 1, 0)), ext=0.0)
        # the coals in the bowl: a lumpy mound
        noise = noise3(103, 3.0)
        rings = []
        for i in range(5):
            t = i / 4
            rr = 0.82 * math.cos(t * math.pi / 2) + 0.02
            z = WF_BOWL_RIM - 0.28 + 0.32 * math.sin(t * math.pi / 2)
            ring = []
            for j in range(14):
                a = 2 * math.pi * j / 14
                q = Vector((rr * math.cos(a), rr * math.sin(a), z))
                ring.append(q + Vector((0, 0, 0.08 * noise(q))))
            rings.append(ring)
        loft(bm, rings, cap0=True, cap1=True)
        # runes round the brazier's rim band
        for k in range(8):
            a = 2 * math.pi * k / 8 + math.pi / 8
            nrm = Vector((math.cos(a), math.sin(a), 0))
            c = nrm * 1.075 + Vector((0, 0, WF_BOWL_RIM - 0.2))
            rune(bm, k + 3, c, Vector((-math.sin(a), math.cos(a), 0)), Vector((0, 0, 1)), nrm, 0.2, width=0.035,
                 depth=0.015)

    def brazier(bm):
        # the bowl, its rim band and iron tines round the rim
        lathe(bm, [(9.55, 0.0), (9.55, 0.42), (9.7, 0.7), (9.95, 0.95), (WF_BOWL_RIM - 0.05, 1.06),
                   (WF_BOWL_RIM, 1.1), (WF_BOWL_RIM + 0.05, 1.08), (WF_BOWL_RIM + 0.05, 0.98), (WF_BOWL_RIM - 0.1, 0.94),
                   (9.9, 0.84), (9.75, 0.62), (9.7, 0.0)], seg=16, axis="Z")
        lathe(bm, [(WF_BOWL_RIM - 0.34, 1.06), (WF_BOWL_RIM - 0.32, 1.1), (WF_BOWL_RIM - 0.08, 1.1),
                   (WF_BOWL_RIM - 0.06, 1.07)], seg=16, axis="Z")
        for k in range(8):
            a = 2 * math.pi * k / 8
            base = Vector((1.06 * math.cos(a), 1.06 * math.sin(a), WF_BOWL_RIM))
            tip = base + Vector((0.18 * math.cos(a), 0.18 * math.sin(a), 0.48))
            mid = base.lerp(tip, 0.5) + Vector((0.05 * math.cos(a), 0.05 * math.sin(a), 0))
            from heroes_fantasy import sweep_b
            sweep_b(bm, [base, mid, tip], lambda t: 0.06 * (1 - 0.8 * t), seg=5, tip=True)

    def stem(bm):
        # a collar round the stone's top, four iron straps up to the bowl, and a stub under it
        for z in (7.75, 8.3):
            for k, (x, y, sx, sy) in enumerate(((0, 0.42, 1.16, 0.1), (0, -0.42, 1.16, 0.1), (0.55, 0, 0.1, 0.94),
                                               (-0.55, 0, 0.1, 0.94))):
                box(bm, (x * (1.0 - 0.06 * (z - 7.75)), y * (1.0 - 0.06 * (z - 7.75)), z), (sx, sy, 0.22), 0.02)
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            lo = Vector((0.5 * math.cos(a), 0.4 * math.sin(a), 8.0))
            hi = Vector((0.66 * math.cos(a), 0.66 * math.sin(a), 9.75))
            from heroes_fantasy import sweep_b
            sweep_b(bm, [lo, lo + Vector((0.1 * math.cos(a), 0.1 * math.sin(a), 0.9)), hi], 0.07, seg=6)
            sphere(bm, tuple(lo + Vector((0.08 * math.cos(a), 0.08 * math.sin(a), 0.0))), 0.07, (1, 1, 1), 1)
        cyl(bm, (0, 0, WF_STONE_TOP - 0.05), (0, 0, 9.6), 0.32, 10, r2=0.22)

    return [
        gpart(p + "__Plinth", plinth, "fp_plinth", col),
        gpart(p + "__Stone", stone, "fp_stone", col),
        gpart(p + "__BrazierStem", stem, "fp_iron", col),
        gpart(p + "__Brazier", brazier, "fp_iron", col),
        gpart(p + "__Glow", glow, "fp_glow_ward", col),
    ]


# ---------------------------------------------------------------------------
# WayfarerCache: an iron-banded chest with its lid open on its goods, under a lantern hung from a post.
# ---------------------------------------------------------------------------

WC_W, WC_D, WC_H = 3.1, 1.8, 1.3     # chest body
WC_LID = 105                         # degrees open


def build_wayfarer_cache(col):
    p = "WayfarerCache"
    w, d, h = WC_W, WC_D, WC_H
    z0 = 0.18                        # on feet

    def lid_xform(bm, before):
        # the lid is modelled closed (hinge along the back top edge), then swung open about the hinge
        xform(bm, _new(bm, before), Matrix.Translation((0, -d / 2, z0 + h)) @ rx(WC_LID) @
              Matrix.Translation((0, d / 2, -(z0 + h))))

    def chest(bm):
        t = 0.1
        box(bm, (0, 0, z0 + t / 2), (w, d, t), 0.02)                         # floor
        for y in (-d / 2 + t / 2, d / 2 - t / 2):                           # front and back walls
            box(bm, (0, y, z0 + h / 2), (w, t, h), 0.02)
        for x in (-w / 2 + t / 2, w / 2 - t / 2):
            box(bm, (x, 0, z0 + h / 2), (t, d - 2 * t, h), 0.02)
        for x in (-w / 2 + 0.2, w / 2 - 0.2):                               # feet
            for y in (-d / 2 + 0.2, d / 2 - 0.2):
                box(bm, (x, y, z0 / 2), (0.3, 0.3, z0), 0.03)
        for zz in (z0 + h / 3, z0 + 2 * h / 3):                             # plank seams
            for y in (-d / 2 - 0.004, d / 2 + 0.004):
                box(bm, (0, y, zz), (w - 0.3, 0.012, 0.02))

    def lid(bm):
        before = set(bm.verts)
        # a barrel-top lid: an arc of planks over the chest
        n = 6
        for k in range(n):
            a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
            p0 = Vector((0, -math.cos(a0) * d / 2, z0 + h + math.sin(a0) * 0.42))
            p1 = Vector((0, -math.cos(a1) * d / 2, z0 + h + math.sin(a1) * 0.42))
            mid = (p0 + p1) / 2
            ang = math.degrees(math.atan2(p1.z - p0.z, p1.y - p0.y))
            box(bm, mid, (w, (p1 - p0).length * 1.04, 0.09), 0.015, rot=rx(ang))
        for x in (-w / 2 + 0.04, w / 2 - 0.04):                             # end caps
            pts = [(-d / 2 + 0.02, 0.0)] + [(-math.cos(math.pi * k / 10) * d / 2, math.sin(math.pi * k / 10) * 0.42)
                                             for k in range(11)] + [(d / 2 - 0.02, 0.0)]
            verts0 = [bm.verts.new((x - 0.04, y, z0 + h + zz)) for y, zz in pts]
            verts1 = [bm.verts.new((x + 0.04, y, z0 + h + zz)) for y, zz in pts]
            bm.faces.new(list(reversed(verts0)))
            bm.faces.new(verts1)
            m = len(pts)
            for i in range(m):
                j = (i + 1) % m
                bm.faces.new((verts0[i], verts0[j], verts1[j], verts1[i]))
        lid_xform(bm, before)

    def bands(bm):
        for x in (-1.1, 0.0, 1.1):                                          # bands round the body
            box(bm, (x, -d / 2 - 0.02, z0 + h / 2), (0.16, 0.04, h + 0.02), 0.01)
            box(bm, (x, d / 2 + 0.02, z0 + h / 2), (0.16, 0.04, h + 0.02), 0.01)
            box(bm, (x, 0, z0 - 0.02), (0.16, d + 0.04, 0.04), 0.01)
        for x in (-w / 2, w / 2):                                           # corner brackets
            for y in (-d / 2, d / 2):
                box(bm, (x * 1.005, y * 1.005, z0 + h - 0.12), (0.2, 0.2, 0.24), 0.02)
                box(bm, (x * 1.005, y * 1.005, z0 + 0.12), (0.2, 0.2, 0.24), 0.02)
        box(bm, (0, d / 2 + 0.05, z0 + h - 0.25), (0.26, 0.06, 0.34), 0.02)   # hasp plate (front)
        torus(bm, (0, d / 2 + 0.1, z0 + h - 0.42), 0.09, 0.022, seg=10, rseg=4, axis="X")
        for x in (-w / 2 - 0.04, w / 2 + 0.04):                             # carry rings
            torus(bm, (x, 0, z0 + h * 0.6), 0.16, 0.03, seg=10, rseg=4, axis="X")
        # bands over the open lid
        before = set(bm.verts)
        for x in (-1.1, 1.1):
            for k in range(6):
                a0, a1 = math.pi * k / 6, math.pi * (k + 1) / 6
                p0 = Vector((x, -math.cos(a0) * (d / 2 + 0.02), z0 + h + math.sin(a0) * 0.47))
                p1 = Vector((x, -math.cos(a1) * (d / 2 + 0.02), z0 + h + math.sin(a1) * 0.47))
                ang = math.degrees(math.atan2(p1.z - p0.z, p1.y - p0.y))
                box(bm, (p0 + p1) / 2, (0.16, (p1 - p0).length * 1.06, 0.03), 0.008, rot=rx(ang))
        lid_xform(bm, before)
        # hinges at the back
        for x in (-1.1, 1.1):
            cyl(bm, (x - 0.12, -d / 2 - 0.03, z0 + h), (x + 0.12, -d / 2 - 0.03, z0 + h), 0.05, 8)

    def goods(bm):
        r = random.Random(121)
        zf = z0 + 0.1
        # bundles of cloth, a sack, rolled maps, bottles of tonic
        for k, (x, y, sx, sy, sz) in enumerate(((-1.0, -0.3, 0.8, 0.7, 0.6), (-0.95, 0.4, 0.7, 0.6, 0.5),
                                                (0.95, -0.25, 0.75, 0.75, 0.55), (0.0, 0.42, 1.0, 0.55, 0.45))):
            box(bm, (x, y, zf + sz / 2), (sx, sy, sz), 0.12, seg=2, rot=rz(r.uniform(-12, 12)))
        sphere(bm, (0.15, -0.2, zf + 0.62), 0.5, (1.0, 0.85, 1.25), 2)       # the sack
        for k in range(3):
            cyl(bm, (-0.45 + 0.08 * k, -0.62, zf + 0.75 + 0.1 * k), (0.55 + 0.08 * k, -0.5, zf + 0.85 + 0.08 * k),
                0.07, 8)                                                     # rolled maps
        for k in range(4):
            x = 0.7 + 0.2 * (k % 2)
            y = 0.2 + 0.2 * (k // 2)
            cyl(bm, (x, y, zf + 0.55), (x, y, zf + 0.95), 0.08, 8)
            cyl(bm, (x, y, zf + 0.95), (x, y, zf + 1.07), 0.035, 6)

    post_x, post_y = -w / 2 - 0.3, -d / 2 - 0.3
    post_top = 4.3

    def post(bm):
        cyl(bm, (post_x, post_y, 0.0), (post_x, post_y, post_top), 0.15, 8)
        cyl(bm, (post_x, post_y, post_top), (post_x, post_y, post_top + 0.12), 0.18, 8)
        box(bm, (post_x, post_y, 0.12), (0.5, 0.5, 0.24), 0.04)              # its footing block
        for k in range(3):                                                  # struts at the foot
            a = 2 * math.pi * k / 3 + 0.4
            cyl(bm, (post_x + 0.5 * math.cos(a), post_y + 0.5 * math.sin(a), 0.0), (post_x, post_y, 0.9), 0.06, 6)
        for k in range(4):                                                  # a few wrapped cord bands
            cyl(bm, (post_x, post_y, 1.6 + 0.08 * k), (post_x, post_y, 1.64 + 0.08 * k), 0.16, 8)

    lamp = Vector((post_x + 1.5, post_y + 1.0, post_top - 1.0))

    def arm(bm):
        a = Vector((post_x, post_y, post_top - 0.15))
        b = Vector((lamp.x, lamp.y, post_top - 0.15))
        cyl(bm, tuple(a), tuple(b), 0.05, 6)
        cyl(bm, tuple(a + Vector((0, 0, -0.8))), tuple(a + (b - a) * 0.55), 0.035, 6)     # brace
        cyl(bm, (lamp.x, lamp.y, post_top - 0.15), (lamp.x, lamp.y, lamp.z + 0.62), 0.015, 4)  # chain
        torus(bm, (lamp.x, lamp.y, lamp.z + 0.6), 0.06, 0.015, seg=8, rseg=4, axis="X")

    def lantern(bm):
        c = lamp
        lathe(bm, [(0.42, 0.0), (0.42, 0.06), (0.36, 0.2), (0.28, 0.24), (0.27, 0.22)], seg=6, center=c, axis="Z")
        lathe(bm, [(-0.3, 0.0), (-0.3, 0.2), (-0.24, 0.22), (-0.22, 0.18)], seg=6, center=c, axis="Z")
        for k in range(6):                                                  # frame posts
            a = 2 * math.pi * k / 6
            cyl(bm, (c.x + 0.19 * math.cos(a), c.y + 0.19 * math.sin(a), c.z - 0.24),
                (c.x + 0.19 * math.cos(a), c.y + 0.19 * math.sin(a), c.z + 0.28), 0.018, 4)
        torus(bm, (c.x, c.y, c.z + 0.48), 0.07, 0.02, seg=8, rseg=4, axis="X")

    def glow(bm):
        c = lamp
        lathe(bm, [(-0.22, 0.0), (-0.22, 0.15), (0.0, 0.17), (0.25, 0.15), (0.27, 0.0)], seg=6, center=c, axis="Z")

    return [
        gpart(p + "__Chest", chest, "fp_chest", col),
        gpart(p + "__Lid", lid, "fp_lid", col),
        gpart(p + "__ChestBand", bands, "fp_band", col),
        gpart(p + "__Goods", goods, "fp_goods", col),
        gpart(p + "__LanternPost", post, "fp_post", col),
        gpart(p + "__LanternArm", arm, "fp_lantern", col),
        gpart(p + "__LanternCap", lantern, "fp_lantern", col),
        gpart(p + "__Glow", glow, "fp_glow_lantern", col),
    ]


# ---------------------------------------------------------------------------
# SpeakingStone: a waist-high rune stone with a glowing sigil on its face (the contact speaks through it).
# ---------------------------------------------------------------------------

SS_TOP = 2.5


def build_speaking_stone(col):
    p = "SpeakingStone"

    def base(bm):
        r = random.Random(131)
        for k in range(7):
            a = 2 * math.pi * k / 7 + r.uniform(-0.2, 0.2)
            rr = r.uniform(0.78, 0.95)
            box(bm, (rr * math.cos(a), rr * math.sin(a), 0.1), (r.uniform(0.4, 0.6), r.uniform(0.3, 0.45), 0.2),
                0.06, rot=rz(math.degrees(a) + r.uniform(-15, 15)))
        box(bm, (0, 0, 0.1), (1.3, 1.0, 0.2), 0.06)

    rings = []
    for z, wd, dd, ch in ((0.15, 1.5, 0.95, 0.22), (0.9, 1.46, 0.92, 0.22), (1.7, 1.36, 0.86, 0.22),
                          (2.2, 1.2, 0.78, 0.24), (SS_TOP, 0.86, 0.6, 0.24)):
        rings.append((z, section(wd, dd, ch)))

    def stone(bm):
        hewn(bm, rings, 132, rough=0.045)

    def face_y(z):
        for (z0, p0), (z1, p1) in zip(rings, rings[1:]):
            if z0 <= z <= z1:
                d0, d1 = max(q[1] for q in p0), max(q[1] for q in p1)
                return d0 + (d1 - d0) * (z - z0) / (z1 - z0)
        return max(q[1] for q in rings[-1][1])

    def glow(bm):
        c = Vector((0, 0, 1.45))
        nrm = Vector((0, 1, 0))
        # the sigil: two rings, a seven-pointed star of strokes inside, runes round the outer ring
        for rr, wdt in ((0.5, 0.05), (0.38, 0.03)):
            n = 28
            for k in range(n):
                a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
                p0 = Vector((rr * math.cos(a0), 0, c.z + rr * math.sin(a0)))
                p1 = Vector((rr * math.cos(a1), 0, c.z + rr * math.sin(a1)))
                p0.y = face_y(p0.z) + 0.01
                p1.y = face_y(p1.z) + 0.01
                strip(bm, p0, p1, wdt, 0.025, nrm, ext=0.004)
        pts = []
        for k in range(7):
            a = math.pi / 2 + 2 * math.pi * k / 7
            q = Vector((0.36 * math.cos(a), 0, c.z + 0.36 * math.sin(a)))
            q.y = face_y(q.z) + 0.01
            pts.append(q)
        for k in range(7):
            strip(bm, pts[k], pts[(k + 3) % 7], 0.028, 0.022, nrm, ext=0.0)
        for k in range(10):
            a = math.pi / 2 + 2 * math.pi * k / 10
            q = Vector((0.64 * math.cos(a), 0, c.z + 0.64 * math.sin(a)))
            q.y = face_y(q.z) + 0.01
            rune(bm, k * 3 + 1, q, Vector((-math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, math.sin(a))),
                 nrm, 0.16, width=0.026, depth=0.02)
        sphere(bm, (0, face_y(c.z) + 0.02, c.z), 0.09, (1, 0.5, 1), 2)       # a stone eye at the centre

    return [
        gpart(p + "__Base", base, "fp_plinth", col),
        gpart(p + "__Stone", stone, "fp_sigil_stone", col),
        gpart(p + "__Glow", glow, "fp_glow_sigil", col),
    ]


# ---------------------------------------------------------------------------
# Airship: the escape airship, 30 long. A patched canvas envelope with leather caps and straps, tail fins, a
# wooden keel frame and rigging down to a boat-shaped gondola with a railing, a small stern cabin and two
# propellers on outriggers. Origin (and Pivot) on the gondola's deck; bow towards +Y.
# ---------------------------------------------------------------------------

AS_ENV_Z = 12.2            # envelope axis height above the deck
AS_ENV = [(-15.0, 0.0), (-14.6, 1.0), (-13.4, 2.25), (-11.0, 3.35), (-7.0, 4.15), (-2.0, 4.5), (3.0, 4.5),
          (7.5, 4.15), (11.0, 3.35), (13.3, 2.2), (14.5, 1.05), (15.0, 0.0)]
AS_HULL = [  # y, half beam at the deck, keel depth below the deck
    (-7.4, 1.1, 0.9), (-6.6, 2.0, 1.6), (-5.0, 2.35, 1.95), (-2.0, 2.45, 2.1), (1.5, 2.45, 2.1), (4.2, 2.2, 1.95),
    (6.0, 1.6, 1.6), (7.2, 0.7, 1.0), (7.8, 0.05, 0.3),
]
AS_PROP = [Vector((3.55, -5.6, 1.1)), Vector((-3.55, -5.6, 1.1))]


def env_radius(y):
    for (y0, r0), (y1, r1) in zip(AS_ENV, AS_ENV[1:]):
        if y0 <= y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return 0.0


def hull_at(y):
    for (y0, b0, k0), (y1, b1, k1) in zip(AS_HULL, AS_HULL[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            return b0 + (b1 - b0) * t, k0 + (k1 - k0) * t
    return AS_HULL[-1][1], AS_HULL[-1][2]


def build_airship(col):
    p = "Airship"
    gores = 16

    def envelope(bm):
        rings = []
        ys = [y for y, _r in AS_ENV]
        for y, r in AS_ENV[1:-1]:
            ring = []
            for j in range(gores * 2):
                a = 2 * math.pi * j / (gores * 2)
                bulge = 1.0 + (0.025 if j % 2 else -0.0)                    # canvas gores bulge between the seams
                ring.append(Vector((r * bulge * math.cos(a), y, AS_ENV_Z + r * bulge * math.sin(a))))
            rings.append(ring)
        loft(bm, rings, tip0=Vector((0, ys[0], AS_ENV_Z)), tip1=Vector((0, ys[-1], AS_ENV_Z)))

    def caps(bm):
        # leather nose and tail caps, longitudinal straps along every other seam and two girth bands
        for y0, y1, sgn in ((11.8, 15.04, 1), (-15.04, -12.6, -1)):
            prof = []
            for k in range(7):
                y = y0 + (y1 - y0) * k / 6
                prof.append((y, env_radius(min(14.999, max(-14.999, y))) + 0.05))
            prof = [(y, max(0.0, r)) for y, r in prof]
            if sgn > 0:
                prof[-1] = (prof[-1][0], 0.0)
            else:
                prof[0] = (prof[0][0], 0.0)
            lathe(bm, prof, seg=gores, center=(0, 0, AS_ENV_Z), axis="Y")
        for j in range(0, gores * 2, 4):
            a = 2 * math.pi * j / (gores * 2)
            pts = []
            for k in range(25):
                y = -12.8 + 24.8 * k / 24
                r = env_radius(y) + 0.04
                pts.append(Vector((r * math.cos(a), y, AS_ENV_Z + r * math.sin(a))))
            from heroes_fantasy import sweep_b
            sweep_b(bm, pts, 0.07, seg=4, flat=0.4)
        for y in (-5.0, 5.0):
            r = env_radius(y) + 0.05
            torus(bm, (0, y, AS_ENV_Z), r, 0.09, seg=32, rseg=4, axis="Y")

    def patches(bm):
        r = random.Random(141)
        for k in range(5):
            y = r.uniform(-10, 10)
            a = r.uniform(0.2, 2.9)
            rr = env_radius(y) + 0.02
            c = Vector((rr * math.cos(a), y, AS_ENV_Z + rr * math.sin(a)))
            nrm = Vector((math.cos(a), 0, math.sin(a)))
            tang = Vector((-math.sin(a), 0, math.cos(a)))
            sx, sy = r.uniform(1.0, 1.8), r.uniform(1.2, 2.2)
            pts = [c + tang * (-sx / 2) + Vector((0, -sy / 2, 0)), c + tang * (sx / 2) + Vector((0, -sy / 2, 0)),
                   c + tang * (sx / 2) + Vector((0, sy / 2, 0)), c + tang * (-sx / 2) + Vector((0, sy / 2, 0))]
            loft(bm, [pts, [q + nrm * 0.03 for q in pts]])

    def fins(bm):
        def fin(rot_deg):
            before = set(bm.verts)
            # a fin standing out from the envelope's tail, in the plane (y, out)
            outline = [(-14.2, 0.6), (-14.9, 3.2), (-13.4, 3.4), (-10.2, 1.0), (-10.0, 0.0), (-14.0, 0.0)]
            r0 = 0.0
            verts0 = [bm.verts.new((-0.06, y, r + r0)) for y, r in outline]
            verts1 = [bm.verts.new((0.06, y, r + r0)) for y, r in outline]
            bm.faces.new(list(reversed(verts0)))
            bm.faces.new(verts1)
            m = len(outline)
            for i in range(m):
                j = (i + 1) % m
                bm.faces.new((verts0[i], verts0[j], verts1[j], verts1[i]))
            # push the fin's root out to the envelope surface
            for v in _new(bm, before):
                rr = env_radius(max(-14.999, min(14.999, v.co.y)))
                v.co.z += rr - 0.25
            xform(bm, _new(bm, before), Matrix.Translation((0, 0, AS_ENV_Z)) @ Matrix.Rotation(math.radians(rot_deg), 4, "Y"))
        for deg in (0, 90, 180, 270):
            fin(deg)

    def frame(bm):
        from heroes_fantasy import sweep_b
        keel_z = AS_ENV_Z - 4.5 - 0.3
        # a keel beam under the envelope, hangers up to it, and the struts down to the gondola
        cyl(bm, (0, -9.0, keel_z), (0, 9.0, keel_z), 0.2, 8)
        for y in (-9.0, -4.5, 0.0, 4.5, 9.0):
            cyl(bm, (0, y, keel_z), (0, y, AS_ENV_Z - env_radius(y) + 0.2), 0.08, 6)
        for y in (-5.5, -1.8, 1.8, 5.5):
            b, _k = hull_at(y)
            for s in (1, -1):
                sweep_b(bm, [Vector((s * (b - 0.1), y, 1.15)), Vector((s * 0.35, y * 1.05, keel_z))], 0.11, seg=6)
        # outriggers for the propellers, and the propeller shafts and housings
        for hub in AS_PROP:
            s = 1 if hub.x > 0 else -1
            b, _k = hull_at(hub.y + 0.5)
            cyl(bm, (s * (b - 0.2), hub.y + 0.5, 0.7), (hub.x, hub.y + 0.5, hub.z), 0.13, 8)
            cyl(bm, (s * (b - 0.2), hub.y + 1.6, 0.9), (hub.x, hub.y + 0.5, hub.z), 0.1, 8)
            lathe(bm, [(hub.y + 0.2, 0.0), (hub.y + 0.2, 0.22), (hub.y + 0.5, 0.3), (hub.y + 1.3, 0.28), (hub.y + 1.6, 0.0)],
                  seg=10, center=(hub.x, 0, hub.z), axis="Y")
        # the helm (a ship's wheel) at the stern
        torus(bm, (0, -5.9, 1.7), 0.55, 0.05, seg=16, rseg=4, axis="Y")
        for k in range(8):
            a = 2 * math.pi * k / 8
            cyl(bm, (0, -5.9, 1.7), (0.72 * math.cos(a), -5.9, 1.7 + 0.72 * math.sin(a)), 0.035, 5)
        cyl(bm, (0, -5.9, 0.0), (0, -5.95, 1.6), 0.09, 8)

    def ropes(bm):
        for y in (-8.0, -4.0, 0.0, 4.0, 8.0):
            r = env_radius(y)
            b, _k = hull_at(max(-6.8, min(6.8, y)))
            for s in (1, -1):
                top = Vector((s * r * 0.82, y, AS_ENV_Z - r * 0.57))
                bot = Vector((s * (b - 0.05), max(-6.8, min(6.8, y * 0.85)), 1.15))
                cyl(bm, tuple(bot), tuple(top), 0.035, 5)

    def lift(y):
        """The deck's sheer: it rises towards the bow."""
        return max(0.0, (y - 4.0) / 3.8) ** 1.6 * 1.1

    def section_pt(b, k, a):
        """Hull section point at angle a (0 = starboard deck edge, pi/2 = keel, pi = port deck edge)."""
        return b * math.cos(a), -k * math.sin(a) ** 0.7

    def gondola(bm):
        from heroes_fantasy import sweep_b
        ys = [y for y, _b, _k in AS_HULL]
        rings = []
        for y in ys:
            b, k = hull_at(y)
            pts = []
            for i in range(9):
                x, z = section_pt(b, k, math.pi * i / 8)
                pts.append(Vector((x, y, z + lift(y))))
            rings.append(pts)                                    # closed across the top: the flat deck
        loft(bm, rings)
        # planking strakes along both sides
        for a in (0.16 * math.pi, 0.3 * math.pi, 0.42 * math.pi):
            for s in (1, -1):
                pts = []
                for i in range(15):
                    y = -7.0 + 14.4 * i / 14
                    b, k = hull_at(y)
                    x, z = section_pt(b, k, a)
                    pts.append(Vector((s * (x + 0.03), y, z + lift(y))))
                sweep_b(bm, pts, 0.05, seg=4, flat=0.5)
        # bulwarks round the deck
        for s in (1, -1):
            pts = []
            for i in range(15):
                y = -7.3 + 14.9 * i / 14
                b, _k = hull_at(y)
                pts.append(Vector((s * (b - 0.04), y, lift(y) + 0.2)))
            sweep_b(bm, pts, 0.22, seg=4, flat=0.25, up=(1, 0, 0))
        b, _k = hull_at(-7.35)
        box(bm, (0, -7.35, 0.2), (2 * b, 0.08, 0.44), 0.02)

    def rail(bm):
        n = 14
        for s in (1, -1):
            pts = []
            for k in range(n + 1):
                y = -6.9 + 13.6 * k / n
                b, _k = hull_at(y)
                pts.append(Vector((s * (b - 0.05), y, lift(y))))
            for q in pts:
                cyl(bm, tuple(q + Vector((0, 0, 0.4))), tuple(q + Vector((0, 0, 1.25))), 0.06, 6)
            from heroes_fantasy import sweep_b
            sweep_b(bm, [q + Vector((0, 0, 1.25)) for q in pts], 0.08, seg=6)
            sweep_b(bm, [q + Vector((0, 0, 0.85)) for q in pts], 0.05, seg=5)
        cyl(bm, (-1.05, -6.9, 1.25), (1.05, -6.9, 1.25), 0.08, 6)            # stern rail

    def cabin(bm):
        box(bm, (0, -4.3, 0.95), (2.6, 2.4, 1.9), 0.05)
        from props_grounded import side as _side
        _side(bm, [(-5.65, 1.8), (-5.65, 2.15), (-4.3, 2.75), (-2.95, 2.15), (-2.95, 1.8)], -1.5, 1.5, 0.04)
        box(bm, (0, -3.08, 0.8), (0.8, 0.06, 1.5), 0.02)                    # door
        for s in (1, -1):
            box(bm, (s * 1.31, -4.3, 1.25), (0.06, 0.9, 0.6), 0.02)        # window frames

    def propeller(hub):
        def build(bm):
            c = hub
            lathe(bm, [(c.y - 0.45, 0.0), (c.y - 0.42, 0.16), (c.y - 0.1, 0.2), (c.y, 0.16), (c.y + 0.05, 0.0)], seg=10,
                  center=(c.x, 0, c.z), axis="Y")
            for k in range(4):
                before = set(bm.verts)
                outline = [(0.18, -0.12), (0.9, -0.2), (1.65, -0.16), (1.85, 0.0), (1.65, 0.12), (0.9, 0.18), (0.18, 0.1)]
                v0 = [bm.verts.new((r, -0.035, w)) for r, w in outline]
                v1 = [bm.verts.new((r, 0.035, w)) for r, w in outline]
                bm.faces.new(list(reversed(v0)))
                bm.faces.new(v1)
                m = len(outline)
                for i in range(m):
                    j = (i + 1) % m
                    bm.faces.new((v0[i], v0[j], v1[j], v1[i]))
                xform(bm, _new(bm, before), Matrix.Translation((c.x, c.y - 0.25, c.z)) @
                      Matrix.Rotation(math.radians(90 * k + 20), 4, "Y") @ rx(18))
        return build

    def glow(bm):
        for y, z, x in ((7.0, 1.6, 0.0), (-6.95, 1.55, 0.0), (-4.3, 1.25, 1.36), (-4.3, 1.25, -1.36)):
            if x == 0:
                lathe(bm, [(-0.2, 0.0), (-0.2, 0.14), (0.0, 0.17), (0.2, 0.14), (0.22, 0.0)], seg=6, center=(x, y, z),
                      axis="Z")
            else:
                box(bm, (x, y, z), (0.03, 0.78, 0.48), 0.01)

    def lamps(bm):
        for y, z in ((7.0, 1.6), (-6.95, 1.55)):
            lathe(bm, [(0.2, 0.0), (0.2, 0.2), (0.32, 0.17), (0.36, 0.0)], seg=6, center=(0, y, z), axis="Z")
            cyl(bm, (0, y, z - 0.25), (0, y, z - 1.3), 0.05, 6)

    parts = [
        gpart(p + "__Envelope", envelope, "fp_envelope", col),
        gpart(p + "__EnvelopeCap", caps, "fp_cap", col),
        gpart(p + "__Patches", patches, "fp_fin", col),
        gpart(p + "__Fin", fins, "fp_fin", col),
        gpart(p + "__Frame", frame, "fp_frame", col),
        gpart(p + "__Rope", ropes, "fp_rope", col),
        gpart(p + "__Gondola", gondola, "fp_hull", col),
        gpart(p + "__GondolaRail", rail, "fp_rail", col),
        gpart(p + "__Cabin", cabin, "fp_cabin", col),
        gpart(p + "__Lamps", lamps, "fp_lantern", col),
        gpart(p + "__Glow", glow, "fp_glow_ship", col),
        gpart(p + "__PropellerStarboard", propeller(AS_PROP[0]), "fp_prop", col, center=True),
        gpart(p + "__PropellerPort", propeller(AS_PROP[1]), "fp_prop", col, center=True),
        marker(p, "Pivot", (0, 0, 0), col),
    ]
    return parts


WORLD_BUILDERS = {
    "Wardfire": build_wardfire,
    "WayfarerCache": build_wayfarer_cache,
    "SpeakingStone": build_speaking_stone,
    "Airship": build_airship,
}
WORLD_PARTS = {
    "Wardfire": ["Plinth", "Stone", "BrazierStem", "Brazier", "Glow"],
    "WayfarerCache": ["Chest", "Lid", "ChestBand", "Goods", "LanternPost", "LanternArm", "LanternCap", "Glow"],
    "SpeakingStone": ["Base", "Stone", "Glow"],
    "Airship": ["Envelope", "EnvelopeCap", "Patches", "Fin", "Frame", "Rope", "Gondola", "GondolaRail", "Cabin", "Lamps",
                "Glow", "PropellerStarboard", "PropellerPort"],
}

props.BUILDERS.update(WORLD_BUILDERS)
props.PROP_PARTS.update(WORLD_PARTS)
props.MARKER_NAMES = set(props.MARKER_NAMES) | {"Pivot"}
_unused = (ry, spline)
