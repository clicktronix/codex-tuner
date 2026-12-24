#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$ROOT/tests/test_destination.py" "$ROOT/plugins/codex-tuner/scripts/destination.py"
