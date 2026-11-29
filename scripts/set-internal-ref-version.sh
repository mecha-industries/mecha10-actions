#!/usr/bin/env bash
# Usage: set-internal-ref-version.sh <version|main>
# Rewrites every internal mecha-industries/mecha10-actions self-reference's @<ref> to
# @<version|main> across .github/workflows/*.yml and .github/actions/*/action.yml. Idempotent.
set -uo pipefail

version="${1:-}"

if [ -z "$version" ]; then
  echo "usage: set-internal-ref-version.sh <version|main>" >&2
  echo "error: missing required <version|main> argument" >&2
  exit 1
fi

if [ "$version" != "main" ] && ! [[ "$version" =~ ^v[0-9]+$ ]] && ! [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: invalid version '${version}' - expected 'main', 'v<major>', or 'v<major>.<minor>.<patch>'" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root" || exit 1

pattern='^(.*uses:[[:space:]]+mecha-industries/mecha10-actions/\.github/(actions|workflows)/[^@[:space:]]+)@[^[:space:]]+(.*)$'

total_changed=0
declare -a file_summaries=()

while IFS= read -r -d '' file; do
  before_count=$(grep -cE "$pattern" "$file" 2>/dev/null || true)
  if [ "${before_count:-0}" -eq 0 ]; then
    continue
  fi

  tmp_file="$(mktemp)"
  changed_in_file=0
  while IFS= read -r line; do
    if [[ "$line" =~ $pattern ]]; then
      new_line="${BASH_REMATCH[1]}@${version}${BASH_REMATCH[3]}"
      if [ "$new_line" != "$line" ]; then
        changed_in_file=$((changed_in_file + 1))
      fi
      printf '%s\n' "$new_line" >>"$tmp_file"
    else
      printf '%s\n' "$line" >>"$tmp_file"
    fi
  done <"$file"

  if [ "$changed_in_file" -gt 0 ]; then
    mv "$tmp_file" "$file"
    total_changed=$((total_changed + changed_in_file))
    file_summaries+=("${file#"$repo_root"/}: ${changed_in_file}")
  else
    rm -f "$tmp_file"
  fi
done < <(find .github/workflows -maxdepth 1 -name '*.yml' -print0; find .github/actions -maxdepth 2 -name 'action.yml' -print0)

echo "changed ${total_changed} internal ref(s)"
for summary in "${file_summaries[@]:-}"; do
  [ -n "$summary" ] && echo "  ${summary}"
done
