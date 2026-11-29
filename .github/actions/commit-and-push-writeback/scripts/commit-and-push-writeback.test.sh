#!/usr/bin/env bash
# Tests for the commit-and-push-writeback action's extracted scripts: the push-mode guard,
# the branch-name sanitizer used in `push-mode: pr`, and the shared stage-and-commit script
# used by both push-mode direct and pr. Does not open a PR or push to a real branch.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

fail=0

assert_eq() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" != "$expected" ]]; then
    echo "FAIL: $msg"
    echo "  expected: $expected"
    echo "  actual:   $actual"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

assert_status() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" -ne "$expected" ]]; then
    echo "FAIL: $msg (expected exit $expected, got $actual)"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

set +e
out="$("$script_dir/validate-push-mode.sh" "direct" 2>&1)"
status=$?
set -e
assert_status "$status" 0 "validate-push-mode accepts 'direct'"

set +e
out="$("$script_dir/validate-push-mode.sh" "pr" 2>&1)"
status=$?
set -e
assert_status "$status" 0 "validate-push-mode accepts 'pr'"

set +e
out="$("$script_dir/validate-push-mode.sh" "bogus" 2>&1)"
status=$?
set -e
assert_status "$status" 1 "validate-push-mode rejects an unknown value"
assert_eq "$([[ "$out" == *"push-mode must be 'direct' or 'pr'"* ]] && echo yes || echo no)" "yes" \
  "validate-push-mode's error names the two valid values"

set +e
out="$("$script_dir/validate-push-mode.sh" "" 2>&1)"
status=$?
set -e
assert_status "$status" 1 "validate-push-mode rejects an empty value"

assert_eq "$("$script_dir/sanitize-branch-component.sh" "main")" "main" \
  "sanitize-branch-component leaves a plain branch name untouched"
assert_eq "$("$script_dir/sanitize-branch-component.sh" "release/v1.2")" "release-v1.2" \
  "sanitize-branch-component replaces a slash with a dash"
assert_eq "$("$script_dir/sanitize-branch-component.sh" 'weird branch!@#')" "weird-branch---" \
  "sanitize-branch-component replaces spaces and symbols with dashes"

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
repo_dir="$work_dir/repo"
mkdir -p "$repo_dir"
(
  cd "$repo_dir"
  git init -q
  git config user.email "test@example.com"
  git config user.name "Test"
  echo "one" > file.txt
  git add file.txt
  git commit -q -m "initial"
)

(
  cd "$repo_dir"
  set +e
  env WRITEBACK_PATHS="file.txt" WRITEBACK_COMMIT_MESSAGE="writeback" "$script_dir/stage-and-commit.sh" >/tmp/stage-out-noop.txt 2>&1
  echo $? > /tmp/stage-status-noop.txt
  set -e
)
assert_status "$(cat /tmp/stage-status-noop.txt)" 3 "stage-and-commit exits 3 when there is nothing to commit"
assert_eq "$([[ "$(cat /tmp/stage-out-noop.txt)" == *"nothing to push"* ]] && echo yes || echo no)" "yes" \
  "stage-and-commit's no-op message mentions nothing to push"

(
  cd "$repo_dir"
  echo "two" >> file.txt
  set +e
  env WRITEBACK_PATHS="file.txt" WRITEBACK_COMMIT_MESSAGE="writeback commit" "$script_dir/stage-and-commit.sh" >/tmp/stage-out-commit.txt 2>&1
  echo $? > /tmp/stage-status-commit.txt
  set -e
)
assert_status "$(cat /tmp/stage-status-commit.txt)" 0 "stage-and-commit exits 0 when it creates a commit"
assert_eq "$(cd "$repo_dir" && git log -1 --format=%s)" "writeback commit" \
  "stage-and-commit's commit uses the given commit message"

if [[ $fail -ne 0 ]]; then
  echo "One or more tests FAILED"
  exit 1
fi
echo "All commit-and-push-writeback script tests passed"
