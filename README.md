# dome-keeper-port

A bring-your-own-game port of
[Dome Keeper](https://store.steampowered.com/app/1637320/Dome_Keeper/) for
low-power Linux ARM devices.

You supply the game from your own Steam copy. This project supplies only a
script that converts it on your computer.

| Target | Priority | Status |
| --- | --- | --- |
| R36S handheld | Primary | Testing feasibility |
| HY320 projector (Allwinner H713) | Secondary, if feasible | Testing feasibility |

See [docs/targets.md](docs/targets.md) for what is known about each device and
[docs/development.md](docs/development.md) for the build environment.

## Bring your own game

This repository contains no game files: no art, audio, text, levels or game code,
original or modified. The planned process is:

1. Buy and install Dome Keeper on Steam.
2. Run the converter on your computer. It reads your installation and does not
   change it.
3. Copy the result to your device.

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
| `tools/` | The converter and its helper scripts |

## Status

The converter is not available yet, so there is nothing to run.

Dome Keeper belongs to its developer and publisher. This project is unofficial
and is not affiliated with them.
