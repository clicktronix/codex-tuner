# Shared files and host differences

The [source pin](../cc-tuner-source.json) names the cc-tuner revision and lists the five files copied
byte for byte. Update the revision and hashes together when syncing.

| Area | Alignment | Codex-specific behavior retained |
|---|---|---|
| Public skills | spec, run, deep-review, verify, setup | `$codex-tuner:<name>` and agents/openai.yaml |
| Shared rule loading | identical current block | Codex installer respects override precedence |
| SDLC | identical standalone template and formatting check | Codex preserves existing files and shows content changes for manual review. |
| Docs pointer | identical reader, docs/wiki root and directory case | Codex rejects repeated or blank keys before reading. One contract plus native plan |
| Doctor | current configuration and readiness | installed plugin JSON and prompt-input from Codex; no Claude task-tool/statusline checks |
| Verification cadence | focused units, full assembled candidate, final SHA evidence | the agent follows the schedule without Claude hooks |
| Heavy checks | already identical | existing machine-wide queue and lifecycle resources |
| Delivery | verify the reviewed commit | `--auto` grants no merge permission. Keep companion review, receipts and GitHub/GitLab/local routes. No integration or closing round: every new candidate uses a counted round |

When delegation is authorized, run independent work in parallel. Claude Code uses
its own hooks to observe overlapping units. Codex keeps native planning and resource handling.
