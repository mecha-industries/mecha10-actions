#!/usr/bin/env bash
set -euo pipefail

MECHA10_URL="https://github.com/mecha-industries/mecha10.git"

usage() {
  echo "usage: setup-private-git.sh <add|remove> (token via PRIVATE_GIT_TOKEN env var)" >&2
  exit 2
}

cmd="${1:-}"
case "$cmd" in
  add)
    token="${PRIVATE_GIT_TOKEN:-}"
    if [ -z "$token" ]; then
      echo "setup-private-git: refusing to configure git auth with an empty token" >&2
      exit 1
    fi
    echo "::add-mask::$token"
    git config --global "url.https://x-access-token:${token}@github.com/mecha-industries/mecha10.git.insteadOf" "$MECHA10_URL"
    ;;
  remove)
    keys=$(git config --global --get-regexp '^url\..*mecha-industries/mecha10\.git\.insteadof$' 2>/dev/null | cut -d' ' -f1 || true)
    if [ -n "$keys" ]; then
      while IFS= read -r key; do
        [ -n "$key" ] && git config --global --unset-all "$key"
      done <<< "$keys"
    fi
    ;;
  *)
    usage
    ;;
esac
