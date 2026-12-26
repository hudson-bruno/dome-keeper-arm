# Patches

Edit instructions that the converter applies to the player's own copy. Do not
put game code here, not even as context lines in a diff.

- `monster_edits.py`: the monsters' step with less work and the same behaviour.
- `map_edits.py`: large maps are made faster and stay the same.

They change compiled scripts through `tools/script_edits.py`. A place in a script
is named by a few identifiers or by a checksum of its tokens. The conversion stops
when a place is not found exactly as often as expected.
