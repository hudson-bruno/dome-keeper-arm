# dome-keeper-port

A bring-your-own-game port of
[Dome Keeper](https://store.steampowered.com/app/1637320/Dome_Keeper/) for
low-power Linux ARM devices.

You supply the game from your own Steam copy. This project supplies only a
converter that you run on your computer, and our own code for the device.

| Target | Priority | Status |
| --- | --- | --- |
| R36S handheld | Primary | Playable, still being made faster |
| HY320 projector (Allwinner H713) | Secondary | Playable, see [port-hy320/README.md](port-hy320/README.md) |

See [docs/targets.md](docs/targets.md) for what is known about each device and
[docs/development.md](docs/development.md) for the build environment.

## Bring your own game

This repository contains no game files: no art, audio, text, levels or game code,
original or modified. You need:

- Dome Keeper v5.0.8.25 from Steam. The converter stops on any other version.
- Linux on a PC (Arch Linux in WSL works) with the packages in
  [docs/development.md](docs/development.md).
- A device with PortMaster, or an HY320.

For the HY320, follow [port-hy320/README.md](port-hy320/README.md). For the R36S and
other PortMaster devices:

1. Convert your own file. It is only read, never changed:

   ```
   mkdir -p build
   tools/convert.sh "/path/to/Dome Keeper/domekeeper.pck" build/domekeeper.pck
   ```

2. Build our memory library for the device:

   ```
   tools/memtrim/build.sh port/domekeeper/memtrim.so
   ```

3. Copy the contents of `port/` into the device's `ports` folder.
4. Copy `build/domekeeper.pck` into `ports/domekeeper/gamedata/`.
5. Start Dome Keeper from the ports menu. Settings and limits are in
   [port/domekeeper/README.md](port/domekeeper/README.md).

Online play, leaderboards, Steam features and DLC do not work.

The converted game still contains the original game, so it is for your own use.
Do not share or upload it.

The Steam folder on Windows is usually:

```
C:\Program Files (x86)\Steam\steamapps\common\Dome Keeper
```

When working on the converter, keep local copies in `game/` and generated files
in `build/`. Git ignores both.

## Layout

| Path | Contents |
| --- | --- |
| `docs/` | Device notes and technical decisions |
| `patches/` | Edit instructions that the converter applies to your copy, without game code |
| `port/` | The start script and the port folder for PortMaster |
| `port-hy320/` | The start script, menu entry and instructions for the HY320 |
| `tools/` | The converter, our own scripts that it adds to the game (`stubs/`) and the source of the memory library (`memtrim/`) |

## Status

The converted game runs on the R36S. Measured there on 2026-12-26: about 55
frames per second in the dome, 35 while digging and 34 in a late wave with 17
monsters. On the HY320 it runs at 57 to 60 frames per second, less while
digging in a long run. More in
[docs/targets.md](docs/targets.md).

## Licence and ownership

- Our own code is under the [MIT licence](LICENSE). The licence covers nothing
  else.
- Dome Keeper, with its code, art, sound and name, belongs to its creators. This
  is an unofficial fan project, not made or supported by them.
- The port runs on these projects, which are not included here; PortMaster
  provides them on the device:
  [Godot Engine](https://github.com/godotengine/godot) (MIT),
  [PortMaster](https://github.com/PortsMaster/PortMaster-GUI) (MIT) and
  [Westonpack](https://github.com/binarycounter/Westonpack) (MIT).
