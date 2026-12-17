"""Stage 4: combine raw renders into labelled review sheets (plain Python + Pillow).

    python3 blender/scripts/compose_sheets.py

Reads blender/build/previews/layout.json, writes assets/previews/*.png.
"""

import json
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
RAW = os.path.join(REPO, "blender", "build", "previews")
OUT = os.path.join(REPO, "assets", "previews")

SCIFI_MOVES = ("Dodge_Roll", "Hit_Flinch", "Vanguard_Heavy", "Ravager_Heavy")
CLASS_MOVES = ("Deploy_Crouch", "Tech_Pulse", "Marksman_Fire")
GROUPS = [
    ("sheet_vanguard.png", "Vanguard (buster sword)", lambda n: n.startswith("Vanguard_") and n not in SCIFI_MOVES),
    ("sheet_gunslinger.png", "Gunslinger (dual pistols)", lambda n: n.startswith("Gunslinger_")),
    ("sheet_ravager.png", "Ravager (twin axes)", lambda n: n.startswith("Ravager_") and n not in SCIFI_MOVES),
    ("sheet_commando.png", "Commando (assault rifle, sci-fi armour)", lambda n: n.startswith("Commando_")),
    ("sheet_scifi_moves.png", "Dodge, flinch and heavy attacks (sci-fi armour)", lambda n: n in SCIFI_MOVES),
    ("sheet_zombies.png", "Zombies and boss", lambda n: n.startswith("Zombie_") or n.startswith("Boss_")),
    ("sheet_shared_defenders.png", "Shared and defenders",
     lambda n: n in ("Downed", "Revive", "Victory") or n.startswith("Defender_")),
    ("sheet_class_moves.png", "Medic / Marksman moves and the shared Deploy_Crouch (shown with the Juggernaut)",
     lambda n: n in CLASS_MOVES),
    ("sheet_juggernaut.png", "Juggernaut (rotary cannon, heavy armour)", lambda n: n.startswith("Juggernaut_")),
]
HEADER = 46
TITLE = 60


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:  # Pillow < 10.1
        return ImageFont.load_default()


def anim_row(entry):
    im = Image.open(entry["file"]).convert("RGB")
    w, h = im.size
    row = Image.new("RGB", (w, h + HEADER), (34, 38, 46))
    row.paste(im, (0, HEADER))
    d = ImageDraw.Draw(row)
    meta = "%.2fs  %s  %s  keys: %s" % (entry["length"], "loop" if entry["loop"] else "once",
                                        entry["priority"], entry["keys"])
    if entry["impact"] > 0:
        meta += "  impact %.2fs" % entry["impact"]
    d.text((10, 4), entry["name"], fill=(255, 255, 255), font=font(22))
    d.text((10, 27), meta, fill=(190, 200, 215), font=font(15))
    for x, t in zip(entry["label_x"], entry["times"]):
        label = "t=%.2f" % t
        hit = entry["impact"] > 0 and abs(t - entry["impact"]) < 1e-4
        if hit:
            label += " IMPACT"
        px = int(x * w)
        f = font(18)
        tw = d.textlength(label, font=f)
        d.rectangle((px - tw / 2 - 6, h + HEADER - 30, px + tw / 2 + 6, h + HEADER - 6),
                    fill=(200, 60, 30) if hit else (34, 38, 46))
        d.text((px - tw / 2, h + HEADER - 28), label, fill=(255, 255, 255), font=f)
    return row


def stack(rows, title, path):
    w = max(r.size[0] for r in rows)
    total = TITLE + sum(r.size[1] for r in rows) + 4 * len(rows)
    sheet = Image.new("RGB", (w, total), (20, 22, 28))
    d = ImageDraw.Draw(sheet)
    d.text((12, 14), title, fill=(255, 255, 255), font=font(30))
    y = TITLE
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.size[1] + 4
    # 256-colour palette keeps the sheets small enough to commit (~5x smaller).
    sheet.quantize(colors=256, method=Image.Quantize.FASTOCTREE).save(path, optimize=True)
    print("SHEET", os.path.relpath(path, REPO), sheet.size)


def props_row(entry):
    im = Image.open(entry["file"]).convert("RGB")
    w, h = im.size
    row = Image.new("RGB", (w, h + 34), (34, 38, 46))
    row.paste(im, (0, 0))
    d = ImageDraw.Draw(row)
    f = font(16)
    for name, x in entry["labels"]:
        tw = d.textlength(name, font=f)
        d.text((int(x * w - tw / 2), h + 8), name, fill=(255, 255, 255), font=f)
    return row


def main():
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(RAW, "layout.json")) as fh:
        layout = json.load(fh)
    if layout["props"]:
        stack([props_row(e) for e in layout["props"]], "Props (weapons, base core, extraction chopper)",
              os.path.join(OUT, "props_sheet.png"))
    if layout.get("scifi_props"):
        stack([props_row(e) for e in layout["scifi_props"]], "Sci-fi props (weapons, turret, barricade, reactor dome)",
              os.path.join(OUT, "props_scifi_sheet.png"))
    if layout.get("heroes"):
        stack([props_row(e) for e in layout["heroes"]], "Heroes in sci-fi armour (front and back)",
              os.path.join(OUT, "heroes_scifi.png"))
    if layout.get("new_props"):
        stack([props_row(e) for e in layout["new_props"]],
              "Medic / Marksman / Juggernaut props (PulseSMG, RailRifle, RotaryCannon, deployables)",
              os.path.join(OUT, "props_new_classes.png"))
    if layout.get("new_classes"):
        rows = []
        for e in layout["new_classes"]:
            row = props_row(e)
            d = ImageDraw.Draw(row)
            d.text((10, 6), e["title"], fill=(255, 255, 255), font=font(20))
            rows.append(row)
        stack(rows, "Medic (PulseSMG), Marksman (RailRifle), Juggernaut (RotaryCannon) in armour",
              os.path.join(OUT, "sheet_new_classes.png"))
    by_name = {e["name"]: e for e in layout["animations"]}
    for fname, title, pred in GROUPS:
        rows = [anim_row(by_name[n]) for n in sorted(by_name) if pred(n)]
        if rows:
            stack(rows, title, os.path.join(OUT, fname))


if __name__ == "__main__":
    main()
