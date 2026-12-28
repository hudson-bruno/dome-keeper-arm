# Development environment

The project is built directly in Arch Linux on WSL, without Docker, and only this has
been tested. Scripts must run there: use `pacman` package names in instructions and do
not assume `apt`.

```
sudo pacman -S --needed python python-numpy ffmpeg clang lld git
```

On Windows, `convert.bat` fetches a fixed version of uv, and that the versions of Python, numpy
and ffmpeg named in `tools/convert.py`. The same works on Linux without the first three
packages: `uv run tools/convert.py`. Only `tools/package.sh` and `tools/memtrim/build.sh`
need Linux; players get their result in the release zip.

Another Linux should work when it has these packages. Many still have an older Python;
the converter checks this first and says so.

| Package | Needed for |
| --- | --- |
| `python` 3.14 or newer | The converter (zstd is in its standard library) |
| `python-numpy` | Sound effects and textures |
| `ffmpeg` with libvorbis and libwebp | Sound and pictures; set `FFMPEG` to use another one |
| `clang`, `lld` | `tools/memtrim/build.sh`, which builds for ARM64 without device headers |
| `git` | Getting the project, and `tools/package.sh`, which packs only committed files |

The same game file, settings and ffmpeg version give the same output, byte for
byte. Another ffmpeg version may encode the sound differently, and another maths library may
round a few samples of the sound effects differently by one step.

## Two targets, one converter

`TARGET=hy320` is needed for both `tools/convert.sh` and `tools/memtrim/build.sh`. Without
it, the result must not change when only HY320 parts are edited. Convert once with `main`
and once with your branch, and compare the two files with `cmp`.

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
