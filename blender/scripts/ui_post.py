"""Stage 7: finish the UI renders (plain Python + Pillow).

    python3 blender/scripts/ui_post.py             # the sci-fi images (blender/build/ui)
    python3 blender/scripts/ui_post.py grounded    # the grounded images (blender/build/ui_grounded)

Grounded mode (docs/ASSETS.md "UI images"): desaturates the render, adds a thin dark outline and no glow,
and writes assets/ui/<Name>.png plus assets/previews/ui_sheet_grounded.png.

Adds a dark outline and a soft glow in the hero's accent colour to each render in blender/build/ui/,
writes the 256 x 256 transparent PNGs to assets/ui/, and a review sheet to assets/previews/ui_sheet.png
showing every image at full size and at 64 px (the size the HUD uses).
"""

import os

import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
RAW = os.path.join(REPO, "blender", "build", "ui")
OUT = os.path.join(REPO, "assets", "ui")
SHEET = os.path.join(REPO, "assets", "previews", "ui_sheet.png")

ACCENT = {
    "Vanguard": (255, 110, 20),
    "Commando": (30, 235, 225),
    "Ravager": (255, 55, 40),
    "Generic": (115, 200, 255),
    "Medic": (90, 230, 140),
    "Marksman": (170, 120, 255),
    "Juggernaut": (255, 200, 60),
}
ORDER = [
    "Portrait_Vanguard", "Portrait_Commando", "Portrait_Ravager",
    "Icon_Vanguard_Primary", "Icon_Vanguard_Heavy", "Icon_Vanguard_Q", "Icon_Vanguard_E", "Icon_Vanguard_F",
    "Icon_Commando_Primary", "Icon_Commando_Heavy", "Icon_Commando_Q", "Icon_Commando_E", "Icon_Commando_F",
    "Icon_Ravager_Primary", "Icon_Ravager_Heavy", "Icon_Ravager_Q", "Icon_Ravager_E", "Icon_Ravager_F",
    "Icon_Dodge", "Icon_Sprint", "Icon_Turret", "Icon_Rifleman", "Icon_Knight", "Icon_Medic",
    "Portrait_Medic", "Portrait_Marksman", "Portrait_Juggernaut",
    "Icon_Medic_Primary", "Icon_Medic_Heavy", "Icon_Medic_Q", "Icon_Medic_E", "Icon_Medic_F",
    "Icon_Marksman_Primary", "Icon_Marksman_Heavy", "Icon_Marksman_Q", "Icon_Marksman_E", "Icon_Marksman_F",
    "Icon_Juggernaut_Primary", "Icon_Juggernaut_Heavy", "Icon_Juggernaut_Q", "Icon_Juggernaut_E", "Icon_Juggernaut_F",
]
HEROES = ("Vanguard", "Commando", "Ravager", "Medic", "Marksman", "Juggernaut")
# Names the grounded rebuild took over (its class portraits); the sci-fi versions stay uploaded under their
# old ids (assets/manifest.json "previous_ids").
GROUNDED_OWNS = {"Portrait_Medic", "Portrait_Vanguard"}


def accent_for(name):
    # Exact prefixes, so the defender icon "Icon_Medic" keeps the Commando teal it was made with.
    for hero in HEROES:
        if name == "Portrait_" + hero or name.startswith("Icon_%s_" % hero):
            return ACCENT[hero]
    if name in ("Icon_Dodge", "Icon_Sprint"):
        return ACCENT["Generic"]
    return ACCENT["Commando"]


def finish(name):
    im = Image.open(os.path.join(RAW, name + ".png")).convert("RGBA")
    alpha = im.getchannel("A")
    outline_alpha = alpha.filter(ImageFilter.MaxFilter(5))
    glow_alpha = alpha.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(9))
    glow_alpha = glow_alpha.point(lambda a: int(a * 0.8))
    color = accent_for(name)
    glow = Image.new("RGBA", im.size, color + (0,))
    glow.putalpha(glow_alpha)
    outline = Image.new("RGBA", im.size, (12, 14, 20, 0))
    outline.putalpha(outline_alpha.point(lambda a: int(a * 0.9)))
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.alpha_composite(glow)
    out.alpha_composite(outline)
    out.alpha_composite(im)
    out.save(os.path.join(OUT, name + ".png"), optimize=True)
    return out


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def main():
    os.makedirs(OUT, exist_ok=True)
    done = []
    for name in ORDER:
        if name in GROUNDED_OWNS:
            continue        # the grounded class portraits use these names now (docs/ASSETS.md)
        if os.path.exists(os.path.join(RAW, name + ".png")):
            done.append((name, finish(name)))
    cols = 6
    cell = 280
    rows = (len(done) + cols - 1) // cols
    per_strip = (cols * cell - 12) // 70
    small_h = 20 + 70 * ((len(done) + per_strip - 1) // per_strip) + 20
    sheet = Image.new("RGB", (cols * cell, 60 + rows * (cell + 24) + small_h), (24, 27, 34))
    d = ImageDraw.Draw(sheet)
    d.text((12, 14), "UI images (256 px, transparent) and at 64 px", fill=(255, 255, 255), font=font(28))
    for i, (name, im) in enumerate(done):
        x = (i % cols) * cell + 12
        y = 60 + (i // cols) * (cell + 24)
        sheet.paste(im, (x, y), im)
        d.text((x, y + 258), name, fill=(200, 210, 225), font=font(14))
    y = 60 + rows * (cell + 24) + 20
    for i, (name, im) in enumerate(done):
        small = im.resize((64, 64), Image.LANCZOS)
        x = 12 + (i % per_strip) * 70
        sheet.paste(small, (x, y + (i // per_strip) * 70), small)
    sheet.save(SHEET, optimize=True)
    print("UI_SHEET", os.path.relpath(SHEET, REPO), len(done))


RAW_GROUNDED = os.path.join(REPO, "blender", "build", "ui_grounded")
SHEET_GROUNDED = os.path.join(REPO, "assets", "previews", "ui_sheet_grounded.png")


def finish_grounded(name):
    """Desaturated render with a soft contrast lift and a thin dark outline; no coloured glow."""
    im = Image.open(os.path.join(RAW_GROUNDED, name + ".png")).convert("RGBA")
    alpha = im.getchannel("A")
    rgb = im.convert("RGB")
    grey = ImageOps.grayscale(rgb).convert("RGB")
    rgb = Image.blend(rgb, grey, 0.5)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.1)
    rgb = ImageEnhance.Brightness(rgb).enhance(1.04)
    body = rgb.convert("RGBA")
    body.putalpha(alpha)
    outline_alpha = alpha.filter(ImageFilter.MaxFilter(5)).point(lambda a: 235 if a > 24 else int(a * 9.8))
    outline = Image.new("RGBA", im.size, (16, 17, 19, 0))
    outline.putalpha(outline_alpha)
    shadow_alpha = alpha.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(3)).point(lambda a: int(a * 0.35))
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    shadow.paste(Image.new("RGBA", im.size, (0, 0, 0, 255)), (2, 3), shadow_alpha)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.alpha_composite(shadow)
    out.alpha_composite(outline)
    out.alpha_composite(body)
    out.save(os.path.join(OUT, name + ".png"), optimize=True)
    return out


def main_grounded():
    os.makedirs(OUT, exist_ok=True)
    names = sorted(f[:-4] for f in os.listdir(RAW_GROUNDED) if f.endswith(".png"))
    order = {"Portrait": 0, "Item": 1, "Ability": 2}
    names.sort(key=lambda n: (order.get(n.split("_")[0], 9), n))
    done = [(name, finish_grounded(name)) for name in names]
    cols, cell = 8, 280
    rows = (len(done) + cols - 1) // cols
    per_strip = (cols * cell - 12) // 70
    small_h = 20 + 70 * ((len(done) + per_strip - 1) // per_strip) + 20
    sheet = Image.new("RGB", (cols * cell, 60 + rows * (cell + 24) + small_h), (58, 60, 64))
    d = ImageDraw.Draw(sheet)
    d.text((12, 14), "Grounded UI images (256 px, transparent) and at 64 px", fill=(255, 255, 255), font=font(28))
    for i, (name, im) in enumerate(done):
        x = (i % cols) * cell + 12
        y = 60 + (i // cols) * (cell + 24)
        sheet.paste(im, (x, y), im)
        d.text((x, y + 258), name, fill=(220, 225, 232), font=font(14))
    y = 60 + rows * (cell + 24) + 20
    for i, (name, im) in enumerate(done):
        small = im.resize((64, 64), Image.LANCZOS)
        x = 12 + (i % per_strip) * 70
        sheet.paste(small, (x, y + (i // per_strip) * 70), small)
    sheet.save(SHEET_GROUNDED, optimize=True)
    print("UI_SHEET", os.path.relpath(SHEET_GROUNDED, REPO), len(done))


if __name__ == "__main__":
    if sys.argv[1:] == ["grounded"]:
        main_grounded()
    else:
        main()
