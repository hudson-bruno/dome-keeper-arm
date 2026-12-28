#!/bin/bash
# Makes the zip for PortMaster devices from port/, with the memory library already built. Usage: package.sh [output.zip]
# It holds only our own files: the build stops when anything else is in port/. Needs git, clang, lld and python3.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(realpath -m "${1:-build/domekeeper.zip}")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
tools/check_content.sh
mkdir -p "$(dirname "$out")"
git archive HEAD port | tar -x -C "$work" # only what is committed, so a converted game in the folder cannot get in
TARGET=r36s tools/memtrim/build.sh "$work/port/domekeeper/memtrim.so"
rm -f "$out"
python3 - "$work/port" "$out" <<'PY'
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
