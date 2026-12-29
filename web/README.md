# Web page (prototype)

A page that converts the player's own `domekeeper.pck` in the browser and gives back a zip
with the whole port folder for the R36S and other PortMaster devices. Nothing is uploaded:
the page only reads its own files, and the conversion runs on the player's computer. It is
not published yet.

It runs the same Python files as `tools/convert.py`, with
[Pyodide](https://pyodide.org) (Python for the browser) and
[ffmpeg.wasm](https://github.com/ffmpegwasm/ffmpeg.wasm):

- `main.js`: the page. It starts up to four workers, gives out the sounds and pictures, and
  lets one worker write the finished file.
- `worker.js`: one worker, with Python and ffmpeg. The loops over every sound sample are in
  JavaScript, because they are slow in Python.
- `bridge.py`: replaces what a browser does not have (other programs, processes). The
  rest of `tools/` and `patches/` is used unchanged.
- `build.py`: puts the page together in `build/site`.
- `smoke.mjs`: opens the finished page without the game and checks that it loads, refuses other files, and saves and removes the zip.
- `measure.mjs`, `compare.py`: convert a real file in a hidden Chrome, Edge or Firefox on Windows, and
  compare the result with that of `tools/convert.py`.

## Try it

Needs Node.js, Python and Git. The memory library is built once, on Linux or in WSL, with clang and lld:

```
tools/memtrim/build.sh build/memtrim.so
```

Then, on any system:

```
cd web
npm ci
python build.py --serve
```

Then open <http://localhost:8000>. Add `?workers=2` to use fewer processor cores.

## Measured

Dome Keeper v5.0.8.25 (1.25 GB) on a Ryzen 9 7900X3D, 2026-12-28, at low priority and
limited to the given number of processor cores. One run each.

| | Cores and workers | Time | Most memory, all browser processes |
| --- | --- | --- | --- |
| `tools/convert.py` on Windows | 4 | 104 s | not measured |
| Chrome | 4 | 92 s | 2.3 GB |
| Chrome, with `--fast-start` | 4 | 102 s | 2.6 GB |
| Edge | 4 | 99 s | 2.5 GB |
| Firefox (Playwright's build) | 4 | 116 s | 3.4 GB |
| Chrome | 2 | 182 s | 2.1 GB |
| Firefox (Playwright's build) | 2 | 215 s | 2.3 GB |

All but the marked row are from before `--fast-start` was added. These are cores of a fast processor; an old laptop takes longer. The page uses four workers with at least 8
threads and 8 GB of memory, else two. It downloads about 50 MB, less when the server compresses it. The zip has 168 MB.

Chrome and Firefox make the same game file, byte for byte (checked before `--fast-start`). Compared with the
file from `tools/convert.py`, with `--fast-start` in both, 12555 of 12775 files in it are identical. The others are:

- 143 Ogg sounds, because the ffmpeg version is another one. In the 36 that were checked, the
  length is the same and the distance to the original sound is equal within 0.01 dB.
- 76 sound effects, because of rounding. The difference is at least 51 dB below the sound.
- The boot picture, with the same pixels.

On 2026-12-28 a game file made by the page in Chrome ran on the owner's R36S: the title, a new run, the upgrades
menu and a continued run. A script played these; nobody has played a long run with it by hand. The zip itself was
not unpacked and started from the ports menu there. Its other files are the same as in `port/`.

## Missing

- The HY320 and the settings of `tools/convert.py`.
- Tests in Safari, in a normal Firefox and on a computer that is really slow or has little memory.

## Publishing

The workflow [Web page](../.github/workflows/pages.yml) puts the page on GitHub Pages. It only runs by hand, and does
nothing while the repository is private.

1. Make the repository public.
2. Under Settings, Pages, choose "GitHub Actions" as the source.
3. Under Actions, Web page, choose "Run workflow". Do the same after a change that players should get.
   The workflow has not run yet, so check the first page that it makes.

The page distributes other people's programs, so it has to follow their licences. `licenses.html` names them. ffmpeg.wasm
is under the GPL, version 2 or later: `build.py --sources` puts its complete source code, about 95 MB, and the licence next
to the page. The workflow does that; never put a site online that was made without it.

The look is our own: a dark palette, pixel corners drawn with CSS, two small icons drawn for this page, and the
freely licensed font [Pixelify Sans](https://github.com/eifetx/Pixelify-Sans) for the headings, which `build.py` copies
with its licence into `fonts/`. The font joins "fi" into one shape that reads as an A, so the page turns ligatures off. Nothing in it is taken from the game, and it has to stay that way.

For a new version of ffmpeg.wasm, change `package.json` and `FFMPEG_WASM` in `build.py` together. For a new version of
Pyodide, also change the links in `licenses.html`.
