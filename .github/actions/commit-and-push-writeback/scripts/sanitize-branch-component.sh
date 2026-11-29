#!/usr/bin/env bash
set -euo pipefail

input="${1:-}"
printf '%s' "$input" | tr -c 'A-Za-z0-9._-' '-'
