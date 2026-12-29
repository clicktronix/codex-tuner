# SDLC procedures

## Shared rule in Codex

Read `.claude/rules/sdlc.md` and `sdlc.local.md` when present. Use the
[shared template](../../../assets/sdlc/rule.template.md) for missing rules and as the minimum
for branch safety. Preserve stricter repository policy.

## Tracker and boards

Use the spec's tracker and write permissions or the [delivery rules without a spec](../../delivery/SKILL.md#without-a-tracked-spec). `tracker: none` keeps the task in its spec.
Existing local issue stores, GitLab and GitHub keep their own procedures. Phases reviewed separately
may share a parent issue; the implemented sub-issue owns the branch and PR/MR.

The board line of the [shared template](../../../assets/sdlc/rule.template.md#pull-requests) says when to
skip the board and which status follows which event; the repository's rule only overrides it. In addition:

- At spec approval, add missing cards for the issue and its parent epic, and set Todo where the status
  is unset. Set an unset Priority only to an approved value.
- At work start also move any unstarted parent to In Progress.

Pass explicit limits to `gh project list`, `field-list`, and `item-list`. Cache stable field and
option IDs in repository-local instructions; refresh once after an edit failure. Report a failed
board update and continue available work. After merge, report any pending board update separately.

## Verification and plans

Use [candidate CI modes](../../spec/SKILL.md#ci-modes). A pending or paused check is not absent CI.

After a formatter or autofix, read its diff and rerun affected checks. Include untracked files and
consumers in review.

Keep the repository's spec/archive convention and link existing issues when authorized. A local
handoff keeps the working spec in place.

## Merge and cleanup

Use [task resources](../../../references/resources.md) for previews and services, including when no
merge is authorized.

- Observe the forge's merged state and literal target. For a local fast-forward, confirm that target
  now names the candidate.
- Remove an owned worktree or branch only when its tip equals the head that was merged and
  `git status --ignored` shows nothing worth keeping. Keep draft and local handoff branches available.
- A merged branch is finished. Put new work on a fresh branch rather than rebasing squashed history.
