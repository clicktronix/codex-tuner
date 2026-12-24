# Align Codex Tuner with CC Tuner

Host differences are in the [source note](2026-12-07-align-cc-tuner-source.md).

## Verify the pinned source

With `CC_TUNER_ROOT` set to a cc-tuner checkout containing the pinned commit, run this
from the codex-tuner root.

```sh
python3 - <<'CHECK'
from pathlib import Path
import hashlib, json, os, subprocess
pin = json.loads(Path("docs/cc-tuner-source.json").read_text())
for name, digest in pin["shared_files"].items():
    source = pin["commit"] + ":plugins/cc-tuner/" + name
    raw = subprocess.check_output(["git", "-C", os.environ["CC_TUNER_ROOT"], "show", source])
    assert raw == (Path("plugins/codex-tuner") / name).read_bytes(), name
    assert hashlib.sha256(raw).hexdigest() == digest, name
CHECK
```

## Reproduce native discovery

Run the following commands in a fresh shell from this checkout.

```sh
TASK_CODEX_PROFILE=$(mktemp -d)
trap 'rm -rf "$TASK_CODEX_PROFILE"' EXIT
env CODEX_HOME="$TASK_CODEX_PROFILE" codex plugin marketplace add "$PWD" --json
env CODEX_HOME="$TASK_CODEX_PROFILE" codex plugin add codex-tuner@codex-tuner --json
env CODEX_HOME="$TASK_CODEX_PROFILE" codex debug prompt-input x
```

The input must list `deep-review`, `run`, `spec` and `verify`; `setup` is explicit-only. This checks
discovery without calling a model. The setup and observation tests exercise the helpers.
