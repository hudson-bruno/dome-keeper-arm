# Project rules

- Write everything in this repository in English: code, comments, documentation,
  commit messages, issues and pull requests.
- Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for
  commit messages and pull request titles, for example `fix: keep the last save`.
- This is a bring-your-own-game port. The deliverable is a converter that each
  player runs on their own Steam copy, never a converted game.
- Never commit game content, original or modified: assets, resources, text,
  screenshots, or extracted or decompiled code. This also applies to test
  fixtures, issues, pull requests, releases and CI artifacts. Git history keeps
  deleted files, so check before you commit.
- Keep local copies of the game in `game/` and generated files in `build/`.
- Patches must not contain game code, including the context lines of a diff.
  Allowed: our own code, resource paths, identifiers, checksums and edit
  instructions applied to the player's copy at run time.
- The converter must do every change from the original files, with no manual
  step, and stop with a clear message on a game version it does not know.
- Treat the user's Steam installation as read-only. Work on a copy.
- The R36S is the primary target. Support for the HY320 must not make the R36S
  port worse.
- In `docs/targets.md`, mark whether a fact was measured on the real device or
  comes from a published source.
- Players convert on Windows without WSL or a compiler, so the converter must run
  there and on Linux alike. Build everything else directly in the existing Arch Linux
  WSL distribution, not in Ubuntu. See `docs/development.md`.
