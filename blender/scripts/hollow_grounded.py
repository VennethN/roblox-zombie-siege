"""The Hollow (docs/FANTASY.md): fantasy gear sets for every kind of enemy and the dragon Cindermaw, registered
into props.BUILDERS over the grounded infected sets of the same names (infected_grounded.py imports this module
last, so every full build exports these).

Weathered dark fantasy, not horror and not cartoon: torn cloth and hoods, rusted armour scraps, leather straps,
stone plates and horns, spectral chains, pale tarnished steel. No gore. Built like the earlier sets (helpers from
infected_grounded.py): modelled round the blocky R15 rest pose (feet at the origin, facing Blender +Y = Roblox -Z),
every piece named after the R15 part it sits on (`Head_Hood`, `UpperTorso_Cloak`, `LeftUpperArm_Pauldron`), glow
pieces named exactly `Glow_<Part>` (one per body part), Grip/Fwd/Up markers at the feet. AssetLoader.mountKit fits
each piece to its body part; InfectedService recolours Glow pieces with the kind's Glow or Eyes colour.

Sets: Inf_Shambler (Husk), Inf_Runner (Ghoul), Inf_Bloater (Rotbelly), Inf_Howler (Banshee), Inf_Spitter (Wretch),
Inf_Binder (Wight), Inf_Ripper (Ravager), Inf_Brute (Troll), Inf_Leech (Soulleech), Inf_Stalker (the Pale Knight),
Boss_Matriarch (the Drowned Queen), Boss_Warden (the Frost Giant), and Boss_Dragon (Cindermaw: not gear but the
whole dragon, see dragon_grounded.py). Where an earlier set already had the right shape (the Rotbelly's sac, the
Ravager's claws, the Soulleech's tendrils, the Drowned Queen's barnacles and chain) its pieces are rebuilt by the
old builder, recoloured, and dressed with new ones. Coordinates below are Roblox (x right, y up, z back; the face
looks along -z). Deterministic: seeded noise only, so two builds give the same FBX files.
"""

import math
import random

import bpy
from mathutils import Vector

import infected_grounded as IG
import props
import props_grounded as PG
from infected_grounded import (Blob, blob, chain, drape, helix, ice_crystal, lathe_on, normal_frame, shell, sph,
                               spike, spline, sweep, tatter)
from props_grounded import add_finish

# ---------------------------------------------------------------------------
# Finishes (sRGB). Glow colours are the game's (Enemies.<Kind>.Glow, else .Eyes).
# ---------------------------------------------------------------------------

FINISHES = (
    # shared: cloth, leather, rusted iron, rope, bone, horn
    ("hl_wool", "cloth", (0.34, 0.29, 0.23), 0.95), ("hl_linen", "cloth", (0.46, 0.42, 0.35), 0.95),
    ("hl_sack", "cloth", (0.42, 0.36, 0.26), 0.95), ("hl_grave", "cloth", (0.64, 0.63, 0.60), 0.95),
    ("hl_dark", "cloth", (0.13, 0.13, 0.15), 0.95), ("hl_robe", "cloth", (0.22, 0.27, 0.30), 0.95),
    ("hl_leather", "leather", (0.28, 0.20, 0.14), 0.8), ("hl_hide", "leather", (0.36, 0.29, 0.22), 0.85),
    ("hl_rust", "steel", (0.38, 0.24, 0.15), 0.85), ("hl_iron", "steel", (0.26, 0.26, 0.27), 0.6),
    ("hl_rope", "cloth", (0.48, 0.40, 0.27), 0.95),
    ("hl_bone", "organic", (0.70, 0.66, 0.55), 0.6), ("hl_horn", "organic", (0.30, 0.26, 0.22), 0.6),
    ("hl_hair", "cloth", (0.16, 0.15, 0.15), 0.9), ("hl_nail", "organic", (0.20, 0.18, 0.17), 0.5),
    # Rotbelly: bile and straps
    ("hl_sac", "organic", (0.60, 0.58, 0.40), 0.45), ("hl_flesh", "organic", (0.53, 0.51, 0.35), 0.7),
    ("hl_bile", "glow", (200 / 255, 226 / 255, 112 / 255), 0.4),
    # Banshee: grave veil, bony jaw, the shriek's cold light
    ("hl_jaw", "organic", (0.62, 0.59, 0.56), 0.6), ("hl_maw", "organic", (0.12, 0.10, 0.11), 0.8),
    ("hl_shriek", "glow", (196 / 255, 220 / 255, 255 / 255), 0.4),
    # Wretch: sackcloth, bile sacs
    ("hl_wsac", "organic", (0.58, 0.58, 0.36), 0.45), ("hl_lips", "organic", (0.38, 0.30, 0.32), 0.85),
    ("hl_wglow", "glow", (196 / 255, 224 / 255, 96 / 255), 0.4),
    # Wight: spectral chains and cloak
    ("hl_chain", "steel", (0.30, 0.31, 0.33), 0.55), ("hl_spectre", "glow", (168 / 255, 212 / 255, 255 / 255), 0.4),
    # Ravager: bone and hide
    ("hl_rbone", "organic", (0.72, 0.68, 0.57), 0.55), ("hl_fur", "cloth", (0.24, 0.20, 0.17), 0.95),
    # Troll: stone, moss, horn, tusk
    ("hl_stone", "organic", (0.42, 0.43, 0.40), 0.85), ("hl_stone2", "organic", (0.36, 0.37, 0.35), 0.9),
    ("hl_moss", "organic", (0.27, 0.33, 0.18), 0.95), ("hl_tusk", "organic", (0.74, 0.70, 0.60), 0.6),
    # Soulleech: robe and soul light
    ("hl_tendril", "glass", (0.66, 0.82, 0.82), 0.25), ("hl_pad", "organic", (0.55, 0.60, 0.60), 0.6),
    ("hl_soul", "glow", (126 / 255, 236 / 255, 220 / 255), 0.4),
    # the Pale Knight: pale tarnished steel, dark cloth, cold eyes
    ("hl_pale", "steel", (0.66, 0.66, 0.63), 0.45), ("hl_pale2", "steel", (0.55, 0.55, 0.53), 0.5),
    ("hl_plume", "cloth", (0.78, 0.76, 0.72), 0.95), ("hl_cold", "glow", (214 / 255, 228 / 255, 255 / 255), 0.4),
    # the Drowned Queen: coral crown, tarnished gold, waterlogged cloth (bloat, barnacles, kelp, chain kept)
    ("hl_coral", "organic", (0.50, 0.39, 0.35), 0.7), ("hl_gold", "steel", (0.48, 0.40, 0.22), 0.5),
    ("hl_sea", "cloth", (0.20, 0.27, 0.25), 0.95), ("hl_qglow", "glow", (140 / 255, 236 / 255, 196 / 255), 0.4),
    # the Frost Giant: rime-crusted iron, furs, ice, frost runes
    ("hl_frostiron", "steel", (0.34, 0.37, 0.41), 0.55), ("hl_furs", "cloth", (0.44, 0.38, 0.31), 0.95),
    ("hl_ice", "glass", (0.80, 0.92, 0.97), 0.1), ("hl_frost", "glow", (150 / 255, 214 / 255, 255 / 255), 0.4),
)
for _name, _key, _rgb, _rough in FINISHES:
    add_finish(_name, _key, _rgb, _rough)

# Roblox materials where the key's default is wrong for the look (docs/ASSETS.md "Generated styles").
PG.FINISH_MATERIAL.update({
    "hl_rust": "CorrodedMetal", "hl_chain": "CorrodedMetal", "hl_frostiron": "Metal", "hl_iron": "Metal",
    "hl_bone": "Limestone", "hl_rbone": "Limestone", "hl_jaw": "Limestone", "hl_tusk": "Limestone",
    "hl_horn": "Slate", "hl_nail": "Slate", "hl_stone": "Slate", "hl_stone2": "Rock", "hl_moss": "LeafyGrass",
    "hl_coral": "Limestone", "hl_gold": "Metal", "hl_pale": "Metal", "hl_pale2": "Metal",
    "hl_hair": "Fabric", "hl_rope": "Fabric", "hl_fur": "Fabric", "hl_furs": "Fabric",
})


def piece_name(obj):
    return obj.name.split("__", 1)[1]


def pieces(model, col, spec):
    """Like infected_grounded.gear, without the markers (for pieces added to a reused set)."""
    objs = []
    for item in spec:
        name, build, finish = item[:3]
        angle = item[3] if len(item) > 3 else IG.ORGANIC_ANGLE
        base = name[5:] if name.startswith("Glow_") else name.split("_")[0]
        assert base in IG.GEAR_PARTS, name
        objs.append(IG.opart("%s__%s" % (model, name), build, finish, col, angle))
    return objs


def reuse(model, col, old_builder, drop=(), recolour=None, extra=()):
    """An earlier set rebuilt (markers included), some pieces dropped, recoloured (piece name or "*" ->
    finish; Glow pieces keep "Glow"), plus new pieces."""
    objs = old_builder(col)
    keep = []
    for o in objs:
        name = piece_name(o)
        if name in drop:
            bpy.data.objects.remove(o, do_unlink=True)
            continue
        if recolour and name not in props.MARKER_NAMES:
            finish = recolour.get(name)
            if finish is None and name.startswith("Glow_"):
                finish = recolour.get("Glow")
            if finish is None:
                finish = recolour.get("*")
            if finish:
                o.data.materials[0] = PG.gmat(finish)
        keep.append(o)
    return keep + pieces(model, col, extra)


def hood(bm, centre, radii, seed, hem_lat=-48, rag=16, thick=0.06, peak=0.6, open_lon=(38, 142), power=3.2):
    """A cloth hood round a head-sized blob: back and sides down to a ragged hem, open at the face; `peak` pulls
    the crown up and back into a point."""
    tip = Vector((0, 0.8, 0.6)).normalized()
    surf = Blob(centre, radii, power=power, lump=0.03, seed=seed,
                shape=lambda d: 1.0 + peak * max(0.0, d.dot(tip)) ** 6)
    edge = tatter(seed + 1, rag, 11)
    shell(bm, surf, hem_lat, 89, open_lon[1], open_lon[0] + 360, thick, nu=18, nv=8, edge=lambda u: -edge(u))
    shell(bm, surf, 22, 89, open_lon[0], open_lon[1], thick, nu=8, nv=4,
          edge=lambda u: -6 * abs(math.sin(u * math.pi * 3)) - 2)
    return surf


def cloak(bm, seed, top=4.12, hem=1.05, width=1.12, depth=0.66, lon0=155, lon1=385, rag=0.8, thick=0.05):
    """A cloak from the shoulders down to `hem`, flaring a little. Longitudes as sph: 0 = right side, 90 = front,
    180 = left, 270 = back; the default 155..385 wraps round the back from the left shoulder to the right."""
    rows = [(0.5, top), (0.86, top - 0.12), (1.0, top - 0.35)]
    n = 5
    for k in range(1, n + 1):
        rows.append((1.0 + 0.05 * k, (top - 0.35) + (hem - (top - 0.35)) * k / n))
    drape(bm, 0.0, 0.05, width, depth, rows, lon0, lon1, 22, thick, hem=tatter(seed, rag, 13), power=4)


# ---------------------------------------------------------------------------
# Inf_Shambler: the Husk, a hollowed villager or soldier: a tattered hood, a torn tabard, a rusted pauldron on
# a strap, a scrap of breastplate, rag-wrapped forearm, a rope belt
# ---------------------------------------------------------------------------

def build_shambler(col):
    def head_hood(bm):
        hood(bm, (0, 4.66, 0.06), (0.78, 0.8, 0.78), 1000, hem_lat=-40, rag=18, peak=0.35)

    def tabard(bm):
        # Front and back panels from the shoulders to mid-thigh, torn into strips at the hem.
        for lon0, lon1, seed in ((32, 148, 1010), (212, 328, 1011)):
            profile = [(0.86, 3.98), (0.98, 3.7), (1.0, 3.0), (1.0, 2.4), (1.02, 1.95), (1.04, 1.55)]
            drape(bm, 0.0, 0.0, 1.08, 0.58, profile, lon0, lon1, 10, 0.05, hem=tatter(seed, 0.55, 9), power=5)

    plate_surf = Blob((-1.54, 3.76, 0.0), (0.76, 0.66, 0.74))

    def pauldron(bm):
        for k, (c, rad, lat0, lat1, lons, th) in enumerate((
            ((-1.54, 3.76, 0.0), (0.76, 0.66, 0.74), 34, 89, 130, 0.09),
            ((-1.58, 3.62, 0.0), (0.8, 0.7, 0.78), 6, 40, 100, 0.08),
        )):
            surf = Blob(c, rad, lump=0.02, seed=1020 + k)
            shell(bm, surf, lat0, lat1, 180 - lons, 180 + lons, th, nu=12, nv=3,
                  edge=lambda u, k=k: -4 * abs(math.sin(u * math.pi * (2 + k))))
        for lon in (130, 180, 230):                                   # rivets
            blob(bm, plate_surf.at(sph(52, lon), 0.03), (0.06, 0.06, 0.06), seg=6, rings=4)

    def strap(bm):
        # A leather strap from the left shoulder across the chest to the right hip, and round the back.
        n = 22
        pts = [Vector((1.02 * math.cos(2 * math.pi * i / n), 3.2 + 0.62 * math.cos(2 * math.pi * i / n + 0.15),
                       -0.56 * math.sin(2 * math.pi * i / n))) for i in range(n + 1)]
        sweep(bm, pts, 0.1, seg=4, flat=0.3, up=(0, 0, -1), cap=False)

    def breastplate(bm):
        surf = Blob((0, 3.3, 0.02), (1.08, 0.9, 0.62), power=3.0, lump=0.02, seed=1030)
        shell(bm, surf, -30, 40, 56, 122, 0.08, nu=8, nv=4, edge=lambda u: -8 * abs(math.sin(u * math.pi * 3)))

    def wraps(bm):
        pts = helix(1.5, 0.0, 2.86, 1.98, 0.56, 3.2, per_turn=10, wobble=0.04, seed=1040)
        sweep(bm, pts, 0.07, seg=4, flat=0.35, up=(0, 1, 0))
        p0 = pts[-1]
        sweep(bm, spline([p0, p0 + Vector((0.05, -0.3, -0.05)), p0 + Vector((0.08, -0.62, 0.02))], n=3),
              lambda t: 0.07 * (1 - 0.6 * t), seg=4, flat=0.35, up=(1, 0, 0), tip=True)

    def belt(bm):
        n = 18
        pts = [Vector((1.04 * math.cos(2 * math.pi * i / n), 2.28, 0.54 * math.sin(2 * math.pi * i / n)))
               for i in range(n + 1)]
        sweep(bm, pts, 0.07, seg=5, cap=False)
        knot = Vector((0.45, 2.28, -0.55))
        blob(bm, knot, (0.12, 0.1, 0.1), seg=8, rings=5)
        for dx, ln in ((0.0, 0.7), (0.12, 0.55)):
            sweep(bm, [knot + Vector((dx, -0.05, 0)), knot + Vector((dx + 0.04, -ln * 0.5, -0.04)),
                       knot + Vector((dx, -ln, 0))], lambda t: 0.05 * (1 - 0.7 * t), seg=4, tip=True)

    spec = [
        ("Head_Hood", head_hood, "hl_wool", 55),
        ("UpperTorso_Tabard", tabard, "hl_linen", 55),
        ("LeftUpperArm_Pauldron", pauldron, "hl_rust", 40),
        ("UpperTorso_Strap", strap, "hl_leather", 40),
        ("UpperTorso_Plate", breastplate, "hl_rust", 40),
        ("RightLowerArm_Wraps", wraps, "hl_linen", 55),
        ("LowerTorso_Belt", belt, "hl_rope"),
    ]
    return IG.gear("Inf_Shambler", col, spec)


# ---------------------------------------------------------------------------
# Inf_Runner: the Ghoul, lean and fast: a ragged mane, a knobbled spine, rag wraps, dark claws, shin wraps
# ---------------------------------------------------------------------------

def build_runner(col):
    def mane(bm):
        r = random.Random(1100)
        for i in range(16):
            a = math.radians(-70 + 140 * i / 15)
            root = Vector((0.55 * math.sin(a), 5.12 - 0.12 * abs(math.sin(a)), 0.1 + 0.42 * math.cos(a)))
            ln = r.uniform(0.9, 1.5)
            out = Vector((math.sin(a) * 0.35, 0, math.cos(a) * 0.45))
            ctrl = [root, root + out * 0.6 + Vector((0, 0.05, 0.1)), root + out * 0.9 + Vector((0, -ln * 0.5, 0.18)),
                    root + out * 0.8 + Vector((r.uniform(-0.1, 0.1), -ln, 0.12))]
            sweep(bm, spline(ctrl, n=2), lambda t: 0.07 * (1 - 0.8 * t) + 0.01, seg=4, tip=True, flat=0.5,
                  up=(1, 0, 0))

    def spine(bm):
        for i in range(8):
            y = 3.95 - i * 0.24
            blob(bm, (0, y, 0.52), (0.14, 0.1, 0.1), seg=7, rings=5, lump=0.1, seed=1110 + i)
            spike(bm, Vector((0, y, 0.56)), Vector((0, y + 0.08, 0.78)), 0.07, seg=5, n=2)

    def rags(bm):
        # Two torn strips wound round the chest and the waist, loose ends hanging.
        for k, (y0, y1, ph) in enumerate(((3.9, 2.9, 0.4), (2.9, 2.2, 2.2))):
            pts = helix(0.0, 0.0, y0, y1, 1.06, 0.9, phase=ph, per_turn=16, wobble=0.03, seed=1120 + k)
            pts = [Vector((p.x, p.y, p.z * 0.53)) for p in pts]
            sweep(bm, pts, 0.13, seg=4, flat=0.25, up=(0, 1, 0))
        for x, z, ln in ((0.6, -0.5, 0.8), (-0.75, 0.48, 0.6)):
            p0 = Vector((x, 2.3, z))
            sweep(bm, [p0, p0 + Vector((0.04, -ln * 0.5, -0.02)), p0 + Vector((0.08, -ln, 0.02))],
                  lambda t: 0.12 * (1 - 0.7 * t), seg=4, flat=0.25, up=(1, 0, 0), tip=True)

    def claws(s):
        def build(bm):
            cx = 1.5 * s
            for z in (-0.34, -0.11, 0.12, 0.34):
                root = Vector((cx + 0.02 * s, 1.78, z))
                ctrl = [root, root + Vector((0, -0.22, -0.06)), root + Vector((0, -0.42, -0.2))]
                sweep(bm, spline(ctrl, n=3), lambda t: 0.07 * (1 - t) ** 0.8 + 0.005, seg=5, flat=0.5, tip=True,
                      up=(0, 0, -1))
        return build

    def shin_wraps(s):
        def build(bm):
            pts = helix(0.5 * s, 0.0, 1.1, 0.35, 0.56, 2.6, per_turn=10, wobble=0.04, seed=1130 + s)
            sweep(bm, pts, 0.07, seg=4, flat=0.35, up=(0, 1, 0))
        return build

    spec = [
        ("Head_Mane", mane, "hl_hair"),
        ("UpperTorso_Spine", spine, "hl_bone"),
        ("UpperTorso_Rags", rags, "hl_sack", 55),
        ("RightHand_Claws", claws(1), "hl_nail"),
        ("LeftHand_Claws", claws(-1), "hl_nail"),
        ("RightLowerLeg_Wraps", shin_wraps(1), "hl_linen", 55),
        ("LeftLowerLeg_Wraps", shin_wraps(-1), "hl_linen", 55),
    ]
    return IG.gear("Inf_Runner", col, spec)


# ---------------------------------------------------------------------------
# Inf_Bloater: the Rotbelly, swollen with bile and strapped to hold it in: the belly sac with its glowing veins
# (UpperTorso_Sac kept: the game's check looks it up), leather bands with iron buckles, a sackcloth hood
# ---------------------------------------------------------------------------

def build_bloater(col):
    sac = IG.bloater_sac()

    def band_pts(k, lat):
        return [sac.at(sph(lat + 4 * math.sin(i * 0.7 + k), 360 * i / 28), 0.05) for i in range(29)]

    def bands(bm):
        for k, lat in enumerate((26, -6, -36)):
            sweep(bm, band_pts(k, lat), 0.09, seg=4, flat=0.35, up=(0, 1, 0), cap=False)

    def buckles(bm):
        for k, lat in enumerate((26, -6, -36)):
            d = sph(lat + 4 * math.sin(7 * 0.7 + k), 90)
            blob(bm, sac.at(d, 0.11), (0.2, 0.06, 0.16), seg=6, rings=4, rot=normal_frame(sac.normal(d)), power=4.0)

    def head_hood(bm):
        hood(bm, (0, 4.64, 0.08), (0.74, 0.74, 0.74), 1200, hem_lat=-30, rag=14, peak=0.2)

    return reuse("Inf_Bloater", col, IG.build_bloater,
                 recolour={"UpperTorso_Sac": "hl_sac", "LowerTorso_Sac": "hl_sac", "Glow": "hl_bile", "*": "hl_flesh"},
                 extra=[("UpperTorso_Bands", bands, "hl_leather", 40), ("UpperTorso_Buckles", buckles, "hl_rust", 40),
                        ("Head_Hood", head_hood, "hl_sack", 55)])


# ---------------------------------------------------------------------------
# Inf_Howler: the Banshee, gaunt and long-jawed under a grave veil: the dropped jaw and its cold-lit throat kept,
# a veil from the crown over the shoulders, lank hair under it
# ---------------------------------------------------------------------------

def build_howler(col):
    def veil(bm):
        # From the crown, falling round the back and sides to the waist (open in front of the face).
        profile = [(0.52, 5.32), (0.8, 5.1), (0.94, 4.6), (1.02, 4.2), (1.16, 3.8), (1.22, 3.2), (1.26, 2.6)]
        drape(bm, 0.0, 0.08, 0.86, 0.8, profile, 125, 415, 22, 0.04, hem=tatter(1300, 0.9, 15), power=3)

    def shroud(bm):
        # The grave cloth over the chest, torn into strips.
        profile = [(0.9, 3.96), (1.0, 3.7), (1.02, 3.2), (1.04, 2.6), (1.06, 2.1)]
        drape(bm, 0.0, 0.0, 1.08, 0.6, profile, 40, 140, 12, 0.04, hem=tatter(1301, 0.7, 11), power=5)

    def hair(bm):
        r = random.Random(1310)
        for i in range(12):
            a = math.radians(-65 + 130 * i / 11)
            root = Vector((0.6 * math.sin(a), 5.0, 0.05 + 0.5 * math.cos(a)))
            ln = r.uniform(1.4, 2.1)
            ctrl = [root, root + Vector((math.sin(a) * 0.25, -0.4, 0.12)), root + Vector((math.sin(a) * 0.35, -ln * 0.6, 0.18)),
                    root + Vector((math.sin(a) * 0.3, -ln, 0.1))]
            sweep(bm, spline(ctrl, n=2), lambda t: 0.06 * (1 - 0.7 * t) + 0.01, seg=4, tip=True, flat=0.5,
                  up=(1, 0, 0))

    return reuse("Inf_Howler", col, IG.build_howler, drop=("Head_Skull", "UpperTorso_Throat"),
                 recolour={"Head_Jaw": "hl_jaw", "Head_Maw": "hl_maw", "Glow": "hl_shriek"},
                 extra=[("Head_Veil", veil, "hl_grave", 55), ("UpperTorso_Shroud", shroud, "hl_grave", 55),
                        ("Head_Hair", hair, "hl_hair")])


# ---------------------------------------------------------------------------
# Inf_Spitter: the Wretch, hunched under a sackcloth cowl, bile sacs at the throat and shoulders
# ---------------------------------------------------------------------------

def build_spitter(col):
    def cowl(bm):
        hood(bm, (0, 4.62, 0.1), (0.8, 0.78, 0.8), 1400, hem_lat=-62, rag=20, peak=0.25)

    def mantle(bm):
        # Sackcloth over the shoulders and the hunched back.
        profile = [(0.5, 4.22), (0.86, 4.08), (1.04, 3.86), (1.1, 3.5), (1.12, 3.1)]
        drape(bm, 0.0, 0.08, 1.12, 0.66, profile, 140, 400, 20, 0.05, hem=tatter(1401, 0.5, 13), power=4)

    def rope(bm):
        n = 16
        pts = [Vector((0.74 * math.cos(2 * math.pi * i / n), 4.02, 0.6 * math.sin(2 * math.pi * i / n) + 0.04))
               for i in range(n + 1)]
        sweep(bm, pts, 0.05, seg=5, cap=False)

    return reuse("Inf_Spitter", col, IG.build_spitter,
                 recolour={"Head_Lips": "hl_lips", "Glow": "hl_wglow", "*": "hl_wsac"},
                 extra=[("Head_Cowl", cowl, "hl_sack", 55), ("UpperTorso_Mantle", mantle, "hl_sack", 55),
                        ("UpperTorso_Rope", rope, "hl_rope")])


# ---------------------------------------------------------------------------
# Inf_Binder: the Wight, half-spectral under a deep torn hood and cloak, wrapped in the chains it tethers with:
# chains round the chest and the forearms (a length hanging from the right hand), spectral light in the links
# ---------------------------------------------------------------------------

def build_binder(col):
    def deep_hood(bm):
        hood(bm, (0, 4.7, 0.1), (0.86, 0.86, 0.86), 1500, hem_lat=-55, rag=24, peak=0.7, open_lon=(48, 132))

    def torn_cloak(bm):
        cloak(bm, 1501, top=4.1, hem=1.0, width=1.16, depth=0.7, lon0=150, lon1=390, rag=0.9)

    def chest_chain_pts():
        pts = []
        n = 26
        for i in range(n + 1):
            t = 2 * math.pi * i / n
            pts.append(Vector((1.1 * math.cos(t), 3.1 - 0.55 * math.cos(t + 0.4), -0.62 * math.sin(t))))
        return pts

    def chest_chains(bm):
        chain(bm, chest_chain_pts(), link=0.3, wire=0.045, width=0.2, seg=6, rseg=4)
        n = 20
        waist = [Vector((1.08 * math.cos(2 * math.pi * i / n), 2.32, 0.6 * math.sin(2 * math.pi * i / n)))
                 for i in range(n + 1)]
        chain(bm, waist, link=0.3, wire=0.045, width=0.2, seg=6, rseg=4)

    def arm_chain(s):
        def build(bm):
            pts = helix(1.5 * s, 0.0, 2.84, 2.06, 0.58, 2.2, phase=0.6 * s, per_turn=12, wobble=0.03, seed=1510 + s)
            chain(bm, pts, link=0.28, wire=0.042, width=0.19, seg=6, rseg=4)
            if s > 0:
                # The tether: a length hanging from the wrist, swinging out.
                p0 = pts[-1]
                hang = spline([p0, p0 + Vector((0.2, -0.6, -0.2)), p0 + Vector((0.35, -1.3, -0.3)),
                               p0 + Vector((0.3, -1.9, -0.1))], n=3)
                chain(bm, hang, link=0.3, wire=0.045, width=0.2, seg=6, rseg=4)
        return build

    def chest_glow(bm):
        # Spectral light caught in a few links and in the chest.
        pts = chest_chain_pts()
        for i in (3, 9, 15, 21):
            blob(bm, pts[i], (0.09, 0.09, 0.09), seg=6, rings=4)
        blob(bm, (0, 3.35, -0.52), (0.22, 0.26, 0.06), seg=10, rings=6)

    def arm_glow(s):
        def build(bm):
            pts = helix(1.5 * s, 0.0, 2.84, 2.06, 0.58, 2.2, phase=0.6 * s, per_turn=12, wobble=0.03, seed=1510 + s)
            for i in (4, 12, 20):
                blob(bm, pts[min(i, len(pts) - 1)], (0.08, 0.08, 0.08), seg=6, rings=4)
        return build

    spec = [
        ("Head_Hood", deep_hood, "hl_dark", 55),
        ("UpperTorso_Cloak", torn_cloak, "hl_dark", 55),
        ("UpperTorso_Chains", chest_chains, "hl_chain", 40),
        ("RightLowerArm_Chains", arm_chain(1), "hl_chain", 40),
        ("LeftLowerArm_Chains", arm_chain(-1), "hl_chain", 40),
        ("Glow_UpperTorso", chest_glow, "hl_spectre"),
        ("Glow_RightLowerArm", arm_glow(1), "hl_spectre"),
        ("Glow_LeftLowerArm", arm_glow(-1), "hl_spectre"),
    ]
    return IG.gear("Inf_Binder", col, spec)


# ---------------------------------------------------------------------------
# Inf_Ripper: the Ravager, bone claws and a spined back (kept), a hide mantle over the shoulders and a bony brow
# ---------------------------------------------------------------------------

def build_ripper(col):
    def mantle(bm):
        # A ragged hide over the shoulders and the upper back, under the spines.
        profile = [(0.46, 4.18), (0.84, 4.06), (1.02, 3.84), (1.08, 3.56), (1.1, 3.32)]
        drape(bm, 0.0, 0.06, 1.12, 0.64, profile, 150, 390, 20, 0.06, hem=tatter(1600, 0.4, 13), power=4)

    def fur(bm):
        r = random.Random(1601)
        for i in range(18):
            lon = 150 + 240 * i / 17
            d = sph(0, lon)
            p = Vector((1.1 * d.x, 3.9, 0.06 + 0.66 * d.z))
            out = Vector((d.x, 0, d.z)).normalized()
            ln = r.uniform(0.25, 0.45)
            spike(bm, p, p + out * ln * 0.5 + Vector((0, -ln, 0)), 0.09, seg=4, n=2)

    def brow(bm):
        surf = Blob((0, 4.62, 0.02), (0.72, 0.66, 0.72), lump=0.05, seed=1610, power=3.2)
        shell(bm, surf, 18, 58, 25, 155, 0.12, nu=10, nv=3, edge=lambda u: -5 * math.sin(u * math.pi) ** 2)
        for s in (1, -1):
            base = Vector((0.42 * s, 5.0, -0.3))
            spike(bm, base, base + Vector((0.3 * s, 0.32, 0.4)), 0.1, seg=5, n=3, bend=(0, 0.04, 0.04))

    return reuse("Inf_Ripper", col, IG.build_ripper, recolour={"*": "hl_rbone"},
                 extra=[("UpperTorso_Mantle", mantle, "hl_hide", 50), ("UpperTorso_Fur", fur, "hl_fur"),
                        ("Head_Brow", brow, "hl_rbone")])


# ---------------------------------------------------------------------------
# Inf_Brute: the Troll, huge and stone-skinned: the plates turned to weathered stone, horns, tusks, moss
# ---------------------------------------------------------------------------

def build_brute(col):
    def horns(bm):
        for s in (1, -1):
            base = Vector((0.5 * s, 5.05, 0.05))
            ctrl = [base, base + Vector((0.45 * s, 0.25, 0.1)), base + Vector((0.8 * s, 0.05, 0.3)),
                    base + Vector((0.9 * s, -0.25, 0.1)), base + Vector((0.78 * s, -0.42, -0.18))]
            sweep(bm, spline(ctrl, n=4), lambda t: 0.22 * (1 - t) ** 0.85 + 0.015, seg=7, tip=True)

    def tusks(bm):
        for s in (1, -1):
            base = Vector((0.32 * s, 4.18, -0.56))
            sweep(bm, spline([base, base + Vector((0.04 * s, 0.18, -0.08)), base + Vector((0.08 * s, 0.38, 0.0))], n=3),
                  lambda t: 0.08 * (1 - t) + 0.01, seg=6, tip=True)

    def moss(bm):
        # Moss in the cracks of the back and shoulders.
        r = random.Random(1700)
        for i in range(9):
            lon = 200 + 140 * r.random()
            lat = r.uniform(-20, 50)
            surf = Blob((0, 3.4, 0.16), (1.14, 0.9, 0.7), power=2.6)
            d = sph(lat, lon)
            blob(bm, surf.at(d, 0.12), (r.uniform(0.18, 0.3), 0.06, r.uniform(0.16, 0.26)), seg=8, rings=4,
                 rot=normal_frame(surf.normal(d)), lump=0.2, seed=1701 + i)

    recolour = {"UpperTorso_Mass": "hl_stone2", "*": "hl_stone"}
    return reuse("Inf_Brute", col, IG.build_brute, recolour=recolour,
                 extra=[("Head_Horns", horns, "hl_horn"), ("Head_Tusks", tusks, "hl_tusk"),
                        ("UpperTorso_Moss", moss, "hl_moss")])


# ---------------------------------------------------------------------------
# Inf_Leech: the Soulleech, pale and robed: the glowing tendrils kept, a hood and a robe
# ---------------------------------------------------------------------------

def build_leech(col):
    def robe_hood(bm):
        hood(bm, (0, 4.66, 0.06), (0.8, 0.8, 0.8), 1800, hem_lat=-50, rag=8, peak=0.45)

    def robe(bm):
        profile = [(0.5, 4.16), (0.86, 4.02), (1.0, 3.8), (1.02, 3.2), (1.06, 2.5), (1.12, 1.8), (1.18, 1.1)]
        drape(bm, 0.0, 0.0, 1.06, 0.6, profile, 0, 360, 28, 0.05, hem=tatter(1801, 0.35, 15), power=4)

    return reuse("Inf_Leech", col, IG.build_leech,
                 recolour={"UpperTorso_Tendrils": "hl_tendril", "UpperTorso_Pad": "hl_pad", "Glow": "hl_soul"},
                 extra=[("Head_Hood", robe_hood, "hl_robe", 55), ("UpperTorso_Robe", robe, "hl_robe", 55)])


# ---------------------------------------------------------------------------
# Inf_Stalker: the Pale Knight, an armoured rider-shape in pale tarnished steel: a closed great helm with a cold
# slit, a torn plume, cuirass, layered pauldrons, vambraces, faulds, greaves, a long tattered cape
# ---------------------------------------------------------------------------

def build_stalker(col):
    helm_surf = Blob((0, 4.64, 0.02), (0.72, 0.78, 0.74), power=3.4, lump=0.01, seed=1900,
                     shape=lambda d: 1.0 + 0.08 * max(0.0, -d.z) * max(0.0, -d.y))

    def helm(bm):
        # Closed great helm: the crown, the back and sides, the face plate below the eye slit, a ridge.
        shell(bm, helm_surf, 8, 89, 0, 360, 0.1, nu=20, nv=6)
        shell(bm, helm_surf, -70, 8, 135, 405, 0.1, nu=16, nv=5)
        shell(bm, helm_surf, -70, -2, 45, 135, 0.1, nu=8, nv=5)
        sweep(bm, [helm_surf.at(sph(lat, 90), 0.04) for lat in range(-60, 90, 10)] +
              [helm_surf.at(sph(lat, 270), 0.04) for lat in range(80, -70, -10)], 0.05, seg=4, cap=True)
        for k in range(6):                                            # breaths on the right cheek
            d = sph(-25 - 6 * k, 60)
            blob(bm, helm_surf.at(d, 0.02), (0.05, 0.015, 0.05), seg=6, rings=3, rot=normal_frame(helm_surf.normal(d)))

    def slit(bm):
        # The eye slit's cold light, set a little into the helm.
        for x0, x1 in ((-0.46, -0.06), (0.06, 0.46)):
            p0 = helm_surf.at(Vector((x0, 0.04, -0.75)), -0.03)
            p1 = helm_surf.at(Vector((x1, 0.04, -0.75)), -0.03)
            sweep(bm, [p0, (p0 + p1) / 2 + Vector((0, 0.02, -0.02)), p1], 0.035, seg=5, flat=0.6, up=(0, 1, 0))

    def plume(bm):
        r = random.Random(1910)
        base = helm_surf.at(sph(80, 270), 0.04)
        for i in range(9):
            a = (i - 4) * 0.09
            ln = r.uniform(1.4, 2.0)
            ctrl = [base + Vector((a * 0.4, 0, 0)), base + Vector((a, 0.35, 0.35)), base + Vector((a * 1.4, 0.1, 0.9)),
                    base + Vector((a * 1.6, -ln * 0.6, 1.1 + 0.2 * r.random()))]
            sweep(bm, spline(ctrl, n=3), lambda t: 0.09 * (1 - 0.7 * t), seg=4, flat=0.3, up=(1, 0, 0), tip=True)

    def cuirass(bm):
        surf = Blob((0, 3.22, 0.0), (1.1, 0.96, 0.64), power=2.8, lump=0.01, seed=1920,
                    shape=lambda d: 1.0 + 0.1 * max(0.0, -d.z) * (1 - abs(d.y)))
        shell(bm, surf, -50, 60, 0, 360, 0.1, nu=22, nv=6)
        for lat in (-20, 10, 40):                                    # lames
            pts = [surf.at(sph(lat, lon), 0.03) for lon in range(20, 165, 15)]
            sweep(bm, pts, 0.03, seg=4)

    def gorget(bm):
        lathe_on(bm, (0, 3.92, 0.02), (0, 1, 0), [(0.0, 0.78), (0.12, 0.72), (0.26, 0.56), (0.3, 0.5)], seg=16,
                 squash=(1.0, 0.82))

    def pauldron(s):
        def build(bm):
            for k, (c, rad, lat0, lat1, th) in enumerate((
                ((1.52 * s, 3.8, 0.0), (0.8, 0.66, 0.76), 26, 89, 0.1),
                ((1.56 * s, 3.62, 0.0), (0.86, 0.72, 0.82), 0, 34, 0.09),
                ((1.6 * s, 3.44, 0.0), (0.9, 0.76, 0.86), -22, 8, 0.08),
            )):
                surf = Blob(c, rad, power=2.6, lump=0.01, seed=1930 + 3 * k + s)
                lon0, lon1 = (-120, 120) if s > 0 else (60, 300)
                shell(bm, surf, lat0, lat1, lon0, lon1, th, nu=12, nv=2)
        return build

    def vambrace(s):
        def build(bm):
            surf = Blob((1.5 * s, 2.36, 0.0), (0.6, 0.66, 0.6), power=3.4, lump=0.01, seed=1940 + s)
            shell(bm, surf, -62, 58, 0, 360, 0.08, nu=14, nv=4)
        return build

    def faulds(bm):
        for k in range(3):
            y = 2.3 - 0.24 * k
            surf = Blob((0, y, 0.0), (1.1 + 0.04 * k, 0.3, 0.64 + 0.03 * k), power=3.0)
            shell(bm, surf, -40, 50, 0, 360, 0.07, nu=18, nv=2)

    def greave(s):
        def build(bm):
            surf = Blob((0.5 * s, 0.7, -0.02), (0.6, 0.62, 0.6), power=3.6, lump=0.01, seed=1950 + s)
            shell(bm, surf, -70, 70, 0, 360, 0.08, nu=14, nv=4)
            lathe_on(bm, (0.5 * s, 1.12, -0.3), (0, 0, -1), [(0.0, 0.2), (0.12, 0.16), (0.16, 0.0)], seg=8)   # knee
        return build

    def cape(bm):
        cloak(bm, 1960, top=4.05, hem=0.55, width=1.1, depth=0.68, lon0=196, lon1=344, rag=0.7, thick=0.05)

    spec = [
        ("Head_Helm", helm, "hl_pale", 40),
        ("Glow_Head", slit, "hl_cold"),
        ("Head_Plume", plume, "hl_plume", 55),
        ("UpperTorso_Cuirass", cuirass, "hl_pale", 40),
        ("UpperTorso_Gorget", gorget, "hl_pale2", 40),
        ("RightUpperArm_Pauldron", pauldron(1), "hl_pale", 40),
        ("LeftUpperArm_Pauldron", pauldron(-1), "hl_pale", 40),
        ("RightLowerArm_Vambrace", vambrace(1), "hl_pale2", 40),
        ("LeftLowerArm_Vambrace", vambrace(-1), "hl_pale2", 40),
        ("LowerTorso_Faulds", faulds, "hl_pale2", 40),
        ("RightLowerLeg_Greave", greave(1), "hl_pale2", 40),
        ("LeftLowerLeg_Greave", greave(-1), "hl_pale2", 40),
        ("UpperTorso_Cape", cape, "hl_dark", 55),
    ]
    return IG.gear("Inf_Stalker", col, spec)


# ---------------------------------------------------------------------------
# Boss_Matriarch: the Drowned Queen, barnacled and kelp-haired with the anchor chain (kept), crowned in coral
# and tarnished gold with sea-pearls, a waterlogged mantle on her shoulders
# ---------------------------------------------------------------------------

def build_matriarch(col):
    def crown(bm):
        # A tarnished gold band round the brow with coral spires growing out of it.
        lathe_on(bm, (0, 5.02, 0.0), (0, 1, 0), [(0.0, 0.74), (0.08, 0.76), (0.2, 0.74), (0.24, 0.7)], seg=20)

    def coral(bm):
        r = random.Random(2000)
        for i in range(9):
            a = 2 * math.pi * i / 9 + 0.2
            base = Vector((0.72 * math.cos(a), 5.2, 0.72 * math.sin(a)))
            out = Vector((math.cos(a), 0, math.sin(a)))
            h = 0.6 + 0.35 * (1 if i % 2 == 0 else 0) + r.uniform(0, 0.15)
            tip = base + out * 0.18 + Vector((0, h, 0))
            sweep(bm, spline([base, base + Vector((0, h * 0.5, 0)) + out * 0.05, tip], n=3),
                  lambda t: 0.09 * (1 - 0.75 * t) + 0.01, seg=5, tip=True)
            if i % 2 == 0:                                            # a branch
                mid = base + Vector((0, h * 0.45, 0))
                side = Vector((-math.sin(a), 0, math.cos(a)))
                spike(bm, mid, mid + side * 0.25 + Vector((0, 0.3, 0)), 0.05, seg=4, n=2)

    def pearls(bm):
        for i in range(6):
            a = 2 * math.pi * i / 6 + 0.5
            blob(bm, (0.78 * math.cos(a), 5.12, 0.78 * math.sin(a)), (0.08, 0.08, 0.08), seg=6, rings=4)

    def mantle(bm):
        profile = [(0.6, 4.3), (0.95, 4.16), (1.12, 3.9), (1.2, 3.55), (1.24, 3.2)]
        drape(bm, 0.0, 0.0, 1.22, 1.06, profile, 0, 360, 26, 0.06, hem=tatter(2010, 0.7, 15), power=3)

    return reuse("Boss_Matriarch", col, IG.build_matriarch,
                 extra=[("Head_Crown", crown, "hl_gold", 40), ("Head_Coral", coral, "hl_coral"),
                        ("Glow_Head", pearls, "hl_qglow"), ("UpperTorso_Mantle", mantle, "hl_sea", 55)])


# ---------------------------------------------------------------------------
# Boss_Warden: the Frost Giant, rime-crusted iron plates over furs (the plates, cores and ice kept), a horned
# iron helm, a frosted beard hung with icicles, a fur mantle
# ---------------------------------------------------------------------------

def build_warden(col):
    helm = Blob((0, 4.66, 0.04), (0.76, 0.74, 0.76), lump=0.02, seed=2100, power=3.2)

    def helm_build(bm):
        shell(bm, helm, 20, 89, 0, 360, 0.13, nu=18, nv=4)
        lathe_on(bm, (0, 4.86, 0.04), (0, 1, 0), [(0.0, 0.82), (0.1, 0.84), (0.18, 0.8)], seg=20)   # brow band
        sweep(bm, [helm.at(sph(lat, 90), 0.05) for lat in (22, 50, 80)] + [helm.at(sph(lat, 270), 0.05) for lat in (80, 50, 22)],
              0.07, seg=5)
        shell(bm, helm, -20, 22, 100, 260, 0.11, nu=10, nv=2, edge=lambda u: -4 * abs(math.sin(u * math.pi * 3)))  # nasal

    def horns(bm):
        for s in (1, -1):
            base = helm.at(sph(40, 0 if s > 0 else 180), -0.05)
            ctrl = [base, base + Vector((0.35 * s, 0.2, 0.05)), base + Vector((0.7 * s, 0.55, 0.15)),
                    base + Vector((0.85 * s, 1.05, 0.05)), base + Vector((0.78 * s, 1.4, -0.2))]
            sweep(bm, spline(ctrl, n=4), lambda t: 0.22 * (1 - t) ** 0.8 + 0.02, seg=8, tip=True)

    def beard(bm):
        # A frosted beard from the cheeks and chin, down onto the chest.
        surf = Blob((0, 4.08, -0.52), (0.62, 0.72, 0.36), lump=0.12, seed=2110,
                    shape=lambda d: 1.0 + 0.35 * max(0.0, -d.y))
        surf.build(bm, seg=14, rings=8)
        r = random.Random(2111)
        for i in range(7):
            x = (i - 3) * 0.16
            base = Vector((x, 3.7 - 0.06 * abs(i - 3), -0.68))
            sweep(bm, [base, base + Vector((x * 0.1, -0.35, -0.04)), base + Vector((x * 0.15, -0.6 - 0.2 * r.random(), 0.0))],
                  lambda t: 0.1 * (1 - t) + 0.01, seg=5, tip=True)

    def beard_ice(bm):
        r = random.Random(2112)
        for i in range(8):
            x = (i - 3.5) * 0.15
            base = Vector((x, 3.42 - 0.05 * abs(i - 3.5), -0.62))
            ice_crystal(bm, base, (0, -1, 0), r.uniform(0.3, 0.55), 0.05, seg=4, phase=r.random())

    def furs(bm):
        r = random.Random(2120)
        n = 22
        for i in range(n):
            a = 2 * math.pi * i / n
            p = Vector((1.18 * math.cos(a), 4.0 + 0.06 * math.sin(a * 3), 0.72 * math.sin(a)))
            blob(bm, p, (0.34, 0.26, 0.3), seg=8, rings=5, lump=0.2, seed=2121 + i)
        for s in (1, -1):
            blob(bm, (1.45 * s, 4.05, 0.0), (0.62, 0.36, 0.6), seg=10, rings=6, lump=0.18, seed=2150 + s)

    return reuse("Boss_Warden", col, IG.build_warden, drop=("Head_Plate", "Head_Ice"),
                 recolour={"Glow": "hl_frost", "UpperTorso_Ice": "hl_ice", "RightUpperArm_Ice": "hl_ice",
                           "LeftUpperArm_Ice": "hl_ice", "RightLowerArm_Ice": "hl_ice", "LeftLowerArm_Ice": "hl_ice",
                           "*": "hl_frostiron"},
                 extra=[("Head_Helm", helm_build, "hl_frostiron", 40), ("Head_Horns", horns, "hl_horn"),
                        ("Head_Beard", beard, "hl_furs", 55), ("Head_Icicles", beard_ice, "hl_ice", 30),
                        ("UpperTorso_Furs", furs, "hl_furs")])


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------

import dragon_grounded  # noqa: E402  (Boss_Dragon)

HOLLOW_BUILDERS = {
    "Inf_Shambler": build_shambler,
    "Inf_Runner": build_runner,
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
    "Boss_Dragon": dragon_grounded.build_dragon,
}
# The kind each set is for (Enemies.luau), and what players call it, for the review sheets.
HOLLOW_KIND = {
    "Inf_Shambler": ("Shambler", "Husk"), "Inf_Runner": ("Runner", "Ghoul"), "Inf_Bloater": ("Bloater", "Rotbelly"),
    "Inf_Howler": ("Howler", "Banshee"), "Inf_Spitter": ("Spitter", "Wretch"), "Inf_Binder": ("Binder", "Wight"),
    "Inf_Ripper": ("Ripper", "Ravager"), "Inf_Brute": ("Brute", "Troll"), "Inf_Leech": ("Leech", "Soulleech"),
    "Inf_Stalker": ("Stalker", "the Pale Knight"), "Boss_Matriarch": ("Matriarch", "the Drowned Queen"),
    "Boss_Warden": ("Warden", "the Frost Giant"), "Boss_Dragon": ("Dragon", "Cindermaw"),
}

props.BUILDERS.update(HOLLOW_BUILDERS)
props.HAS_MARKERS.update(HOLLOW_BUILDERS)
props.MARKER_NAMES.update(dragon_grounded.JOINT_MARKERS)
