# Radio Tower

A **Project Zomboid Build 42** mod. Build a powered radio tower that extends radio range across the whole map, so factions in different corners of a server can talk to each other, and let towers store messages for one another.

![Radio Tower](docs/preview.png)

## Features

- **Buildable radio tower.** A 4x4 raised concrete pad, a four-storey lattice mast (about 12 m) with an antenna platform and beacon, and an equipment cabinet in front. The cabinet is a real radio object, so you click it for the normal radio window.
- **Map-wide range.** Radios within 15 tiles of a *powered* tower get a 30000-tile transmit range. That covers radios in a player's inventory (including bags) and placed radios, including the tower's own.
- **Tower messages.** Leave messages for other towers from a tower's *Mast Messages* window.
  - A tower with no power queues incoming mail and delivers it when power returns.
  - The cabinet screen turns **red** (with a lamp on top) while unread mail waits, and nearby players get a notification when mail arrives.
  - Each tower keeps its newest 50 messages.
- **Power rules like vanilla.** Until the world's power shutoff, towers work anywhere outdoors. After it they need a generator or Live Wire.
- **Live Wire support.** The tower is registered as a Live Wire consumer (250 W) and can be wired to an inverter like Live Wire's own devices.
- **Moveable.** Pick the tower up, place it again or scrap it with the normal furniture tools.

## Using it

1. Craft a **Radio Mast Kit** (Electrical category, Electricity 4). It needs 8 metal pipes, 4 sheet metal, 10 scrap metal, 6 electric wire, 2 electronics scrap, a radio receiver and a radio transmitter. A screwdriver and a wrench are used but not consumed.
2. Right-click the kit and choose **Build Radio Tower**. You need a clear, outdoor, 4x4 area. You build from the *front corner* of the pad and it extends away from you. You are asked to **name the tower**.
3. Power it, then right-click any part of it for **Mast Messages** or the radio's **Device Options**.

### Privacy

- Only the faction that built a tower (or its builder if they had no faction) and admins can read, rename or delete its messages. Anyone standing at any powered tower can send to it.
- Towers are known to other players by **name only**. Locations are never sent to clients, and each tower has a random internal id.

## Requirements

- Project Zomboid **Build 42**.
- Live Wire is **optional**. If you use it, load it before this mod (the mod declares `loadModAfter`).

## Configuration

Edit `RadioMast/42/media/lua/shared/RadioMast_Config.lua`:

| Setting | Default | Meaning |
|---|---|---|
| `RADIUS` | `15` | Tiles around a powered tower in which radios are boosted |
| `BOOST_RANGE` | `30000` | Transmit range given to boosted radios |
| `REQUIRE_POWER` | `true` | Set `false` to make towers work without power |
| `WATTS` | `250` | Draw reported to Live Wire |

Craft costs are in `RadioMast/42/media/scripts/radiomast_recipes.txt`.

## Status and known limits

- Tested in **singleplayer**. Multiplayer is what it is designed for (server-authoritative, messages stay on the server) but it has **not yet been tested on a dedicated server**.
- One orientation only; a 4x4 structure cannot be rotated.
- Picking a tower up and placing it elsewhere gives an empty mailbox and the name "Unnamed mast" (rename it from the inbox).
- Only the four leg footings and the cabinet block movement; the slab and lattice can be walked through.
- No alert sound yet.

## Development

The tower's art, texture pack and tile definition are **generated**: the structure is modelled in 3D, cut into one 128x256 sprite per square and storey, and written as a `.pack`, a `.tiles` file and a Lua layout.

```
python tools/make_tiles.py   # sprites, RadioMast/common/media/*, shared/RadioMast_Layout.lua, docs/structure_preview.png
python tools/make_art.py     # poster.png and docs/preview.png
python tools/package.py      # builds the Workshop upload folder
```

Needs Python 3 and Pillow. `tools/pzfmt.py` reads and writes the `.pack` and `.tiles` formats (checked byte for byte against Live Wire's files).

```
RadioMast/            the mod (copy to Zomboid/mods to test)
  42/media/lua/       client (menu, windows), server (placing, power, range, mail), shared (config, layout)
  42/media/scripts/   items and craft recipe
  common/media/       generated texture pack and tile definition
tools/                generators and packaging
workshop/             Workshop listing (workshop.txt)
docs/                 preview images
```

## Credits

Built to work with Live Wire by *batman*. The tower design is inspired by the vanilla Knox County radio tower.
