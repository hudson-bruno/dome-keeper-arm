# Contributing

Reports from other devices are the most useful help. Use the forms under "Issues".

## The one strict rule

Never put game content into this repository, its issues, pull requests or releases:
no assets, text, screenshots, extracted or decompiled code, and no converted
file, not even a small part as a test. Git keeps deleted files, so check before you
commit. A pull request that has game content cannot be merged, and its branch has to
be deleted.

Allowed are our own code, resource paths, identifiers, checksums, and edit
instructions that the converter applies to the player's copy. `patches/README.md` shows
how to name a place in a script without quoting it.

## Changes

- Write in English and use
  [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/).
- The converter does every change from the original file, without a manual step, and
  stops with a clear message when something is not as expected.
- The R36S comes first: a change for another device must not make it worse there.
- Say what you measured, on which device, and what you did not test.
- Code written with an AI tool is fine when you understand it, have tested it and say so.

[docs/development.md](docs/development.md) lists the packages and what to test. Before you
open a pull request, run:

```
tools/check_content.sh
```

## A new version of the game

The converter knows game files by their checksum (`KNOWN` in `tools/patch_pck.py`). To
add a version, run `tools/patch_pck.py` with `--force` on a copy of the new file, repair
what no longer matches, test on a device and only then add the checksum.

## Releases

A tag such as `v1.0.0` makes a draft release on GitHub with the zip for players. Read it, try the
zip on a device and then publish it. `tools/package.sh` makes the same zip on your own computer:
the converter and the port folders with the memory library already built, without the game.
Attach only this file to a release.
