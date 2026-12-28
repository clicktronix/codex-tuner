# Acceptance evidence

## Account for every criterion

1. Read the agreed criteria, complete diff, affected consumers and project runbook.
   [Choose evidence](#choose-evidence) for each claim using existing commands and fixtures.
2. Reuse earlier results when the code, dependencies, configuration and environment still
   cover the candidate. Cite the source and explain why. Rerun affected checks for changed
   inputs, missing proof or uncertainty. Verification alone requires no second full suite.
3. For a running service, confirm the instance, build and data match the candidate.
   If uncertain, start an isolated instance or report the gap. [Check test setup](../skills/run/SKILL.md#2-implement-and-prove).
   Confirm the intended cases ran and asserted the behaviour. Skipped or empty runs prove nothing.
4. If a runbook step fails, check the build and prerequisites. Use the agreed criterion to
   distinguish stale instructions, a broken test tool and a product regression. Keep the
   criterion unchanged.

## Choose evidence

Use only checks that address the agreed criteria. Tests count when they exercise the required path.
Use [disposable environments](resources.md) for repeated writes, process termination and injected failures.

| Claim | Check |
| --- | --- |
| UI interaction | Exercise the changed flow in a browser. Check console errors and failed requests. Reach, operate and leave changed controls by keyboard with visible focus. |
| Saved data | Reload and read back the stored value. If duplicates matter, submit again while the first save is pending and count the resulting records. |
| Endpoint | Send a real request through the changed path. Check the status and response body. |
| Concurrency | Use competing clients and check the resulting state. |
| Retryable write | Test concurrent duplicates. Separately, drop the response after success and trigger the real client's retry. Verify one effect per operation. With idempotency keys, verify retries reuse the key and a separate operation with identical inputs gets its own key and effect. |
| Crash recovery | Terminate the worker at the failure point. Check persisted state from a fresh process. A caught exception exercises a different path. |
| Performance | Alternate base and candidate with equivalent inputs, cache state and measurement budget. Validate completed work and outputs. Report errors, run count, median and spread. If noise could explain the gain, the improvement remains unproved. |
| Intermittent failure | Run the same number of attempts before and after. Report failures and total attempts for each. |
| Changed CI gate | Run the CI command on isolated fixtures. Clean input must pass. A violation and a checker error must each block. Test both sides of any threshold. For a build guard, inspect the artefact too. |

## Record the result

Write a private file outside the candidate. For a clean commit, start with
`codex-tuner-verified: <full candidate SHA>`. For uncommitted work identify the base, actual
diff and new files. Keep that record local. Refresh the record for each new candidate.

Use a compact table or the project's format. For each criterion give the command or interaction,
observed result and checked revision or worktree. Distinguish live observations, tests, fixtures,
mocks, static inspection and pending human decisions. Simulated events cannot establish native
browser behaviour. Name prerequisites supplied by hand and those still missing on the target.
Omit secret and personal values. Publish only when authorized.

Mark each criterion without decisive evidence `NOT PROVED: <what is missing>`.
Keep failures and owner decisions beside the affected criterion. Reviewers check coverage
and evidence against the criteria and candidate. Resolve blocking gaps before claiming completion.

## Visual acceptance

Read the repository's design rules and the task's agreed reference or direction. Keep product
tokens, components and layout requirements in the repository; record the task's target screens,
states, roles and viewports in its spec, selecting only those affected by the change.

For a new visual direction or substantial redesign, inspect the reference's composition,
typography, density, colour and interaction or motion. Build and inspect one representative screen
with realistic content and shared chrome, or a short finished motion segment, before applying the
direction broadly. Resolve an unsettled visual choice with the user; an already agreed direction
does not need another approval.

For ordinary UI changes, inspect the changed screen against existing requirements. Exercise the
affected states and capture layout evidence through the repository's browser procedure. Compare
the rendered result with the agreed direction, record concrete discrepancies and fix them before
calling visual acceptance complete. For motion, inspect playback and transitions as well as frames.

Record visual observations separately from technical checks in the same acceptance record. Build,
accessibility checks and image snapshots prove their measured properties; they do not decide
composition, readability or fidelity to a reference. An open human-only judgement is an `[eyes]`
criterion and [holds the merge](../skills/delivery/SKILL.md#finish-at-the-authorized-stage).
