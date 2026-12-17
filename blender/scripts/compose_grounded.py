"""Labelled review sheets for the grounded rebuild (plain Python + Pillow).

    python3 blender/scripts/compose_grounded.py

Reads blender/build/previews_grounded/layout.json (written by render_grounded.py) and writes
assets/previews/sheet_grounded_weapons.png, sheet_kits.png, sheet_grounded_props.png,
sheet_grounded_anims.png, sheet_grounded_infected.png and sheet_grounded_holds.png.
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


def main():
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(RAW, "layout.json")) as fh:
        layout = json.load(fh)
    if layout.get("weapons"):
        stack([weapon_row(e) for e in layout["weapons"]], "Grounded weapons, melee and throwables",
              "sheet_grounded_weapons.png",
              "Right side and three-quarter view from behind with the markers (Grip white, Sight cyan with the sight "
              "line along Fwd, Support yellow, Muzzle red, Eject orange) and the sight picture from 0.5 behind Sight.")
    if layout.get("kits"):
        stack([labelled_row(e, 0.8) for e in layout["kits"]], "Class kits on the blocky R15 rig",
              "sheet_kits.png", "Front, right, back and left of each kit (hands and feet are the avatar's own).")
    if layout.get("props"):
        stack([labelled_row(e, 0.9) for e in layout["props"]], "Class gadgets and run props", "sheet_grounded_props.png",
              "With a blocky R15 figure (5.2 studs) for scale.")
    if layout.get("holds"):
        stack([labelled_row(e, 0.85) for e in layout["holds"]], "Long guns in the Commando holds, pistol and melee in hand",
              "sheet_grounded_holds.png", "Left-hand distance to the Support marker is printed under each figure.")
    anims = layout.get("anims") or []
    player = [e for e in anims if e["group"] == "player"]
    infected = [e for e in anims if e["group"] == "infected"]
    if player:
        stack([anim_row(e) for e in player], "New player animations (with the new weapons and kits)",
              "sheet_grounded_anims.png")
    if infected:
        stack([anim_row(e) for e in infected], "New infected and boss animations", "sheet_grounded_infected.png")


if __name__ == "__main__":
    main()
