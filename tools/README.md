# Tools

The converter and its helper scripts. They read the player's own copy and must
not embed game content.

- `convert.sh`: the command for players. Its settings are at the top of the file.
- `patch_pck.py`: checks the version of the game file and writes the converted one.
- `script_edits.py`: small edits inside compiled scripts, used by `patches/`.
- `audio.py`, `ima.c`: smaller sound files. `ctex.py`, `halve.c`,
  `half_textures.json`: smaller textures.
- `effects.py`: finds every effect in the player's copy that needs a shader, for the
  preparation at the first start (`stubs/PortEffects.gd`).
- `bake_shaders.py`, `fast_shaders.py`, `gdres.py`, `pck.py`: shaders and file formats.
- `stubs/`: our own scripts that the converter adds to the game, and offline
  replacements for the online services.
- `memtrim/`: a small library that gives unused memory back and lets the game draw
  on a second processor core. `build.sh` builds it.
