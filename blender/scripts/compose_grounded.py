"""Labelled review sheets for the grounded rebuild (plain Python + Pillow).

    python3 blender/scripts/compose_grounded.py [sheet ...]

Reads blender/build/previews_grounded/layout.json (written by render_grounded.py) and writes
assets/previews/sheet_grounded_weapons.png, sheet_kits.png, sheet_grounded_props.png,
sheet_grounded_anims.png, sheet_grounded_infected.png, sheet_grounded_holds.png,
sheet_grounded_infected_gear.png (the Inf_*/Boss_* accessories and their silhouettes) and
sheet_grounded_evacboat.png (which also reads assets/models/EvacBoat.fbx). Arguments pick sheets: weapons, kits,
props, holds, anims, gear, boat (nothing = all).
"""

import json
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
RAW = os.path.join(REPO, "blender", "build", "previews_grounded")
OUT = os.path.join(REPO, "assets", "previews")

BG = (24, 26, 30)
ROW_BG = (34, 37, 43)
TEXT = (236, 238, 240)
DIM = (170, 178, 190)
MARKER_COLOURS = {
    "Grip": (255, 255, 255), "Sight": (60, 220, 255), "Support": (255, 220, 40), "Muzzle": (255, 70, 60),
    "Eject": (255, 150, 40),
}


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:  # Pillow < 10.1
        return ImageFont.load_default()


def save(sheet, name):
    path = os.path.join(OUT, name)
    sheet.quantize(colors=256, method=Image.Quantize.FASTOCTREE).save(path, optimize=True)
    print("SHEET", os.path.relpath(path, REPO), sheet.size)


def stack(rows, title, name, subtitle=None):
    w = max(r.size[0] for r in rows)
    top = 64 if subtitle is None else 88
    total = top + sum(r.size[1] for r in rows) + 6 * len(rows)
    sheet = Image.new("RGB", (w, total), BG)
    d = ImageDraw.Draw(sheet)
    d.text((14, 14), title, fill=TEXT, font=font(30))
    if subtitle:
        d.text((14, 54), subtitle, fill=DIM, font=font(17))
    y = top
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.size[1] + 6
    save(sheet, name)


def draw_markers(im, view, scale):
    d = ImageDraw.Draw(im)
    w, h = im.size
    line = view.get("sight_line")
    if line:
        (x0, y0), (x1, y1) = line
        d.line((x0 * w, y0 * h, x1 * w, y1 * h), fill=MARKER_COLOURS["Sight"], width=1)
    f = font(int(15 * scale + 4))
    for name, (x, y) in view["markers"].items():
        if name not in MARKER_COLOURS:
            continue
        px, py = x * w, y * h
        c = MARKER_COLOURS[name]
        r = 6
        d.ellipse((px - r, py - r, px + r, py + r), outline=c, width=2)
        d.line((px - r - 4, py, px + r + 4, py), fill=c, width=1)
        d.line((px, py - r - 4, px, py + r + 4), fill=c, width=1)
        d.text((px + r + 3, py - r - 14), name, fill=c, font=f)


def weapon_row(entry, scale=0.75):
    views = entry["views"]
    ims = []
    for v in views:
        im = Image.open(v["file"]).convert("RGB")
        if v["view"] == "sight picture":
            im = im.resize((int(im.size[0] * scale * 0.5), int(im.size[1] * scale * 0.5)), Image.LANCZOS)
            d = ImageDraw.Draw(im)
            w, h = im.size
            d.line((w / 2 - 8, h / 2, w / 2 + 8, h / 2), fill=(60, 220, 255))
            d.line((w / 2, h / 2 - 8, w / 2, h / 2 + 8), fill=(60, 220, 255))
        else:
            im = im.resize((int(im.size[0] * scale), int(im.size[1] * scale)), Image.LANCZOS)
            draw_markers(im, v, scale)
        ims.append((v["view"], im))
    header = 30
    width = sum(im.size[0] for _, im in ims) + 8 * len(ims)
    height = max(im.size[1] for _, im in ims) + header
    row = Image.new("RGB", (width, height), ROW_BG)
    d = ImageDraw.Draw(row)
    d.text((10, 5), "%s   %d tris   %.2f studs long" % (entry["name"], entry["tris"], entry["length"]),
           fill=TEXT, font=font(19))
    x = 0
    for label, im in ims:
        row.paste(im, (x, header))
        d.text((x + 8, header + 4), label, fill=DIM, font=font(14))
        x += im.size[0] + 8
    # marker table under the sight picture
    m = entry["markers"]
    lines = ["(s, f, u) in the grip frame"]
    for k in ("Sight", "Support", "Muzzle", "Eject"):
        if k in m:
            lines.append("%-8s %6.3f %6.3f %6.3f" % (k, m[k][0], m[k][1], m[k][2]))
    last_x = width - ims[-1][1].size[0] - 8
    y = header + ims[-1][1].size[1] + 6
    for ln in lines:
        d.text((last_x + 6, y), ln, fill=DIM, font=font(14))
        y += 17
    return row


def labelled_row(entry, scale=1.0):
    im = Image.open(entry["file"]).convert("RGB")
    if scale != 1.0:
        im = im.resize((int(im.size[0] * scale), int(im.size[1] * scale)), Image.LANCZOS)
    w, h = im.size
    title_h = 30 if entry.get("title") else 0
    row = Image.new("RGB", (w, h + title_h + 30), ROW_BG)
    row.paste(im, (0, title_h))
    d = ImageDraw.Draw(row)
    if title_h:
        d.text((10, 5), entry["title"], fill=TEXT, font=font(19))
    f = font(15)
    for name, x in entry.get("labels", []):
        tw = d.textlength(name, font=f)
        d.text((int(x * w - tw / 2), h + title_h + 7), name, fill=TEXT, font=f)
    return row


def anim_row(entry):
    im = Image.open(entry["file"]).convert("RGB")
    w, h = im.size
    header = 46
    row = Image.new("RGB", (w, h + header), ROW_BG)
    row.paste(im, (0, header))
    d = ImageDraw.Draw(row)
    meta = "%.2fs  %s  %s  keys: %s" % (entry["length"], "loop" if entry["loop"] else "once", entry["priority"],
                                       entry["keys"])
    if entry.get("impact", -1) > 0:
        meta += "  impact %.2fs" % entry["impact"]
    if entry.get("note"):
        meta += "   " + entry["note"]
    d.text((10, 4), entry["name"], fill=TEXT, font=font(22))
    d.text((10, 27), meta, fill=DIM, font=font(15))
    for x, t in zip(entry["label_x"], entry["times"]):
        label = "t=%.2f" % t
        hit = entry.get("impact", -1) > 0 and abs(t - entry["impact"]) < 1e-4
        if hit:
            label += " IMPACT"
        px = int(x * w)
        f = font(17)
        tw = d.textlength(label, font=f)
        d.rectangle((px - tw / 2 - 6, h + header - 28, px + tw / 2 + 6, h + header - 5),
                    fill=(200, 60, 30) if hit else (34, 38, 46))
        d.text((px - tw / 2, h + header - 26), label, fill=TEXT, font=f)
    return row


def silhouette_row(entry, scale=0.8):
    """A lineup render (transparent film) as flat dark silhouettes on a light ground."""
    im = Image.open(entry["file"]).convert("RGBA")
    if scale != 1.0:
        im = im.resize((int(im.size[0] * scale), int(im.size[1] * scale)), Image.LANCZOS)
    w, h = im.size
    ground = Image.new("RGB", (w, h), (214, 216, 220))
    shape = Image.new("RGB", (w, h), (28, 29, 33))
    mask = im.getchannel("A").point(lambda a: 255 if a > 110 else 0)
    ground.paste(shape, (0, 0), mask)
    title_h = 30
    row = Image.new("RGB", (w, h + title_h + 30), ROW_BG)
    row.paste(ground, (0, title_h))
    d = ImageDraw.Draw(row)
    d.text((10, 5), entry["title"], fill=TEXT, font=font(19))
    f = font(14)
    for name, x in entry.get("labels", []):
        tw = d.textlength(name, font=f)
        d.text((int(x * w - tw / 2), h + title_h + 7), name, fill=TEXT, font=f)
    return row


def fbx_geometry(path):
    """Polygons of every mesh in a binary FBX as written (Blender's export: Y up, geometry baked in studs), so
    the coordinates are the ones the Roblox importer reads. Returns {name: [[(x, y, z), ...], ...]}."""
    import sys
    sys.path.insert(0, HERE)
    import fbx_compare
    nodes = fbx_compare.parse(path)
    objects = next(n for n in nodes if n[0] == b"Objects")
    out = {}
    for name, props_, children in objects[2]:
        if name != b"Geometry":
            continue
        label = props_[1].split(b"\x00")[0].decode()
        verts = next(c for c in children if c[0] == b"Vertices")[1][0][2]
        index = next(c for c in children if c[0] == b"PolygonVertexIndex")[1][0][2]
        pts = [verts[i:i + 3] for i in range(0, len(verts), 3)]
        polys, cur = [], []
        for i in index:
            if i < 0:
                cur.append(pts[~i])
                polys.append(cur)
                cur = []
            else:
                cur.append(pts[i])
        out[label] = polys
    return out


def fbx_panel(path, width=1500):
    """Side and plan silhouettes of the exported EvacBoat.fbx in Roblox axes, with the numbers that matter."""
    geo = fbx_geometry(path)
    parts = {k: v for k, v in geo.items() if k != "Pivot"}
    allpts = [p for polys in parts.values() for poly in polys for p in poly]
    xs, ys, zs = [p[0] for p in allpts], [p[1] for p in allpts], [p[2] for p in allpts]
    pivot = None
    if "Pivot" in geo:
        pp = [p for poly in geo["Pivot"] for p in poly]
        pivot = tuple(sum(c) / len(pp) for c in zip(*pp))
    hull = [p for poly in parts.get("Hull", []) for p in poly]
    hull_y0 = min(p[1] for p in hull)

    def width_at(zv):  # hull beam near one end, to tell the narrow bow from the transom
        near = [abs(p[0]) for p in hull if abs(p[2] - zv) < 0.6 and p[1] > 0.5]
        return 2 * max(near) if near else 0.0
    bow_z = min(zs) if width_at(min(zs) + 0.3) < width_at(max(zs) - 0.3) else max(zs)
    panel_h = 330
    panel = Image.new("RGB", (width, panel_h + 142), ROW_BG)
    d = ImageDraw.Draw(panel)
    d.text((10, 5), "assets/models/EvacBoat.fbx: the file's own vertices (Y up, as written; no axis conversion)",
           fill=TEXT, font=font(19))
    span_z = max(zs) - min(zs)
    scale = min((width / 2 - 70) / span_z, (panel_h - 40) / (max(ys) - min(ys)))
    views = [("side: file -Z to the right, +Y up", lambda p: (-p[2], p[1]), (max(ys), min(ys)), "Y"),
             ("plan: file -Z to the right, +X down", lambda p: (-p[2], p[0]), (min(xs), max(xs)), "X")]
    for k, (label, proj, (top_v, _bot_v), axis2) in enumerate(views):
        ox = 35 + k * width / 2
        oy = 40

        def to_px(u, v, ox=ox, oy=oy, top_v=top_v, k=k):
            px = ox + (u + max(zs)) * scale
            py = oy + ((top_v - v) if k == 0 else (v - top_v)) * scale
            return px, py
        img = Image.new("RGB", (int(width / 2 - 40), panel_h - 20), (214, 216, 220))
        dd = ImageDraw.Draw(img)
        for polys in parts.values():
            for poly in polys:
                pts2 = [to_px(*proj(p)) for p in poly]
                dd.polygon([(x - ox, y - oy + 10) for x, y in pts2], fill=(40, 42, 48))
        if k == 0:                                        # the waterline (pivot height) and the keel
            _x0, yw = to_px(0, 0)
            dd.line((0, yw - oy + 10, img.size[0], yw - oy + 10), fill=(40, 120, 220), width=2)
            _x1, yk = to_px(0, hull_y0)
            dd.line((0, yk - oy + 10, img.size[0], yk - oy + 10), fill=(200, 80, 60), width=1)
        if pivot is not None:
            u, v = proj(pivot)
            px, py = to_px(u, v)
            px, py = px - ox, py - oy + 10
            dd.ellipse((px - 6, py - 6, px + 6, py + 6), outline=(255, 210, 40), width=3)
        bx, by = to_px(-bow_z, 0 if k == 0 else 0)
        dd.line((bx - ox + 6, by - oy + 10, bx - ox + 60, by - oy + 10), fill=(40, 120, 230), width=4)
        dd.polygon([(bx - ox + 60, by - oy + 2), (bx - ox + 74, by - oy + 10), (bx - ox + 60, by - oy + 18)],
                   fill=(40, 120, 230))
        panel.paste(img, (int(ox - 15), oy))
        d.text((ox - 5, oy + panel_h - 14), label, fill=DIM, font=font(15))
    lines = [
        "bow (the narrow end of the hull) at file Z = %.2f, i.e. along -Z, the pipeline's forward (a placement "
        "CFrame's LookVector);  transom end at Z = %.2f" % (bow_z, max(zs) if bow_z == min(zs) else min(zs)),
        "keel at file Y = %.2f, top of the mast at Y = %.2f; beam X %.2f..%.2f;  Pivot marker at (%.2f, %.2f, %.2f) = "
        "the waterline (blue line), drawn as a yellow ring" % ((min(ys), max(ys), min(xs), max(xs)) + (pivot or (0, 0, 0))),
    ]
    lines.append("parts: " + ", ".join(sorted(parts)))
    lines.append("Measured on a real server: Roblox turns every uploaded prop without markers 180 degrees about Y, and "
                 "AssetLoader.normaliseProp puts the pivot at the keel; see docs/ASSETS.md for the loader fix.")
    for i, ln in enumerate(lines):
        d.text((12, panel_h + 50 + i * 22), ln, fill=TEXT, font=font(15))
    return panel


def boat_view(entry, scale):
    im = Image.open(entry["file"]).convert("RGB")
    im = im.resize((int(im.size[0] * scale), int(im.size[1] * scale)), Image.LANCZOS)
    w, h = im.size
    d = ImageDraw.Draw(im)
    for name, ((x0, y0), (x1, y1)) in entry.get("lines", {}).items():
        colour = (40, 120, 230) if name == "waterline" else (220, 90, 60)
        d.line((x0 * w, y0 * h, x1 * w, y1 * h), fill=colour, width=2)
        d.text((x1 * w - 150, y1 * h + (-20 if name == "waterline" else 4)), name + (" (y = 0)" if name == "waterline"
                                                                                      else ""), fill=colour, font=font(15))
    f = font(15)
    colours = {"Roblox -Z (LookVector): bow": (60, 140, 255), "Roblox +X": (255, 90, 70), "Roblox +Y": (70, 220, 100),
               "pivot (waterline)": (255, 210, 40)}
    boxes = []
    for name, (x, y) in entry["marks"].items():
        if not (0.0 <= x <= 1.0 and 0.0 <= y <= 1.0) or (name.startswith("R15") and "bow-on" in entry["label"]):
            continue
        px, py = x * w, y * h
        c = colours.get(name, TEXT)
        if name.startswith("pivot"):
            d.ellipse((px - 7, py - 7, px + 7, py + 7), outline=c, width=3)
        tw = d.textlength(name, font=f)
        tx = min(max(4, px + 10), w - tw - 4)
        ty = py - 22
        while any(tx < bx1 and tx + tw > bx0 and ty < by1 and ty + 20 > by0 for bx0, by0, bx1, by1 in boxes):
            ty += 22                                           # keep labels from covering each other
        boxes.append((tx - 3, ty, tx + tw + 3, ty + 19))
        d.rectangle((tx - 3, ty, tx + tw + 3, ty + 19), fill=(24, 26, 30))
        d.text((tx, ty + 1), name, fill=c, font=f)
    head = 26
    row = Image.new("RGB", (w, h + head), ROW_BG)
    row.paste(im, (0, head))
    ImageDraw.Draw(row).text((8, 4), entry["label"], fill=DIM, font=font(16))
    return row


def boat_sheet(layout):
    views = layout["boat"]
    info = layout.get("boat_info", {})
    rows = [boat_view(views[0], 1.0), boat_view(views[1], 1.0)]
    a, b = boat_view(views[2], 0.84), boat_view(views[3], 0.84)
    pair = Image.new("RGB", (a.size[0] + b.size[0] + 8, max(a.size[1], b.size[1])), ROW_BG)
    pair.paste(a, (0, 0))
    pair.paste(b, (a.size[0] + 8, 0))
    rows.append(pair)
    fbx = os.path.join(REPO, "assets", "models", "EvacBoat.fbx")
    if os.path.exists(fbx):
        rows.append(fbx_panel(fbx, rows[0].size[0]))
    sub = ("%.1f long, %.1f beam, %.1f tall; draught %.2f below the pivot; %d tris. The game places it with "
           "model:PivotTo(cf), cf at water level, bow along cf.LookVector." % (
               info.get("length", 0), info.get("beam", 0), info.get("height", 0), info.get("draught", 0),
               info.get("tris", 0)))
    stack(rows, "EvacBoat: a small trawler for the Low Tide evac", "sheet_grounded_evacboat.png", sub)


def main():
    import sys
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(RAW, "layout.json")) as fh:
        layout = json.load(fh)
    pick = set(sys.argv[1:]) or {"weapons", "kits", "props", "holds", "anims", "gear", "boat"}
    if layout.get("infected") and "gear" in pick:
        rows = [labelled_row(e, 0.8) for e in layout["infected"]]
        rows += [silhouette_row(e, 0.8) for e in layout.get("lineup", [])]
        stack(rows, "Infected and boss accessories on the blocky R15 rig, at the game's scale and colours",
              "sheet_grounded_infected_gear.png",
              "Five views each; colours, scale and glow from Enemies.luau. Last rows: silhouettes at game scale "
              "(a plain Shambler first).")
    if layout.get("boat") and "boat" in pick:
        boat_sheet(layout)
    if layout.get("weapons") and "weapons" in pick:
        stack([weapon_row(e) for e in layout["weapons"]], "Grounded weapons, melee and throwables",
              "sheet_grounded_weapons.png",
              "Right side and three-quarter view from behind with the markers (Grip white, Sight cyan with the sight "
              "line along Fwd, Support yellow, Muzzle red, Eject orange) and the sight picture from 0.5 behind Sight.")
    if layout.get("kits") and "kits" in pick:
        stack([labelled_row(e, 0.8) for e in layout["kits"]], "Class kits on the blocky R15 rig",
              "sheet_kits.png", "Front, right, back and left of each kit (hands and feet are the avatar's own).")
    if layout.get("props") and "props" in pick:
        stack([labelled_row(e, 0.9) for e in layout["props"]], "Class gadgets and run props", "sheet_grounded_props.png",
              "With a blocky R15 figure (5.2 studs) for scale.")
    if layout.get("holds") and "holds" in pick:
        stack([labelled_row(e, 0.85) for e in layout["holds"]], "Long guns in the Commando holds, pistol and melee in hand",
              "sheet_grounded_holds.png", "Left-hand distance to the Support marker is printed under each figure.")
    anims = layout.get("anims") or []
    player = [e for e in anims if e["group"] == "player"]
    infected = [e for e in anims if e["group"] == "infected"]
    if player and "anims" in pick:
        stack([anim_row(e) for e in player], "New player animations (with the new weapons and kits)",
              "sheet_grounded_anims.png")
    if infected and "anims" in pick:
        stack([anim_row(e) for e in infected], "New infected and boss animations", "sheet_grounded_infected.png")


if __name__ == "__main__":
    main()
