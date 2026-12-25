#!/usr/bin/env bash
# Decides whether the runner's image already has a usable rustup-managed stable toolchain with
# every requested component and target, so setup-rust/action.yml can skip dtolnay/rust-toolchain
# entirely on the arc-rust/arc-mecha10 images (which ship stable + rustfmt/clippy/llvm-tools +
# the musl target as part of the image build, rebuilt daily). Never fails: any missing piece or
# any error while checking falls through to "dtolnay", the same toolchain-install path taken
# today. Reads COMPONENTS/TARGETS (comma and/or whitespace separated, may be empty) from the
# environment and writes "decision=preinstalled" or "decision=dtolnay" to $GITHUB_OUTPUT (when
# set), plus a one-line human-readable reason to stdout.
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

default_line=$(grep -E '\(default\)' <<<"$toolchain_list" || true)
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
