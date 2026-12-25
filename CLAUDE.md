# Project rules

- Write everything in this repository in English: code, comments, documentation,
  commit messages, issues and pull requests.
- Never commit game files, or anything extracted or decompiled from them. Keep
  local copies in `game/` and generated files in `build/`.
- Patches should carry only the changes and as little original game code as
  possible.
- Treat the user's Steam installation as read-only. Work on a copy.
- The R36S is the primary target. Support for the HY320 must not make the R36S
  port worse.
- In `docs/targets.md`, mark whether a fact was measured on the real device or
  comes from a published source.
- Build directly in the existing Arch Linux WSL distribution, not in Ubuntu. See
  `docs/development.md`.
