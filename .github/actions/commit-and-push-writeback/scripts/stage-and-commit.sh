#!/usr/bin/env bash
set -euo pipefail

git add -- $WRITEBACK_PATHS

if git diff --cached --quiet; then
  echo "No change to commit, nothing to push"
  exit 3
fi

git commit -m "$WRITEBACK_COMMIT_MESSAGE"
