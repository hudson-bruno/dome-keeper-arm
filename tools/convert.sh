#!/bin/bash
# Bring your own game: convert your own Steam domekeeper.pck. Usage: convert.sh <domekeeper.pck> <output.pck>
# Needs: python >= 3.14 (zstd in the standard library), a C compiler, ffmpeg with libvorbis and libwebp (or set FFMPEG).
# TARGET=hy320 makes the file for the HY320 projector (see port-hy320/README.md); without it, for the R36S and other PortMaster devices.
# HALF_TEXTURES=0 keeps full-size textures, FREE_MAPS=0 keeps the maps as they are,
# EFFECTS=0 leaves out the preparation of all effects at the first start (about 3 minutes, then the game no longer stops for them),
# FAST_START=0 leaves the game's start as it is, which takes longer (already so with TARGET=hy320, where it is not tested yet),
# LIGHT_FOG=0 keeps the game's own way to draw fog, LEAN=0 leaves the monsters' and the map maker's scripts as they are,
# SCREEN_4X3=0 keeps the boot picture for wide screens (already so with TARGET=hy320),
# LATIN_ONLY=0 keeps the Chinese, Japanese and Korean fonts (37 MB more memory), DIAGNOSTIC=1 prints memory use.
set -euo pipefail
T=$(cd "$(dirname "$0")" && pwd); in=$1; out=$2; cache=${CACHE:-$out.audio}
opt=()
case ${TARGET:-r36s} in
  r36s) ;;
  hy320) opt+=(--hy320); LIGHT_FOG=0; SCREEN_4X3=${SCREEN_4X3:-0}; FAST_START=${FAST_START:-0} ;;
  *) echo "unknown TARGET: $TARGET (r36s or hy320)" >&2; exit 1 ;;
esac
python3 "$T/patch_pck.py" --check "$in"
mkdir -p "$T/../build"
${CC:-cc} -O2 -o "$T/../build/ima" "$T/ima.c" -lm
${CC:-cc} -O2 -shared -fPIC -o "$T/../build/halve.so" "$T/halve.c"
python3 "$T/audio.py" "$in" "$cache" low
if [ "${LEAN:-1}" = 1 ]; then opt+=(--lean-monsters --near-borders); fi
if [ "${LIGHT_FOG:-1}" = 1 ]; then opt+=(--lighter-fog); fi
if [ "${EFFECTS:-1}" = 1 ]; then opt+=(--prepare-effects); fi
if [ "${FAST_START:-1}" = 1 ]; then opt+=(--fast-start); fi
if [ "${HALF_TEXTURES:-1}" = 1 ]; then opt+=(--half-textures); fi
if [ "${FREE_MAPS:-1}" = 1 ]; then opt+=(--free-maps); fi
if [ "${LATIN_ONLY:-1}" = 1 ]; then opt+=(--latin-only); fi
if [ "${SCREEN_4X3:-1}" = 1 ]; then opt+=(--screen-4x3); fi
if [ "${DIAGNOSTIC:-0}" = 1 ]; then opt+=(--diagnostic); fi
python3 "$T/patch_pck.py" "$in" "$out" --audio "$cache" "${opt[@]}"
