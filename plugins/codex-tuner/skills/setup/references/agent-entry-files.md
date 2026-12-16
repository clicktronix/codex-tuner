# Instruction parity

Read for a parity audit or an unexpected missing rule. Work from each repository's actual session
start directory. Count file contents observed, not filenames mentioned in prose.

- **Codex:** `codex debug prompt-input x` prints assembled input without a model call. Inspect the
  instruction blocks, including global instructions. A project-directory header does not enumerate
  every contributing file. Codex's native chain uses a nonempty `AGENTS.override.md` before AGENTS.md;
  `.claude/rules` needs the repository's loading instruction.
- **Claude Code:** `claude -p '/context all' --output-format json --no-session-persistence` reports
  Memory Files in a fresh CLI session. In an existing interactive session use `/context all` there.
  Record which session was observed. Rules with `paths` load on matching files; a new session's list
  is not the eventual list after working across the repository.

Inventory root/nested instructions, `.claude/rules`, and linked documentation. Compare each location
with both observations. Report: loaded automatically; reachable through a loaded instruction;
conditional on matching files; or not observed. A readable rule and an instruction to read it do not
prove later model adherence. Do not infer parity from doctor directory rows alone.

Sources: [Codex instructions](https://developers.openai.com/codex/guides/agents-md),
[Claude memory and AGENTS.md](https://code.claude.com/docs/en/memory).
