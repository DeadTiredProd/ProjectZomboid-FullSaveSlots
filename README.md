# FullSaveSlots for Project Zomboid

A Build 42 mod that adds save-slot management and the Hellfire Made It intro splash. The package includes the mod source, a ready-to-share ZIP, and a Linux/Steam Deck checker and installer.

## Requirements

- Project Zomboid Build 42
- ZombieBuddy installed and enabled, with its Java agent configured for Linux/SteamOS

## Install on Linux or Steam Deck

Download `FullSaveSlots.zip` and `InstallFullSaveSlots.sh` into the same folder. In Desktop Mode, open a terminal and run:

```bash
bash ~/Downloads/InstallFullSaveSlots.sh ~/Downloads/FullSaveSlots.zip
```

The installer checks the existing mod and repairs it if files are missing. It supports native SteamOS paths automatically; add `--proton` before the ZIP path if Project Zomboid runs through Proton:

```bash
bash ~/Downloads/InstallFullSaveSlots.sh --proton ~/Downloads/FullSaveSlots.zip
```

Close the game before installation. The installer backs up an incomplete existing copy under the selected Zomboid profile's `mods-backup` folder.
