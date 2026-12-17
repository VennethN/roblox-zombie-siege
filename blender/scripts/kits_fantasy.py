"""The six hero kits of the fantasy turn (docs/FANTASY.md), registered into props.BUILDERS.

Built like kits_grounded.py: modelled round the blocky R15 rest pose (feet at the origin, facing Blender +Y =
Roblox -Z), every piece named after the R15 part it sits on (`UpperTorso_Mantle`, `RightUpperArm_Pauldron`, ...),
glow pieces named exactly `Glow_<Part>` (one per body part), markers Grip (origin), Fwd and Up. The `Head`
piece covers the whole head (the game hides the avatar's face and hats under it); hands and feet stay bare.
Each kit has the plain sleeves `RightUpperArm`, `RightLowerArm`, `LeftUpperArm`, `LeftLowerArm` that the
first-person arms wear.

| Kit | Hero | Reads as |
| Kit_Breaker | Breaker | iron spectacle helm and mail, a fur mantle, huge layered pauldrons, a big belt and buckle |
| Kit_Ranger | Ranger | deep green hood and a ragged cloak, a quiver of arrows, leather bracers and soft boots |
| Kit_Knight | Knight | closed helm with a plume, bright plate, a blue tabard with the gold star of the shield |
| Kit_Arcanist | Arcanist | indigo robes, a deep cowl with a rune circlet, a stole and glowing rune bands |
| Kit_Cleric | Cleric | cream and gold vestments, a hood and veil, a gold sun on the chest, a burgundy stole |
| Kit_Gunslinger | Gunslinger | wide-brimmed hat with a feather, long leather coat, bandolier, twin holsters |

Coordinates are Roblox (x right, y up, z back; the face looks along -z) like common.PART_BOXES. Organic and
cloth shapes use infected_grounded.py's helpers with seeded noise, so two builds give the same files.
"""

import math
import random

import bmesh  # noqa: F401
from mathutils import Matrix, Vector

import common as C
import props
from infected_grounded import Blob, Lumps, blob, drape, lathe_on, opart, shell, sph, spike, spline, sweep, tatter
from kits_grounded import (belt_trousers, head_wrap, lower_sleeve, rb, rbox, rcyl, sheet_arc, shirt, strip_band,
                           trouser_lower, trouser_upper, upper_sleeve)
from props_grounded import FINISH_MATERIAL, add_finish, gpart, markers, torus

import heroes_fantasy  # noqa: F401  (registers the fantasy material keys)

for _name, _key, _rgb, _rough in (
    # Breaker: dark iron, brown leather, grey-brown fur, a dark red sash
    ("kb_leather", "leather", (0.32, 0.20, 0.12), 0.72), ("kb_leather_dark", "leather", (0.16, 0.11, 0.08), 0.75),
    ("kb_iron", "steel", (0.30, 0.305, 0.31), 0.45), ("kb_iron_edge", "steel", (0.50, 0.505, 0.51), 0.35),
    ("kb_fur", "fur", (0.55, 0.49, 0.40), 0.95), ("kb_fur_dark", "fur", (0.36, 0.30, 0.24), 0.95),
    ("kb_cloth", "cloth", (0.40, 0.14, 0.10), 0.9), ("kb_trousers", "cloth", (0.23, 0.20, 0.17), 0.92),
    ("kb_mail", "cloth", (0.31, 0.32, 0.33), 0.6), ("kb_bronze", "steel", (0.58, 0.42, 0.22), 0.35),
    ("kb_shadow", "cloth", (0.07, 0.06, 0.055), 0.95),
    # Ranger: forest green hood and cloak, brown leather, oatmeal and tan cloth
    ("kr_hood", "cloth", (0.19, 0.27, 0.17), 0.95), ("kr_cloak", "cloth", (0.16, 0.23, 0.14), 0.95),
    ("kr_jerkin", "leather", (0.38, 0.25, 0.14), 0.72), ("kr_shirt", "cloth", (0.44, 0.41, 0.32), 0.92),
    ("kr_trousers", "cloth", (0.38, 0.33, 0.24), 0.92), ("kr_leather", "leather", (0.24, 0.15, 0.09), 0.75),
    ("kr_scarf", "cloth", (0.31, 0.30, 0.24), 0.95), ("kr_wrap", "cloth", (0.10, 0.11, 0.09), 0.95),
    ("kr_fletch", "cloth", (0.64, 0.60, 0.53), 0.9), ("kr_brass", "steel", (0.66, 0.50, 0.25), 0.35),
    # Knight: bright plate, mail, a blue tabard with gold
    ("kk_steel", "steel", (0.66, 0.67, 0.68), 0.28), ("kk_steel_dark", "steel", (0.36, 0.37, 0.38), 0.4),
    ("kk_mail", "cloth", (0.40, 0.41, 0.42), 0.6), ("kk_tabard", "cloth", (0.14, 0.21, 0.37), 0.85),
    ("kk_gold", "steel", (0.80, 0.62, 0.28), 0.3), ("kk_leather", "leather", (0.20, 0.13, 0.08), 0.75),
    ("kk_padding", "cloth", (0.07, 0.07, 0.08), 0.95), ("kk_plume", "cloth", (0.88, 0.86, 0.80), 0.9),
    # Arcanist: indigo robes, bronze trim, a wine stole, cyan runes
    ("ka_robe", "cloth", (0.19, 0.18, 0.36), 0.9), ("ka_robe_dark", "cloth", (0.11, 0.105, 0.21), 0.92),
    ("ka_trim", "steel", (0.68, 0.52, 0.27), 0.35), ("ka_stole", "cloth", (0.38, 0.13, 0.22), 0.88),
    ("ka_shadow", "cloth", (0.04, 0.04, 0.06), 0.95), ("ka_leather", "leather", (0.24, 0.15, 0.10), 0.75),
    ("ka_parchment", "paint", (0.82, 0.76, 0.62), 0.85), ("ka_glow", "glow", (0.48, 0.86, 1.0), 0.4),
    # Cleric: cream vestments, gold, burgundy stole, mail
    ("kc_vest", "cloth", (0.86, 0.82, 0.71), 0.9), ("kc_vest_shade", "cloth", (0.72, 0.67, 0.56), 0.92),
    ("kc_gold", "steel", (0.82, 0.64, 0.30), 0.3), ("kc_stole", "cloth", (0.42, 0.11, 0.13), 0.88),
    ("kc_mail", "cloth", (0.40, 0.41, 0.42), 0.6), ("kc_leather", "leather", (0.30, 0.20, 0.12), 0.72),
    ("kc_glow", "glow", (1.0, 0.86, 0.52), 0.4), ("kc_shadow", "cloth", (0.13, 0.11, 0.09), 0.95),
    # Gunslinger: brown leather coat, oxblood waistcoat, felt hat, brass
    ("kg_coat", "leather", (0.27, 0.17, 0.10), 0.7), ("kg_coat_dark", "leather", (0.17, 0.11, 0.075), 0.75),
    ("kg_vest", "cloth", (0.38, 0.13, 0.10), 0.85), ("kg_shirt", "cloth", (0.78, 0.72, 0.60), 0.9),
    ("kg_hat", "cloth", (0.16, 0.13, 0.11), 0.95), ("kg_band", "leather", (0.32, 0.21, 0.12), 0.7),
    ("kg_bandana", "cloth", (0.46, 0.17, 0.12), 0.9), ("kg_brass", "steel", (0.72, 0.55, 0.27), 0.35),
    ("kg_paper", "cloth", (0.82, 0.77, 0.64), 0.9), ("kg_trousers", "cloth", (0.21, 0.19, 0.18), 0.92),
    ("kg_boots", "leather", (0.13, 0.09, 0.07), 0.7), ("kg_feather", "cloth", (0.70, 0.30, 0.18), 0.9),
    ("kg_horn", "leather", (0.55, 0.45, 0.30), 0.5),
):
    add_finish(_name, _key, _rgb, _rough)
FINISH_MATERIAL.setdefault("ka_parchment", "Plaster")
FINISH_MATERIAL.setdefault("kg_horn", "Limestone")

KIT_PARTS = tuple(p for p in C.PARTS if not p.endswith("Hand") and not p.endswith("Foot"))
SOFT = 60          # smoothing angle for cloth and fur (degrees)
SIDES = (("Right", 1), ("Left", -1))


# ---------------------------------------------------------------------------
# Helpers (Roblox coordinates)
# ---------------------------------------------------------------------------

def kit(name, col, spec):
    """spec: [(piece, build, finish[, smoothing angle])]; hard-surface pieces without an angle."""
    objs = []
    for item in spec:
        piece, build, finish = item[:3]
        base = piece[5:] if piece.startswith("Glow_") else piece.split("_")[0]
        assert base in KIT_PARTS, piece
        assert not piece.startswith("Glow_") or piece[5:] in KIT_PARTS, piece
        full = "Kit_%s__%s" % (name, piece)
        if len(item) > 3:
            objs.append(opart(full, build, finish, col, item[3]))
        else:
            objs.append(gpart(full, build, finish, col))
    names = [o.name.split("__", 1)[1] for o in objs]
    assert len(names) == len(set(names)), names
    return objs + markers("Kit_" + name, col)


def shell_on(bm, c, radii, lat0, lat1, lon0, lon1, thick, power=3.0, nu=12, nv=5, edge=None, lump=0.0, seed=0):
    surf = Blob(c, radii, power=power, lump=lump, seed=seed)
    shell(bm, surf, lat0, lat1, lon0, lon1, thick, nu=nu, nv=nv, edge=edge)
    return surf


def rim_on(bm, surf, lat, lon0, lon1, r, n=14, out=0.0, seg=5):
    """A rolled edge (thin tube) along a latitude of a surface."""
    pts = [surf.at(sph(lat, lon0 + (lon1 - lon0) * i / n), out) for i in range(n + 1)]
    sweep(bm, pts, r, seg=seg)


def rivet_on(bm, surf, lat, lon, r=0.035, out=0.0):
    d = sph(lat, lon)
    n = surf.normal(d)
    p = surf.at(d, out)
    lathe_on(bm, p - n * 0.01, n, [(0.0, r), (0.018, r * 0.9), (0.032, r * 0.45), (0.036, 0.0)], seg=6)


def side_lon(lon, s):
    """Mirror a longitude for the left side (s = -1)."""
    return lon if s > 0 else 180.0 - lon


def lumpy_roll(bm, pts, radius, lump, seed, seg=10, freq=3.2):
    """Fur: a tube along a Roblox path whose radius is lumpy (deterministic noise)."""
    noise = Lumps(seed, freq)
    pts = [Vector(p) for p in pts]
    n = len(pts)
    from infected_grounded import frames
    fr = frames(pts)
    rings = []
    for i, p in enumerate(pts):
        T, N, B = fr[i]
        r0 = radius(i / (n - 1)) if callable(radius) else radius
        ring = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            d = N * math.cos(a) + B * math.sin(a)
            rr = r0 * (1.0 + lump * noise(p + d * r0))
            ring.append(bm.verts.new(rb(p + d * rr)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def fur_tufts(bm, pts, radius, count, seed, length=0.22, down=0.6):
    """Locks of fur hanging off a roll: short bent cones pointing out and down."""
    r = random.Random(seed)
    path = [Vector(p) for p in pts]
    for k in range(count):
        t = (k + r.uniform(0.2, 0.8)) / count
        i = min(len(path) - 2, int(t * (len(path) - 1)))
        p = path[i].lerp(path[i + 1], t * (len(path) - 1) - i)
        a = r.uniform(0, 2 * math.pi)
        out = Vector((math.cos(a), -abs(math.sin(a)) * 0.5, math.sin(a))).normalized()
        base = p + out * radius * 0.8
        tip = base + (out * 0.5 + Vector((0, -down, 0))).normalized() * length * r.uniform(0.7, 1.2)
        spike(bm, base, tip, 0.07 * r.uniform(0.8, 1.2), seg=5, n=3, bend=(0, -0.03, 0))


def ring_path(cx, cy, cz, rx_, rz_, n=16, y_wave=0.0):
    return [Vector((cx + rx_ * math.cos(2 * math.pi * i / n), cy + y_wave * math.sin(4 * math.pi * i / n),
                    cz - rz_ * math.sin(2 * math.pi * i / n))) for i in range(n + 1)]


def closed_roll(bm, pts, radius, lump, seed, seg=8):
    """A closed lumpy ring (fur cuff, rolled cloth)."""
    noise = Lumps(seed, 3.0)
    from infected_grounded import frames
    path = [Vector(p) for p in pts[:-1]]
    n = len(path)
    fr = frames(path + [path[0]])
    rings = []
    for i, p in enumerate(path):
        T, N, B = fr[i]
        ring = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            d = N * math.cos(a) + B * math.sin(a)
            rr = radius * (1.0 + lump * noise(p + d * radius))
            ring.append(bm.verts.new(rb(p + d * rr)))
        rings.append(ring)
    for i in range(n):
        a, b = rings[i], rings[(i + 1) % n]
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((a[j], a[k], b[k], b[j]))


def disc_facing(bm, c, normal, r, depth, seg=16):
    c, n = Vector(c), Vector(normal).normalized()
    lathe_on(bm, c, n, [(0.0, r), (depth, r), (depth * 1.15, r * 0.9)], seg=seg)


def sun_symbol(bm, c, normal, r, rays=12, depth=0.04):
    """A sun disc with rays standing proud of a surface facing `normal` (Roblox)."""
    c, n = Vector(c), Vector(normal).normalized()
    disc_facing(bm, c, n, r * 0.45, depth, seg=16)
    a = n.orthogonal().normalized()
    b = n.cross(a)
    for k in range(rays):
        ang = 2 * math.pi * k / rays
        d = a * math.cos(ang) + b * math.sin(ang)
        ln = r if k % 2 == 0 else r * 0.75
        base = c + d * r * 0.42 + n * depth * 0.5
        tip = c + d * ln + n * depth * 0.5
        sweep(bm, [base, tip], lambda t: 0.05 * r / 0.3 * (1 - 0.85 * t), seg=4, tip=True)


def glyph_strip(bm, c, right, up, normal, size, index, depth=0.014):
    """A rune glyph (heroes_fantasy.RUNES) on a surface, in Roblox coordinates."""
    from heroes_fantasy import rune
    rune(bm, index, rb(c), rb(right), rb(up), rb(normal), size, width=size * 0.14, depth=depth)


def hood_surface(c=(0, 4.62, 0.03), radii=(0.86, 0.88, 0.88), point=0.55, seed=0, lump=0.02, power=3.4):
    """A hood round a head in a 1.3-stud wrap: square enough (power 3.4) that the wrap's corners stay inside;
    `point` pulls the back of the crown into a tip."""
    tipdir = Vector((0, 0.62, 0.78)).normalized()
    return Blob(c, radii, power=power, lump=lump, seed=seed,
                shape=lambda d: 1.0 + point * max(0.0, d.dot(tipdir)) ** 5)


def deep_hood(bm, surf, opening=(52, 128), lat_low=-58, brow=(30, 89), thick=0.06, rag=None):
    """A hood round the head on `surf`: everything but the face opening (longitudes opening[0]..[1]) from
    lat_low up, plus the brow over the opening."""
    lo, hi = opening
    shell(bm, surf, lat_low, 89, hi, lo + 360, thick, nu=18, nv=8, edge=rag)
    shell(bm, surf, brow[0], brow[1], lo - 6, hi + 6, thick, nu=8, nv=4,
          edge=lambda u: -6 * math.sin(u * math.pi) ** 2)


def limb_set(spec, upper_fin, lower_fin, thigh_fin, shin_fin, bulk=0.0, cuff=True, legs=True, arms=True):
    for side, s in SIDES:
        if arms:
            spec.append((side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, bulk), upper_fin))
            spec.append((side + "LowerArm", lambda bm, s=s: lower_sleeve(bm, s, bulk, cuff), lower_fin))
        if legs:
            spec.append((side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, bulk), thigh_fin))
            spec.append((side + "LowerLeg", lambda bm, s=s: trouser_lower(bm, s, bulk), shin_fin))


def boot(bm, s, top=1.05, flare=0.06, fold=True):
    """Boot shaft over the shin (the foot stays the avatar's): a rounded box from the ankle to `top`."""
    h = top - 0.3
    rbox(bm, (0.515 * s, 0.3 + h / 2, 0), (1.08 + flare, h, 1.1 + flare), 0.08, seg=2)
    if fold:
        rbox(bm, (0.515 * s, top - 0.06, 0), (1.16 + flare, 0.16, 1.18 + flare), 0.06, seg=2)


def strap_round(bm, x, y, w, d, h=0.07, t=0.03):
    """A strap round a limb (hollow rectangle) centred on (x, y): four plain bars (no bevel: they're thin)."""
    for dz in (-d / 2, d / 2):
        rbox(bm, (x, y, dz), (w + t, h, t), 0.0)
    for dx in (-w / 2, w / 2):
        rbox(bm, (x + dx, y, 0), (t, h, d - t), 0.0)


# ---------------------------------------------------------------------------
# Kit_Breaker
# ---------------------------------------------------------------------------

def build_breaker(col):
    helm_surf = Blob((0, 4.66, 0.0), (0.86, 0.86, 0.86), power=3.6)

    def helm(bm):
        shell(bm, helm_surf, 12, 89, 0, 360, 0.07, nu=16, nv=5)
        for k in range(4):                                               # spangen ribs
            lon = 45 + 90 * k
            pts = [helm_surf.at(sph(lat, lon), 0.015) for lat in (12, 35, 58, 80)]
            sweep(bm, pts, 0.035, seg=5)
        rim_on(bm, helm_surf, 12, 0, 360, 0.045, n=20, out=0.02)        # brow band
        # spectacle guard: two eye rings joined by a nasal
        for s in (1, -1):
            torus(bm, rb((0.25 * s, 4.7, -0.8)), 0.17, 0.035, seg=12, rseg=4, axis="Y")
        rbox(bm, (0, 4.64, -0.82), (0.1, 0.46, 0.06), 0.02)
        for s in (1, -1):                                                # cheek plates
            sheet_arc(bm, 0, 0.02, 0.8, side_lon(5, s) if s > 0 else 135, side_lon(45, s) if s > 0 else 175, 4.12, 4.64,
                      thick=0.06, n=5)

    def aventail(bm):
        # mail hanging from the helm round the sides and back, onto the shoulders
        profile = [(1.0, 4.78), (1.02, 4.4), (1.08, 4.15), (1.2, 3.98)]
        drape(bm, 0.0, 0.02, 0.84, 0.84, profile, 150, 390, 16, 0.04, power=3.2)

    def wrap(bm):
        head_wrap(bm, 1.3, 0.12)

    def jerkin(bm):
        shirt(bm, collar=False, bulk=0.06)

    torso_surf = Blob((0, 3.2, -0.02), (0.99, 0.84, 0.66), power=3.2)
    back_surf = Blob((0, 3.25, 0.02), (0.99, 0.82, 0.64), power=3.2)

    def plates(bm):
        shell(bm, torso_surf, -52, 66, 30, 150, 0.07, nu=10, nv=4)
        shell(bm, back_surf, -52, 66, 210, 330, 0.07, nu=8, nv=3)
        for k in range(3):                                               # plackart lames over the belly
            surf = Blob((0, 2.74 - 0.13 * k, -0.04), (0.92 - 0.02 * k, 0.2, 0.66), power=3.0)
            shell(bm, surf, -55, 55, 35, 145, 0.06, nu=10, nv=2)

    def plate_trim(bm):
        rim_on(bm, torso_surf, 66, 30, 150, 0.035, n=12, out=0.01)
        rim_on(bm, back_surf, 66, 210, 330, 0.035, n=12, out=0.01)
        for lat, lon in ((40, 50), (40, 130), (40, 230), (40, 310)):
            rivet_on(bm, torso_surf if lon < 180 else back_surf, lat, lon, 0.04)

    mantle = [Vector(p) for p in ((0.62, 3.56, -0.62), (0.74, 3.92, -0.48), (0.82, 4.1, -0.05), (0.66, 4.06, 0.42),
                                  (0.0, 4.0, 0.62), (-0.66, 4.06, 0.42), (-0.82, 4.1, -0.05), (-0.74, 3.92, -0.48),
                                  (-0.62, 3.56, -0.62))]
    mantle_pts = spline(mantle, n=3)

    def fur(bm):
        lumpy_roll(bm, mantle_pts, lambda t: 0.33 + 0.07 * math.sin(math.pi * t), 0.22, 11, seg=8)
        fur_tufts(bm, mantle_pts, 0.33, 16, 12, length=0.28)
        # a pelt down the back
        drape(bm, 0.0, 0.42, 0.62, 0.22, [(1.0, 4.0), (1.05, 3.5), (1.0, 3.0), (0.9, 2.7)], 200, 340, 10, 0.06,
              hem=tatter(13, 0.25, n=8))

    def strap(bm):
        # baldric across the chest from the left shoulder to the right hip (for the greatsword on the back)
        a = Vector((-0.62, 3.98, -0.66))
        b = Vector((0.75, 2.55, -0.7))
        sweep(bm, [a, a.lerp(b, 0.5) + Vector((0, 0, -0.04)), b], 0.09, seg=4, flat=0.25, up=(0, 0, -1))
        a2, b2 = Vector((-0.62, 3.98, 0.66)), Vector((0.75, 2.55, 0.68))
        sweep(bm, [a2, a2.lerp(b2, 0.5) + Vector((0, 0, 0.04)), b2], 0.09, seg=4, flat=0.25, up=(0, 0, 1))

    def buckle_bits(bm):
        rbox(bm, (0, 2.24, -0.71), (0.56, 0.44, 0.07), 0.04)            # the great buckle plate
        rbox(bm, (0.06, 3.27, -0.79), (0.2, 0.2, 0.05), 0.02)           # baldric buckle
        for s in (1, -1):
            rbox(bm, (0.7 * s, 2.24, -0.66), (0.08, 0.3, 0.04), 0.015)  # belt studs
            rbox(bm, (1.05 * s, 2.24, 0.0), (0.05, 0.3, 0.08), 0.015)

    def belt(bm):
        belt_trousers(bm, bulk=0.06)
        strip_band(bm, 2.24, 0.42, 2.26, 1.3, t=0.07, bev=0.025)

    def belt_gear(bm):
        rbox(bm, (0, 2.24, -0.66), (0.4, 0.3, 0.05), 0.04)              # buckle frame (iron)
        for s in (1, -1):                                                # side pouches and tassets
            rbox(bm, (0.88 * s, 2.08, -0.4), (0.3, 0.36, 0.26), 0.06)
        rbox(bm, (-0.7, 2.06, 0.5), (0.4, 0.34, 0.24), 0.06)

    def tasset(s):
        def build(bm):
            for k in range(3):
                y = 2.0 - 0.17 * k
                c = (0.86 * s + 0.04 * s * k, y, -0.12)
                rbox(bm, c, (0.38, 0.2, 0.86), 0.05,
                     rot=Matrix.Rotation(math.radians(-8 * s), 4, "Y") @ Matrix.Rotation(math.radians(-14 * s), 4, "Y"))
        return build

    def pauldron(s):
        def build(bm):
            for k, (c, rad, lat0, lat1, lons, th) in enumerate((
                ((1.55 * s, 3.8, 0.0), (0.76, 0.6, 0.78), 25, 89, 150, 0.08),
                ((1.6 * s, 3.66, 0.0), (0.82, 0.62, 0.84), -2, 38, 125, 0.075),
                ((1.63 * s, 3.52, 0.0), (0.84, 0.62, 0.86), -28, 8, 100, 0.07),
            )):
                surf = Blob(c, rad, power=2.4)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                shell(bm, surf, lat0, lat1, lon0, lon1, th, nu=10, nv=3)
        return build

    def pauldron_trim(s):
        def build(bm):
            for k, (c, rad, lat, lons) in enumerate((((1.55 * s, 3.8, 0.0), (0.76, 0.6, 0.78), 25, 150),
                                                     ((1.6 * s, 3.66, 0.0), (0.82, 0.62, 0.84), -2, 125),
                                                     ((1.63 * s, 3.52, 0.0), (0.84, 0.62, 0.86), -28, 100))):
                surf = Blob(c, rad, power=2.4)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                rim_on(bm, surf, lat, lon0, lon1, 0.03, n=10, out=0.005)
                if k == 0:
                    for lon in (-50, 0, 50):
                        rivet_on(bm, surf, lat + 12, lon if s > 0 else 180 - lon, 0.04)
        return build

    def bracer(s):
        def build(bm):
            surf = Blob((1.5 * s, 2.42, 0.0), (0.6, 0.44, 0.6), power=3.0)
            lon0, lon1 = (-150, 150) if s > 0 else (30, 330)
            shell(bm, surf, -60, 55, lon0, lon1, 0.06, nu=14, nv=4)
        return build

    def bracer_straps(s):
        def build(bm):
            for y in (2.2, 2.62):
                strap_round(bm, 1.5 * s, y, 1.22, 1.22, h=0.08)
        return build

    def greave(s):
        def build(bm):
            x = 0.515 * s
            rbox(bm, (x, 0.66, -0.5), (0.86, 0.62, 0.16), 0.06, seg=2)          # shin plate over the boot
            rbox(bm, (x, 0.98, -0.56), (0.66, 0.08, 0.1), 0.03)
            rbox(bm, (x, 1.17, -0.55), (0.62, 0.34, 0.2), 0.08, seg=2)           # knee cop
        return build

    def boot_fur(s):
        def build(bm):
            pts = ring_path(0.515 * s, 1.0, 0.0, 0.6, 0.6, n=16, y_wave=0.03)
            closed_roll(bm, pts, 0.13, 0.3, 30 + s, seg=8)
        return build

    spec = [
        ("Head", wrap, "kb_shadow"),
        ("Head_Helm", helm, "kb_iron"),
        ("Head_Aventail", aventail, "kb_mail", SOFT),
        ("UpperTorso", jerkin, "kb_leather"),
        ("UpperTorso_Plate", plates, "kb_iron"),
        ("UpperTorso_Trim", plate_trim, "kb_iron_edge"),
        ("UpperTorso_Mantle", fur, "kb_fur", 80),
        ("UpperTorso_Baldric", strap, "kb_leather_dark"),
        ("UpperTorso_Buckle", buckle_bits, "kb_bronze"),
        ("LowerTorso", belt, "kb_leather_dark"),
        ("LowerTorso_Gear", belt_gear, "kb_iron"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, 0.06), "kb_leather"),
            (side + "UpperArm_Pauldron", pauldron(s), "kb_iron"),
            (side + "UpperArm_Trim", pauldron_trim(s), "kb_iron_edge"),
            (side + "LowerArm", lambda bm, s=s: lower_sleeve(bm, s, 0.04, True), "kb_leather"),
            (side + "LowerArm_Bracer", bracer(s), "kb_iron"),
            (side + "LowerArm_Straps", bracer_straps(s), "kb_leather_dark"),
            (side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, 0.04), "kb_trousers"),
            (side + "UpperLeg_Tasset", tasset(s), "kb_iron"),
            (side + "LowerLeg", lambda bm, s=s: boot(bm, s, 1.04, 0.04), "kb_leather_dark"),
            (side + "LowerLeg_Greave", greave(s), "kb_iron"),
            (side + "LowerLeg_Fur", boot_fur(s), "kb_fur_dark", 80),
        ]
    spec.append(("LowerTorso_Sash", lambda bm: (rbox(bm, (-0.62, 1.86, -0.6), (0.26, 0.6, 0.05), 0.02),
                                                rbox(bm, (-0.62, 2.26, -0.66), (0.34, 0.2, 0.08), 0.03)), "kb_cloth"))
    return kit("Breaker", col, spec)


# ---------------------------------------------------------------------------
# Kit_Ranger
# ---------------------------------------------------------------------------

def build_ranger(col):
    hood_s = hood_surface(seed=40, point=0.75)

    def hood(bm):
        deep_hood(bm, hood_s, opening=(54, 126), lat_low=-60, brow=(26, 89), thick=0.06)
        # the hood's cowl falls onto the shoulders
        drape(bm, 0.0, 0.05, 0.78, 0.74, [(1.0, 4.16), (1.14, 4.02), (1.32, 3.9)], 140, 400, 18, 0.05, power=3.0)

    def scarf(bm):
        head_wrap(bm, 1.28, 0.2)

    def mask(bm):
        rbox(bm, (0, 4.3, -0.62), (1.08, 0.52, 0.16), 0.08, seg=2)            # scarf over the mouth and nose
        rbox(bm, (0.0, 4.05, -0.52), (1.24, 0.24, 0.42), 0.1)

    def jerkin(bm):
        shirt(bm, collar=False, bulk=0.04)
        rbox(bm, (0, 3.25, -0.585), (0.06, 1.4, 0.04), 0.01)                 # laced front
        for y in (2.75, 3.05, 3.35, 3.65):
            rbox(bm, (0.0, y, -0.6), (0.24, 0.03, 0.03), 0.008)

    cloak_profile = [(0.9, 4.0), (1.0, 3.7), (1.02, 3.2), (1.05, 2.6), (1.08, 2.1), (1.1, 1.72)]

    def mantle(bm):
        # a short hooded cape over the shoulders, round the torso (boxy enough to cover the jerkin's corners)
        drape(bm, 0.0, 0.02, 1.1, 0.62, [(0.55, 4.14), (0.82, 4.07), (1.0, 3.96), (1.05, 3.72), (1.08, 3.46)], 0, 360,
              28, 0.05, hem=tatter(42, 0.2, n=14), power=8.0)

    def cloak(bm):
        drape(bm, 0.0, 0.08, 1.0, 0.62, cloak_profile, 196, 344, 16, 0.05, hem=tatter(41, 0.32, n=10), power=3.0)

    # quiver on the back, its mouth over the right shoulder
    q_top, q_bot = Vector((0.55, 4.25, 0.78)), Vector((-0.45, 2.55, 0.74))

    def quiver(bm):
        d = (q_top - q_bot)
        lathe_on(bm, q_bot, d, [(0.0, 0.16), (0.04, 0.2), (d.length - 0.1, 0.22), (d.length, 0.24)], seg=10,
                 squash=(1.0, 0.75))
        # strap across the chest from the right shoulder to the left hip
        a, b = Vector((0.62, 3.98, -0.62)), Vector((-0.78, 2.6, -0.66))
        sweep(bm, [a, a.lerp(b, 0.5) + Vector((0, 0, -0.04)), b], 0.08, seg=4, flat=0.25, up=(0, 0, -1))
        sweep(bm, [Vector((0.62, 3.98, -0.62)), Vector((0.66, 4.1, 0.0)), q_top - (q_top - q_bot).normalized() * 0.25],
              0.07, seg=4, flat=0.3)

    def fletchings(bm):
        r = random.Random(44)
        axis = (q_top - q_bot).normalized()
        a = axis.orthogonal().normalized()
        b = axis.cross(a)
        for k in range(7):
            ang = 2 * math.pi * k / 7 + r.uniform(-0.3, 0.3)
            rr = 0.11 * r.uniform(0.3, 1.0)
            base = q_top + a * math.cos(ang) * rr + b * math.sin(ang) * rr * 0.75
            tip = base + axis * r.uniform(0.32, 0.46) + a * r.uniform(-0.05, 0.05)
            sweep(bm, [base, tip], lambda t: 0.05 + 0.025 * math.sin(math.pi * t), seg=4, flat=0.25)

    def quiver_bits(bm):
        for t in (0.15, 0.85):
            p = q_bot.lerp(q_top, t)
            lathe_on(bm, p, q_top - q_bot, [(-0.03, 0.235), (0.03, 0.235)], seg=10, squash=(1.0, 0.75))

    def bracer(s, big):
        def build(bm):
            x = 1.5 * s
            g = 0.08 if big else 0.0
            rbox(bm, (x, 2.44, 0.0), (1.1 + g, 0.6 + g, 1.1 + g), 0.12, seg=2)
            rbox(bm, (x + 0.58 * s, 2.44, 0.0), (0.06, 0.5, 0.5 + g), 0.03)   # laced seam on the outside
        return build

    def bracer_straps(s, big):
        def build(bm):
            g = 0.08 if big else 0.0
            for y in (2.27 - g / 2, 2.61 + g / 2):
                strap_round(bm, 1.5 * s, y, 1.15 + g, 1.15 + g, h=0.05, t=0.02)
        return build

    def belt(bm):
        belt_trousers(bm, bulk=0.02)
        strip_band(bm, 2.3, 0.14, 2.14, 1.16, t=0.04, bev=0.015)

    def belt_gear(bm):
        rbox(bm, (0.0, 2.3, -0.6), (0.16, 0.18, 0.04), 0.015)
        rbox(bm, (-0.82, 2.08, -0.42), (0.32, 0.36, 0.26), 0.06)             # pouch
        # knife sheath on the right hip, angled back
        rbox(bm, (0.9, 1.9, 0.12), (0.12, 0.7, 0.2), 0.04, rot=Matrix.Rotation(math.radians(18), 4, "X"))

    def boots(s):
        def build(bm):
            boot(bm, s, 1.12, 0.06, fold=True)
        return build

    def boot_wraps(s):
        def build(bm):
            strap_round(bm, 0.515 * s, 0.62, 1.17, 1.19, h=0.07, t=0.02)
        return build

    spec = [
        ("Head", scarf, "kr_wrap"),
        ("Head_Hood", hood, "kr_hood", SOFT),
        ("Head_Mask", mask, "kr_scarf", SOFT),
        ("UpperTorso", jerkin, "kr_jerkin"),
        ("UpperTorso_Cloak", cloak, "kr_cloak", SOFT),
        ("UpperTorso_Mantle", mantle, "kr_hood", SOFT),
        ("UpperTorso_Quiver", quiver, "kr_leather"),
        ("UpperTorso_Fletching", fletchings, "kr_fletch"),
        ("UpperTorso_Fittings", quiver_bits, "kr_brass"),
        ("LowerTorso", belt, "kr_leather"),
        ("LowerTorso_Gear", belt_gear, "kr_leather"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, 0.02), "kr_shirt"),
            (side + "LowerArm", lambda bm, s=s: lower_sleeve(bm, s, 0.0, False), "kr_shirt"),
            (side + "LowerArm_Bracer", bracer(s, s < 0), "kr_leather"),
            (side + "LowerArm_Straps", bracer_straps(s, s < 0), "kr_brass"),
            (side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, 0.02), "kr_trousers"),
            (side + "LowerLeg", boots(s), "kr_leather"),
            (side + "LowerLeg_Wraps", boot_wraps(s), "kr_scarf"),
        ]
    return kit("Ranger", col, spec)


# ---------------------------------------------------------------------------
# Kit_Knight
# ---------------------------------------------------------------------------

def build_knight(col):
    visor_surf = Blob((0, 4.6, -0.02), (0.88, 0.9, 0.88), power=3.4, shape=lambda d: 1.0 + 0.16 * max(0.0, -d.z) ** 3)
    helm_surf = Blob((0, 4.64, 0.02), (0.84, 0.86, 0.84), power=3.6)

    def helm(bm):
        # skull and back down to the neck; the visor closes the front
        shell(bm, helm_surf, -40, 89, 140, 400, 0.07, nu=16, nv=6)
        shell(bm, helm_surf, 30, 89, 30, 150, 0.07, nu=8, nv=3)
        shell(bm, visor_surf, -38, 8, 36, 144, 0.06, nu=12, nv=4)             # lower visor, below the eye slit
        shell(bm, visor_surf, 17, 32, 36, 144, 0.06, nu=12, nv=2)             # brow of the visor above the slit
        rim_on(bm, helm_surf, 30, 30, 150, 0.03, n=10, out=0.01)
        for s in (1, -1):                                                     # visor pivots
            p = helm_surf.at(sph(12, side_lon(8, s)), 0.02)
            lathe_on(bm, p, Vector((s, 0, 0)), [(0.0, 0.08), (0.04, 0.08), (0.06, 0.04)], seg=8)

    def vents(bm):
        for k in range(5):                                                    # breaths on the right of the visor
            d = sph(-18, 80 - 7 * k)
            p = visor_surf.at(d, 0.004)
            n = visor_surf.normal(d)
            lathe_on(bm, p - n * 0.01, n, [(0.0, 0.03), (0.016, 0.03)], seg=6, squash=(1.0, 2.2))

    def plume(bm):
        r = random.Random(50)
        for k in range(9):
            base = Vector((r.uniform(-0.08, 0.08), 5.44, -0.05 + 0.05 * k))
            ctrl = [base, base + Vector((0, 0.34, 0.12)), base + Vector((0, 0.3, 0.5 + 0.03 * k)),
                    base + Vector((r.uniform(-0.12, 0.12), -0.05, 0.85 + 0.05 * k))]
            sweep(bm, spline(ctrl, n=3), lambda t: 0.1 * (1 - 0.55 * t) + 0.03 * math.sin(math.pi * t), seg=5,
                  flat=0.5, up=(1, 0, 0))

    def coif(bm):
        head_wrap(bm, 1.3, 0.12)

    def gambeson(bm):
        shirt(bm, collar=False, bulk=0.02)

    breast = Blob((0, 3.3, -0.03), (0.97, 0.78, 0.68), power=3.0, shape=lambda d: 1.0 + 0.08 * max(0.0, -d.z) ** 2)
    back = Blob((0, 3.3, 0.02), (0.97, 0.78, 0.64), power=3.0)

    def plate(bm):
        shell(bm, breast, -40, 64, 26, 154, 0.07, nu=12, nv=4)
        shell(bm, back, -40, 64, 206, 334, 0.07, nu=10, nv=4)
        lathe_on(bm, Vector((0, 4.32, 0)), Vector((0, -1, 0)), [(0.0, 0.62), (0.08, 0.7), (0.26, 0.8)], seg=16,
                 squash=(1.15, 0.95))                                          # gorget

    def plate_trim(bm):
        rim_on(bm, breast, 64, 26, 154, 0.03, n=12, out=0.01)
        pts = [breast.at(sph(lat, 90), 0.012) for lat in (-36, -10, 20, 50)]   # the breastplate's ridge
        sweep(bm, pts, 0.03, seg=4)

    tab_f = Blob((0, 3.12, -0.02), (0.66, 0.9, 0.76), power=3.4, shape=lambda d: 1.0 + 0.06 * max(0.0, -d.z) ** 2)
    tab_b = Blob((0, 3.12, 0.02), (0.66, 0.9, 0.72), power=3.4)

    def tabard(bm):
        # a surcoat over the plate, front and back, from the gorget to the belt
        shell(bm, tab_f, -62, 58, 48, 132, 0.035, nu=8, nv=6)
        shell(bm, tab_b, -62, 58, 228, 312, 0.035, nu=8, nv=6)

    def tabard_device(bm):
        # the shield's star on the chest, smaller, and a gold border down both edges of the surcoat
        for s in (1, -1):
            pts = [tab_f.at(sph(lat, 90 - 40 * s), 0.01) for lat in (-60, -30, 0, 30, 56)]
            sweep(bm, pts, 0.028, seg=4)
        c = Vector((0, 3.05, -0.83))
        n = 16
        radius = [0.3 if i % 4 == 0 else (0.19 if i % 2 == 0 else 0.07) for i in range(n)]
        ring = [c + Vector((radius[i] * math.cos(math.pi / 2 + 2 * math.pi * i / n),
                            radius[i] * 1.08 * math.sin(math.pi / 2 + 2 * math.pi * i / n), 0.0)) for i in range(n)]
        from heroes_fantasy import fan_plate
        fan_plate(bm, rb(c), [rb(q) for q in ring], rb((0, 0, -0.025)) - rb((0, 0, 0)))

    def skirt_tabard(bm):
        for z, lo in ((-0.66, 1.52), (0.66, 1.58)):
            top = 2.32
            rbox(bm, (0, (top + lo) / 2, z), (1.06, top - lo, 0.05), 0.02)

    def skirt_trim(bm):
        for z, lo in ((-0.69, 1.52), (0.69, 1.58)):
            rbox(bm, (0, lo + 0.05, z), (1.08, 0.05, 0.03), 0.01)
            for x in (-0.52, 0.52):
                rbox(bm, (x, (2.32 + lo) / 2, z), (0.04, 2.32 - lo, 0.03), 0.01)

    def mail_skirt(bm):
        belt_trousers(bm, bulk=0.04)
        drape(bm, 0.0, 0.0, 1.1, 0.6, [(1.0, 2.2), (1.04, 1.95), (1.06, 1.8)], 0, 360, 20, 0.04, power=3.2)

    def sword_belt(bm):
        strip_band(bm, 2.24, 0.12, 2.18, 1.2, t=0.04, bev=0.015)
        rbox(bm, (0.95, 2.0, 0.1), (0.1, 0.5, 0.16), 0.03, rot=Matrix.Rotation(math.radians(20), 4, "X"))   # frog

    def belt_gold(bm):
        rbox(bm, (0, 2.24, -0.62), (0.2, 0.16, 0.04), 0.015)

    def pauldron(s):
        def build(bm):
            for k, (c, rad, lat0, lat1, lons) in enumerate((((1.52 * s, 3.8, 0.0), (0.68, 0.55, 0.7), 22, 89, 140),
                                                           ((1.56 * s, 3.62, 0.0), (0.72, 0.56, 0.74), -8, 30, 115))):
                surf = Blob(c, rad, power=2.4)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                shell(bm, surf, lat0, lat1, lon0, lon1, 0.065, nu=14, nv=3)
        return build

    def pauldron_trim(s):
        def build(bm):
            for c, rad, lat, lons in (((1.52 * s, 3.8, 0.0), (0.68, 0.55, 0.7), 22, 140),
                                      ((1.56 * s, 3.62, 0.0), (0.72, 0.56, 0.74), -8, 115)):
                surf = Blob(c, rad, power=2.4)
                lon0, lon1 = (-lons, lons) if s > 0 else (180 - lons, 180 + lons)
                rim_on(bm, surf, lat, lon0, lon1, 0.026, n=14, out=0.004)
        return build

    def vambrace(s):
        def build(bm):
            x = 1.5 * s
            rbox(bm, (x, 2.4, 0.0), (1.14, 0.62, 1.14), 0.1, seg=2)
            rbox(bm, (x, 2.13, 0.0), (1.2, 0.08, 1.2), 0.03)                     # flared cuff
            rbox(bm, (x, 2.86, 0.32), (0.66, 0.42, 0.44), 0.12, seg=2)           # couter at the elbow
        return build

    def cuisse(s):
        def build(bm):
            rbox(bm, (0.515 * s, 1.62, -0.42), (1.08, 0.74, 0.3), 0.09, seg=2)
        return build

    def greave(s):
        def build(bm):
            x = 0.515 * s
            rbox(bm, (x, 0.68, 0.0), (1.14, 0.7, 1.16), 0.1, seg=2)
            rbox(bm, (x, 1.14, -0.5), (0.66, 0.38, 0.26), 0.11, seg=2)           # poleyn (knee cop)
            for sg in (-1, 1):
                rbox(bm, (x + 0.36 * sg, 1.14, -0.42), (0.08, 0.3, 0.2), 0.03)   # its wings
        return build

    spec = [
        ("Head", coif, "kk_padding"),
        ("Head_Helm", helm, "kk_steel"),
        ("Head_Vents", vents, "kk_padding"),
        ("Head_Plume", plume, "kk_plume", SOFT),
        ("UpperTorso", gambeson, "kk_mail"),
        ("UpperTorso_Plate", plate, "kk_steel"),
        ("UpperTorso_Trim", plate_trim, "kk_gold"),
        ("UpperTorso_Tabard", tabard, "kk_tabard"),
        ("UpperTorso_Device", tabard_device, "kk_gold"),
        ("LowerTorso", mail_skirt, "kk_mail"),
        ("LowerTorso_Tabard", skirt_tabard, "kk_tabard"),
        ("LowerTorso_Trim", skirt_trim, "kk_gold"),
        ("LowerTorso_Belt", sword_belt, "kk_leather"),
        ("LowerTorso_Buckle", belt_gold, "kk_gold"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, 0.02), "kk_mail"),
            (side + "UpperArm_Pauldron", pauldron(s), "kk_steel"),
            (side + "UpperArm_Trim", pauldron_trim(s), "kk_gold"),
            (side + "LowerArm", lambda bm, s=s: lower_sleeve(bm, s, 0.0, False), "kk_mail"),
            (side + "LowerArm_Vambrace", vambrace(s), "kk_steel"),
            (side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, 0.02), "kk_mail"),
            (side + "UpperLeg_Cuisse", cuisse(s), "kk_steel"),
            (side + "LowerLeg", lambda bm, s=s: boot(bm, s, 1.0, 0.02, fold=False), "kk_leather"),
            (side + "LowerLeg_Greave", greave(s), "kk_steel"),
        ]
    return kit("Knight", col, spec)


# ---------------------------------------------------------------------------
# Kit_Arcanist
# ---------------------------------------------------------------------------

def build_arcanist(col):
    cowl_s = hood_surface(c=(0, 4.68, 0.06), radii=(0.92, 0.94, 0.94), point=0.45, seed=60)

    def cowl(bm):
        deep_hood(bm, cowl_s, opening=(50, 130), lat_low=-62, brow=(22, 89), thick=0.07)

    def cowl_trim(bm):
        # bronze trim round the face opening
        pts = [cowl_s.at(sph(lat, 50), 0.015) for lat in (-55, -30, 0, 22)] + \
              [cowl_s.at(sph(22, lon), 0.02) for lon in (70, 90, 110)] + \
              [cowl_s.at(sph(lat, 130), 0.015) for lat in (22, 0, -30, -55)]
        sweep(bm, spline(pts, n=2), 0.035, seg=5)
        # circlet across the brow, under the cowl
        rbox(bm, (0, 4.84, -0.63), (0.9, 0.08, 0.06), 0.02)

    def shadow(bm):
        head_wrap(bm, 1.3, 0.12)

    def mask(bm):
        rbox(bm, (0, 4.28, -0.63), (1.0, 0.5, 0.14), 0.07, seg=2)

    def glow_head(bm):
        rbox(bm, (0, 4.86, -0.675), (0.1, 0.1, 0.03), 0.02)                     # the circlet's rune stone
        for k, x in enumerate((-0.3, 0.3)):
            glyph_strip(bm, (x, 4.84, -0.665), (1, 0, 0), (0, 1, 0), (0, 0, -1), 0.09, 3 + 4 * k, depth=0.012)

    def robe_top(bm):
        shirt(bm, collar=False, bulk=0.05)

    def mantle(bm):
        # a high-collared mantle over the shoulders (it stays on the torso; the arm pieces carry their own)
        drape(bm, 0.0, 0.02, 1.02, 0.6, [(0.5, 4.5), (0.56, 4.2), (0.8, 4.06), (1.0, 3.92), (1.04, 3.6)], 0, 360, 24,
              0.05, power=3.2)

    def mantle_trim(bm):
        surf_top = [Vector((0.5 * 1.02 * math.cos(2 * math.pi * i / 24), 4.5, -0.6 * 0.5 * math.sin(2 * math.pi * i / 24)))
                    for i in range(25)]
        sweep(bm, surf_top, 0.03, seg=5)
        lower = []
        for i in range(25):
            a = 2 * math.pi * i / 24
            ca, sa = math.cos(a), math.sin(a)
            x = 1.04 * 1.02 * math.copysign(abs(ca) ** (2 / 3.2), ca)
            z = -1.04 * 0.6 * math.copysign(abs(sa) ** (2 / 3.2), sa)
            lower.append(Vector((x, 3.6, z)))
        sweep(bm, lower, 0.03, seg=5)

    def stole(bm):
        for s in (1, -1):
            pts = [Vector((0.42 * s, 4.1, -0.5)), Vector((0.38 * s, 3.6, -0.68)), Vector((0.36 * s, 2.9, -0.66)),
                   Vector((0.36 * s, 2.2, -0.68)), Vector((0.38 * s, 1.6, -0.7))]
            sweep(bm, spline(pts, n=3), 0.16, seg=4, flat=0.15, up=(1, 0, 0))

    def glow_torso(bm):
        for s in (1, -1):
            for k, y in enumerate((2.0, 1.78)):
                glyph_strip(bm, (0.37 * s, y, -0.73), (1, 0, 0), (0, 1, 0), (0, 0, -1), 0.17, k * 2 + (0 if s > 0 else 5),
                            depth=0.014)
            glyph_strip(bm, (0.37 * s, 3.3, -0.7), (1, 0, 0), (0, 1, 0), (0, 0, -1), 0.16, 8 if s > 0 else 10,
                        depth=0.014)

    def sash(bm):
        belt_trousers(bm, bulk=0.06)
        strip_band(bm, 2.26, 0.26, 2.22, 1.26, t=0.05, bev=0.02)
        rbox(bm, (0.5, 1.95, -0.64), (0.2, 0.5, 0.04), 0.02)                   # knot tails

    def robe_skirt(bm):
        drape(bm, 0.0, 0.0, 1.08, 0.58, [(1.0, 2.3), (1.04, 2.05), (1.1, 1.82)], 0, 360, 24, 0.05, power=3.2)

    def book(bm):
        rbox(bm, (-0.92, 2.0, -0.3), (0.12, 0.5, 0.42), 0.03)                 # covers (leather)
        rbox(bm, (-0.84, 2.42, -0.3), (0.04, 0.3, 0.04), 0.01)                # its strap to the sash

    def pages(bm):
        rbox(bm, (-0.92, 2.0, -0.3), (0.135, 0.46, 0.38), 0.01)

    def book_trim(bm):
        for y in (1.78, 2.22):
            rbox(bm, (-0.99, y, -0.3), (0.02, 0.05, 0.44), 0.006)
        rbox(bm, (-0.99, 2.0, -0.3), (0.025, 0.12, 0.12), 0.01)

    def sleeve_upper(s):
        def build(bm):
            upper_sleeve(bm, s, 0.06)
            profile = [(0.2, 4.15), (0.7, 4.1), (0.98, 3.95), (1.02, 3.7), (1.04, 3.5)]
            lon0, lon1 = (-150, 150) if s > 0 else (30, 330)
            drape(bm, 1.5 * s, 0.0, 0.62, 0.62, profile, lon0, lon1, 14, 0.05, power=2.8)
        return build

    def sleeve_lower(s):
        def build(bm):
            x = 1.5 * s
            drape(bm, x, 0.0, 0.56, 0.56, [(1.0, 2.86), (1.06, 2.5), (1.16, 2.15)], 0, 360, 16, 0.05, power=3.0)
        return build

    def rune_band(s):
        def build(bm):
            x = 1.5 * s
            for k in range(4):
                a = 2 * math.pi * k / 4 + math.pi / 4
                nrm = Vector((math.cos(a), 0, -math.sin(a)))
                c = Vector((x, 2.62, 0)) + nrm * 0.62
                glyph_strip(bm, c, Vector((-math.sin(a), 0, -math.cos(a))), (0, 1, 0), nrm, 0.16, k + (2 if s > 0 else 6),
                            depth=0.014)
            strap_round(bm, x, 2.5, 1.22, 1.22, h=0.025, t=0.02)
            strap_round(bm, x, 2.74, 1.22, 1.22, h=0.025, t=0.02)
        return build

    def bracer_bronze(s):
        def build(bm):
            strap_round(bm, 1.5 * s, 2.62, 1.2, 1.2, h=0.34, t=0.03)
        return build

    def robe_leg(s):
        def build(bm):
            drape(bm, 0.515 * s, 0.0, 0.58, 0.58, [(1.0, 2.0), (1.04, 1.6), (1.08, 1.17)], 0, 360, 16, 0.05, power=3.2)
        return build

    def robe_hem(s):
        def build(bm):
            drape(bm, 0.515 * s, 0.0, 0.6, 0.6, [(1.04, 1.17), (1.1, 0.8), (1.18, 0.36)], 0, 360, 16, 0.05, power=3.2)
        return build

    def hem_trim(s):
        def build(bm):
            pts = []
            for i in range(17):
                a = 2 * math.pi * i / 16
                ca, sa = math.cos(a), math.sin(a)
                x = 0.6 * 1.18 * math.copysign(abs(ca) ** (2 / 3.2), ca)
                z = -0.6 * 1.18 * math.copysign(abs(sa) ** (2 / 3.2), sa)
                pts.append(Vector((0.515 * s + x, 0.42, z)))
            sweep(bm, pts, 0.035, seg=5)
        return build

    spec = [
        ("Head", shadow, "ka_shadow"),
        ("Head_Cowl", cowl, "ka_robe", SOFT),
        ("Head_Trim", cowl_trim, "ka_trim"),
        ("Head_Mask", mask, "ka_robe_dark", SOFT),
        ("Glow_Head", glow_head, "ka_glow"),
        ("UpperTorso", robe_top, "ka_robe"),
        ("UpperTorso_Mantle", mantle, "ka_robe_dark", SOFT),
        ("UpperTorso_Trim", mantle_trim, "ka_trim"),
        ("UpperTorso_Stole", stole, "ka_stole", SOFT),
        ("Glow_UpperTorso", glow_torso, "ka_glow"),
        ("LowerTorso", sash, "ka_leather"),
        ("LowerTorso_Skirt", robe_skirt, "ka_robe", SOFT),
        ("LowerTorso_Book", book, "ka_leather"),
        ("LowerTorso_Pages", pages, "ka_parchment"),
        ("LowerTorso_Clasp", book_trim, "ka_trim"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", sleeve_upper(s), "ka_robe", SOFT),
            (side + "LowerArm", sleeve_lower(s), "ka_robe", SOFT),
            (side + "LowerArm_Bracer", bracer_bronze(s), "ka_trim"),
            ("Glow_" + side + "LowerArm", rune_band(s), "ka_glow"),
            (side + "UpperLeg", robe_leg(s), "ka_robe", SOFT),
            (side + "LowerLeg", robe_hem(s), "ka_robe", SOFT),
            (side + "LowerLeg_Trim", hem_trim(s), "ka_trim"),
        ]
    return kit("Arcanist", col, spec)


# ---------------------------------------------------------------------------
# Kit_Cleric
# ---------------------------------------------------------------------------

def build_cleric(col):
    hood_s = hood_surface(c=(0, 4.64, 0.03), radii=(0.86, 0.88, 0.88), point=0.15, seed=70)

    def hood(bm):
        deep_hood(bm, hood_s, opening=(55, 125), lat_low=-55, brow=(32, 89), thick=0.06)
        drape(bm, 0.0, 0.06, 0.74, 0.7, [(1.0, 4.16), (1.16, 4.02), (1.3, 3.92)], 120, 420, 20, 0.05, power=2.6)

    def hood_trim(bm):
        pts = [hood_s.at(sph(lat, 55), 0.015) for lat in (-50, -25, 5, 32)] + \
              [hood_s.at(sph(32, lon), 0.02) for lon in (75, 90, 105)] + \
              [hood_s.at(sph(lat, 125), 0.015) for lat in (32, 5, -25, -50)]
        sweep(bm, spline(pts, n=2), 0.03, seg=5)
        rbox(bm, (0, 4.86, -0.63), (0.86, 0.07, 0.05), 0.02)                    # circlet
        disc_facing(bm, (0, 4.88, -0.66), (0, 0, -1), 0.1, 0.03, seg=12)        # its sun boss

    def wrap(bm):
        head_wrap(bm, 1.3, 0.12)

    def veil(bm):
        rbox(bm, (0, 4.3, -0.63), (1.04, 0.5, 0.12), 0.06, seg=2)
        drape(bm, 0.0, -0.55, 0.5, 0.12, [(1.0, 4.08), (1.05, 3.86)], 20, 160, 8, 0.03, power=2.2,
              hem=lambda u: 0.08 * math.sin(u * math.pi))

    def glow_head(bm):
        rbox(bm, (0, 4.88, -0.69), (0.07, 0.07, 0.03), 0.02)

    def mail(bm):
        shirt(bm, collar=False, bulk=0.02)

    vest_f = Blob((0, 3.0, -0.04), (0.62, 1.1, 0.66), power=3.4)
    vest_b = Blob((0, 3.0, 0.03), (0.62, 1.1, 0.63), power=3.4)

    def vestment(bm):
        shell(bm, vest_f, -58, 66, 50, 130, 0.045, nu=8, nv=7)
        shell(bm, vest_b, -58, 66, 230, 310, 0.045, nu=8, nv=7)
        drape(bm, 0.0, 0.02, 1.04, 0.58, [(0.6, 4.08), (0.86, 4.02), (1.0, 3.88), (1.02, 3.72)], 0, 360, 22, 0.045,
              power=3.2)                                                          # shoulder cape over the mail

    def vest_trim(bm):
        for s in (1, -1):
            pts = [vest_f.at(sph(lat, 90 - 40 * s), 0.01) for lat in (-55, -20, 20, 60)]
            sweep(bm, pts, 0.025, seg=4)
        sun_symbol(bm, (0, 3.3, -0.71), (0, 0, -1), 0.3, rays=12, depth=0.04)

    def glow_torso(bm):
        disc_facing(bm, (0, 3.3, -0.76), (0, 0, -1), 0.07, 0.03, seg=10)

    def stole(bm):
        for s in (1, -1):
            pts = [Vector((0.46 * s, 4.08, -0.46)), Vector((0.44 * s, 3.7, -0.7)), Vector((0.46 * s, 3.0, -0.72)),
                   Vector((0.48 * s, 2.3, -0.74)), Vector((0.5 * s, 1.75, -0.76))]
            sweep(bm, spline(pts, n=3), 0.12, seg=4, flat=0.15, up=(1, 0, 0))

    def stole_tips(bm):
        for s in (1, -1):
            rbox(bm, (0.5 * s, 1.8, -0.77), (0.26, 0.06, 0.04), 0.01)
            sun_symbol(bm, (0.49 * s, 2.0, -0.8), (0, 0, -1), 0.1, rays=8, depth=0.02)

    def belt(bm):
        belt_trousers(bm, bulk=0.04)
        strip_band(bm, 2.28, 0.14, 2.18, 1.22, t=0.04, bev=0.015)

    def belt_gear(bm):
        rbox(bm, (0.82, 2.05, -0.42), (0.3, 0.34, 0.24), 0.06)                  # satchel of dressings
        for k in range(3):                                                      # tonic vials in loops
            rcyl(bm, (-0.45 + 0.17 * k, 2.02, -0.64), (-0.45 + 0.17 * k, 2.3, -0.64), 0.055, 8)
        rbox(bm, (-0.88, 1.96, 0.2), (0.12, 0.42, 0.36), 0.03)                  # prayer book on the hip

    def vest_skirt(bm):
        for z, lo in ((-0.64, 1.42), (0.62, 1.5)):
            rbox(bm, (0, (2.2 + lo) / 2, z), (0.96, 2.2 - lo, 0.05), 0.02)

    def skirt_trim(bm):
        for z, lo in ((-0.67, 1.42), (0.65, 1.5)):
            rbox(bm, (0, lo + 0.05, z), (0.98, 0.05, 0.03), 0.01)

    def sleeve_lower(s):
        def build(bm):
            lower_sleeve(bm, s, 0.04, True)
        return build

    def cuff(s):
        def build(bm):
            strap_round(bm, 1.5 * s, 2.12, 1.16, 1.16, h=0.08, t=0.025)
        return build

    spec = [
        ("Head", wrap, "kc_shadow"),
        ("Head_Hood", hood, "kc_vest", SOFT),
        ("Head_Trim", hood_trim, "kc_gold"),
        ("Head_Veil", veil, "kc_vest_shade", SOFT),
        ("Glow_Head", glow_head, "kc_glow"),
        ("UpperTorso", mail, "kc_mail"),
        ("UpperTorso_Vestment", vestment, "kc_vest", SOFT),
        ("UpperTorso_Trim", vest_trim, "kc_gold"),
        ("UpperTorso_Stole", stole, "kc_stole", SOFT),
        ("UpperTorso_StoleTips", stole_tips, "kc_gold"),
        ("Glow_UpperTorso", glow_torso, "kc_glow"),
        ("LowerTorso", belt, "kc_leather"),
        ("LowerTorso_Gear", belt_gear, "kc_leather"),
        ("LowerTorso_Vestment", vest_skirt, "kc_vest", SOFT),
        ("LowerTorso_Trim", skirt_trim, "kc_gold"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, 0.02), "kc_mail"),
            (side + "LowerArm", sleeve_lower(s), "kc_vest"),
            (side + "LowerArm_Cuff", cuff(s), "kc_gold"),
            (side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, 0.02), "kc_vest_shade"),
            (side + "LowerLeg", lambda bm, s=s: boot(bm, s, 1.0, 0.04, fold=True), "kc_leather"),
        ]
    return kit("Cleric", col, spec)


# ---------------------------------------------------------------------------
# Kit_Gunslinger
# ---------------------------------------------------------------------------

def build_gunslinger(col):
    def hat(bm):
        # crown: an oval felt crown with a pinch; brim: wide, flat, turned up a little at the sides
        c = Vector((0, 5.06, 0.02))
        lathe_on(bm, c, Vector((0, 1, 0)), [(0.0, 0.74), (0.12, 0.72), (0.4, 0.66), (0.58, 0.58), (0.66, 0.4),
                                             (0.68, 0.0)], seg=16, squash=(1.0, 1.12),
                 wobble=lambda a: 1.0 - 0.06 * max(0.0, math.cos(a - math.pi / 2)) ** 8)
        brim = []
        n = 28
        for i in range(n):
            a = 2 * math.pi * i / n
            ca, sa = math.cos(a), math.sin(a)
            rr = 1.28 + 0.12 * (sa < 0) * abs(sa)
            brim.append((ca, sa, rr))
        rings = []
        for rr_scale, dy in ((0.0, 0.0), (0.62, 0.0), (1.0, 0.0)):
            ring = []
            for ca, sa, rr in brim:
                r = 0.5 + (rr - 0.5) * rr_scale if rr_scale else 0.5
                up = 0.18 * (abs(ca) ** 3) * rr_scale ** 2
                ring.append(Vector((r * ca, 5.08 + up + dy, -r * sa * 1.05 + 0.02)))
            rings.append(ring)
        # brim as a thin slab: top and bottom surfaces
        vt = [[bm.verts.new(rb(p + Vector((0, 0.025, 0)))) for p in ring] for ring in rings]
        vb = [[bm.verts.new(rb(p - Vector((0, 0.025, 0)))) for p in ring] for ring in rings]
        for rows, flip in ((vt, False), (vb, True)):
            for a, b in zip(rows, rows[1:]):
                for i in range(n):
                    j = (i + 1) % n
                    q = (a[i], a[j], b[j], b[i])
                    bm.faces.new(tuple(reversed(q)) if flip else q)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((vt[-1][i], vt[-1][j], vb[-1][j], vb[-1][i]))
            bm.faces.new((vt[0][j], vt[0][i], vb[0][i], vb[0][j]))

    def hat_band(bm):
        lathe_on(bm, Vector((0, 5.1, 0.02)), Vector((0, 1, 0)), [(0.0, 0.75), (0.13, 0.735)], seg=16, squash=(1.0, 1.12))

    def feather(bm):
        base = Vector((-0.72, 5.18, 0.1))
        ctrl = [base, base + Vector((-0.12, 0.25, 0.2)), base + Vector((-0.15, 0.42, 0.55)), base + Vector((-0.1, 0.48, 0.85))]
        sweep(bm, spline(ctrl, n=4), lambda t: 0.11 * math.sin(math.pi * min(1.0, 0.15 + t)) + 0.01, seg=6, flat=0.18,
              up=(1, 0, 0), tip=True)

    def shadow(bm):
        head_wrap(bm, 1.3, 0.1)

    def mask(bm):
        # a bandana over the nose and mouth, tied at the back, its point hanging on the chest
        drape(bm, 0.0, 0.0, 0.7, 0.7, [(1.0, 4.62), (1.02, 4.3), (1.06, 4.02)], 0, 360, 20, 0.05, power=3.6)
        drape(bm, 0.0, -0.5, 0.56, 0.2, [(1.0, 4.04), (0.45, 3.72)], 20, 160, 8, 0.03, power=2.0)
        rbox(bm, (0, 4.5, 0.72), (0.22, 0.16, 0.12), 0.05)                         # the knot

    def waistcoat(bm):
        shirt(bm, collar=True, bulk=0.02)

    def buttons(bm):
        for y in (2.72, 2.98, 3.24, 3.5):
            for x in (-0.14, 0.14):
                rcyl(bm, (x, y, -0.55), (x, y, -0.59), 0.04, 8)

    def coat(bm):
        # panels a little outside the waistcoat: back, sides, two fronts leaving the middle open, a shoulder
        # yoke either side of the neck and a stand-up collar
        rbox(bm, (0, 3.2, 0.62), (2.22, 1.72, 0.1), 0.04)
        for s in (1, -1):
            rbox(bm, (1.1 * s, 3.2, 0.02), (0.1, 1.72, 1.3), 0.04)
            rbox(bm, (0.77 * s, 3.2, -0.62), (0.62, 1.72, 0.1), 0.04)
            rbox(bm, (0.8 * s, 4.04, 0.02), (0.62, 0.1, 1.3), 0.04)
            rbox(bm, (0.5 * s, 3.72, -0.69), (0.3, 0.62, 0.05), 0.02,
                 rot=Matrix.Rotation(math.radians(-18 * s), 4, "Y"))                 # lapels
        rbox(bm, (0, 4.2, 0.5), (1.24, 0.36, 0.12), 0.05, rot=Matrix.Rotation(math.radians(-14), 4, "X"))
        for s in (1, -1):
            rbox(bm, (0.6 * s, 4.18, 0.0), (0.12, 0.32, 0.9), 0.05)

    def coat_tails(bm):
        drape(bm, 0.0, 0.02, 1.1, 0.62, [(1.0, 2.42), (1.06, 2.0), (1.14, 1.5), (1.22, 1.02)], 150, 270, 10, 0.06,
              power=3.4)
        drape(bm, 0.0, 0.02, 1.1, 0.62, [(1.0, 2.42), (1.06, 2.0), (1.14, 1.5), (1.22, 1.02)], 270, 390, 10, 0.06,
              power=3.4)

    def bandolier(bm):
        a, b = Vector((-0.62, 4.0, -0.66)), Vector((0.8, 2.45, -0.7))
        sweep(bm, [a, a.lerp(b, 0.5) + Vector((0, 0, -0.06)), b], 0.11, seg=4, flat=0.22, up=(0, 0, -1))
        a2, b2 = Vector((-0.62, 4.0, 0.66)), Vector((0.8, 2.45, 0.7))
        sweep(bm, [a2, a2.lerp(b2, 0.5) + Vector((0, 0, 0.06)), b2], 0.11, seg=4, flat=0.22, up=(0, 0, 1))

    def cartridges(bm):
        a, b = Vector((-0.62, 4.0, -0.66)), Vector((0.8, 2.45, -0.7))
        d = (b - a).normalized()
        for k in range(8):
            p = a.lerp(b, 0.12 + 0.1 * k) + Vector((0, 0, -0.08))
            across = Vector((d.y, -d.x, 0)).normalized()
            rcyl(bm, tuple(p - across * 0.1), tuple(p + across * 0.1), 0.045, 6)

    def flask(bm):
        c = Vector((0.82, 2.55, -0.6))
        lathe_on(bm, c + Vector((0, 0.25, 0)), Vector((0, -1, 0)), [(0.0, 0.03), (0.05, 0.06), (0.12, 0.12), (0.34, 0.13),
                                                                     (0.42, 0.06), (0.45, 0.0)], seg=10, squash=(1.0, 0.6))

    def belt(bm):
        belt_trousers(bm, bulk=0.02)
        strip_band(bm, 2.26, 0.14, 2.16, 1.2, t=0.04, bev=0.015)

    def holsters(bm):
        for s in (1, -1):
            rbox(bm, (1.0 * s, 2.0, -0.18), (0.18, 0.62, 0.3), 0.05, rot=Matrix.Rotation(math.radians(-12), 4, "X"))
            rbox(bm, (1.0 * s, 2.32, -0.12), (0.2, 0.16, 0.36), 0.04)

    def brass_bits(bm):
        rbox(bm, (0, 2.26, -0.62), (0.2, 0.17, 0.04), 0.015)
        for s in (1, -1):
            rcyl(bm, (1.09 * s, 2.0, -0.2), (1.12 * s, 2.0, -0.2), 0.05, 8)

    def sleeve_lower(s):
        def build(bm):
            lower_sleeve(bm, s, 0.06, False)
            rbox(bm, (1.5 * s, 2.25, 0), (1.22, 0.36, 1.22), 0.08, seg=2)              # turned-back cuff
        return build

    def cuff_buttons(s):
        def build(bm):
            for y in (2.17, 2.33):
                rcyl(bm, (1.5 * s + 0.62 * s, y, -0.25), (1.5 * s + 0.65 * s, y, -0.25), 0.035, 8)
        return build

    def boots(s):
        def build(bm):
            boot(bm, s, 1.18, 0.08, fold=True)
        return build

    spec = [
        ("Head", shadow, "ka_shadow"),
        ("Head_Hat", hat, "kg_hat"),
        ("Head_Band", hat_band, "kg_band"),
        ("Head_Feather", feather, "kg_feather", SOFT),
        ("Head_Mask", mask, "kg_bandana", SOFT),
        ("UpperTorso", waistcoat, "kg_vest"),
        ("UpperTorso_Buttons", buttons, "kg_brass"),
        ("UpperTorso_Coat", coat, "kg_coat"),
        ("UpperTorso_Bandolier", bandolier, "kg_band"),
        ("UpperTorso_Cartridges", cartridges, "kg_paper"),
        ("UpperTorso_Flask", flask, "kg_horn"),
        ("LowerTorso", belt, "kg_band"),
        ("LowerTorso_Coat", coat_tails, "kg_coat", SOFT),
        ("LowerTorso_Holsters", holsters, "kg_coat_dark"),
        ("LowerTorso_Brass", brass_bits, "kg_brass"),
    ]
    for side, s in SIDES:
        spec += [
            (side + "UpperArm", lambda bm, s=s: upper_sleeve(bm, s, 0.06), "kg_coat"),
            (side + "LowerArm", sleeve_lower(s), "kg_coat"),
            (side + "LowerArm_Buttons", cuff_buttons(s), "kg_brass"),
            (side + "UpperLeg", lambda bm, s=s: trouser_upper(bm, s, 0.02), "kg_trousers"),
            (side + "LowerLeg", boots(s), "kg_boots"),
        ]
    return kit("Gunslinger", col, spec)


HERO_KIT_BUILDERS = {
    "Kit_Breaker": build_breaker,
    "Kit_Ranger": build_ranger,
    "Kit_Knight": build_knight,
    "Kit_Arcanist": build_arcanist,
    "Kit_Cleric": build_cleric,
    "Kit_Gunslinger": build_gunslinger,
}

props.BUILDERS.update(HERO_KIT_BUILDERS)
props.HAS_MARKERS.update(HERO_KIT_BUILDERS)
_unused = (blob, sheet_arc)
