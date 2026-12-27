"""Draw the field guide from the final pack, including both optional hardware sets."""
import io

from PIL import Image, ImageDraw, ImageFont

from make_styles import ROOT, STYLES, VARIANTS, tile
from make_tiles import CELLS
from pzfmt import read_pack


def projection(sheet, style, severity):
    frame = Image.new("RGBA", (512, 1024))
    pad = tile(sheet, 24).crop((0, 0, 128, 64))
    for i in range(4):
        for j in range(4):
            frame.alpha_composite(pad, (192 + 64 * (i - j), 768 + 32 * (i + j)))
    lookup = {base: index for index, (label, wear, base) in enumerate(VARIANTS, 33)
              if label == style and (wear == severity or base >= 16)}
    lookup[0] = 26 if severity == 4 else 27 if severity == 3 else 0
    for index in sorted(range(len(CELLS)), key=lambda n: sum(CELLS[n][:2])):
        i, j, h = CELLS[index]
        x = 192 + 64 * (i - j)
        y = 576 + 32 * (i + j) - 192 * h
        frame.alpha_composite(tile(sheet, lookup.get(index, index)), (x, y))
    return frame


def font(size, mono=False):
    names = ("consolab.ttf", "DejaVuSansMono-Bold.ttf") if mono else (
        "bahnschrift.ttf", "DejaVuSans-Bold.ttf")
    for name in names:
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default(size=size)


def build():
    pack = ROOT / "RadioMast/common/media/texturepacks/radiomast_01.pack"
    _, pages, _ = read_pack(pack)
    atlas = Image.open(io.BytesIO(pages[0]["png"])).convert("RGBA")
    paper = Image.new("RGB", (1584, 1460), "#151e21")
    ink = ImageDraw.Draw(paper)
    chalk, accent, rule, gray = "#f7efd8", "#f2b141", "#495653", "#b3c4bc"
    ink.text((48, 43), "RADIO TOWER", chalk, font(52), anchor="lt")
    ink.text((1536, 63), "FIELD GUIDE    /    BUILD 42", accent, font(24, True), anchor="rt")
    ink.line((48, 115, 1535, 115), fill=rule, width=2)
    for i, label in enumerate(STYLES):
        cx = 288 + 504 * i
        ink.text((cx - 208, 151), "0" + str(i + 1), accent, font(27, True), anchor="lt")
        ink.text((cx - 152, 147), label.upper(), chalk, font(32), anchor="lt")
        ink.rectangle((cx - 240, 202, cx + 239, 1000), fill="#233034")
        for y in range(229, 986, 40):
            ink.line((cx - 220, y, cx - (203 if y % 160 == 69 else 215), y), fill=rule, width=2)
        tower = projection(atlas, label, 0).crop((0, 128, 512, 1024))
        tower = tower.resize((436, 763), Image.Resampling.LANCZOS)
        paper.paste(tower, (cx - 218, 218), tower)
    ink.text((48, 1049), "STRUCTURAL WEAR", chalk, font(30), anchor="lt")
    ink.text((1536, 1053), "CONDITION    /    CIVILIAN", gray, font(22, True), anchor="rt")
    for i in range(5):
        left = 48 + i * 300
        ink.rectangle((left, 1105, left + 287, 1355), fill="#233034")
        detail = projection(atlas, STYLES[0], i).crop((112, 489, 400, 740))
        paper.paste(detail, (left, 1105), detail)
        ink.text((left, 1382), f"{100 - 25 * i}%", accent if i >= 3 else chalk, font(28, True), anchor="lt")
        for j in range(4):
            x = left + 133 + 40 * j
            ink.rectangle((x, 1388, x + 32, 1398), accent if j < 4 - i else rule)
    paper.save(ROOT / "docs" / "tower_styles.png", optimize=True)


if __name__ == "__main__":
    build()
