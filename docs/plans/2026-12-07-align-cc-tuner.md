# Align Codex Tuner with CC Tuner

Adopt cc-tuner's five skills, setup diagnostics and test schedule while keeping
Codex's native planning, lifecycle hooks and delivery permissions.

## Milestones

1. Compare public contracts and shared implementations against the pinned source before selecting changes. Keep shared files identical and document host-specific differences.
2. Add regression checks for the missing contracts, observe the baseline failures, then move references and implement native setup diagnostics. This establishes behavior before updating instructions.
3. Align skill text, metadata and setup references with the implemented interfaces. Keep one shared SDLC rule so the two plugins do not overwrite each other's policy.
4. Review the complete change, reproduce failure cases, run affected checks and the full gate once. Open a draft PR after verifying the merged upstream revision.

See the [pinned revision and host differences](2026-12-07-align-cc-tuner-source.md).
The baseline is codex-tuner 0.9.0 (`187d508`).

## Contract

- Expose spec, run, deep-review, verify and setup. Move agent-rules and task-flow guidance into references.
- Default to read-only diagnostics. Install a missing rule block or move an exact match. Preserve owner text, overrides and conflicting blocks.
- Share `.claude/rules/sdlc.md` and `sdlc.local.md` across both clients. Codex only creates missing files. Claude Code can replace a differing file with approval.
- Check the active plugin, rules, docs directory, delivery prerequisites and observed Codex instruction paths. Report unavailable observations and clean up child processes on timeout.
- Keep the existing directory case when resolving docs or wiki paths for specs.
- Run focused checks during implementation and the full suite once per candidate or requested batch. After approval, rerun it unless CI ran the same command successfully on the approved SHA.

## Verification

The initial checks failed on the seven-skill layout, the old rule block and missing setup helpers.
Run `bash tests/run.sh` for the structure, setup, process, source and Markdown checks.
Use a disposable profile for native discovery.

## Delivery

```text
branch: codex/align-cc-tuner-030
target: main
host: github
delivery: draft
review: local
merge: squash
ci: any
tracker: none
board: none
```

Merge, release and installed-plugin updates are outside this change.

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

The input must list exactly the five codex-tuner skills above. This checks discovery
without calling a model. The setup and observation tests exercise the helpers.
