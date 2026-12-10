"""Workshop art: poster.png (512x512, shown in the mod list) and preview.png (Workshop page).

Built from docs/structure_preview.png (written by make_tiles.py). Run from the project root:
    python tools/make_art.py
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

root = os.path.join(os.path.dirname(__file__), "..")
src = Image.open(os.path.join(root, "docs", "structure_preview.png")).convert("RGBA")
bg = src.getpixel((2, 2))
# crop to the structure (everything that is not the flat preview background)
mask = Image.new("L", src.size, 0)
px, mp = src.load(), mask.load()
for y in range(src.height):
    for x in range(src.width):
        if px[x, y][:3] != bg[:3]:
            mp[x, y] = 255
box = mask.getbbox()
tower = src.crop(box)
alpha = Image.new("L", tower.size, 0)
tp = tower.load(); ap = alpha.load()
for y in range(tower.height):
    for x in range(tower.width):
        if tp[x, y][:3] != bg[:3]:
            ap[x, y] = 255
tower.putalpha(alpha)


def font(size, bold=True):
    for name in ("segoeuib.ttf", "arialbd.ttf", "segoeui.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype("C:/Windows/Fonts/" + name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def canvas(size):
    im = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(im)
    for y in range(size):                      # dusk sky: dark slate to a warm horizon glow
        t = y / size
        d.line([(0, y), (size, y)], fill=(int(24 + 70 * t * t), int(32 + 46 * t), int(44 + 30 * t), 255))
    return im


def place(im, height, title):
    s = height / tower.height
    t = tower.resize((max(1, int(tower.width * s)), height), Image.LANCZOS)
    x = (im.width - t.width) // 2
    y = im.height - t.height - int(im.height * (0.06 if title else 0.04))
    glow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([x - 40, y + t.height - 34, x + t.width + 40, y + t.height + 24], fill=(0, 0, 0, 110))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(10)))
    im.alpha_composite(t, (x, y))


def title_block(im, big, small):
    d = ImageDraw.Draw(im)
    f1, f2 = font(int(im.width * 0.115)), font(int(im.width * 0.04))
    w = d.textlength(big, font=f1)
    d.text(((im.width - w) / 2 + 2, im.height * 0.045 + 2), big, font=f1, fill=(0, 0, 0, 160))
    d.text(((im.width - w) / 2, im.height * 0.045), big, font=f1, fill=(236, 238, 232, 255))
    w2 = d.textlength(small, font=f2)
    d.text(((im.width - w2) / 2, im.height * 0.045 + im.width * 0.135), small, font=f2, fill=(214, 96, 84, 255))


# poster: the structure on the sky, no text (the game shows the mod name next to it)
p = canvas(512)
place(p, 470, None)
p.convert("RGB").save(os.path.join(root, "RadioMast", "poster.png"))
p.convert("RGB").save(os.path.join(root, "RadioMast", "42", "poster.png"))

# workshop preview: with a title
w = canvas(512)
place(w, 360, True)
title_block(w, "RADIO TOWER", "BUILD 42  \u2022  LIVE WIRE READY")
w.convert("RGB").save(os.path.join(root, "docs", "preview.png"))
print("art written")
