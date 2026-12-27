"""Generate the Radio Mast structure: art, texture pack, tile definition and Lua layout.

The mast is a 4x4-square structure (raised concrete slab, four splayed legs at its corners,
equipment cabinet in front) four storeys tall. The default source is the rendered
Blender atlas. Pass --legacy to run the previous procedural renderer instead.
The structure is modelled in 3D, split along the square/storey boundaries and rendered
into one standard 128x256 sprite per (square, storey) that has anything in it.

Run from the project root:  python tools/make_tiles.py
Writes RadioMast/common/media/{texturepacks/radiomast_01.pack, radiomast_01.tiles},
RadioMast/42/media/lua/shared/RadioMast_Layout.lua and docs/structure_preview.png.
"""
import io, math, os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
from pzfmt import write_pack, write_tiles

SHEET = "radiomast_01"
W, H = 128, 256          # standard 2x tile sprite
SS = 4                   # supersampling
N = 4                    # footprint: N x N squares
STOREY = 192             # px of height per storey
STOREYS = 4
MAST_CELL = (3, 3, 0)    # the square the radio object (cabinet) stands on: front corner of the slab
SL = 3                   # slab thickness (px): thin, it is only art and a tall edge would overdraw characters' feet
FOOTINGS = (1, 3, 4, 7)  # Four inner ground cells; the outer ring remains walkable.

# This order is fixed by the existing Workshop mod, including its saved worlds.
CELLS = [(3,3,0),(1,1,0),(0,3,0),(1,2,0),(2,1,0),(3,0,0),
         (1,3,0),(2,2,0),(3,1,0),(2,3,0),(3,2,0)]
CELLS += [(i,j,k) for k in (1,2,3) for i,j in [(1,1),(1,2),(2,1),(2,2)]]

# Live Wire look: clean flat faces, pale grey-green metal, thin darker edges, no grain
STEEL = (178, 186, 184, 255)
RED = (186, 74, 64, 255)
WHITE = (222, 224, 220, 255)
CAB = (150, 164, 150, 255)
PLINTH = (70, 76, 74, 255)
CONCRETE = (180, 178, 170, 255)
CONCRETE_SIDE = (112, 110, 104, 255)
LEFT, RIGHT, TOP = 0.95, 0.78, 1.10


def shade(c, f):
    return tuple(max(0, min(255, int(x * f))) for x in c[:3]) + (255,)


class Recorder:
    """collects 3D primitives and draws each into the sprite of the square/storey it lies in"""

    def __init__(self):
        self.cells = {}
        self.cell = None   # when set, everything goes to this cell unsplit

    def canvas(self, c):
        if c not in self.cells:
            im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
            self.cells[c] = (im, ImageDraw.Draw(im))
        return self.cells[c]

    @staticmethod
    def P(c, p):
        i, j, k = c
        du, dv, dz = p[0] - (i + .5), p[1] - (j + .5), p[2] - STOREY * k
        return ((64 + (du - dv) * 64) * SS, (224 + (du + dv) * 32 - dz) * SS)

    @staticmethod
    def cell_of(p):
        return (min(N - 1, max(0, int(math.floor(p[0])))), min(N - 1, max(0, int(math.floor(p[1])))),
                min(STOREYS - 1, max(0, int(math.floor(p[2] / STOREY)))))

    def line(self, a, b, col, w=1.0):
        if self.cell:
            segs = [(self.cell, a, b)]
        else:
            ts = {0.0, 1.0}
            for ax, planes in ((0, range(N + 1)), (1, range(N + 1)), (2, [STOREY * m for m in range(STOREYS + 1)])):
                if a[ax] != b[ax]:
                    for pl in planes:
                        t = (pl - a[ax]) / (b[ax] - a[ax])
                        if 0 < t < 1:
                            ts.add(t)
            ts = sorted(ts)
            segs = []
            lerp = lambda t: tuple(a[x] + (b[x] - a[x]) * t for x in range(3))
            for t0, t1 in zip(ts, ts[1:]):
                p0, p1 = lerp(t0), lerp(t1)
                segs.append((self.cell_of(lerp((t0 + t1) / 2)), p0, p1))
        for c, p0, p1 in segs:
            _, d = self.canvas(c)
            d.line([self.P(c, p0), self.P(c, p1)], fill=col, width=max(1, int(w * SS)))

    def poly(self, pts, col, outline=None, cell=None, grow=0.0):
        c = cell or self.cell or self.cell_of(tuple(sum(p[x] for p in pts) / len(pts) for x in range(3)))
        _, d = self.canvas(c)
        q = [self.P(c, p) for p in pts]
        if grow:
            cx = sum(p[0] for p in q) / len(q)
            cy = sum(p[1] for p in q) / len(q)
            q = [(cx + (x - cx) * (1 + grow), cy + (y - cy) * (1 + grow)) for x, y in q]
        d.polygon(q, fill=col)
        if outline:
            d.line(q + [q[0]], fill=outline, width=max(1, SS // 2 + 1))

    def dot(self, pt, r, col):
        c = self.cell or self.cell_of(pt)
        _, d = self.canvas(c)
        x, y = self.P(c, pt)
        r *= SS
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)


def face(s, pts, col, f, cell=None):
    s.poly(pts, shade(col, f), shade(col, f * 0.62), cell=cell)


def box(s, u0, v0, z0, u1, v1, z1, col, cell=None):
    lf = [(u0, v1, z0), (u1, v1, z0), (u1, v1, z1), (u0, v1, z1)]
    rf = [(u1, v1, z0), (u1, v0, z0), (u1, v0, z1), (u1, v1, z1)]
    top = [(u0, v1, z1), (u1, v1, z1), (u1, v0, z1), (u0, v0, z1)]
    face(s, lf, col, LEFT, cell)
    face(s, rf, col, RIGHT, cell)
    face(s, top, col, TOP, cell)
    return lf, rf


def at(q, fu, fz):
    bl, br, _, tl = q
    return tuple(bl[i] + (br[i] - bl[i]) * fu + (tl[i] - bl[i]) * fz for i in range(3))


def rect(s, q, fu0, fz0, fu1, fz1, col, outline=None):
    s.poly([at(q, fu0, fz0), at(q, fu1, fz0), at(q, fu1, fz1), at(q, fu0, fz1)], col, outline)


def door(s, q, alert=False):
    rect(s, q, 0.10, 0.08, 0.90, 0.92, shade(CAB, 1.04), shade(CAB, 0.55))
    rect(s, q, 0.20, 0.62, 0.80, 0.86, (28, 36, 34, 255), (16, 20, 20, 255))
    rect(s, q, 0.24, 0.66, 0.76, 0.82, (226, 64, 54, 255) if alert else (118, 196, 142, 255))
    rect(s, q, 0.24, 0.55, 0.50, 0.59, (226, 206, 96, 255))
    for i, fu in enumerate((0.28, 0.44, 0.60, 0.76)):
        s.dot(at(q, fu, 0.42), 1.9, (226, 64, 54, 255) if alert else ((222, 224, 220, 255) if i % 2 == 0 else (206, 82, 70, 255)))
    for i in range(3):
        z = 0.16 + i * 0.05
        s.line(at(q, 0.25, z), at(q, 0.75, z), shade(CAB, 0.55), 1.0)
    s.line(at(q, 0.84, 0.30), at(q, 0.84, 0.50), (60, 66, 64, 255), 1.6)


def vents(s, q):
    rect(s, q, 0.10, 0.08, 0.90, 0.92, shade(CAB, 1.0), shade(CAB, 0.55))
    for i in range(14):
        z = 0.14 + i * 0.055
        s.line(at(q, 0.20, z), at(q, 0.80, z), shade(CAB, 0.5), 1.2)


def build_structure(alert=False):
    s = Recorder()
    # --- raised concrete slab: one top per square, dark sides on the two camera-facing edges
    for i in range(N):
        for j in range(N):
            c = (i, j, 0)
            if i == N - 1:
                s.poly([(N, j, 0), (N, j + 1, 0), (N, j + 1, SL), (N, j, SL)], CONCRETE_SIDE, None, cell=c, grow=0.01)
            if j == N - 1:
                s.poly([(i, N, 0), (i + 1, N, 0), (i + 1, N, SL), (i, N, SL)], shade(CONCRETE_SIDE, 1.12), None, cell=c, grow=0.01)

    cx = cy = N / 2.0
    hb, ht, t_taper = 0.72, 0.17, 0.55          # leg half-extent at the base / top, taper height fraction
    z_base, z_top = SL + 10, 690
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]

    def half(t):
        return hb + (ht - hb) * min(1.0, t / t_taper)

    leg_at = lambda i, t: (cx + legs[i][0] * half(t), cy + legs[i][1] * half(t), z_base + (z_top - z_base) * t)

    # leg footings
    for sx, sy in legs:
        lx, ly = cx + sx * hb, cy + sy * hb
        box(s, lx - 0.17, ly - 0.17, SL, lx + 0.17, ly + 0.17, SL + 10, CONCRETE)

    # panels: ring + X-bracing per face, panels get shorter toward the top like a real mast
    ts = [0.0]
    h = 0.115
    while ts[-1] + h < 1.0:
        ts.append(ts[-1] + h)
        h *= 0.93
    ts.append(1.0)
    order = sorted(range(4), key=lambda i: legs[i][0] + legs[i][1])
    for n, (t0, t1) in enumerate(zip(ts, ts[1:])):
        for i in order:
            j = (i + 1) % 4
            sh = 0.8 if legs[i][0] + legs[i][1] <= 0 else 0.95
            col = shade(STEEL, sh)
            a0, a1, b0, b1 = leg_at(i, t0), leg_at(i, t1), leg_at(j, t0), leg_at(j, t1)
            s.line(a0, b1, col, 1.2)
            s.line(b0, a1, col, 1.2)
            s.line(a1, b1, col, 1.4)
    for i in order:
        sh = 0.8 if legs[i][0] + legs[i][1] <= 0 else 1.0
        for n, (t0, t1) in enumerate(zip(ts, ts[1:])):
            band = RED if (n // 2) % 2 == 0 else WHITE
            s.line(leg_at(i, t0), leg_at(i, t1), shade(band, sh), 2.6)

    # antenna platform below the top: a ring frame, three panel antennas and a dish
    tp = 0.84
    zp = z_base + (z_top - z_base) * tp
    hp = half(tp) + 0.07
    ring = [(cx - hp, cy - hp), (cx + hp, cy - hp), (cx + hp, cy + hp), (cx - hp, cy + hp)]
    for k in range(4):
        a, b = ring[k], ring[(k + 1) % 4]
        s.line((a[0], a[1], zp), (b[0], b[1], zp), shade(STEEL, 0.9), 1.8)
    for k, (ax, ay) in enumerate(ring[:3]):
        s.line((ax, ay, zp - 4), (ax, ay, zp + 46), WHITE, 3.4)         # panel antenna
    s.dot((cx + hp, cy + hp, zp + 14), 6.0, shade(WHITE, 0.95))         # dish toward the viewer
    s.dot((cx + hp, cy + hp, zp + 14), 3.2, shade(STEEL, 0.75))
    top = (cx, cy, z_top)
    s.line(top, (cx, cy, z_top + 36), STEEL, 1.8)
    s.dot((cx, cy, z_top + 38), 3.4, (206, 82, 70, 255))

    # equipment cabinet in front of the tower, at the front corner of the slab, on the mast square
    s.cell = MAST_CELL
    u0, u1, v0, v1 = 3.22, 3.80, 3.28, 3.72
    box(s, u0 - 0.03, v0 - 0.03, SL, u1 + 0.03, v1 + 0.03, SL + 6, PLINTH)
    lf, rf = box(s, u0, v0, SL + 6, u1, v1, SL + 112, CAB)
    door(s, lf, alert)
    vents(s, rf)
    lamp = ((u0 + u1) / 2, (v0 + v1) / 2, SL + 112)
    s.dot(lamp, 2.6, (255, 70, 58, 255) if alert else (70, 76, 74, 255))
    if alert:
        s.dot((lamp[0], lamp[1], lamp[2] + 5), 1.6, (255, 200, 190, 255))
    s.cell = None
    # cable from the cabinet across the slab to the tower
    s.line((u0 + 0.02, v0 + 0.05, SL + 7), (cx + 0.1, cy + 0.1, SL + 7), (40, 44, 44, 255), 2.2)
    return s


def floor_tile():
    """concrete slab floor tile (128x64 diamond). Floors draw before everything else, so unlike
    an object sprite this can never paint over a character standing next to it."""
    S = 4
    im = Image.new("RGBA", (128 * S, 64 * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    dia = [(64 * S, 0), (128 * S, 32 * S), (64 * S, 64 * S), (0, 32 * S)]
    d.polygon(dia, fill=CONCRETE)
    d.line(dia + [dia[0]], fill=shade(CONCRETE, 0.88), width=S)          # joint between slabs
    d.line([(64 * S, 8 * S), (64 * S, 56 * S)], fill=shade(CONCRETE, 0.95), width=S // 2)
    return im.resize((128, 64), Image.LANCZOS)


def legacy_frames():
    s = build_structure()
    frames = {}
    for c, (im, _) in s.cells.items():
        fr = im.resize((W, H), Image.LANCZOS)
        if fr.getchannel("A").getbbox():
            frames[c] = fr
    return frames, build_structure(True).cells[MAST_CELL][0].resize((W,H), Image.LANCZOS), floor_tile()


def rendered_frames():
    path = os.path.join(os.path.dirname(__file__), "..", "art", SHEET + ".png")
    with Image.open(path) as source:
        if source.size != (1024, 1024) or source.mode != "RGBA":
            raise ValueError("Expected a 1024 x 1024 RGBA atlas")
        def crop(i, height=H):
            x,y = W*(i%8), H*(i//8)
            tile = source.crop((x, y, x+W, y+height))
            if not tile.getbbox():
                raise ValueError(f"Empty sprite {i}")
            return tile
        frames = {c: crop(i) for i,c in enumerate(CELLS)}
        return frames, crop(23), crop(24, 64)


def build():
    legacy = "--legacy" in sys.argv
    frames, alert_frame, pad = legacy_frames() if legacy else rendered_frames()
    # Mast square first (index 0), then back-to-front.
    keys = [MAST_CELL] + sorted((c for c in frames if c != MAST_CELL), key=lambda c: (c[2], c[0] + c[1], c[0]))
    if keys != CELLS:
        raise ValueError("Layout changed relative to the existing RadioMast save format")
    index = {c: n for n, c in enumerate(keys)}
    ALERT = len(keys)                       # sprite index of the mast square with the red screen
    cols = 8
    FLOOR = ALERT + 1                       # sprite index of the concrete pad floor tile
    rows = (len(keys) + 2 + cols - 1) // cols

    atlas = Image.new("RGBA", (cols * W, rows * H), (0, 0, 0, 0))
    ents = []
    for c in keys:
        n = index[c]
        x, y = (n % cols) * W, (n // cols) * H
        atlas.paste(frames[c], (x, y))
        ents.append(("%s_%d" % (SHEET, n), x, y, W, H, 0, 0, W, H))
    ax, ay = (ALERT % cols) * W, (ALERT // cols) * H
    atlas.paste(alert_frame, (ax, ay))
    ents.append(("%s_%d" % (SHEET, ALERT), ax, ay, W, H, 0, 0, W, H))
    fx, fy = (FLOOR % cols) * W, (FLOOR // cols) * H
    atlas.paste(pad, (fx, fy))
    # floors are stored like every sprite: in a 128x256 frame with the diamond at the bottom,
    # i.e. trimmed rect 128x64 offset (0, 192) inside an original frame of 128x256 (as vanilla)
    ents.append(("%s_%d" % (SHEET, FLOOR), fx, fy, 128, 64, 0, 192, 128, 256))
    if not legacy:
        from make_states import extend_atlas
        from make_styles import SOURCES
        atlas, ents = extend_atlas(atlas, ents)
        rows = (len(ents) + cols - 1) // cols
    buf = io.BytesIO()
    atlas.save(buf, "PNG")
    pack = write_pack(1, [dict(name=SHEET + "0", flag=1, ents=ents, png=buf.getvalue())])

    mast_props = [
        ("BlocksPlacement", ""), ("CanScrap", ""), ("CustomItem", "RadioMast.RadioMastUnit"),
        ("CustomName", "Cabinet"), ("Facing", "S"), ("GroupName", "Radio Tower"),
        ("IsMoveAble", ""), ("IsoType", "IsoRadio"), ("Material", "Electric"),
        ("PickUpWeight", "400"), ("signal", "radio"), ("solidtrans", ""),
    ]
    # Use the vanilla radio tower's non-destructive pedestrian and vehicle flags.
    # HitByCar would allow a vehicle to delete one section independently.
    footing_props = [("BlocksPlacement", ""), ("MaterialType", "Metal"),
                     ("PhysicsShape", "Tree"), ("StopCar", ""), ("solidtrans", "")]
    floor_props = [("diamondFloor", ""), ("exterior", ""), ("solidfloor", "")]
    tile_list = [[] for _ in range(cols * rows)]
    for n in (0, ALERT):
        tile_list[n] = mast_props
    tile_list[FLOOR] = floor_props
    if not legacy:
        for n in (25, 26, 27, 28):
            tile_list[n] = mast_props
        for n in FOOTINGS:
            tile_list[n] = footing_props
        for n in (*range(11, 23), 29, 30, 31, 32):
            tile_list[n] = [("BlocksPlacement", "")]
        for sprite, base in SOURCES.items():
            tile_list[sprite] = tile_list[base]
    tdef = write_tiles(1, [dict(name=SHEET, img=SHEET + ".png", cols=cols, rows=rows, one=1, tiles=tile_list)])

    root = os.path.join(os.path.dirname(__file__), "..")
    out = os.path.join(root, "RadioMast", "common", "media")
    os.makedirs(os.path.join(out, "texturepacks"), exist_ok=True)
    if not legacy:
        from depth_radiomast import build_depth
        build_depth(atlas, CELLS, out)
    open(os.path.join(out, SHEET + ".tiles"), "wb").write(tdef)
    if "--definitions-only" in sys.argv:
        print("Wrote tile definitions and depth data only.")
        return
    open(os.path.join(out, "texturepacks", SHEET + ".pack"), "wb").write(pack)

    # Lua layout: every other piece, relative to the mast square
    pieces = [(c[0] - MAST_CELL[0], c[1] - MAST_CELL[1], c[2], "%s_%d" % (SHEET, index[c]))
              for c in keys if c != MAST_CELL]
    lua = ["-- generated by tools/make_tiles.py: do not edit", "RadioMast = RadioMast or {}",
           'RadioMast.MAST_SPRITE = "%s_0"' % SHEET,
           'RadioMast.MAST_SPRITE_ALERT = "%s_%d"' % (SHEET, ALERT),
           'RadioMast.PAD_SPRITE = "%s_%d"' % (SHEET, FLOOR),
           "-- { dx, dy, dz, sprite } relative to the mast square", "RadioMast.PIECES = {"]
    lua += ['    { %d, %d, %d, "%s" },' % p for p in pieces]
    lua.append("}")
    lua.append("-- square offsets of the footprint from the mast square, per axis")
    lua.append("RadioMast.FOOTPRINT_FROM = %d" % (-MAST_CELL[0]))
    lua.append("RadioMast.FOOTPRINT_TO = %d" % (N - 1 - MAST_CELL[0]))
    open(os.path.join(root, "RadioMast", "42", "media", "lua", "shared", "RadioMast_Layout.lua"), "w").write(
        "\n".join(lua) + "\n")

    # preview: pieces drawn where the game would draw them, back to front
    pw, ph = N * 128 + 128, N * 64 + STOREY * STOREYS + 192
    prev = Image.new("RGBA", (pw, ph), (74, 86, 70, 255))
    for i in range(N):                      # the pad floor goes down first, like the game draws it
        for j in range(N):
            prev.alpha_composite(pad, ((i - j) * 64 + N * 64, (i + j) * 32 - 32 + STOREY * STOREYS + 224))
    for c in sorted(keys, key=lambda c: (c[0] + c[1], c[2])):
        i, j, k = c
        ox = (i - j) * 64 + N * 64 - 0
        oy = (i + j) * 32 - STOREY * k + STOREY * STOREYS
        prev.alpha_composite(frames[c], (ox, oy))
    os.makedirs(os.path.join(root, "docs"), exist_ok=True)
    # The opaque slab reaches the original lower edge. Balance the space
    # above and below the full-height tower in the inspection preview.
    preview = Image.new("RGBA", (pw, ph - 200), (74, 86, 70, 255))
    preview.paste(prev.crop((0, 264, pw, ph)))
    preview.save(os.path.join(root, "docs", "structure_preview.png"))
    print("ok: %d sprites, %d bytes pack, %d bytes tiles" % (len(ents), len(pack), len(tdef)))


if __name__ == "__main__":
    build()
