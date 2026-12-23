---
name: spec
description: Turn a requested feature, fix or issue into an executable spec, or groom an existing issue for later implementation.
---

# Specify a task

Reuse an approved contract if it still covers the request. For `--groom <issue>`,
follow [issue grooming](references/groom.md) and stop at the issue.

## Establish the outcome

Read repository and tracker rules, the task record, affected code, tests and consumers.
For shared rules and branching follow [SDLC in Codex](../run/references/sdlc.md#shared-rule-in-codex).
Confirm the target branch from Git. Inspect delivery, CI and review options. If offline,
use the known local base and defer publication. Check primary docs for versioned dependencies.

Identify the desired behaviour, owner, affected boundaries and proof for each criterion.
Consider persistence, concurrency, identity and recovery for stateful changes.
For visual work follow [visual acceptance](../../references/verification.md#visual-acceptance).
Record a failing check or observable baseline. If a fact needs an experiment, make it the first implementation step.

Check available evidence before asking about material decisions. When available, use grilling
for product choices and domain modeling for vocabulary changes. Seek a read-only second opinion
on risky assumptions within the approved scope and budget. The author decides what to adopt.

## Record the agreement

Follow the repository's spec location and spelling. Otherwise run `bash <plugin-root>/scripts/spec-dir.sh`
from its checkout. On a docs error, resolve the [docs entry](../setup/SKILL.md#sdlc-and-documentation)
before choosing a directory. Keep the contract and implementation outline together. The outline
guides the native plan.

```markdown
# <task>
Goal and scope: <observed failure, desired behaviour, boundaries and affected consumers>
Issue: <reference or none>

## Acceptance criteria
- [ ] [machine] <outcome> — <command or interaction and expected observation>
- [ ] [eyes] <judgement> — <human step, machine replacement or dated owner waiver>

## Verification
First failing check or baseline: <command and specific result>
target_test: <focused command for the affected behavior>
full_test: <complete local validation command>
full_test_cadence: per-candidate|per-batch
Environment and data: <services, fixtures and constraints>
Implementation outline: <ordered changes with a deciding check for each>

## Delivery
branch: <task branch>
target: <integration branch>
host: github|gitlab|local|pending
delivery: local|draft|pr|merge
merge: squash|merge|ff
review: claude|local
ci: <mode>
tracker: gh|glab|local|none
board: <configured board or none>
auto_ready: yes|no
rollout: <prerequisite and command to confirm it, or none>
```

Choose commands from the runbook and CI. The orchestrator and reviewer assess coverage. Default to
`per-candidate` and use `per-batch` when each integrated batch needs a full check.

Set `delivery` to the furthest [stage](../run/SKILL.md#delivery-scope) this task may reach; a merge
still needs the user's explicit permission. The gates read `delivery` and `host` from the reviewed
commit: settle them before review, because changing either makes a new candidate.
Use `host: pending` for unresolved or unsupported destinations. For a local fast-forward,
follow the [local Git requirements](../run/references/delivery.md#local-git-target).
Record `review: local` only by explicit agreement, including any waiver of external review.
Keep a required reviewer in the contract if unavailable.

### CI modes

Put `ci` on its own line and commands under Verification. For hosted checks, GitHub selects
individual checks as below. [GitLab](../run/references/delivery.md#gitlab) evaluates the head pipeline.

- `required`: select the target branch's required checks.
- `any`: when the target requires none, select all checks reported on the candidate.
- `none:<reason>`: no hosted checks run. Record the local substitute and result on the
  candidate before merge. Any reported check invalidates this mode.

On GitHub, ignore skipped checks in `required` and `any`. At least one selected check must pass.
Pending, failed or cancelled selected checks block merge.

### Readiness

For coupled repositories, name the primary spec, each contribution, dependencies and combined
proof. Add `second-repo:` for the dependent checkout and spec, and `shared-task:` in its spec.

Set `auto_ready: yes` only when the route and checks are known and every `[eyes]` criterion
has an observed result, an agreed machine check or an owner waiver. Otherwise set `no` and
name the pending decision and blocked step. Track rollout prerequisites separately.
Readiness grants no permissions. Local implementation can proceed.

## Handoff

Present open decisions together. An approved issue or a direct implementation request with
settled scope can supply agreement. Use a task branch when permitted. Stage only intended files
and only when commits are authorized. Keep an uncommitted spec available for local work.

Write issues, comments and board updates only with permission. With `tracker: none`, the spec
is the task record. For an approved spec, follow [tracker and boards](../run/references/sdlc.md#tracker-and-boards)
even for standalone planning. Skip board writes for draft specs.

End planning at the requested draft or approved spec. For implementation, start
[`$codex-tuner:run <spec>`](../run/SKILL.md) immediately in this session.
