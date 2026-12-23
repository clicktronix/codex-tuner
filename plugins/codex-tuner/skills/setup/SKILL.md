---
name: setup
description: Diagnose Codex plugins, repository rules, instruction parity and delivery readiness, or configure the requested setup.
---

# Setup

Use `[doctor|install] [plugin|companions|agent-rules|parity|sdlc|docs|testing]`.
For unknown arguments, list these options and stop.

Default to read-only `doctor`. Always run the common report, then inspect the selected node
and its prerequisites or all nodes if omitted. `install` adds missing files and updates the managed
agent-rules block; run `check` first and show its diff. Show policy conflicts for manual resolution.

Resolve `<plugin-root>` two directories above this skill's directory. Use absolute paths for the
starting directory (`<start-dir>`) and its Git root (`<repo>`), which may differ.

## Doctor

Run `python3 <plugin-root>/scripts/setup/doctor.py --repo <start-dir>`. Exit 0 can include
unverified items (`WARN`). Exit 1 means a `MISS` or doctor could not finish. External observations default to a ten-second timeout.
Identify which steps each missing capability blocks. Check instruction parity, test coverage and
hook trust separately.

## Plugin and companions

Check `codex plugin list --json --marketplace <name>` for codex-tuner and codex-cc-triage.
If Codex cannot load its configuration, resolve that error before diagnosing plugin availability.
Claude review requires codex-cc-triage 0.8.0+ and an authenticated Claude CLI. Check
`claude --version`, authentication and the review skill without calling a model. Preserve
review state and round caps.

Install or upgrade a plugin only on explicit request. Bare `install` covers repository files only.
Set `name=codex-tuner` for `plugin` or `name=codex-cc-triage` for `companions`.
Choose the matching marketplace command, then add the plugin.

```sh
codex plugin marketplace add "clicktronix/$name" --ref main  # missing marketplace
codex plugin marketplace upgrade "$name"                    # existing marketplace
codex plugin add "$name@$name"
```

Re-list plugins after changes and start a fresh session. Diagnose upgrade failures without
deleting the installation.

## Repository instructions and parity

Run `python3 <plugin-root>/scripts/agent-rules-setup.py check --repo <repo>`. In install mode use
`install`. It adds a missing block, moves a block to the top and replaces one that differs from the
[bundled text](../../assets/agent-rules/instruction.md), respecting a nonempty
root `AGENTS.override.md`. Check exits 1 for a missing, misplaced or outdated block. Exit 2 means a
conflict or failed operation. Leave conflicts and blocks after Markdown
fences to the owner. Read applicable rules and linked contracts. Restart the session after edits.

For missing rules or a parity audit, [compare actual Codex and Claude inputs](references/agent-entry-files.md).
For requested cleanup use `writing-for-agents` or the [instruction audit](references/instruction-audit.md).
Ask only about unresolved policy choices.

## SDLC and documentation

For `sdlc` follow [shared SDLC setup](references/sdlc.md).

For `docs` run `bash <plugin-root>/scripts/spec-dir.sh --docs-pointer` from the target checkout.
A read error, repeated key or empty value needs manual resolution. Leave linked files and
invalid answers untouched. In install mode, only a successful empty result permits adding
the key. Obtain the answer and append `docs: <folder|url|none>` to `.claude/rules/sdlc.local.md`,
creating the file if needed.

Read a folder's README or index, open a URL, or skip docs for `none`. A path under `docs/`
or `wiki/` selects that root for specs. The helper preserves existing PLANS/plans spelling.

## Testing and delivery

Inspect the test runbook, package scripts, Makefile and CI. Report missing commands, services,
limits or runbook. In install mode fill gaps in an existing runbook. Select checks using
[the spec](../spec/SKILL.md).

Check the authorized delivery route, host CLI and login without writing to trackers or boards.
For previews and services inspect [lifecycle hooks](../../references/resources.md).

Report each requested node as current, changed, blocked or unobserved with evidence and next steps.
