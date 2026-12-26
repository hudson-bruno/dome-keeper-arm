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
