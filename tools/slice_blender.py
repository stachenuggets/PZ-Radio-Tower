"""Cut the orthographic Blender passes into the original 25 RadioMast sprites.

Uses ray intersections with the visible mesh to assign each pixel to a square
and floor. The pad stays a floor. Only its bevel and contact shadows are details.
Run after render_blender.py with a Python environment containing Pillow and numpy.
"""

import math
from pathlib import Path

import numpy as np
from make_tiles import CELLS
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art"
CACHE = ART / "cache"
SIZE = (512, 1024)


def offset(cell):
    i, j, k = cell
    return 192 + 64 * (i - j), 576 + 32 * (i + j) - 192 * k


def load(name):
    with Image.open(CACHE / (name + ".png")) as src:
        w, h = src.size
        if w * 2 != h or w % 512:
            raise ValueError("Expected the 512 x 1024 game camera at an integer scale")
        # Pillow resamples RGBA in premultiplied space.
        img = src.convert("RGBA").resize(SIZE, Image.Resampling.LANCZOS)
    arr = np.array(img)
    arr[arr[:, :, 3] < 7] = 0
    arr[:, :, 3][arr[:, :, 3] >= 235] = 255
    return arr


def rendered(arr):
    val = arr.astype(np.float32)
    val[:, :, :3] = (val[:, :, :3] - 121) * 1.08 + 118
    return Image.fromarray(np.clip(np.rint(val), 0, 255).astype(np.uint8))


def surfaces():
    # Expand the ray hit to adjacent anti-aliased pixels only.
    points = np.load(CACHE / "pos.npy")
    for _ in range(2):
        prev = points.copy()
        for dy, dx in [
            (0, 1),
            (0, -1),
            (1, 0),
            (-1, 0),
            (1, 1),
            (1, -1),
            (-1, 1),
            (-1, -1),
        ]:
            q = np.roll(prev, (dy, dx), axis=(0, 1))
            fill = np.isnan(points[:, :, 0]) & np.isfinite(q[:, :, 0])
            points[fill] = q[fill]
    return points


def floor_and_shade(y, x):
    base = load("bare")
    shaded = load("slabs")
    # Sample an internal slab. A half-open diamond repeats with no alpha seams.
    pad = base[864:928, 256:384].copy()
    y0, x0 = np.mgrid[0:64, 0:128]
    edge = np.abs(x0 - 63.5) + 2 * np.abs(y0 - 31.5)
    pad[:, :, 3] = np.where(edge < 64, 255, 0)
    pad[edge >= 64] = 0
    pad[:, :, :3][(edge >= 62) & (edge < 64)] = (
        pad[:, :, :3][(edge >= 62) & (edge < 64)] * 0.86
    ).astype(np.uint8)
    # Compare paired renders, keeping only contact shading above the repeatable floor.
    diff = np.mean(
        shaded[:, :, :3].astype("f") / np.maximum(1.0, base[:, :, :3].astype("f")),
        axis=2,
    )
    inner = (np.abs(x - 255.5) + 2 * np.abs(y - 895.5)) < 256
    ao = np.zeros_like(base)
    ao[:, :, :3] = [42, 33, 31]
    ao[:, :, 3] = np.where(
        (diff < 0.948) & inner, np.clip((0.98 - diff) * 263, 0, 145), 0
    )
    ao[ao[:, :, 3] == 0] = 0
    dy = 1023.5 - y - np.abs(x - 255.5) / 2
    fascia = (dy >= 0) & (dy < 3.0)
    ao[fascia, :3] = np.where(x[fascia, None] < 256, [115, 106, 92], [83, 80, 75])
    ao[fascia, 3] = 255
    ao[fascia & (dy < 1), :3] = [56, 54, 51]
    return Image.fromarray(pad), Image.fromarray(ao)


def assign(structure, composite, y, x):
    hits = surfaces()
    # Exact game projection on the pad for pixels with no 3-D hit.
    X = (x - 255.5) / 128 + (y - 895.5) / 64
    Y = (x - 255.5) / 128 - (y - 895.5) / 64
    valid = np.isfinite(hits[:, :, 0]) & (structure[:, :, 3] > 0)
    u = np.where(valid, hits[:, :, 0], X) + 2
    v = 2 - np.where(valid, hits[:, :, 1], Y)
    h = np.where(valid, hits[:, :, 2], 0) / math.sqrt(6)
    score = np.full(x.shape, np.inf, dtype=np.float32)
    owner = np.full(x.shape, -1, dtype=np.int16)
    for i, c in enumerate(CELLS):
        left, top = offset(c)
        sl = np.s_[top : top + 256, left : left + 128]
        # If a detail crosses the old envelope, choose the closest legal frame.
        cost = (
            (u[sl] - c[0] - 0.5) ** 2
            + (v[sl] - c[1] - 0.5) ** 2
            + 4 * (h[sl] - c[2] - 0.5) ** 2
        )
        if i == 0:
            cost = cost + np.where(valid[sl], 20, 0)
        better = cost < score[sl]
        score[sl][better] = cost[better]
        owner[sl][better] = i
    lost = (owner < 0) & (np.array(composite)[:, :, 3] > 0)
    if np.any(lost):
        raise ValueError(
            f"Art outside the original sprite envelope at {np.where(lost)[0].size} pixels"
        )
    return owner


def restore_hidden_braces(layers, structure, owners):
    """Fill occluded steel on lower floors. Never cover a visible upper pixel."""
    cells = np.array(CELLS)

    upper = cells[owners, 2]
    depth = cells[owners, 0] + cells[owners, 1]
    for k in range(3):
        cut = np.array(rendered(load(f"cut{k + 1}")))
        behind = (upper > k) & (structure[:, :, 3] == 255) & (cut[:, :, 3] > 20)
        # A crossing behind a higher truss is on the far side of this floor.
        used = np.zeros_like(behind)
        for i in ((1, 3, 4, 7), (11, 12, 13, 14), (15, 16, 17, 18))[k]:
            a, b, _ = CELLS[i]
            ox, oy = offset(CELLS[i])
            sl = np.s_[oy : oy + 256, ox : ox + 128]
            region = behind[sl] & ~used[sl] & (depth[sl] >= a + b)
            piece = np.array(layers[i])
            piece[region] = cut[sl][region]
            layers[i] = Image.fromarray(piece)
            used[sl] |= region
        print(f"Restored {used.sum()} occluded pixels for floor {k + 1}.")


def save_fittings():
    """Bake three separated east-face attachments per alternate finish."""
    sheet = Image.new("RGBA", (384, 512))
    for row, style in enumerate(("military", "survivor")):
        hardware = rendered(load(style))
        remaining = hardware.copy()
        for col, (index, low, high) in enumerate(((4, 720, 928), (13, 520, 720), (17, 288, 520))):
            x, y = offset(CELLS[index])
            if not y <= low < high <= y + 256:
                raise ValueError("Invalid hardware cut")
            region = x, low, x + 128, high
            image = hardware.crop(region)
            if not image.getbbox():
                raise ValueError(f"Missing {style} hardware on sprite {index}")
            sheet.paste(image, (128 * col, 256 * row + low - y))
            remaining.paste((0, 0, 0, 0), region)
        if remaining.getbbox():
            raise ValueError(f"Hardware spills outside the east sprites: {remaining.getbbox()}")
    sheet.save(ART / "fittings.png", optimize=True)


def build():
    save_fittings()
    y, x = np.mgrid[0:1024, 0:512]
    floor, shade = floor_and_shade(y, x)
    structure = load("structure")
    obj = shade.copy()
    obj.alpha_composite(rendered(structure))
    owners = assign(structure, obj, y, x)
    atlas = Image.new("RGBA", (1024, 1024))
    layers = []
    for i, c in enumerate(CELLS):
        ox, oy = offset(c)
        img = np.array(obj.crop((ox, oy, ox + 128, oy + 256)))
        img[owners[oy : oy + 256, ox : ox + 128] != i] = 0
        layers.append(Image.fromarray(img))
    restore_hidden_braces(layers, structure, owners)
    pad = Image.new("RGBA", SIZE)
    for i in range(4):
        for j in range(4):
            a, b = offset((i, j, 0))
            pad.alpha_composite(floor, (a, b + 192))
    under = pad.copy()
    under.alpha_composite(obj)
    # Keep the cabinet independently swappable, including its two lamp states.
    ready = load("normal")
    alert = load("alert")
    outside = np.ones(ready.shape[:2], dtype=bool)
    outside[768:1024, 192:320] = False
    if np.any(ready[:, :, 3][outside]) or np.any(alert[:, :, 3][outside]):
        raise ValueError("Cabinet outside the front square")
    # Lock identical body pixels across the two denoised renders.
    screen = (x > 206) & (x < 250) & (y > 890) & (y < 943)
    light = (x > 254) & (x < 285) & (y > 828) & (y < 872)
    alert[~(screen | light)] = ready[~(screen | light)]
    # At the sill, merge the contact shadow with the fully opaque slab before
    # putting the cabinet above it. This avoids rounding twice at alpha edges.
    support = layers[0]
    slab = pad.crop((192, 768, 320, 1024))
    mask = (
        (np.array(support)[:, :, 3] > 0)
        & (ready[768:, 192:320, 3] > 0)
        & (np.array(slab)[:, :, 3] == 255)
    )
    support.paste(Image.alpha_composite(slab, support), (0, 0), Image.fromarray(mask))
    for i, (state, source) in enumerate([("normal", ready), ("alert", alert)]):
        cabinet = rendered(source)
        ref = under.copy()
        ref.alpha_composite(cabinet)
        ref.save(CACHE / ("reference_" + state + ".png"))
        tile = support.copy()
        tile.alpha_composite(cabinet.crop((192, 768, 320, 1024)))
        if i == 0:
            layers[0] = tile
        else:
            layers.append(tile)
    layers.append(floor)
    for i, p in enumerate(layers):
        if p.getbbox() is None:
            raise ValueError(f"Empty sprite {i}")
        atlas.paste(p, (128 * (i % 8), 256 * (i // 8)))
    atlas.save(ART / "radiomast_01.png")
    hero = Image.open(CACHE / "hero.png").convert("RGBA")
    art = hero.crop(hero.getbbox())
    art.resize(
        (round(art.width * 1400 / art.height), 1400), Image.Resampling.LANCZOS
    ).save(ART / "Tower.png", optimize=True)
    # Keep the close-up as a documentation render without Blender path stamps.
    with Image.open(CACHE / "close.png") as detail:
        close = Image.new("RGB", detail.size, "#233034")
        close.paste(detail, (0, 0), detail.getchannel("A"))
        (ROOT / "docs").mkdir(exist_ok=True)
        close.resize((720, 720), Image.Resampling.LANCZOS).save(
            ROOT / "docs" / "field_cabinet.png", optimize=True
        )
    print("Wrote the base atlas, optional fittings, portrait and cabinet detail")


if __name__ == "__main__":
    build()
