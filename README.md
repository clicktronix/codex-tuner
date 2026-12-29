# codex-tuner

Six Codex skills, based on [the shared cc-tuner workflow](docs/plans/2026-12-07-align-cc-tuner-source.md).
Codex can select them automatically, except `setup`, which you invoke by name.

- `$codex-tuner:spec <issue | description>` defines the outcome and checks. Use `--groom` to prepare an issue for later.
- `$codex-tuner:run [--auto | --local-only] <spec | task>` implements and verifies the change, then continues in delivery.
- `$codex-tuner:verify` checks acceptance criteria against [observed results](plugins/codex-tuner/references/verification.md).
- `$codex-tuner:delivery <PR or MR> <request>` resumes an existing change at the requested stage.
- `$codex-tuner:deep-review` audits the full change and its consumers.
- `$codex-tuner:setup [doctor|install] [section]` diagnoses the repository by default. Choose `install` to configure it.

## Running a task

Choose `--local-only` to keep work local or `--auto` to run unattended within the
[agreed scope](plugins/codex-tuner/skills/delivery/SKILL.md#delivery-scope). Codex uses its native plan and
starts a goal only on request. See [test cadence](plugins/codex-tuner/skills/run/SKILL.md#2-implement-and-prove),
[delivery routes](plugins/codex-tuner/skills/delivery/references/routes.md) and
[task resources](plugins/codex-tuner/references/resources.md). Heavy checks share a queue with cc-tuner.

## Working with an existing PR or MR

Use [delivery](plugins/codex-tuner/skills/delivery/SKILL.md) even when another session opened the request.

| Request | Where it stops |
| --- | --- |
| `$codex-tuner:delivery <url> status` | Read-only report on the current head, reviews, CI and blockers. |
| `$codex-tuner:delivery <url> handle comments` | Check the feedback, test confirmed fixes and answer the threads within scope. |
| `$codex-tuner:delivery <url> get ready` | Complete authorized reviews and checks, then hand off before merge. |
| `$codex-tuner:delivery <url> merge` | Merge this verified candidate if policy and spec permit it. Confirm the result. |

Without a tracked spec, delivery can push authorized fixes to an existing PR or MR, verify
the inferred criteria and record its own verdict. A merge still requires an explicit request,
the reviewed head, the original branches, verification evidence and passing checks.
For an explicitly local target, the same workflow permits only a fast-forward after verifying
the commit, verdict and local CI records. A missing required spec blocks either route. `--auto` grants no extra permissions.

## Repository setup

- `setup install agent-rules` puts rule-loading instructions first in the root `AGENTS.md` or its
  nonempty `AGENTS.override.md`. It preserves text outside its block, replaces a block that differs from the
  bundled one and refuses ambiguous blocks and symlinks.
  Start a fresh session to load the instructions.
- `setup install sdlc` creates missing `.claude/rules/sdlc.md` and `sdlc.local.md` files shared with
  cc-tuner. Formatting alone is accepted. A rule that differs is replaced only with your agreement.
- `setup install heavy-commands` proposes missing entries in `.claude/cc-tuner/heavy-commands`.
  Codex skills use this list to [queue heavy checks](plugins/codex-tuner/references/resources.md#heavy-checks).
- `setup install docs` adds a missing `docs: <folder|url|none>` to `sdlc.local.md`.
  For example, `docs: wiki/guide` selects `wiki/PLANS` for specs and preserves existing directory case.

See [setup](plugins/codex-tuner/skills/setup/SKILL.md) for instruction loading, policy conflicts and delivery checks.

## Install

```sh
codex plugin marketplace add clicktronix/codex-tuner --ref main
codex plugin add codex-tuner@codex-tuner
```

Claude review requires codex-cc-triage 0.10.0 or newer.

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

With Codex CLI and a companion checkout at 0.10.0 or newer, run `bash tests/companion-integration.sh ../codex-cc-triage`
to test review and merge checks offline. Use Conventional Commits for PR titles because squash merges feed release-please.

## License

MIT
