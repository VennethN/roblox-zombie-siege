"""Labelled review sheets for the Hollow (plain Python + Pillow):

    python3 blender/scripts/compose_hollow.py

Reads blender/build/previews_hollow/layout.json (render_hollow.py) and writes assets/previews/sheet_hollow_gear.png
(every gear set on the rig in five views, then silhouettes of the roster) and sheet_hollow_dragon.png (Cindermaw
in the game's procedural poses, three views each, a Husk beside it for scale).
"""

import json
import os

from PIL import Image, ImageDraw

import compose_grounded as CG

RAW = os.path.join(CG.REPO, "blender", "build", "previews_hollow")


def dragon_row(entry, scale=0.62):
    ims = []
    for v in entry["views"]:
        im = Image.open(v["file"]).convert("RGB")
        im = im.resize((int(im.size[0] * scale), int(im.size[1] * scale)), Image.LANCZOS)
        ims.append((v["view"], im))
    header = 30
    width = sum(im.size[0] for _, im in ims) + 8 * (len(ims) - 1)
    height = max(im.size[1] for _, im in ims) + header
    row = Image.new("RGB", (width, height), CG.ROW_BG)
    d = ImageDraw.Draw(row)
    sx, sy, sz = entry["size"]
    d.text((10, 5), "%s   (t = %.2f s)   %.0f x %.0f x %.0f studs" % (entry["pose"], entry["time"], sx, sy, sz),
           fill=CG.TEXT, font=CG.font(19))
    x = 0
    for label, im in ims:
        row.paste(im, (x, header))
        d.text((x + 8, header + 4), label, fill=CG.DIM, font=CG.font(14))
        x += im.size[0] + 8
    return row


def main():
    with open(os.path.join(RAW, "layout.json")) as fh:
        layout = json.load(fh)
    if layout.get("gear"):
        rows = [CG.labelled_row(e, 0.8) for e in layout["gear"]]
        rows += [CG.silhouette_row(e, 0.8) for e in layout.get("lineup", [])]
        CG.stack(rows, "The Hollow: gear sets on the blocky R15 rig at the game's scale and colours", "sheet_hollow_gear.png",
                 "Five views each; colours, scale and glow from Enemies.luau (glow pieces lit in the kind's colour). "
                 "Last rows: silhouettes at game scale.")
    if layout.get("dragon"):
        info = layout.get("dragon_info", {})
        rows = [dragon_row(e) for e in layout["dragon"]]
        CG.stack(rows, "Cindermaw (Boss_Dragon) in the game's procedural poses", "sheet_hollow_dragon.png",
                 "%d tris, %d pieces; posed by DragonRig.luau's transforms (blender/tools/dragon_poses.luau). "
                 "A Husk stands beside it for scale." % (info.get("tris", 0), info.get("pieces", 0)))


if __name__ == "__main__":
    main()
