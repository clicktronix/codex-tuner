---
name: run
description: Implement or resume a task, verify and review it, then deliver as authorized.
---

# Run a task

Use `[--auto | --local-only] <spec | task>`. Resume from the spec, branch, PR/MR and review
thread. If already merged, reconcile the result. For planning or review alone, return that deliverable.
`<plugin-root>` is two directories above this skill's directory.

## 1. Establish the scope

For each repository, follow its root agent-rules block or, if absent, the
[bundled rule-loading instructions](../../assets/agent-rules/instruction.md).
Read the spec, affected code and consumers. Check the target and task branches and follow
[SDLC procedures](references/sdlc.md) for rules, tracking and cleanup.

If implementation lacks a spec, write a short [spec](../spec/SKILL.md) on the task branch.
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
Continue local work while authentication, remote access, permissions or human checks are pending.
Ask once at the point of need unless the user reserved the action.

Before any merge, with or without `--auto`:

- Close each `[eyes]` criterion with a person's look, the machine replacement the spec names or the
  owner's waiver. Note it in the verification record, not in the reviewed spec.
- Confirm the spec's `rollout` prerequisite with its command.

## 2. Implement and prove

Run the spec's first failing check and confirm it fails for the expected reason. For docs or
configuration, record an observable baseline. Implement the change, run focused checks and
[verify acceptance](../../references/verification.md), including failure cases.

When delegation is authorized, run independent pieces of work with disjoint ownership in parallel.
Handle a lone piece yourself unless isolation helps, for example with large debugging logs.
Delegated agents run `target_test`. You integrate their work, run full suites and start containers.

Follow [task resources](../../references/resources.md) for previews and containers. Heavy checks go
through `<plugin-root>/scripts/heavy.sh` [as described there](../../references/resources.md#heavy-checks).

With `full_test_cadence: per-candidate` (default), run `full_test` on the candidate that enters the
first review round and run focused checks between rounds. With `per-batch`, also run it after each
integration of delegated work. Record the command, candidate and result. Include required e2e checks.

## 3. Verify the actual candidate

Read the full diff, including staged, unstaged, untracked and generated files. Finalize the spec
path before review. When permitted, stage intended paths, inspect the staged diff, commit on the task
branch and integrate the target. Offline, use the known base and mark this pending. Then record the
base, full HEAD and tree. For a committed candidate, before the first round run
`python3 <plugin-root>/scripts/delivery_spec.py <SHA> <spec>`; it must exit 0.
For a `--local-only` run, pass `--local-only` before the SHA. Older plans with a pending host
then stay local. Resolve the host and validate again without this flag before publication.

Run [verify](../verify/SKILL.md) on that commit or the actual worktree. Supply the spec, base,
checkout, prior checks and a private evidence file outside the checkout. Read the record,
including unproved criteria and user decisions. After each fix, identify the new candidate and
recheck affected criteria.

## 4. Review proportionally

Review the full task diff against the agreed outcome and repository standards. Run
[deep-review](../deep-review/SKILL.md) once, on the first candidate, when the diff has at least 15
production files or 500 production lines, spans several repositories or services, or touches a
sensitive surface: authentication, secrets, migrations, destructive data operations, public APIs,
persisted schemas, billing, or CI and deployment. A mechanical change off those surfaces needs only
your own check instead. Deep-review does not replace the review in step 5. If a reviewer is
unavailable, review locally and keep required approval pending. Validate findings against
the source and consumers. Retain evidence for refuted findings.

For uncommitted or local-only work, return the base, changed and new paths, acceptance evidence,
findings and next reserved action. Only a clean commit can receive approval for a specific SHA.
If publication is reserved, do not publish the review.

## 5. Review rounds and delivery

Follow the spec's `review` mode. `claude`, the default on hosted routes, uses the authorized
read-only companion. `local` requires the owner's decision on this commit.

For Claude review, keep the thread, literal initial base and tracked spec fixed. Pass the evidence
file and gaps with the request. Pass `--cap` only to open a thread with an agreed smaller limit;
omit it afterwards.

```text
$codex-cc-triage:claude-review --required --base <base-sha> --spec "<spec-path>" --thread <thread> Review the complete candidate and its acceptance evidence. Evidence: <file>. Gaps: <list or none>.
```

Finish each round before editing, committing or pushing fixes. Record Claude rounds with the
companion. Save each completed verdict in a private file (the receipt). Use a unique filename
per round and keep it on retry. An incomplete round has no publishable verdict.

- For Claude approval, save the output of `<plugin-root>/scripts/check-review.sh "$THREAD" "$SHA" "$BASE" "$SPEC"`.
- For a round that requests changes, including the last one, save `codex-tuner-verdict: REQUEST_CHANGES <full SHA>`.
- For local review, use the same format with the owner's `APPROVE` or `REQUEST_CHANGES` decision.

Read [delivery routes](references/delivery.md) before the first remote write. Once a round is
recorded, push its candidate when authorized, then publish the verdict from its receipt. If the
host is offline, keep the receipt, continue safe fixes and publish it after a push that contains its SHA.

Fix confirmed issues in scope, integrate the target if it advanced, then verify and review the new
candidate. If all findings are refuted or waived without changes, get a fresh verdict on that SHA.
When rounds run out, report pending approval once and continue safe work. Ask the user
how many more rounds to allow (1 to 7), then have the companion renew the same thread with
`--rounds <n>`.

The approved SHA needs one passing `full_test` on that exact SHA, local or CI. Reuse it when it
exists; otherwise run it. A generic green status or an earlier SHA is not that evidence. If the
check fails, fix the defect, refresh affected evidence and review the new candidate.

If the target advanced after approval, integrate it before the merge or its preflight, refresh
affected evidence and review the result in a normal round. Follow the selected route to its
authorized limit.

For coupled repositories, verify combined acceptance from the primary spec and check all routes
before the first merge. Report landed and pending commits on partial delivery. After an observed
merge follow [SDLC procedures](references/sdlc.md#merge-and-cleanup).
