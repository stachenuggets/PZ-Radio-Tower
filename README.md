# Radio Tower

A **Project Zomboid Build 42** mod. Build a powered radio tower that extends radio range across the whole map, so factions in different corners of a server can talk to each other, and let towers store messages for one another.

![Radio Tower](docs/preview.png)

## Features

- **Buildable radio tower.** A 4x4 concrete pad, a four-storey lattice mast (about 12 m) with an antenna platform and beacon, and an equipment cabinet in front. The cabinet is a real radio object, so you click it for the normal radio window.
- **Map-wide range.** Radios within 15 tiles of a *powered* tower get a 30000-tile transmit range. That covers radios in a player's inventory (including bags) and placed radios, including the tower's own.
- **Tower messages.** Leave messages for other towers from a tower's *Tower Messages* window.
  - Send to one tower, to **every tower of a faction**, or on the **general channel** (all towers).
  - A tower with no power queues incoming mail and delivers it when power returns.
  - The cabinet screen turns **red** (with a lamp on top) while unread mail waits. Nearby players hear a chime and get a note when mail arrives.
  - Each tower keeps its newest messages (default 50).
- **General channel on handheld radios.** General-channel messages are also heard, as a line of radio chatter, by players near a powered tower who carry a turned-on two-way radio tuned to the network frequency (default 127500).
- **Power rules like vanilla.** Until the world's power shutoff, towers work anywhere outdoors. After it they need a generator or Live Wire.
- **Upkeep.** A running tower wears down (default: 60 in-game days). Repair it from its right-click menu with a screwdriver, electronics scrap and electric wire (Electrical level 2). A worn-out tower stops working.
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
2. Right-click the kit and choose **Build Radio Tower**. You need a clear, outdoor, 4x4 area. You build from the *front corner* of the pad and it extends away from you. You are asked to **name the tower**.
3. Power it, then right-click any part of it for **Mast Messages** or the radio's **Device Options**.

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
| Messages per tower | `50` | Mailbox size |
| Kit loot multiplier | `1.0` | How often the kit spawns as world loot (0 = never, only crafted). Only affects containers not yet looted |

Craft costs are in `RadioMast/42/media/scripts/radiomast_recipes.txt`.

## Status and known limits

- Tested in **singleplayer**. The newest features (upkeep, moving a tower, faction and general channels, the admin window, the chime and radio chatter, translations, sandbox options) have **not been run in game yet**. Multiplayer is what it is designed for (server-authoritative, messages stay on the server) but it has **not been tested on a dedicated server**.
- General-channel messages appear as chat-bubble text for players with a tuned radio. They are not real radio audio: the game's transmission call can't be used safely from Lua.
- One orientation only; a 4x4 structure cannot be rotated.
- A tower that vanishes is remembered for three in-game days. If nobody places a matching tower in that time, its mail is lost.
- Only the cabinet blocks movement; the pad, footings and lattice can be walked through.

## Development

The tower's art, texture pack and tile definition are **generated**: the structure is modelled in 3D, cut into one 128x256 sprite per square and storey, and written as a `.pack`, a `.tiles` file and a Lua layout.

```
python tools/make_tiles.py   # sprites, RadioMast/common/media/*, shared/RadioMast_Layout.lua, docs/structure_preview.png
python tools/make_art.py     # poster.png and docs/preview.png
python tools/make_translations.py  # Translate/<LANG>/*.json (EN, ES, FR, DE, PTBR)
python tools/make_sound.py   # the mail chime, media/sound/RadioMastAlert.wav
python tools/package.py      # builds the Workshop upload folder
```

Needs Python 3 and Pillow. `tools/pzfmt.py` reads and writes the `.pack` and `.tiles` formats (checked byte for byte against Live Wire's files).

```
RadioMast/            the mod (copy to Zomboid/mods to test)
  42/media/lua/       client (menu, windows), server (placing, power, range, mail), shared (config, layout, translations)
  42/media/scripts/   items, craft recipe, sound
  42/media/sandbox-options.txt   server options
  common/media/       generated texture pack and tile definition
tools/                generators (art, tiles, translations, sound) and packaging
workshop/             Workshop listing (workshop.txt)
docs/                 preview images
```

## Credits

Built to work with Live Wire by *batman*. The tower design is inspired by the vanilla Knox County radio tower.
