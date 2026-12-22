# Changelog

## 1.5.5
- Fixed a possible crash with the paste preview. The game cleans up materials nothing uses anymore, and the preview could still use one of those: after you sold the machine you copied, when a copy turned red a while later, or after loading another save. They're kept alive now for as long as they're needed

## 1.5.4
- Fixed: a crash report was written after a normal exit too. The mod never noticed you were back in the main menu, so the next start thought the game had crashed. The first start of this version clears that old report
- Paste shows what fits before you click: copies with something in the way turn red, and the hint says how many fit, what's in the way and what it costs
- Fixed: placing something new on top of a machine looked fine (green) until you clicked. Now it's red right away. Things you can build on, like raised floors, don't count as in the way
- Fixed: many items (shelves, power boxes and more) had the wrong size on the map, a 1 x 1 m square. Their outline while placing now has the real size
- Bug reports got a lot easier. Ctrl+Shift+F5 makes `report.txt` and a `Report a bug.url` link that opens the bug form with your versions, install and mod list already filled in
- New log system, the same one in all of my mods. With more than one of them you get one report and one message instead of one from each, with everything they did in one list. An error that repeats every frame doesn't fill the log anymore

## 1.5.3
- One bug report for all my mods: press Ctrl+Shift+F5 (in the game or on the map) and Build Mode+ saves `out\report.txt` with what it's doing right now, your settings and all its logs. If you also run [Supply Cart](https://github.com/rzrMC/SupplyCart), its logs go in the same file, and Supply Cart's report has Build Mode+'s logs too
- `crash_latest.txt` is back: if the game closed while a save was loaded, the next start writes it with the last thing the mod did, the black box and the log
- The logs are shared with my other mods through `rzrlog.lua`. Build Mode+ still works on its own, and keeps its log files where they always were
- File paths in the logs are cut down to the game folder, so a Windows username can never end up in them

## 1.5.2
- Settings in the ModRack launcher: map and build keys, how the map opens, the game HUD, snap guides, paste preview, bulldozer, money box, pan and zoom speed, locked items and the crash recorder. They're the same settings as the map's Settings tab, and the two stay in step: change one in the launcher and it's there next time you start the game, change one on the map and the launcher shows it
- The launcher's key list has a few keys the map can't use (numbers, arrows, numpad). Those get left alone, and the log says so
- Launcher updates no longer reset Build Mode+. The launcher only keeps a mod's config.json when it updates it, so your map settings, recent items and favourites were wiped every time. Build Mode+ now keeps a copy of them in config.json and puts them back after an update
- mod.json says co-op is still being tested, so the launcher's My mods page shows it too
- Checked against DCT ModKit 0.8.7 and 0.8.8. Selling a full rack now counts its parts from the game's own build list at the moment you sell, the same way the ModKit's new `DCT.remove` does. Before, the count came from the map's last scan, and if you'd just added or taken out a part, the game could refuse the sale

## 1.5.1
- Works with [Floor Tiles](https://github.com/EvilGnome93/DCT-FloorTiles). Tested together in game: the tiles show on the map, building and selling from the map works on top of them, and T in the map only tilts the view
- Settings warns you when one of your keys is Floor Tiles' tile key (it reads the key you set in Floor Tiles too)
- Checked against DCT ModKit 0.8.5 and 0.8.6, nothing needed changing. Item pictures get looked up again if the ModKit cleared them when you load a save from the main menu
- The game check in the log now also looks at the things the health labels and the Coolant overlay read, and checks again after a save loads. Before, it ran in the main menu, before there was a world to look at
- Rename is part of the game check now, so a game update that breaks it shows up in the log
- Tidied up the code. Nothing changes in how it plays

## 1.5.0
- Next problem and the red/yellow markers now know the late-game problems: clogged air filters, fouled coolant loops, coolant running low or dry, water stages with no water / wrong water / no drain, salt, filter cartridges and RO membranes running out, tripped breakers, and drives or blades waiting for a swap. A throttled rack now says why
- New Coolant overlay: liquid racks show how well they're cooled, CDUs, cryo plants and other coolant machines show their level and how many racks hang off them, and lines show what feeds what
- Rename racks and machines from the action wheel. It uses the game's own rename, so the name shows in the game too and it works for guests in co-op
- The Coolant overlay explains itself in the hint line, and a liquid rack with no coolant hooked up says "not connected"
- Fixed: after selling your last racks, the map could keep counting them
- Fixed: clicking a card or the X while a text box was active sometimes did nothing

## 1.4.2
- Items you haven't unlocked yet show up greyed out with a "Locked" tag and the level they need. Hover one to see the full requirement, clicking it tells you instead of trying to place it. They sit after the things you can build
- Settings has a new "Locked items" option if you'd rather hide them
- Fixed: with Second Floor, the upper floor could show up in the ground view when it loaded after the map was already open
- Fixed: things upstairs could stay invisible after closing the map in the ground view

## 1.4.1
- Fixed: item pictures in the build menu showed a blank box. 1.4.0 never loaded the game's pictures (or its colors and tab icons)

## 1.4.0
- Works with the DCT ModKit and ModRack now. The same folder runs from `ue4ss\Mods` or from `DCTMods`, and if it's in both, the `DCTMods` one wins
- Buildables other mods add show up in the build menu (with their own pictures under the ModKit), and the menu notices when new ones get added
- Racks from the game's Cable management tab (like the Fiber Cabinet) are in the build menu now
- Keys get read on the game thread instead of through UE4SS key binds. Those have crashed games when lots of mods hook stuff at the same time
- Quick taps don't get missed anymore, even when a key goes down and up inside one frame
- The map won't open while a chat box or another mod's window has the keys
- Settings warns you when a key is used by another mod you have (MultiMove, Network Security, Poster, The Office, SLA Diagnose, FastFeet, AutoCounter)
- Second Floor installed through ModRack works too (its floor file lives in `DCTMods` there)
- Hidden helper objects other mods put in the world get left off the map
- Fixed: the build menu jumped to the wrong tab after your first build in a fresh install
- Fixed: a fresh install without the `out` folder couldn't write its logs
- Other mods can check if the map is open, see "For modders" in the README

## 1.3.5
- Crash recorder doesn't scan the game's crash folder anymore (that needed a shell command). It just keeps its own black box now, `out/blackbox_prev.txt`
- Removed AddMoney/AddTokens from the update check list. They were leftovers and never actually called

## 1.3.4
- Ground/Upper switch was spilling off the right side of the bar. Moved it up next to Overlay and made the bar a bit wider when Second Floor is installed
- Works on 1.0.2b

## 1.3.3
- Machine labels stop piling on top of each other in busy spots. The ones nearest the middle of the screen stay, the rest turn into dots
- Labels at the edge of the screen turn into dots instead of getting cut off
- Settings tab cleaned up. Keys that clash with the game get a warning icon, hover it to see why
- Build cards: names fit better, free stuff says "Free"
- "Your hall" shows "No racks yet" instead of "0 racks · 0 running"
- V and X shortcuts added to the hint row in Build
- Recent builds are remembered between sessions

## 1.3.0
- Shortcuts: V select, X bulldozer, Ctrl+C / Ctrl+V copy and paste
- Tooltips on the bar buttons
- R and F zoom toward the cursor like the wheel does
- Camera smoothing is the same at any fps, and the camera stays near your hall instead of drifting off
- After a game update you get a quick notice saying whether everything still works
- Racks can be copied, duplicated and redone now (they're not in the game's build registry so they get matched by type)

## 1.2.1
- Removed a bunch of old unused code, file is about 30% smaller

## 1.2.0 (first public release)
- Tips the first time you open the map
- Ctrl+Z / Ctrl+Shift+Z / Ctrl+Y actually work reliably now
- Undoing a build or paste can be redone
- "Your hall" counts update once the map finishes finding everything
- Action wheel doesn't go under the bottom bar anymore
- Small wording fixes

## 1.1.5
- Paste preview shows the real 3D models
- Roof beams don't block the upper floor view anymore

## 1.1.3
- Name tags follow machines while you move them
- Option to hide the game HUD while the map is open

## 1.1.2
- Money box always visible, big numbers shown properly ($1.00Q instead of $1000.0T)
- Green ghost + price while placing
- Undo lights up as soon as there's something to undo
- Overlay labels clear when you turn the overlay off
- Bulldozer marks stuff red before it goes
- Search clears when you close the map
- Setting a new key in Settings doesn't move the camera anymore

## 1.1.0
- Settings tab, click-to-set keys, Second Floor support

## 1.0
- Map, action wheel, build menu, select, paste, bulldozer, overlays, search, crash recorder
