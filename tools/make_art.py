"""Assemble both 512px covers and the 32px inventory icon from the Blender art."""

from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art"
MOD = ROOT / "RadioMast"


def cover(name, center, top, bottom):
    background = Image.open(ART / (name + "-background.png")).convert("RGBA")
    tower = Image.open(ART / "Tower.png").convert("RGBA")
    height = bottom - top
    width = round(height * tower.width / tower.height)
    tower = tower.resize((width, height), Image.Resampling.LANCZOS)
    left = center - width // 2
    shade = Image.new("L", background.size)
    shade.paste(tower.getchannel("A"), (left, top + 5))
    shadow = Image.new("RGBA", background.size)
    shadow.putalpha(
        shade.filter(ImageFilter.GaussianBlur(5)).point(lambda a: round(a * 0.36))
    )
    background.alpha_composite(shadow)
    background.alpha_composite(tower, (left, top))
    return background.convert("RGB")


def build():
    workshop = cover("Workshop", 735, 109, 938)
    poster = cover("Poster", 512, 74, 961)
    for image, dest in (
        (workshop, ROOT / "docs" / "preview.png"),
        (poster, MOD / "poster.png"),
        (poster, MOD / "42" / "poster.png"),
    ):
        image.resize((512, 512), Image.Resampling.LANCZOS).save(dest, optimize=True)
    icon = Image.open(ART / "Item_RadioMastKit.png")
    if icon.size != (32, 32) or icon.mode != "RGBA":
        raise ValueError("Expected a transparent 32 x 32 inventory icon")
    icon.save(MOD / "42/media/textures/Item_RadioMastKit.png")
    print("Wrote Workshop preview, both game posters and the tower kit icon.")


if __name__ == "__main__":
    build()
