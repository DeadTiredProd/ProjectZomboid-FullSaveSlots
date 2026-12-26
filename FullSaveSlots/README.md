# Full Save Slots

A local Project Zomboid Build 42 mod that adds a **SAVE SLOTS** option to both the main menu and the single-player pause menu, plus a **Hellfire Made It** intro splash when a single-player world loads.

It lists your single-player worlds, opens a selected world through the normal game loader, and makes a complete independent copy of a world. The copy includes the save folder's character data, world/map data, settings, and recorded mod list. The new slot then appears in this manager and the game's normal Load Game screen. Save copying runs in the Java module packaged inside Full Save Slots; no separate script or helper process is used.

When a single-player world finishes loading, the Hellfire Made It logo fades in over black, holds, and fades away to the game. The game stays paused and the player stays movement-blocked until the nine-second intro finishes.

The manager can also delete a slot after a confirmation prompt. Deletion removes the selected complete save folder, so use the confirmation carefully.

## Install

Install and enable ZombieBuddy, then copy the `FullSaveSlots` folder into `Zomboid/mods/` and enable **Full Save Slots** in the Mods menu. Full Save Slots requires ZombieBuddy's Java loader for its packaged save-copy module. On first launch, approve **Full Save Slots** in ZombieBuddy's Java mod approval prompt. Friends need ZombieBuddy's loader and this mod enabled too.

The regular Lua mod API can list, load, rename, and delete save folders, but it does not expose a save-folder copy function. Load and delete actions use the game's own save functions.

## Use from the pause menu

1. Pause a single-player world and choose **SAVE SLOTS**.
2. Enter a name and choose **Save Slot** to save the current world and make an independent copy.
3. Select a slot and choose **Load Slot** to switch to that save. Switching to another slot first saves the running world; loading the slot that is already running reloads its last saved state and discards unsaved changes.
4. Select an inactive slot and choose **Delete Slot**. The currently running slot is protected from deletion.

## Use from the main menu

1. From the main menu, choose **SAVE SLOTS**.
2. Select a world and choose **Load Slot** to resume it.
3. Enter a different slot name and choose **Clone Slot** to create a full independent copy.
4. To delete a slot, select it and choose **Delete Slot**.

Each slot is a normal Project Zomboid save under its original game mode, so the game's existing save loader and save format remain in use. Pause-menu save, load, and delete actions are for single-player; multiplayer sessions are not supported there. Existing worlds need the mod enabled in that world's mod list. If you add the mod to a world that is already in progress, return to the main menu and load that world again once to activate its pause-menu option.
