# Icarus Box Sorting

An auto-sort mod for crates, chests and other storage in the Steam game **Icarus**, built as a [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) Lua mod. Label your boxes, drop your loot in one of them, and it sorts itself into the right ones.

**For players who love Icarus but can't play it every day.** These mods don't play the game for you. They get you back into it faster. This one helps you **find your things**. It leaves out food storage, animals and crafting on purpose, because looking after those is part of the game.

- Gives crates, cupboards and other storage a label and a type: normal container, input box or sorted box.
- Sorts an input box into the sorted boxes around it when you close it.
- Shows the label when you point at a box from close by.
- Is set up inside the boxes' own windows, with no signs and no hotkeys.
- Shares labels and types with every player on the server who has the mod.

It moves items only out of input boxes, with the game's own transfer. It does not change any game file or edit your save. Its settings are kept in text files of its own in `ue4ss\Mods`, one for each prospect.

**Status:** labels, box types and sorting work in single player. A dedicated server and playing with others have not been tried in the game yet.

Part of the **Icarus Vanilla+** package: the [Icarus Vanilla+ Mod Manager](https://github.com/javidigani/icarus-vanilla-plus-mod-manager) installs these mods, keeps them up to date and turns each one on or off.

## Install with the mod manager (easiest)

The mod manager is the easiest way to install the Vanilla+ mods and turn them on or off. It is a small Windows app, and it can install UE4SS for you too.

1. Download [IcarusVanillaPlus-Setup.exe](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases/latest/download/IcarusVanillaPlus-Setup.exe) and run it. Windows may warn about an unknown publisher, because the app isn't signed. To run it anyway, choose **More info**, then **Run anyway**.
2. Open **Icarus Vanilla+ Mod Manager** from the Start menu.
3. Confirm the Icarus folder it finds, or choose the folder yourself.
4. Close Icarus. If the manager offers to install UE4SS, do that first. Then turn on **Box Sorting** with its switch. The first time, that also installs it.

If you'd rather not install the manager, its [releases page](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases/latest) also has a zip with the same app. Extract it into a folder of its own and open `Icarus Vanilla+ Mod Manager.exe`.

The manager looks after the mods on a player's PC. For a dedicated server, use the steps under [Dedicated server](#dedicated-server).

If you only want this one mod, you can install it without the manager, with an AI agent or by hand:

## Install with an AI agent

If you use an AI coding agent that can work with files on your PC (for example Claude Code), paste this prompt into it:

```text
Install the Icarus box sorting mod from https://github.com/javidigani/icarus-vanilla-plus-box-sorting on
this Windows PC, following the "Manual install" steps in its README.

1. Find my Icarus install through Steam (check every Steam library folder listed in
   steamapps\libraryfolders.vdf). The target folder is
   <library>\steamapps\common\Icarus\Icarus\Binaries\Win64.
2. If UE4SS is not already there (no dwmapi.dll and ue4ss folder in Win64), download the
   stable UE4SS v4.0.0 zip (UE4SS_v4.0.0.zip, not the zDEV one) from
   https://github.com/UE4SS-RE/RE-UE4SS/releases and extract dwmapi.dll and the ue4ss
   folder into Win64.
3. Copy the IcarusVanillaPlus_BoxSorting folder from the repository into Win64\ue4ss\Mods\, keeping its
   enabled.txt file. If the folder is already there, copy over it and don't delete anything.
   Keep every file with "boxes_" in its name, there and in Mods: those hold my labels and
   box types.
   If there is a folder called IcarusDumpBox, the mod's earlier name, rename it to
   IcarusVanillaPlus_BoxSorting before copying, and remove its line from Mods\mods.txt if it has one.
4. Only add new files or update this mod's own. Don't change, move or delete any existing
   game file, and don't touch my save data.
5. Before each step, tell me what you will download or copy and where, and wait for my OK.
   At the end, list every file you added so I can remove them later.
```

Then start Icarus and load into a prospect. Check the agent's steps before you approve them, as you would with any download.

## Manual install

You only copy UE4SS and this mod folder into the game's `Win64` folder by hand.

1. Download the **stable UE4SS v4.0.0** release (the `UE4SS_v4.0.0` zip, not the `zDEV` one) from
   https://github.com/UE4SS-RE/RE-UE4SS/releases
2. Extract `dwmapi.dll` and the `ue4ss` folder into
   `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64`.
   These are new files; no existing game file is changed.
3. Copy the `IcarusVanillaPlus_BoxSorting` folder from this repository into
   `...\Win64\ue4ss\Mods\`, so you end up with `...\Win64\ue4ss\Mods\IcarusVanillaPlus_BoxSorting\Scripts\main.lua`.
   The `enabled.txt` file inside it turns the mod on.
4. Start Icarus and load into a prospect. Open a crate, and the settings are under your inventory.

### Updating

The mod manager updates the mod for you. If you installed it without the manager:

Close Icarus and replace the mod's folder with the new one. Labels, box types and lists are kept beside it, in the `IcarusVanillaPlus_BoxSorting_boxes_*.txt` files in `ue4ss\Mods`. On a dedicated server, stop the server and do the same there.

Earlier versions kept them in the mod's folder. If the old folder still has `boxes_*.txt` files, copy the new folder over the old one instead of deleting it first. Each file is moved out the first time you use a box in its prospect.

The folder was called `IcarusDumpBox` before. If you have that one, close Icarus, rename it to `IcarusVanillaPlus_BoxSorting`, and copy the new folder over it. If `ue4ss\Mods\mods.txt` has a line for `IcarusDumpBox`, delete that line. Files in `ue4ss\Mods` that start with `IcarusDumpBox_` are renamed by the mod. If both folders are there and turned on, only the old one runs.

### Dedicated server

In single player, or when you host, your own PC is the server and the steps above are all you need. On a dedicated server, the same folder goes on the server and on the PC of every player who wants to use it. Follow [docs/server-install.md](docs/server-install.md).

## Controls

There are no keys. Everything is in the window of a [supported container](#supported-containers), under your inventory.

| Setting | What it does |
| --- | --- |
| Label | Click the text field and write what the box is for, up to 24 characters. It saves by itself when you stop typing, click elsewhere or close the box. The mod never makes up a label. |
| Type | Normal container (default), input box or sorted box. You can have several of each. Changing the type never moves anything. |
| Sort when I close this box | Input box: on by default. Turn it off to sort only with the button. |
| SORT NOW | Input box: sorts right away. The window shows how the last sort went. |
| Item list | Sorted box: the items it receives, shown with their icons. Click one to take it off. |
| Catch-all for leftover items | Sorted box: also receives items that are on no other box's list. |

### How sorting works

- An input box sends its items to sorted boxes within 50 m. The nearest sorted box that lists an item gets it first. Catch-all boxes come last.
- What has no place, or doesn't fit, stays in the input box.
- A sorted box's list starts with what is in the box, and grows when you put in something new. Food that spoils in the box doesn't get on the list.
- A box keeps its settings for as long as it stands. A box you place always starts as an unlabeled normal container, also when you pick one up and place it again, or build a new one where an old one stood.

To try the rules without the game, download [docs/simulation.html](docs/simulation.html) and open it in a browser.

### Pointing at a box

The game's own panel shows your label before the box's name, like "ORES (SMALL WOOD CRATE)". For input and sorted boxes, its description says how the box works. A normal box without a label looks the same as always.

## Supported containers

The settings appear on containers that only store things:

| Kind | Containers |
|---|---|
| Crates | Wood Crate (angled and flat), Interior Wood Crate and Iron Crate, each small and medium |
| MXC | MXC Crate, MXC "Preservation" Crate |
| Cupboards | Wood Cupboard, Interior Wood Cupboard and Iron Cupboard, each small and full size |
| Cabinets | Homestead Cabinet, Large Homestead Cabinet, Medic Cabinet, Equipment Locker |
| Rustic furniture | Bookshelf, Cabinet, Dresser, Nightstand, Wardrobe, Narrow Wardrobe |
| Carved Wood furniture | Bookshelf, Cabinet, Dresser, Nightstand, Wardrobe, Narrow Wardrobe |
| Industrial furniture | Bookshelf, Display Cabinet, Dresser, Nightstand, Wardrobe |
| Brutalist furniture | Bookshelf, Display Cabinet, Dresser, Nightstand, Wardrobe |
| Art Deco furniture | Bookshelf, Dresser, Nightstand, Safe, Vault, Wardrobe |

### Why not everything with storage

The mod should save you some carrying, not run your base for you. Looking after food, animals, crops and crafting is part of the game, so these stay as the game made them:

| Left out | Examples | Why |
|---|---|---|
| Food storage | Refrigerators, Deep Freeze, Ice Box, Homestead Silo, kitchen storage, corner benches and sinks | Keeping food stocked and fresh would run by itself |
| Animals and plants | Food and water troughs, pet bowls, chicken coops, aquariums, fishing traps, beehives | Feeding and tending would run by itself |
| Anything that crafts or burns fuel | Crafting benches, furnaces, stoves, campfires, drying racks, generators, drills | Production lines would supply themselves |
| Portable storage | Saddle bags, burlap sacks, dropped bags, mounts | They are for carrying, not for a storage room |
| Props and mission objects | Plastic Crate, Sled, Surgical Equipment, Broken Pottery, bodies, mission devices | They aren't storage for a base |
| Gear holders | Armor stands, Tackle Box | They hold set kinds of gear in a window of their own |

The list is in `IcarusVanillaPlus_BoxSorting/Scripts/box.lua`.

## Uninstall

Delete the `IcarusVanillaPlus_BoxSorting` folder. The labels, types and lists stay in the `IcarusVanillaPlus_BoxSorting_boxes_*.txt` files beside it, in case you come back. Delete those too if you don't need them. The items in your boxes stay where they are. To remove UE4SS entirely, delete `dwmapi.dll` and the `ue4ss` folder from `Win64`.

## Troubleshooting

Look in `...\Win64\ue4ss\UE4SS.log` for lines starting with `[IcarusVanillaPlus_BoxSorting]`.

- **The window says that nothing can be set:** the server doesn't have the mod.
- **A container has no settings:** check that it is a [supported container](#supported-containers).
- **Items stay in the input box:** the log has a line starting with `stayed:` that gives the reason for each stack.
- **The window says that sorting stopped:** an item count didn't add up after a move, so the mod stopped at once. The log says why.
- **The game stutters near your boxes:** a line starting with `slow:` names the part of this mod that took 8 ms or more. If there are none, the cause is probably something else.

## Files

| Path | What it does |
| --- | --- |
| `Scripts/main.lua` | Entry point: follows which box is open or pointed at |
| `Scripts/renamed.lua` | Keeps the mod from running twice while a copy under its earlier name is still turned on |
| `Scripts/bar.lua` | Tells the optional Icarus Vanilla+ icon bar when to light this mod's icon |
| `Scripts/box.lua` | The list of supported containers |
| `Scripts/panel.lua`, `Scripts/ui.lua`, `Scripts/fonts.lua` | The settings in the container window |
| `Scripts/items.lua`, `Scripts/sounds.lua` | The game's own item names, icons and menu sounds |
| `Scripts/lookat.lua` | The label in the game's panel when you point at a box |
| `Scripts/client.lua`, `Scripts/protocol.lua` | The player's half, and how it talks to the server |
| `Scripts/server.lua`, `Scripts/store.lua` | The server's half, and saving the settings in `IcarusVanillaPlus_BoxSorting_boxes_<prospect>.txt` |
| `Scripts/keep.lua` | Keeps those files outside the mod's folder |
| `Scripts/sorter.lua`, `Scripts/contents.lua` | Sorting, and reading what is in a box |
| `Scripts/tracker.lua` | Keeps track of boxes and windows without repeated scans |
| `docs/` | Simulation of the rules, an early sketch and the server steps, see [docs/README.md](docs/README.md) |
| `.github/` | Publishes a release with the mod's zip, started by hand from the Actions tab |
| `tests/` | Tests against a stand-in for the game: run `lua5.4 tests/box_test.lua` and `lua5.4 tests/share_test.lua` from the repository's folder |

Tested with UE4SS v4.0.0 and the December 2026 version of Icarus, in single player with small wood crates.

## How does this mod control performance impact and lag?

Icarus can lag on its own, so this mod is built to stay out of the way:

- **Sorting only happens when you ask for it.** It runs once when you close an input box or press SORT NOW. Nothing sorts in the background.
- **No full-object scans during play.** Scanning every object in the game is what usually causes hitches in UE4SS mods. This mod scans when a world loads (on a dedicated server, when a box is first used), for the boxes and windows that already exist. After that the game tells it when new ones appear, and it looks them up by name. It avoids looking up windows and panels the game has deleted, because each of those lookups can take 50 ms. The game's fonts are found once while a map loads, and its item tables the first time the settings need them.
- **Little network traffic.** Your game asks the server about a single box, and only while you have it open (once a second) or point at it (every 2 seconds). What is inside a box is read only while it is open or being sorted. Changes are sent when you make them.
- **Light per-frame work.** Each frame it checks whether a box is open, and which box you point at. 10 times a second it checks whether the game's panel shows that box's label. Texts change only when they are different.
- **Nothing extra to load.** Icons, fonts and sounds are the game's own. The settings file is written only when a setting or a list changes.

It has not been measured on a busy dedicated server yet.

## License

Apache License 2.0, see [LICENSE](LICENSE).
