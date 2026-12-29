---
name: setup
description: Diagnose Codex plugins, repository rules, instruction parity and delivery readiness, or configure the requested setup.
---

# Setup

Use `[doctor|install] [plugin|companions|agent-rules|parity|sdlc|docs|testing|heavy-commands]`.
For unknown arguments, list these options and stop.

The second argument selects a section below; without it, take them all. Default to read-only
`doctor`, and always start with its script. `install` makes the changes the selected section
describes: show the diff of repository files first, and leave policy conflicts to the owner.

Resolve `<plugin-root>` two directories above this skill's directory. Use absolute paths for the
starting directory (`<start-dir>`) and its Git root (`<repo>`), which may differ.

## Doctor

Run `python3 <plugin-root>/scripts/setup/doctor.py --repo <start-dir>`. Exit 0 can include
unverified items (`WARN`). Exit 1 means a `MISS` or doctor could not finish.
Identify which steps each missing capability blocks. Check instruction parity, test coverage and
hook trust (`/hooks`) separately.

## Plugin and companions

Check `codex plugin list --json --marketplace <name>` for codex-tuner and codex-cc-triage.
If Codex cannot load its configuration, resolve that error before diagnosing plugin availability.
Claude review requires codex-cc-triage 0.10.0+ and an authenticated Claude CLI. Check
`claude --version`, authentication and the review skill without calling a model.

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

Run `python3 <plugin-root>/scripts/agent-rules-setup.py check --repo <repo>`. It exits 1 with a diff
for a missing, misplaced or outdated block and 2 for a conflict or failed operation. In install mode,
first move text an owner wrote between the markers outside them, then run `install`. It puts
the [bundled block](../../assets/agent-rules/instruction.md) at the top, replaces one that differs and respects
a nonempty root `AGENTS.override.md`. If the block comes from a newer cc-tuner, upgrade this plugin
instead. Leave conflicts and blocks after Markdown fences to the owner. Read applicable rules and
their links. Restart the session after edits.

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

## Heavy commands

Use the shared `.claude/cc-tuner/heavy-commands` file at the Git root. Check the runbook,
Makefile, justfile, package scripts and Python runners against the
[heavy check rules](../../references/resources.md#heavy-checks). Include aliases for full suites,
builds and slow project-wide checks. Skip fast checks and individual files.

In `doctor`, report the entry count or missing list and any gaps. In `install`, show the proposed
diff first. After approval, create the file or append missing prefixes, one per line. Preserve
existing entries and comments. The list belongs in version control so other worktrees get it.
Include it in the next authorized commit. Never follow a symlink or overwrite a concurrent edit.
Rerun doctor and check a full command and a focused variant with the matcher.

## Testing and delivery

Trace local and CI commands through the runbook, package scripts and Makefile. Report missing
commands, services, limits or runbook and checks that never run where required. The owner
decides whether to enable them. In install mode fill gaps in an existing runbook.

Check the authorized delivery route, host CLI and login without writing to trackers or boards.
For previews and services inspect [lifecycle hooks](../../references/resources.md).

Report each selected section as current, changed, blocked or unobserved with evidence and next steps.
