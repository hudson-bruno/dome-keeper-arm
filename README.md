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
  more, once, while the graphics driver prepares the effects.
- Online play, leaderboards, Steam features and DLC do not work. Local split screen is
  untested.
- Sound is mono at 22 kHz and the largest textures have half their size, to fit into
  1 GB of memory.
- Chinese, Japanese and Korean are left out by default, see `LATIN_ONLY` in
  [tools/convert.sh](tools/convert.sh).

## Bring your own game

This repository contains no game files: no art, audio, text, levels or game code,
original or modified. You need:

- Dome Keeper v5.0.8.25 from Steam. The converter stops on any other version.
- Linux on a PC (Arch Linux in WSL works) with the packages in
  [docs/development.md](docs/development.md).
- A device with PortMaster, or an HY320.

The converter knows the file of the Windows version, `domekeeper.pck`. On Windows it is
usually in this folder:

```
C:\Program Files (x86)\Steam\steamapps\common\Dome Keeper
```

For the HY320, follow [port-hy320/README.md](port-hy320/README.md). For the R36S and
other PortMaster devices:

1. Get this project and enter its folder:

   ```
   git clone https://github.com/hudson-bruno/dome-keeper-port
   cd dome-keeper-port
   ```

2. Convert your own file. It is only read, never changed. In WSL, with the usual Steam
   folder:

   ```
   mkdir -p build
   tools/convert.sh "/mnt/c/Program Files (x86)/Steam/steamapps/common/Dome Keeper/domekeeper.pck" build/domekeeper.pck
   ```

   This took about a minute and a half on the owner's PC and leaves about 250 MB in
   `build/`. The folder `build/domekeeper.pck.audio` can be deleted afterwards; with it,
   the next conversion is faster.

3. Make the port folder, with our memory library built for the device:

   ```
   tools/package.sh build/domekeeper.zip
   ```

4. Unpack `build/domekeeper.zip` into the device's `ports` folder (`/roms/ports` on
   ArkOS), so that `Dome Keeper.sh` and the folder `domekeeper` are in it.
5. Copy `build/domekeeper.pck` into `ports/domekeeper/gamedata/`.
6. PortMaster downloads the two runtimes that the port needs, Godot and Westonpack, at the
   first start. A device without Wi-Fi needs them copied by hand, see
   [port/domekeeper/README.md](port/domekeeper/README.md).
7. Start Dome Keeper from the ports menu. Settings and limits are in
   [port/domekeeper/README.md](port/domekeeper/README.md).

To update the port, get the new version and do the same again. Your saves are in `ports/domekeeper/conf/`, so
do not delete that folder.

The converted game still contains the original game, so it is for your own use.
Do not share or upload it.

## When something goes wrong

| What you see | What to do |
| --- | --- |
| `Unknown domekeeper.pck` | Another version of the game, or a damaged file. Let Steam verify the files. If Steam has a newer version, open an issue with the checksum from the message |
| `Python 3.14 or newer is needed` | See [docs/development.md](docs/development.md) |
| `Converted game not found` on the device | Step 5 is missing: the file must be `ports/domekeeper/gamedata/domekeeper.pck` |
| `This port requires the latest PortMaster` | Update PortMaster. Without Wi-Fi, see the runtimes in the [port's README](port/domekeeper/README.md) |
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
