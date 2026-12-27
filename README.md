# Radio Tower

A **Project Zomboid Build 42** mod. Build a powered radio tower that extends radio range across the whole map, so factions in different corners of a server can talk to each other, and let towers store messages for one another.

![Radio Tower](docs/preview.png)

## Features

- **Buildable radio tower.** A four-storey lattice mast rises from a 4 × 4 concrete pad. Click the front cabinet to use the radio. The beacon flashes on powered towers from 19:00 to 06:00 in game.
- **Map-wide range.** Two-way radios within 15 tiles of a loaded, powered tower get at least 30,000 tiles of transmit range. This covers radios in bags, placed radios and the tower's own radio. The original range returns when the last tower covering that radio goes offline or falls out of range.
- **Tower messages.** Leave messages for other towers from a tower's *Tower Messages* window.
  - Send to one tower, to **every tower of a faction**, or on the **general channel** (all towers).
  - A tower without power or in an unloaded area queues incoming mail until it is loaded and powered again.
  - The cabinet screen turns **red** (with a lamp on top) while unread mail waits. Nearby players hear a chime and get a note when mail arrives.
  - Each tower keeps its newest messages (default 50).
- **General channel on handheld radios.** Near a powered tower, a two-way radio tuned to the network receives general messages as text with a sound cue. Optional storm interference adds static during storms and blizzards. The text stays readable.
- **Power rules like vanilla.** Until the world's power shutoff, towers work anywhere outdoors. After it they need a generator or Live Wire.
- **Upkeep.** The cabinet shows rust below 25% condition. A worn-out tower stops working after 60 in-game days by default. Right-click to repair it with a screwdriver, electronics scrap and electric wire (Electrical level 2). Each repair restores up to 25 percentage points.
- **Zombie noise.** A running tower makes noise (default radius 20), so bases have a reason to defend theirs.
- **Moving a tower keeps its mail.** Pick a tower up and place it again and it keeps its name, messages and condition. The next tower placed by the same player or faction claims it, within three in-game days.
- **Admin window.** Staff get a *Radio Tower Admin* entry: every tower with its owner, faction, power, unread and message counts and condition. Teleport to a tower, delete its mail or remove it.
- **Server options.** Radius, range, power, upkeep, noise, network frequency and mailbox size are all sandbox options.
- **Findable as loot.** A ready-made Radio Tower Kit turns up, rarely, in ham radio shops, army electronics storage, radio factories, control rooms, electronics crates and engineers' or electricians' tool shelves. A sandbox multiplier makes it rarer, more common or never found (craft only).
- **Translated** into English, Spanish, French, German and Brazilian Portuguese.
- **Live Wire support.** The tower is registered as a Live Wire consumer (250 W) and can be wired to an inverter like Live Wire's own devices.
- **Moveable.** Pick the tower up, place it again or scrap it with the normal furniture tools.

## Using it

1. Craft a **Radio Tower Kit** (Electrical category, Electricity 4). It needs 8 metal pipes, 4 sheet metal, 10 scrap metal, 6 electric wire, 2 electronics scrap, a radio receiver and a radio transmitter. A screwdriver and a wrench are used but not consumed.
2. Right-click the kit, choose **Build Radio Tower** and name the tower. Move the preview to a clear outdoor 4 × 4 site within four tiles. Red squares are blocked. Leave room overhead for the mast.
3. Power it, then right-click the tower for **Tower Messages** or the radio's **Device Options**.
4. Right-click a compatible handheld two-way radio and choose **Tune to tower**. It needs power and must support the network frequency (127.5 MHz by default).

### Privacy

- Only the faction that built a tower (or its builder if they had no faction) and admins can read, rename or delete its messages. Anyone standing at any powered tower can send to it.
- Towers are known to other players by **name only**. Locations are never sent to clients (only staff see them, in the admin window), and each tower has a random internal id.
- The **general channel is public** by design: anyone near a powered tower with a tuned radio hears it. Direct and faction messages are never broadcast.

## Requirements

- Project Zomboid **Build 42**.
- Live Wire is **optional**. If you use it, load it before this mod (the mod declares `loadModAfter`).

## Configuration

All options are in **Sandbox > Radio Tower** (and are server settings in multiplayer):

| Option | Default | Meaning |
|---|---|---|
| Boost radius | `15` | Tiles around a powered tower in which radios are boosted |
| Boosted range | `30000` | Transmit range given to boosted radios |
| Towers need power | on | Turn off to make towers work without power |
| Power draw (W) | `250` | Draw reported to Live Wire |
| Days until worn out | `60` | In-game days a running tower lasts before it needs repairs (0 = never) |
| Noise radius | `20` | How far zombies hear a running tower (0 = silent) |
| Network frequency | `127500` | Radios tuned here hear general-channel messages |
| Storm interference | off | Adds static to general-channel reception in storms, tropical storms and blizzards |
| Messages per tower | `50` | Mailbox size |
| Kit loot multiplier | `1.0` | How often the kit spawns as world loot (0 = never, only crafted). Only affects containers not yet looted |

Craft costs are in `RadioMast/42/media/scripts/radiomast_recipes.txt`.

## Status and known limits

- Dedicated-server multiplayer still needs testing. The server controls tower placement, power, range and stored messages.
- General messages appear as chat-bubble text. The radio plays a sound cue without reading messages aloud.
- The 4 × 4 structure has one orientation.
- A tower that vanishes is remembered for three in-game days. If nobody places a matching tower in that time, its mail is lost.
- The cabinet and four footings block movement. The rest of the pad is walkable.
- The kit appears as a 3D case when dropped. The built tower uses Blender renders with per-tile depth maps.

## Development

To test locally, copy the repository's `RadioMast` folder into `Zomboid/mods`. Use one copy of the mod ID at a time. If the Workshop version is also installed, check which copy loads and restart the game after changing the texture pack.

Run the regression tests from the repository root with Lua 5.1 or newer. They simulate the game APIs to check placement, radio coverage, cabinet power and beacon timing.

```sh
lua tests/placement.lua
lua tests/coverage.lua
lua tests/beacon.lua
```

The playable files are included. To rebuild from the supplied artwork, install Python 3 and Pillow and run these commands from the repository root. See [the artwork guide](art/README.md) for Blender edits, depth maps and exporting the dropped kit.

```
python tools/make_tiles.py   # pack, tile definitions, geometry, Lua layout and structure preview
python tools/make_art.py     # poster.png, docs/preview.png and inventory icon
python tools/make_translations.py  # Translate/<LANG>/*.json (EN, ES, FR, DE, PTBR)
python tools/make_sound.py   # the mail chime, media/sound/RadioMastAlert.wav
python tools/package.py ../RadioTower-upload
```

Choose a new directory for the last command. The packager deletes and recreates its destination. It prepares files locally for the Workshop uploader.

```
RadioMast/            the mod (copy to Zomboid/mods to test)
  42/media/lua/       client (menu, windows), server (placing, power, range, mail), shared (config, layout, translations)
  42/media/scripts/   items, craft recipe, sound
  42/media/sandbox-options.txt   server options
  common/media/       generated texture pack and tile definition
art/                  Blender scenes, artwork and the source atlas
tools/                generators (art, tiles, translations, sound) and packaging
workshop/             Workshop listing (workshop.txt)
docs/                 preview images
```

## Credits

Built to work with Live Wire by *batman*. The tower design is inspired by the vanilla Knox County radio tower.
