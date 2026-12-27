"""Run offline checks from any directory. No game, server, network or Steam account needed."""
from collections import Counter
from pathlib import Path
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from PIL import Image, ImageChops
from lupa.lua51 import LuaRuntime
from pzfmt import read_tiles, read_pack

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "RadioMast"
MEDIA = MOD / "42/media"
LUA = MEDIA / "lua"
COMMON = MOD / "common/media"
SHEET = "radiomast_01"


def check_lua():
    engine = LuaRuntime()
    sources = sorted(LUA.rglob("*.lua"))
    for path in sources:
        src = path.read_text(encoding="utf-8-sig")
        engine.compile(src, name=str(path))
        for name in re.findall(r'require\s*["\x27](RadioMast_\w+)', src):
            assert any(p.stem == name for p in sources), f"Missing {name}"
    tests = sorted((ROOT / "tests").glob("*.lua"))
    assert tests, "No regression tests found"
    for path in tests:
        LuaRuntime().execute(path.read_text(encoding="utf-8-sig"), name=path.name)
    print(f"Lua 5.1: {len(sources)} sources and {len(tests)} test suites")


def translations():
    folder = LUA / "shared/Translate"
    def files(lang):
        return {p.name: json.loads(p.read_text(encoding="utf-8-sig")) for p in (folder / lang).glob("*.json")}
    en = files("EN")
    assert len(en) == 7
    for lang in ["ES", "FR", "DE", "PTBR"]:
        other = files(lang)
        assert en.keys() == other.keys(), lang
        for name, values in en.items():
            assert values.keys() == other[name].keys(), (lang, name)
            for key, value in values.items():
                translated = other[name][key]
                slots = lambda text: Counter(re.findall(r"%[1-9]", text))
                assert translated.strip() and slots(value) == slots(translated), (lang, key)
    keys = set().union(*en.values())
    for name in re.findall(r"translation\s*=\s*(\w+)", (MEDIA / "sandbox-options.txt").read_text()):
        assert "Sandbox_" + name in keys, name
    for path in LUA.rglob("*.lua"):
        src = path.read_text(encoding="utf-8")
        for key in re.findall(r'"((?:IGUI|ContextMenu)_RadioMast_[a-zA-Z0-9_]+)"', src):
            if not key.endswith("_"):
                assert key in keys, (path.name, key)
        for key in re.findall(r'"(Problem_[a-zA-Z0-9_]+)"', src):
            assert "IGUI_RadioMast_" + key in keys, (path.name, key)
        if path.parent.name == "client":
            for key in re.findall(r'\b(?:T|UI\.tr)\("([A-Za-z][A-Za-z0-9_]*)"', src):
                if not key.endswith("_"):
                    assert "IGUI_RadioMast_" + key in keys, (path.name, key)
    print(f"Five languages, {len(keys)} strings each")


def tile_checks():
    ver, pages, rest = read_pack(COMMON / f"texturepacks/{SHEET}.pack")
    assert ver == 1 and len(pages) == 1 and not rest
    ver, sheets, rest = read_tiles(COMMON / f"{SHEET}.tiles")
    assert ver == 1 and len(sheets) == 1 and not rest
    sheet, entries = sheets[0], pages[0]["ents"]
    atlas = Image.open(io.BytesIO(pages[0]["png"])).convert("RGBA")
    depth = Image.open(COMMON / f"depthmaps/DEPTH_{SHEET}.png")
    assert depth.mode == "P" and depth.info["transparency"] == 0
    assert sheet["name"] == SHEET and sheet["cols"] == 8
    assert len(entries) == 123 and sheet["rows"] == 16
    assert atlas.size == depth.size == (1024, 4096)
    mask = atlas.getchannel("A").point(lambda a: 255 if a else 0)
    mask.paste(0, (0, 768, 128, 1024))
    assert ImageChops.difference(mask, depth.convert("RGBA").getchannel("A")).getbbox() is None, "Depth mismatch"
    for i, (name, x, y, w, h, ox, oy, ow, oh) in enumerate(entries):
        assert name == f"{SHEET}_{i}" and (x, y) == (128*(i%8), 256*(i//8)), name
        assert (w, h, ox, oy, ow, oh) == (128, 64 if i == 24 else 256, 0, 192 if i == 24 else 0, 128, 256)
        assert atlas.crop((x, y, x+w, y+h)).getbbox(), name
    geometry = (COMMON / "tileGeometry.txt").read_text()
    cells = {int(y)*8+int(x) for x, y in re.findall(r"xy\s*=\s*(\d+)x(\d+)", geometry)}
    assert cells == set(range(len(entries))) - {24}, "Tile geometry does not cover every non-floor sprite"
    vm = LuaRuntime()
    vm.execute('package.path="RadioMast/42/media/lua/shared/?.lua;"..package.path; require "RadioMast_Styles"')
    rm = vm.globals().RadioMast
    seen = set(range(33))
    for style in ["civilian", "military", "survivor"]:
        for cond in [100, 75, 50, 25, 0]:
            for base in range(1, 23):
                canonical = f"{SHEET}_{base}"
                sprite = rm.pieceSprite(canonical, style, cond)
                index = int(sprite.rsplit("_", 1)[1])
                assert rm.basePiece(sprite) == canonical and entries[index][0] == sprite
                seen.add(index)
                props = dict(sheet["tiles"][index])
                if base in (1, 3, 4, 7):
                    assert "solidtrans" in props and "StopCar" in props and props["PhysicsShape"] == "Tree"
    assert seen == set(range(len(entries))), "Unreachable sprite"
    print(f"{len(entries)} sprites, masks, geometry, variant mappings and footing collisions checked")


def files(folder):
    return {p.relative_to(folder) for p in folder.rglob("*") if p.is_file()}


def equivalent(a, b):
    if a.read_bytes() == b.read_bytes():
        return True
    if a.suffix in (".lua", ".txt", ".json", ".info"):
        return a.read_text(encoding="utf-8") == b.read_text(encoding="utf-8")
    if a.suffix == ".pack":
        x, y = read_pack(a)[1][0], read_pack(b)[1][0]
        ia = Image.open(io.BytesIO(x.pop("png")))
        ib = Image.open(io.BytesIO(y.pop("png")))
        return x == y and ia.size == ib.size and ia.tobytes() == ib.tobytes()
    if a.suffix == ".png":
        x = Image.open(a).convert("RGBA")
        y = Image.open(b).convert("RGBA")
        return x.size == y.size and x.tobytes() == y.tobytes()
    return False


def packaging():
    assert (MOD / "mod.info").read_bytes() == (MOD / "42/mod.info").read_bytes()
    for name in ["models_X/WorldItems/RadioMastKit_Ground.fbx", "textures/WorldItems/RadioMastKit_Ground.png"]:
        assert (MEDIA / name).stat().st_size > 1024, name
    with tempfile.TemporaryDirectory(prefix="radio-build-") as d:
        out = Path(d)
        for folder in ("RadioMast", "tools", "art", "docs", "workshop"):
            shutil.copytree(ROOT / folder, out / folder, ignore=shutil.ignore_patterns("cache", "__pycache__", "*.blend1"))
        for script in ["make_translations", "make_tiles", "make_art", "make_sound", "package"]:
            args = [str(out / "release")] if script == "package" else []
            subprocess.run([sys.executable, f"tools/{script}.py", *args], cwd=out, check=True)
        bundle = out / "release/Contents/mods/RadioMast"
        paths = files(MOD)
        assert paths == files(bundle)
        for p in paths:
            assert equivalent(MOD / p, bundle / p), f"Stale release asset: {p}"
            assert "ZZ_RadioMastQA" not in p.name and p.suffix not in {".py", ".pyc", ".blend"}, p
        assert equivalent(ROOT / "docs/preview.png", out / "release/preview.png")
        assert equivalent(ROOT / "workshop/workshop.txt", out / "release/workshop.txt")
        print(f"Clean rebuild verified all {len(paths)} packaged files")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run checks without Python optimization")
    os.chdir(ROOT)
    check_lua()
    translations()
    tile_checks()
    packaging()
