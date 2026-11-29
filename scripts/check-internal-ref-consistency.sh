#!/usr/bin/env bash
# Usage: check-internal-ref-consistency.sh [expected-ref]
# Fails if internal mecha-industries/mecha10-actions self-references use more than one
# distinct ref, are pinned to a tag or SHA instead of tracking @main, find zero refs at all,
# or (when expected-ref is given) don't all match it. mecha10-actions exists to propagate one
# change to all consumers at once, so @main is the correct and intended ref; a pinned ref left
# behind after a revert is the drift this check exists to catch.
set -uo pipefail

expected_ref="${1:-}"

if [ -n "$expected_ref" ] && [ "$expected_ref" != "main" ] && ! [[ "$expected_ref" =~ ^v[0-9]+(\.[0-9]+\.[0-9]+)?$ ]]; then
  echo "error: invalid expected-ref '${expected_ref}' - expected 'main', 'v<major>', or 'v<major>.<minor>.<patch>'" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root" || exit 1

pattern='^.*uses:[[:space:]]+mecha-industries/mecha10-actions/\.github/(actions|workflows)/[^@[:space:]]+@([^[:space:]]+)'

matches_file="$(mktemp)"
trap 'rm -f "$matches_file"' EXIT

while IFS= read -r -d '' file; do
  grep -nE "$pattern" "$file" 2>/dev/null | while IFS=: read -r lineno content; do
    if [[ "$content" =~ $pattern ]]; then
      ref="${BASH_REMATCH[2]}"
      printf '%s\t%s\t%s\n' "$file" "$lineno" "$ref" >>"$matches_file"
    fi
  done
done < <(find .github/workflows -maxdepth 1 -name '*.yml' -print0; find .github/actions -maxdepth 2 -name 'action.yml' -print0)

match_count=$(wc -l <"$matches_file" | tr -d ' ')

if [ "$match_count" -eq 0 ]; then
  echo "error: found zero internal self-references - the search pattern is broken, not clean" >&2
  exit 1
fi

failed=0

while IFS=$'\t' read -r file lineno ref; do
  if [[ "$ref" != "main" ]]; then
    echo "${file}:${lineno}: pinned ref '@${ref}' - expected @main" >&2
    failed=1
  fi
done <"$matches_file"

distinct_versions=$(cut -f3 "$matches_file" | sort -u)
distinct_count=$(printf '%s\n' "$distinct_versions" | grep -c . || true)

if [ "$distinct_count" -gt 1 ]; then
  echo "error: multiple distinct internal ref versions in use:" >&2
  printf '%s\n' "$distinct_versions" >&2
  while IFS=$'\t' read -r file lineno ref; do
    echo "${file}:${lineno}: @${ref}" >&2
  done <"$matches_file"
  failed=1
fi

if [ -n "$expected_ref" ]; then
  while IFS=$'\t' read -r file lineno ref; do
    if [ "$ref" != "$expected_ref" ]; then
      echo "${file}:${lineno}: expected @${expected_ref}, found @${ref}" >&2
      failed=1
    fi
  done <"$matches_file"
fi

if [ "$failed" -ne 0 ]; then
  exit 1
fi

echo "ok: all ${match_count} internal ref(s) consistently tracking @$(printf '%s\n' "$distinct_versions" | head -1)"
