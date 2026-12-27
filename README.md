# Radio Tower · Build 42

Build a four-storey relay in Project Zomboid. Use the cabinet to leave mail at another station, send an SOS, or organize a faction radio net. Mail waits for the receiving station to come back online.

**Expansion branch.** This build has offline tests and Blender previews. It still needs a live Build 42 session and dedicated-server testing. Back up your save before trying the expansion. Use a single copy of the `RadioMast` mod ID and the same files on the server and clients.

![Three finishes and the five wear stages, assembled from the sprite pack](docs/tower_styles.png)

## Setting up a station

1. Copy the `RadioMast` directory to `Zomboid/mods` and enable Radio Tower. Live Wire is optional. Load it first if you use it.
2. Find a kit in electronics, military or ham radio loot, or craft one under Electrical at level 4. Gather 8 metal pipes, 4 sheets of metal, 10 scrap metal, 6 electric wires, 2 electronics scrap, a radio receiver and a radio transmitter. Keep a screwdriver and wrench handy.
3. Right-click the kit, select **Build Radio Tower**, pick a style and name your station. The cursor needs a clear 4 × 4 outdoor pad within four tiles and three levels of clearance over the central footings. The server rechecks the site before consuming the kit.
4. Right-click the cabinet or mast to open **Tower Messages**. **Tower diagnostics** works even with a dead transmitter or no power. Staff can open **Radio Tower Admin**.
5. Right-click a compatible two-way radio to tune to the public network. For the private faction relay, use **Channel and access** on a faction station. The tune button looks for a compatible powered radio, including inside bags.

All three designs use the same footprint and facing. The civilian tower carries red and white aviation bands. The military design adds olive panels and a field radio. The survivor design uses salvaged parts and a television aerial. A manager can switch appearance later. The four feet and cabinet block movement. A dropped kit appears as a 3D case.

## Using the terminal

![Offline preview of the terminal controls with sample messages](docs/terminal.png)

Every station gets a stable callsign such as **KNOX-03**. The ordinary directory shows callsign, name, faction and availability. Only staff get a directory with map coordinates.

| Destination | Who gets it |
|---|---|
| Direct | One other station's mailbox |
| Faction | Other stations belonging to the selected faction |
| Private faction radio | Your faction's other stations and authorized members in coverage on the faction frequency |
| General | All other stations and two-way radios tuned to the public channel in coverage |
| Emergency SOS | Public destinations with priority in the inbox and an independent cooldown |

Private delivery applies to the mod's text relay. Vanilla voice and other radio traffic retain their own behavior. Factions may share a frequency because the server checks faction membership on delivery. Make sure the frequency is in range for your equipment.

- Search by sender, callsign, tower, channel, day or phrase. Use the folder and channel selectors for sent, scheduled, pinned and unread traffic.
- Opening a message acknowledges it at the cabinet. Other players keep individual unread markers. Pinned messages survive normal mailbox rotation. One slot stays available for new traffic.
- Favorite destinations appear first. Drafts are stored per character, originating station and destination when you close the composer or change recipients.
- Sent history tracks delivered, queued and failed copies. An offline or unloaded station receives queued mail when it loads with power. Evicted queued copies count as failed while the corresponding history entry exists.
- Managers can schedule recurring non-emergency messages at intervals from one hour to a week. A missed schedule runs once on recovery. Removing the creator's authority stops recurring transmissions.
- Repeating the same text to the same destination within 15 real seconds is blocked. General and emergency messages each have their own cooldown.

## Coverage, power and maintenance

A loaded, powered station boosts placed and carried two-way radios, including those in nested bags. The strongest signal from the nearby stations wins. Distance, component wear and optional storms affect signal quality. Weak signals add static while text remains readable. Range returns to normal when the last covering tower goes offline or the radio leaves coverage.

![Cabinet gauges, grounding conduit and electrical connections](docs/field_cabinet.png)

Power comes from the mains until shutoff, then from local electricity, optional Live Wire or an installed backup battery. The beacon flashes from 19:00 to 06:00. Live Wire uses the configured load and adds charging draw while the pack refills. The tower simulates battery charge independently of vanilla generator fuel use.

**Tower diagnostics** shows the active power source, load, reserve time, component health and required parts. The weakest of the antenna, transmitter and cabinet determines overall condition. Damage appears at 75%, 50%, 25% and zero. A failed main component stops the relay. Battery condition limits usable capacity.

Technicians need Electrical 2, a working screwdriver, one electric wire and one to three electronics scrap per repair. Electrical skill increases the repair amount and level 6 reduces scrap consumption. Quick repair selects the weakest installed component. The service screen also lets you target one component.

| Manager upgrade | Electrical | Materials | Effect |
|---|---:|---|---|
| Backup battery | 2 | Standard car battery and 2 electric wires | Keeps the donor's charge percentage. A full 1,200 Wh pack provides about 4.8 hours at 250 W before wear. |
| Signal amplifier | 4 | Radio transmitter and 3 electronics scrap | 50% wider radius, 20% more transmit power |
| Reinforced frame | 2 | 2 sheets of metal and 3 scrap metal | 35% less wear |
| Power regulator | 3 | 3 electronics scrap and 2 electric wires | 30% less operating power |

## Permissions and saved worlds

A member of the owning faction normally starts as an operator. The builder and faction leader can assign roles. Owners of personal towers can grant access by username. A faction grant requires current membership. Staff can administer towers, but private faction traffic remains restricted to that faction.

| Role | Permissions |
|---|---|
| Blocked | No mailbox, transmissions or repairs |
| Reader | Read incoming and sent mail |
| Operator | Reader plus sending |
| Technician | Operator plus pinning, deleting, renaming and repairing |
| Manager | Technician plus schedules, upgrades, style and faction frequency |
| Default | Remove the override and use normal access rules |

Staff can inspect station summaries, teleport, wipe mail and remove towers. Bulk removal lists only blank or exactly unnamed stations. Preview and confirm within 60 seconds. If the targets change, preview again. The last 100 administrative actions are retained without message bodies.

Existing station IDs, ownership, original floors and mail stay in place during the schema upgrade. Legacy read messages stay read. Old towers start in civilian trim with their existing condition and no free upgrades. A moved cabinet keeps its registration for three in-game days. A new kit built on its former square gets its own mailbox.

## Sandbox settings

| Setting | Default |
|---|---|
| Boost radius / range | 15 tiles / 30,000 tiles |
| Require power | On |
| Standby / transmission | 250 W / 400 W |
| Battery capacity / charging | 1,200 Wh / 150 W |
| Wear / noise | 60 days at idle / 20 tiles. Set either to 0 to disable it. |
| Public / default faction frequency | 127500 / 128500 kHz |
| Storm interference | Off |
| Normal / SOS cooldown | 3 / 120 real seconds |
| Guest sending | On for ordinary public access |
| Schedules per station | 4, or 0 to disable |
| Messages per folder | 50 |
| Kit loot multiplier | 1.0, or 0 for crafting only |

English, Spanish, French, German and Brazilian Portuguese strings are included.

## Offline development

Install Python 3.12 and run these commands from the repository root.

```sh
python -m pip install -r tools/requirements.txt
python tools/check.py
```

The GitHub workflow runs the same checks on pushes and pull requests. It compiles the Lua, runs the mocked controllers and 500-station simulation, compares translation keys and placeholders, verifies sprite mappings and depth masks, then rebuilds and compares the package in a temporary folder. The simulation measures Lua logic with synthetic world objects. It cannot measure live network latency or rendering performance.

See the [Blender guide](art/README.md) to change the tower, hardware layers or kit. Regenerate translated files with `python tools/make_translations.py`. For a local Workshop staging folder, run `python tools/package.py ../RadioTower-upload` with a fresh destination. The packager deletes and recreates the destination directory. This creates the upload files locally. Publication is separate.

## Credits

Built to work with Live Wire by *batman*. The radio tower design draws on the vanilla Knox County radio tower.
