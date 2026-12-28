---
name: spec
description: Turn a requested feature, fix or issue into an executable spec, or groom an existing issue for later implementation.
---

# Specify a task

Reuse an approved spec if it still covers the request. For `--groom <issue>`,
follow [issue grooming](references/groom.md) and stop at the issue.

## Establish the outcome

Read repository and tracker rules, the task record, affected code, tests and consumers. Reuse the
latest decisions approved by the user or a maintainer and reopen one only on new evidence. Treat
other comments as proposals.
For shared rules and branching follow [SDLC in Codex](../run/references/sdlc.md#shared-rule-in-codex).
Confirm the target branch from Git. Inspect delivery, CI and review options. If offline,
use the known local base and defer publication. Check primary docs for the dependency version
the checkout resolves. If official sources disagree on a material point, test that version.

Before proposing a fix, reproduce the defect and distinguish its cause from alternatives.
If blocked, plan a diagnostic step and name the observation that would distinguish the causes.
Leave the fix to implementation. Before removing a non-obvious workaround, check why it was
added and whether that reason still holds.

Identify the desired behaviour, owner, affected boundaries and proof for each criterion.
Consider persistence, concurrency, identity and recovery for stateful changes.
To prove an effect is absent, require the same check to detect it in a safe control case.
For example, confirm the check sees a normal write before testing read-only mode.
For visual work follow [visual acceptance](../../references/verification.md#visual-acceptance).
If a fact needs an experiment, make it the first implementation step.

For a pure refactor, specify the same cases to compare before and after, including affected
error paths and the order of observable effects. For a scripted edit, keep the command with the task.

If deployed versions overlap, test both against the intermediate schema. Retire the old form
in a later delivery once no deployed reader or writer needs it.

Show that a revert suffices before relying on it. Only when it leaves effects behind, record
in the spec what remains, what to save first and how to recover.

Check available evidence before asking about material decisions. If installed, use the `grilling`
skill for product choices and `domain-modeling` for vocabulary changes. Seek a read-only second opinion
on risky assumptions within the approved scope and budget. The author decides what to adopt.

## Record the agreement

Follow the repository's spec location and spelling. Otherwise run `bash <plugin-root>/scripts/spec-dir.sh`
from its checkout (`<plugin-root>` is two directories above this skill's directory). On a docs error, resolve the [docs entry](../setup/SKILL.md#sdlc-and-documentation)
before choosing a directory. The spec's implementation outline guides the native plan.

```markdown
# <task>
Goal and scope: <current and desired behaviour, boundaries and affected consumers>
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
rollout: <prerequisite and command to confirm it, or none>
```

Choose commands from the runbook and CI. [Run](../run/SKILL.md#2-implement-and-prove) defines the cadence.

The gates read this section from the reviewed commit: settle it before review, because a change makes
a new candidate.

- `delivery`: the furthest [stage](../delivery/SKILL.md#delivery-scope) this task may reach.
- `host: pending`: an unresolved or unsupported destination, only with `delivery: local`.
- `host: local`: a fast-forward follows the [local Git requirements](../delivery/references/routes.md#local-git-target).
- `merge`: squash into the integration target unless repository policy says otherwise. Inside a stack
  use merge commits and squash when the stack lands.
- `review: local` waives external review, so it needs the owner's explicit agreement. An unavailable
  reviewer stays required.

### CI modes

Put `ci` on its own line and commands under Verification. For hosted checks, GitHub selects
individual checks as below. [GitLab](../delivery/references/routes.md#gitlab) evaluates the head pipeline.

- `required`: select the target branch's required checks.
- `any`: when the target requires none, select all checks reported on the candidate.
- `none:<reason>`: no hosted checks run and a local substitute is
  [recorded](../delivery/references/routes.md) instead. Any reported check invalidates this mode.

On GitHub, ignore skipped checks in `required` and `any`. At least one selected check must pass.
Pending, failed or cancelled selected checks block merge.

### Coupled repositories

Name the primary spec, each contribution, dependencies and combined proof. Link the specs to each other.

## Handoff

Present [decisions](../delivery/SKILL.md#decisions) together for approval.
An approved issue or a direct implementation request with settled scope can supply agreement.
Use a task branch when permitted. Stage only intended files
and only when commits are authorized. Keep an uncommitted spec available for local work.

Write issues, comments and board updates only with permission. With `tracker: none`, the spec
is the task record. For an approved spec, follow [tracker and boards](../run/references/sdlc.md#tracker-and-boards)
even for standalone planning. Skip board writes for draft specs.

End planning at the requested draft or approved spec. For implementation, start
[`$codex-tuner:run <spec>`](../run/SKILL.md) immediately in this session.
