# Build Mode+

A top-down map and build mode for Data Center Tycoon. Hit M and you get a bird's-eye view of your whole hall where you can click machines to upgrade/move/sell them, build stuff, copy and paste setups, and bulldoze things without running back and forth across the room.

Unofficial fan mod, not made by or affiliated with the devs.

https://github.com/user-attachments/assets/afda8fdb-47a6-4cf9-aa1a-3b0bfd1228ac

**[Download](../../releases/latest)** · **[Report a bug](https://github.com/rzrMC/BuildModePlus/issues/new?template=bug_report.yml)** · **[Suggest something](https://github.com/rzrMC/BuildModePlus/issues/new?template=feature_request.yml)** · [Changelog](CHANGELOG.md) · [My other mods](https://github.com/topics/rzrmc-dct-mods)

## What's in it

**Map (M)**
- Free camera over your hall. Pan with WASD or by dragging, zoom with the wheel, Q/E to turn, T to tilt
- Click a machine to get its action wheel (upgrade, move, rotate, duplicate, rename, sell, zoom in)
- Power / cooling / profit / coolant overlays so you can spot the problem machines. The coolant one shows your liquid cooling: CDUs, cryo plants, manifolds, the racks they feed, and lines between them
- Search for a machine by name, or jump straight to the next problem. It knows the late-game stuff too: clogged air filters, fouled coolant loops, low coolant, salt / filters / RO membranes running out, tripped breakers, blades and drives waiting for a swap
- Rename racks and machines right from the map (Shift for capitals, empty name puts the game's name back)
- Machine count and your money always on screen

**Build (B)**
- The whole build catalog, split up by category, with search and favourites. Stuff other mods add shows up too
- Live preview while placing: green if it fits, red if it doesn't, and the price next to it
- Snap guides to line things up with what's already there
- Select (V): drag a box around a group to copy it
- Paste (Ctrl+V): drop copies with a 3D preview, R to turn them
- Bulldozer (X): click twice to demolish and you get the normal sell price back. Shift+click skips the confirm, or drag a box to clear an area
- Undo / redo for all of it

**Settings**
- Rebind M and B (click the key, press a new one). It'll warn you if the game or another mod you have uses that key
- Starting camera, money box, hide the game HUD on the map, snap guides, paste preview, bulldozer confirm, pan/zoom speed, crash recorder

## Install

You need **UE4SS 4.0.0 (experimental) or newer**: https://github.com/UE4SS-RE/RE-UE4SS/releases

Pick one:

- **By hand:** drop the `BuildModePlus` folder from the zip into `AITycoon\Binaries\Win64\ue4ss\Mods\` so you end up with `ue4ss\Mods\BuildModePlus\Scripts\main.lua`. (In Steam: right-click the game > Manage > Browse local files to find it.)
- **With the DCT ModKit / ModRack:** the same folder also works in the game's `DCTMods` folder (`DCTMods\BuildModePlus\mod.json`). If you have it in both places, the `DCTMods` one runs and the other one stays quiet.

Then launch, load a save, press M. Last tested on game version 1.0.2b.

## Works with other mods

Build Mode+ tries to stay out of the way of everything else:

- Buildables other mods add (through the DCT ModKit) show up in the build menu, with their own pictures when the ModKit runs us
- Other mods' placement rules still apply, since everything gets placed through the game's own build system
- While the map is open the mouse cursor is showing, which is what other mods check before reacting to their keys. And it works the other way round too: the map won't pop open while you're typing in a chat box or another mod's window
- Keys are read on the game thread, not through UE4SS key binds, which have crashed games when lots of mods hook things at once
- Settings warns you when a key you pick is used by another mod you have installed (the popular ones, anyway)
- If you installed it with the ModRack launcher, the main settings show up there too. Change them in the launcher or in the map's Settings tab, either way works, and they stay in step

Tested in game next to: DCT ModKit 0.8.8, Floor Tiles, Second Floor, Area Extension, Better Transformers, Build Limit, MultiMove, DCT Chat and Ceiling Shelf.

**Floor Tiles:** works as-is with EvilGnome93's [DCT Floor Tiles](https://github.com/EvilGnome93/DCT-FloorTiles). The tiles show on the map, and you can build on them from the map like on any floor. Pressing T in the map only tilts the view and won't lift a tile. If one of your Build Mode+ keys is the same as Floor Tiles' tile key, Settings tells you.

**Second Floor:** if you run TheBeepBoop's [DCT Second Floor](https://github.com/TheBeepBoop/DCT-Second-Floor), a Ground / Upper switch shows up on the map (Page Up / Page Down work too). That mod is **not** included here, grab it from its own page.

## Controls

| Key | |
|---|---|
| M | Map |
| B | Build |
| Left click / right click | Pick or place / cancel |
| Wheel, R, F | Zoom (toward the cursor) |
| WASD / arrows | Pan |
| Q / E | Turn the camera, or the item you're placing |
| R | Turn the item you're placing, moving or pasting |
| T | Tilt |
| Space | Back to your character |
| Tab | Next rack |
| V / X | Select / Bulldozer |
| Ctrl+C / Ctrl+V | Copy what's under the cursor / paste |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Page Up / Page Down | Upper / ground floor (Second Floor mod) |
| Esc | Cancel or close |
| Ctrl+Shift+F5 | Save a bug report (`out\report.txt`), in the game or on the map |

Hover any button on the bar and it tells you what it does.

## Is it safe / is it a cheat?

It's two Lua scripts (`BuildModePlus/Scripts/main.lua`, and `rzrlog.lua` for the logs). No DLLs, no exe, no internet, no shell commands. It only writes files in its own folder. Outside of that it only reads a few files of other mods: Second Floor's floor file, the ModKit's `load_order.txt` plus other mods' `mod.json` / `config.json` to see what's installed and which keys they use, and, for a bug report, the logs of my other mods if you have them.

It doesn't give you anything. Building costs what it normally costs and selling gives the normal sell price. In co-op, stuff like game speed only works for the host.

## For modders

If your mod wants to know whether the map is open (to skip a key while it is, say):

- UE4SS shared variable `BuildModePlus_MapOpen` (true / false): `ModRef:GetSharedVariable("BuildModePlus_MapOpen")`
- With the DCT ModKit: `DCT.import("BuildModePlus").map_open()`

The mouse cursor is also showing the whole time the map is open, same as any menu.

## Uninstalling

Delete the `BuildModePlus` folder. Anything you built or sold with it stays like you did it by hand.

## Found a bug?

**[Report it here](https://github.com/rzrMC/BuildModePlus/issues/new?template=bug_report.yml)**. It's a short form, and it asks for everything I need. You can also post in the Build Mode+ thread on the game's Discord (#mod-showcase).

First check it's really Build Mode+: if it still happens with all mods off, it's a game bug, and those go to the game's own #bug-reports.

### The log files

The easy way: **press Ctrl+Shift+F5** (in the game or on the map) before you quit. That saves `report.txt` in the `out` folder: what the mod is doing right now, your Build Mode+ settings, and all the log files below. If you also run [Supply Cart](https://github.com/rzrMC/SupplyCart), its logs go in the same file. Just drag `report.txt` into the bug form.

Build Mode+ keeps its logs in its `out` folder:

- `ue4ss\Mods\BuildModePlus\out\` if you installed it by hand
- `DCTMods\BuildModePlus\out\` if you installed it with the ModRack launcher

(In Steam: right-click the game > Manage > Browse local files, then go from there.)

| File | What's in it | Send it when |
|---|---|---|
| `report.txt` | Everything below, for all my mods you have, plus what the mod is doing right now (Ctrl+Shift+F5) | Always, if you can |
| `session.log` | What the mod did this session: version, what it found in your game, anything that went wrong | Always |
| `session_prev.log` | The same, from the time before | You restarted the game since the bug |
| `blackbox_prev.txt` | The last few seconds of what the mod was doing before the game closed | The game crashed |
| `crash_latest.txt` | A crash report the mod writes on the next start, if the game closed while a save was loaded: the last thing the mod did, the black box and the log | The game crashed |
| `errors.log` | Every warning and error, kept across sessions | Only if I ask |

Just drag them into the bug form. There's nothing personal in them: no Windows username, no Steam ID, only what the mod did. File paths are cut down to the game folder. The black box is the "Crash recorder" in Settings. Leave it on, it's what makes crashes fixable.

### Known issues

- A few thin cable trays from the ceiling can still show in the upper floor view.
- Shelves, cable trays and other things that hang on walls or ceilings aren't in the map's build menu. Place those with the game's own build menu.
- Big game updates might break something until I update it. The mod checks on startup and tells you if any game functions it uses changed.

## More mods

Build Mode+ is one of my Data Center Tycoon mods. They all work on their own, and they share one log system: the bug report (Ctrl+Shift+F5) in any of them holds the logs of all of them. All of them are under the [rzrmc-dct-mods](https://github.com/topics/rzrmc-dct-mods) topic:

- Build Mode+: this one
- [Supply Cart](https://github.com/rzrMC/SupplyCart): a supply cart you push around the hall

## Credits

Made by users. Second Floor support is for TheBeepBoop's [DCT Second Floor](https://github.com/TheBeepBoop/DCT-Second-Floor). Runs on [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS), and plays nice with the [DCT ModKit](https://github.com/ModworksDCT/DCTModKit).
