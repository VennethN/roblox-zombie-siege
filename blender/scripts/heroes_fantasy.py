"""Hero weapons of the fantasy turn (docs/FANTASY.md; docs/ASSETS.md, "Fantasy turn"), registered into
props.BUILDERS.

Weapon frame as in props_grounded.py: `Grip` at the origin (the centre of the hand that holds the weapon),
forward +Y (`Fwd`), up +Z (`Up`), right +X; points are written (s, f, u) = (x, y, z). Blades keep their cutting
edge down (-u) and the spine up. Point markers follow the contract (`Muzzle`, `Sight`, `Support`, `Eject`);
moving parts (`String`, `Bolt`, `Hammer`) are separate objects with their origin at their own centre.

Held in the LEFT hand (mount them on LeftHand): `Hero_Longbow` (Grip at the middle of the handle, Fwd the
arrow's direction, Up the upper limb; `Support` is where the drawing hand pinches the string at rest) and
`Hero_KiteShield` (Grip at the handle behind the shield, Fwd along the forearm, Up towards the shield's top,
the face towards -s: outward from the left arm, forward when the forearm lies across the chest).

Tone: weathered heroic fantasy. Worn steel, blackened iron, leather, wood, cord, a little gold; the rune
staff's crystal and runes are its `Glow` part. Everything is deterministic (no unseeded noise), so two builds
give identical FBX files.

New material keys (registered into props_grounded.ROBLOX_MATERIAL, see docs/ASSETS.md): stone (Slate), iron
(CorrodedMetal), fur (Carpet), planks (WoodPlanks).
"""

import math

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import props
import props_grounded as PG
from infected_grounded import frames, spline
from props_grounded import (add_finish, box, cyl, gpart, gun, lathe, pipe_y, rx, side, sphere, torus, tube,
                            _new, xform)

# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

for _key, _material in (("stone", "Slate"), ("iron", "CorrodedMetal"), ("fur", "Carpet"), ("planks", "WoodPlanks")):
    PG.ROBLOX_MATERIAL.setdefault(_key, _material)

for _name, _key, _rgb, _rough, _metal in (
    # steel and iron
    ("fw_blade", "steel", (0.60, 0.61, 0.62), 0.32, 0.95),          # worn bright steel
    ("fw_blade_dark", "steel", (0.47, 0.475, 0.48), 0.4, 0.9),      # the buster's forge-darkened flats
    ("fw_edge", "steel", (0.80, 0.81, 0.82), 0.22, 1.0),            # honed edges
    ("fw_fuller", "steel", (0.22, 0.225, 0.23), 0.5, 0.85),         # fullers read as grooves
    ("fw_iron", "steel", (0.17, 0.17, 0.175), 0.5, 0.8),            # blackened iron fittings
    ("fw_steel_dark", "steel", (0.30, 0.31, 0.32), 0.4, 0.9),
    ("fw_blued", "steel", (0.16, 0.17, 0.19), 0.32, 0.85),          # the flintlock's browned barrel
    ("fw_gold", "steel", (0.80, 0.62, 0.28), 0.3, 1.0),
    ("fw_brass", "steel", (0.70, 0.53, 0.26), 0.35, 0.95),
    # leather, cord, horn
    ("fw_leather", "leather", (0.27, 0.16, 0.09), 0.72, 0.0),
    ("fw_leather_dark", "leather", (0.14, 0.095, 0.07), 0.75, 0.0),
    ("fw_leather_red", "leather", (0.36, 0.12, 0.09), 0.7, 0.0),
    ("fw_leather_green", "leather", (0.22, 0.25, 0.15), 0.72, 0.0),
    ("fw_cord", "cloth", (0.50, 0.43, 0.30), 0.9, 0.0),
    ("fw_cord_green", "cloth", (0.24, 0.33, 0.20), 0.9, 0.0),
    ("fw_horn", "leather", (0.13, 0.10, 0.08), 0.4, 0.0),
    ("fw_antler", "leather", (0.66, 0.58, 0.47), 0.65, 0.0),
    # wood
    ("fw_yew", "wood", (0.62, 0.39, 0.21), 0.55, 0.0),
    ("fw_wood_dark", "wood", (0.21, 0.135, 0.085), 0.6, 0.0),
    ("fw_walnut", "wood", (0.38, 0.22, 0.12), 0.5, 0.0),
    ("fw_ash", "wood", (0.72, 0.59, 0.40), 0.6, 0.0),
    ("fw_paint_blue", "wood", (0.14, 0.21, 0.37), 0.7, 0.0),        # painted boards of the kite shield
    # string, fletching
    ("fw_string", "cloth", (0.84, 0.80, 0.68), 0.8, 0.0),
    ("fw_feather", "cloth", (0.60, 0.57, 0.52), 0.9, 0.0),
    ("fw_feather_cock", "cloth", (0.33, 0.46, 0.27), 0.9, 0.0),
    # the rune staff's crystal and runes
    ("fw_crystal", "glow", (0.50, 0.88, 1.0), 0.3, 0.0),
):
    add_finish(_name, _key, _rgb, _rough, _metal)

PG.FINISH_MATERIAL.setdefault("fw_antler", "Limestone")
PG.FINISH_MATERIAL.setdefault("fw_horn", "Limestone")


# ---------------------------------------------------------------------------
# Modelling helpers (weapon frame: s = +X, f = +Y, u = +Z)
# ---------------------------------------------------------------------------

def V(s, f, u):
    return Vector((s, f, u))


def loft(bm, rings, cap0=True, cap1=True, tip0=None, tip1=None):
    """Quads between consecutive closed rings (same point count); ends capped with an n-gon or closed to a
    tip point."""
    vs = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(vs[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if tip0 is not None:
        t = bm.verts.new(Vector(tip0))
        for i in range(n):
            bm.faces.new((vs[0][(i + 1) % n], vs[0][i], t))
    elif cap0:
        bm.faces.new(list(reversed(vs[0])))
    if tip1 is not None:
        t = bm.verts.new(Vector(tip1))
        for i in range(n):
            bm.faces.new((vs[-1][i], vs[-1][(i + 1) % n], t))
    elif cap1:
        bm.faces.new(vs[-1])


def sweep_b(bm, pts, radius, seg=8, flat=1.0, cap0=True, cap1=True, tip=False, up=None, phase=0.0):
    """Tube along points given in the modelling frame (Blender axes). radius: number, list or f(t);
    flat < 1 flattens the section along the binormal; tip closes the last ring to a point."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    fr = frames(pts, up)
    rings = []
    for i, p in enumerate(pts):
        t = i / (n - 1)
        r = radius(t) if callable(radius) else (radius[i] if isinstance(radius, (list, tuple)) else radius)
        if tip and i == n - 1:
            rings.append([bm.verts.new(p)])
            continue
        _T, N, B = fr[i]
        rings.append([bm.verts.new(p + N * (math.cos(phase + 2 * math.pi * j / seg) * r) +
                                   B * (math.sin(phase + 2 * math.pi * j / seg) * r * flat)) for j in range(seg)])
    for a, b in zip(rings, rings[1:]):
        if len(b) == 1:
            for j in range(seg):
                bm.faces.new((a[j], a[(j + 1) % seg], b[0]))
        else:
            for j in range(seg):
                k = (j + 1) % seg
                bm.faces.new((a[j], a[k], b[k], b[j]))
    if cap0:
        bm.faces.new(list(reversed(rings[0])))
    if cap1 and not tip:
        bm.faces.new(rings[-1])


def strip(bm, p0, p1, width, depth, normal, ext=None):
    """A flat bar from p0 to p1 lying on a surface with the given normal: `width` across, `depth` proud of
    the surface. The ends are extended by half the width so strokes join cleanly."""
    p0, p1, nrm = Vector(p0), Vector(p1), Vector(normal).normalized()
    d = p1 - p0
    if d.length < 1e-6:
        return
    d.normalize()
    e = width / 2 if ext is None else ext
    a, b = p0 - d * e, p1 + d * e
    w = d.cross(nrm).normalized() * (width / 2)
    pts = [a - w, b - w, b + w, a + w]
    loft(bm, [pts, [p + nrm * depth for p in pts]])


# Rune glyphs: strokes in a unit cell (x right, y up). Fictional, built from straight cuts like carved runes.
RUNES = [
    [[(0.5, 0.0), (0.5, 1.0)], [(0.5, 1.0), (0.88, 0.72)], [(0.5, 0.62), (0.88, 0.34)]],
    [[(0.25, 0.0), (0.25, 1.0)], [(0.25, 0.9), (0.8, 0.55)], [(0.8, 0.55), (0.25, 0.2)]],
    [[(0.5, 0.0), (0.5, 1.0)], [(0.18, 0.8), (0.82, 0.2)]],
    [[(0.2, 0.0), (0.2, 1.0)], [(0.8, 0.0), (0.8, 1.0)], [(0.2, 0.72), (0.8, 0.28)]],
    [[(0.5, 0.0), (0.5, 1.0)], [(0.14, 0.78), (0.5, 0.45)], [(0.86, 0.78), (0.5, 0.45)]],
    [[(0.78, 1.0), (0.22, 0.5)], [(0.22, 0.5), (0.78, 0.0)]],
    [[(0.3, 0.0), (0.3, 1.0)], [(0.3, 1.0), (0.82, 0.74)], [(0.82, 0.74), (0.3, 0.5)]],
    [[(0.18, 0.0), (0.82, 1.0)], [(0.82, 0.0), (0.18, 1.0)]],
    [[(0.5, 0.0), (0.5, 1.0)], [(0.5, 0.42), (0.85, 0.0)], [(0.5, 0.42), (0.15, 0.0)]],
    [[(0.2, 0.0), (0.2, 1.0)], [(0.2, 1.0), (0.8, 0.0)], [(0.8, 0.0), (0.8, 1.0)]],
    [[(0.5, 1.0), (0.9, 0.5)], [(0.9, 0.5), (0.5, 0.0)], [(0.5, 0.0), (0.1, 0.5)], [(0.1, 0.5), (0.5, 1.0)]],
    [[(0.5, 0.0), (0.5, 1.0)], [(0.15, 1.0), (0.5, 0.65)], [(0.85, 1.0), (0.5, 0.65)], [(0.15, 0.0), (0.5, 0.35)],
     [(0.85, 0.0), (0.5, 0.35)]],
]


def rune(bm, index, origin, right, up, normal, size, width=None, depth=0.006):
    """Glyph `index` centred on `origin` on a surface (right/up: directions in the surface, normal: outward)."""
    o, r, u = Vector(origin), Vector(right).normalized(), Vector(up).normalized()
    w = width if width is not None else size * 0.13
    for stroke in RUNES[index % len(RUNES)]:
        for (x0, y0), (x1, y1) in zip(stroke, stroke[1:]):
            p0 = o + r * ((x0 - 0.5) * size * 0.62) + u * ((y0 - 0.5) * size)
            p1 = o + r * ((x1 - 0.5) * size * 0.62) + u * ((y1 - 0.5) * size)
            strip(bm, p0, p1, w, depth, normal)


def wrapped(bm, f0, f1, r, pitch=0.12, depth=0.014, seg=10, rows=5, squash=(1.0, 1.0), s=0.0, u=0.0):
    """Grip with a helical leather wrap: a surface of revolution along f whose radius rises in a spiral ridge."""
    n = max(2, int(round((f1 - f0) / pitch * rows)))
    rings = []
    for i in range(n + 1):
        f = f0 + (f1 - f0) * i / n
        ring = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            ph = 2 * math.pi * (f - f0) / pitch - a
            k = 0.5 + 0.5 * math.cos(ph)
            rr = r + depth * (k ** 3 - 0.5)
            ring.append(V(s + rr * math.cos(a) * squash[0], f, u + rr * math.sin(a) * squash[1]))
        rings.append(ring)
    loft(bm, rings)


def ring_f(bm, f, R, r, s=0.0, u=0.0, seg=14, rseg=4, squash=(1.0, 1.0)):
    """A ring (collar, band) round the forward axis at f."""
    lathe(bm, [(f - r, R - r * 0.2), (f - r * 0.6, R + r * 0.55), (f + r * 0.6, R + r * 0.55), (f + r, R - r * 0.2)],
          seg=seg, center=(s, 0, u), squash=squash)


def interp(table, f, idx):
    """Linear interpolation of column idx of a table sorted by its first column."""
    if f <= table[0][0]:
        return table[0][idx]
    for a, b in zip(table, table[1:]):
        if f <= b[0]:
            k = (f - a[0]) / max(1e-9, b[0] - a[0])
            return a[idx] + (b[idx] - a[idx]) * k
    return table[-1][idx]


def sec_single(f, ue, ub, us, t, te=0.008, ch=0.014):
    """Single-edged blade section (s, f, u): honed edge at ue, bevel line at ub, flat spine at us."""
    ch = min(ch, max(0.002, (us - ub) * 0.3), t * 0.6)
    return [V(te, f, ue), V(t, f, ub), V(t, f, us - ch), V(t - ch, f, us), V(-t + ch, f, us), V(-t, f, us - ch),
            V(-t, f, ub), V(-te, f, ue)]


def blade_single(bm_blade, bm_edge, stations, tip):
    """Single-edged blade: the flats and spine (bm_blade) and the edge bevel strip (bm_edge) as two meshes.
    stations: [(f, ue, ub, us, t, te)]; tip: (s, f, u) of the point."""
    flats, edges = [], []
    for f, ue, ub, us, t, te in stations:
        sec = sec_single(f, ue, ub, us, t, te)
        flats.append(sec[1:7])
        edges.append([sec[0], sec[1], sec[6], sec[7]])
    loft(bm_blade, flats, tip1=tip)
    loft(bm_edge, edges, tip1=tip)


def sec_double(f, h, t, bev, te=0.006, uc=0.0):
    """Double-edged blade: flats (s = +-t) between the two bevel lines, edges at uc +- h."""
    return {"flat": [V(t, f, uc - h + bev), V(t, f, uc + h - bev), V(-t, f, uc + h - bev), V(-t, f, uc - h + bev)],
            "top": [V(t, f, uc + h - bev), V(te, f, uc + h), V(-te, f, uc + h), V(-t, f, uc + h - bev)],
            "bottom": [V(te, f, uc - h), V(t, f, uc - h + bev), V(-t, f, uc - h + bev), V(-te, f, uc - h)]}


def fuller(bm, f0, f1, u0, u1, t_of, taper=0.12, n=12):
    """A shallow fuller strip on both flats (a darker part a hair proud of the surface), its ends rounded."""
    for sg in (-1, 1):
        rings = []
        for i in range(n + 1):
            f = f0 + (f1 - f0) * i / n
            k = min(1.0, (f - f0) / taper, (f1 - f) / taper)
            k = math.sqrt(max(0.05, k))
            uc, hu = (u0 + u1) / 2, (u1 - u0) / 2 * k
            t = t_of(f)
            rings.append([V(sg * (t - 0.002), f, uc - hu), V(sg * (t + 0.004), f, uc - hu),
                          V(sg * (t + 0.004), f, uc + hu), V(sg * (t - 0.002), f, uc + hu)])
        loft(bm, rings)


def oct_ring(f, R, s=0.0, u=0.0, n=8, squash=(1.0, 1.0), phase=math.pi / 8):
    return [V(s + R * math.cos(phase + 2 * math.pi * i / n) * squash[0], f,
              u + R * math.sin(phase + 2 * math.pi * i / n) * squash[1]) for i in range(n)]


def rivet(bm, c, normal, r=0.03, h=0.018, seg=8):
    c, nrm = Vector(c), Vector(normal).normalized()
    cyl(bm, tuple(c - nrm * 0.004), tuple(c + nrm * h * 0.6), r, seg, r2=r * 0.9)
    sphere(bm, tuple(c + nrm * h * 0.5), r * 0.85, (1, 1, 0.6), 1)


# ---------------------------------------------------------------------------
# Hero_BusterSword: the Breaker's two-handed greatsword. Blade about 5.1 studs, a wide single edge with a
# clipped point, two notches in the spine and a few nicks in the edge, a darker fuller, a gold maker's mark on
# the ricasso, a heavy iron guard and pommel, a long leather-wrapped grip. Grip = the upper (right) hand under
# the guard; Support = the lower (left) hand.
# ---------------------------------------------------------------------------

BUSTER_BASE = [  # f, edge u, bevel-line u, spine u, half thickness, edge half thickness
    (0.42, -0.53, -0.47, 0.50, 0.090, 0.090),     # ricasso: blunt
    (0.90, -0.53, -0.47, 0.50, 0.090, 0.090),
    (1.02, -0.53, -0.27, 0.50, 0.087, 0.008),     # the edge starts
    (2.60, -0.485, -0.25, 0.49, 0.079, 0.008),
    (4.10, -0.445, -0.23, 0.475, 0.071, 0.008),
    (4.78, -0.41, -0.21, 0.465, 0.065, 0.008),
    (5.14, -0.33, -0.17, 0.37, 0.050, 0.007),
    (5.44, -0.21, -0.135, 0.11, 0.028, 0.006),
]
BUSTER_TIP = (0.0, 5.60, -0.17)
BUSTER_NOTCHES = [(1.18, 1.36, 0.13), (1.62, 1.80, 0.13)]       # spine notches: f0, f1, depth
BUSTER_NICKS = [(2.25, 0.06, 0.055), (3.35, 0.045, 0.04), (4.02, 0.05, 0.05)]  # edge nicks: f, half width, depth
BUSTER_SUPPORT = (0.0, -0.62, 0.0)


def buster_stations():
    fs = set(row[0] for row in BUSTER_BASE)
    for f0, f1, _d in BUSTER_NOTCHES:
        fs.update((f0, f0 + 0.035, f1 - 0.035, f1))
    for f, w, _d in BUSTER_NICKS:
        fs.update((f - w, f, f + w))
    for k in range(1, 9):                                # extra rings along the long flats keep the loft even
        fs.add(round(1.02 + (4.78 - 1.02) * k / 9, 4))
    out = []
    for f in sorted(fs):
        ue, ub, us, t, te = (interp(BUSTER_BASE, f, i) for i in range(1, 6))
        for f0, f1, d in BUSTER_NOTCHES:
            if f0 < f < f1:
                us -= d * min(1.0, (f - f0) / 0.035, (f1 - f) / 0.035)
        for fn, w, d in BUSTER_NICKS:
            if abs(f - fn) < w:
                ue += d * (1.0 - abs(f - fn) / w)
        out.append((f, ue, ub, us, t, te))
    return out


def build_buster_sword(col):
    p = "Hero_BusterSword"
    stations = buster_stations()

    def t_of(f):
        return interp(BUSTER_BASE, f, 4)

    def blade(bm):
        import bmesh as _b
        tmp = _b.new()
        blade_single(bm, tmp, stations, BUSTER_TIP)
        tmp.free()

    def edge(bm):
        import bmesh as _b
        tmp = _b.new()
        blade_single(tmp, bm, stations, BUSTER_TIP)
        tmp.free()

    def full(bm):
        fuller(bm, 1.08, 4.30, 0.15, 0.31, t_of, taper=0.16, n=16)

    def guard(bm):
        prof = [(0.19, -0.58), (0.19, 0.58), (0.23, 0.80), (0.30, 0.88), (0.40, 0.86), (0.455, 0.62), (0.455, -0.62),
                (0.40, -0.86), (0.30, -0.88), (0.23, -0.80)]
        side(bm, prof, -0.16, 0.16, 0.035, seg=2)
        box(bm, (0, 0.50, 0.0), (0.215, 0.12, 0.62), 0.025)          # langet over the ricasso
        for sg in (-1, 1):                                              # bosses on the guard faces
            cyl(bm, (sg * 0.16, 0.32, 0.0), (sg * 0.2, 0.32, 0.0), 0.085, 10, r2=0.07)

    def handle(bm):
        wrapped(bm, -0.96, 0.19, 0.104, pitch=0.13, depth=0.016, seg=10, rows=5, squash=(0.86, 1.0))

    def pommel(bm):
        lathe(bm, [(-0.96, 0.095), (-1.0, 0.15), (-1.06, 0.185), (-1.16, 0.19), (-1.24, 0.165), (-1.29, 0.11),
                   (-1.31, 0.0)], seg=8, phase=math.pi / 8, squash=(0.8, 1.0))

    def inlay(bm):
        ring_f(bm, -0.965, 0.112, 0.022, squash=(0.86, 1.0))           # ferrules at both ends of the grip
        ring_f(bm, 0.175, 0.112, 0.022, squash=(0.86, 1.0))
        for sg in (-1, 1):                                              # maker's mark on the ricasso, both flats
            nrm = V(sg, 0, 0)
            x = sg * 0.090
            for k, (f, idx) in enumerate(((0.56, 0), (0.70, 4), (0.84, 9))):
                rune(bm, idx, V(x, f, 0.10), V(0, 0, 1), V(0, 1, 0), nrm, 0.1,
                     width=0.016, depth=0.004)
            strip(bm, V(x, 0.48, -0.06), V(x, 0.92, -0.06), 0.012, 0.004, nrm)
            strip(bm, V(x, 0.48, 0.26), V(x, 0.92, 0.26), 0.012, 0.004, nrm)
            for f in (0.19, 0.455):                                     # gold lines along the guard's faces
                strip(bm, V(sg * 0.16, f + (0.02 if f < 0.3 else -0.02), -0.7), V(sg * 0.16, f + (0.02 if f < 0.3 else -0.02), 0.7),
                      0.014, 0.004, nrm)

    parts = [
        gpart(p + "__Blade", blade, "fw_blade_dark", col),
        gpart(p + "__Edge", edge, "fw_edge", col),
        gpart(p + "__Fuller", full, "fw_fuller", col),
        gpart(p + "__Guard", guard, "fw_iron", col),
        gpart(p + "__Handle", handle, "fw_leather", col),
        gpart(p + "__Pommel", pommel, "fw_iron", col),
        gpart(p + "__Inlay", inlay, "fw_gold", col),
    ]
    _sharpen(parts[:3], 12)
    return gun(p, col, parts, [("Support", BUSTER_SUPPORT)])


def _sharpen(objs, degrees):
    """Crisper creases on blades (bevel lines read as lines)."""
    for o in objs:
        o.data.set_sharp_from_angle(angle=math.radians(degrees))


# ---------------------------------------------------------------------------
# Hero_ArmingSword: the Knight's one-handed sword, 3.5 long. Double edge with a fuller, curved quillons, a
# gold wheel pommel and a gold wire wound round the leather grip.
# ---------------------------------------------------------------------------

ARMING_BASE = [  # f, half width, half thickness
    (0.32, 0.158, 0.036),
    (0.9, 0.150, 0.034),
    (1.8, 0.136, 0.030),
    (2.55, 0.118, 0.026),
    (2.88, 0.085, 0.020),
    (3.06, 0.040, 0.012),
]
ARMING_TIP = 3.16


def build_arming_sword(col):
    p = "Hero_ArmingSword"
    fs = sorted(set([r[0] for r in ARMING_BASE] + [round(0.32 + 2.2 * k / 8, 3) for k in range(1, 8)]))

    def secs():
        out = []
        for f in fs:
            h, t = interp(ARMING_BASE, f, 1), interp(ARMING_BASE, f, 2)
            bev = min(0.062, h * 0.55)
            out.append(sec_double(f, h, t, bev))
        return out

    def blade(bm):
        loft(bm, [s["flat"] for s in secs()], tip1=V(0, ARMING_TIP, 0))

    def edges(bm):
        ss = secs()
        loft(bm, [s["top"] for s in ss], tip1=V(0, ARMING_TIP, 0))
        loft(bm, [s["bottom"] for s in ss], tip1=V(0, ARMING_TIP, 0))

    def full(bm):
        fuller(bm, 0.36, 2.15, -0.034, 0.034, lambda f: interp(ARMING_BASE, f, 2), taper=0.2, n=12)

    def guard(bm):
        box(bm, (0, 0.27, 0), (0.15, 0.11, 0.26), 0.03)
        for sg in (-1, 1):
            pts = [V(0, 0.27, sg * 0.1), V(0, 0.27, sg * 0.3), V(0, 0.30, sg * 0.46), V(0, 0.36, sg * 0.56)]
            sweep_b(bm, spline(pts, n=3), lambda t: 0.045 - 0.017 * t, seg=8, up=(1, 0, 0))
            sphere(bm, (0, 0.37, sg * 0.585), 0.042, (1, 1, 1), 1)
        box(bm, (0, 0.34, 0), (0.09, 0.06, 0.2), 0.015)                 # chappe over the blade root

    def handle(bm):
        lathe(bm, [(-0.37, 0.062), (-0.30, 0.072), (-0.08, 0.078), (0.12, 0.072), (0.21, 0.064)], seg=10,
              squash=(0.82, 1.0))

    def wire(bm):
        pts = []
        for i in range(61):
            f = -0.33 + 0.5 * i / 60
            a = 2 * math.pi * 7 * i / 60
            r = interp([(-0.37, 0.064), (-0.08, 0.08), (0.21, 0.066)], f, 1)
            pts.append(V(r * math.cos(a) * 0.82, f, r * math.sin(a)))
        sweep_b(bm, pts, 0.009, seg=4)
        ring_f(bm, -0.355, 0.068, 0.016, squash=(0.82, 1.0))
        ring_f(bm, 0.19, 0.07, 0.016, squash=(0.82, 1.0))

    def pommel(bm):
        lathe(bm, [(-0.40, 0.05), (-0.41, 0.11), (-0.43, 0.15), (-0.49, 0.16), (-0.55, 0.15), (-0.57, 0.11),
                   (-0.58, 0.05), (-0.62, 0.035), (-0.64, 0.0)], seg=12, axis="Y", squash=(0.62, 1.0))

    parts = [
        gpart(p + "__Blade", blade, "fw_blade", col),
        gpart(p + "__Edge", edges, "fw_edge", col),
        gpart(p + "__Fuller", full, "fw_fuller", col),
        gpart(p + "__Guard", guard, "fw_steel_dark", col),
        gpart(p + "__Handle", handle, "fw_leather_dark", col),
        gpart(p + "__Wire", wire, "fw_gold", col),
        gpart(p + "__Pommel", pommel, "fw_gold", col),
    ]
    _sharpen(parts[:3], 12)
    return gun(p, col, parts, [])


# ---------------------------------------------------------------------------
# Hero_HuntingKnife: the Ranger's knife, 1.2 long: a drop-point blade with a fuller, a brass guard and an
# antler handle.
# ---------------------------------------------------------------------------

KNIFE_BASE = [  # f, edge u, bevel u, spine u, half thickness, edge half thickness
    (0.20, -0.105, -0.10, 0.07, 0.030, 0.026),
    (0.26, -0.11, -0.05, 0.072, 0.030, 0.006),
    (0.55, -0.112, -0.05, 0.072, 0.028, 0.006),
    (0.72, -0.095, -0.04, 0.062, 0.024, 0.005),
    (0.83, -0.06, -0.025, 0.035, 0.017, 0.005),
    (0.90, -0.03, -0.012, 0.012, 0.010, 0.004),
]
KNIFE_TIP = (0.0, 0.935, 0.0)


def build_hunting_knife(col):
    p = "Hero_HuntingKnife"
    stations = [(f,) + tuple(interp(KNIFE_BASE, f, i) for i in range(1, 6))
                for f in sorted(set([r[0] for r in KNIFE_BASE] + [0.38, 0.47, 0.64, 0.78]))]

    def blade(bm):
        import bmesh as _b
        tmp = _b.new()
        blade_single(bm, tmp, stations, KNIFE_TIP)
        tmp.free()

    def edge(bm):
        import bmesh as _b
        tmp = _b.new()
        blade_single(tmp, bm, stations, KNIFE_TIP)
        tmp.free()

    def full(bm):
        fuller(bm, 0.27, 0.66, 0.012, 0.038, lambda f: interp(KNIFE_BASE, f, 4), taper=0.08, n=8)

    def guard(bm):
        prof = [(0.155, -0.15), (0.155, 0.11), (0.17, 0.125), (0.205, 0.12), (0.215, 0.09), (0.215, -0.13),
                (0.2, -0.165), (0.17, -0.17)]
        side(bm, prof, -0.05, 0.05, 0.012)

    def handle(bm):
        prof = [(-0.30, 0.066), (-0.26, 0.074), (-0.18, 0.070), (-0.10, 0.076), (-0.02, 0.071), (0.06, 0.074),
                (0.13, 0.068), (0.155, 0.064)]
        lathe(bm, prof, seg=9, squash=(0.82, 1.0), phase=0.3)
        for f, a in ((-0.2, 0.4), (-0.05, 2.3), (0.08, 4.1)):            # knobs of the antler
            sphere(bm, (0.066 * math.cos(a) * 0.82, f, 0.066 * math.sin(a)), 0.024, (1, 1.3, 1), 1)

    def pommel(bm):
        lathe(bm, [(-0.30, 0.06), (-0.32, 0.072), (-0.36, 0.07), (-0.38, 0.05), (-0.39, 0.0)], seg=10, squash=(0.82, 1.0))
        torus(bm, (0, -0.405, 0), 0.04, 0.011, seg=10, rseg=4, axis="X")  # lanyard ring

    parts = [
        gpart(p + "__Blade", blade, "fw_blade", col),
        gpart(p + "__Edge", edge, "fw_edge", col),
        gpart(p + "__Fuller", full, "fw_fuller", col),
        gpart(p + "__Guard", guard, "fw_brass", col),
        gpart(p + "__Handle", handle, "fw_antler", col),
        gpart(p + "__Pommel", pommel, "fw_brass", col),
    ]
    _sharpen(parts[:3], 12)
    return gun(p, col, parts, [])


# ---------------------------------------------------------------------------
# Hero_Mace: the Cleric's flanged mace, 2.75 long: seven steel flanges round a core under a gold sun boss,
# an iron-banded dark-wood haft and a leather grip.
# ---------------------------------------------------------------------------

def build_mace(col):
    p = "Hero_Mace"

    def shaft(bm):
        lathe(bm, [(-0.50, 0.066), (0.3, 0.070), (1.2, 0.074), (1.62, 0.078)], seg=10)

    def handle(bm):
        wrapped(bm, -0.44, 0.30, 0.083, pitch=0.11, depth=0.013, seg=10, rows=5)

    def head(bm):
        lathe(bm, [(1.56, 0.09), (1.62, 0.118), (2.24, 0.118), (2.32, 0.085)], seg=14)
        outline = [(1.64, 0.06), (1.66, 0.10), (1.74, 0.20), (1.86, 0.27), (2.10, 0.285), (2.22, 0.24), (2.28, 0.15),
                   (2.30, 0.10), (2.30, 0.06)]
        for k in range(7):
            before = set(bm.verts)
            left, right = [], []
            for f, r in outline:
                t = 0.036 if r < 0.11 else 0.036 * (1.0 - 0.55 * (r - 0.1) / 0.19)
                left.append(bm.verts.new(V(-t, f, r)))
                right.append(bm.verts.new(V(t, f, r)))
            bm.faces.new(list(reversed(left)))
            bm.faces.new(right)
            m = len(outline)
            for i in range(m):
                j = (i + 1) % m
                bm.faces.new((left[i], left[j], right[j], right[i]))
            xform(bm, _new(bm, before), Matrix.Rotation(2 * math.pi * k / 7, 4, "Y"))

    def fittings(bm):
        ring_f(bm, 1.57, 0.092, 0.03)
        ring_f(bm, 1.30, 0.082, 0.022)
        ring_f(bm, -0.45, 0.09, 0.024)
        ring_f(bm, 0.31, 0.09, 0.024)
        lathe(bm, [(2.30, 0.09), (2.34, 0.12), (2.38, 0.12), (2.42, 0.08), (2.47, 0.05), (2.55, 0.0)], seg=14)
        for k in range(8):                                               # sun rays on the top boss
            a = 2 * math.pi * k / 8
            strip(bm, V(0.06 * math.cos(a), 2.385, 0.06 * math.sin(a)), V(0.15 * math.cos(a), 2.36, 0.15 * math.sin(a)),
                  0.022, 0.012, V(math.cos(a) * 0.3, 1, math.sin(a) * 0.3))
        lathe(bm, [(-0.50, 0.075), (-0.54, 0.095), (-0.60, 0.1), (-0.65, 0.08), (-0.68, 0.0)], seg=10)   # pommel

    parts = [
        gpart(p + "__Shaft", shaft, "fw_wood_dark", col),
        gpart(p + "__Handle", handle, "fw_leather", col),
        gpart(p + "__Head", head, "fw_blade", col),
        gpart(p + "__Fittings", fittings, "fw_gold", col),
    ]
    _sharpen(parts[2:3], 25)
    return gun(p, col, parts, [])


# ---------------------------------------------------------------------------
# Hero_KiteShield: the Knight's kite shield, 2.0 wide and 3.3 tall, held on the LEFT forearm. Painted boards
# in a curved face, an iron rim with rivets, a gold eight-pointed star, the arm strap and handle behind.
# Grip = the handle (the left fist), Fwd along the forearm, Up = the shield's top; the face points to -s.
# ---------------------------------------------------------------------------

SHIELD_FC = -0.42          # f of the shield's vertical centre line (the forearm runs from f -0.95 to 0)
SHIELD_BACK = -0.58        # s of the back surface on the centre line (clear of a 1-stud forearm)
SHIELD_CURVE = 0.12        # the side edges curve back towards the arm by this much
SHIELD_THICK = 0.085
SHIELD_TOP_C, SHIELD_TOP_H, SHIELD_POINT, SHIELD_HALF_W = 0.30, 0.82, -2.18, 1.0


def shield_width(u):
    """Half width of the kite at height u (0 above the point, full width where the round top begins)."""
    if u >= SHIELD_TOP_C:
        k = (u - SHIELD_TOP_C) / SHIELD_TOP_H
        return SHIELD_HALF_W * math.sqrt(max(0.0, 1.0 - k * k))
    k = (SHIELD_TOP_C - u) / (SHIELD_TOP_C - SHIELD_POINT)
    return SHIELD_HALF_W * max(0.0, 1.0 - k ** 1.45) ** 0.85


def shield_outline():
    """Kite outline (f, u), counter-clockwise: the round top, the left side down to the point, the right side."""
    pts = []
    for i in range(13):
        a = math.pi * i / 12
        pts.append((SHIELD_FC + SHIELD_HALF_W * math.cos(a), SHIELD_TOP_C + SHIELD_TOP_H * math.sin(a)))
    n = 12
    for i in range(1, n):
        u = SHIELD_TOP_C - (SHIELD_TOP_C - SHIELD_POINT) * i / n
        pts.append((SHIELD_FC - shield_width(u), u))
    pts.append((SHIELD_FC, SHIELD_POINT))
    for i in range(n - 1, 0, -1):
        u = SHIELD_TOP_C - (SHIELD_TOP_C - SHIELD_POINT) * i / n
        pts.append((SHIELD_FC + shield_width(u), u))
    return pts


def shield_s(f, back=True):
    """s of the shield's back (or front) surface at f: a cylinder curved round the vertical axis."""
    x = (f - SHIELD_FC) / SHIELD_HALF_W
    s = SHIELD_BACK + SHIELD_CURVE * x * x
    return s if back else s - SHIELD_THICK


def fan_plate(bm, centre, ring, offset):
    """A thin plate: a fan of triangles from centre to the ring, and the same moved by `offset`, walled."""
    c0 = bm.verts.new(Vector(centre))
    c1 = bm.verts.new(Vector(centre) + Vector(offset))
    r0 = [bm.verts.new(Vector(q)) for q in ring]
    r1 = [bm.verts.new(Vector(q) + Vector(offset)) for q in ring]
    n = len(ring)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((c0, r0[j], r0[i]))
        bm.faces.new((c1, r1[i], r1[j]))
        bm.faces.new((r0[i], r0[j], r1[j], r1[i]))


def build_kite_shield(col):
    p = "Hero_KiteShield"
    outline = shield_outline()
    cf, cu = SHIELD_FC, -0.55            # centre of the fan that builds the curved board

    def scaled(scale, back, ds=0.0):
        return [V(shield_s(cf + (f - cf) * scale, back) + ds, cf + (f - cf) * scale, cu + (u - cu) * scale)
                for f, u in outline]

    def face(bm):
        steps = [0.0, 0.25, 0.5, 0.72, 0.9]
        for back in (False, True):
            rings = [[bm.verts.new(q) for q in scaled(k, back)] for k in steps[1:]]
            centre = bm.verts.new(V(shield_s(cf, back), cf, cu))
            m = len(outline)
            for i in range(m):
                j = (i + 1) % m
                tri = (centre, rings[0][i], rings[0][j])
                bm.faces.new(tri if back else tuple(reversed(tri)))
            for a, b in zip(rings, rings[1:]):
                for i in range(m):
                    j = (i + 1) % m
                    quad = (a[i], a[j], b[j], b[i])
                    bm.faces.new(quad if back else tuple(reversed(quad)))
            if back:
                outer_b = rings[-1]
            else:
                outer_f = rings[-1]
        m = len(outline)
        for i in range(m):                                               # the board's edge (hidden by the rim)
            j = (i + 1) % m
            bm.faces.new((outer_f[i], outer_f[j], outer_b[j], outer_b[i]))
        # board seams, painted over: vertical lines across the face
        for k in range(1, 6):
            f = cf - SHIELD_HALF_W + k * (2 * SHIELD_HALF_W) / 6
            us = [u for u in (SHIELD_TOP_C + SHIELD_TOP_H * 0.999, ) ]
            top = SHIELD_TOP_C + SHIELD_TOP_H * math.sqrt(max(0.0, 1.0 - ((f - cf) / SHIELD_HALF_W) ** 2)) - 0.1
            lo = SHIELD_POINT
            for i in range(200):                                         # lowest u still inside the kite at f
                u = SHIELD_POINT + (SHIELD_TOP_C - SHIELD_POINT) * i / 200
                if shield_width(u) >= abs(f - cf) + 0.1:
                    lo = u
                    break
            del us
            strip(bm, V(shield_s(f, False), f, lo), V(shield_s(f, False), f, top), 0.012, 0.004, V(-1, 0, 0), ext=0.0)

    def rim(bm):
        m = len(outline)
        rings = [scaled(0.905, False, -0.014), scaled(1.0, False, -0.022), scaled(1.0, True, 0.016),
                 scaled(0.905, True, 0.012)]
        vs = [[bm.verts.new(q) for q in r] for r in rings]
        for a, b in zip(vs, vs[1:] + vs[:1]):
            for i in range(m):
                j = (i + 1) % m
                bm.faces.new((a[i], a[j], b[j], b[i]))
        for i in range(0, m, 3):                                         # rivets round the rim
            f, u = outline[i]
            ff, uu = cf + (f - cf) * 0.952, cu + (u - cu) * 0.952
            rivet(bm, V(shield_s(ff, False) - 0.014, ff, uu), V(-1, 0, 0), r=0.032, h=0.026, seg=6)

    def emblem(bm):
        ec, eu = cf, -0.22
        n = 16
        radius = [0.64 if i % 4 == 0 else (0.40 if i % 2 == 0 else 0.15) for i in range(n)]
        pts = [(ec + radius[i] * math.cos(math.pi / 2 + 2 * math.pi * i / n),
                eu + radius[i] * 1.08 * math.sin(math.pi / 2 + 2 * math.pi * i / n)) for i in range(n)]
        fan_plate(bm, V(shield_s(ec, False) - 0.002, ec, eu), [V(shield_s(f, False) - 0.002, f, u) for f, u in pts],
                  V(-0.028, 0, 0))
        for k in range(28):                                              # a ring round the star
            a0, a1 = 2 * math.pi * k / 28, 2 * math.pi * (k + 1) / 28
            f0, u0 = ec + 0.48 * math.cos(a0), eu + 0.53 * math.sin(a0)
            f1, u1 = ec + 0.48 * math.cos(a1), eu + 0.53 * math.sin(a1)
            strip(bm, V(shield_s(f0, False), f0, u0), V(shield_s(f1, False), f1, u1), 0.05, 0.02, V(-1, 0, 0), ext=0.013)
        rivet(bm, V(shield_s(ec, False) - 0.028, ec, eu), V(-1, 0, 0), r=0.075, h=0.05, seg=10)

    def straps(bm):
        # the handle: a leather-wrapped bar along u through the fist, on two blocks from the shield's back
        before = set(bm.verts)
        wrapped(bm, -0.38, 0.38, 0.06, pitch=0.1, depth=0.01, seg=8, rows=4)
        xform(bm, _new(bm, before), rx(90))
        for u in (-0.46, 0.46):
            sb = shield_s(0.0)
            box(bm, ((sb + 0.07) / 2, 0.0, u), (0.07 - sb, 0.15, 0.13), 0.025)
        # the forearm strap near the elbow, round a 1-stud forearm
        sb = shield_s(-0.72)
        pts = [V(sb, -0.72, 0.57), V(sb + 0.4, -0.72, 0.62), V(0.36, -0.72, 0.62), V(0.6, -0.72, 0.36),
               V(0.6, -0.72, -0.36), V(0.36, -0.72, -0.62), V(sb + 0.4, -0.72, -0.62), V(sb, -0.72, -0.57)]
        sweep_b(bm, spline(pts, n=3), 0.075, seg=6, flat=0.22, up=(0, 1, 0))
        for u in (-0.57, 0.57):
            box(bm, (sb + 0.03, -0.72, u), (0.08, 0.2, 0.12), 0.02)
        box(bm, (shield_s(-0.42) + 0.02, -0.42, 0.62), (0.04, 0.12, 0.85), 0.01)     # guige strap up the back
        box(bm, (shield_s(-0.42) + 0.02, -0.42, -1.0), (0.04, 0.12, 1.1), 0.01)

    parts = [
        gpart(p + "__Face", face, "fw_paint_blue", col),
        gpart(p + "__Rim", rim, "fw_iron", col),
        gpart(p + "__Emblem", emblem, "fw_gold", col),
        gpart(p + "__Straps", straps, "fw_leather", col),
    ]
    return gun(p, col, parts, [])


# ---------------------------------------------------------------------------
# Hero_Longbow: the Ranger's longbow, 4.6 tall, held in the LEFT hand. Dark carved riser with a leather grip
# and gold bands, yew limbs with cord bindings and horn nocks, a linen string (`String`, straight at brace).
# The arrow passes at s = 0 (a cut-out window above the grip). Grip = the middle of the grip; Support = the
# nocking point on the string at rest; Muzzle = the arrow rest; Sight on the arrow line at full draw.
# ---------------------------------------------------------------------------

BOW_ARROW_U = 0.33         # height of the arrow line above the grip centre
BOW_BRACE = -0.50          # f of the string at brace
BOW_DRAW = 2.10            # draw length: f of the nock at full draw is -BOW_DRAW
BOW_TIP_U = 2.28


def bow_limb_points(sign):
    """Centre line of one limb (sign +1 upper, -1 lower) from the end of the riser to the tip (f, u)."""
    ctrl = [(0.0, 0.62), (-0.03, 0.95), (-0.12, 1.4), (-0.27, 1.85), (-0.42, 2.16), (-0.46, 2.27), (-0.44, 2.34)]
    return [(f, sign * u) for f, u in ctrl]


def build_longbow(col):
    p = "Hero_Longbow"

    def riser(bm):
        # grip section and the riser body round it (window cut on the left above the grip)
        rings = []
        for u, w, d, s_off in ((-0.66, 0.085, 0.15, 0.0), (-0.42, 0.10, 0.17, 0.0), (-0.30, 0.11, 0.18, 0.0),
                               (0.28, 0.11, 0.18, 0.0), (0.30, 0.075, 0.17, 0.035), (0.62, 0.07, 0.16, 0.04),
                               (0.70, 0.085, 0.15, 0.0)):
            rings.append([V(s_off + w * math.cos(a) * (1.0 if math.cos(a) > 0 else 1.0), d * 0.5 * math.sin(a) - 0.0, u)
                          for a in [2 * math.pi * k / 10 for k in range(10)]])
        loft(bm, rings)

    def limbs(bm):
        for sign in (1, -1):
            ctrl = bow_limb_points(sign)
            pts = spline([V(0, f, u) for f, u in ctrl], n=4)
            n = len(pts)

            def width(t):
                return 0.085 - 0.05 * t

            rings = []
            fr = frames(pts, up=(1, 0, 0))
            for i, q in enumerate(pts):
                t = i / (n - 1)
                T, N, B = fr[i]
                w, d = width(t), 0.075 - 0.04 * t
                ring = []
                for k in range(8):
                    a = 2 * math.pi * k / 8
                    # D-section: flatter back (towards +f), rounded belly
                    ca, sa = math.cos(a), math.sin(a)
                    ring.append(q + N * (ca * w) + B * (sa * d * (0.7 if sa > 0 else 1.0)))
                rings.append(ring)
            loft(bm, rings)

    def nocks(bm):
        for sign in (1, -1):
            f, u = bow_limb_points(sign)[-1]
            f2, u2 = bow_limb_points(sign)[-2]
            sweep_b(bm, [V(0, f2 + (f - f2) * 0.2, u2 + (u - u2) * 0.2), V(0, f, u), V(0, f + 0.03, u + sign * 0.07)],
                    lambda t: 0.04 * (1 - 0.6 * t), seg=6, tip=True)

    def handle(bm):
        wrapped(bm, -0.3, 0.29, 0.118, pitch=0.09, depth=0.012, seg=10, rows=4, squash=(1.0, 0.92))
        # (built along f; turned to run along u)

    def handle_u(bm):
        before = set(bm.verts)
        handle(bm)
        xform(bm, _new(bm, before), rx(90))

    def bands(bm):
        for u in (-0.66, 0.70):
            before = set(bm.verts)
            ring_f(bm, 0.0, 0.10, 0.03, squash=(1.0, 0.85))
            xform(bm, _new(bm, before), Matrix.Translation(V(0, 0, u)) @ rx(90))
        box(bm, (0.0, 0.07, BOW_ARROW_U - 0.025), (0.05, 0.08, 0.03), 0.01)   # the arrow shelf

    def wraps(bm):
        for sign in (1, -1):
            pts = spline([V(0, f, u) for f, u in bow_limb_points(sign)], n=4)
            for t0 in (0.08, 0.14, 0.86):
                i = int(t0 * (len(pts) - 1))
                c = pts[i]
                d = (pts[i + 1] - pts[i]).normalized()
                lathe_dir(bm, c, d, 0.095 - 0.045 * t0, 0.035)

    def string(bm):
        top = bow_limb_points(1)[-1]
        bot = bow_limb_points(-1)[-1]
        f_s = BOW_BRACE
        cyl(bm, (0, f_s, bot[1] + 0.06), (0, f_s, top[1] - 0.06), 0.013, 6)
        cyl(bm, (0, f_s, BOW_ARROW_U - 0.22), (0, f_s, BOW_ARROW_U + 0.12), 0.019, 6)     # serving
        cyl(bm, (0, f_s, top[1] - 0.06), (0, top[0] + 0.02, top[1] + 0.02), 0.013, 5)    # loops to the nocks
        cyl(bm, (0, f_s, bot[1] + 0.06), (0, bot[0] + 0.02, bot[1] - 0.02), 0.013, 5)
        box(bm, (0, f_s, BOW_ARROW_U + 0.03), (0.04, 0.04, 0.02), 0.006)                   # nock locator

    parts = [
        gpart(p + "__Riser", riser, "fw_wood_dark", col),
        gpart(p + "__Limbs", limbs, "fw_yew", col),
        gpart(p + "__Nocks", nocks, "fw_horn", col),
        gpart(p + "__Handle", handle_u, "fw_leather_green", col),
        gpart(p + "__Bands", bands, "fw_gold", col),
        gpart(p + "__Wraps", wraps, "fw_cord_green", col),
        gpart(p + "__String", string, "fw_string", col, center=True),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0.0, 0.10, BOW_ARROW_U)),
        ("Sight", (0.0, -BOW_DRAW, BOW_ARROW_U)),
        ("Support", (0.0, BOW_BRACE, BOW_ARROW_U)),
    ])


def lathe_dir(bm, c, d, r, length, seg=8):
    """A short band (cord binding) round direction d centred at c."""
    c, d = Vector(c), Vector(d).normalized()
    a = d.orthogonal().normalized()
    b = d.cross(a)
    rings = []
    for t, rr in ((-length / 2, r), (-length / 2 + 0.008, r + 0.012), (length / 2 - 0.008, r + 0.012), (length / 2, r)):
        rings.append([c + d * t + (a * math.cos(2 * math.pi * k / seg) + b * math.sin(2 * math.pi * k / seg)) * rr
                      for k in range(seg)])
    loft(bm, rings)


# ---------------------------------------------------------------------------
# Hero_Arrow: one arrow, 2.4 long. Grip = the nock (where the drawing hand holds it), Fwd along the shaft,
# Up = the cock feather; Muzzle = the tip of the broadhead.
# ---------------------------------------------------------------------------

ARROW_LEN = 2.42


def build_arrow(col):
    p = "Hero_Arrow"
    L = ARROW_LEN

    def shaft(bm):
        lathe(bm, [(0.05, 0.026), (L - 0.22, 0.026)], seg=8)

    def head(bm):
        lathe(bm, [(L - 0.24, 0.028), (L - 0.22, 0.034), (L - 0.14, 0.03)], seg=8)          # socket
        prof = [(L - 0.16, 0.0), (L - 0.12, 0.09), (L - 0.06, 0.075), (L, 0.0)]
        for ang in (0, 90):
            before = set(bm.verts)
            outline = [(f, r) for f, r in prof] + [(f, -r) for f, r in reversed(prof[1:-1])]
            side(bm, [(f, r) for f, r in outline], -0.008, 0.008, 0.002)
            xform(bm, _new(bm, before), Matrix.Rotation(math.radians(ang), 4, "Y"))

    def fletching(bm):
        for k in range(3):
            a = math.radians(90 + 120 * k)
            before = set(bm.verts)
            outline = [(0.12, 0.024), (0.14, 0.07), (0.30, 0.085), (0.46, 0.05), (0.5, 0.024)]
            side(bm, outline, -0.004, 0.004)
            xform(bm, _new(bm, before), Matrix.Rotation(-(a - math.pi / 2), 4, "Y"))

    def nock(bm):
        lathe(bm, [(-0.0, 0.022), (0.0, 0.03), (0.06, 0.03), (0.08, 0.026)], seg=8)
        box(bm, (0, 0.012, 0), (0.07, 0.03, 0.014))
        for f in (0.1, 0.52, L - 0.26):
            ring_f(bm, f, 0.027, 0.008, seg=8)

    parts = [
        gpart(p + "__Shaft", shaft, "fw_ash", col),
        gpart(p + "__Head", head, "fw_blade", col),
        gpart(p + "__Fletching", fletching, "fw_feather", col, smooth=False),
        gpart(p + "__Nock", nock, "fw_horn", col),
    ]
    return gun(p, col, parts, [("Muzzle", (0.0, L, 0.0))])


# ---------------------------------------------------------------------------
# Hero_RuneStaff: the Arcanist's staff, 5.7 long: a twisted dark-wood shaft with iron bands and leather grips,
# three curled prongs cradling a crystal in a gold ring. The crystal and the runes on the collar are the
# `Glow` part; Muzzle at the crystal; Support for the left hand above the right.
# ---------------------------------------------------------------------------

STAFF_CRYSTAL_F = 3.62
STAFF_SUPPORT = (0.0, 1.0, 0.0)


def build_rune_staff(col):
    p = "Hero_RuneStaff"

    def shaft(bm):
        rings = []
        n = 40
        for i in range(n + 1):
            f = -1.62 + (3.08 + 1.62) * i / n
            r = interp([(-1.62, 0.07), (0.0, 0.08), (2.2, 0.082), (3.08, 0.088)], f, 1)
            ph = f * 0.9
            ring = []
            for k in range(10):
                a = 2 * math.pi * k / 10
                rr = r * (1.0 + 0.07 * math.cos(4 * (a + ph)))
                ring.append(V(rr * math.cos(a), f, rr * math.sin(a)))
            rings.append(ring)
        loft(bm, rings)

    def handle(bm):
        wrapped(bm, -0.36, 0.36, 0.092, pitch=0.11, depth=0.012, seg=10, rows=4)
        wrapped(bm, 0.78, 1.22, 0.094, pitch=0.11, depth=0.012, seg=10, rows=4)

    def bands(bm):
        for f in (-1.25, 0.47, 1.36, 2.3):
            ring_f(bm, f, 0.088, 0.03)
        lathe(bm, [(-1.62, 0.08), (-1.66, 0.095), (-1.78, 0.085), (-1.84, 0.05), (-1.95, 0.0)], seg=10)   # ferrule
        lathe(bm, [(2.92, 0.09), (2.98, 0.13), (3.12, 0.13), (3.16, 0.1)], seg=10)                       # collar

    def prongs(bm):
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2
            ca, sa = math.cos(a), math.sin(a)
            ctrl = [(0.09, 3.10), (0.19, 3.28), (0.25, 3.52), (0.21, 3.8), (0.12, 3.95), (0.05, 3.98)]
            pts = [V(r * ca, f, r * sa) for r, f in ctrl]
            sweep_b(bm, spline(pts, n=3), lambda t: 0.05 * (1 - 0.55 * t), seg=6, tip=True)

    def fittings(bm):
        # the gold ring round the crystal, bound to the prongs
        torus(bm, (0, STAFF_CRYSTAL_F - 0.04, 0), 0.235, 0.022, seg=18, rseg=5, axis="Y")
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2
            sphere(bm, (0.235 * math.cos(a), STAFF_CRYSTAL_F - 0.04, 0.235 * math.sin(a)), 0.04, (1, 1, 1), 1)
        lathe(bm, [(3.14, 0.1), (3.17, 0.12), (3.21, 0.1)], seg=10)

    def glow(bm):
        # crystal: an elongated hexagonal bipyramid
        rings = [oct_ring(STAFF_CRYSTAL_F - 0.16, 0.105, n=6, phase=0.0), oct_ring(STAFF_CRYSTAL_F + 0.1, 0.105, n=6, phase=0.0)]
        loft(bm, rings, tip0=V(0, STAFF_CRYSTAL_F - 0.4, 0), tip1=V(0, STAFF_CRYSTAL_F + 0.36, 0))
        # runes round the collar
        for k in range(6):
            a = 2 * math.pi * k / 6
            nrm = V(math.cos(a), 0, math.sin(a))
            c = V(0.131 * math.cos(a), 3.05, 0.131 * math.sin(a))
            tangent = V(-math.sin(a), 0, math.cos(a))
            rune(bm, k * 5 + 1, c, tangent, V(0, 1, 0), nrm, 0.085, width=0.014, depth=0.006)

    parts = [
        gpart(p + "__Shaft", shaft, "fw_wood_dark", col),
        gpart(p + "__Handle", handle, "fw_leather", col),
        gpart(p + "__Bands", bands, "fw_iron", col),
        gpart(p + "__Prongs", prongs, "fw_wood_dark", col),
        gpart(p + "__Fittings", fittings, "fw_gold", col),
        gpart(p + "__Glow", glow, "fw_crystal", col, smooth=False),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0.0, STAFF_CRYSTAL_F, 0.0)),
        ("Support", STAFF_SUPPORT),
    ])


# ---------------------------------------------------------------------------
# Hero_HandCrossbow: the Cleric's pistol crossbow, 1.65 long with a 1.5-stud steel prod. Cocked and loaded:
# `String` is drawn back to the nut and `Bolt` lies in the groove. Gold fittings; Muzzle at the bolt's tip,
# Sight at the rear notch, Support under the fore-stock.
# ---------------------------------------------------------------------------

XB_TOP = 0.42              # top of the tiller (the groove the bolt lies in)
XB_SIGHT_U = 0.585
XB_NUT_F = 0.20
XB_PROD_F = 1.05
XB_SUPPORT = (0.0, 0.66, 0.10)


def xb_prod_points():
    return [(0.0, XB_PROD_F + 0.02), (0.25, XB_PROD_F), (0.48, XB_PROD_F - 0.06), (0.66, XB_PROD_F - 0.16),
            (0.74, XB_PROD_F - 0.22)]


def build_hand_crossbow(col):
    p = "Hero_HandCrossbow"
    grip_rot = rx(-24)

    def stock(bm):
        # tiller: groove on top, rounded fore-end
        side(bm, [(-0.30, 0.22), (-0.30, XB_TOP - 0.02), (-0.27, XB_TOP), (1.12, XB_TOP), (1.18, XB_TOP - 0.05),
                  (1.18, 0.27), (1.10, 0.22), (0.62, 0.17), (0.36, 0.18), (0.20, 0.22)], -0.075, 0.075, 0.03, seg=2)
        # pistol grip, raked back
        g = [(-0.12, -0.30), (0.08, -0.30), (0.10, -0.22), (0.085, -0.10), (0.10, 0.02), (0.11, 0.24), (-0.14, 0.24),
             (-0.15, 0.0), (-0.14, -0.2)]
        side(bm, g, -0.07, 0.07, 0.03, seg=2, rot=grip_rot)
        side(bm, [(-0.34, 0.22), (-0.34, XB_TOP - 0.05), (-0.26, XB_TOP - 0.02), (-0.16, 0.18), (-0.26, 0.14)],
             -0.07, 0.07, 0.025)                                          # heel

    def prod(bm):
        for sg in (-1, 1):
            pts = spline([V(sg * s, f, XB_TOP - 0.02) for s, f in xb_prod_points()], n=3)
            fr = frames(pts, up=(0, 0, 1))
            rings = []
            n = len(pts)
            for i, q in enumerate(pts):
                t = i / (n - 1)
                T, N, B = fr[i]
                h, th = 0.085 - 0.035 * t, 0.05 - 0.02 * t
                rings.append([q + N * (math.cos(a) * h) + B * (math.sin(a) * th) for a in
                              [2 * math.pi * k / 8 for k in range(8)]])
            loft(bm, rings)
        box(bm, (0, XB_PROD_F + 0.01, XB_TOP - 0.02), (0.17, 0.09, 0.13), 0.03)    # the prod's seat in the tiller
        for sg in (-1, 1):                                                  # lashings either side of the seat
            box(bm, (sg * 0.1, XB_PROD_F + 0.01, XB_TOP - 0.02), (0.03, 0.1, 0.15), 0.012)

    def string(bm):
        tip = xb_prod_points()[-1]
        for sg in (-1, 1):
            cyl(bm, (sg * (tip[0] - 0.02), tip[1] + 0.0, XB_TOP - 0.02), (sg * 0.035, XB_NUT_F + 0.02, XB_TOP + 0.02),
                0.012, 5)
        cyl(bm, (-0.04, XB_NUT_F + 0.02, XB_TOP + 0.02), (0.04, XB_NUT_F + 0.02, XB_TOP + 0.02), 0.014, 5)

    def bolt(bm):
        tube(bm, XB_NUT_F + 0.03, 1.2, 0.02, u=XB_TOP + 0.03, seg=6)
        lathe(bm, [(1.18, 0.026), (1.2, 0.034), (1.27, 0.022), (1.33, 0.0)], seg=6, center=(0, 0, XB_TOP + 0.03))
        for k in (0, 1):
            before = set(bm.verts)
            side(bm, [(XB_NUT_F + 0.06, 0.0), (XB_NUT_F + 0.10, 0.045), (XB_NUT_F + 0.26, 0.04), (XB_NUT_F + 0.3, 0.0)],
                 -0.003, 0.003)
            xform(bm, _new(bm, before), Matrix.Translation(V(0, 0, XB_TOP + 0.03)) @ Matrix.Rotation(math.radians(45 + 90 * k), 4, "Y"))

    def fittings(bm):
        # nut, trigger guard and trigger, sight bases, end caps
        cyl(bm, (-0.06, XB_NUT_F, XB_TOP - 0.01), (0.06, XB_NUT_F, XB_TOP - 0.01), 0.04, 10)
        from props_grounded import band
        band(bm, [(0.06, 0.15), (0.05, 0.06), (0.09, 0.02), (0.24, 0.02), (0.29, 0.07), (0.3, 0.18)], 0.03,
             -0.024, 0.024, 0.005)
        band(bm, [(0.17, 0.2), (0.165, 0.13), (0.15, 0.08)], 0.024, -0.012, 0.012)
        for f in (-0.31, 1.17):
            box(bm, (0, f, (XB_TOP + 0.22) / 2), (0.16, 0.03, XB_TOP - 0.2), 0.012)
        for sg in (-1, 1):                                                 # side plates with a sun motif
            cyl(bm, (sg * 0.076, 0.45, 0.31), (sg * 0.09, 0.45, 0.31), 0.06, 12)
        cyl(bm, (0, 0.95, XB_TOP - 0.1), (0, 1.12, XB_TOP - 0.1), 0.03, 8)        # stirrup bar below the prod

    def sights(bm):
        box(bm, (0, -0.02, XB_TOP + 0.04), (0.11, 0.06, 0.07), 0.012)
        for sg in (-1, 1):
            box(bm, (sg * 0.03, -0.02, (XB_TOP + 0.07 + XB_SIGHT_U) / 2), (0.035, 0.04, XB_SIGHT_U - XB_TOP - 0.06), 0.006)
        box(bm, (0, XB_PROD_F + 0.02, XB_TOP + 0.08), (0.06, 0.07, 0.07), 0.01)
        box(bm, (0, XB_PROD_F + 0.02, (XB_TOP + 0.1 + XB_SIGHT_U) / 2), (0.018, 0.025, XB_SIGHT_U - XB_TOP - 0.1), 0.004)

    parts = [
        gpart(p + "__Stock", stock, "fw_walnut", col),
        gpart(p + "__Prod", prod, "fw_steel_dark", col),
        gpart(p + "__String", string, "fw_string", col, center=True),
        gpart(p + "__Bolt", bolt, "fw_ash", col, center=True),
        gpart(p + "__Fittings", fittings, "fw_gold", col),
        gpart(p + "__Sights", sights, "fw_iron", col),
    ]
    return gun(p, col, parts, [
        ("Muzzle", (0.0, 1.33, XB_TOP + 0.03)),
        ("Sight", (0.0, -0.02, XB_SIGHT_U)),
        ("Support", XB_SUPPORT),
    ])


# ---------------------------------------------------------------------------
# Hero_Flintlock: the Gunslinger's pistol, 1.6 long: a browned barrel (octagonal breech, flared muzzle) in a
# walnut stock with a bird's-head grip, brass furniture, a ramrod, the lock on the right with its `Hammer`
# (the cock and its flint). Muzzle at the bore, Sight at the rear notch on the tang, Support wrapping the grip,
# Eject at the priming pan (the flash).
# ---------------------------------------------------------------------------

FL_SHIFT = Vector((0.0, 0.08, 0.05))   # design space -> weapon frame (puts the hand's centre on the grip at the origin)
FL_B = 0.29                             # bore height in design space (0.34 in the weapon frame)
FL_SIGHT_D = 0.39                       # sight line height in design space
FL_MUZZLE_D = 1.22                      # muzzle in design space


def build_flintlock(col):
    p = "Hero_Flintlock"
    b = FL_B

    def shifted(build):
        def run(bm):
            before = set(bm.verts)
            build(bm)
            xform(bm, _new(bm, before), Matrix.Translation(FL_SHIFT))
        return run

    def stock(bm):
        prof = [(1.02, b - 0.005), (0.18, b - 0.005), (0.06, b + 0.012), (-0.02, b - 0.01), (-0.07, b - 0.07),
                (-0.13, b - 0.17), (-0.18, b - 0.28), (-0.22, b - 0.40), (-0.26, b - 0.50), (-0.27, b - 0.58),
                (-0.22, b - 0.635), (-0.11, b - 0.645), (-0.03, b - 0.61), (0.02, b - 0.52), (0.07, b - 0.40),
                (0.13, b - 0.27), (0.20, b - 0.17), (0.33, b - 0.11), (1.0, b - 0.085), (1.03, b - 0.06)]
        side(bm, prof, -0.066, 0.066, 0.03, seg=2)

    def barrel(bm):
        loft(bm, [oct_ring(0.12, 0.062, u=b), oct_ring(0.50, 0.056, u=b)])
        lathe(bm, [(0.5, 0.05), (0.52, 0.06), (0.55, 0.052), (1.10, 0.044), (1.14, 0.05), (FL_MUZZLE_D - 0.005, 0.062)],
              seg=14, center=(0, 0, b))
        pipe_y(bm, FL_MUZZLE_D - 0.01, FL_MUZZLE_D, 0.062, 0.026, u=b, seg=14)
        box(bm, (0, 0.03, b), (0.06, 0.2, 0.06), 0.015)                      # breech plug
        box(bm, (0, -0.05, b + 0.02), (0.05, 0.12, 0.03), 0.012)             # tang

    def lock(bm):
        side(bm, [(-0.04, b - 0.11), (-0.06, b - 0.08), (-0.04, b - 0.04), (0.06, b - 0.02), (0.34, b - 0.02),
                  (0.38, b - 0.06), (0.34, b - 0.10), (0.06, b - 0.115)], 0.064, 0.078, 0.006)    # lock plate
        box(bm, (0.095, 0.25, b + 0.005), (0.05, 0.09, 0.035), 0.01)                               # pan
        side(bm, [(0.21, b + 0.02), (0.22, b + 0.13), (0.25, b + 0.15), (0.28, b + 0.14), (0.27, b + 0.03)],
             0.075, 0.115, 0.006)                                                                  # frizzen
        cyl(bm, (0.08, 0.31, b - 0.03), (0.1, 0.36, b - 0.07), 0.012, 6)                           # frizzen spring

    def hammer(bm):
        pts = [V(0.095, 0.02, b - 0.06), V(0.095, -0.02, b + 0.02), V(0.095, 0.02, b + 0.1), V(0.095, 0.1, b + 0.14)]
        sweep_b(bm, spline(pts, n=3), lambda t: 0.028 - 0.006 * t, seg=6, flat=0.55, up=(1, 0, 0))
        box(bm, (0.095, 0.115, b + 0.135), (0.04, 0.06, 0.07), 0.01)        # jaws
        box(bm, (0.095, 0.155, b + 0.13), (0.035, 0.05, 0.03), 0.006)       # the flint
        cyl(bm, (0.078, 0.02, b - 0.06), (0.11, 0.02, b - 0.06), 0.03, 8)  # tumbler screw

    def furniture(bm):
        sphere(bm, (0, -0.19, b - 0.63), 0.085, (0.95, 1.3, 0.5), 2)                                # butt cap
        from props_grounded import band
        band(bm, [(0.13, b - 0.25), (0.15, b - 0.31), (0.2, b - 0.34), (0.3, b - 0.32), (0.35, b - 0.24),
                  (0.37, b - 0.13)], 0.026, -0.022, 0.022, 0.005)                                  # trigger guard
        band(bm, [(0.235, b - 0.11), (0.23, b - 0.18), (0.215, b - 0.25)], 0.022, -0.011, 0.011)  # trigger
        for f in (0.62, 0.92):                                                                      # ramrod pipes
            tube(bm, f - 0.04, f + 0.04, 0.03, u=b - 0.115, seg=8)
        lathe(bm, [(1.0, 0.05), (1.04, 0.06), (1.05, 0.05)], seg=10, center=(0, 0, b - 0.03), squash=(1.2, 1.0))
        side(bm, [(-0.02, b - 0.10), (0.04, b - 0.05), (0.3, b - 0.05), (0.36, b - 0.09), (0.3, b - 0.12),
                  (0.04, b - 0.12)], -0.074, -0.064, 0.004)                                        # side plate (left)
        box(bm, (0, 1.06, b + 0.07), (0.05, 0.05, 0.035), 0.008)                                    # front sight base
        lathe(bm, [(FL_MUZZLE_D - 0.16, 0.026), (FL_MUZZLE_D - 0.12, 0.03)], seg=8, center=(0, 0, b - 0.115))  # rod tip
        for f in (0.5, 1.1):
            ring_f(bm, f, 0.05, 0.014, u=b, seg=12)                                                 # barrel bands

    def ramrod(bm):
        tube(bm, 0.3, FL_MUZZLE_D - 0.14, 0.02, u=b - 0.115, seg=8)

    def sights(bm):
        h = FL_SIGHT_D - (b + 0.05)
        box(bm, (0, -0.02, b + 0.05 + h / 2 - 0.012), (0.07, 0.035, h - 0.024), 0.006)
        for sg in (-1, 1):
            box(bm, (sg * 0.024, -0.02, FL_SIGHT_D - 0.015), (0.022, 0.035, 0.03), 0.004)
        hf = FL_SIGHT_D - (b + 0.085)
        box(bm, (0, 1.06, b + 0.085 + hf / 2), (0.012, 0.03, hf), 0.003)

    parts = [
        gpart(p + "__Stock", shifted(stock), "fw_walnut", col),
        gpart(p + "__Barrel", shifted(barrel), "fw_blued", col),
        gpart(p + "__Lock", shifted(lock), "fw_steel_dark", col),
        gpart(p + "__Hammer", shifted(hammer), "fw_steel_dark", col, center=True),
        gpart(p + "__Furniture", shifted(furniture), "fw_brass", col),
        gpart(p + "__Ramrod", shifted(ramrod), "fw_wood_dark", col),
        gpart(p + "__Sights", shifted(sights), "fw_iron", col),
    ]
    sh = FL_SHIFT
    return gun(p, col, parts, [
        ("Muzzle", (0.0, FL_MUZZLE_D + sh.y, b + sh.z)),
        ("Sight", (0.0, -0.02 + sh.y, FL_SIGHT_D + sh.z)),
        ("Support", (-0.13, -0.02, -0.06)),
        ("Eject", (0.1, 0.25 + sh.y, b + 0.03 + sh.z)),
    ])


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------

HERO_WEAPON_BUILDERS = {
    "Hero_BusterSword": build_buster_sword,
    "Hero_Longbow": build_longbow,
    "Hero_Arrow": build_arrow,
    "Hero_RuneStaff": build_rune_staff,
    "Hero_ArmingSword": build_arming_sword,
    "Hero_KiteShield": build_kite_shield,
    "Hero_Mace": build_mace,
    "Hero_HandCrossbow": build_hand_crossbow,
    "Hero_Flintlock": build_flintlock,
    "Hero_HuntingKnife": build_hunting_knife,
}
HERO_WEAPON_PARTS = {
    "Hero_BusterSword": ["Blade", "Edge", "Fuller", "Guard", "Handle", "Pommel", "Inlay"],
    "Hero_Longbow": ["Riser", "Limbs", "Nocks", "Handle", "Bands", "Wraps", "String"],
    "Hero_Arrow": ["Shaft", "Head", "Fletching", "Nock"],
    "Hero_RuneStaff": ["Shaft", "Handle", "Bands", "Prongs", "Fittings", "Glow"],
    "Hero_ArmingSword": ["Blade", "Edge", "Fuller", "Guard", "Handle", "Wire", "Pommel"],
    "Hero_KiteShield": ["Face", "Rim", "Emblem", "Straps"],
    "Hero_Mace": ["Shaft", "Handle", "Head", "Fittings"],
    "Hero_HandCrossbow": ["Stock", "Prod", "String", "Bolt", "Fittings", "Sights"],
    "Hero_Flintlock": ["Stock", "Barrel", "Lock", "Hammer", "Furniture", "Ramrod", "Sights"],
    "Hero_HuntingKnife": ["Blade", "Edge", "Fuller", "Guard", "Handle", "Pommel"],
}

props.BUILDERS.update(HERO_WEAPON_BUILDERS)
props.PROP_PARTS.update(HERO_WEAPON_PARTS)
props.HAS_MARKERS.update(HERO_WEAPON_BUILDERS)
props.MARKER_NAMES = set(props.MARKER_NAMES) | {"Grip", "Fwd", "Up", "Muzzle", "Sight", "Support", "Eject"}
