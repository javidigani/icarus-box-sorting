# Put the box mod on a dedicated server

Do this after labels and sorting work in a single-player prospect. Nobody can play while the server is stopped. These steps are for a Windows server and have not been tried yet.

1. Stop the server. Copy its save folder (`Icarus\Saved`) somewhere safe.
2. Open the server's `Icarus\Binaries\Win64` folder. It holds `IcarusServer-Win64-Shipping.exe`.
3. Download the standard zip of UE4SS 4.0.0 from https://github.com/UE4SS-RE/RE-UE4SS/releases (not the "zDEV" one). Unzip it there, so that `dwmapi.dll` and the `ue4ss` folder sit next to the exe. If a `ue4ss` folder is already there, skip this step.
4. In `ue4ss\UE4SS-settings.ini`, set `GuiConsoleEnabled = 0` and `GuiConsoleVisible = 0`.
5. Copy the `IcarusVanillaPlus_BoxSorting` folder into `ue4ss\Mods`. You should get `ue4ss\Mods\IcarusVanillaPlus_BoxSorting\enabled.txt`.
6. Start the server and load the prospect.
7. Open `ue4ss\UE4SS.log` and look for `[IcarusVanillaPlus_BoxSorting] ready to keep boxes`.
8. Join with the mod on your PC and label a box. A friend with the mod should see the same label.

To undo it, stop the server, delete the `IcarusVanillaPlus_BoxSorting` folder and start the server again. The labels stay in the `IcarusVanillaPlus_BoxSorting_boxes_*.txt` files in `ue4ss\Mods`. If something goes wrong, `ue4ss\UE4SS.log` on the server says what.
