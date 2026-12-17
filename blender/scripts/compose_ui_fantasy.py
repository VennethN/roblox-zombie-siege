"""Review sheets for the fantasy UI images and throwables (plain Python + Pillow):

    python3 blender/scripts/compose_ui_fantasy.py

reads the finished images in assets/ui/ (render_ui_fantasy.py, then ui_post.py grounded) and the throwables' review
renders in blender/build/previews_fantasy_ui/ (render_ui_fantasy.py -- throwables) and writes

* assets/previews/ui_sheet_fantasy_portraits.png: the hero portraits at 256 px, 64 px and 48 px, beside two of the
  grounded class portraits they match in style and size;
* assets/previews/ui_sheet_fantasy_skills.png: the skill icons at 256 px and as the HUD shows them (40 px in a 58 px
  slot), on dark and light ground;
* assets/previews/ui_sheet_fantasy_items.png: the fantasy item icons at 256 px, 48 px and 44 px (the shop's size);
* assets/previews/sheet_fantasy_throwables.png: the four Throw_* models in four views, each beside the modern model
  it replaces at the same scale, with sizes, triangles and parts.

The name lists live here (without Pillow at import time) so render_ui_fantasy.py can share them.
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
UI = os.path.join(REPO, "assets", "ui")
PREVIEWS = os.path.join(REPO, "assets", "previews")
RAW_THROW = os.path.join(REPO, "blender", "build", "previews_fantasy_ui")

PORTRAITS = ["Portrait_Breaker", "Portrait_Ranger", "Portrait_Knight", "Portrait_Arcanist", "Portrait_Cleric",
             "Portrait_Gunslinger"]
ABILITIES = ["Ability_Earthsplitter", "Ability_Unbreakable", "Ability_Volley", "Ability_Snare", "Ability_ShieldCharge",
             "Ability_RallyBanner", "Ability_Fireball", "Ability_FrostNova", "Ability_MendingLight", "Ability_Sanctuary",
             "Ability_PowderBomb", "Ability_Quickdraw"]
ITEMS = ["Item_TraumaPad", "Item_Medkit", "Item_Adrenaline", "Item_Lifeline", "Item_LightVest", "Item_HeavyVest",
         "Item_Helmet", "Item_GasMask", "Item_AmmoBox", "Item_Frag", "Item_PipeBomb", "Item_Flashbang", "Item_Molotov"]
THROWABLES = ["Throw_FireFlask", "Throw_BlastPowder", "Throw_FlashPowder", "Throw_OilFlask"]
# What each image shows (the sheets' captions).
CAPTIONS = {
    "Portrait_Breaker": "Breaker: buster sword shouldered", "Portrait_Ranger": "Ranger: longbow in the left hand",
    "Portrait_Knight": "Knight: kite shield on the left arm", "Portrait_Arcanist": "Arcanist: rune staff",
    "Portrait_Cleric": "Cleric: hand crossbow raised", "Portrait_Gunslinger": "Gunslinger: twin flintlocks",
    "Ability_Earthsplitter": "Breaker Q  Earthsplitter", "Ability_Unbreakable": "Breaker F  Unbreakable",
    "Ability_Volley": "Ranger Q  Volley", "Ability_Snare": "Ranger F  Snare",
    "Ability_ShieldCharge": "Knight Q  Shield Charge", "Ability_RallyBanner": "Knight F  Rally Banner",
    "Ability_Fireball": "Arcanist Q  Fireball", "Ability_FrostNova": "Arcanist F  Frost Nova",
    "Ability_MendingLight": "Cleric Q  Mending Light", "Ability_Sanctuary": "Cleric F  Sanctuary",
    "Ability_PowderBomb": "Gunslinger Q  Powder Bomb", "Ability_Quickdraw": "Gunslinger F  Quickdraw",
    "Item_TraumaPad": "TraumaPad: Poultice", "Item_Medkit": "Medkit: Healing Draught", "Item_Adrenaline": "Adrenaline: Tonic",
    "Item_Lifeline": "Lifeline: Second Wind", "Item_LightVest": "LightVest: Leather Jerkin",
    "Item_HeavyVest": "HeavyVest: Mail Hauberk", "Item_Helmet": "Helmet: Helm", "Item_GasMask": "GasMask: Herb Mask",
    "Item_AmmoBox": "AmmoBox: Arrows and Shot", "Item_Frag": "Frag: Fire Flask", "Item_PipeBomb": "PipeBomb: Blast Powder",
    "Item_Flashbang": "Flashbang: Flash Powder", "Item_Molotov": "Molotov: Oil Flask",
}
DARK, LIGHT, PANEL = (38, 40, 44), (150, 152, 156), (24, 26, 30)


def font(size):
    from PIL import ImageFont
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def load(name):
    from PIL import Image
    path = os.path.join(UI, name + ".png")
    return Image.open(path).convert("RGBA") if os.path.exists(path) else None


def header(d, title, note, width):
    d.rectangle((0, 0, width, 58), fill=PANEL)
    d.text((14, 8), title, fill=(255, 255, 255), font=font(26))
    d.text((14, 38), note, fill=(190, 196, 205), font=font(14))


def big_grid(sheet, d, names, top, cols, cell=272, ground=DARK):
    for i, name in enumerate(names):
        im = load(name)
        x = 12 + (i % cols) * cell
        y = top + (i // cols) * (cell + 40)
        d.rectangle((x, y, x + 255, y + 255), fill=ground)
        if im is not None:
            sheet.paste(im, (x, y), im)
        d.text((x, y + 259), name, fill=(235, 238, 242), font=font(13))
        d.text((x, y + 275), CAPTIONS.get(name, ""), fill=(180, 186, 196), font=font(12))
    return top + ((len(names) + cols - 1) // cols) * (cell + 40)


def small_strip(sheet, d, names, top, size, slot=None, ground=DARK, label=""):
    from PIL import Image
    d.text((12, top), label, fill=(200, 205, 214), font=font(14))
    top += 22
    step = (slot or size) + 14
    for i, name in enumerate(names):
        im = load(name)
        x = 12 + i * step
        if slot:
            d.rectangle((x, top, x + slot - 1, top + slot - 1), fill=(30, 32, 36), outline=(70, 74, 80))
        else:
            d.rectangle((x, top, x + size - 1, top + size - 1), fill=ground)
        if im is not None:
            small = im.resize((size, size), Image.LANCZOS)
            off = (slot - size) // 2 if slot else 0
            sheet.paste(small, (x + off, top + off), small)
    return top + (slot or size) + 14


def portraits_sheet():
    from PIL import Image, ImageDraw
    width = 12 + 3 * 272 + 12 + 300
    sheet = Image.new("RGB", (width, 60 + 2 * 298 + 250), (58, 60, 64))
    d = ImageDraw.Draw(sheet)
    header(d, "Hero portraits (256 px, transparent)", "Kit on the R15 rig with the hero's weapon, the grounded "
           "portraits' camera, lights and finish; right: grounded portraits for comparison", width)
    y = big_grid(sheet, d, PORTRAITS, 70, 3)
    x0 = 12 + 3 * 272 + 8
    d.text((x0, 70), "grounded, for comparison", fill=(200, 205, 214), font=font(14))
    for k, name in enumerate(("Portrait_Vanguard", "Portrait_Scout")):
        im = load(name)
        if im is not None:
            small = im.resize((200, 200), Image.LANCZOS)
            sheet.paste(small, (x0, 92 + k * 230), small)
            d.text((x0, 92 + k * 230 + 204), name, fill=(200, 205, 214), font=font(13))
    y = small_strip(sheet, d, PORTRAITS, y + 4, 64, label="at 64 px")
    y = small_strip(sheet, d, PORTRAITS, y, 48, label="at 48 px")
    sheet = sheet.crop((0, 0, width, y + 8))
    sheet.save(os.path.join(PREVIEWS, "ui_sheet_fantasy_portraits.png"), optimize=True)


def skills_sheet():
    from PIL import Image, ImageDraw
    cols = 6
    width = 12 + cols * 272
    sheet = Image.new("RGB", (width, 60 + 2 * 298 + 420), (58, 60, 64))
    d = ImageDraw.Draw(sheet)
    header(d, "Hero skill icons (256 px, transparent)", "One object or effect each; below: as the HUD shows them "
           "(40 px in a 58 px slot), and at 48 px on dark and light ground", width)
    y = big_grid(sheet, d, ABILITIES, 70, cols)
    y = small_strip(sheet, d, ABILITIES, y + 4, 40, slot=58, label="HUD: 40 px in the 58 px ability slot")
    y = small_strip(sheet, d, ABILITIES, y, 48, ground=DARK, label="48 px, dark ground")
    y = small_strip(sheet, d, ABILITIES, y, 48, ground=LIGHT, label="48 px, light ground")
    sheet = sheet.crop((0, 0, width, y + 8))
    sheet.save(os.path.join(PREVIEWS, "ui_sheet_fantasy_skills.png"), optimize=True)


def items_sheet():
    from PIL import Image, ImageDraw
    cols = 7
    width = 12 + cols * 272
    sheet = Image.new("RGB", (width, 60 + 2 * 298 + 330), (58, 60, 64))
    d = ImageDraw.Draw(sheet)
    header(d, "Fantasy item icons (256 px, transparent): existing names, new items (Config/Items.luau)",
           "Item_Bandage and Item_Splint are unchanged; the throwables are rendered from the Throw_* models", width)
    y = big_grid(sheet, d, ITEMS, 70, cols)
    y = small_strip(sheet, d, ITEMS, y + 4, 44, slot=56, label="44 px (the shop's icon size)")
    y = small_strip(sheet, d, ITEMS + ["Item_Bandage", "Item_Splint"], y, 48, label="48 px, with the unchanged "
                    "Bandage and Splint at the end")
    sheet = sheet.crop((0, 0, width, y + 8))
    sheet.save(os.path.join(PREVIEWS, "ui_sheet_fantasy_items.png"), optimize=True)


def throwables_sheet():
    from PIL import Image, ImageDraw
    path = os.path.join(RAW_THROW, "layout.json")
    if not os.path.exists(path):
        print("no throwable renders (run render_ui_fantasy.py -- throwables)")
        return
    with open(path) as fh:
        layout = json.load(fh)
    rows = [e for e in layout["throwables"] if e["name"] in THROWABLES]
    rows.sort(key=lambda e: THROWABLES.index(e["name"]))
    cell = 360
    width = 4 * cell + 10
    sheet = Image.new("RGB", (width, 64 + len(rows) * (cell + 56)), (58, 60, 64))
    d = ImageDraw.Draw(sheet)
    header(d, "Fantasy throwables (Throw_*), each beside the modern model it replaces (left, same scale)",
           "Origin at the centre (magenta cross), no markers; upright like Frag/Flashbang/Molotov, the keg along +Y "
           "with its fuse forward like PipeBomb. 1.7 studs across each view.", width)
    y = 64
    for e in rows:
        d.rectangle((0, y, width, y + 24), fill=PANEL)
        d.text((10, y + 4), e["title"], fill=(255, 255, 255), font=font(15))
        for i, view in enumerate(e["views"]):
            x = 5 + i * cell
            d.rectangle((x, y + 28, x + cell - 4, y + 28 + cell - 4), fill=(92, 95, 100))
            im = Image.open(view["file"]).convert("RGBA")
            sheet.paste(im, (x, y + 28), im)
            d.text((x + 6, y + 28 + cell - 22), view["label"], fill=(235, 238, 242), font=font(13))
        y += cell + 56
    sheet.save(os.path.join(PREVIEWS, "sheet_fantasy_throwables.png"), optimize=True)


def main():
    os.makedirs(PREVIEWS, exist_ok=True)
    portraits_sheet()
    skills_sheet()
    items_sheet()
    throwables_sheet()
    print("UI_FANTASY_SHEETS ui_sheet_fantasy_portraits.png ui_sheet_fantasy_skills.png ui_sheet_fantasy_items.png "
          "sheet_fantasy_throwables.png")


if __name__ == "__main__":
    main()
