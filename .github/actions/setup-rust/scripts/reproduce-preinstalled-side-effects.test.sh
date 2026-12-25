#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/reproduce-preinstalled-side-effects.sh"
bash_bin="$(command -v bash)"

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

make_rustup_stub() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/rustup" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$dir/rustup"
}

make_cargo_stub() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/cargo" <<'EOF'
#!/usr/bin/env bash
echo "cargo 1.90.0 (stub)"
EOF
  chmod +x "$dir/cargo"
}

make_sccache_stub() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/sccache" <<'EOF'
#!/usr/bin/env bash
echo "sccache 0.23.0 (stub)"
EOF
  chmod +x "$dir/sccache"
}

run_script() {
  local path="$1" cargo_home="$2" cargo_incremental="${3-}" env_file="$4" path_file="$5"
  : > "$env_file"
  : > "$path_file"
  if [[ -n "$cargo_incremental" ]]; then
    PATH="$path" CARGO_HOME="$cargo_home" CARGO_INCREMENTAL="$cargo_incremental" \
      GITHUB_ENV="$env_file" GITHUB_PATH="$path_file" HOME="$work_dir/home" "$bash_bin" "$script"
  else
    PATH="$path" CARGO_HOME="$cargo_home" \
      GITHUB_ENV="$env_file" GITHUB_PATH="$path_file" HOME="$work_dir/home" "$bash_bin" "$script"
  fi
}

rustup_dir="$work_dir/rustup-bin"
make_rustup_stub "$rustup_dir"

cargo_home1="$work_dir/cargo-home-1"
cargo_bin1="$cargo_home1/bin"
make_cargo_stub "$cargo_bin1"
env1="$work_dir/env1" path1="$work_dir/path1"
run_script "$cargo_bin1:$rustup_dir" "$cargo_home1" "" "$env1" "$path1"
assert_eq "$(cat "$path1")" "" "cargo already on PATH -> GITHUB_PATH untouched"

cargo_home3="$work_dir/cargo-home-3"
cargo_bin3="$cargo_home3/bin"
make_cargo_stub "$cargo_bin3"
env3="$work_dir/env3" path3="$work_dir/path3"
run_script "$rustup_dir" "$cargo_home3" "" "$env3" "$path3"
assert_eq "$(cat "$path3")" "$cargo_home3/bin" "cargo not on PATH -> cargo_home/bin appended to GITHUB_PATH"

cargo_home4="$work_dir/cargo-home-4"
cargo_bin4="$cargo_home4/bin"
make_cargo_stub "$cargo_bin4"
env4="$work_dir/env4" path4="$work_dir/path4"
run_script "$cargo_bin4:$rustup_dir" "$cargo_home4" "1" "$env4" "$path4"
assert_eq "$(cat "$env4")" "" "CARGO_INCREMENTAL already set -> not overwritten"

cargo_home5="$work_dir/cargo-home-5"
cargo_bin5="$cargo_home5/bin"
make_cargo_stub "$cargo_bin5"
env5="$work_dir/env5" path5="$work_dir/path5"
run_script "$cargo_bin5:$rustup_dir" "$cargo_home5" "" "$env5" "$path5"
assert_eq "$(cat "$env5")" "CARGO_INCREMENTAL=0" "CARGO_INCREMENTAL unset -> written as 0"

sccache_dir="$work_dir/sccache-newer-bin"
make_sccache_stub "$sccache_dir"
cargo_home6="$work_dir/cargo-home-6"
cargo_bin6="$cargo_home6/bin"
make_cargo_stub "$cargo_bin6"
env6="$work_dir/env6" path6="$work_dir/path6"
bug_path="$sccache_dir:$cargo_bin6:$rustup_dir"
run_script "$bug_path" "$cargo_home6" "" "$env6" "$path6"
assert_eq "$(cat "$path6")" "" "sccache dir already first on PATH, cargo resolves -> GITHUB_PATH untouched so sccache stays first"

if [[ "$fail" -eq 0 ]]; then
  echo "All reproduce-preinstalled-side-effects.sh tests passed."
else
  echo "Some reproduce-preinstalled-side-effects.sh tests FAILED."
fi
exit "$fail"
