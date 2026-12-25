#!/usr/bin/env bash
set -uo pipefail

rustup default stable --force-non-host >/dev/null 2>&1 || true

if [ -z "${CARGO_INCREMENTAL+set}" ]; then
  echo "CARGO_INCREMENTAL=0" >> "$GITHUB_ENV"
fi

if ! command -v cargo >/dev/null 2>&1; then
  cargo_home="${CARGO_HOME:-$HOME/.cargo}"
  echo "$cargo_home/bin" >> "$GITHUB_PATH"
fi

exit 0
