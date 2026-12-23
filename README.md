# codex-tuner

Five Codex skills, based on [the shared cc-tuner workflow](docs/plans/2026-12-07-align-cc-tuner-source.md).
Codex can select them automatically, except `setup`, which starts only on request. You can also invoke them directly.

- `$codex-tuner:spec <issue | description>` defines the outcome and checks. Use `--groom` to prepare an issue for later.
- `$codex-tuner:run [--auto | --local-only] <spec | task>` implements, verifies and reviews the change.
- `$codex-tuner:verify` checks acceptance criteria against [observed results](plugins/codex-tuner/references/verification.md).
- `$codex-tuner:deep-review` audits the full change and its consumers.
- `$codex-tuner:setup [doctor|install] [node]` diagnoses the repository by default. Choose `install` to configure it.

## Running a task

Choose `--local-only` to keep work local or `--auto` to run unattended within the
[agreed scope](plugins/codex-tuner/skills/run/SKILL.md#delivery-scope). Merge requires explicit
permission for this task. Codex uses its native plan and starts a goal only on request.

Units run focused checks. The orchestrator runs `full_test` on the candidate before the first review
round, and on the approved commit unless a local or CI run already passed on that commit. See [test cadence](plugins/codex-tuner/skills/run/SKILL.md#2-implement-and-prove),
[delivery routes](plugins/codex-tuner/skills/run/references/delivery.md) and
[task resources](plugins/codex-tuner/references/resources.md). Heavy checks share a queue with cc-tuner.

## Repository setup

- `setup install agent-rules` puts rule-loading instructions first in the root `AGENTS.md` or its
  nonempty `AGENTS.override.md`. It preserves owner text, replaces a block from an earlier release and refuses ambiguous blocks and symlinks.
  Start a fresh session to load the instructions.
- `setup install sdlc` creates missing `.claude/rules/sdlc.md` and `sdlc.local.md` files shared with
  cc-tuner. Formatting alone is accepted. Review content differences manually.
- `setup install docs` adds a missing `docs: <folder|url|none>` to `sdlc.local.md`.
  For example, `docs: wiki/guide` selects `wiki/PLANS` for specs and preserves existing directory case.

See [setup](plugins/codex-tuner/skills/setup/SKILL.md) for instruction loading, policy conflicts and delivery checks.

## Install

```sh
codex plugin marketplace add clicktronix/codex-tuner --ref main
codex plugin add codex-tuner@codex-tuner
```

Claude review requires codex-cc-triage 0.8.0 or newer.

```sh
codex plugin marketplace add clicktronix/codex-cc-triage --ref main
codex plugin add codex-cc-triage@codex-cc-triage
```

Start a fresh session. Review and trust lifecycle hooks separately through `/hooks`.

## Development

```sh
bash tests/run.sh
```

CI runs this suite on Ubuntu and macOS. Sync shared files from cc-tuner and update the commit
and hashes in `docs/cc-tuner-source.json` together.
[Verify the pinned source](docs/plans/2026-12-07-align-cc-tuner.md#verify-the-pinned-source).
Upgrades are manual until public distribution.

With Codex CLI and a companion checkout, run `bash tests/companion-integration.sh ../codex-cc-triage`
to test review and merge checks offline. Use Conventional Commits for PR titles because squash merges feed release-please.

## License

MIT
