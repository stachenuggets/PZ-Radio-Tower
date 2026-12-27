"""Map shared Blender frames to field variants and cumulative corrosion stages.

Keep this order in sync with lua/shared/RadioMast_Styles.lua.  Slots 0..32
belong to the original tower. Reusing the crown, pad, deck and rear members
keeps all combinations on a single 1024 x 4096 texture page.
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
STYLES = ("civilian", "military", "survivor")
LOWER = (3, 4, 7, 12, 13, 14)
DECK = (16, 17, 18)
HARDWARE = (4, 13, 17)
VARIANTS = [
    (style, severity, base)
    for style in STYLES
    for severity in range(5)
    if severity or style != "civilian"
    for base in LOWER
] + [(style, 0, base) for style in STYLES[1:] for base in DECK]
SOURCES = {33 + i: item[2] for i, item in enumerate(VARIANTS)}
TOTAL = 33 + len(VARIANTS)
PAGE_SIZE = (1024, 4096)


def fitting(sheet, style, base):
    if style == "civilian" or base not in HARDWARE:
        return None
    x = HARDWARE.index(base) * 128
    y = (STYLES.index(style) - 1) * 256
    return sheet.crop((x, y, x + 128, y + 256))


def blend(rgb, paint, weight):
    return rgb + (paint - rgb) * np.clip(weight, 0, 1)[..., None]


def paint_frame(frame, base, style):
    """Preserve directional highlights, neutral antenna faces and safety markings."""
    if style == "civilian":
        return frame
    arr = np.array(frame)
    rgb = arr[:, :, :3].astype(np.float32)
    r, g, b = np.moveaxis(rgb, 2, 0)
    red = (r > g * 1.56) & (r > b * 1.65) & (r > 42)
    ivory = (b > 82) & (g >= b * .89) & (r > b * .92) & (g > .79 * r)
    y, x = np.mgrid[:256, :128]
    if base in LOWER[:3]:
        ivory &= y < 182
    if base == 12:
        ivory &= ((x - 48) ** 2 + (.77 * (y - 80)) ** 2) > 43 ** 2
    if base == 16:
        # Keep the ceramic panel white where it crosses into the crown.
        ivory &= (x > 81) | (y > 110)
    if base == 17:
        ivory &= y > 121
    if style == "military":
        dark, light = [104, 114, 70], [181, 172, 120]
    else:
        dark, light = [61, 130, 134], [213, 149, 82]
    painted = np.array(dark) * np.minimum(1.45, r / 159)[..., None]
    rgb = blend(rgb, painted, red.astype(float))
    rgb = blend(rgb, np.array(light) * (g / 191)[..., None], ivory * .91)
    arr[:, :, :3] = np.clip(np.rint(rgb), 0, 255).astype(np.uint8)
    return Image.fromarray(arr)


def weather(frame, base, severity):
    if severity == 0:
        return frame
    arr = np.array(frame)
    rgb = arr[:, :, :3].astype(np.float32)
    # Keep the same streaks and chips across transitions. Rain runs vertically
    # while flaking paint is distributed in shorter, irregular islands.
    rng = np.random.RandomState(4270 + base)

    def grain(width, height):
        noise = rng.randint(0, 256, (height, width), dtype=np.uint8)
        img = Image.fromarray(noise).resize((128, 256), Image.Resampling.BICUBIC)
        return np.asarray(img, dtype=np.float32) / 255

    islands = grain(15, 22)
    runs = grain(51, 7)
    flecks = grain(128, 256)
    patch = islands * .48 + runs * .25 + flecks * .27
    oxide = np.clip((patch - (.79 - severity * .108)) * 7.5, 0, 1)
    value = np.mean(rgb, axis=2)
    # Preserve the contact shading and silhouettes on the slab.
    oxide *= np.clip((value - 20) / 36, 0, 1)
    warm = np.array([148., 73., 36.]) * (.31 + value / 256 + (flecks - .45) * .57)[..., None]
    rgb = blend(rgb, warm, oxide * .94)
    rgb *= 1 - .06 * severity
    # Deep damage removes a few spans without removing a whole object or foot.
    # Do this before the depth mask is built so holes remain transparent.
    if severity >= 2:
        damage = Image.new("L", frame.size)
        draw = ImageDraw.Draw(damage)
        if base == 12:
            for line in (
                [(21, 58), (28, 65), (24, 76), (36, 88), (34, 94)],
                [(36, 88), (56, 91), (61, 102), (78, 109)],
                [(28, 65), (43, 66), (51, 55), (72, 44)],
            )[:severity - 1]:
                draw.line(line, fill=255, width=1 + severity // 3)
            if severity == 4:
                draw.polygon([(40, 131), (53, 106), (60, 109), (61, 86),
                              (80, 101), (95, 137)], fill=190)
        if severity >= 3:
            scars = {
                3: [(72, 146), (112, 104)], 4: [(54, 129), (15, 104)],
                7: [(40, 112), (88, 43)], 13: [(31, 127), (36, 73)],
                14: [(36, 118), (77, 137)]
            }
            for cx, cy in scars.get(base, [])[:severity - 2]:
                draw.polygon([(cx - 11, cy - 9), (cx + 8, cy - 12),
                              (cx + 15, cy + 5), (cx - 10, cy + 13)], fill=190)
        rgb[np.asarray(damage) == 255] *= .22
        arr[np.asarray(damage) == 190, 3] = 0
    arr[:, :, :3] = np.clip(np.rint(rgb), 0, 255).astype(np.uint8)
    arr[arr[:, :, 3] == 0] = 0
    return Image.fromarray(arr)


def tile(atlas, index):
    left, top = 128 * (index % 8), 256 * (index // 8)
    return atlas.crop((left, top, left + 128, top + 256))


def add_styles(atlas, entries):
    if len(entries) != 33 or atlas.size != PAGE_SIZE:
        raise ValueError("Expected the first 33 tower sprites before appending styles")
    with Image.open(ROOT / "art" / "fittings.png") as sheet:
        if sheet.size != (384, 512) or sheet.mode != "RGBA":
            raise ValueError("Invalid fitting layers. Re-run the Blender slicer.")
        cached = {}
        for index, (style, severity, base) in enumerate(VARIANTS, 33):
            if (style, base) not in cached:
                image = paint_frame(tile(atlas, base), base, style)
                equipment = fitting(sheet, style, base)
                if equipment is not None:
                    image = Image.alpha_composite(image, equipment)
                cached[style, base] = image
            image = weather(cached[style, base], base, severity)
            left, top = 128 * (index % 8), 256 * (index // 8)
            atlas.paste(image, (left, top))
            entries.append((f"radiomast_01_{index}", left, top, 128, 256, 0, 0, 128, 256))
    return atlas, entries
