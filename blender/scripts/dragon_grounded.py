"""Boss_Dragon: Cindermaw, the dragon of the Green Silence (docs/FANTASY.md), as rigid named parts for the game's
procedural rig (src/match/client/Controllers/DragonRig.luau). Registered by hollow_grounded.py.

A wyvern: the wings are its forelimbs. One mesh per segment, named exactly as DragonRig names it (Torso, Hips,
Neck1-3, Head, Jaw, Tail1-5, WingL1-3 / WingR1-3, LegL1-2 / LegR1-2) and modelled in the rest pose round the same
joints: wings spread flat, neck rising forward at 40 degrees, tail straight back, hind legs standing. Extra pieces
are named <Segment>_<Piece> (membranes, belly scutes, spines, horns, teeth, claws) and glow pieces Glow_<Segment>
(the eyes, the ember in the throat, the cracks in the chest); the game welds them to their segment. A 0.12-stud
marker J_<Segment> sits at each joint (the game puts its Motor6Ds there) and Grip/Fwd/Up at the origin on the
ground under the body (feet at the origin, facing Blender +Y = Roblox -Z), so the loader frames it like the gear
sets. Coordinates are Roblox (x right, y up, z back). Dark basalt scales, warm bone belly, smoke-dark membranes,
bone horns, ember light. Deterministic (seeded noise only).
"""

import math
import random

from mathutils import Vector

import infected_grounded as IG
import props_grounded as PG
from infected_grounded import Blob, blob, lathe_on, normal_frame, rb, slab, spike, spline, sweep
from props_grounded import add_finish, marker, markers

for _name, _key, _rgb, _rough in (
    ("dr_scale", "organic", (0.21, 0.18, 0.165), 0.7), ("dr_belly", "organic", (0.44, 0.34, 0.25), 0.75),
    ("dr_membrane", "leather", (0.31, 0.16, 0.13), 0.8), ("dr_horn", "organic", (0.73, 0.67, 0.59), 0.55),
    ("dr_claw", "organic", (0.16, 0.14, 0.13), 0.5), ("dr_ember", "glow", (255 / 255, 128 / 255, 44 / 255), 0.4),
    ("dr_eye", "glow", (255 / 255, 200 / 255, 96 / 255), 0.4),
):
    add_finish(_name, _key, _rgb, _rough)
PG.FINISH_MATERIAL.update({"dr_scale": "Slate", "dr_belly": "Sandstone", "dr_horn": "Limestone", "dr_claw": "Slate"})

V = Vector

# The joints (DragonRig.luau, left side and centre; the right side mirrors x).
JOINTS = {
    "Torso": V((0, 9, 0.5)), "Hips": V((0, 9.2, 1.8)),
    "Neck1": V((0, 11.4, -6.2)), "Neck2": V((0, 14.1, -9.42)), "Neck3": V((0, 16.61, -12.41)),
    "Head": V((0, 18.92, -15.17)), "Jaw": V((0, 18.1, -16.0)),
    "Tail1": V((0, 9.4, 8.3)), "Tail2": V((0, 8.79, 12.66)), "Tail3": V((0, 8.23, 16.62)),
    "Tail4": V((0, 7.73, 20.18)), "Tail5": V((0, 7.27, 23.45)),
    "WingL1": V((-3.5, 11.9, -4.4)), "WingL2": V((-10.0, 12.1, -3.6)), "WingL3": V((-17.4, 12.3, -4.6)),
    "LegL1": V((-3.1, 8.3, 4.4)), "LegL2": V((-3.4, 4.9, 1.9)),
}
for _left in [n for n in JOINTS if n[-2] == "L"]:
    _p = JOINTS[_left]
    JOINTS[_left[:-2] + "R" + _left[-1]] = V((-_p.x, _p.y, _p.z))
JOINT_MARKERS = {"J_" + n for n in JOINTS}
TAIL_END = V((0, 6.82, 26.62))
MOUTH = V((0, 18.4, -21.9))

# Wing landmarks (left).
SHOULDER, ELBOW, WRIST = JOINTS["WingL1"], JOINTS["WingL2"], JOINTS["WingL3"]
F1, F2, F3 = V((-26.0, 12.1, -2.6)), V((-24.4, 11.9, 6.0)), V((-18.6, 11.8, 9.6))
TRAIL, FLANK, MID = V((-10.6, 11.7, 7.4)), V((-3.2, 10.9, 6.6)), V((-17.9, 11.8, 9.0))


def mirror(p, s):
    """Left-side point p for side s (-1 left, 1 right)."""
    p = V(p)
    return p if s < 0 else V((-p.x, p.y, p.z))


def tube(bm, a, b, r0, r1, seg=10, flat=1.0, over=(0.4, 0.5), up=None, lump=0.0, seed=0):
    """A tapering tube from a to b (overlapping its neighbours a little), capped round at both ends."""
    a, b = V(a), V(b)
    d = (b - a).normalized()
    p0, p1 = a - d * over[0], b + d * over[1]
    n = max(4, int((p1 - p0).length / 0.6))
    noise = IG.Lumps(seed, 3.0) if lump else None
    pts = [p0.lerp(p1, i / n) for i in range(n + 1)]

    def radius(t):
        r = r0 + (r1 - r0) * t
        end = min(t, 1 - t) * n
        if end < 1.2:                                                 # rounded ends
            r *= 0.55 + 0.45 * math.sin(min(1.0, end / 1.2) * math.pi / 2)
        if noise:
            r *= 1.0 + lump * noise(V((t * 5.0, 0, 0)))
        return r
    sweep(bm, pts, radius, seg=seg, flat=flat, up=up)


def scutes(bm, a, b, r0, r1, count, below=V((0, -1, 0)), width=0.62):
    """Belly plates: flat overlapping scales along the underside of the a-b axis."""
    a, b = V(a), V(b)
    d = (b - a).normalized()
    below = V(below)
    down = (below - d * below.dot(d)).normalized()
    side = d.cross(down).normalized()
    for i in range(count):
        t = (i + 0.5) / count
        c = a.lerp(b, t)
        r = r0 + (r1 - r0) * t
        p = c + down * (r * 0.86)
        blob(bm, p, (r * width, r * 0.14, (b - a).length / count * 0.62), seg=8, rings=4,
             rot=_frame(side, down, d))


def _frame(x, y, z):
    from mathutils import Matrix
    return Matrix((x.normalized(), y.normalized(), z.normalized())).transposed()


def spines(bm, a, b, r0, r1, count, height=(1.2, 0.6), lean=0.6):
    """Dorsal spines along the top of the a-b axis, leaning back."""
    a, b = V(a), V(b)
    d = (b - a).normalized()
    for i in range(count):
        t = (i + 0.5) / count
        c = a.lerp(b, t)
        r = r0 + (r1 - r0) * t
        h = height[0] + (height[1] - height[0]) * t
        base = c + V((0, r * 0.82, 0))
        back = V((0, 0, 1)) if d.z < 0 else d
        spike(bm, base, base + V((0, h, 0)) + back * h * lean, 0.28 + 0.12 * (1 - t), seg=5, n=3,
              bend=(0, 0.05, 0.08), flat=0.45, up=(1, 0, 0))


def membrane(bm, lead_a, lead_b, trail_b, trail_a, nu=10, nv=6, thick=0.12, scallop=0.12, seed=0):
    """A wing membrane between a leading edge (lead_a -> lead_b) and a trailing edge (trail_a -> trail_b), the
    trailing edge scalloped between its ends; a thin double-sided slab."""
    A, B, C, D = V(lead_a), V(lead_b), V(trail_b), V(trail_a)
    normal = (C - A).cross(D - B).normalized()                       # from the diagonals: fine for a triangle
    if normal.y < 0:
        normal = -normal
    noise = IG.Lumps(seed, 2.0)

    def point(u, v):
        lead = A.lerp(B, u)
        trail = D.lerp(C, u)
        p = lead.lerp(trail, v)
        # Scallops between the struts: the trailing edge pulled in, deepest mid-span.
        pull = scallop * math.sin(math.pi * u) * v ** 2
        p = p - (trail - lead) * pull
        # A slight sag below the bones and a ripple.
        p = p - V((0, 0.35 * math.sin(math.pi * u) * math.sin(math.pi * v), 0)) + normal * 0.05 * noise(p)
        return p

    slab(bm, point, lambda u, v: -normal, nu, nv, thick)


def fan(bm, apex, tip_a, tip_b, nu=8, nv=6, thick=0.1, scallop=0.16, seed=0):
    """A triangular membrane from the wrist (apex) to two finger tips, the edge between them scalloped."""
    membrane(bm, apex, apex + (V(tip_a) - V(apex)) * 0.001, tip_b, tip_a, nu=nu, nv=nv, thick=thick, scallop=scallop,
             seed=seed)


def build_dragon(col):
    r = random.Random(3000)
    objs = []

    def part(name, build, finish, angle=IG.ORGANIC_ANGLE):
        objs.append(IG.opart("Boss_Dragon__%s" % name, build, finish, col, angle))

    # --- body -------------------------------------------------------------------------------------
    chest = Blob((0, 9.3, -2.5), (3.7, 3.4, 4.9), lump=0.03, seed=3001,
                 shape=lambda d: (1.0 + 0.12 * max(0.0, -d.z) * max(0.0, -d.y)) * (1.0 - 0.08 * max(0.0, d.y) * abs(d.x)))
    belly = Blob((0, 8.9, 5.0), (3.2, 3.1, 4.1), lump=0.03, seed=3002,
                 shape=lambda d: 1.0 - 0.18 * max(0.0, d.z) ** 2)

    def torso(bm):
        chest.build(bm, seg=20, rings=13)
        for s in (-1, 1):                                             # the wing roots: heavy shoulders
            blob(bm, mirror((-2.9, 11.0, -4.2), s), (1.7, 1.5, 2.0), seg=12, rings=8, lump=0.05, seed=3003 + s)
        blob(bm, (0, 10.6, -6.0), (2.0, 1.8, 1.6), seg=12, rings=8, lump=0.04, seed=3006)   # the neck's base

    def torso_belly(bm):
        scutes(bm, (0, 9.3, -6.6), (0, 9.2, 1.4), 3.2, 3.3, 7, width=0.5)

    def torso_spines(bm):
        spines(bm, (0, 9.6, -6.0), (0, 9.6, 1.0), 3.0, 3.1, 4, height=(1.5, 1.2))

    def torso_glow(bm):
        # Ember light through cracks in the chest scales.
        for i, (x, y, z, a) in enumerate(((0.0, 7.4, -7.3, 0.0), (0.6, 8.2, -7.0, 0.5), (-0.7, 7.9, -7.05, -0.6))):
            base = V((x, y, z))
            sweep(bm, [base + V((-0.3 * math.cos(a), 0.6, 0)), base, base + V((0.35 * math.cos(a), -0.7, 0.1))],
                  lambda t: 0.12 * math.sin(math.pi * (0.1 + 0.8 * t)), seg=5)
        blob(bm, (0, 7.8, -7.0), (0.9, 0.8, 0.25), seg=10, rings=6)

    def hips(bm):
        belly.build(bm, seg=18, rings=12)

    def hips_belly(bm):
        scutes(bm, (0, 9.0, 1.6), (0, 8.9, 8.6), 3.1, 2.6, 6, width=0.5)

    def hips_spines(bm):
        spines(bm, (0, 9.2, 1.8), (0, 9.2, 8.6), 3.0, 2.6, 4, height=(1.2, 1.0))

    part("Torso", torso, "dr_scale")
    part("Torso_Belly", torso_belly, "dr_belly")
    part("Torso_Spines", torso_spines, "dr_horn")
    part("Glow_Torso", torso_glow, "dr_ember")
    part("Hips", hips, "dr_scale")
    part("Hips_Belly", hips_belly, "dr_belly")
    part("Hips_Spines", hips_spines, "dr_horn")

    # --- neck -------------------------------------------------------------------------------------
    necks = (("Neck1", "Neck2", 1.95, 1.7), ("Neck2", "Neck3", 1.7, 1.5), ("Neck3", "Head", 1.5, 1.35))
    for i, (name, nxt, r0, r1) in enumerate(necks):
        a, b = JOINTS[name], JOINTS[nxt]

        def neck(bm, a=a, b=b, r0=r0, r1=r1, i=i):
            tube(bm, a, b, r0, r1, seg=12, flat=0.92, up=(1, 0, 0), lump=0.04, seed=3010 + i)

        def neck_belly(bm, a=a, b=b, r0=r0, r1=r1):
            d = (b - a).normalized()
            below = V((0, -1, 0)) - d * V((0, -1, 0)).dot(d)
            scutes(bm, a, b, r0, r1, 4, below=below.normalized(), width=0.55)

        def neck_spines(bm, a=a, b=b, r0=r0, r1=r1):
            spines(bm, a, b, r0, r1, 2, height=(0.9, 0.8), lean=0.9)

        part(name, neck, "dr_scale")
        part(name + "_Belly", neck_belly, "dr_belly")
        part(name + "_Spines", neck_spines, "dr_horn")

    # --- head -------------------------------------------------------------------------------------
    skull = Blob((0, 19.3, -16.8), (1.72, 1.45, 2.0), power=2.6, lump=0.03, seed=3020)

    def head(bm):
        skull.build(bm, seg=16, rings=10)
        # The snout: wide and flat, tapering to the nose.
        sweep(bm, [V((0, 19.2, -17.6)), V((0, 19.05, -19.2)), V((0, 18.85, -20.8)), V((0, 18.7, -22.1))],
              lambda t: 1.15 - 0.55 * t, seg=12, flat=0.66, up=(1, 0, 0))
        for s in (-1, 1):
            blob(bm, mirror((-1.18, 19.95, -17.9), s), (0.62, 0.32, 0.9), seg=10, rings=6, lump=0.06, seed=3021 + s)  # brow
            blob(bm, mirror((-1.35, 18.9, -17.1), s), (0.5, 0.45, 0.8), seg=8, rings=6, lump=0.05, seed=3023 + s)    # cheek
            blob(bm, mirror((-0.42, 19.1, -21.7), s), (0.2, 0.16, 0.22), seg=6, rings=4)                             # nostril

    def horns(bm):
        for s in (-1, 1):
            base = mirror((-1.05, 20.3, -16.3), s)
            ctrl = [base, base + mirror((-0.4, 0.55, 0.9), s), base + mirror((-0.9, 1.1, 2.5), s),
                    base + mirror((-1.3, 1.1, 4.0), s), base + mirror((-1.45, 0.55, 4.9), s)]
            sweep(bm, spline(ctrl, n=4), lambda t: 0.42 * (1 - t) ** 0.8 + 0.03, seg=8, tip=True)
            base = mirror((-1.45, 19.4, -15.7), s)
            sweep(bm, spline([base, base + mirror((-0.6, 0.2, 1.0), s), base + mirror((-1.0, 0.0, 2.1), s)], n=3),
                  lambda t: 0.24 * (1 - t) + 0.02, seg=6, tip=True)
            for k in range(3):                                         # a row of short spikes down the jaw line
                b = mirror((-1.55, 18.6 - 0.2 * k, -16.2 + 0.55 * k), s)
                spike(bm, b, b + mirror((-0.45, -0.1, 0.4), s), 0.12, seg=5, n=2)

    def head_teeth(bm):
        for s in (-1, 1):
            for k in range(6):
                z = -18.0 - 0.62 * k
                b = mirror((-0.92 + 0.08 * k, 18.45, z), s)
                spike(bm, b, b + V((0, -0.5 + 0.03 * k, -0.05)), 0.09, seg=4, n=2)

    def eyes(bm):
        for s in (-1, 1):
            blob(bm, mirror((-1.22, 19.6, -18.2), s), (0.22, 0.17, 0.26), seg=8, rings=5)

    part("Head", head, "dr_scale")
    part("Head_Horns", horns, "dr_horn")
    part("Head_Teeth", head_teeth, "dr_horn")
    part("Glow_Head", eyes, "dr_eye")

    def jaw(bm):
        sweep(bm, [V((0, 18.0, -15.9)), V((0, 17.75, -17.6)), V((0, 17.6, -19.6)), V((0, 17.55, -21.5))],
              lambda t: 1.05 - 0.5 * t, seg=12, flat=0.5, up=(1, 0, 0))
        for s in (-1, 1):
            blob(bm, mirror((-0.95, 17.9, -16.3), s), (0.42, 0.5, 0.7), seg=8, rings=6, lump=0.05, seed=3030 + s)

    def jaw_teeth(bm):
        for s in (-1, 1):
            for k in range(5):
                z = -18.3 - 0.62 * k
                b = mirror((-0.72 + 0.06 * k, 17.95, z), s)
                spike(bm, b, b + V((0, 0.42, -0.04)), 0.08, seg=4, n=2)

    def throat(bm):
        blob(bm, (0, 18.12, -18.7), (0.62, 0.14, 1.7), seg=10, rings=5)

    part("Jaw", jaw, "dr_scale")
    part("Jaw_Teeth", jaw_teeth, "dr_horn")
    part("Glow_Jaw", throat, "dr_ember")

    # --- tail -------------------------------------------------------------------------------------
    tail_pts = [JOINTS["Tail%d" % k] for k in range(1, 6)] + [TAIL_END]
    radii = [1.95, 1.52, 1.16, 0.86, 0.6, 0.26]
    for k in range(5):
        name = "Tail%d" % (k + 1)
        a, b, r0, r1 = tail_pts[k], tail_pts[k + 1], radii[k], radii[k + 1]

        def tail(bm, a=a, b=b, r0=r0, r1=r1, k=k):
            tube(bm, a, b, r0, r1, seg=10 if k < 3 else 8, flat=0.9, up=(1, 0, 0), lump=0.04, seed=3040 + k)

        def tail_spines(bm, a=a, b=b, r0=r0, r1=r1, k=k):
            spines(bm, a, b, r0, r1, 2, height=(0.95 - 0.13 * k, 0.85 - 0.13 * k), lean=0.9)

        part(name, tail, "dr_scale")
        part(name + "_Spines", tail_spines, "dr_horn")

    def tail_blade(bm):
        # A bony blade at the tip, two flat vanes and a point.
        tip = TAIL_END
        for s in (-1, 1):
            spike(bm, tip + V((0.1 * s, 0.05, -1.4)), tip + V((1.45 * s, -0.05, 1.3)), 0.55, seg=5, n=3, flat=0.25,
                  up=(0, 1, 0))
        spike(bm, tip + V((0, 0, -0.6)), tip + V((0, -0.08, 1.9)), 0.36, seg=5, n=3, flat=0.4, up=(0, 1, 0))

    part("Tail5_Blade", tail_blade, "dr_horn")

    # --- wings ------------------------------------------------------------------------------------
    for s in (-1, 1):
        side = "L" if s < 0 else "R"
        m = (lambda p, s=s: mirror(p, s))

        def humerus(bm, m=m):
            tube(bm, m(SHOULDER), m(ELBOW), 0.82, 0.6, seg=9, over=(0.6, 0.5), lump=0.05, seed=3050)
            blob(bm, m(ELBOW), (0.75, 0.68, 0.75), seg=8, rings=6, lump=0.05, seed=3051)

        def forearm(bm, m=m):
            tube(bm, m(ELBOW), m(WRIST), 0.62, 0.46, seg=8, over=(0.4, 0.4), lump=0.05, seed=3052)
            blob(bm, m(WRIST), (0.6, 0.56, 0.62), seg=8, rings=6, lump=0.05, seed=3053)

        def thumb(bm, m=m):
            spike(bm, m(WRIST + V((0.1, -0.1, -0.35))), m(WRIST + V((0.25, -0.95, -1.5))), 0.28, seg=5, n=3,
                  bend=(0, 0.1, -0.1))

        def fingers(bm, m=m):
            for tip, r0 in ((F1, 0.42), (F2, 0.36), (F3, 0.32)):
                tube(bm, m(WRIST), m(tip), r0, 0.1, seg=6, over=(0.2, 0.2))

        def inner(bm, m=m):
            membrane(bm, m(SHOULDER + V((0, -0.2, 0.3))), m(ELBOW + V((0, -0.15, 0.35))), m(TRAIL), m(FLANK),
                     nu=10, nv=7, scallop=0.1, seed=3060)

        def middle(bm, m=m):
            membrane(bm, m(ELBOW + V((0, -0.15, 0.35))), m(WRIST + V((0, -0.1, 0.3))), m(MID), m(TRAIL),
                     nu=10, nv=7, scallop=0.14, seed=3061)

        def outer(bm, m=m):
            fan(bm, m(WRIST + V((0, -0.1, 0.2))), m(F1), m(F2), seed=3062)
            fan(bm, m(WRIST + V((0, -0.1, 0.3))), m(F2), m(F3), seed=3063)

        part("Wing%s1" % side, humerus, "dr_scale")
        part("Wing%s1_Membrane" % side, inner, "dr_membrane", 55)
        part("Wing%s2" % side, forearm, "dr_scale")
        part("Wing%s2_Claw" % side, thumb, "dr_claw")
        part("Wing%s2_Membrane" % side, middle, "dr_membrane", 55)
        part("Wing%s3" % side, fingers, "dr_scale")
        part("Wing%s3_Membrane" % side, outer, "dr_membrane", 55)

        # --- hind legs ----------------------------------------------------------------------------
        def thigh(bm, m=m, s=s):
            Blob(m((-3.25, 6.75, 3.2)), (1.45, 2.6, 1.7), rot=_tilt(36), lump=0.05, seed=3070 + s).build(bm, seg=12, rings=9)

        def shin(bm, m=m):
            knee, ankle = m(JOINTS["LegL2"]), m((-3.4, 1.2, 4.6))
            tube(bm, knee, ankle, 0.9, 0.62, seg=9, over=(0.5, 0.3), lump=0.05, seed=3072)
            blob(bm, m((-3.4, 0.62, 3.2)), (0.95, 0.55, 1.6), seg=10, rings=6, lump=0.05, seed=3073)      # foot
            for dx in (-0.62, 0.0, 0.62):
                tube(bm, m((-3.4 + dx * 0.5, 0.6, 2.6)), m((-3.4 + dx, 0.32, 1.1)), 0.3, 0.2, seg=6, over=(0.1, 0.1))

        def claws(bm, m=m):
            for dx in (-0.62, 0.0, 0.62):
                base = m((-3.4 + dx, 0.36, 1.15))
                spike(bm, base, base + V((0, -0.32, -0.75)), 0.2, seg=5, n=3, bend=(0, 0.08, 0))
            spike(bm, m((-3.4, 0.9, 4.9)), m((-3.4, 0.1, 5.6)), 0.18, seg=5, n=3)                          # dewclaw

        part("Leg%s1" % side, thigh, "dr_scale")
        part("Leg%s2" % side, shin, "dr_scale")
        part("Leg%s2_Claws" % side, claws, "dr_claw")

    # --- markers: the frame at the feet, a joint marker per segment ---------------------------------
    objs += markers("Boss_Dragon", col)
    for name in sorted(JOINTS):
        objs.append(marker("Boss_Dragon", "J_" + name, tuple(rb(JOINTS[name])), col))
    return objs


def _tilt(deg):
    """3x3 rotation about Roblox x by `deg` (Blob's local frame)."""
    from mathutils import Matrix
    return Matrix.Rotation(math.radians(deg), 3, "X")
