#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN="$ROOT/plugins/codex-tuner"
SPEC="$PLUGIN/skills/spec/SKILL.md"
RUN="$PLUGIN/skills/run/SKILL.md"

require() {
  grep -qF -- "$2" "$1" || { echo "FAIL missing contract: $2" >&2; exit 1; }
}
reject_tree() {
  if grep -R -n -E "$1" "$PLUGIN" --exclude='*.svg'; then
    echo "FAIL removed runtime residue: $1" >&2
    exit 1
  fi
}

# Verify the public routing schema and reachable commands. Runtime contracts are
# exercised by the merge, receipt and resource suites.
DELIVERY="$PLUGIN/skills/delivery/SKILL.md"
ROUTES="$PLUGIN/skills/delivery/references/routes.md"
require "$SPEC" 'host: github|gitlab|local|pending'
require "$SPEC" 'delivery: local|draft|pr|merge'
require "$SPEC" 'review: claude|local'
require "$SPEC" 'ci: <mode>'
# SDLC procedures send readers here for the CI modes; each name keeps its definition beside it.
require "$SPEC" '- `required`: '
require "$SPEC" '- `any`: '
require "$SPEC" '- `none:<reason>`: '
require "$RUN" '--local-only'
require "$RUN" '../delivery/SKILL.md#review-the-candidate'
require "$DELIVERY" 'references/routes.md'
require "$DELIVERY" '../deep-review/SKILL.md'
require "$DELIVERY" 'scripts/delivery_spec.py'
require "$DELIVERY" 'scripts/check-review.sh'
require "$DELIVERY" '$codex-cc-triage:claude-review --required'
for term in --integration --closing NO_FINDINGS ROUND_COMPLETED; do
  require "$DELIVERY" "$term"
done
require "$DELIVERY" 'No edits, replies, reruns or other writes.'
require "$DELIVERY" 'Report and stop before unrelated work, CI reruns, readiness or merge.'
require "$DELIVERY" 'Leave the merge to the user.'
require "$DELIVERY" 'Require explicit permission for this request.'
require "$DELIVERY" 'Push tested fixes to the existing branch when authorized.'
require "$DELIVERY" 'Hand off the merge to the user and stop.'
require "$ROOT/README.md" 'Without a tracked spec, delivery can push authorized fixes'
require "$ROUTES" 'Stop if the lookup fails or is ambiguous.'
require "$ROUTES" 'original `target_branch`,'
require "$RUN" '../verify/SKILL.md'
require "$ROUTES" 'scripts/merge.sh'
require "$ROUTES" 'scripts/local-merge.py'
require "$ROUTES" 'scripts/finish-review.py'
require "$ROUTES" 'glab api "$MR_API/merge"'
require "$RUN" 'scripts/heavy.sh'
for file in scripts/check-review.sh scripts/finish-review.py scripts/local-merge.py scripts/destination.py; do
  test -x "$PLUGIN/$file"
done
if grep -Fq -- '--cap 5' "$RUN" "$DELIVERY"; then echo "FAIL delivery overrides the saved reviewer budget" >&2; exit 1; fi

reject_tree 'runctl\.sh|workflow-contract\.json|run-state\.schema|execute-task-runs|\.agent-state/codex-tuner'
reject_tree 'Phase [0-9]|authoritative run state|Markdown journal'
# The spec template has no Definition of Done; acceptance criteria and the verification record carry it.
reject_tree 'DoD|Definition of Done'

echo "PASS contract"
