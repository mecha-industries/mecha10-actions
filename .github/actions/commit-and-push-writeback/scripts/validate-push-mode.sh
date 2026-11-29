#!/usr/bin/env bash
set -euo pipefail

push_mode="${1:-}"

if [ "$push_mode" != "direct" ] && [ "$push_mode" != "pr" ]; then
  echo "::error::push-mode must be 'direct' or 'pr', got '${push_mode}'" >&2
  exit 1
fi
