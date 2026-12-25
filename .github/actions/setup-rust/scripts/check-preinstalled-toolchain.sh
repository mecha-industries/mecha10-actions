#!/usr/bin/env bash
set -uo pipefail

COMPONENTS="${COMPONENTS:-}"
TARGETS="${TARGETS:-}"

decide() {
  local decision="$1" reason="$2"
  echo "setup-rust: decision=$decision ($reason)"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    echo "decision=$decision" >> "$GITHUB_OUTPUT"
  fi
}

if ! command -v rustup >/dev/null 2>&1; then
  decide dtolnay "rustup not found on PATH"
  exit 0
fi

toolchain_list=$(rustup toolchain list 2>&1)
rc=$?
if [ $rc -ne 0 ]; then
  decide dtolnay "rustup toolchain list failed: $toolchain_list"
  exit 0
fi

default_line=$(grep -E '\((active, )?default\)' <<<"$toolchain_list" || true)
if [ -z "$default_line" ]; then
  decide dtolnay "no default rustup toolchain is set"
  exit 0
fi

if ! grep -qE '^stable(-|$)' <<<"$default_line"; then
  decide dtolnay "default toolchain is not stable: $default_line"
  exit 0
fi

host=$(sed -n 's/^stable-\([^ ]*\).*/\1/p' <<<"$default_line")
if [ -z "$host" ]; then
  decide dtolnay "could not determine host triple from: $default_line"
  exit 0
fi

if [ -n "$COMPONENTS" ]; then
  installed_components=$(rustup component list --toolchain stable --installed 2>&1)
  rc=$?
  if [ $rc -ne 0 ]; then
    decide dtolnay "rustup component list failed: $installed_components"
    exit 0
  fi
  for c in ${COMPONENTS//,/ }; do
    [ -z "$c" ] && continue
    name="$c"
    if [ "$c" = "llvm-tools-preview" ]; then
      name="llvm-tools"
    fi
    expected="${name}-${host}"
    if ! grep -qxF "$expected" <<<"$installed_components"; then
      decide dtolnay "missing component '$c' (expected '$expected' to be installed)"
      exit 0
    fi
  done
fi

if [ -n "$TARGETS" ]; then
  installed_targets=$(rustup target list --toolchain stable --installed 2>&1)
  rc=$?
  if [ $rc -ne 0 ]; then
    decide dtolnay "rustup target list failed: $installed_targets"
    exit 0
  fi
  for t in ${TARGETS//,/ }; do
    [ -z "$t" ] && continue
    if ! grep -qxF "$t" <<<"$installed_targets"; then
      decide dtolnay "missing target '$t'"
      exit 0
    fi
  done
fi

rustc_version=$(rustc --version 2>&1) || rustc_version="(rustc --version failed)"
decide preinstalled "host=$host, components and targets already installed, $rustc_version"
exit 0
