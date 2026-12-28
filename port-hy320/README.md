# Dome Keeper on the HY320 projector

For an HY320 (Allwinner H713) that runs Arch Linux ARM with the owner's console
menu (`consoled`, `hy320-game-mode`). It does not work with the stock Android, and
it does not use PortMaster: `run.sh` starts Godot inside the small compositor
`cage`.

No game files are here. You need your own Steam copy, as described in the
[main README](../README.md).

## Install

1. Download the zip from the [releases](../../../releases) and unpack it. It has the memory
   library for this device. Without the zip, build it on Linux:
   `TARGET=hy320 tools/memtrim/build.sh port-hy320/domekeeper/memtrim.so`
2. Convert your own file for this device. `TARGET=hy320` is needed: the file for the
   R36S also starts, but is slower here. On Windows, in a command window in the unpacked
   folder:

   ```
   set TARGET=hy320
   convert.bat
   ```

   On Linux: `TARGET=hy320 tools/convert.sh "/path/to/Dome Keeper/domekeeper.pck"`. The
   result goes to `port-hy320/domekeeper/gamedata/domekeeper.pck`.

3. Take `linux_release.arm64` out of the official
   [export templates of Godot 4.3](https://github.com/godotengine/godot/releases/tag/4.3-stable)
   and name it `godot43.aarch64`.
4. Copy to the device:

   | From | To |
   | --- | --- |
   | `port-hy320/domekeeper/` | `/roms/ports/domekeeper/` |
   | `godot43.aarch64` (executable) | `/roms/ports/domekeeper/` |
   | `port-hy320/library/dome-keeper/` | `/usr/local/share/console/library/dome-keeper/` |

5. Create `/roms/ports/domekeeper/state` and make the user `console` its owner.
6. Restart `consoled` while the menu is shown. It reads its entries only when it starts.

## Settings

- `gpu_driver` in `game.toml` is the driver for this game only: `mali` (ARM's) or
  `panfrost` (Mesa's). ARM's is faster here, see
  [docs/targets.md](../docs/targets.md).
- The first start takes about two minutes longer and shows "Preparing effects". The
  game then restarts by itself. This happens again after a change of the driver or of
  `memtrim.so`.
- Menus and HUD are drawn at 1280x720 and 1.2 times larger; the world inside a run is
  drawn at 640x360, the game's own option for half resolution. In `run.sh`,
  `PORT_UI_SCALE` changes the first.
- Saves are in `state/godot/app_userdata/Dome Keeper/`. The log of the last start is
  `state/user.log`, that of the one before `state/previous.log`.
