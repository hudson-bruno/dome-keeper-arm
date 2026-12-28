#!/bin/bash
# Makes the zip for players: the converter, and the port folders with the memory library already built. Usage: package.sh [output.zip]
# It holds only our own files, as committed: a converted game in the folder cannot get in. Needs git, clang, lld and python3.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(realpath -m "${1:-build/dome-keeper-port.zip}")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
tools/check_content.sh
mkdir -p "$(dirname "$out")"
git archive HEAD convert.bat LICENSE README.md docs patches port port-hy320 tools | tar -x -C "$work"
TARGET=r36s tools/memtrim/build.sh "$work/port/domekeeper/memtrim.so"
TARGET=hy320 tools/memtrim/build.sh "$work/port-hy320/domekeeper/memtrim.so"
rm -f "$out"
python3 - "$work" "$out" <<'PY'
import os, sys, zipfile
src, out = sys.argv[1:]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for folder, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(folder, name)
            z.write(path, os.path.relpath(path, src))
PY
echo "wrote $out"
