# Radio Tower artwork

Open **RadioMast.blend** in Blender 5.3. The scene uses Cycles, five shared materials, vertex colours and procedural weathering. It has no linked external textures. Press F12 for the framed portrait.

## Editing the model

- Collections 01 to 06 hold the pad, structure, climbing equipment, dishes and antennae. Collection 07 holds the cabinet.
- Collections 08 and 09 show the normal and unread states. Enable exactly one in both viewport and render. The export script handles the switch automatically.
- Collection 10 holds the lights and three orthographic cameras. Camera 01 projects the game tiles, camera 02 frames the control cabinet and camera 03 frames the portrait. Preserve the numbered collection and camera prefixes.
- The ground plane is Z = 0. One Blender unit spans one game square. The camera looks from +X and −Y at 30° above the horizon. Each floor spans 192 vertical pixels, or about 2.449 Blender units.
- Keep the cabinet inside the front square. Moving the lamp, screen or beacon requires updating the masks in `tools/slice_blender.py` and `tools/make_states.py`. If the cabinet shape changes, adjust the boxes in `tools/depth_radiomast.py` too.

## Build from the supplied atlas

Run from the repository root with Python 3 and Pillow. A fresh checkout includes the source atlas and matching depth sheet. No Blender cache is required.

```sh
python tools/make_tiles.py
python tools/make_art.py
```

The first command expands the 25 sprites in `art/radiomast_01.png` (1024 × 1024) into 33 sprites in `RadioMast/common/media/texturepacks/radiomast_01.pack` (1024 × 2048). The 1024 × 1280 indexed depth sheet covers the five occupied rows. With no position cache the builder checks that the sheet matches the visible pixels. The second command builds both mod posters, the Workshop thumbnail and the inventory icon.

| Slot | In-game use |
|---|---|
| 0, 23 | Normal and unread cabinet |
| 1–22 | Structure, including the four solid footings at 1, 3, 4 and 7 |
| 24 | A 128 × 64 walkable floor diamond repeated over 16 squares |
| 25, 26 | Unpowered and broken cabinet |
| 27, 28 | Worn cabinet, normal and unread |
| 29–32 | Lit beacon frames for slots 22, 19, 20 and 21 respectively |

Keep the original slot numbers for existing saves. The `--legacy` option produces an old comparison pack without the extra states. Run it only in a separate working copy.

## Re-render after a Blender edit

Use Blender 5.3 and install Pillow and NumPy for the Python interpreter used outside Blender. Substitute your Blender executable path if needed.

```sh
blender -b art/RadioMast.blend --python-exit-code 1 -P tools/render_blender.py
python tools/slice_blender.py
python tools/make_tiles.py
python tools/make_art.py
```

Blender writes temporary passes and ray intersections to `art/cache`. The slicer writes the source atlas, portrait and two verification composites. With `art/cache/pos.npy` present, the tile builder regenerates `RadioMast/common/media/depthmaps/DEPTH_radiomast_01.png`. Keep that file with the matching pack. After switching branches, clear any stale local cache or re-render before building.

## Inventory and dropped kit

`art/RadioTowerKit.blend` contains the separate case. For the inventory icon, render the scene at 32 × 32 with box filtering, disable file path metadata and save as `art/Item_RadioMastKit.png` in RGBA. Run `python tools/make_art.py` to copy it into the mod.

To update the dropped item, preserve the part names used by the exporter and run the following command from the repository root.

```sh
blender -b art/RadioTowerKit.blend --python-exit-code 1 -P tools/export_kit.py
```

The exporter bakes six views into `RadioMast/42/media/textures/WorldItems/RadioMastKit_Ground.png` (512 × 512) and writes `RadioMast/42/media/models_X/WorldItems/RadioMastKit_Ground.fbx` (676 triangles in the supplied case).

## Checking the result

Inspect `docs/structure_preview.png` and, after rendering, `art/cache/reference_normal.png` and `reference_alert.png`. Check cabinet alignment and lattice seams. In game, try dropping the kit, placing a tower, walking around the four feet, changing floors, reading mail, cutting power and watching the beacon at night. Use one copy of the RadioMast mod ID at a time.
