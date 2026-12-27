# Development environment

Builds run directly in Arch Linux on WSL. Do not use an Ubuntu WSL distribution.
Docker is not required.

Scripts must therefore run on Arch: use `pacman` package names in instructions
and do not assume `apt`.

| Package | Needed for |
| --- | --- |
| `python` 3.14 or newer | The converter (zstd is in its standard library) |
| `gcc` | Two small helpers that the converter builds in `build/` |
| `ffmpeg` with libvorbis and libwebp | Sound and pictures; set `FFMPEG` to use another one |
| `clang`, `lld` | `tools/memtrim/build.sh`, which builds for ARM64 without device headers |

The same game file, settings and ffmpeg version give the same output, byte for
byte. Another ffmpeg version may encode the sound differently.

## What to test before a release

Run these on the console with a copy of the save, besides an ordinary game:

- End a run, confirm an unlock and go to the new-game screen, several times in a row
  without closing the game. Objects of the old level are gone by then, so a script that
  still holds one can crash. The debug engine reports such places as "previously freed".
- The landing cutscene: it must fill the screen, also with a larger interface.
- The first start with an empty `shader_cache`, interrupted once.
- Save, close the game and continue. Dig in the continued run too: the game sets up the
  mine in another way there, so it can be slower than a new run.
- Close the game by force while it saves; the next start must load a complete save.
