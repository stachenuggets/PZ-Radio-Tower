"""Build the Steam Workshop upload folder.

    python tools/package.py [destination]

Default destination: ~/Zomboid/Workshop/RadioTower, laid out as the in-game uploader expects:
    workshop.txt, preview.png, Contents/mods/RadioMast/...
"""
import os, shutil, sys

root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
dest = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.expanduser("~"), "Zomboid", "Workshop", "RadioTower")
mod_dest = os.path.join(dest, "Contents", "mods", "RadioMast")

if os.path.isdir(dest):
    shutil.rmtree(dest)
shutil.copytree(os.path.join(root, "RadioMast"), mod_dest)
shutil.copy(os.path.join(root, "workshop", "workshop.txt"), os.path.join(dest, "workshop.txt"))
shutil.copy(os.path.join(root, "docs", "preview.png"), os.path.join(dest, "preview.png"))

n = sum(len(f) for _, _, f in os.walk(mod_dest))
print("packaged %d files -> %s" % (n, dest))
