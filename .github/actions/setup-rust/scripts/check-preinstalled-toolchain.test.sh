#!/usr/bin/env bash
# Smoke tests for check-preinstalled-toolchain.sh. Stubs rustup/rustc as fake PATH entries so
# this runs with no real Rust toolchain present.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/check-preinstalled-toolchain.sh"

fail=0

assert_eq() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" != "$expected" ]]; then
    echo "FAIL: $msg"
    echo "  expected: $expected"
    echo "  got:      $actual"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

make_stub_bin() {
  # $1: directory to create a stub rustup/rustc pair in.
  # $2: rustup behavior - "ok", "missing", or "erroring".
  # $3: space-separated installed components (host-suffixed), used when rustup behavior is "ok".
  # $4: space-separated installed targets, used when rustup behavior is "ok".
  local dir="$1" mode="$2" components="$3" targets="$4"
  mkdir -p "$dir"

  if [[ "$mode" == "missing" ]]; then
    return
  fi

  cat > "$dir/rustc" <<'EOF'
#!/usr/bin/env bash
echo "rustc 1.90.0 (stub)"
EOF
  chmod +x "$dir/rustc"

  if [[ "$mode" == "erroring" ]]; then
    cat > "$dir/rustup" <<'EOF'
#!/usr/bin/env bash
echo "stub rustup: simulated failure for: $*" >&2
exit 1
EOF
    chmod +x "$dir/rustup"
    return
  fi

  cat > "$dir/rustup" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "toolchain list")
    echo "stable-x86_64-unknown-linux-gnu (default)"
    ;;
  "component list")
    for c in $components; do echo "\$c"; done
    ;;
  "target list")
    for t in $targets; do echo "\$t"; done
    ;;
  *)
    echo "stub rustup: unhandled args: \$*" >&2
    exit 1
    ;;
esac
EOF
  chmod +x "$dir/rustup"
}

run_script() {
  local bin_dir="$1" components="$2" targets="$3" output_file="$4"
  PATH="$bin_dir:$PATH" COMPONENTS="$components" TARGETS="$targets" GITHUB_OUTPUT="$output_file" \
    bash "$script"
}

read_decision() {
  sed -n 's/^decision=//p' "$1" | tail -1
}

# Case 1: everything requested is already installed - comma-separated.
bin1="$work_dir/bin1"
make_stub_bin "$bin1" ok \
  "rustfmt-x86_64-unknown-linux-gnu clippy-x86_64-unknown-linux-gnu" \
  "x86_64-unknown-linux-gnu aarch64-unknown-linux-gnu"
out1="$work_dir/out1"
run_script "$bin1" "rustfmt,clippy" "aarch64-unknown-linux-gnu" "$out1"
assert_eq "$(read_decision "$out1")" "preinstalled" "all requested components/targets present -> preinstalled"

# Case 2: a requested component is missing.
bin2="$work_dir/bin2"
make_stub_bin "$bin2" ok "rustfmt-x86_64-unknown-linux-gnu" ""
out2="$work_dir/out2"
run_script "$bin2" "rustfmt,clippy" "" "$out2"
assert_eq "$(read_decision "$out2")" "dtolnay" "missing component -> dtolnay"

# Case 3: a requested target is missing.
bin3="$work_dir/bin3"
make_stub_bin "$bin3" ok "" "x86_64-unknown-linux-gnu"
out3="$work_dir/out3"
run_script "$bin3" "" "aarch64-unknown-linux-gnu" "$out3"
assert_eq "$(read_decision "$out3")" "dtolnay" "missing target -> dtolnay"

# Case 4: no rustup on PATH at all.
bin4="$work_dir/bin4"
make_stub_bin "$bin4" missing "" ""
out4="$work_dir/out4"
run_script "$bin4" "rustfmt" "" "$out4"
assert_eq "$(read_decision "$out4")" "dtolnay" "no rustup -> dtolnay"

# Case 5: rustup itself errors on every call.
bin5="$work_dir/bin5"
make_stub_bin "$bin5" erroring "" ""
out5="$work_dir/out5"
run_script "$bin5" "rustfmt" "" "$out5"
assert_eq "$(read_decision "$out5")" "dtolnay" "rustup erroring -> dtolnay"

# Case 6: multiple separators (commas and whitespace mixed) for both components and targets.
bin6="$work_dir/bin6"
make_stub_bin "$bin6" ok \
  "rustfmt-x86_64-unknown-linux-gnu clippy-x86_64-unknown-linux-gnu" \
  "x86_64-unknown-linux-gnu aarch64-unknown-linux-gnu wasm32-unknown-unknown"
out6="$work_dir/out6"
run_script "$bin6" "  rustfmt, clippy  " $'aarch64-unknown-linux-gnu,\twasm32-unknown-unknown' "$out6"
assert_eq "$(read_decision "$out6")" "preinstalled" "comma+whitespace-separated lists -> preinstalled"

# Case 7: llvm-tools-preview naming - rustup lists it as llvm-tools-<host>, not
# llvm-tools-preview-<host>.
bin7="$work_dir/bin7"
make_stub_bin "$bin7" ok "llvm-tools-x86_64-unknown-linux-gnu" ""
out7="$work_dir/out7"
run_script "$bin7" "llvm-tools-preview" "" "$out7"
assert_eq "$(read_decision "$out7")" "preinstalled" "llvm-tools-preview maps to rustup's llvm-tools-<host> -> preinstalled"

# Case 8: llvm-tools-preview requested but rustup only has the old literal name - must not match.
bin8="$work_dir/bin8"
make_stub_bin "$bin8" ok "llvm-tools-preview-x86_64-unknown-linux-gnu" ""
out8="$work_dir/out8"
run_script "$bin8" "llvm-tools-preview" "" "$out8"
assert_eq "$(read_decision "$out8")" "dtolnay" "llvm-tools-preview not satisfied by a literal llvm-tools-preview-<host> component -> dtolnay"

if [[ "$fail" -eq 0 ]]; then
  echo "All check-preinstalled-toolchain.sh tests passed."
else
  echo "Some check-preinstalled-toolchain.sh tests FAILED."
fi
exit "$fail"
