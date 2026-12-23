---
name: run
description: Implement or resume a task, verify and review it, then deliver as authorized.
---

# Run a task

Use `[--auto | --local-only] <spec | task>`. Resume from the spec, branch, PR/MR and review
thread. If already merged, reconcile the result. For planning or review alone, return that deliverable.
`<plugin-root>` is two directories above this skill's directory.

## 1. Establish the contract

For each repository, follow its root agent-rules block or, if absent, the
[bundled rule-loading instructions](../../assets/agent-rules/instruction.md).
Read the spec, affected code and consumers. Check the target and task branches and follow
[SDLC procedures](references/sdlc.md) for rules, tracking and cleanup.

If implementation lacks a spec, write a short [task contract](../spec/SKILL.md) on the task branch.
Reuse settled decisions. Ask only about consequential gaps. When the owner reserves commits, use
an uncommitted spec and `--local-only`. Track substantial work, acceptance, checks, review and
delivery in the native plan. Use Goal mode only when requested and available.

### Delivery scope

For each checkout, stop at the earliest limit set by the user, repository policy and `delivery`.
Check permission for each write. Use `--auto` only when the user requests unattended work.
It grants no additional permissions. If both flags appear, follow `--local-only`.

| Scope | Last permitted action |
| --- | --- |
| `local` or `--local-only` | Implement, test and review locally. Keep changes uncommitted when requested. |
| `draft` | Push the branch, open or update a draft PR/MR, attach authorized evidence and leave it in draft. |
| `pr` | Deliver the open PR/MR, observe CI and report whether it can merge. |
| `merge` | Merge the verified commit only with explicit user permission for this task and a checked route. |

A PR request includes its branch push and ordinary evidence comments. Deployment, publishing a
release, migrations, force-pushes and destructive operations each need separate authorization.
With an unresolved `[eyes]` criterion, `--auto` does not mark the PR/MR ready or merge until the human step
or a dated owner waiver is recorded in the verification record. Do not edit the reviewed spec for it.
Continue local work while authentication, remote access, permissions or human checks are pending.
Ask once at the point of need unless the user reserved the action.

## 2. Implement and prove

Confirm the check fails for the expected reason. For docs or configuration, record an observable
baseline. Implement the change, run focused checks and [verify acceptance](../../references/verification.md),
including failure cases.

When delegation is authorized, run independent units with disjoint ownership in parallel.
Handle a lone unit yourself unless isolation helps, for example with large debugging logs.
Units run `target_test`. The orchestrator integrates their work, runs full suites and starts containers.

Follow [task resources](../../references/resources.md) for previews, containers and heavy checks.
Use `<plugin-root>/scripts/heavy.sh` with the [documented weights](../../references/resources.md#heavy-checks).
Wait for the original job and inspect its result.

With `full_test_cadence: per-candidate` (default), run `full_test` on the candidate that enters the
first review round and run focused checks between rounds. With `per-batch`, also run `full_test` after
each integrated batch. Record the command, candidate and result. Include required e2e checks.

## 3. Verify the actual candidate

Read the full diff, including staged, unstaged, untracked and generated files. Finalize the spec
path before review. When permitted, stage intended paths, inspect the staged diff and commit on
the task branch. Record the base, full HEAD and tree for a clean commit. Offline, use the known
base and mark target synchronization pending. Before the first round run
`python3 <plugin-root>/scripts/delivery_spec.py <SHA> <spec>`; it must print the delivery fields.

Run [verify](../verify/SKILL.md) on that commit or the actual worktree. Supply the spec, base,
checkout, prior checks and a private evidence file outside the checkout. Read the record,
including unproved criteria and user decisions. After each fix, identify the new candidate and
recheck affected criteria.

## 4. Review proportionally

Review the full task diff against the agreed outcome and repository standards. Use
[deep-review](../deep-review/SKILL.md) when the diff has at least 15 production files or 500 production
lines, spans several repositories or services, or touches authentication, secrets, migrations,
destructive data operations, public APIs, persisted schemas, billing, or CI and deployment.
Deep-review adds to the review in step 5 and does not replace it. If a reviewer is
unavailable, review locally and keep required approval pending. Validate findings against
the source and consumers. Retain evidence for refuted findings.

For uncommitted or local-only work, return the base, changed and new paths, acceptance evidence,
findings and next reserved action. Only a clean commit can receive approval for a specific SHA.
Keep authorized review of a local commit private when publication is reserved.

## 5. Review rounds and delivery

Follow the spec's `review` mode. `claude` uses the authorized read-only companion.
`local` requires the owner's decision on this commit. If `review` is missing, hosted routes use
`claude`. A local Git merge must name it.

For Claude review, keep the thread, literal initial base and tracked spec fixed. Pass the evidence
file and gaps with the request. Omit `--cap` to use the saved round limit, or the companion's
default on a new thread. Pass a smaller limit when agreed.

```text
$codex-cc-triage:claude-review --required --base <base-sha> --spec "<spec-path>" --thread <thread> Review the complete candidate and its acceptance evidence. Evidence: <file>. Gaps: <list or none>.
```

Finish each round before editing, committing or pushing fixes. Record Claude rounds with the
companion. Save each completed verdict in a private file (the receipt). Use a unique filename
per round and keep it on retry. An incomplete round has no publishable verdict.

- For Claude approval, save the output of `<plugin-root>/scripts/check-review.sh "$THREAD" "$SHA" "$BASE" "$SPEC"`.
- For a round that requests changes, including the last one, save `codex-tuner-verdict: REQUEST_CHANGES <full SHA>`.
- For local review, use the same format with the owner's `APPROVE` or `REQUEST_CHANGES` decision.

Read [delivery routes](references/delivery.md) before the first remote write. Publish the verdict
from each receipt as soon as authorized. If the host is offline, keep the file, continue safe fixes and retry against
the original SHA before the next push.

Fix confirmed issues in scope, verify and review the new candidate. If all findings are refuted or
waived without changes, get a fresh verdict on that SHA. When rounds run out, report pending approval once
and continue safe work. Ask the user how many more rounds to allow, then have the companion skill renew the same
thread for that number.

The approved SHA needs one passing `full_test` on that exact SHA, local or CI. Reuse it when it
exists; otherwise run it. A generic green status or an earlier SHA is not that evidence. If the
check fails, fix the defect, refresh affected evidence and review the new candidate.

Integrate the target before opening the PR/MR and again after approval if it advanced, not between rounds.
Refresh affected evidence, and review each integration that follows a review in a normal round. Follow the
selected route to its authorized limit.

For coupled repositories, verify combined acceptance from the primary spec. Check all routes before
the first merge and confirm rollout prerequisites with their recorded commands. Report landed and
pending commits on partial delivery. After an observed merge follow [SDLC procedures](references/sdlc.md#merge-and-cleanup).
