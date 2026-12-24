#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# The suites must not read the developer's overrides or Git configuration.
unset CODEX_TUNER_GH CODEX_TUNER_REMOTE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

while IFS= read -r -d '' script; do
  bash -n "$script"
done < <(find "$ROOT/plugins/codex-tuner/scripts" "$ROOT/plugins/codex-tuner/hooks" "$ROOT/tests" -name '*.sh' -type f -print0)

for test_file in "$ROOT"/tests/test_*.sh; do
  bash "$test_file"
done

python3 "$ROOT/tests/validate_structure.py"
python3 -m json.tool "$ROOT/.agents/plugins/marketplace.json" >/dev/null
python3 -m json.tool "$ROOT/plugins/codex-tuner/.codex-plugin/plugin.json" >/dev/null
python3 -m json.tool "$ROOT/release-please-config.json" >/dev/null
python3 -m json.tool "$ROOT/.release-please-manifest.json" >/dev/null

if grep -REn '\[TODO:' "$ROOT/plugins"; then
  echo "FAIL TODO placeholder found" >&2
  exit 1
fi

echo "PASS all"
