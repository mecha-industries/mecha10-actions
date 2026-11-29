#!/usr/bin/env bash
# Usage: check-internal-ref-consistency.sh [expected-version]
# Fails if internal mecha-industries/mecha10-actions self-references use more than one
# distinct version, use @main or any other branch-like moving ref, find zero refs at all,
# or (when expected-version is given) don't all match it.
set -uo pipefail

expected_version="${1:-}"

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
  if [[ "$ref" == "main" ]] || [[ "$ref" =~ ^[0-9a-f]{40}$ ]] || ! [[ "$ref" =~ ^v[0-9]+(\.[0-9]+\.[0-9]+)?$ ]]; then
    echo "${file}:${lineno}: moving/non-version ref '@${ref}'" >&2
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

if [ -n "$expected_version" ]; then
  while IFS=$'\t' read -r file lineno ref; do
    if [ "$ref" != "$expected_version" ]; then
      echo "${file}:${lineno}: expected @${expected_version}, found @${ref}" >&2
      failed=1
    fi
  done <"$matches_file"
fi

if [ "$failed" -ne 0 ]; then
  exit 1
fi

echo "ok: all ${match_count} internal ref(s) consistently pinned to @$(printf '%s\n' "$distinct_versions" | head -1)"
