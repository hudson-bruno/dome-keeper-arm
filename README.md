# dome-keeper-port

Tooling to run your own copy of [Dome Keeper](https://store.steampowered.com/app/1637320/Dome_Keeper/)
on low-power ARM devices.

| Target | Priority | Status |
| --- | --- | --- |
| R36S handheld | Primary | Not started |
| HY320 projector (Allwinner H713) | Secondary, if feasible | Not started |

See [docs/targets.md](docs/targets.md) for what is known about each device and
[docs/development.md](docs/development.md) for the build environment.

## You need your own copy of the game

This repository contains no game files and never will. The tooling reads them
from a Dome Keeper installation that you own, for example:

```
C:\Program Files (x86)\Steam\steamapps\common\Dome Keeper
```

Put local copies in `game/` and generated files in `build/`. Git ignores both.

## Layout

| Path | Contents |
| --- | --- |
| `docs/` | Device notes and technical decisions |
| `patches/` | Changes applied to the user's own game files |
| `tools/` | Scripts that extract, convert and package |

## Status

The project has just been set up. There is nothing to run yet.

Dome Keeper belongs to its developer and publisher. This project is unofficial
and is not affiliated with them.
