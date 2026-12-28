# Dome Keeper for Linux ARM handhelds

Bring your own game: this folder holds no game files. You need Dome Keeper v5.0.8.25 from
[Steam](https://store.steampowered.com/app/1637320/Dome_Keeper/). Convert your own `domekeeper.pck` on a PC with
`convert.bat` (Linux: `tools/convert.sh`); the result belongs in `gamedata/domekeeper.pck`.

- Runs on PortMaster's `godot_4.3` and `weston_pkg_0.2` runtimes, see below for a device without Wi-Fi.
- Online play, leaderboards, Steam features and DLC are not available. The missing services are replaced by small
  stubs that always answer "offline".
- The converter re-encodes the sound (mono, 22 kHz), halves the largest textures and frees unused maps to fit in 1 GB.
  It leaves out the Chinese, Japanese and Korean fonts (`LATIN_ONLY=0` keeps them).
- Menus and HUD are 1.35 times larger for the small screen. Another size, from `1` to `1.35`: write it, for example `1.2`, in a file named `ui-scale.txt` here.
- While the game runs, 512 MB of compressed swap in memory (zram) is on. An empty file named `no-zram` here turns that off.
- `memtrim.so` (source in `tools/memtrim`) gives unused memory back while the game runs. An empty file named `no-memtrim` here turns it off.
- The game draws on a second processor core, which makes busy scenes much faster. An empty file named `no-second-core` here turns that off.
- In a level the engine's program code stays in memory, so that a menu does not wait for the card. An empty file named `no-keep-code` here turns that off.
- The title is there about 58 seconds after the start from the menu (70 before; measured on an R36S on 2026-12-28). Most of that time one processor core
  prepares the game's scripts. The converter shortens it by default; `FAST_START=0` leaves the start as it was.
- The first start takes about three minutes longer and shows "Preparing effects": the graphics driver prepares every effect of the game, so that
  the game does not stop for a second when one appears for the first time. This happens once; if it is interrupted, the next start goes on from
  there. The result is kept in `conf/godot/app_userdata/Dome Keeper/shader_cache`. Leave that folder in place when you update the port.
- Controller vibration is always off here: on some of these consoles the same output switches the USB port's power.
- Saves are in `conf/`. A copy of the last good one is in `save-copy/`; the start script puts it back only when the current one is empty or damaged.
- Select + Start closes the game.

## Without Wi-Fi

PortMaster downloads the two runtimes at the first start. The R36S has no Wi-Fi of its own, so download them on your PC,
make a folder named `runtimes` here in `domekeeper`, and put them into it with these shorter names:

| Download from PortMaster | Name in `runtimes` |
|--|--|
| [godot_4.3.aarch64.squashfs](https://github.com/PortsMaster/PortMaster-New/raw/main/runtimes/godot_4.3.aarch64.squashfs) (24 MB) | `godot_4.3.squashfs` |
| [weston_pkg_0.2.aarch64.squashfs](https://github.com/PortsMaster/PortMaster-New/raw/main/runtimes/weston_pkg_0.2.aarch64.squashfs) (55 MB) | `weston_pkg_0.2.squashfs` |

If another port has already installed one of them in PortMaster, that one is used.

## Controls

These are the game's default buttons, named as its own prompts show them. On some consoles the letters printed on the
buttons are swapped (A with B, X with Y). The game's key bindings menu can change them.

| Button | In the mine | At the dome's controls | In a battle | In menus |
|--|--|--|--|--|
| Left stick or D-pad | Move and dig | | Aim | Choose |
| A | Pick up | | | Confirm |
| B | Drop | Leave | Leave | Back |
| X / Y | Gadget 1 / gadget 2 | | Dome ability 1 / 2 | |
| L1 | Pick up | Go to the weapon | Weapon's special action | Previous options tab |
| R1 | Drop | Open the upgrades | Fire | Next options tab |
| L2 / R2 | | | Weapon's special action / fire | Scroll |
| Start | Menu | Menu | Menu | |
| Select + Start | Close the game | Close the game | Close the game | Close the game |

The mine column is for the Engineer. Other keepers use the same buttons for their own tools; the key bindings menu lists them.
Not every weapon has a special action.

## Logs

Each start writes `log.txt` here (the one before is kept as `log.previous.txt`) with the game's output, the GPU name and
the console's free memory every 5 seconds. More detailed diagnostics are off by default. To turn them on, convert the game
again with `DIAGNOSTIC=1`. On Windows, type `set DIAGNOSTIC=1` and then `convert.bat` in a command window; on Linux,
`DIAGNOSTIC=1 tools/convert.sh ...`. The log then also shows the
engine's own memory use and the frame rate every 5 seconds.

## Licence and ownership

- Our own code (converter, replacement scripts, `memtrim` library, start script) is under the [MIT licence](licenses/LICENSE.txt). The licence covers nothing else.
- Dome Keeper, with its code, art, sound and name, belongs to its creators. This is an unofficial fan project, not made or supported by them.
- No game files are included here. You need your own Steam copy, and the converted file is for your own use: please do not share it.
- The port runs on these projects, which are not included here; PortMaster provides them on the device:
  [Godot Engine](https://github.com/godotengine/godot) (MIT), [PortMaster](https://github.com/PortsMaster/PortMaster-GUI) (MIT) and
  [Westonpack](https://github.com/binarycounter/Westonpack) (MIT).
