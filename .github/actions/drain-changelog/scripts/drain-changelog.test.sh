#!/usr/bin/env bash
# drain-changelog.test.sh — smoke tests for the bundled drain-changelog.sh, reused from the
# shape of the "Smoke-test drain-changelog.sh" step mecha10-dashboard/mecha10-rl/mecha10-e2e
# each ran against their own (byte-identical) copy before invoking it.
#
# Runs the real script against small fixture CHANGELOG.md files written to a scratch tmpdir
# (no mocking needed — the script only ever touches the paths it's given). Covers, in order:
#   1. real Unreleased content gets drained into a dated section and into the notes file,
#      with the following section left untouched, and with no stray blank line between the
#      bare "## [Unreleased]" and the new dated header.
#   2. an empty Unreleased section -> placeholder notes, no stray blank lines inserted.
#   3. an Unreleased section that's the very last thing in the file (EOF right after it, no
#      trailing "## [" header to stop at).
#   4. the missing-"## [Unreleased]" error path -> hard failure, file left untouched.
#
# Usage: .github/actions/drain-changelog/scripts/drain-changelog.test.sh
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/drain-changelog.sh"

fail=0

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    echo "FAIL: $msg"
    echo "  expected to contain: $needle"
    echo "  got: $haystack"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    echo "FAIL: $msg"
    echo "  expected NOT to contain: $needle"
    echo "  got: $haystack"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

assert_eq() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" != "$expected" ]]; then
    echo "FAIL: $msg"
    echo "  expected: $expected"
    echo "  got: $actual"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

changelog="$work_dir/changelog1.md"
notes="$work_dir/notes1.md"
cat > "$changelog" <<'EOF'
# Changelog

## [Unreleased]

### Added
- Add CHANGELOG.md + GitHub Release automation (LAB-5485)

## [0.1.0] - 2026-08-11
EOF

"$script" 1.0.0 "$changelog" "$notes"
out="$(cat "$changelog")"
assert_contains "$out" "## [Unreleased]" "scenario1: Unreleased header still present"
assert_contains "$out" "## [1.0.0] -" "scenario1: new dated section inserted"
assert_contains "$out" "Add CHANGELOG.md + GitHub Release automation" "scenario1: drained bullet lands in the new section"
assert_contains "$out" "## [0.1.0] - 2026-08-11" "scenario1: later section untouched"
notes_out="$(cat "$notes")"
assert_contains "$notes_out" "Add CHANGELOG.md + GitHub Release automation" "scenario1: release notes contain the drained bullet"

unreleased_block="$(grep -A2 -F '## [Unreleased]' "$changelog")"
assert_eq "$unreleased_block" "$(printf '## [Unreleased]\n\n## [1.0.0] - %s' "$(date +%Y-%m-%d)")" \
  "scenario1: no stray blank line between Unreleased and the new section"

changelog2="$work_dir/changelog2.md"
notes2="$work_dir/notes2.md"
cat > "$changelog2" <<'EOF'
# Changelog

## [Unreleased]

## [0.1.0] - 2026-08-11
EOF

"$script" 2.0.0 "$changelog2" "$notes2"
out2="$(cat "$changelog2")"
assert_contains "$out2" "## [2.0.0] -" "scenario2: new dated section inserted even when Unreleased was empty"
assert_not_contains "$out2" $'\n\n\n' "scenario2: no triple-blank-line artifact"
notes2_out="$(cat "$notes2")"
assert_contains "$notes2_out" "No changelog entries were added" "scenario2: placeholder release notes written"

changelog3="$work_dir/changelog3.md"
notes3="$work_dir/notes3.md"
cat > "$changelog3" <<'EOF'
# Changelog

## [Unreleased]

### Fixed
- Only entry, nothing after it
EOF

"$script" 3.0.0 "$changelog3" "$notes3"
out3="$(cat "$changelog3")"
assert_contains "$out3" "## [3.0.0] -" "scenario3: dated section inserted at EOF"
assert_contains "$out3" "Only entry, nothing after it" "scenario3: drained bullet preserved at EOF"

changelog4="$work_dir/changelog4.md"
notes4="$work_dir/notes4.md"
cat > "$changelog4" <<'EOF'
# Changelog

## [0.1.0] - 2026-01-01
EOF
original4="$(cat "$changelog4")"

set +e
err_out="$("$script" 1.0.0 "$changelog4" "$notes4" 2>&1)"
rc=$?
set -e
assert_eq "$rc" "1" "scenario4: missing Unreleased section exits non-zero"
assert_contains "$err_out" "Unreleased" "scenario4: error message mentions the missing section"
assert_eq "$(cat "$changelog4")" "$original4" "scenario4: changelog left untouched on error"

if [ "$fail" -ne 0 ]; then
  echo "Some drain-changelog.sh tests failed."
  exit 1
fi
echo "All drain-changelog.sh tests passed."
