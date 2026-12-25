#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/setup-private-git.sh"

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

assert_status() {
  local actual="$1" expected="$2" msg="$3"
  if [[ "$actual" -ne "$expected" ]]; then
    echo "FAIL: $msg (exit $actual, expected $expected)"
    fail=1
  else
    echo "PASS: $msg"
  fi
}

resolved_url() {
  (cd "$repo_dir" && git ls-remote --get-url "$1")
}

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
export GIT_CONFIG_GLOBAL="$work_dir/gitconfig"
: > "$GIT_CONFIG_GLOBAL"
repo_dir="$work_dir/repo"
mkdir -p "$repo_dir"
(cd "$repo_dir" && git init -q)

PRIVATE_GIT_TOKEN="test-token-value" "$script" add > "$work_dir/add.log" 2>&1
assert_status "$?" 0 "add with a non-empty token succeeds"

if grep -v '^::add-mask::' "$work_dir/add.log" | grep -q "test-token-value"; then
  echo "FAIL: add logged the raw token outside the masking directive"
  fail=1
else
  echo "PASS: add did not log the raw token outside the masking directive"
fi

assert_eq "$(resolved_url 'https://github.com/mecha-industries/mecha10.git')" \
  "https://x-access-token:test-token-value@github.com/mecha-industries/mecha10.git" \
  "mecha10.git is rewritten with the token"

assert_eq "$(resolved_url 'https://github.com/mecha-industries/mecha10-nodes.git')" \
  "https://github.com/mecha-industries/mecha10-nodes.git" \
  "mecha10-nodes.git is not rewritten"

assert_eq "$(resolved_url 'https://github.com/mecha-industries/mecha10-actions.git')" \
  "https://github.com/mecha-industries/mecha10-actions.git" \
  "mecha10-actions.git is not rewritten"

assert_eq "$(resolved_url 'https://github.com/mecha-industries/mecha10-lookalike.git')" \
  "https://github.com/mecha-industries/mecha10-lookalike.git" \
  "mecha10-lookalike.git (same prefix, different repo) is not rewritten"

set +e
PRIVATE_GIT_TOKEN="" "$script" add > "$work_dir/empty-token.log" 2>&1
status=$?
set -e
assert_status "$status" 1 "add with an empty token fails"
if ! grep -qi "empty token" "$work_dir/empty-token.log"; then
  echo "FAIL: empty-token failure did not print a clear message"
  fail=1
else
  echo "PASS: empty-token failure printed a clear message"
fi

set +e
PRIVATE_GIT_TOKEN="test-token-value" "$script" bogus-mode > "$work_dir/bogus-mode.log" 2>&1
status=$?
set -e
assert_status "$status" 2 "an unknown mode fails"

"$script" remove > "$work_dir/remove.log" 2>&1
assert_status "$?" 0 "remove succeeds"

assert_eq "$(resolved_url 'https://github.com/mecha-industries/mecha10.git')" \
  "https://github.com/mecha-industries/mecha10.git" \
  "remove cleared the mecha10.git rewrite"

set +e
"$script" remove > "$work_dir/remove-again.log" 2>&1
status=$?
set -e
assert_status "$status" 0 "remove is idempotent when nothing is configured"

if [[ "$fail" -ne 0 ]]; then
  echo "RESULT: one or more setup-private-git checks failed"
  exit 1
fi

echo "RESULT: all setup-private-git checks passed"
