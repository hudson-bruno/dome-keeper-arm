#!/bin/bash
# Stops when the repository tracks a file that could hold game content. Only the kinds of files listed here belong in it;
# this cannot see game code pasted into a text file, so read every change as well.
set -euo pipefail
cd "$(dirname "$0")/.."
allowed='\.(md|txt|py|sh|c|gd|json|toml|yml|ver|bat|html|js|mjs|xml)$|^(LICENSE|\.editorconfig|\.gitattributes|\.gitignore)$'
bad=0
while IFS= read -r -d '' file; do
  if ! [[ "$file" =~ $allowed ]]; then echo "not an allowed kind of file: $file"; bad=1; fi
  if [ "$(git cat-file -s ":$file")" -gt 100000 ]; then echo "larger than 100 kB: $file"; bad=1; fi
  if [ "$(git show ":$file" | tr -d '\000' | wc -c)" != "$(git cat-file -s ":$file")" ]; then echo "binary file: $file"; bad=1; fi
done < <(git ls-files -z)
[ "$bad" = 0 ] && echo "content check: only allowed files"
exit "$bad"
