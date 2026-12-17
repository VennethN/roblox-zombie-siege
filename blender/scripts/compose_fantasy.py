"""Labelled review sheets for the fantasy turn (plain Python + Pillow).

    python3 blender/scripts/compose_fantasy.py [sheet ...]

Reads blender/build/previews_fantasy/layout.json (written by render_fantasy.py) and writes
assets/previews/sheet_fantasy_weapons.png, sheet_fantasy_kits.png, sheet_fantasy_props.png,
sheet_fantasy_anims.png and sheet_fantasy_holds.png. Arguments pick sheets: weapons, kits, props, anims, holds
(nothing = all). Uses compose_grounded.py's rows, colours and fonts.
"""

import json
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose_grounded as CG  # noqa: E402

RAW = os.path.join(os.path.dirname(HERE), "build", "previews_fantasy")


def weapon_row(entry, scale=0.75):
    row = CG.weapon_row(entry, scale)
    d = ImageDraw.Draw(row)
    sx, sy, sz = entry.get("size", (0, 0, 0))
    d.text((520, 7), "size s %.2f  f %.2f  u %.2f" % (sx, sy, sz), fill=CG.DIM, font=CG.font(15))
    return row


def weapons_sheet(layout):
    rows = [weapon_row(e) for e in layout["weapons"]]
    if rows:
        CG.stack(rows, "Fantasy hero weapons", "sheet_fantasy_weapons.png",
                 "Weapon frame (Grip white at the origin, Fwd +f, Up +u). Markers: Sight cyan with the sight line along "
                 "Fwd, Support yellow, Muzzle red, Eject orange. The bow and the shield go on the LEFT hand.")


def labelled(entry, scale=1.0):
    return CG.labelled_row(entry, scale)


def kits_sheet(layout):
    rows = [labelled(e, 0.8) for e in layout["kits"]]
    if rows:
        CG.stack(rows, "Hero kits on the blocky R15 rig", "sheet_fantasy_kits.png",
                 "Front, three-quarter, right, back and left of each kit (hands and feet are the avatar's own; the "
                 "weapons are on the animation and holds sheets).")


def props_sheet(layout):
    rows = [labelled(e, 0.9) for e in layout["props"]]
    rows += [labelled(e, 0.9) for e in layout.get("mood", [])]
    if rows:
        CG.stack(rows, "Fantasy world props", "sheet_fantasy_props.png",
                 "Each prop from four sides with an R15 figure (5.2 studs) for scale; the front faces Blender +Y "
                 "(Roblox -Z). Last rows: lit at dusk as in the game.")


def anims_sheet(layout):
    rows = [CG.anim_row(e) for e in layout["anims"]]
    if rows:
        CG.stack(rows, "Hero animations (R15)", "sheet_fantasy_anims.png",
                 "Five frames per animation (impact frames where the animation has one), the hero's kit and weapons "
                 "mounted as the game mounts them.")


def holds_sheet(layout):
    rows = [labelled(e, 0.85) for e in layout["holds"]]
    if rows:
        CG.stack(rows, "Hero holds, contacts and feet", "sheet_fantasy_holds.png",
                 "Key poses up close: hands on the weapons (left hand to the Support marker, in studs), feet on the "
                 "ground.")


def main():
    with open(os.path.join(RAW, "layout.json")) as fh:
        layout = json.load(fh)
    pick = set(sys.argv[1:]) or {"weapons", "kits", "props", "anims", "holds"}
    if "weapons" in pick:
        weapons_sheet(layout)
    if "kits" in pick:
        kits_sheet(layout)
    if "props" in pick:
        props_sheet(layout)
    if "anims" in pick:
        anims_sheet(layout)
    if "holds" in pick:
        holds_sheet(layout)


if __name__ == "__main__":
    main()
_unused = Image
