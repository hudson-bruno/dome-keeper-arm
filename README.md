# Dome Keeper for Linux ARM handhelds

An unofficial, bring-your-own-game port of
[Dome Keeper](https://store.steampowered.com/app/1637320/Dome_Keeper/) for
low-power Linux ARM devices, made for the R36S.

**There is no game in this repository.** You buy Dome Keeper on Steam and convert
your own copy on your computer. This project supplies only the converter and our own
code for the device.

| Target | Priority | Status |
| --- | --- | --- |
| R36S handheld | Primary | Playable, still being made faster |
| HY320 projector (Allwinner H713) | Secondary | Playable, see [port-hy320/README.md](port-hy320/README.md) |

Only these two devices have been tested. Other 64-bit ARM handhelds with PortMaster
and at least 1 GB of memory may work; please [tell us](../../issues/new/choose) how it goes.
See [docs/targets.md](docs/targets.md) for what is known about each device.

## What to expect

- On the R36S, about 55 frames per second in the dome, 35 while digging and 34 in a
  late wave with 17 monsters (measured on 2026-12-26). The largest map is much slower.
- On the HY320, 57 to 60 frames per second, less while digging in a long run.
- On the R36S the start takes about a minute. The first one takes about three minutes
  more, once, while the graphics driver prepares the effects. Opening the screen for a new
  game takes about 25 seconds.
- Online play, leaderboards, Steam features and DLC do not work. Local split screen is
  untested.
- Sound is mono at 22 kHz and the largest textures have half their size, to fit into
  1 GB of memory.
- Chinese, Japanese and Korean are left out by default, see `LATIN_ONLY` in
  [tools/convert.py](tools/convert.py).

## Bring your own game

This repository contains no game files: no art, audio, text, levels or game code,
original or modified. You need:

- Dome Keeper v5.0.8.25 from Steam, the Windows version. The converter stops on any other version.
- Windows on a 64-bit PC, with about 2 GB of free space. Windows 11 is tested; Windows 10 should
  work but is not tested. Linux works too, see below.
- A device with PortMaster, or an HY320.

For the R36S and other PortMaster devices there are two ways. The
[converter page](https://hudson-bruno.github.io/dome-keeper-port/) works in Chrome, Edge or
Firefox on a computer, with nothing to install, and does not upload your game. After it, go on
with step 4. If it does not work for you, use the download:

1. Download `dome-keeper-port-….zip` from the [releases](../../releases) and unpack it.
   GitHub's own "Download ZIP" button and "Source code" files lack a part that the device
   needs.
2. Double-click `convert.bat`. It finds the game in your Steam library; if it does not, drop
   your `domekeeper.pck` on it. The game is only read, never changed. The first time it
   downloads about 100 MB of free tools ([uv](https://github.com/astral-sh/uv), Python, numpy
   and ffmpeg); you install nothing yourself. The conversion took 33 seconds on the owner's
   PC. The folder `build` can be deleted afterwards; with it, the next conversion is faster.

   Windows may warn about `convert.bat` because it comes from the internet. It is a short text
   file that you can read first.
3. Copy everything inside the folder `port` into the device's `ports` folder (`/roms/ports` on
   ArkOS), so that `Dome Keeper.sh` and the folder `domekeeper` are in it.
4. PortMaster downloads the two runtimes that the port needs, Godot and Westonpack, at the
   first start. The R36S has no Wi-Fi of its own: without an adapter, copy them by hand as
   described under "Without Wi-Fi" in [port/domekeeper/README.md](port/domekeeper/README.md#without-wi-fi).
5. Start Dome Keeper from the ports menu. Settings and limits are in
   [port/domekeeper/README.md](port/domekeeper/README.md).

On Linux, install the packages in [docs/development.md](docs/development.md) and run
`tools/convert.sh "/path/to/Dome Keeper/domekeeper.pck"` in step 2. For the HY320, follow
[port-hy320/README.md](port-hy320/README.md).

To update the port, get the new version and do the same again. Your saves are in `ports/domekeeper/conf/`, so
do not delete that folder.

The converted game still contains the original game, so it is for your own use.
Do not share or upload it.

## When something goes wrong

| What you see | What to do |
| --- | --- |
| `Unknown domekeeper.pck` | Another version of the game, or a damaged file. Let Steam verify the files. If Steam has a newer version, open an issue with the checksum from the message |
| `Python 3.14 or newer is needed`, on Linux | See [docs/development.md](docs/development.md) |
| `The download failed` | `convert.bat` needs the internet the first time. Try again |
| `Dome Keeper was not found in your Steam libraries` | Drop `domekeeper.pck` from the game's folder on `convert.bat` |
| `Converted game not found` on the device | The conversion is missing or its file was not copied. It must be `ports/domekeeper/gamedata/domekeeper.pck` |
| `This port requires the latest PortMaster` | Update PortMaster. Without Wi-Fi, see "Without Wi-Fi" in the [port's README](port/domekeeper/README.md#without-wi-fi) |
| The game does not start and `log.txt` says `could not mount` | A runtime is missing. See "Without Wi-Fi" in the [port's README](port/domekeeper/README.md#without-wi-fi) |
| "Preparing effects" at the first start | This is normal. If it is interrupted, the next start goes on from there |
| Anything else | [Open an issue](../../issues/new/choose) with the text of `ports/domekeeper/log.txt` |

Please do not ask the game's developers for help with this port.

## Layout

| Path | Contents |
| --- | --- |
| `docs/` | Device notes and technical decisions |
| `patches/` | Edit instructions that the converter applies to your copy, without game code |
| `port/` | The start script and the port folder for PortMaster |
| `port-hy320/` | The start script, menu entry and instructions for the HY320 |
| `web/` | The [web page](https://hudson-bruno.github.io/dome-keeper-port/) that converts the game in the browser |
| `tools/` | The converter, our own scripts that it adds to the game (`stubs/`) and the source of the memory library (`memtrim/`) |

When working on the converter, keep local copies in `game/` and generated files
in `build/`. Git ignores both. [CONTRIBUTING.md](CONTRIBUTING.md) has the rules for
changes.

## How it works

The game runs on an unchanged Godot 4.3, on the R36S the one from PortMaster. The converter reads your
`domekeeper.pck` and writes a new one with smaller sound and textures, edited shaders
and scripts, and our own scripts that do the same drawing with less work. Small
stand-ins replace the Steam and PlayFab services and always answer "offline"; they do not
pretend that you are signed in or own a DLC. Their source is in `tools/stubs/`.

Most of the code and documentation was written with Claude, an AI model, and tested by
the owner on their own devices.

## Licence and ownership

- Our own code is under the [MIT licence](LICENSE). The licence covers nothing
  else.
- Dome Keeper, with its code, art, sound and name, belongs to its creators. This
  is an unofficial fan project, not made or supported by them.
- The developers'
  [rules for mods](https://domekeeper.wiki.gg/wiki/Mod_Developer_Guide) do not allow
  anyone to distribute the game, its `.pck` file or versions built for other platforms.
  Keep your converted file to yourself.
- The port runs on these projects, which are not included here; PortMaster
  provides them on the device:
  [Godot Engine](https://github.com/godotengine/godot) (MIT),
  [PortMaster](https://github.com/PortsMaster/PortMaster-GUI) (MIT) and
  [Westonpack](https://github.com/binarycounter/Westonpack) (MIT).

## Thanks

To Bippinbits for making Dome Keeper and to Raw Fury for publishing it: if you like the
port, buy the game. To the PortMaster team and the authors of Godot and Westonpack, without
whom this would not run.
