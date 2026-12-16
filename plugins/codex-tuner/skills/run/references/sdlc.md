# SDLC procedures

## Shared rule in Codex

Read `.claude/rules/sdlc.md` and `sdlc.local.md` when present. Use the
[shared template](../../../assets/sdlc/rule.template.md) for missing rules and as the minimum
for branch safety. Preserve stricter repository policy.

## Tracker and boards

Use the task contract's tracker and write permissions. `tracker: none` keeps the task in its spec;
`board: none` skips project commands. Existing local issue stores, GitLab and GitHub keep their
own procedures. Authorized independently reviewed phases can use a parent issue; the implemented
sub-issue owns the branch and PR/MR.

Only update a configured board with permission. Skip board writes for local-only delivery and
tasks without an issue. Record the previous status before changing it.

- At spec approval, ensure the issue and any parent epic have cards. Set Todo only if no later
  status exists. Set an unset Priority only to an approved value.
- At work start move the issue and any unstarted parent to In Progress. Move the issue to In review
  when the PR opens and Done after the closing merge. A partial `Refs` merge returns it to In Progress.

Pass explicit limits to `gh project list`, `field-list`, and `item-list`. Cache stable field and
option IDs in repository-local instructions; refresh once after an edit failure. Report a failed
board update and continue available work. After merge, report any pending board update separately.

## Verification and plans

Use [candidate CI modes](../../spec/SKILL.md#ci-modes). A pending or paused check is not absent CI. Under
`none:<reason>`, record the local substitute on the candidate as
`codex-tuner-local-ci: <sha> <what ran>` before merge.

After a formatter or autofix, read its diff and rerun affected checks. Determine whether a defect is
pre-existing from reachability and the task-base diff. Include untracked files and consumers in review.
For audits, map the requested scope to examined areas and evidence in the existing report; name gaps.

Keep the repository's spec/archive convention and link existing issues when authorized. If a PR
archives its spec, move it before pinning review. A local handoff keeps the working spec in place.

## Merge and cleanup

Use [task resources](../../../references/resources.md) for previews and services, including when no
merge is authorized. The owner's delivery contract governs each route.

- Squash a feature into the integration target unless repository policy says otherwise. Preserve
  ancestry with merge commits inside a stack; squash when the stack lands.
- Observe the forge's merged state and literal target. For a local fast-forward, confirm that target
  now names the candidate. Synchronize only the relevant hosted target.
- Before removing an owned clean worktree or branch, confirm its tip still equals the delivered
  head. Preserve later commits and unrelated changes. Squash evidence comes from the forge's merged
  head. Keep draft and local handoff branches available.
- A merged branch is finished. Put new work on a fresh branch rather than rebasing squashed history.
