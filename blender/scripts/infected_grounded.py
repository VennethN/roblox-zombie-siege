"""The infected accessory sets of docs/ASSETS.md (Inf_<Kind>, Boss_<Kind>), registered into props.BUILDERS.

Built like the class kits (kits_grounded.py): modelled round the blocky R15 rest pose (feet at the origin,
facing Blender +Y = Roblox -Z), every piece named after the R15 part it sits on (`UpperTorso_Sac`,
`RightHand_Claw`, ...) plus `Glow_<Part>` for the glowing weak points, and Grip/Fwd/Up markers at the feet.
AssetLoader.mountKit places each piece relative to its body part and stretches it with the part, so a piece
must start with an R15 part name (hands included) and a glow piece must be named exactly `Glow_<Part>`
(one per body part). InfectedService recolours `Glow` pieces with the kind's Glow or Eyes colour; the
finishes below use the same colours so ModelStyles agrees.

The game scales the rig (Enemies.luau `Scale`: Brute 1.5, Stalker 1.3, bosses 2.8); the pieces are modelled
at scale 1. Coordinates below are Roblox (x right, y up, z back; the face looks along -z) like
common.PART_BOXES. Shapes are organic (lumpy ellipsoids, swept sinew tubes, curved plates) with
deterministic noise, so two builds give the same FBX files.
"""

import math
import random

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import common as C
import props
from props_grounded import add_finish, gpart, markers

# ---------------------------------------------------------------------------
# Finishes (sRGB). Glow colours are the game's (Enemies.<Kind>.Glow, else .Eyes).
# ---------------------------------------------------------------------------

for _name, _key, _rgb, _rough in (
    # Bloater: pale stretched sac, swollen flesh
    ("bl_sac", "organic", (0.66, 0.62, 0.44), 0.45), ("bl_flesh", "organic", (0.56, 0.55, 0.36), 0.7),
    ("bl_glow", "glow", (210 / 255, 255 / 255, 120 / 255), 0.4),
    # Howler: bony jaw, bruise-purple throat sac and ear frills
    ("hw_jaw", "organic", (0.60, 0.55, 0.53), 0.6), ("hw_sac", "organic", (0.43, 0.29, 0.41), 0.5),
    ("hw_maw", "organic", (0.17, 0.11, 0.15), 0.8), ("hw_glow", "glow", (255 / 255, 120 / 255, 120 / 255), 0.4),
    ("hw_skull", "organic", (0.47, 0.40, 0.46), 0.7),
    # Spitter: yellow-green gas sacs, dry cracked lips
    ("sp_sac", "organic", (0.64, 0.66, 0.36), 0.45), ("sp_lips", "organic", (0.40, 0.31, 0.35), 0.85),
    ("sp_glow", "glow", (190 / 255, 255 / 255, 90 / 255), 0.4),
    # Binder: purple-grey sinew, bony ridge
    ("bd_sinew", "organic", (0.42, 0.33, 0.41), 0.6), ("bd_ridge", "organic", (0.52, 0.49, 0.50), 0.7),
    ("bd_hump", "organic", (0.36, 0.32, 0.38), 0.75), ("bd_glow", "glow", (200 / 255, 140 / 255, 255 / 255), 0.4),
    # Ripper: dull yellowed bone
    ("rp_bone", "organic", (0.70, 0.66, 0.54), 0.55),
    # Brute: callus and bone plates
    ("br_plate", "organic", (0.46, 0.44, 0.40), 0.75), ("br_callus", "organic", (0.58, 0.55, 0.42), 0.8),
    ("br_mass", "organic", (0.40, 0.41, 0.37), 0.8),
    # Leech: translucent tendrils from a fleshy pad
    ("lc_tendril", "glass", (0.68, 0.80, 0.80), 0.25), ("lc_pad", "organic", (0.56, 0.60, 0.60), 0.6),
    ("lc_glow", "glow", (120 / 255, 255 / 255, 230 / 255), 0.4),
    # Stalker: dark tattered shroud, pale long fingers
    ("st_shroud", "cloth", (0.16, 0.155, 0.17), 0.95), ("st_finger", "organic", (0.44, 0.42, 0.47), 0.6),
    # Matriarch: drowned flesh, barnacles, kelp, rusted chain
    ("mt_bloat", "organic", (0.42, 0.48, 0.48), 0.55), ("mt_barnacle", "organic", (0.70, 0.69, 0.63), 0.9),
    ("mt_kelp", "organic", (0.26, 0.28, 0.15), 0.6), ("mt_rust", "steel", (0.40, 0.23, 0.13), 0.85, ),
    ("mt_glow", "glow", (150 / 255, 255 / 255, 190 / 255), 0.4),
    # Warden: frozen plates, ice crust, heat cores
    ("wd_plate", "organic", (0.33, 0.37, 0.42), 0.6), ("wd_ice", "glass", (0.80, 0.92, 0.97), 0.1),
    ("wd_glow", "glow", (255 / 255, 150 / 255, 70 / 255), 0.4),
    # Bloom: fungal shelves, roots, a flowering crown of spore pods
    ("bm_shelf", "organic", (0.56, 0.46, 0.30), 0.8), ("bm_root", "organic", (0.30, 0.25, 0.20), 0.85),
    ("bm_petal", "organic", (0.50, 0.36, 0.45), 0.6), ("bm_stalk", "organic", (0.50, 0.55, 0.32), 0.6),
    ("bm_glow", "glow", (220 / 255, 255 / 255, 120 / 255), 0.4),
):
    add_finish(_name, _key, _rgb, _rough)

GEAR_PARTS = tuple(C.PARTS)          # every R15 part, hands and feet included
ORGANIC_ANGLE = 70                   # smooth-shading angle for organic shapes (degrees)


# ---------------------------------------------------------------------------
# Maths and noise
# ---------------------------------------------------------------------------

def rb(c):
    """Roblox (x, y, z) -> Blender (x, -z, y)."""
    return Vector((c[0], -c[2], c[1]))


def sph(lat, lon):
    """Unit direction (Roblox) from latitude (deg, +90 = up) and longitude (deg: 0 = +x right,
    90 = -z front, 180 = -x left, 270 = +z back)."""
    la, lo = math.radians(lat), math.radians(lon)
    return Vector((math.cos(la) * math.cos(lo), math.sin(la), -math.cos(la) * math.sin(lo)))


class Lumps:
    """Smooth deterministic noise: a sum of plane waves in seeded random directions, about -1..1."""

    def __init__(self, seed, freq=2.0, n=7):
        r = random.Random(seed)
        self.waves = []
        total = 0.0
        for k in range(n):
            z = r.uniform(-1.0, 1.0)
            a = r.uniform(0.0, 2.0 * math.pi)
            s = math.sqrt(1.0 - z * z)
            d = Vector((s * math.cos(a), s * math.sin(a), z))
            amp = 1.0 / (1.0 + 0.45 * k)
            self.waves.append((d * (freq * r.uniform(0.75, 1.7)), r.uniform(0.0, 2.0 * math.pi), amp))
            total += amp
        self.norm = 1.0 / (0.55 * total)

    def __call__(self, p):
        p = Vector(p)
        v = sum(a * math.sin(w.dot(p) + ph) for w, ph, a in self.waves) * self.norm
        return max(-1.0, min(1.0, v))


def spline(ctrl, n=6):
    """Catmull-Rom curve through the control points, n samples per segment."""
    P = [Vector(p) for p in ctrl]
    P = [P[0] + (P[0] - P[1])] + P + [P[-1] + (P[-1] - P[-2])]
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-2].copy())
    return out


# ---------------------------------------------------------------------------
# Shapes (Roblox coordinates in, Blender vertices out)
# ---------------------------------------------------------------------------

class Blob:
    """A (lumpy) ellipsoid: centre c, radii along its local x, y, z, local frame `rot` (3x3, Roblox axes).
    shape(d) multiplies the radius for a local unit direction d. at(d) is the surface point, so details
    (veins, barnacles) can sit on it."""

    def __init__(self, c, radii, rot=None, lump=0.0, seed=0, freq=1.8, shape=None, power=2.0):
        self.c = Vector(c)
        self.radii = Vector(radii)
        self.rot = rot.copy() if rot is not None else Matrix.Identity(3)
        self.noise = Lumps(seed, freq) if lump else None
        self.lump = lump
        self.shape = shape
        self.power = power

    def k(self, d):
        k = 1.0
        if self.power != 2.0:                     # superellipsoid: squarer, covers a blocky head's corners
            k *= (abs(d.x) ** self.power + abs(d.y) ** self.power + abs(d.z) ** self.power) ** (-1.0 / self.power)
        if self.shape is not None:
            k *= self.shape(d)
        if self.noise is not None:
            k *= 1.0 + self.lump * self.noise(d)
        return k

    def at(self, d, out=0.0):
        d = Vector(d).normalized()
        local = Vector((d.x * self.radii.x, d.y * self.radii.y, d.z * self.radii.z)) * self.k(d)
        p = self.c + self.rot @ local
        if out:
            p = p + self.normal(d) * out
        return p

    def normal(self, d):
        d = Vector(d).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a)
        e = 0.015
        p0 = self.at(d)
        n = (self.at(d + a * e) - p0).cross(self.at(d + b * e) - p0).normalized()
        if n.dot(self.rot @ d) < 0:
            n = -n
        return n

    def build(self, bm, seg=12, rings=8):
        top = bm.verts.new(rb(self.at(Vector((0, 1, 0)))))
        bottom = bm.verts.new(rb(self.at(Vector((0, -1, 0)))))
        rows = []
        for i in range(1, rings):
            phi = math.pi * i / rings
            row = []
            for j in range(seg):
                th = 2.0 * math.pi * j / seg
                d = Vector((math.sin(phi) * math.cos(th), math.cos(phi), -math.sin(phi) * math.sin(th)))
                row.append(bm.verts.new(rb(self.at(d))))
            rows.append(row)
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((top, rows[0][k], rows[0][j]))
            bm.faces.new((bottom, rows[-1][j], rows[-1][k]))
        for a, b in zip(rows, rows[1:]):
            for j in range(seg):
                k = (j + 1) % seg
                bm.faces.new((a[j], a[k], b[k], b[j]))
        return self


def blob(bm, c, radii, seg=12, rings=8, **kw):
    return Blob(c, radii, **kw).build(bm, seg, rings)


def frames(pts, up=None):
    """Parallel-transport frames (T, N, B) along a polyline; N starts as close to `up` as possible."""
    n = len(pts)
    T = []
    for i in range(n):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        T.append((b - a).normalized())
    ref = Vector(up) if up is not None else (Vector((0, 1, 0)) if abs(T[0].y) < 0.9 else Vector((1, 0, 0)))
    N = ref - T[0] * ref.dot(T[0])
    if N.length < 1e-6:
        N = T[0].orthogonal()
    N.normalize()
    out = []
    for i in range(n):
        if i > 0:
            N = T[i - 1].rotation_difference(T[i]) @ N
            N = (N - T[i] * N.dot(T[i])).normalized()
        out.append((T[i], N, T[i].cross(N)))
    return out


def sweep(bm, pts, radius, seg=6, flat=1.0, tip=False, cap=True, up=None, twist=0.0):
    """Tube along Roblox points. radius: number, per-point list or function of t (0..1). flat < 1
    flattens the section along the binormal (the section is wide along N, which starts near `up`).
    tip: the last ring closes to a point."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    fr = frames(pts, up)

    def rad(i):
        t = i / (n - 1)
        if callable(radius):
            return radius(t)
        if isinstance(radius, (list, tuple)):
            return radius[i]
        return radius

    rings = []
    for i in range(n):
        if tip and i == n - 1:
            rings.append([bm.verts.new(rb(pts[i]))])
            continue
        _T, N, B = fr[i]
        r = rad(i)
        ring = []
        for j in range(seg):
            a = 2.0 * math.pi * j / seg + twist * i
            ring.append(bm.verts.new(rb(pts[i] + N * (math.cos(a) * r) + B * (math.sin(a) * r * flat))))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        if len(b) == 1:
            for j in range(seg):
                bm.faces.new((a[j], a[(j + 1) % seg], b[0]))
        else:
            for j in range(seg):
                k = (j + 1) % seg
                bm.faces.new((a[j], a[k], b[k], b[j]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
    if not tip:
        bm.faces.new(rings[-1])


def spike(bm, base, tip_pt, r, seg=5, bend=None, n=4, flat=1.0, up=None):
    """Cone from base to tip (optionally bent: `bend` is the mid-point offset)."""
    base, tip_pt = Vector(base), Vector(tip_pt)
    if bend is None:
        pts = [base.lerp(tip_pt, i / (n - 1)) for i in range(n)]
    else:
        mid = base.lerp(tip_pt, 0.5) + Vector(bend)
        pts = spline([base, mid, tip_pt], n=max(2, n // 2))
    sweep(bm, pts, lambda t: r * (1.0 - t) ** 0.9, seg=seg, tip=True, flat=flat, up=up)


def lathe_on(bm, base, axis, prof, seg=6, phase=0.0, squash=(1.0, 1.0), wobble=None):
    """Surface of revolution round `axis` through `base` (Roblox); prof [(t, r)] along the axis. A ring with
    r = 0 is a single vertex; an end ring with r > 0 gets a flat cap. wobble(angle) multiplies r."""
    base = Vector(base)
    a = Vector(axis).normalized()
    ref = Vector((0, 1, 0)) if abs(a.y) < 0.9 else Vector((1, 0, 0))
    u = (ref - a * ref.dot(a)).normalized()
    w = a.cross(u)
    rings = []
    for t, r in prof:
        if r < 1e-6:
            rings.append([bm.verts.new(rb(base + a * t))])
            continue
        ring = []
        for j in range(seg):
            ang = phase + 2.0 * math.pi * j / seg
            rr = r * (wobble(ang) if wobble else 1.0)
            ring.append(bm.verts.new(rb(base + a * t + (u * math.cos(ang) * squash[0] + w * math.sin(ang) * squash[1]) * rr)))
        rings.append(ring)
    for ra, rb_ in zip(rings, rings[1:]):
        if len(ra) == 1 and len(rb_) == 1:
            continue
        if len(ra) == 1:
            for j in range(seg):
                bm.faces.new((ra[0], rb_[(j + 1) % seg], rb_[j]))
        elif len(rb_) == 1:
            for j in range(seg):
                bm.faces.new((ra[j], ra[(j + 1) % seg], rb_[0]))
        else:
            for j in range(seg):
                k = (j + 1) % seg
                bm.faces.new((ra[j], ra[k], rb_[k], rb_[j]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])


def slab(bm, outer_pt, inward, nu, nv, thick, closed=False):
    """A thin closed plate: outer_pt(u, v) is the outer surface (u, v in 0..1), inward(u, v) the unit
    direction it grows into (thick). closed: u wraps round (no side rims)."""
    cols = nu if closed else nu + 1
    outer, inner = [], []
    for i in range(nv + 1):
        ro, ri = [], []
        for j in range(cols):
            u, v = j / nu, i / nv
            p = outer_pt(u, v)
            ro.append(bm.verts.new(rb(p)))
            ri.append(bm.verts.new(rb(p + inward(u, v) * thick)))
        outer.append(ro)
        inner.append(ri)
    spans = [(j, (j + 1) % cols) for j in range(nu)]
    for i in range(nv):
        for j, k in spans:
            bm.faces.new((outer[i][j], outer[i][k], outer[i + 1][k], outer[i + 1][j]))
            bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][k], inner[i][k]))
    for j, k in spans:                                    # bottom and top rims
        bm.faces.new((outer[0][j], inner[0][j], inner[0][k], outer[0][k]))
        bm.faces.new((outer[nv][j], outer[nv][k], inner[nv][k], inner[nv][j]))
    if not closed:                                        # side rims
        for i in range(nv):
            bm.faces.new((outer[i][0], outer[i + 1][0], inner[i + 1][0], inner[i][0]))
            bm.faces.new((outer[i][nu], inner[i][nu], inner[i + 1][nu], outer[i + 1][nu]))


def shell(bm, surf, lat0, lat1, lon0, lon1, thick, nu=8, nv=4, edge=None):
    """Curved plate on a Blob-like surface `surf` (anything with at(d) and normal(d)): the patch between
    latitudes lat0..lat1 and longitudes lon0..lon1 (degrees, see sph), `thick` thick (grown inward).
    edge(u) -> extra latitude (degrees) of the lower edge (ragged rims), u in 0..1 along the longitude."""
    def direction(u, v):
        lat = lat0 + (lat1 - lat0) * v
        if edge is not None and v == 0:
            lat += edge(u)
        return sph(lat, lon0 + (lon1 - lon0) * u)
    slab(bm, lambda u, v: surf.at(direction(u, v)), lambda u, v: -surf.normal(direction(u, v)), nu, nv, thick)


def plan_point(a, b, lon, power=4.0):
    """Point on a superellipse (half sizes a along x, b along z) at longitude lon (0 = +x, 90 = -z front)."""
    c, s = math.cos(math.radians(lon)), math.sin(math.radians(lon))
    return (a * math.copysign(abs(c) ** (2.0 / power), c), -b * math.copysign(abs(s) ** (2.0 / power), s))


def drape(bm, cx, cz, a, b, profile, lon0, lon1, nu, thick=0.05, hem=None, power=4.0):
    """Cloth hanging round a vertical axis through (cx, cz): profile [(scale, y)] from the top down (scale
    multiplies the plan superellipse a x b); hem(u) lowers the last row (ragged strips). lon0..lon1 is the
    covered arc (a full 360 closes it)."""
    closed = abs((lon1 - lon0) - 360.0) < 1e-6
    rows = len(profile) - 1

    def outer(u, v):
        i = int(round(v * rows))
        scale, y = profile[i]
        x, z = plan_point(a * scale, b * scale, lon0 + (lon1 - lon0) * u, power)
        if hem is not None and i == rows:
            y -= hem(u)
        return Vector((cx + x, y, cz + z))

    def inward(u, v):
        p = outer(u, v)
        d = Vector((cx - p.x, 0.0, cz - p.z))
        return d.normalized() if d.length > 1e-6 else Vector((0, -1, 0))

    slab(bm, outer, inward, nu, rows, thick, closed)


def chain_link(bm, c, along, side, length, width, wire, seg=8, rseg=4):
    """One oval chain link centred at c, long axis `along`, its plane spanned by along and side."""
    a = Vector(along).normalized()
    s = Vector(side)
    s = (s - a * s.dot(a)).normalized()
    nrm = a.cross(s)
    rings = []
    for i in range(seg):
        t = 2.0 * math.pi * i / seg
        p = Vector(c) + a * (math.cos(t) * (length / 2 - wire)) + s * (math.sin(t) * (width / 2 - wire))
        tang = (-a * math.sin(t) * (length / 2 - wire) + s * math.cos(t) * (width / 2 - wire)).normalized()
        out = tang.cross(nrm).normalized()
        ring = []
        for k in range(rseg):
            b = 2.0 * math.pi * k / rseg + math.pi / 4
            ring.append(bm.verts.new(rb(p + out * (math.cos(b) * wire) + nrm * (math.sin(b) * wire))))
        rings.append(ring)
    for i in range(seg):
        ra, rb_ = rings[i], rings[(i + 1) % seg]
        for k in range(rseg):
            j = (k + 1) % rseg
            bm.faces.new((ra[k], ra[j], rb_[j], rb_[k]))


def chain(bm, pts, link=0.3, wire=0.045, width=0.2, seg=8, rseg=4, up=None):
    """Chain of alternating links along a polyline (resampled every link * 0.78)."""
    pts = [Vector(p) for p in pts]
    lengths = [0.0]
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    step = link * 0.78
    count = max(1, int(lengths[-1] / step))
    fr = frames(pts, up)
    for i in range(count):
        s = (i + 0.5) * lengths[-1] / count
        k = max(0, min(len(pts) - 2, next((j for j in range(len(lengths) - 1) if lengths[j + 1] >= s), len(pts) - 2)))
        f = (s - lengths[k]) / max(1e-9, lengths[k + 1] - lengths[k])
        c = pts[k].lerp(pts[k + 1], f)
        T = (pts[k + 1] - pts[k]).normalized()
        N = fr[k][1]
        side = N if i % 2 == 0 else T.cross(N)
        chain_link(bm, c, T, side, link, width, wire, seg, rseg)


def barnacle(bm, surf, d, r, h=None, seg=6, out=-0.02):
    """A barnacle (squat cone with a crater) standing on surface `surf` at direction d."""
    h = r * 0.9 if h is None else h
    base = surf.at(d, out)
    nrm = surf.normal(d)
    lathe_on(bm, base, nrm, [(0.0, r), (h * 0.55, r * 0.78), (h, r * 0.45), (h * 0.7, r * 0.3)], seg=seg,
             phase=(d.x * 7.0 + d.y * 3.0) % 1.0)


def ice_crystal(bm, base, direction, length, r, seg=5, phase=0.0):
    """A faceted ice spike: a prism of `seg` sides with a pointed end."""
    d = Vector(direction).normalized()
    lathe_on(bm, Vector(base) - d * 0.05, d, [(0.0, r * 0.8), (0.05, r), (length * 0.62, r * 0.82), (length, 0.0)],
             seg=seg, phase=phase)


def opart(name, build, finish, col, angle=ORGANIC_ANGLE):
    """A gear piece with organic smoothing (a wider sharp-edge angle than the hard-surface parts)."""
    obj = gpart(name, build, finish, col, smooth=False)
    obj.data.shade_smooth()
    obj.data.set_sharp_from_angle(angle=math.radians(angle))
    return obj


def gear(model, col, spec):
    """spec: [(part name, build, finish[, smoothing angle])]. Names start with an R15 part (or Glow_<Part>)."""
    objs = []
    for item in spec:
        name, build, finish = item[:3]
        angle = item[3] if len(item) > 3 else ORGANIC_ANGLE
        base = name[5:] if name.startswith("Glow_") else name.split("_")[0]
        assert base in GEAR_PARTS, name
        assert not name.startswith("Glow_") or name[5:] in GEAR_PARTS, name
        objs.append(opart("%s__%s" % (model, name), build, finish, col, angle))
    return objs + markers(model, col)


# ---------------------------------------------------------------------------
# Inf_Bloater: a huge swollen belly sac with glowing acid veins
# ---------------------------------------------------------------------------

def bloater_sac():
    def shape(d):
        k = 1.0 + 0.16 * max(0.0, -d.y) ** 1.2          # sags: fuller below
        k *= 1.0 + 0.08 * max(0.0, -d.z)                # pushes forward
        k *= 1.0 - 0.035 * max(0.0, math.sin(d.y * 9.0 + 0.6)) ** 6   # stretched folds across it
        return k
    return Blob((0, 2.62, -0.86), (1.16, 1.12, 1.08), lump=0.045, seed=11, freq=2.2, shape=shape)


def build_bloater(col):
    sac = bloater_sac()
    low = Blob((0, 1.78, -0.98), (0.84, 0.52, 0.7), lump=0.06, seed=12)

    def upper_sac(bm):
        sac.build(bm, seg=22, rings=15)
        blob(bm, (0, 3.5, -0.4), (1.0, 0.62, 0.5), seg=14, rings=9, lump=0.05, seed=14)      # swollen chest
        blob(bm, (0, 3.05, 0.4), (1.0, 0.95, 0.44), seg=14, rings=9, lump=0.05, seed=15)     # fat back

    def lower_sac(bm):
        low.build(bm, seg=14, rings=9)

    # Veins: (lat, lon) control points on the sac, running down from the chest; branches leave them.
    veins = [
        [(48, 76), (30, 68), (10, 62), (-10, 56), (-28, 52), (-46, 58)],
        [(50, 106), (32, 114), (14, 108), (-6, 118), (-24, 126), (-44, 120)],
        [(38, 90), (20, 94), (0, 88), (-20, 92), (-40, 86), (-58, 92)],
        [(26, 44), (8, 36), (-12, 32), (-30, 28)],
        [(24, 138), (6, 146), (-14, 150), (-32, 154)],
    ]
    branches = [
        [(10, 62), (0, 72), (-12, 78)], [(14, 108), (4, 100), (-8, 102)], [(-20, 92), (-30, 102), (-42, 104)],
        [(-10, 56), (-22, 64), (-34, 70)], [(0, 88), (-10, 82)], [(-24, 126), (-36, 134), (-48, 138)],
        [(8, 36), (-4, 46), (-16, 48)], [(6, 146), (-6, 136)],
    ]

    def vein_pts(ctrl, out=0.022):
        lat_lon = spline([Vector((a, b, 0)) for a, b in ctrl], n=3)
        return [sac.at(sph(p.x, p.y), out) for p in lat_lon]

    def veins_build(bm):
        for v in veins:
            sweep(bm, vein_pts(v), lambda t: 0.05 * (1.0 - 0.4 * t), seg=5)
        for b in branches:
            sweep(bm, vein_pts(b), lambda t: 0.036 * (1.0 - 0.6 * t), seg=4, tip=True)
        for lat, lon, r in ((20, 94, 0.13), (-10, 56, 0.11), (-24, 126, 0.12), (-40, 86, 0.14), (30, 68, 0.1),
                            (-30, 28, 0.09)):
            d = sph(lat, lon)
            blob(bm, sac.at(d, 0.02), (r, r, r * 0.7), seg=8, rings=5, rot=normal_frame(sac.normal(d)))

    def lower_veins(bm):
        for ctrl in ([(30, 70), (0, 64), (-30, 72)], [(30, 110), (2, 118), (-28, 110)]):
            pts = [low.at(sph(p.x, p.y), 0.02) for p in spline([Vector((a, b, 0)) for a, b in ctrl], n=3)]
            sweep(bm, pts, lambda t: 0.042 * (1.0 - 0.5 * t), seg=4, tip=True)

    def neck(bm):
        n = 16
        pts = [Vector((0.74 * math.cos(2 * math.pi * i / n), 4.06, 0.64 * math.sin(2 * math.pi * i / n) + 0.02))
               for i in range(n + 1)]
        noise = Lumps(21, 3.0)
        sweep(bm, pts, lambda t: 0.3 * (1.0 + 0.16 * noise(Vector((t * 6.0, 0, 0)))), seg=8)

    def upper_swell(s):
        return lambda bm: blob(bm, (1.52 * s, 3.4, -0.03), (0.7, 0.74, 0.68), seg=12, rings=9, lump=0.06,
                               seed=30 + s, power=4.0)

    def lower_swell(s):
        return lambda bm: blob(bm, (1.52 * s, 2.44, -0.03), (0.7, 0.54, 0.68), seg=12, rings=7, lump=0.06,
                               seed=40 + s, power=4.0)

    spec = [
        ("UpperTorso_Sac", upper_sac, "bl_sac"),
        ("LowerTorso_Sac", lower_sac, "bl_sac"),
        ("Glow_UpperTorso", veins_build, "bl_glow"),
        ("Glow_LowerTorso", lower_veins, "bl_glow"),
        ("UpperTorso_Neck", neck, "bl_flesh"),
        ("RightUpperArm_Swell", upper_swell(1), "bl_flesh"),
        ("LeftUpperArm_Swell", upper_swell(-1), "bl_flesh"),
        ("RightLowerArm_Swell", lower_swell(1), "bl_flesh"),
        ("LeftLowerArm_Swell", lower_swell(-1), "bl_flesh"),
    ]
    return gear("Inf_Bloater", col, spec)


def normal_frame(n):
    """3x3 rotation whose local y axis is n (for blobs that sit flat on a surface)."""
    n = Vector(n).normalized()
    t = n.orthogonal().normalized()
    b = t.cross(n)
    return Matrix((t, n, b)).transposed()


# ---------------------------------------------------------------------------
# Inf_Howler: a long hanging jaw, a resonating throat sac, membrane ear frills
# ---------------------------------------------------------------------------

def build_howler(col):
    sac = Blob((0, 2.98, -0.66), (0.8, 0.66, 0.56), lump=0.04, seed=52,
               shape=lambda d: 1.0 + 0.04 * math.sin(math.atan2(d.z, d.x) * 9.0))
    jaw_curve = spline([(-0.62, 4.32, -0.16), (-0.6, 3.94, -0.52), (-0.48, 3.5, -0.86), (0.0, 3.24, -1.08),
                        (0.48, 3.5, -0.86), (0.6, 3.94, -0.52), (0.62, 4.32, -0.16)], n=3)

    def jaw(bm):
        # The lower jaw dropped far below the face: a U of bone from the hinges at the cheeks to the chin.
        sweep(bm, jaw_curve, lambda t: 0.11 + 0.07 * math.sin(math.pi * t), seg=7, flat=0.75, up=(0, 1, 0))
        blob(bm, (0, 3.24, -1.08), (0.32, 0.18, 0.18), seg=10, rings=6, lump=0.05, seed=53)        # chin
        for i in range(9):                                              # lower teeth along the U, pointing up
            a = (i - 4) / 4.0
            p = jaw_curve[int(round((0.5 + a * 0.36) * (len(jaw_curve) - 1)))]
            spike(bm, p + Vector((0, 0.08, 0.04)), p + Vector((0.0, 0.3 - 0.06 * abs(a), 0.1)), 0.045, seg=4, n=2)
        for i in range(7):                                              # upper teeth under the face, pointing down
            x = (i - 3) * 0.13
            base = Vector((x, 4.08, -0.6 - 0.02 * abs(i - 3)))
            spike(bm, base, base + Vector((0, -0.22 + 0.03 * abs(i - 3), -0.03)), 0.045, seg=4, n=2)

    def maw(bm):
        # The open mouth: a dark wet hollow filling the jaw's U, back to the throat.
        blob(bm, (0, 3.74, -0.7), (0.52, 0.5, 0.28), seg=12, rings=8, lump=0.05, seed=54,
             shape=lambda d: 1.0 - 0.2 * max(0.0, d.y))

    def throat_glow(bm):
        blob(bm, (0, 3.7, -0.96), (0.22, 0.2, 0.05), seg=10, rings=5)

    def throat(bm):
        sac.build(bm, seg=16, rings=10)

    def skull(bm):
        # A swollen, lumpy cranium bulging up and a little back: with the dropped jaw the Howler's head is half
        # again as long as anyone's, which is what you see first in silhouette.
        tip = Vector((0, 0.86, 0.5)).normalized()
        dome = Blob((0, 4.76, 0.06), (0.7, 0.7, 0.72), power=3.0, lump=0.08, seed=56, freq=2.6,
                    shape=lambda d: 1.0 + 0.72 * max(0.0, d.dot(tip)) ** 2.0)
        shell(bm, dome, -8, 89, 128, 412, 0.12, nu=18, nv=7)
        shell(bm, dome, 26, 89, 40, 140, 0.12, nu=8, nv=4, edge=lambda u: -4 * math.sin(u * math.pi) ** 2)

    spec = [
        ("Head_Skull", skull, "hw_skull"),
        ("Head_Jaw", jaw, "hw_jaw"),
        ("Head_Maw", maw, "hw_maw"),
        ("Glow_Head", throat_glow, "hw_glow"),
        ("UpperTorso_Throat", throat, "hw_sac"),
    ]
    return gear("Inf_Howler", col, spec)


# ---------------------------------------------------------------------------
# Inf_Spitter: gas sacs round the neck and on the shoulders, cracked swollen lips
# ---------------------------------------------------------------------------

SPITTER_SACS = [   # (centre, radii): a big goitre behind the neck, sagging sacs round it, the upper back
    ((-0.22, 4.14, 0.52), (0.64, 0.54, 0.5)), ((0.6, 4.06, -0.36), (0.4, 0.36, 0.38)),
    ((0.76, 4.1, 0.22), (0.4, 0.38, 0.4)), ((-0.72, 4.02, -0.22), (0.34, 0.31, 0.33)),
    ((0.36, 3.58, 0.62), (0.3, 0.34, 0.26)),
]
SPITTER_ARM_SACS = {   # per side: the left shoulder carries a big one
    1: [((1.48, 4.12, 0.02), (0.38, 0.32, 0.38))],
    -1: [((-1.5, 4.2, 0.06), (0.5, 0.42, 0.48)), ((-1.88, 3.78, -0.2), (0.27, 0.26, 0.27))],
}


def sag(d):
    """Sacs hang: fuller below, a little pinched on top."""
    return (1.0 + 0.16 * max(0.0, -d.y)) * (1.0 - 0.1 * max(0.0, d.y) ** 3)


def build_spitter(col):
    def sacs(bm):
        for i, (c, r) in enumerate(SPITTER_SACS):
            blob(bm, c, r, seg=14, rings=9, lump=0.07, seed=60 + i, shape=sag)
        # the lumpy collar the sacs grow from
        n = 14
        pts = [Vector((0.7 * math.cos(2 * math.pi * i / n), 4.04, 0.58 * math.sin(2 * math.pi * i / n) + 0.04))
               for i in range(n + 1)]
        noise = Lumps(66, 3.0)
        sweep(bm, pts, lambda t: 0.2 * (1.0 + 0.3 * noise(Vector((t * 7.0, 0, 0)))), seg=7)

    def arm_sacs(s):
        def build(bm):
            for i, (c, r) in enumerate(SPITTER_ARM_SACS[s]):
                blob(bm, c, r, seg=14, rings=9, lump=0.07, seed=70 + i + 5 * s, shape=sag)
        return build

    def pores(bm, sacs_list):
        for c, r in sacs_list:
            surf = Blob(c, r, shape=sag)
            for lat, lon in ((70, 30), (40, 210)):
                d = sph(lat, lon)
                blob(bm, surf.at(d, -0.01), (r[0] * 0.26, r[0] * 0.13, r[0] * 0.26), seg=8, rings=4,
                     rot=normal_frame(surf.normal(d)))

    cracks = [0.3, 1.25, 2.05, 2.9, 3.6, 4.5, 5.35]

    def lips(bm):
        def wobble(a):
            k = 1.0
            for c in cracks:
                dd = math.atan2(math.sin(a - c), math.cos(a - c))
                k -= 0.22 * math.exp(-(dd / 0.06) ** 2)
            return k
        lathe_on(bm, (0, 4.32, -0.56), (0, 0, -1),
                 [(0.0, 0.36), (0.12, 0.43), (0.25, 0.39), (0.35, 0.27), (0.33, 0.17), (0.2, 0.13), (0.06, 0.13)],
                 seg=28, squash=(1.25, 0.72), wobble=wobble)

    def throat_glow(bm):
        lathe_on(bm, (0, 4.32, -0.6), (0, 0, -1), [(0.0, 0.14), (0.06, 0.13), (0.09, 0.0)], seg=12,
                 squash=(1.25, 0.72))

    spec = [
        ("UpperTorso_Sacs", sacs, "sp_sac"),
        ("RightUpperArm_Sacs", arm_sacs(1), "sp_sac"),
        ("LeftUpperArm_Sacs", arm_sacs(-1), "sp_sac"),
        ("Head_Lips", lips, "sp_lips", 40),
        ("Glow_Head", throat_glow, "sp_glow"),
        ("Glow_UpperTorso", lambda bm: pores(bm, SPITTER_SACS), "sp_glow"),
        ("Glow_RightUpperArm", lambda bm: pores(bm, SPITTER_ARM_SACS[1]), "sp_glow"),
        ("Glow_LeftUpperArm", lambda bm: pores(bm, SPITTER_ARM_SACS[-1]), "sp_glow"),
    ]
    return gear("Inf_Spitter", col, spec)


# ---------------------------------------------------------------------------
# Inf_Binder: sinew coiled round both forearms with loose tendrils, a hunched back ridge
# ---------------------------------------------------------------------------

def helix(cx, cz, y0, y1, radius, turns, phase=0.0, per_turn=12, wobble=0.0, seed=0):
    noise = Lumps(seed, 2.0) if wobble else None
    n = max(2, int(turns * per_turn))
    out = []
    for i in range(n + 1):
        t = i / n
        a = phase + 2 * math.pi * turns * t
        r = radius * (1.0 + (wobble * noise(Vector((t * 4, 0, 0))) if noise else 0.0))
        out.append(Vector((cx + r * math.cos(a), y0 + (y1 - y0) * t, cz - r * math.sin(a))))
    return out


def build_binder(col):
    hump_surf = Blob((0, 3.66, 0.44), (0.98, 0.86, 0.5), lump=0.06, seed=90,
                     shape=lambda d: 1.0 + 0.28 * max(0.0, d.y) * max(0.0, d.z) + 0.1 * max(0.0, d.y))

    def coil(s):
        def build(bm):
            cx = 1.5 * s
            for k, (r, rad, ph, turns) in enumerate(((0.58, 0.1, 0.4, 2.6), (0.62, 0.075, 2.5, 2.2),
                                                     (0.6, 0.065, 4.4, 2.4))):
                pts = helix(cx, 0.0, 2.86 - 0.03 * k, 2.08, r, turns, phase=ph * s, per_turn=8, wobble=0.05,
                            seed=80 + k + 3 * s)
                sweep(bm, pts, lambda t, rad=rad: rad * (1.0 + 0.2 * math.sin(t * 19.0 + k)), seg=5 if k == 0 else 4)
            # loose tendrils hanging from the wrist, past the hand, curling at the ends
            for k, (a, ln, curl) in enumerate(((0.3, 1.15, 0.3), (1.6, 0.9, -0.25), (2.9, 1.25, 0.2),
                                                (4.3, 0.95, -0.3), (5.4, 1.05, 0.25))):
                ang = a * s
                r0 = 0.6
                p0 = Vector((cx + r0 * math.cos(ang), 2.16, -r0 * math.sin(ang)))
                outward = Vector((math.cos(ang), 0, -math.sin(ang)))
                ctrl = [p0, p0 + Vector((0, -0.32, 0)) + outward * 0.06,
                        p0 + Vector((0, -ln * 0.65, 0)) + outward * 0.12 + Vector((0, 0, -curl * 0.4)),
                        p0 + Vector((0, -ln, 0)) + outward * (0.08 + abs(curl) * 0.5) + Vector((0, 0.08, -curl))]
                sweep(bm, spline(ctrl, n=2), lambda t: 0.08 * (1.0 - t) + 0.01, seg=5, tip=True)
        return build

    def knots(s):
        def build(bm):
            cx = 1.5 * s
            for a, y in ((1.2, 2.66), (4.1, 2.42), (2.6, 2.2), (5.6, 2.78)):
                ang = a * s
                blob(bm, (cx + 0.64 * math.cos(ang), y, -0.64 * math.sin(ang)), (0.1, 0.1, 0.1), seg=8, rings=5)
        return build

    def hump(bm):
        hump_surf.build(bm, seg=18, rings=11)
        for i, (c, r) in enumerate((((0.62, 3.98, 0.36), (0.36, 0.3, 0.34)), ((-0.56, 3.9, 0.42), (0.3, 0.26, 0.3)),
                                    ((0.48, 3.18, 0.62), (0.28, 0.3, 0.22)))):
            blob(bm, c, r, seg=10, rings=6, lump=0.1, seed=92 + i)          # knotted muscle over the shoulders

    def ridge(bm):
        # Vertebrae standing out along the hump: rounded knobs, each with a blunt spur.
        for i in range(7):
            lat = 76 - i * 19
            d = sph(lat, 270)
            p = hump_surf.at(d, -0.04)
            n = hump_surf.normal(d)
            k = 1.0 - abs(i - 2.5) / 6.0
            blob(bm, p, (0.15 + 0.05 * k, 0.12, 0.13), seg=7, rings=5, rot=normal_frame(n), lump=0.1, seed=95 + i)
            spike(bm, p + n * 0.05, p + n * (0.2 + 0.16 * k) + Vector((0, 0.1, 0)), 0.08 + 0.03 * k, seg=5, n=3)

    spec = [
        ("RightLowerArm_Coil", coil(1), "bd_sinew"),
        ("LeftLowerArm_Coil", coil(-1), "bd_sinew"),
        ("Glow_RightLowerArm", knots(1), "bd_glow"),
        ("Glow_LeftLowerArm", knots(-1), "bd_glow"),
        ("UpperTorso_Hump", hump, "bd_hump"),
        ("UpperTorso_Ridge", ridge, "bd_ridge"),
    ]
    return gear("Inf_Binder", col, spec)


# ---------------------------------------------------------------------------
# Inf_Ripper: long bony claws on both hands, spine spikes
# ---------------------------------------------------------------------------

def build_ripper(col):
    def claws(s):
        def build(bm):
            cx = 1.5 * s
            for k, (z, ln, spread) in enumerate(((-0.3, 1.32, -0.18), (0.0, 1.5, 0.0), (0.3, 1.28, 0.18))):
                root = Vector((cx + 0.02 * s, 1.88, z))
                ctrl = [root, root + Vector((0.02 * s, -0.45, spread * 0.4 - 0.06)),
                        root + Vector((0.0, -ln * 0.75, spread - 0.2)),
                        root + Vector((-0.04 * s, -ln, spread - 0.38))]
                sweep(bm, spline(ctrl, n=4), lambda t: 0.15 * (1.0 - t) ** 0.75 + 0.004, seg=6, flat=0.36, tip=True,
                      up=(0, 0, -1))
            blob(bm, (cx + 0.06 * s, 1.84, 0.0), (0.42, 0.16, 0.54), seg=10, rings=6, lump=0.05, seed=100 + s)
        return build

    def spines(bm):
        for i, (y, ln) in enumerate(((3.92, 0.6), (3.64, 0.88), (3.36, 0.84), (3.08, 0.72), (2.8, 0.6), (2.56, 0.46))):
            base = Vector((0, y, 0.44))
            spike(bm, base, base + Vector((0, ln * 0.62, ln * 0.82)), 0.14, seg=5, n=4, bend=(0, -0.08, 0.04),
                  flat=0.6, up=(1, 0, 0))
        for s in (1, -1):                                               # shoulder-blade spikes
            base = Vector((0.55 * s, 3.55, 0.44))
            spike(bm, base, base + Vector((0.45 * s, 0.55, 0.58)), 0.13, seg=5, n=4, bend=(0, -0.06, 0.05))
            base = Vector((0.45 * s, 3.05, 0.44))
            spike(bm, base, base + Vector((0.32 * s, 0.32, 0.48)), 0.1, seg=5, n=3)
        sweep(bm, spline([(0, 4.02, 0.42), (0, 3.4, 0.5), (0, 2.5, 0.46)], n=4), 0.11, seg=6)

    def low_spines(bm):
        for s in (1, -1):
            base = Vector((0.22 * s, 2.24, 0.44))
            spike(bm, base, base + Vector((0.1 * s, 0.12, 0.44)), 0.09, seg=5, n=3)

    def elbow(s):
        def build(bm):
            base = Vector((1.5 * s, 2.8, 0.4))
            spike(bm, base, base + Vector((0.08 * s, 0.2, 0.7)), 0.13, seg=5, n=4, bend=(0, -0.08, 0))
        return build

    def shoulder(s):
        def build(bm):
            base = Vector((1.62 * s, 3.95, 0.12))
            spike(bm, base, base + Vector((0.3 * s, 0.62, 0.36)), 0.14, seg=5, n=4, bend=(0.04 * s, -0.04, 0.06))
            base = Vector((1.9 * s, 3.7, 0.1))
            spike(bm, base, base + Vector((0.42 * s, 0.28, 0.28)), 0.1, seg=5, n=3)
        return build

    spec = [
        ("RightHand_Claw", claws(1), "rp_bone"),
        ("LeftHand_Claw", claws(-1), "rp_bone"),
        ("UpperTorso_Spines", spines, "rp_bone"),
        ("LowerTorso_Spines", low_spines, "rp_bone"),
        ("RightLowerArm_Spur", elbow(1), "rp_bone"),
        ("LeftLowerArm_Spur", elbow(-1), "rp_bone"),
        ("RightUpperArm_Spikes", shoulder(1), "rp_bone"),
        ("LeftUpperArm_Spikes", shoulder(-1), "rp_bone"),
    ]
    return gear("Inf_Ripper", col, spec)


# ---------------------------------------------------------------------------
# Inf_Brute: bone and callus plates on the shoulders, forearms and back
# ---------------------------------------------------------------------------

def build_brute(col):
    def pauldron(s):
        def build(bm):
            for k, (c, rad, lat0, lat1, lons, th) in enumerate((
                ((1.56 * s, 3.74, 0.0), (0.84, 0.74, 0.8), 30, 89, 130, 0.2),
                ((1.6 * s, 3.62, 0.0), (0.9, 0.78, 0.86), 2, 40, 105, 0.18),
                ((1.62 * s, 3.5, 0.0), (0.92, 0.8, 0.88), -24, 10, 80, 0.16),
            )):
                surf = Blob(c, rad, lump=0.05, seed=120 + 2 * k + s)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                shell(bm, surf, lat0, lat1, lon0, lon1, th, nu=12, nv=3,
                      edge=lambda u, k=k: -7 * abs(math.sin(u * math.pi * (3 + k))))
        return build

    def horns(s):
        def build(bm):
            surf = Blob((1.56 * s, 3.74, 0.0), (0.84, 0.74, 0.8), lump=0.05, seed=120 + s)
            for i, (lat, lon, ln) in enumerate(((62, 10, 0.42), (48, 55, 0.34), (50, -40, 0.36))):
                d = sph(lat, lon if s > 0 else 180 - lon)
                p = surf.at(d, -0.05)
                n = surf.normal(d)
                spike(bm, p, p + (n + Vector((0, 0.5, 0))).normalized() * ln, 0.15, seg=6, n=4,
                      bend=(0.0, 0.0, 0.05))
                blob(bm, p, (0.2, 0.12, 0.2), seg=8, rings=5, rot=normal_frame(n), lump=0.12, seed=135 + i)
        return build

    def forearm(s):
        def build(bm):
            # A plated club of a forearm: two overlapping bands over the outside and back, past the hand.
            for k, (yc, ry, lat0, lat1, th) in enumerate(((2.52, 0.62, -30, 66, 0.2), (1.98, 0.5, -74, 40, 0.19))):
                surf = Blob((1.56 * s, yc, -0.02), (0.72 - 0.02 * k, ry, 0.72 - 0.02 * k), lump=0.05,
                            seed=140 + 2 * k + s, power=3.0)
                lon0, lon1 = (-125, 125) if s > 0 else (55, 305)
                shell(bm, surf, lat0, lat1, lon0, lon1, th, nu=12, nv=3,
                      edge=lambda u, k=k: -6 * abs(math.sin(u * math.pi * (3 + k))))
            for i in range(3):                                           # knuckle studs
                z = -0.3 + i * 0.3
                base = Vector((1.56 * s + 0.5 * s, 1.68, z))
                spike(bm, base, base + Vector((0.12 * s, -0.22, -0.04)), 0.12, seg=5, n=3)
        return build

    def back(bm):
        for i, (y, w, lat0, lat1) in enumerate(((3.9, 1.12, -10, 52), (3.44, 1.12, -20, 30), (3.0, 1.06, -25, 25),
                                                (2.6, 0.96, -25, 22))):
            surf = Blob((0, y, 0.12 + 0.02 * i), (w, 0.44, 0.66 - 0.03 * i), lump=0.05, seed=160 + i)
            shell(bm, surf, lat0, lat1, 200, 340, 0.15, nu=10, nv=2,
                  edge=lambda u, i=i: -10 * abs(math.sin(u * math.pi * (2 + i % 2))))

    def mass(bm):
        # A hunched slab of muscle behind the head and over the shoulders: the brute's neck disappears.
        blob(bm, (0, 3.98, 0.3), (1.18, 0.5, 0.58), seg=16, rings=9, lump=0.06, seed=170,
             shape=lambda d: 1.0 + 0.2 * max(0.0, d.y) * max(0.0, d.z))
        for s in (1, -1):
            blob(bm, (0.7 * s, 3.98, -0.1), (0.5, 0.36, 0.52), seg=10, rings=7, lump=0.07, seed=171 + s)

    def brow(bm):
        surf = Blob((0, 4.62, 0.02), (0.74, 0.68, 0.74), lump=0.04, seed=180, power=3.2)
        shell(bm, surf, 15, 62, 20, 160, 0.16, nu=10, nv=3, edge=lambda u: -4 * math.sin(u * math.pi) ** 2)

    spec = [
        ("RightUpperArm_Plate", pauldron(1), "br_plate"),
        ("LeftUpperArm_Plate", pauldron(-1), "br_plate"),
        ("RightUpperArm_Callus", horns(1), "br_callus"),
        ("LeftUpperArm_Callus", horns(-1), "br_callus"),
        ("RightLowerArm_Plate", forearm(1), "br_plate"),
        ("LeftLowerArm_Plate", forearm(-1), "br_plate"),
        ("UpperTorso_Plates", back, "br_plate"),
        ("UpperTorso_Mass", mass, "br_mass"),
        ("Head_Brow", brow, "br_plate"),
    ]
    return gear("Inf_Brute", col, spec)


# ---------------------------------------------------------------------------
# Inf_Leech: translucent tendrils fanning from the back with glowing tips
# ---------------------------------------------------------------------------

LEECH_TENDRILS = [   # control points (right side; mirrored), the first on the back pad
    [(0.16, 3.88, 0.66), (0.3, 4.5, 1.0), (0.56, 5.35, 1.1), (0.9, 6.05, 0.86), (1.08, 6.3, 0.42), (1.1, 6.28, 0.12)],
    [(0.4, 3.7, 0.66), (0.8, 4.28, 1.02), (1.42, 4.95, 1.1), (1.98, 5.4, 0.82), (2.22, 5.52, 0.4), (2.26, 5.46, 0.1)],
    [(0.58, 3.4, 0.62), (1.06, 3.66, 0.96), (1.78, 3.98, 1.0), (2.42, 4.18, 0.7), (2.7, 4.16, 0.3), (2.74, 4.06, 0.02)],
    [(0.3, 3.2, 0.6), (0.62, 2.95, 0.94), (1.1, 2.72, 1.04), (1.56, 2.5, 0.84), (1.8, 2.36, 0.5)],
]


def build_leech(col):
    def tendril_pts(ctrl, s):
        return spline([(x * s, y, z) for x, y, z in ctrl], n=3)

    def tendrils(bm):
        for s in (1, -1):
            for i, ctrl in enumerate(LEECH_TENDRILS):
                pts = tendril_pts(ctrl, s)
                r0 = 0.14 if i < 3 else 0.11
                sweep(bm, pts, lambda t, r0=r0: r0 * (1.0 - 0.6 * t) * (1.0 + 0.12 * math.sin(t * 25.0)), seg=5)

    def tips(bm):
        for s in (1, -1):
            for i, ctrl in enumerate(LEECH_TENDRILS):
                pts = tendril_pts(ctrl, s)
                d = (pts[-1] - pts[-2]).normalized()
                r = 0.16 if i < 3 else 0.12
                blob(bm, pts[-1] + d * 0.08, (r, r, r), seg=10, rings=6, lump=0.08, seed=200 + i)
                for f in (0.45, 0.7):                                   # small glowing nodes along it
                    p = pts[int(f * (len(pts) - 1))]
                    blob(bm, p, (0.1, 0.1, 0.1), seg=6, rings=4)

    def pad(bm):
        blob(bm, (0, 3.56, 0.54), (0.8, 0.62, 0.26), seg=14, rings=8, lump=0.07, seed=210)
        for s in (1, -1):
            for ctrl in LEECH_TENDRILS:
                blob(bm, (ctrl[0][0] * s, ctrl[0][1], ctrl[0][2] + 0.04), (0.19, 0.19, 0.15), seg=8, rings=5)

    spec = [
        ("UpperTorso_Tendrils", tendrils, "lc_tendril"),
        ("UpperTorso_Pad", pad, "lc_pad"),
        ("Glow_UpperTorso", tips, "lc_glow"),
    ]
    return gear("Inf_Leech", col, spec)


# ---------------------------------------------------------------------------
# Inf_Stalker: a tattered shroud over the head and shoulders, long fingers
# ---------------------------------------------------------------------------

def tatter(seed, depth, n=9):
    """A ragged edge: extra length (studs or degrees) per position u in 0..1, a few long tongues."""
    r = random.Random(seed)
    knots = [r.uniform(0.0, 1.0) ** 2 * depth for _ in range(n + 1)]

    def edge(u):
        x = u * n
        i = min(n - 1, int(x))
        f = x - i
        sharp = abs(math.sin(math.pi * f)) ** 0.6
        return (knots[i] * (1 - f) + knots[i + 1] * f) * sharp
    return edge


def build_stalker(col):
    tipdir = Vector((0, 0.72, 0.7)).normalized()
    hood_surf = Blob((0, 4.66, 0.06), (0.8, 0.84, 0.8), power=3.2, lump=0.03, seed=220,
                     shape=lambda d: 1.0 + 0.8 * max(0.0, d.dot(tipdir)) ** 6)

    def hood(bm):
        rag = tatter(221, 24)
        shell(bm, hood_surf, -55, 89, 126, 414, 0.05, nu=16, nv=8, edge=lambda u: -rag(u))
        shell(bm, hood_surf, 28, 89, 38, 142, 0.05, nu=8, nv=4, edge=lambda u: -10 * abs(math.sin(u * math.pi * 3)) - 2)

    def shroud(bm):
        # Cloth from the neck over the shoulders and down the torso, torn into strips at the hem.
        profile = [(0.42, 4.34), (0.64, 4.22), (0.9, 4.07), (1.0, 3.9), (1.02, 3.5), (1.03, 3.0), (1.04, 2.62)]
        drape(bm, 0.0, 0.02, 1.06, 0.6, profile, 0, 360, 30, 0.05, hem=tatter(231, 1.35, n=15))

    def arm_shroud(s):
        def build(bm):
            profile = [(0.12, 4.24), (0.7, 4.16), (0.96, 4.0), (1.0, 3.7), (1.02, 3.3), (1.03, 3.1)]
            lon0, lon1 = (-150, 150) if s > 0 else (30, 330)
            drape(bm, 1.5 * s, 0.0, 0.58, 0.58, profile, lon0, lon1, 14, 0.05, hem=tatter(241 + s, 0.85, n=7),
                  power=2.6)
        return build

    def fingers(s):
        def build(bm):
            cx = 1.5 * s
            for k, (z, ln) in enumerate(((-0.34, 1.0), (-0.11, 1.2), (0.12, 1.14), (0.34, 0.9))):
                root = Vector((cx + 0.04 * s, 1.84, z))
                ctrl = [root, root + Vector((0.02 * s, -ln * 0.4, -0.02)), root + Vector((0.0, -ln * 0.75, -0.08)),
                        root + Vector((-0.05 * s, -ln, -0.2))]
                pts = spline(ctrl, n=4)
                sweep(bm, pts, lambda t: (0.07 - 0.03 * t) * (1.0 + 0.25 * math.exp(-((t - 0.4) / 0.06) ** 2) +
                                                              0.25 * math.exp(-((t - 0.72) / 0.06) ** 2)),
                      seg=5)
                d = (pts[-1] - pts[-2]).normalized()
                spike(bm, pts[-1], pts[-1] + d * 0.16, 0.04, seg=5, n=2)
            root = Vector((cx - 0.3 * s, 1.86, -0.3))                     # thumb
            sweep(bm, spline([root, root + Vector((-0.15 * s, -0.35, -0.12)), root + Vector((-0.18 * s, -0.7, -0.2))],
                             n=3), lambda t: 0.065 - 0.03 * t, seg=6)
        return build

    spec = [
        ("Head_Hood", hood, "st_shroud", 55),
        ("UpperTorso_Shroud", shroud, "st_shroud", 55),
        ("RightUpperArm_Shroud", arm_shroud(1), "st_shroud", 55),
        ("LeftUpperArm_Shroud", arm_shroud(-1), "st_shroud", 55),
        ("RightHand_Fingers", fingers(1), "st_finger"),
        ("LeftHand_Fingers", fingers(-1), "st_finger"),
    ]
    return gear("Inf_Stalker", col, spec)


# ---------------------------------------------------------------------------
# Boss_Matriarch: bloated, crusted with barnacles, draped in kelp, a rusted anchor chain round the torso
# ---------------------------------------------------------------------------

def matriarch_bloat():
    return Blob((0, 3.06, -0.34), (1.16, 1.1, 1.0), lump=0.05, seed=300,
                shape=lambda d: (1.0 + 0.12 * max(0.0, -d.y)) * (1.0 + 0.05 * max(0.0, -d.z)))


def matriarch_back():
    return Blob((0, 3.48, 0.5), (1.0, 0.76, 0.46), lump=0.06, seed=301)


def build_matriarch(col):
    bloat = matriarch_bloat()
    back = matriarch_back()
    belly = Blob((0, 2.1, -0.66), (0.94, 0.5, 0.66), lump=0.06, seed=302)
    shoulder = {s: Blob((1.5 * s, 3.62, 0.0), (0.62, 0.5, 0.6), lump=0.05, seed=303 + s) for s in (1, -1)}
    head = Blob((0, 4.62, 0.0), (0.7, 0.7, 0.7), lump=0.02, seed=305, power=3.0)

    def body(bm):
        bloat.build(bm, seg=20, rings=13)
        back.build(bm, seg=14, rings=9)

    def low(bm):
        belly.build(bm, seg=14, rings=8)

    def crust(surf, spots, seed, count=4):
        """Crusted patches: a flat lumpy plate with barnacles standing on it."""
        def build(bm):
            r = random.Random(seed)
            for lat, lon, size in spots:
                d = sph(lat, lon)
                blob(bm, surf.at(d, -0.02), (size * 2.2, size * 0.55, size * 2.0), seg=8, rings=4,
                     rot=normal_frame(surf.normal(d)), lump=0.15, seed=r.randint(0, 999))
                for _ in range(count):
                    dd = sph(lat + r.uniform(-11, 11), lon + r.uniform(-14, 14))
                    barnacle(bm, surf, dd, size * r.uniform(0.7, 1.15), h=size * r.uniform(0.9, 1.4), seg=5,
                             out=size * 0.25)
        return build

    torso_spots = [(58, 28, 0.15), (60, 152, 0.15), (12, 34, 0.13), (-14, 142, 0.12)]
    back_spots = [(40, 232, 0.15), (30, 308, 0.15)]
    shoulder_spots = [(62, 0, 0.17), (30, 40, 0.14), (25, -45, 0.14)]
    head_spots = [(74, 330, 0.15), (40, 250, 0.13), (52, 160, 0.12)]

    def torso_crust(bm):
        crust(bloat, torso_spots, 310, count=3)(bm)
        crust(back, back_spots, 311, count=3)(bm)

    def arm_crust(s):
        spots = [(lat, (lon if s > 0 else 180 - lon), size) for lat, lon, size in shoulder_spots]
        return crust(shoulder[s], spots, 320 + s, count=3)

    def chain_path():
        # A ring tilted round the torso: high over the right shoulder, low at the left hip, outside the bloat.
        pts = []
        n = 26
        for i in range(n + 1):
            t = 2.0 * math.pi * i / n
            p = Vector((1.04 * math.cos(t), 3.14 + 0.72 * math.cos(t), -0.96 * math.sin(t) - 0.12))
            d = p - bloat.c
            q = bloat.at(Vector((d.x / bloat.radii.x, d.y / bloat.radii.y, d.z / bloat.radii.z)), 0.07)
            if d.z > 0:
                qb = back.at(p - back.c, 0.07)
                if (qb - bloat.c).length > (q - bloat.c).length:
                    q = qb
            pts.append(q)
        return pts

    def chain_build(bm):
        chain(bm, chain_path(), link=0.48, wire=0.065, width=0.3, seg=6, rseg=4)

    def anchor(bm):
        # A stockless anchor hanging on the back from the chain: ring, shank, crown and two flukes.
        top = Vector((0.32, 3.98, 1.04))
        bottom = Vector((-0.12, 2.42, 1.04))
        axis = (bottom - top).normalized()
        side = Vector((axis.y, -axis.x, 0)).normalized()
        sweep(bm, [top, bottom], 0.09, seg=6)
        lathe_on(bm, top - axis * 0.12, axis, [(0.0, 0.0), (0.02, 0.11), (0.1, 0.11), (0.12, 0.0)], seg=6)
        chain_link(bm, top - axis * 0.2, axis, Vector((0, 0, 1)), 0.36, 0.32, 0.045, seg=8, rseg=4)
        for sg in (1, -1):                                            # arms curving up to the flukes
            arm = spline([bottom, bottom + side * sg * 0.34 - axis * 0.06, bottom + side * sg * 0.6 - axis * 0.34],
                         n=3)
            sweep(bm, arm, lambda t: 0.085 - 0.02 * t, seg=5)
            tip = arm[-1]
            fl = [tip + side * sg * 0.05 + axis * 0.06, tip - axis * 0.32 + side * sg * 0.03, tip - axis * 0.48]
            sweep(bm, [tip + axis * 0.04] + fl, lambda t: 0.13 * (1.0 - t) + 0.01, seg=5, flat=0.35, tip=True,
                  up=(0, 0, 1))
        lathe_on(bm, bottom, axis, [(-0.06, 0.0), (0.0, 0.13), (0.08, 0.11), (0.12, 0.0)], seg=6)

    def kelp_strand(bm, pts, seed, width=0.13):
        r = random.Random(seed)
        ph = r.uniform(0, 6.0)
        sweep(bm, spline(pts, n=2), lambda t: width * (1.0 - 0.6 * t) * (1.0 + 0.2 * math.sin(t * 13.0 + ph)),
              seg=4, flat=0.2, tip=True, up=(1, 0, 0), twist=0.12)

    def hair(bm):
        # Long kelp hanging from the crown of the head over the shoulders and down the back.
        for i, (x, z0, side_out, ln) in enumerate(((0.5, 0.2, 1.0, 1.0), (0.32, 0.45, 0.6, 1.15),
                                                   (-0.5, 0.2, 1.0, 1.05), (-0.32, 0.45, 0.6, 1.2),
                                                   (0.62, -0.1, 1.3, 0.85), (-0.62, -0.1, 1.3, 0.9))):
            sg = 1 if x > 0 else -1
            p0 = Vector((x, 5.12, z0))
            pts = [p0, p0 + Vector((0.2 * sg * side_out, -0.25, 0.22)),
                   Vector((x * 1.5 + 0.12 * sg * side_out, 4.1, 0.75 if z0 > 0 else 0.62)),
                   Vector((x * 1.6 + 0.2 * sg * side_out, 4.1 - ln, 0.95 if z0 > 0 else 0.82)),
                   Vector((x * 1.55 + 0.26 * sg * side_out, 4.1 - 2.0 * ln, 0.9 if z0 > 0 else 0.78))]
            kelp_strand(bm, pts, 350 + i, width=0.15)

    def kelp(bm):
        for i, (lat, lon, ln) in enumerate(((50, 40, 1.3), (48, 140, 1.4), (34, 290, 1.4), (-5, 330, 1.0),
                                            (20, 80, 0.9), (30, 205, 1.2))):
            surf = back if 180 < lon < 360 else bloat
            top = surf.at(sph(lat, lon), 0.06)
            out = surf.normal(sph(lat, lon))
            pts = [top, top + out * 0.12 + Vector((0, -0.3, 0)), top + out * 0.2 + Vector((0.05, -ln * 0.6, 0)),
                   top + out * 0.22 + Vector((-0.05, -ln, 0))]
            kelp_strand(bm, pts, 330 + i)

    def arm_kelp(s):
        def build(bm):
            for i, (z, ln) in enumerate(((-0.38, 1.0), (0.4, 1.3))):
                top = Vector((1.5 * s + 0.56 * s, 2.75, z))
                pts = [top, top + Vector((0.06 * s, -0.4, 0.04)), top + Vector((0.04 * s, -ln * 0.7, -0.04)),
                       top + Vector((0.08 * s, -ln, 0.02))]
                kelp_strand(bm, pts, 340 + i + 3 * s, width=0.12)
        return build

    def glow(bm):
        for i, (surf, lat, lon, r) in enumerate(((bloat, 30, 62, 0.1), (bloat, 8, 128, 0.09), (back, 46, 262, 0.11),
                                                 (back, 8, 296, 0.09), (bloat, 46, 98, 0.08), (back, -18, 224, 0.08))):
            d = sph(lat, lon)
            blob(bm, surf.at(d, 0.03), (r, r * 0.8, r), seg=7, rings=4, rot=normal_frame(surf.normal(d)))

    spec = [
        ("UpperTorso_Bloat", body, "mt_bloat"),
        ("LowerTorso_Bloat", low, "mt_bloat"),
        ("UpperTorso_Barnacles", torso_crust, "mt_barnacle"),
        ("RightUpperArm_Barnacles", arm_crust(1), "mt_barnacle"),
        ("LeftUpperArm_Barnacles", arm_crust(-1), "mt_barnacle"),
        ("Head_Barnacles", crust(head, head_spots, 315, count=3), "mt_barnacle"),
        ("Head_Kelp", hair, "mt_kelp"),
        ("UpperTorso_Chain", chain_build, "mt_rust", 40),
        ("UpperTorso_Anchor", anchor, "mt_rust", 40),
        ("UpperTorso_Kelp", kelp, "mt_kelp"),
        ("RightLowerArm_Kelp", arm_kelp(1), "mt_kelp"),
        ("LeftLowerArm_Kelp", arm_kelp(-1), "mt_kelp"),
        ("Glow_UpperTorso", glow, "mt_glow"),
    ]
    return gear("Boss_Matriarch", col, spec)


# ---------------------------------------------------------------------------
# Boss_Warden: ice-crusted plates and two glowing heat cores in the chest
# ---------------------------------------------------------------------------

WARDEN_CORES = [((0.2, 3.6, -0.62), 0.25), ((-0.16, 2.9, -0.6), 0.22)]   # (centre, radius): heart and furnace


def build_warden(col):
    chest = Blob((0, 3.2, 0.0), (1.12, 0.96, 0.8), lump=0.03, seed=400, power=2.6)

    def plates(bm):
        # A frozen ribcage: ribs curving in from both sides, a collar above, a belly plate below, and the cores
        # burning in the open column between them.
        shell(bm, chest, 50, 66, 20, 160, 0.14, nu=12, nv=2, edge=lambda u: -4 * abs(math.sin(u * math.pi * 4)))
        for k in range(5):
            lat0 = 38 - k * 17
            for lo0, lo1 in ((24, 70 - 3 * k), (110 + 3 * k, 156)):
                shell(bm, chest, lat0, lat0 + 10, lo0, lo1, 0.12, nu=5, nv=1)
        shell(bm, chest, -66, -50, 25, 155, 0.13, nu=10, nv=1)
        for i, (y, w, lat0, lat1) in enumerate(((3.9, 1.12, -10, 52), (3.44, 1.12, -20, 30), (3.0, 1.06, -25, 25),
                                                (2.6, 0.96, -25, 22))):
            surf = Blob((0, y, 0.14 + 0.02 * i), (w, 0.44, 0.7 - 0.03 * i), lump=0.03, seed=405 + i, power=2.8)
            shell(bm, surf, lat0, lat1, 200, 340, 0.15, nu=8, nv=2,
                  edge=lambda u, i=i: -12 * abs(math.sin(u * math.pi * (2 + i % 2))))
        for c, r in WARDEN_CORES:                                      # iron-dark rims round the cores
            lathe_on(bm, Vector(c) + Vector((0, 0, 0.1)), (0, 0, -1),
                     [(0.0, r + 0.1), (0.07, r + 0.11), (0.14, r + 0.06), (0.12, r + 0.01), (0.0, r + 0.01)], seg=12)

    def cores(bm):
        for i, (c, r) in enumerate(WARDEN_CORES):
            blob(bm, c, (r, r, r * 0.9), seg=12, rings=8, lump=0.06, seed=410 + i)

    def crystals(bm, surf, spots, seed, lift=0.8, length=(0.45, 0.9), radius=(0.08, 0.12)):
        r = random.Random(seed)
        for lat, lon, n in spots:
            for _ in range(n):
                d = sph(lat + r.uniform(-8, 8), lon + r.uniform(-12, 12))
                out = (surf.normal(d) + Vector((0, lift, 0))).normalized()
                ice_crystal(bm, surf.at(d, -0.03), out, r.uniform(*length), r.uniform(*radius), phase=r.uniform(0, 1))

    def icicles(bm, surf, lat, lons, length=0.24):
        for k, lon in enumerate(lons):
            base = surf.at(sph(lat, lon), 0.04)
            ice_crystal(bm, base + Vector((0, 0.05, 0)), (0, -1, 0), length * (0.8 + 0.5 * ((k * 7) % 3) / 2), 0.05,
                        seg=4)

    def chest_ice(bm):
        crystals(bm, chest, ((64, 205, 3), (64, 335, 3), (70, 270, 3), (44, 230, 2), (44, 310, 2)), 420)
        for i, (y, w) in enumerate(((3.44, 1.12), (3.0, 1.06), (2.6, 0.96))):
            band = Blob((0, y, 0.16 + 0.02 * i), (w, 0.44, 0.7 - 0.03 * (i + 1)), power=2.8)
            icicles(bm, band, -22, [212 + k * 23 for k in range(6)], 0.2 + 0.04 * i)
        icicles(bm, chest, -67, [40 + k * 20 for k in range(6)], 0.18)

    def pauldron(s):
        def build(bm):
            for k, (c, rad, lat0, lat1, lons, th) in enumerate((
                ((1.54 * s, 3.72, 0.0), (0.8, 0.68, 0.76), 22, 89, 125, 0.17),
                ((1.58 * s, 3.56, 0.0), (0.86, 0.74, 0.82), -16, 26, 80, 0.15),
            )):
                surf = Blob(c, rad, lump=0.03, seed=430 + 2 * k + s, power=2.8)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                shell(bm, surf, lat0, lat1, lon0, lon1, th, nu=10, nv=3)
        return build

    def arm_ice(s):
        def build(bm):
            surf = Blob((1.54 * s, 3.72, 0.0), (0.8, 0.68, 0.76), lump=0.03, seed=430 + s, power=2.8)
            spots = [(lat, lon if s > 0 else 180 - lon, n) for lat, lon, n in ((70, 20, 4), (48, -55, 3), (45, 60, 3))]
            crystals(bm, surf, spots, 440 + s, lift=0.7, length=(0.5, 0.95))
            surf2 = Blob((1.58 * s, 3.56, 0.0), (0.86, 0.74, 0.82), lump=0.03, seed=432 + s, power=2.8)
            icicles(bm, surf2, -17, [(lon if s > 0 else 180 - lon) for lon in (-60, -30, 0, 30, 60)], 0.26)
        return build

    def gauntlet(s):
        def build(bm):
            surf = Blob((1.55 * s, 2.3, 0.0), (0.68, 0.74, 0.68), lump=0.03, seed=450 + s, power=3.2)
            lon0, lon1 = (-120, 120) if s > 0 else (60, 300)
            shell(bm, surf, -66, 56, lon0, lon1, 0.15, nu=10, nv=4, edge=lambda u: -6 * abs(math.sin(u * math.pi * 3)))
        return build

    def gauntlet_ice(s):
        def build(bm):
            surf = Blob((1.55 * s, 2.3, 0.0), (0.68, 0.74, 0.68), lump=0.03, seed=450 + s, power=3.2)
            spots = [(lat, lon if s > 0 else 180 - lon, n) for lat, lon, n in ((20, 0, 3), (-10, 50, 2), (-10, -50, 2))]
            crystals(bm, surf, spots, 460 + s, lift=0.2, length=(0.3, 0.55), radius=(0.06, 0.09))
        return build

    def greave(s):
        def build(bm):
            surf = Blob((0.5 * s, 0.72, -0.04), (0.62, 0.6, 0.62), lump=0.03, seed=470 + s, power=4.0)
            shell(bm, surf, -58, 62, 28, 152, 0.13, nu=8, nv=4, edge=lambda u: -8 * abs(math.sin(u * math.pi * 2)))
        return build

    head = Blob((0, 4.64, 0.04), (0.72, 0.7, 0.72), lump=0.03, seed=480, power=3.2)

    def head_plate(bm):
        shell(bm, head, 34, 89, 0, 360, 0.13, nu=12, nv=3, edge=lambda u: -14 * abs(math.sin(u * math.pi * 6)) ** 2)
        shell(bm, head, -20, 40, 170, 370, 0.12, nu=10, nv=3, edge=lambda u: -8 * abs(math.sin(u * math.pi * 4)))

    def head_ice(bm):
        r = random.Random(490)
        for lat, lon in ((40, 235), (46, 270), (40, 305), (58, 250), (58, 290), (28, 205), (28, 335)):
            d = sph(lat + r.uniform(-4, 4), lon + r.uniform(-6, 6))
            out = (head.normal(d) + Vector((0, 0.35, 0.5))).normalized()
            ice_crystal(bm, head.at(d, -0.03), out, r.uniform(0.35, 0.62), r.uniform(0.07, 0.1), phase=r.uniform(0, 1))
        icicles(bm, head, 33, [58 + k * 16 for k in range(5)], 0.2)

    spec = [
        ("UpperTorso_Plates", plates, "wd_plate", 40),
        ("Glow_UpperTorso", cores, "wd_glow"),
        ("UpperTorso_Ice", chest_ice, "wd_ice", 30),
        ("RightUpperArm_Plate", pauldron(1), "wd_plate", 40),
        ("LeftUpperArm_Plate", pauldron(-1), "wd_plate", 40),
        ("RightUpperArm_Ice", arm_ice(1), "wd_ice", 30),
        ("LeftUpperArm_Ice", arm_ice(-1), "wd_ice", 30),
        ("RightLowerArm_Plate", gauntlet(1), "wd_plate", 40),
        ("LeftLowerArm_Plate", gauntlet(-1), "wd_plate", 40),
        ("RightLowerArm_Ice", gauntlet_ice(1), "wd_ice", 30),
        ("LeftLowerArm_Ice", gauntlet_ice(-1), "wd_ice", 30),
        ("RightLowerLeg_Plate", greave(1), "wd_plate", 40),
        ("LeftLowerLeg_Plate", greave(-1), "wd_plate", 40),
        ("Head_Plate", head_plate, "wd_plate", 40),
        ("Head_Ice", head_ice, "wd_ice", 30),
    ]
    return gear("Boss_Warden", col, spec)


# ---------------------------------------------------------------------------
# Boss_Bloom: fungal shelves, roots, and a flowering crown of spore pods
# ---------------------------------------------------------------------------

BLOOM_CROWN = [   # (longitude round the head, stalk length, lean outward in degrees): a ring of pods
    (120, 0.42, 36), (180, 0.66, 30), (240, 0.88, 22), (300, 0.88, 22), (0, 0.66, 30), (60, 0.42, 36),
]


def petal(bm, base, up, out, length, width, bend=0.32, cup=0.32, thick=0.05, seed=0, nu=4, nv=7):
    """A fleshy petal (a cupped, pointed slab) from `base` along `up`, bending towards `out`."""
    up = Vector(up).normalized()
    out = Vector(out)
    out = (out - up * out.dot(up)).normalized()
    side = up.cross(out).normalized()
    noise = Lumps(seed, 3.0)

    def centre(v):
        return Vector(base) + up * (length * v) + out * (length * bend * v * v)

    def half(v):
        return 0.5 * width * max(0.0, math.sin(math.pi * (0.1 + 0.86 * v))) ** 0.8 * (1.0 + 0.12 * noise(Vector((v * 3, 0, 0))))

    def outer(u, v):
        v = v * 0.97
        x = (u - 0.5) * 2.0
        w = half(v)
        return centre(v) + side * (x * w) - out * (cup * x * x * w) + out * (0.04 * noise(Vector((u * 4, v * 4, 1))))

    def inward(u, v):
        v = v * 0.97
        tang = (centre(min(1.0, v + 0.01)) - centre(max(0.0, v - 0.01))).normalized()
        n = side.cross(tang).normalized()
        return -n if n.dot(out) > 0 else n

    slab(bm, outer, inward, nu, nv, thick)


def bloom_pods():
    """(stalk start, pod base, axis, cup height, cup radius) of each spore pod of the crown."""
    out = []
    for i, (lon, ln, lean) in enumerate(BLOOM_CROWN):
        o = Vector((math.cos(math.radians(lon)), 0.0, -math.sin(math.radians(lon))))
        start = Vector((0, 5.2, 0.06)) + o * 0.52
        axis = (Vector((0, 1, 0)) * math.cos(math.radians(lean)) + o * math.sin(math.radians(lean))).normalized()
        h = 0.42 + 0.1 * ln
        out.append((start, start + axis * ln, axis, h, 0.19 + 0.04 * ln))
    return out


def build_bloom(col):
    pods = bloom_pods()

    def shelf(bm, c, size, facing, seed):
        """A bracket fungus: a flattened lumpy disc sticking out along `facing` (half of it in the body)."""
        f = Vector(facing).normalized()
        side = Vector((0, 1, 0)).cross(f).normalized()
        up = f.cross(side).normalized()
        rot = Matrix((side, up, f)).transposed()
        blob(bm, c, size, seg=12, rings=5, rot=rot, lump=0.12, seed=seed,
             shape=lambda d: (1.0 - 0.25 * max(0.0, d.y) * (1.0 - abs(d.z))) * (1.0 + 0.4 * max(0.0, -d.y) * max(0.0, d.z)))

    def back_shelves(bm):
        for i, (c, size, facing) in enumerate((
            ((0.36, 3.5, 0.5), (0.64, 0.15, 0.6), (0.25, 0.12, 1)), ((-0.24, 3.1, 0.5), (0.56, 0.14, 0.52), (-0.1, 0.06, 1)),
            ((-0.5, 3.8, 0.48), (0.52, 0.14, 0.52), (-0.4, 0.15, 1)), ((0.22, 2.72, 0.5), (0.48, 0.13, 0.44), (0.2, 0, 1)),
            ((0.66, 3.94, 0.28), (0.44, 0.13, 0.44), (0.5, 0.25, 0.8)), ((-0.7, 3.38, 0.4), (0.42, 0.13, 0.4), (-0.6, 0.1, 0.8)),
        )):
            shelf(bm, c, size, facing, 500 + 3 * i)

    def arm_shelves(s):
        def build(bm):
            for i, (c, size, facing) in enumerate((((1.92, 3.86, 0.0), (0.5, 0.15, 0.56), (1, 0.3, 0.05)),
                                                   ((1.96, 3.42, 0.18), (0.42, 0.14, 0.46), (1, 0.1, 0.3)),
                                                   ((1.94, 3.04, -0.12), (0.34, 0.12, 0.38), (1, 0.0, -0.3)))):
                shelf(bm, (c[0] * s, c[1], c[2]), size, (facing[0] * s, facing[1], facing[2]), 540 + 3 * i + 10 * s)
        return build

    def cap(bm):
        # The fungal mat the crown grows from, over the top and back of the head.
        blob(bm, (0, 5.1, 0.14), (0.76, 0.3, 0.76), seg=16, rings=8, lump=0.16, seed=560, power=3.0,
             shape=lambda d: 1.0 + 0.35 * max(0.0, d.z) * max(0.0, -d.y))

    def stalks(bm):
        for i, (start, base, axis, h, r) in enumerate(pods):
            mid = start.lerp(base, 0.5) + Vector((0, 0.04, 0))
            sweep(bm, spline([start - axis * 0.08, mid, base + axis * 0.04], n=3), lambda t: 0.1 - 0.02 * t, seg=5)
            # the pod's husk: a cup, open at the top
            lathe_on(bm, base, axis, [(0.0, 0.08), (0.12, r * 0.8), (h * 0.45, r), (h * 0.62, r * 0.94),
                                      (h * 0.62, r * 0.8), (h * 0.4, r * 0.7), (h * 0.3, 0.0)], seg=8, phase=i * 0.4)

    def petals(bm):
        # The husk split into three fleshy flaps peeled back from the spores.
        for i, (start, base, axis, h, r) in enumerate(pods):
            side = axis.orthogonal().normalized()
            for k in range(3):
                a = 2 * math.pi * k / 3 + i * 0.7
                o = (side * math.cos(a) + axis.cross(side) * math.sin(a)).normalized()
                up = (axis * 0.8 + o * 0.6).normalized()
                petal(bm, base + axis * (h * 0.55) + o * (r * 0.86), up, o, 0.36 + 0.08 * (k % 2), r * 1.5, bend=0.7,
                      cup=0.45, thick=0.04, seed=590 + 3 * i + k, nu=3, nv=3)

    def spores(bm):
        for i, (start, base, axis, h, r) in enumerate(pods):
            blob(bm, base + axis * (h * 0.78), (r * 0.92, r * 1.02, r * 0.92), seg=9, rings=6, lump=0.12,
                 seed=580 + i)

    def roots_leg(s):
        def build(bm):
            r = random.Random(600 + s)
            for k in range(4):
                a = 2 * math.pi * k / 4 + 0.5 + r.uniform(-0.3, 0.3)
                cx = 0.5 * s
                pts = []
                for i in range(6):
                    t = i / 5
                    ang = a + 1.6 * t
                    rad = 0.56 + 0.04 * math.sin(t * 9)
                    pts.append(Vector((cx + rad * math.cos(ang), 1.08 - 0.84 * t, -rad * math.sin(ang))))
                end = pts[-1]
                out = Vector((math.cos(a + 1.6), 0, -math.sin(a + 1.6)))
                pts += [end + out * 0.25 + Vector((0, -0.16, 0)), end + out * 0.55 + Vector((0, -0.2, 0))]
                pts[-1].y = max(pts[-1].y, 0.05)
                pts[-2].y = max(pts[-2].y, 0.08)
                sweep(bm, spline(pts, n=2), lambda t: 0.1 * (1.0 - 0.7 * t) + 0.012, seg=5, tip=True)
        return build

    def roots_arm(s):
        def build(bm):
            cx = 1.5 * s
            for k, ph in enumerate((0.8, 3.6)):
                pts = helix(cx, 0.0, 2.84, 2.1, 0.57, 1.2, phase=ph * s, per_turn=10, wobble=0.05, seed=620 + k + 2 * s)
                sweep(bm, pts, 0.075 - 0.015 * k, seg=5)
            for k, (a, ln) in enumerate(((0.6, 0.85), (3.2, 0.65), (4.8, 0.75))):
                ang = a * s
                p0 = Vector((cx + 0.58 * math.cos(ang), 2.16, -0.58 * math.sin(ang)))
                ctrl = [p0, p0 + Vector((0.03 * s, -ln * 0.5, 0.05)), p0 + Vector((0.0, -ln, -0.08))]
                sweep(bm, spline(ctrl, n=3), lambda t: 0.065 * (1.0 - t) + 0.008, seg=4, tip=True)
        return build

    spec = [
        ("Head_Cap", cap, "bm_root"),
        ("Head_Crown", petals, "bm_petal", 50),
        ("Head_Stalks", stalks, "bm_stalk"),
        ("Glow_Head", spores, "bm_glow"),
        ("UpperTorso_Shelves", back_shelves, "bm_shelf"),
        ("RightUpperArm_Shelves", arm_shelves(1), "bm_shelf"),
        ("LeftUpperArm_Shelves", arm_shelves(-1), "bm_shelf"),
        ("RightLowerArm_Roots", roots_arm(1), "bm_root"),
        ("LeftLowerArm_Roots", roots_arm(-1), "bm_root"),
        ("RightLowerLeg_Roots", roots_leg(1), "bm_root"),
        ("LeftLowerLeg_Roots", roots_leg(-1), "bm_root"),
    ]
    return gear("Boss_Bloom", col, spec)


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------

INFECTED_BUILDERS = {
    "Inf_Bloater": build_bloater,
    "Inf_Howler": build_howler,
    "Inf_Spitter": build_spitter,
    "Inf_Binder": build_binder,
    "Inf_Ripper": build_ripper,
    "Inf_Brute": build_brute,
    "Inf_Leech": build_leech,
    "Inf_Stalker": build_stalker,
    "Boss_Matriarch": build_matriarch,
    "Boss_Warden": build_warden,
    "Boss_Bloom": build_bloom,
}
# The enemy kind each set is for (Enemies.luau `Accessory`), for the review sheet.
INFECTED_KIND = {
    "Inf_Bloater": "Bloater", "Inf_Howler": "Howler", "Inf_Spitter": "Spitter", "Inf_Binder": "Binder",
    "Inf_Ripper": "Ripper", "Inf_Brute": "Brute", "Inf_Leech": "Leech", "Inf_Stalker": "Stalker",
    "Boss_Matriarch": "Matriarch", "Boss_Warden": "Warden", "Boss_Bloom": "Bloom",
}

props.BUILDERS.update(INFECTED_BUILDERS)
props.HAS_MARKERS.update(INFECTED_BUILDERS)

# The fantasy turn (docs/FANTASY.md): the Hollow's gear sets replace these (same names, plus Inf_Shambler,
# Inf_Runner and the dragon Boss_Dragon). Imported last so its builders win.
import hollow_grounded  # noqa: E402,F401
