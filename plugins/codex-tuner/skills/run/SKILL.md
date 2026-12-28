---
name: run
description: Implement or resume an agreed task, verify the result and hand it to delivery.
---

# Run a task

Use `[--auto | --local-only] <spec | task>`. For status, comments, readiness or merge on an existing
PR or MR, start in [delivery](../delivery/SKILL.md). For planning or review alone, return that deliverable.
Resume implementation from the spec, branch, PR/MR and review thread. If merged, reconcile and stop.
`<plugin-root>` is two directories above this skill's directory.

## 1. Establish the scope

For each repository, follow its root agent-rules block or, if absent, the
[bundled rule-loading instructions](../../assets/agent-rules/instruction.md).
Apply [delivery scope](../delivery/SKILL.md#delivery-scope) before any write.
Read the spec, affected code and consumers. Check the target and task branches and follow
[SDLC procedures](references/sdlc.md) for rules, tracking and cleanup.

If implementation lacks a spec, write a short [spec](../spec/SKILL.md) on the task branch.
Reuse settled decisions. Ask only about consequential gaps. When the owner reserves commits, use
an uncommitted spec and `--local-only`. Track substantial work, acceptance, checks, review and
delivery in the native plan. Use Goal mode only when requested and available.

## 2. Implement and prove

Follow the closest applicable example, if any. Cite `path:line` and explain deviations in the plan or brief.
Follow each checkout's documented test setup. Check fixtures and environment variable names.
Missing untracked files can silently skip tests. Report missing prerequisites and skipped checks.

Run any planned diagnostic first. Use its result to define any missing check.
Before implementation, confirm the expected failure or record the spec's baseline.
Compare baseline cases again after the change.
For performance work, identify the bottleneck first.

Derive expected values from the spec, a worked example or a known literal, and mock behaviour
from real responses or documentation. When an existing test fails, name the contract it protects
and explain any changed expectation. If two fixes fail the same check, look for a shared
assumption. Before reusing it, test a prediction that would fail if it were false.

Implement the change, run focused checks and [verify acceptance](../../references/verification.md),
including failure cases. For each optimisation, record the measurements and decision.
Remove your edits when evidence refutes their premise, including isolated optimisations
that break behaviour or yield no measurable gain.
Preserve independent fixes.

When delegation is authorized, run independent pieces of work with disjoint ownership in parallel.
Handle a lone piece yourself unless isolation helps, for example with large debugging logs.
Delegated agents run `target_test`. You integrate their work, run full suites and start containers.
On resume and after each return, check [active owners](../../references/resources.md#concurrent-tasks)
and the integrated result. Start dependent work only once its prerequisite passes there.

Follow [task resources](../../references/resources.md) for previews and containers. Heavy checks go
through `<plugin-root>/scripts/heavy.sh` [as described there](../../references/resources.md#heavy-checks).

With `full_test_cadence: per-candidate` (default), run `full_test` on the candidate that enters the
first review round and run focused checks between rounds. With `per-batch`, also run it after each
integration of delegated work. Record the command, candidate and result. Include required e2e checks.

## 3. Verify the actual candidate

Read the full diff, including staged, unstaged, untracked and generated files. Finalize the spec
path before review. When permitted, stage intended paths, inspect the staged diff, commit on the task
branch and integrate the target. Offline, use the known base and mark this pending. Then record the
base, full HEAD and tree. For a commit, [validate the candidate](../delivery/SKILL.md#validate-the-candidate).

Run [verify](../verify/SKILL.md) on that commit or the actual worktree. Supply the spec, base,
checkout, prior checks and a private evidence file outside the checkout. Read the record,
including unproved criteria and user decisions. After each fix, identify the new candidate and
recheck affected criteria.

## 4. Hand off to delivery

Continue in [delivery](../delivery/SKILL.md#review-the-candidate) with the checkout, spec path, base,
candidate, verification file, test results and review thread. Preserve the authorized scope and flags.
A local handoff ends after the local review.
