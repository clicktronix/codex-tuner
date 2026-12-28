---
name: deep-review
description: Review a high-risk or cross-boundary change against its complete candidate, callers, data invariants, and verification evidence, including a standalone audit request.
---

# Deep Review

Before review, follow each repository's root agent-rules block or, if absent, the
[bundled rule-loading instructions](../../assets/agent-rules/instruction.md).

Identify the comparison base and candidate SHA, the spec or requested outcome, and the verification record. For a working-tree audit also include staged, unstaged and untracked changes and label the result with its actual scope. A required approval needs a clean candidate.

For a committed candidate, resolve both refs to literal SHAs and capture the inventory from the repository root:

```bash
scratch="$(mktemp -d)"; echo "$scratch"
git --literal-pathspecs diff --name-status -z --find-renames --ignore-submodules=none "$base...$candidate" > "$scratch/changed.z"
git --literal-pathspecs diff --no-ext-diff --no-textconv --find-renames --ignore-submodules=none --submodule=short "$base...$candidate" > "$scratch/candidate.diff"
```

- For a worktree audit, inspect both staged and unstaged diffs and read the untracked files from `git ls-files --others --exclude-standard -z`.
- Include both endpoints of renames. Inspect submodule, binary and generated changes with the corresponding repository tools.
- Group large changes by boundary. Assign independent areas to authorized read-only reviewers when available. Otherwise review sequentially. Reconcile overlaps and cover unassigned paths yourself.
- Give each reviewer their paths, the relevant questions from step 2, the candidate, contract, constraints and evidence, including counterexamples. Omit your expected verdict.
- Compare the paths you examined with the inventory and report what you skipped.

1. Trace the complete diff to affected consumers and persistent data. Include repository-specific rules and changes to public behaviour.
2. Inspect correctness, ownership boundaries, data handling, failure recovery and verification.
   - What if an operation succeeded before a timeout?
   - Who supplied each input? What authorizes deletion of the selected resource?
   - Would a test fail on broken behaviour and survive an internal refactor?
   - Which decisions did a refactor remove or move to callers? Can a fallback hide invalid state?
3. For each finding identify the trigger, affected caller if any, user-visible effect, location and evidence. Test the scenario where feasible.
4. Return confirmed findings, refuted hypotheses that materially affected the review, and specific coverage gaps. For a review request, report findings. After an authorized fix, verify the new candidate.
