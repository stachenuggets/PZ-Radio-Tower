"""Build 42 depth maps from the world-space pass of the Blender orthographic rig.

Run via make_tiles.py. A release checkout reuses the supplied depth atlas until
the Blender position cache has been regenerated.
"""

import math
from pathlib import Path

from PIL import Image, ImageChops
from make_styles import PAGE_SIZE, SOURCES, TOTAL, VARIANTS, fitting

SHEET = "radiomast_01"
CABINETS = (0, 23, 25, 26, 27, 28)
TIP_SOURCES = {29: 22, 30: 19, 31: 20, 32: 21}
# Coordinates relative to the cabinet square, in game x, height, y order.
# The body, overhanging canopy, base, radio panel, handset and lamp.
BOXES = (
    ((-4050, 900, -3350), (3200, 14500, 3180)),
    ((-4520, 14100, -4100), (3680, 15400, 3480)),
    ((-4560, 0, -3820), (3720, 960, 3140)),
    ((-3220, 2150, 3010), (2280, 13200, 4050)),
    ((3080, 8150, 620), (4610, 12100, 2110)),
    ((300, 15400, -1630), (2060, 17600, 140)),
)


def write_geometry(out):
    lines = [
        "tileGeometry",
        "{",
        "    VERSION = 2,",
        "    tileset",
        "    {",
        f"        name = {SHEET},",
    ]
    for index in range(TOTAL):
        if index == 24:  # diamond floor handled by the game
            continue
        lines += [
            "        tile",
            "        {",
            f"            xy = {index % 8}x{index // 8},",
        ]
        if index in CABINETS:
            for lo, hi in BOXES:
                lines += [
                    "            box",
                    "            {",
                    "                translate = 0x0x0,",
                    "                rotate = 0x0x0,",
                    "                min = " + "x".join(map(str, lo)) + ",",
                    "                max = " + "x".join(map(str, hi)) + ",",
                    "            }",
                ]
        else:
            lines += [
                "            properties",
                "            {",
                "                Translucent = true,",
                "            }",
            ]
        lines += ["        }"]
    lines += ["    }", "}"]
    (out / "tileGeometry.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    # All six cabinet variants share a physical shell. Also emit the exact same
    # pixels on each frame so older clients can read them without remapping.
    aliases = ["tileDepthTextureAssignments", "{", "    VERSION = 1,"]
    aliases += [f"    {SHEET}_{n} = {SHEET}_0," for n in CABINETS[1:]]
    aliases.append("}")
    (out / "tileDepthTextureAssignments.txt").write_text(
        "\n".join(aliases) + "\n", encoding="utf-8"
    )


def depth_pixels(atlas, cells, cache):
    import numpy as np

    # B42 stores one grayscale depth per visible pixel; 0 is transparent.
    # Axes point toward a camera at (+X, -Y, +Z), 30 degrees above horizontal.
    def encode(horizontal, height):
        depth = math.sqrt(0.375) * horizontal + 0.5 * height
        return np.rint(np.clip(190.3 - 103.8 * depth, 1, 255)).astype(np.uint8)

    y, x = np.mgrid[0:256, 0:128]
    sx, sy = (x - 63.5) / 64, (y - 223.5) / 32
    ground = encode(sy, 0)
    vertical = math.sqrt(6)
    # Project the cabinet proxies along each ray. The nearest valid intersection
    # gives the foreground depth even where its shadow overlaps a tower foot.
    cabinet = ground.copy()
    for lo, hi in BOXES:
        x0, h0, y0 = np.array(lo) / 10000
        x1, h1, y1 = np.array(hi) / 10000
        near = np.minimum(np.minimum(2 * x1 - sx, 2 * y1 + sx), sy + vertical * h1)
        far = np.maximum(np.maximum(2 * x0 - sx, 2 * y0 + sx), sy + vertical * h0)
        hits = near >= far
        value = encode(near, (near - sy) / vertical)
        cabinet[hits] = np.minimum(cabinet[hits], value[hits])

    def positions(name):
        pos = np.load(cache / name, allow_pickle=False)
        if pos.shape != (1024, 512, 3):
            raise ValueError("Depth generation requires the 512 x 1024 game camera")
        # Fill only a narrow fringe at antialiased edges of beams and wires.
        for _ in range(2):
            old = pos.copy()
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                rolled = np.roll(old, (dy, dx), axis=(0, 1))
                fill = ~np.isfinite(pos[:, :, 0]) & np.isfinite(rolled[:, :, 0])
                pos[fill] = rolled[fill]
        return pos

    pos = positions("pos.npy")
    accessories = {"military": positions("pos_11.npy"), "survivor": positions("pos_12.npy")}
    with Image.open(cache.parent / "fittings.png") as src:
        sheet = src.copy()
    alpha = np.array(atlas.getchannel("A"))
    depth = np.zeros(PAGE_SIZE[::-1], dtype=np.uint8)
    for index in range(TOTAL):
        if index == 24:
            continue
        oy, ox = (index // 8) * 256, (index % 8) * 128
        slot = np.s_[oy : oy + 256, ox : ox + 128]
        mask = alpha[slot] > 0
        if index in CABINETS:
            result = cabinet
        else:
            base = SOURCES.get(index, TIP_SOURCES.get(index, index))
            i, j, k = cells[base]
            left, top = 192 + 64 * (i - j), 576 + 32 * (i + j) - 192 * k
            points = pos[top : top + 256, left : left + 128]
            if index in SOURCES:
                style = VARIANTS[index - 33][0]
                extra = fitting(sheet, style, base)
                if extra is not None:
                    hits = accessories[style][top : top + 256, left : left + 128]
                    visible = (np.asarray(extra.getchannel("A")) > 0) & np.isfinite(hits[:, :, 2])
                    points = np.where(visible[:, :, None], hits, points)
            # Reproject relative to the tile base using the mesh height on the
            # appropriate storey. A cut edge cannot belong to a higher floor.
            h = np.clip(np.nan_to_num(points[:, :, 2]) - k * vertical, 0, vertical)
            if index == 30:
                # Slightly behind the physical bulb, within the emissive halo.
                h = np.where(np.isfinite(points[:, :, 2]), h, 9.5 - k * vertical)
            result = encode(sy + vertical * h, h)
        depth[slot][mask] = result[mask]
    return depth


def check_depth(atlas, dest):
    # A same-sized depth sheet from a different render can hide parts of
    # the mast. Compare occupied pixels without requiring NumPy or Blender.
    if not dest.exists():
        raise FileNotFoundError(
            "Render the Blender position pass before building the depth map."
        )
    with Image.open(dest) as depth:
        if (
            depth.mode != "P"
            or depth.size != PAGE_SIZE
            or depth.info.get("transparency") != 0
        ):
            raise ValueError("Invalid depth sheet. Re-render the Blender position pass.")
        mask = atlas.getchannel("A").crop((0, 0, *depth.size))
        mask = mask.point(lambda a: 255 if a else 0)
        mask.paste(0, (0, 768, 128, 1024))  # slot 24 uses the game's floor depth
        occupied = depth.convert("RGBA").getchannel("A")
        if ImageChops.difference(mask, occupied).getbbox():
            raise ValueError(
                "Tower silhouettes changed. Re-render the Blender position pass."
            )


def build_depth(atlas, cells, media):
    out = Path(media)
    dest = out / "depthmaps" / ("DEPTH_" + SHEET + ".png")
    dest.parent.mkdir(exist_ok=True)
    cache = Path(__file__).resolve().parents[1] / "art" / "cache"
    if not (cache / "pos.npy").exists():
        check_depth(atlas, dest)
    else:
        values = depth_pixels(atlas, cells, cache)
        indexed = Image.frombytes("P", PAGE_SIZE, values.tobytes())
        indexed.putpalette([i for i in range(256) for _ in range(3)])
        indexed.save(dest, transparency=0, optimize=True)
    write_geometry(out)
