#!/bin/bash
# Makes the zip for PortMaster devices from port/, with the memory library already built. Usage: package.sh [output.zip]
# It holds only our own files, never a converted game that is in the folder. Needs clang, lld and python3.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(realpath -m "${1:-build/domekeeper.zip}")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$(dirname "$out")"
if [ -e .git ]; then
  tools/check_content.sh
  git archive HEAD port | tar -x -C "$work" # only what is committed
else # downloaded without git: only the kinds of files that we have there
  find port \( -name conf -o -name save-copy -o -name runtimes \) -prune -o -type f \( -name '*.sh' -o -name '*.md' -o -name port.json \
    -o -name gameinfo.xml -o -name LICENSE.txt -o -name PUT_CONVERTED_PCK_HERE.txt \) -print0 | tar -c --null -T - | tar -x -C "$work"
fi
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
