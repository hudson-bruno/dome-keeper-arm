#!/bin/bash
# Stops with the reason when this repository cannot publish yet. Usage: can_publish.sh [version], for example v1.0.0; without one it checks only for the web page.
# Asks GitHub each time, because a run that is started again still carries the old facts. Needs GH_TOKEN with "contents: read" and "pages: read".
set -euo pipefail
cd "$(dirname "$0")/../.."
stop() { echo "::error::$1"; echo "Not published: $1" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; exit 1; }
repo=$(gh api "repos/$GITHUB_REPOSITORY" --jq .full_name)
site="https://github.com/$repo"

[ "$GITHUB_REF" = refs/heads/main ] || stop "Start this workflow on the branch main, not on $GITHUB_REF."
[ "${repo#*/}" = dome-keeper-arm ] || stop "The repository is called ${repo#*/}, but the links in it need the name dome-keeper-arm. Rename it at $site/settings, then start the workflow again."
[ "$(gh api "repos/$repo" --jq .private)" = false ] || stop "The repository is private. Make it public at $site/settings (Danger Zone, Change visibility), then start the workflow again."
pages=$(gh api "repos/$repo/pages" --jq .build_type 2>&1) || true
if [ "$pages" != workflow ]; then
  echo "GitHub's answer about Pages: $pages"
  stop "GitHub Pages is not set up. Choose \"GitHub Actions\" as the source at $site/settings/pages, then start the workflow again."
fi

if [ $# -gt 0 ]; then
  [[ "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "The version has to look like v1.0.0."
  [ -s "docs/releases/$1.md" ] || stop "There are no release notes: docs/releases/$1.md is missing."
  # Lists the tags that begin with this version; an error stops the script, so that it is never taken for "no such tag".
  tags=$(gh api "repos/$repo/git/matching-refs/tags/$1" --jq '.[].ref')
  if grep -qxF "refs/tags/$1" <<< "$tags"; then
    stop "The tag $1 exists already, so this version is out or was started by hand. See $site/releases. To renew only the web page, use the workflow \"Web page\"."
  fi
fi
echo "ready to publish"
