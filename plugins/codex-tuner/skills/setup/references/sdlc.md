# Shared SDLC setup

Both plugins use the [same rule](../../run/references/sdlc.md#shared-rule-in-codex) in `.claude/rules`.
Formatting changes alone count as current. A missing final newline still counts as a difference.
The root agent-rules block tells Codex to read these files.

1. Run `python3 <plugin-root>/scripts/setup/sdlc.py check --repo <repo>`.
   Exit 1 means missing files or a differing rule. Exit 2 means an ownership or operation error.
2. In install mode, replace `check` with `install`. A content change returns 1 with a diff and
   leaves both files untouched: with the user's agreement replace the rule with the bundled template,
   moving local changes to `sdlc.local.md`. Otherwise the installer creates missing files atomically,
   including `sdlc.local.md` when the shared rule is current.
3. Preserve existing answers. In install mode record agreed attribution, tracker, board and
   delivery choices in repository policy or `sdlc.local.md`. Rerun check and doctor after edits.
