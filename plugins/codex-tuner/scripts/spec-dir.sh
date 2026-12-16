#!/usr/bin/env bash
# Preserve the repository's spec-directory spelling; the shared docs pointer chooses its root.
set -euo pipefail
SELF_DIR="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
# The shared reader returns the last value. Check the declarations before
# treating an empty result as permission to add a key or choose a default.
local_rule=.claude/rules/sdlc.local.md
if [ -f "$local_rule" ] && ! awk '/^docs:/ { if (++keys > 1 || /^docs:[[:space:]]*$/) exit 1 }' "$local_rule"; then
  echo "Expected one nonempty docs: entry in $local_rule. Review it manually." >&2
  exit 2
fi
pointer="$(bash "$SELF_DIR/setup/docs-pointer.sh" "$ROOT")"
if [ "${1:-}" = --docs-pointer ]; then
  # An empty result invites setup to append a key. Never suggest a write through a link.
  if [ -z "$pointer" ] && { [ -L .claude ] || [ -L .claude/rules ] || [ -L "$local_rule" ]; }; then
    echo "Linked path to $local_rule. Review docs: manually." >&2
    exit 2
  fi
  if [ -n "$pointer" ]; then printf '%s\n' "$pointer"; fi
  exit 0
fi

base=docs
[ ! -d wiki ] || base=wiki
case "${pointer%%/*}" in docs|wiki) base="${pointer%%/*}" ;; esac
name="$(git ls-files -- "$base" | awk -F/ 'NF >= 3 && tolower($2) == "plans" && !name { name=$2 } END { if (name) print name }')"
if [ -z "$name" ] && [ -d "$base" ]; then
  for d in "$base"/*; do
    [ -d "$d" ] || continue
    case "$(basename "$d" | tr 'A-Z' 'a-z')" in plans) name="$(basename "$d")"; break ;; esac
  done
fi
printf '%s/%s\n' "$base" "${name:-PLANS}"
