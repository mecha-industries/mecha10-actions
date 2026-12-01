#!/usr/bin/env bash
# drain-changelog.sh <version> [changelog-path] [notes-out-path]
#
# Shared, reconciled copy of the changelog "drain" step that used to be duplicated
# byte-for-byte (code, excluding header comments) across mecha10-dashboard's
# scripts/drain-changelog.sh, mecha10-assets' scripts/drain-changelog.sh, mecha10-rl's
# scripts/release/drain-changelog.sh, and mecha10-e2e's scripts/release/drain-changelog.sh.
# mecha10-rl's own copy documented the duplication outright: "Adapted verbatim from
# mecha10-dashboard's own scripts/drain-changelog.sh - only the header comment differs."
# This is that script, bundled once, invoked off disk via GITHUB_ACTION_PATH by this
# directory's action.yml - same pattern as this repo's notify-slack action.
#
# Each caller treats its own repo as a single release unit with one root CHANGELOG.md and no
# fragment-file (.changes/*.md) indirection: PR authors hand-write their entry directly under
# `## [Unreleased]` in the same PR that makes the change; this script just moves whatever
# accumulated there into a new dated section.
#
# What it does, in order:
#   1. Extract everything between `## [Unreleased]` and the next `## [` header (or EOF) in
#      `changelog-path` (default CHANGELOG.md) verbatim, including structural blank lines -
#      as a single simple awk state machine with no pseudo-local-variable footguns; trimming
#      happens afterwards with sed, not in this pass.
#   2. Trim leading/trailing blank lines from that raw body - this becomes both the drained
#      changelog body and (separately, once more below) the release-notes content.
#   3. Rebuild the changelog, replacing the "## [Unreleased]" ... <next header> span with
#      "## [Unreleased]" (now bare) followed by a new `## [<version>] - <today>` section
#      directly below it, containing that trimmed body.
#   4. Write the trimmed content (or a placeholder if empty) to `notes-out-path` (default
#      /tmp/release-notes.md) for the workflow's later `gh release create --notes-file` step.
#
# Refuses (exits 1) if `## [Unreleased]` isn't found at all.
set -euo pipefail

VERSION="${1:-}"
CHANGELOG_PATH="${2:-CHANGELOG.md}"
NOTES_PATH="${3:-/tmp/release-notes.md}"
LOG_PREFIX="[drain-changelog]"

if [[ -z "$VERSION" ]]; then
  echo "Usage: $0 <version> [changelog-path] [notes-out-path]" >&2
  exit 1
fi

if [[ ! -f "$CHANGELOG_PATH" ]]; then
  echo "${LOG_PREFIX} ERROR: ${CHANGELOG_PATH} not found" >&2
  exit 1
fi

if ! grep -qF '## [Unreleased]' "$CHANGELOG_PATH"; then
  echo "${LOG_PREFIX} ERROR: no '## [Unreleased]' section found in ${CHANGELOG_PATH}" >&2
  exit 1
fi

TODAY="$(date +%Y-%m-%d)"
HEADER="## [${VERSION}] - ${TODAY}"

RAW_BODY_PATH="$(mktemp)"
awk '
  /^## \[Unreleased\]/ { in_unreleased = 1; next }
  in_unreleased && /^## \[/ { in_unreleased = 0 }
  in_unreleased { print }
' "$CHANGELOG_PATH" > "$RAW_BODY_PATH"

sed -e '/./,$!d' -e ':a' -e '/^\n*$/{$d;N;ba' -e '}' "$RAW_BODY_PATH" > "${RAW_BODY_PATH}.trimmed"
BODY="$(cat "${RAW_BODY_PATH}.trimmed")"
rm -f "$RAW_BODY_PATH" "${RAW_BODY_PATH}.trimmed"

awk -v header="$HEADER" -v body="$BODY" '
  /^## \[Unreleased\]/ {
    print
    print ""
    print header
    if (body != "") {
      print ""
      print body
    }
    in_unreleased = 1
    next
  }
  in_unreleased && /^## \[/ {
    in_unreleased = 0
    print ""
    print
    next
  }
  in_unreleased { next }
  { print }
' "$CHANGELOG_PATH" > "${CHANGELOG_PATH}.tmp"

mv "${CHANGELOG_PATH}.tmp" "$CHANGELOG_PATH"

if [[ -n "$BODY" ]]; then
  printf '%s\n' "$BODY" > "$NOTES_PATH"
else
  echo "_No changelog entries were added for this release._" > "$NOTES_PATH"
  echo "${LOG_PREFIX} No Unreleased content found — wrote placeholder release notes"
fi

echo "${LOG_PREFIX} Drained Unreleased into ${HEADER} in ${CHANGELOG_PATH}; notes written to ${NOTES_PATH}"
