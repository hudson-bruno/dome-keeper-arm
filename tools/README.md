# Tools

The converter and its helper scripts. They read the player's own copy and must
not embed game content.

- `convert.py`: the converter, started by `convert.bat` on Windows and `convert.sh` on Linux.
  Its settings are at the top of the file.
- `patch_pck.py`: checks the version of the game file and writes the converted one.
- `script_edits.py`: small edits inside compiled scripts, used by `patches/`.
- `audio.py`, `ima.py`: smaller sound files. `ctex.py`,
  `half_textures.json`: smaller textures.
- `effects.py`: finds every effect in the player's copy that needs a shader, for the
  preparation at the first start (`stubs/PortEffects.gd`).
- `fast_start.py`, `start_files.json`: a shorter way to the title (`stubs/PortEarly.gd`,
  `stubs/PortTitle.gd`).
- `bake_shaders.py`, `fast_shaders.py`, `gdres.py`, `pck.py`: shaders and file formats.
- `hy320.py`: what the converter does differently with `TARGET=hy320`. The scripts for that
  target are in `stubs/hy320/`. A file there is used instead of the one with the same name
  in `stubs/`, so a fix in one of the two may be needed in the other as well.
- `stubs/`: our own scripts that the converter adds to the game, and offline
  replacements for the online services.
- `memtrim/`: a small library that gives unused memory back and lets the game draw
  on a second processor core. `build.sh` builds it; with `TARGET=hy320` it adds
  `memtrim/hy320/` and the parts marked `HY320`.
- `package.sh`: makes the zip for players, without the game.
- `check_content.sh`: stops when the repository holds a kind of file that does not belong in it.
