"""Thrown items of the fantasy turn (docs/FANTASY.md, "Throwables"; docs/ASSETS.md, "Fantasy throwables"),
registered into props.BUILDERS. They replace the modern grenades of props_grounded.py at the same sizes and with the
same conventions: origin at the centre, no markers, every part's origin at the model origin; the flasks and the
pouch stand upright (+Z), the powder keg lies along +Y with its fuse forward (like the pipe bomb).

| Model | Item (Config/Items.luau) | Replaces | Size (studs) | Parts |
| Throw_FireFlask | Frag (Fire Flask) | Frag | 0.45 tall | Flask (glass), Glow (the alchemist's fire inside), Cage, Stopper, Fuse |
| Throw_BlastPowder | PipeBomb (Blast Powder) | PipeBomb | 0.7 long | Keg (the staves), Heads, Hoops, Bung, Fuse |
| Throw_FlashPowder | Flashbang (Flash Powder) | Flashbang | 0.5 tall | Pouch, Cord, Seal, Fuse |
| Throw_OilFlask | Molotov (Oil Flask) | Molotov | 0.8 tall | Bottle (glass), Oil, Stopper, Rag |

Worn leather, glass, brass and linen (docs/FANTASY.md "Look"). Deterministic: the only noise is seeded, so two
builds give identical FBX files.
"""

import math

from mathutils import Vector

import props
from heroes_fantasy import loft, strip, sweep_b  # (importing it registers the fantasy material keys)
from infected_grounded import ORGANIC_ANGLE, Lumps, spline
from props_grounded import add_finish, cyl, gpart, lathe, sphere, torus

for _name, _key, _rgb, _rough, _metal in (
    ("ft_glass", "glass", (0.74, 0.80, 0.76), 0.06, 0.0),         # the fire flask's clear, faintly green glass
    ("ft_fire", "glow", (1.0, 0.42, 0.11), 0.4, 0.0),             # alchemist's fire
    ("ft_brass", "steel", (0.62, 0.47, 0.24), 0.35, 0.95),        # aged brass
    ("ft_cork", "wood", (0.58, 0.44, 0.29), 0.9, 0.0),
    ("ft_fuse", "cloth", (0.21, 0.17, 0.12), 0.9, 0.0),           # tarred cord
    ("ft_stave", "wood", (0.43, 0.28, 0.15), 0.7, 0.0),
    ("ft_head", "wood", (0.32, 0.21, 0.12), 0.75, 0.0),
    ("ft_hoop", "iron", (0.21, 0.20, 0.19), 0.7, 0.6),
    ("ft_linen", "cloth", (0.71, 0.65, 0.52), 0.92, 0.0),         # the flash powder's undyed linen pouch
    ("ft_thong", "leather", (0.26, 0.16, 0.09), 0.75, 0.0),
    ("ft_wax", "polymer", (0.46, 0.09, 0.07), 0.45, 0.0),         # a sealing-wax seal
    ("ft_bottle", "glass", (0.64, 0.72, 0.58), 0.08, 0.0),        # the oil flask's green glass
    ("ft_oil", "glass", (0.80, 0.52, 0.13), 0.15, 0.0),           # lamp oil
    ("ft_rag", "cloth", (0.56, 0.47, 0.34), 0.95, 0.0),           # an oily rag
):
    add_finish(_name, _key, _rgb, _rough, _metal)

SOFT = 50          # smooth-shading angle for cloth and glass (degrees)


def soft(name, build, finish, col, angle=SOFT):
    """A part with a wide smoothing angle (round glass, cloth, cord)."""
    obj = gpart(name, build, finish, col, smooth=False)
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(angle))
    return obj


def ring_loft(bm, rings):
    """Quads between consecutive rings, the last ring joined back to the first (a closed tube round a loop)."""
    vs = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(vs[0])
    for a, b in zip(vs, vs[1:] + vs[:1]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))


def band_ring(bm, c, axis, r_in, r_out, w, seg=24, wobble=None):
    """A flat band round an axis ("Y" or "Z") through c: radii r_in..r_out, `w` wide along the axis.
    wobble(angle, k) adds to the radius at angle (k 0..3 runs round the section) for crumpled cloth."""
    c = Vector(c)
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        sec = []
        for k, (r, t) in enumerate(((r_in, -w / 2), (r_out, -w / 2), (r_out, w / 2), (r_in, w / 2))):
            if wobble is not None:
                r += wobble(a, k)
            if axis == "Y":
                sec.append(c + Vector((r * ca, t, r * sa)))
            else:
                sec.append(c + Vector((r * ca, r * sa, t)))
        rings.append(sec)
    ring_loft(bm, rings)


def surface_points(prof, a, out=0.0):
    """Points along a lathe profile [(z, r)] at azimuth a (radians), pushed `out` along the profile's normal."""
    pts = []
    n = len(prof)
    for i, (z, r) in enumerate(prof):
        z0, r0 = prof[max(i - 1, 0)]
        z1, r1 = prof[min(i + 1, n - 1)]
        tz, tr = z1 - z0, r1 - r0
        ln = math.hypot(tz, tr) or 1.0
        nz, nr = -tr / ln, tz / ln                     # outward normal in the (z, r) plane
        rr, zz = r + nr * out, z + nz * out
        pts.append(Vector((rr * math.cos(a), rr * math.sin(a), zz)))
    return pts


# ---------------------------------------------------------------------------
# Throw_FireFlask: a round glass flask of alchemist's fire in a brass cage, corked, with a short fuse
# ---------------------------------------------------------------------------

FF_ZC = -0.08          # centre of the round belly
FF_R = 0.145           # belly radius
FF_BASE = -0.217       # the flat foot


def ff_belly(r_ball, z_from, z_to, n=12):
    """(z, r) points round a sphere of radius r_ball centred at FF_ZC, between two heights."""
    a0 = math.acos(max(-1.0, min(1.0, (FF_ZC - z_from) / r_ball)))
    a1 = math.acos(max(-1.0, min(1.0, (FF_ZC - z_to) / r_ball)))
    return [(FF_ZC - r_ball * math.cos(a0 + (a1 - a0) * i / n), r_ball * math.sin(a0 + (a1 - a0) * i / n))
            for i in range(n + 1)]


def build_fire_flask(col):
    p = "Throw_FireFlask"
    belly = ff_belly(FF_R, FF_BASE, 0.058, 10)

    def flask(bm):
        prof = [(FF_BASE, 0.0)] + belly + [(0.072, 0.041), (0.094, 0.040), (0.100, 0.046), (0.107, 0.051),
                                           (0.121, 0.051), (0.126, 0.045)]
        lathe(bm, prof, seg=16, axis="Z")

    def fire(bm):
        inner = ff_belly(FF_R - 0.017, FF_BASE + 0.012, -0.012, 7)
        lathe(bm, [(inner[0][0], 0.0)] + inner, seg=14, axis="Z")

    def cage(bm):
        torus(bm, (0, 0, FF_ZC), FF_R + 0.006, 0.009, seg=20, rseg=4, axis="Z")              # round the belly
        torus(bm, (0, 0, 0.064), 0.047, 0.008, seg=12, rseg=4, axis="Z")                     # neck collar
        z_foot = FF_BASE + 0.03
        r_foot = math.sqrt(FF_R ** 2 - (z_foot - FF_ZC) ** 2)
        torus(bm, (0, 0, z_foot), r_foot + 0.006, 0.008, seg=14, rseg=4, axis="Z")           # foot ring
        mer = [(z, r) for z, r in ff_belly(FF_R, z_foot, 0.052, 7)]
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            pts = surface_points(mer, a, out=0.006)
            sweep_b(bm, pts, 0.013, seg=4, flat=0.4, up=Vector((-math.sin(a), math.cos(a), 0.0)), phase=math.pi / 4)
            # a rivet where each strap crosses the belly band
            d = Vector((math.cos(a), math.sin(a), 0.0))
            c = d * (FF_R + 0.013) + Vector((0, 0, FF_ZC))
            cyl(bm, c, c + d * 0.012, 0.012, 6, r2=0.007)

    def stopper(bm):
        lathe(bm, [(0.110, 0.0), (0.110, 0.040), (0.126, 0.043), (0.152, 0.047), (0.161, 0.046), (0.167, 0.040),
                   (0.170, 0.0)], seg=12, axis="Z")

    def fuse(bm):
        pts = spline([(0.0, 0.0, 0.162), (0.003, 0.001, 0.186), (0.017, 0.004, 0.207), (0.04, 0.010, 0.219),
                      (0.062, 0.016, 0.222)], n=2)
        sweep_b(bm, pts, 0.0085, seg=5)

    return [
        soft(p + "__Flask", flask, "ft_glass", col),
        soft(p + "__Glow", fire, "ft_fire", col),
        gpart(p + "__Cage", cage, "ft_brass", col),
        soft(p + "__Stopper", stopper, "ft_cork", col),
        soft(p + "__Fuse", fuse, "ft_fuse", col),
    ]


# ---------------------------------------------------------------------------
# Throw_BlastPowder: a small banded powder keg lying along +Y, the fuse out of a brass bung in its front head
# ---------------------------------------------------------------------------

BP_Y0, BP_Y1 = -0.35, 0.225       # the staves' back and front ends
BP_END_R, BP_MID_R = 0.128, 0.158  # stave radius at the ends and at the bilge
BP_STAVES = 10
BP_HOOPS = (-0.305, -0.255, 0.135, 0.185)


def bp_radius(y):
    t = (y - (BP_Y0 + BP_Y1) / 2) / ((BP_Y1 - BP_Y0) / 2)
    return BP_END_R + (BP_MID_R - BP_END_R) * (1.0 - t * t)


def build_blast_powder(col):
    p = "Throw_BlastPowder"

    def keg(bm):
        gap = 0.0035                       # half the gap between staves (studs)
        thick = 0.022
        rows = 6
        for s in range(BP_STAVES):
            a0 = 2 * math.pi * s / BP_STAVES
            a1 = 2 * math.pi * (s + 1) / BP_STAVES
            rings = []
            for i in range(rows + 1):
                y = BP_Y0 + (BP_Y1 - BP_Y0) * i / rows
                r = bp_radius(y)
                da = gap / r
                # a slight crown across each stave, the edges eased
                angs = (a0 + da, (a0 + a1) / 2, a1 - da)
                outer = [(r - 0.002) * Vector((math.cos(angs[0]), 0, math.sin(angs[0]))),
                         (r + 0.003) * Vector((math.cos(angs[1]), 0, math.sin(angs[1]))),
                         (r - 0.002) * Vector((math.cos(angs[2]), 0, math.sin(angs[2])))]
                inner = [(r - thick) * Vector((math.cos(a), 0, math.sin(a))) for a in reversed(angs)]
                rings.append([v + Vector((0, y, 0)) for v in outer + inner])
            loft(bm, rings)

    def heads(bm):
        for y, sg in ((BP_Y0 + 0.024, -1), (BP_Y1 - 0.024, 1)):
            r = bp_radius(y) - 0.018
            cyl(bm, (0, y - 0.011, 0), (0, y + 0.011, 0), r, 18)

    def hoops(bm):
        for y in BP_HOOPS:
            r = bp_radius(y)
            band_ring(bm, (0, y, 0), "Y", r - 0.004, r + 0.010, 0.034, seg=20)

    def bung(bm):
        cyl(bm, (0, BP_Y1 - 0.03, 0.0), (0, BP_Y1 + 0.006, 0.0), 0.031, 12)
        cyl(bm, (0, BP_Y1 + 0.006, 0.0), (0, BP_Y1 + 0.016, 0.0), 0.024, 12)

    def fuse(bm):
        pts = spline([(0.0, BP_Y1 + 0.01, 0.0), (0.0, 0.27, 0.006), (0.008, 0.312, 0.034), (0.016, 0.334, 0.078),
                      (0.026, 0.334, 0.118)], n=3)
        sweep_b(bm, pts, 0.010, seg=5)

    return [
        gpart(p + "__Keg", keg, "ft_stave", col),
        gpart(p + "__Heads", heads, "ft_head", col),
        gpart(p + "__Hoops", hoops, "ft_hoop", col),
        gpart(p + "__Bung", bung, "ft_brass", col),
        soft(p + "__Fuse", fuse, "ft_fuse", col),
    ]


# ---------------------------------------------------------------------------
# Throw_FlashPowder: a linen pouch of flash powder, gathered and tied at the neck with a leather thong, a wax seal
# on its front (-Y) and a short fuse out of the top
# ---------------------------------------------------------------------------

FP_PROFILE = [  # z, radius
    (-0.236, 0.060), (-0.222, 0.108), (-0.196, 0.136), (-0.152, 0.152), (-0.100, 0.154), (-0.050, 0.142),
    (-0.004, 0.118), (0.036, 0.086), (0.066, 0.056), (0.084, 0.043), (0.100, 0.041), (0.118, 0.050),
    (0.140, 0.068), (0.162, 0.083), (0.178, 0.088), (0.186, 0.080), (0.186, 0.058), (0.176, 0.036),
]
FP_SEAL = (-0.105, 0.24)          # the seal's height and how far round from -Y (radians)


def fp_point(z, r, a, noise, pleat):
    k = 1.0 + 0.035 * noise(Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, z * 5.0))) + pleat
    return Vector((r * k * math.cos(a), r * k * math.sin(a), z))


def build_flash_powder(col):
    p = "Throw_FlashPowder"
    noise = Lumps(71, 1.0)

    def pleat(z, a):
        neck = math.exp(-((z - 0.095) / 0.06) ** 2)
        top = 1.0 if z > 0.15 else 0.0
        return (0.11 * neck + 0.16 * top) * math.cos(9 * a + 0.6) + 0.02 * math.cos(4 * a + 1.3)

    def pouch(bm):
        seg = 27
        rings = []
        for z, r in FP_PROFILE:
            rings.append([fp_point(z, r, 2 * math.pi * j / seg - math.pi / 2, noise, pleat(z, 2 * math.pi * j / seg))
                          for j in range(seg)])
        loft(bm, rings, tip0=(0.0, 0.0, -0.246), tip1=(0.0, 0.0, 0.168))

    def cord(bm):
        for z, rr in ((0.082, 0.050), (0.097, 0.049)):
            torus(bm, (0, 0, z), rr, 0.0105, seg=14, rseg=4, axis="Z")
        knot = Vector((0.012, -0.052, 0.089))
        sphere(bm, knot, 0.02, scale=(1.2, 0.9, 1.0), subdiv=1)
        for end, sway in (((0.03, -0.142, -0.048), 0.01), ((-0.022, -0.150, -0.012), -0.012)):
            pts = spline([knot, knot + Vector((sway, -0.04, -0.03)), Vector(end) + Vector((0, 0.03, 0.05)), Vector(end)], n=3)
            sweep_b(bm, pts, 0.0085, seg=5)
            cyl(bm, Vector(end) + Vector((0, 0, 0.008)), Vector(end) + Vector((0, 0, -0.016)), 0.014, 6, r2=0.009)

    def seal(bm):
        z, a = FP_SEAL
        a = -math.pi / 2 + a
        r = 0.152
        nrm = Vector((math.cos(a), math.sin(a), 0.06)).normalized()
        c = Vector((r * math.cos(a), r * math.sin(a), z)) + nrm * 0.004
        cyl(bm, c - nrm * 0.006, c + nrm * 0.008, 0.036, 16)
        # an eight-pointed star pressed into the wax (raised strokes)
        up = Vector((0, 0, 1))
        right = up.cross(nrm).normalized()
        upv = nrm.cross(right).normalized()
        face = c + nrm * 0.008
        for k in range(4):
            t = math.pi * k / 4
            d = right * math.cos(t) + upv * math.sin(t)
            strip(bm, face - d * 0.022, face + d * 0.022, 0.006, 0.003, nrm, ext=0.0)

    def fuse(bm):
        pts = spline([(0.0, 0.0, 0.16), (0.002, 0.0, 0.19), (0.012, -0.004, 0.218), (0.026, -0.008, 0.236)], n=2)
        sweep_b(bm, pts, 0.0085, seg=5)

    return [
        soft(p + "__Pouch", pouch, "ft_linen", col, ORGANIC_ANGLE),
        soft(p + "__Cord", cord, "ft_thong", col),
        gpart(p + "__Seal", seal, "ft_wax", col),
        soft(p + "__Fuse", fuse, "ft_fuse", col),
    ]


# ---------------------------------------------------------------------------
# Throw_OilFlask: a tall green-glass flask of lamp oil, corked, an oily rag knotted round its neck
# ---------------------------------------------------------------------------

OF_PROFILE = [  # z, radius of the glass
    (-0.400, 0.086), (-0.395, 0.101), (-0.380, 0.119), (-0.350, 0.133), (-0.300, 0.141), (-0.240, 0.142),
    (-0.180, 0.137), (-0.120, 0.124), (-0.060, 0.104), (0.000, 0.081), (0.050, 0.061), (0.100, 0.047),
    (0.160, 0.039), (0.230, 0.037), (0.280, 0.037), (0.300, 0.041), (0.308, 0.047), (0.322, 0.047),
    (0.328, 0.041),
]
OF_FILL = -0.05


def of_radius(z):
    for (z0, r0), (z1, r1) in zip(OF_PROFILE, OF_PROFILE[1:]):
        if z0 <= z <= z1:
            return r0 + (r1 - r0) * (z - z0) / max(1e-9, z1 - z0)
    return OF_PROFILE[-1][1]


def build_oil_flask(col):
    p = "Throw_OilFlask"

    def bottle(bm):
        lathe(bm, [(OF_PROFILE[0][0], 0.0)] + OF_PROFILE, seg=16, axis="Z")

    def oil(bm):
        zs = [-0.390, -0.383, -0.36, -0.32, -0.27, -0.21, -0.15, -0.10, OF_FILL]
        prof = [(zs[0], 0.0)] + [(z, of_radius(z) - 0.012) for z in zs]
        prof[1] = (zs[0], 0.07)
        lathe(bm, prof, seg=12, axis="Z")

    def stopper(bm):
        lathe(bm, [(0.292, 0.0), (0.292, 0.031), (0.318, 0.034), (0.365, 0.040), (0.378, 0.038), (0.386, 0.030),
                   (0.389, 0.0)], seg=12, axis="Z")

    def rag(bm):
        noise = Lumps(37, 2.0)

        def wob(a, k):
            v = Vector((math.cos(a) * 4.0, math.sin(a) * 4.0, k * 0.7))
            return 0.016 * noise(v) + 0.009 * math.cos(5 * a + 0.4 + k)
        z0, z1 = 0.135, 0.215
        for i in range(3):                                         # three crumpled turns, wider towards the knot
            z = z0 + (z1 - z0) * i / 2.0
            r = of_radius(z)
            band_ring(bm, (0, 0, z), "Z", r - 0.002, r + 0.016 + 0.004 * i, 0.036, seg=16,
                      wobble=lambda a, k, i=i: wob(a + i, k))
        knot = Vector((0.006, -0.062, 0.178))
        sphere(bm, knot, 0.03, scale=(1.25, 0.8, 1.0), subdiv=1)
        # two tails hanging from the knot down the shoulder, ragged at the ends
        for ctrl, width in (([knot, (0.03, -0.10, 0.14), (0.055, -0.128, 0.06), (0.07, -0.14, -0.02),
                              (0.078, -0.142, -0.075)], 0.052),
                            ([knot, (-0.03, -0.098, 0.15), (-0.06, -0.12, 0.09), (-0.085, -0.125, 0.04)], 0.044)):
            pts = spline([Vector(c) for c in ctrl], n=3)
            sweep_b(bm, pts, lambda t, w=width: w / 2 * (1.0 - 0.25 * t), seg=6, flat=0.22,
                    up=Vector((1.0, 0.25, 0.0)))

    return [
        soft(p + "__Bottle", bottle, "ft_bottle", col),
        soft(p + "__Oil", oil, "ft_oil", col),
        soft(p + "__Stopper", stopper, "ft_cork", col),
        soft(p + "__Rag", rag, "ft_rag", col, ORGANIC_ANGLE),
    ]


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------

THROWABLE_BUILDERS = {
    "Throw_FireFlask": build_fire_flask,
    "Throw_BlastPowder": build_blast_powder,
    "Throw_FlashPowder": build_flash_powder,
    "Throw_OilFlask": build_oil_flask,
}
THROWABLE_PARTS = {
    "Throw_FireFlask": ["Flask", "Glow", "Cage", "Stopper", "Fuse"],
    "Throw_BlastPowder": ["Keg", "Heads", "Hoops", "Bung", "Fuse"],
    "Throw_FlashPowder": ["Pouch", "Cord", "Seal", "Fuse"],
    "Throw_OilFlask": ["Bottle", "Oil", "Stopper", "Rag"],
}
# The item each replaces (Config/Items.luau `Model`) and the old model's contract size (docs/ASSETS.md).
REPLACES = {"Throw_FireFlask": ("Frag", 0.45), "Throw_BlastPowder": ("PipeBomb", 0.7),
            "Throw_FlashPowder": ("Flashbang", 0.5), "Throw_OilFlask": ("Molotov", 0.8)}

props.BUILDERS.update(THROWABLE_BUILDERS)
props.PROP_PARTS.update(THROWABLE_PARTS)
