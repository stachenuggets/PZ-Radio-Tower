# Radio Tower artwork

Open **RadioMast.blend** in Blender 5.3. Press F12 for the civilian tower portrait. The tower scene has 52 editable meshes, 39,724 source triangles before modifiers and five shared materials. It uses vertex colours and procedural weathering, with no external textures. The built tower in the game uses the rendered sprites. Only the dropped case uses a runtime mesh.

![Radio tower hardware and progressive structural wear, assembled from the packed sprites](../docs/tower_styles.png)

## Field variants

All three configurations share one four-storey structure, a 4 × 4 pad, a climbing cage, a grated service platform and a cabinet with analogue meters. The arrestor, exposed feed lines, grounding rods, serial plate, toe guards and oxidized bolts are modeled in Blender. The painted steel, galvanized steel and concrete materials use vertical rain streaks in world space.

| Type | Finish | Additional east-side equipment |
|---|---|---|
| Civilian | Red and ivory | Standard open truss |
| Military | Olive and khaki | Armoured field radio, paired panel aerials and reinforced deck |
| Survivor | Teal and ochre | Plank sign, salvaged television aerial and corrugated deck patch |

The upper beacon assembly stays identical so every variant shares the same flash timing and red warning colour. At 75% condition, isolated rust appears. The dish cracks at 50%, braces start to break at 25% and a section of the dish is lost at 0%. These changes are reversible when repaired. Each stage preserves all four footing collisions.

![Cabinet gauges, RF junction box and grounded footings rendered in Blender](../docs/field_cabinet.png)

## Editing the model

- Collections 01 to 06 hold the pad, structure, climbing equipment, dishes and antennae. Collection 07 holds the cabinet.
- Collections 08 and 09 show the normal and unread states. Enable exactly one in both viewport and render. The export script handles the switch automatically.
- Collection 10 holds the lights and three orthographic cameras. Camera 01 projects the game tiles, camera 02 frames the control cabinet and camera 03 frames the portrait. Preserve the numbered collection and camera prefixes.
- Collections 11 and 12 contain optional military and survivor hardware. Enable only one at a time to inspect the attachments. The exporter renders them separately. The structural palette and progressive damage are baked at packing time in `tools/make_styles.py`.
- The ground plane is Z = 0. One Blender unit spans one game square. The camera looks from +X and −Y at 30° above the horizon. Each floor spans 192 vertical pixels, or about 2.449 Blender units.
- Keep the cabinet inside the front square. Moving the lamp, screen or beacon requires updating the masks in `tools/slice_blender.py` and `tools/make_states.py`. If the cabinet shape changes, adjust the boxes in `tools/depth_radiomast.py` too.

## Build from the supplied atlas

Run from the repository root with Python 3, Pillow and NumPy. A fresh checkout includes the source atlas, fitting layers and matching depth sheet. No Blender cache is required.

```sh
python tools/make_tiles.py
python tools/make_art.py
python tools/preview_styles.py
```

The tile builder combines the 25 frames in `art/radiomast_01.png` (1024 × 1024) with the six accessories in `art/fittings.png` (384 × 512). It generates a single 1024 × 4096 RGBA page with 123 sprites and a matching indexed depth sheet. Without a local position cache, the builder checks that the supplied sheet matches the visible pixels. The art builder generates both mod posters, the Workshop thumbnail and the inventory icon. The optional preview command reads the final pack to produce the illustrated field guide above.

| Slot | In-game use |
|---|---|
| 0, 23 | Normal and unread cabinet |
| 1–22 | Structure, including the four solid footings at 1, 3, 4 and 7 |
| 24 | A 128 × 64 walkable floor diamond repeated over 16 squares |
| 25, 26 | Unpowered and broken cabinet |
| 27, 28 | Worn cabinet, normal and unread |
| 29–32 | Lit beacon frames for slots 22, 19, 20 and 21 respectively |
| 33–56 | Four civilian damage stages |
| 57–86 | Military hardware, then four damage stages |
| 87–116 | Survivor hardware, then four damage stages |
| 117–122 | Military and survivor maintenance decks |

Each lower group uses slots 3, 4, 7, 12, 13 and 14 as the original structure. The upper groups reuse slots 16, 17 and 18. Keep the order in `tools/make_styles.py` synchronized with `RadioMast_Styles.lua`. The offline checks verify that every sprite maps to its original piece and all alternate feet stay solid.

Keep the original slot numbers for existing saves. The `--legacy` option produces an old comparison pack without the extra states. Run it only in a separate working copy.

## Re-render after a Blender edit

Use Blender 5.3 and install Pillow and NumPy for the Python interpreter used outside Blender. Substitute your Blender executable path if needed.

```sh
blender -b art/RadioMast.blend --python-exit-code 1 -P tools/render_blender.py
python tools/slice_blender.py
python tools/make_tiles.py
python tools/make_art.py
python tools/preview_styles.py
```

Blender writes temporary passes and ray intersections to `art/cache`. The slicer writes the base atlas, optional fittings, portrait and two verification composites. With the three matching ray passes (`pos.npy`, `pos_11.npy`, `pos_12.npy`), the tile builder regenerates `RadioMast/common/media/depthmaps/DEPTH_radiomast_01.png`. Keep that file with the matching pack. After switching branches, clear any stale local render cache or re-render before building. Placement limits on the three east-facing attachments are checked by `save_fittings()` in the slicer.

## Inventory and dropped kit

`art/RadioTowerKit.blend` contains the separate case. For the inventory icon, render the scene at 32 × 32 with box filtering, disable file path metadata and save as `art/Item_RadioMastKit.png` in RGBA. Run `python tools/make_art.py` to copy it into the mod.

To update the dropped item, preserve the part names used by the exporter and run the following command from the repository root.

```sh
blender -b art/RadioTowerKit.blend --python-exit-code 1 -P tools/export_kit.py
```

The exporter bakes six views into `RadioMast/42/media/textures/WorldItems/RadioMastKit_Ground.png` (512 × 512) and writes `RadioMast/42/media/models_X/WorldItems/RadioMastKit_Ground.fbx` (676 triangles in the supplied case).

## Checking the result

Inspect `docs/structure_preview.png` and, after rendering, `art/cache/reference_normal.png` and `reference_alert.png`. Check cabinet alignment and lattice seams. Compare the three silhouettes in `docs/tower_styles.png`. Run `python tools/check.py` with the dependencies in `tools/requirements.txt` to check masks, index mappings, collision flags and a cache-free rebuild. This is an offline inspection of the packaged sprites.
