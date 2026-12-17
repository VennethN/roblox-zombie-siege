"""EvacBoat (docs/ASSETS.md props table): a small fishing trawler for the Low Tide evac, registered into
props.BUILDERS.

Props frame (like gadgets_grounded.py): the bow towards Blender +Y (the contract's "Nose towards +Y"; the FBX
export maps Blender +Y to Roblox -Z, so the bow ends up along the CFrame's LookVector), up +Z, starboard +X.
Unlike the other props the origin is not the bottom centre: it is on the waterline, amidships, because the game
moves the boat with model:PivotTo(cf) where cf is at water level. The hull draws about 1.5 studs below it. A
`Pivot` marker cube sits at the origin so the waterline survives the import (AssetLoader turns `Pivot` into an
attachment, like the other point markers).

About 30 studs long: the stem at y = +15, the rudder's trailing edge at y = -15, so the model is centred on the
origin along its length and across its beam.
"""

import math

import bmesh  # noqa: F401
from mathutils import Vector

import props
import props_grounded as PG
from props_grounded import add_finish, box, cyl, gpart, marker, torus

for _name, _key, _rgb, _rough in (
    ("boat_hull", "paint", (0.36, 0.13, 0.10), 0.6),        # worn dark red hull
    ("boat_deck", "wood", (0.44, 0.36, 0.26), 0.8),
    ("boat_cabin", "paint", (0.80, 0.78, 0.71), 0.55),      # weathered white deckhouse
    ("boat_glass", "glass", (0.52, 0.62, 0.66), 0.05),
    ("boat_mast", "steel", (0.56, 0.57, 0.58), 0.45),
    ("boat_rail", "steel", (0.64, 0.65, 0.64), 0.4),
    ("boat_lamp", "paint", (0.16, 0.17, 0.18), 0.5),
    ("boat_glow", "glow", (1.0, 0.90, 0.75), 0.4),           # the game lights EvacBoat's Glow warm white
    ("boat_fender", "rubber", (0.07, 0.07, 0.075), 0.9),
    ("boat_gear", "paint", (0.62, 0.36, 0.14), 0.55),       # gantry, net drum and winch in dull orange
    ("boat_nav_red", "glow", (0.95, 0.16, 0.12), 0.4),
    ("boat_nav_green", "glow", (0.20, 0.85, 0.35), 0.4),
):
    add_finish(_name, _key, _rgb, _rough)

# Hull stations from the transom to the stem: (y, half-beam at the deck, deck height, gunwale height, keel height,
# section squareness: 2 = round bilge, 4 = full U, under 2 = V)
STATIONS = [
    (-14.75, 3.45, 1.72, 2.44, -0.55, 3.0),
    (-14.1, 3.95, 1.70, 2.42, -1.0, 3.0),
    (-12.5, 4.3, 1.66, 2.38, -1.32, 3.2),
    (-9.5, 4.45, 1.62, 2.36, -1.42, 3.4),
    (-5.0, 4.5, 1.60, 2.36, -1.45, 3.5),
    (0.0, 4.5, 1.62, 2.40, -1.45, 3.5),
    (4.0, 4.42, 1.70, 2.52, -1.45, 3.2),
    (7.5, 4.15, 1.86, 2.74, -1.42, 2.6),
    (10.5, 3.55, 2.10, 3.06, -1.32, 2.0),
    (12.5, 2.75, 2.34, 3.38, -1.12, 1.6),
    (13.7, 1.6, 2.56, 3.66, -0.62, 1.3),
    (14.46, 0.08, 2.76, 3.92, 0.45, 1.1),
]
BULWARK = 0.14      # bulwark thickness
CAMBER = 0.08       # deck crown at the centreline
SECTION_POINTS = 6  # points from the keel to the deck edge


def rake(v):
    """Rakes the bow: the stem leans forward towards the top (applied to every vertex near the bow)."""
    t = max(0.0, min(1.0, (v[1] - 10.0) / 5.0))
    f = t * t * (3.0 - 2.0 * t)
    return Vector((v[0], v[1] + 0.2 * f * (v[2] - 1.2), v[2]))


def flare(y):
    """The bulwark leans out more towards the bow."""
    return 0.06 + 0.22 * max(0.0, (y - 4.0) / 11.0) ** 1.5


def half_section(st):
    """Half section (x >= 0) at a station: keel, bilge and topsides to the deck edge, bulwark, deck to the
    centreline. Returns [(x, z)]."""
    y, b, zd, zg, zk, p = st
    pts = [(0.0, zk)]
    for i in range(1, SECTION_POINTS):
        a = 0.5 * math.pi * i / (SECTION_POINTS - 1)
        x = b * math.sin(a) ** (2.0 / p)
        z = zd - (zd - zk) * math.cos(a) ** (2.0 / p)
        pts.append((x, z))
    bg = b + flare(y)
    t = min(BULWARK, b * 0.45)
    pts += [(bg, zg), (bg - t, zg), (max(0.02, b - t), zd), (0.0, zd + CAMBER * min(1.0, b / 2.0))]
    return pts


def loop(st):
    """Closed section loop at a station (Blender x, z), keel first, starboard up, port down."""
    half = half_section(st)
    right = half[1:-1]
    return [half[0]] + right + [half[-1]] + [(-x, z) for x, z in reversed(right)]


def hull(bm):
    rings = []
    for st in STATIONS:
        rings.append([bm.verts.new(rake((x, st[0], z))) for x, z in loop(st)])
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    # Ends: the transom below the deck as one convex face, its bulwark ends as quads; the stem the same.
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        half = SECTION_POINTS + 4 - 1                     # index of the deck centre in the loop
        k = SECTION_POINTS - 1                            # starboard deck edge (outer)
        lower = [ring[0]] + ring[1:k + 1] + [ring[k + 3], ring[half], ring[n - k - 3]] + ring[n - k:n]
        faces = [lower, [ring[k], ring[k + 1], ring[k + 2], ring[k + 3]],
                 [ring[n - k], ring[n - k - 3], ring[n - k - 2], ring[n - k - 1]]]
        for f in faces:
            bm.faces.new(list(reversed(f)) if flip else f)
    # keel bar, skeg and rudder
    box(bm, (0, -0.5, -1.5), (0.22, 24.0, 0.14), 0.04)
    box(bm, (0, -13.3, -1.1), (0.2, 2.2, 0.9), 0.05)
    box(bm, (0, -14.55, -0.62), (0.12, 0.85, 1.5), 0.04)
    cyl(bm, (0, -14.15, -1.42), (0, -14.15, 0.3), 0.06, 8)               # rudder stock
    # rubbing strakes along both sides just under the deck edge
    for s in (1, -1):
        pts = []
        for st in STATIONS[1:-1]:
            y, b, zd = st[0], st[1], st[2]
            pts.append(rake((s * (b + flare(y) * 0.3 + 0.06), y, zd - 0.12)))
        for a, b_ in zip(pts, pts[1:]):
            cyl(bm, a, b_, 0.1, 6)


def deck(bm):
    """Wooden deck planking on the hull's deck between the bulwarks, from the transom to the foredeck."""
    rows = []
    for st in STATIONS[:-1]:
        y, b, zd = st[0], st[1], st[2]
        w = max(0.05, b - BULWARK - 0.03)
        zc = zd + CAMBER * min(1.0, b / 2.0)
        rows.append([Vector((-w, y, zd + 0.012)), Vector((0, y, zc + 0.012)), Vector((w, y, zd + 0.012)),
                     Vector((w, y, zd + 0.06)), Vector((0, y, zc + 0.06)), Vector((-w, y, zd + 0.06))])
    rings = [[bm.verts.new(rake(p)) for p in r] for r in rows]
    for a, b in zip(rings, rings[1:]):
        for i in range(6):
            j = (i + 1) % 6
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def deck_z(y):
    """Deck height at y (linear between stations)."""
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= y <= b[0]:
            f = (y - a[0]) / (b[0] - a[0])
            return a[2] + (b[2] - a[2]) * f
    return STATIONS[0][2] if y < STATIONS[0][0] else STATIONS[-1][2]


def half_beam(y):
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= y <= b[0]:
            f = (y - a[0]) / (b[0] - a[0])
            return a[1] + (b[1] - a[1]) * f
    return STATIONS[0][1] if y < STATIONS[0][0] else STATIONS[-1][1]


# Deckhouse layout
HOUSE = (-1.0, 7.1, 2.75, 4.15)                 # lower deckhouse: y0, y1, half-width, roof height
WHEEL = (3.2, 7.0, 7.6, 2.45, 4.15, 6.35)       # wheelhouse: y0, front y at the bottom, front y at the top,
                                                # half-width, floor, roof


def wheel_front_y(z):
    _y0, yb, yt, _w, z0, z1 = WHEEL
    return yb + (yt - yb) * (z - z0) / (z1 - z0)


def cabin(bm):
    y0, y1, w, top = HOUSE
    box(bm, (0, (y0 + y1) / 2, (1.5 + top) / 2), (2 * w, y1 - y0, top - 1.5), 0.12, seg=2)
    box(bm, (0, (y0 + y1) / 2 - 0.05, top + 0.06), (2 * w + 0.16, y1 - y0 + 0.2, 0.12), 0.04)   # roof lip
    # wheelhouse with a raked front: built as a prism from its side profile
    wy0, yb, yt, ww, z0, z1 = WHEEL
    prof = [(wy0, z0), (yb, z0), (yt, z1), (wy0, z1)]
    PG.side(bm, prof, -ww, ww, 0.08)
    box(bm, (0, (wy0 + yt) / 2 + 0.1, z1 + 0.08), (2 * ww + 0.4, yt - wy0 + 0.6, 0.16), 0.05)   # roof with a visor
    # door on the starboard side of the deckhouse and a hatch aft
    box(bm, (w + 0.02, 1.6, 2.85), (0.06, 1.0, 1.9), 0.04)
    box(bm, (0, y0 - 0.02, 2.75), (1.1, 0.06, 1.9), 0.04)


def glass(bm):
    wy0, yb, yt, ww, z0, z1 = WHEEL
    # front: four panes on the raked face
    za, zb = 4.95, 5.95
    for x in (-1.68, -0.56, 0.56, 1.68):
        ya, yb2 = wheel_front_y(za), wheel_front_y(zb)
        c = Vector((x, (ya + yb2) / 2 + 0.03, (za + zb) / 2))
        ang = math.atan2(yb2 - ya, zb - za)
        box(bm, c, (0.96, 0.05, math.hypot(yb2 - ya, zb - za)), 0.02, rot=PG.rx(-math.degrees(ang)))
    for s in (1, -1):                                         # sides of the wheelhouse
        for y in (4.3, 5.75):
            box(bm, (s * (ww + 0.02), y, 5.45), (0.05, 1.15, 0.95), 0.02)
        for y in (0.6, 2.9, 5.1):                             # portholes in the deckhouse
            cyl(bm, (s * (HOUSE[2] - 0.02), y, 3.15), (s * (HOUSE[2] + 0.04), y, 3.15), 0.32, 12)
    for x in (-1.2, 1.2):                                     # back of the wheelhouse
        box(bm, (x, wy0 - 0.02, 5.45), (1.0, 0.05, 0.9), 0.02)


def mast(bm):
    wy0, _yb, yt, _ww, _z0, z1 = WHEEL
    roof = z1 + 0.16
    my = 5.0
    cyl(bm, (0, my, roof), (0, my, 12.6), 0.15, 10, r2=0.1)
    cyl(bm, (-1.5, my, 10.8), (1.5, my, 10.8), 0.07, 8)                     # crosstree
    for s in (1, -1):                                                      # stays to the roof corners
        cyl(bm, (0, my, 12.2), (s * 2.3, wy0 + 0.2, roof), 0.025, 4)
        cyl(bm, (0, my, 11.6), (s * 2.2, yt - 0.2, roof), 0.025, 4)
    box(bm, (0, 4.0, roof + 0.25), (0.4, 0.4, 0.5), 0.05)                  # radar pedestal
    box(bm, (0, 4.0, roof + 0.58), (2.4, 0.22, 0.14), 0.05)                # radar bar
    cyl(bm, (0, my, roof), (0, my, roof + 0.4), 0.3, 10)                    # mast step
    # exhaust stack aft on the deckhouse roof
    cyl(bm, (1.3, 0.4, HOUSE[3]), (1.3, 0.4, 7.4), 0.34, 12)
    cyl(bm, (1.3, 0.4, 7.4), (1.3, 0.4, 7.55), 0.4, 12)


def rail(bm):
    wy0, _yb, yt, ww, _z0, z1 = WHEEL
    roof = z1 + 0.16
    # rail round the wheelhouse roof
    corners = [(-ww - 0.12, wy0 + 0.1), (ww + 0.12, wy0 + 0.1), (ww + 0.12, yt + 0.25), (-ww - 0.12, yt + 0.25)]
    for (xa, ya), (xb, yb) in zip(corners, corners[1:] + corners[:1]):
        n = max(1, int(math.hypot(xb - xa, yb - ya) / 1.3))
        for i in range(n):
            f = i / n
            x, y = xa + (xb - xa) * f, ya + (yb - ya) * f
            cyl(bm, (x, y, roof), (x, y, roof + 0.85), 0.04, 5)
        cyl(bm, (xa, ya, roof + 0.85), (xb, yb, roof + 0.85), 0.045, 5)
        cyl(bm, (xa, ya, roof + 0.45), (xb, yb, roof + 0.45), 0.035, 5)
    # stanchions and rails along the foredeck bulwarks, meeting at the bow
    for s in (1, -1):
        pts = []
        for y in (8.0, 9.4, 10.8, 11.9, 12.9, 13.6):
            b = half_beam(y) + flare(y) - 0.08
            pts.append(Vector((s * b, y, gunwale_z(y))))
        top = [rake(p + Vector((0, 0, 0.8))) for p in pts] + [rake((0, 14.3, gunwale_z(14.3) + 0.8))]
        mid = [rake(p + Vector((0, 0, 0.42))) for p in pts]
        for p, t in zip(pts, top):
            cyl(bm, rake(p), t, 0.04, 5)
        for a, b in zip(top, top[1:]):
            cyl(bm, a, b, 0.045, 5)
        for a, b in zip(mid, mid[1:]):
            cyl(bm, a, b, 0.035, 5)


def gunwale_z(y):
    for a, b in zip(STATIONS, STATIONS[1:]):
        if a[0] <= y <= b[0]:
            f = (y - a[0]) / (b[0] - a[0])
            return a[3] + (b[3] - a[3]) * f
    return STATIONS[0][3] if y < STATIONS[0][0] else STATIONS[-1][3]


# Gantry at the stern
GANTRY_Y = -13.7
GANTRY_TOP = 7.0


def lamp(bm):
    wy0, _yb, yt, ww, _z0, z1 = WHEEL
    roof = z1 + 0.16
    box(bm, (0, 5.0, 12.05), (0.34, 0.34, 0.4), 0.05)                       # masthead light housing
    for s in (1, -1):                                                      # floods aft on the roof
        box(bm, (s * 1.7, wy0 + 0.15, roof + 0.95), (0.5, 0.36, 0.36), 0.05, rot=PG.rx(25))
        cyl(bm, (s * 1.7, wy0 + 0.3, roof), (s * 1.7, wy0 + 0.22, roof + 0.8), 0.04, 5)
    for s in (1, -1):                                                      # floods on the gantry, facing the deck
        box(bm, (s * 0.7, GANTRY_Y + 0.25, GANTRY_TOP - 0.35), (0.46, 0.34, 0.34), 0.05, rot=PG.rx(-35))
    # searchlight on the wheelhouse roof, facing forward
    cyl(bm, (1.1, yt - 0.3, roof + 0.55), (1.1, yt + 0.25, roof + 0.55), 0.26, 12)
    cyl(bm, (1.1, yt - 0.1, roof), (1.1, yt - 0.1, roof + 0.32), 0.07, 6)
    for s in (1, -1):                                                      # sidelight boxes on the wheelhouse
        box(bm, (s * (ww + 0.12), 6.6, 5.0), (0.22, 0.34, 0.26), 0.03)


def glow(bm):
    wy0, _yb, yt, _ww, _z0, z1 = WHEEL
    roof = z1 + 0.16
    cyl(bm, (0, 5.0, 12.25), (0, 5.0, 12.5), 0.12, 10)                      # masthead light
    for s in (1, -1):                       # flood lenses on the housings' faces (rotated with them)
        box(bm, (s * 1.7, wy0 + 0.15 - 0.185, roof + 0.95), (0.4, 0.04, 0.28), 0.02, rot=PG.rx(25),
            pivot=(s * 1.7, wy0 + 0.15, roof + 0.95))
        box(bm, (s * 0.7, GANTRY_Y + 0.25 + 0.175, GANTRY_TOP - 0.35), (0.38, 0.04, 0.26), 0.02, rot=PG.rx(-35),
            pivot=(s * 0.7, GANTRY_Y + 0.25, GANTRY_TOP - 0.35))
    cyl(bm, (1.1, yt + 0.25, roof + 0.55), (1.1, yt + 0.29, roof + 0.55), 0.22, 12)   # searchlight lens


def nav_port(bm):
    box(bm, (-(WHEEL[3] + 0.24), 6.62, 5.0), (0.03, 0.26, 0.18), 0.01)


def nav_starboard(bm):
    box(bm, (WHEEL[3] + 0.24, 6.62, 5.0), (0.03, 0.26, 0.18), 0.01)


def fenders(bm):
    for s in (1, -1):
        for y in (-10.5, -6.5, -2.5, 1.5):
            b = half_beam(y) + flare(y)
            zg = gunwale_z(y)
            c = Vector((s * (b + 0.2), y, 1.05))
            torus(bm, c, 0.4, 0.16, seg=8, rseg=4, axis="X")
            cyl(bm, (s * (b + 0.05), y, zg), (s * (b + 0.2), y, 1.4), 0.025, 4)     # rope to the gunwale


def gear(bm):
    # A-frame gantry over the stern with a hanging block
    for s in (1, -1):
        foot = Vector((s * 3.55, GANTRY_Y + 0.5, gunwale_z(GANTRY_Y + 0.5)))
        head = Vector((s * 0.9, GANTRY_Y, GANTRY_TOP))
        cyl(bm, foot, head, 0.17, 8)
        box(bm, foot, (0.5, 0.5, 0.12), 0.03)
    cyl(bm, (-1.05, GANTRY_Y, GANTRY_TOP), (1.05, GANTRY_Y, GANTRY_TOP), 0.18, 8)
    cyl(bm, (0, GANTRY_Y, GANTRY_TOP - 0.18), (0, GANTRY_Y, GANTRY_TOP - 1.1), 0.03, 4)
    box(bm, (0, GANTRY_Y, GANTRY_TOP - 1.25), (0.22, 0.32, 0.38), 0.05)
    # net drum on the aft deck
    zd = deck_z(-10.5)
    cyl(bm, (-1.7, -10.5, zd + 0.85), (1.7, -10.5, zd + 0.85), 0.5, 14)
    for x in (-1.75, 1.75):
        cyl(bm, (x - 0.06, -10.5, zd + 0.85), (x + 0.06, -10.5, zd + 0.85), 0.8, 14)
        box(bm, (x * 1.06, -10.5, zd + 0.45), (0.14, 0.5, 0.9), 0.03)
    # winch forward of it and a fish-hold hatch
    zd = deck_z(-3.0)
    box(bm, (0, -2.9, zd + 0.42), (1.6, 0.9, 0.8), 0.06)
    for x in (-1.05, 1.05):
        cyl(bm, (x - 0.25, -2.9, zd + 0.55), (x + 0.25, -2.9, zd + 0.55), 0.3, 10)
    zd = deck_z(-6.6)
    box(bm, (0, -6.6, zd + 0.22), (2.2, 1.8, 0.4), 0.05)
    # bollards on the deck corners
    for y in (-13.2, 9.6):
        for s in (1, -1):
            x = s * (half_beam(y) - 0.65)
            zd = deck_z(y)
            cyl(bm, (x, y, zd), (x, y, zd + 0.45), 0.16, 8)
            cyl(bm, (x, y, zd + 0.45), (x, y, zd + 0.52), 0.22, 8)


def build_evac_boat(col):
    p = "EvacBoat"
    return [
        gpart(p + "__Hull", hull, "boat_hull", col),
        gpart(p + "__Deck", deck, "boat_deck", col, smooth=False),
        gpart(p + "__Cabin", cabin, "boat_cabin", col),
        gpart(p + "__Glass", glass, "boat_glass", col),
        gpart(p + "__Mast", mast, "boat_mast", col),
        gpart(p + "__Rail", rail, "boat_rail", col),
        gpart(p + "__Lamp", lamp, "boat_lamp", col),
        gpart(p + "__Glow", glow, "boat_glow", col),
        gpart(p + "__NavPort", nav_port, "boat_nav_red", col, smooth=False),
        gpart(p + "__NavStarboard", nav_starboard, "boat_nav_green", col, smooth=False),
        gpart(p + "__Fenders", fenders, "boat_fender", col),
        gpart(p + "__Gear", gear, "boat_gear", col),
        marker(p, "Pivot", (0, 0, 0), col),
    ]


BOAT_PARTS = ["Hull", "Deck", "Cabin", "Glass", "Mast", "Rail", "Lamp", "Glow", "NavPort", "NavStarboard", "Fenders",
              "Gear"]

props.BUILDERS["EvacBoat"] = build_evac_boat
props.PROP_PARTS["EvacBoat"] = BOAT_PARTS
props.MARKER_NAMES = set(props.MARKER_NAMES) | {"Pivot"}
