# Delivery routes

Read the task and repository permissions first. A local handoff ends before push, board changes,
comments and PR/MR creation. If an already agreed destination is temporarily unavailable, keep the
verified candidate and its receipts locally. For merges and merge handoffs, follow
[rollout](../SKILL.md#rollout).

## Hosted delivery

From the candidate checkout run `python3 "<plugin-root>/scripts/destination.py"`. It prints
`REMOTE`, `FORGE` (the hostname) and `PROJECT`, tab-separated. `CODEX_TUNER_REMOTE` selects an
explicit remote. Resolve ambiguity before publishing and authenticate the CLI to that hostname.
Confirm the destination against the task. Use it explicitly for every push, fetch and forge call.
For a fork, hand off publication. The checked routes assume a single project.

With a spec, take `BRANCH`, `TARGET`, `STRATEGY` and `CI_MODE` from its delivery fields.
[Without one](../SKILL.md#without-a-tracked-spec), keep the existing request and its original
branches. Use the same evidence, CI and approval checks below. Never create a new request in this mode.

`SPEC` is the tracked repository-relative path, when present. `THREAD` is the required review
thread or `local` for local review. `SHA` and `BASE` are the reviewed head and comparison base. Keep the verification record in
`VERIFY_FILE` and the verdict in a unique `ROUND_FILE`.

Look up the request by project, source branch and target before creation. Match the head SHA
before publishing evidence. If creation times out, repeat the lookup. Stop if the lookup fails or is ambiguous. Reuse the matching request and reconcile an observed merge. Stop on
conflicting identities or unexpected head changes. Keep draft-only requests in draft.

### GitHub

Set `REPO="$FORGE/$PROJECT"`. Pass `--repo "$REPO"` to each `gh pr` command. Use
`git push "$REMOTE" "HEAD:refs/heads/$BRANCH"` and `gh pr create --draft --base "$TARGET"
--head "$BRANCH" --title "$TITLE" --body-file "$BODY" --repo "$REPO"` for a new draft.
Confirm the PR's head equals the verified candidate.

Publish the verifier's exact file as a PR comment with
`gh pr comment "$PR" --repo "$REPO" --body-file "$VERIFY_FILE"`. Pass the receipt to the
publisher, which reuses a published round on retry.

```bash
# Choose one form.
python3 "<plugin-root>/scripts/finish-review.py" "$ROUND_FILE" --pr "$PR" --spec "$SPEC"
python3 "<plugin-root>/scripts/finish-review.py" "$ROUND_FILE" --pr "$PR" --no-spec "$BRANCH" "$TARGET"
```

Omit `--pr` to retain a local receipt. Under `ci: none:<reason>`, publish the substitute's command
and observed result from a file starting `codex-tuner-local-ci: <SHA> <command and result>`.
List the acceptance evidence and outstanding gaps. Run `gh pr ready` only when ready/open publication is
authorized. Draft-only runs leave the draft intact and identify any checks that await readiness.

For merge handoff run the command below with `--check-only`. For an authorized merge use the same
command without that flag.

```bash
# Use the same form as the verdict.
bash "<plugin-root>/scripts/merge.sh" --check-only --ci "$CI_MODE" "$PR" "$STRATEGY" "$SHA" "$THREAD" "$BASE" "$SPEC"
bash "<plugin-root>/scripts/merge.sh" --check-only --ci "$CI_MODE" --no-spec "$BRANCH" "$TARGET" "$PR" "$STRATEGY" "$SHA" "$BASE"
```

The gate checks the candidate, approval, verdict and CI. A standing request for changes from
an owner, member or collaborator blocks the merge. The preflight names GitHub's own state separately: a PR that waits only for a
person's approval or the merge queue is ready for handoff.
Observe the PR's final state and merged head before cleanup. GitHub may queue a merge on a
protected branch. A queued request is pending until the forge reports `MERGED`.

### GitLab

Use `glab` when installed and authenticated to the confirmed GitLab host. Set
`PROJECT_ID=$(jq -rn --arg p "$PROJECT" '$p|@uri')` and `MR_API="projects/$PROJECT_ID/merge_requests/$IID"`.
Pass `--hostname "$FORGE"` to `glab api` and `--repo "https://$FORGE/$PROJECT"` to `glab mr`.

1. Confirm an existing MR's identity before pushing. With publication authorized, push the
   named branch. Reuse its MR or open it using
   `glab mr create --draft --source-branch "$BRANCH" --target-branch "$TARGET"` with the selected
   project, title and description. Read the MR by API. Check `state=opened`, source and target project
   IDs, both branches and `sha=$SHA`. A draft stays a draft under draft-only authority.
2. In Claude mode run `<plugin-root>/scripts/check-review.sh "$THREAD" "$SHA" "$BASE" "$SPEC"` on the clean approved
   candidate before recording approval. Publish the verification file and each verdict as MR notes from files.
   Use `jq -Rs '{body:.}' < "$FILE" | glab api "$MR_API/notes" --hostname "$FORGE" --method POST --input -`.
   Give each verdict note the first line `codex-tuner-verdict: <verdict> <SHA>` and a separate
   `<!-- codex-tuner-round: <claim or unique local round ID> -->` line. Without a spec, keep
   the receipt's scope on line two, before the round ID. On retry read all notes first
   and reuse the same author's matching round. Preserve the judged SHA when the MR advances.
3. Mark a draft ready only when authorized. Read all pages of MR notes and select the authenticated
   author's latest verdict for this SHA, ordered by creation time and ID. Require APPROVE and the
   corresponding verification evidence. Without a spec, check that verdict's source, target
   and comparison base against the pinned values. Read the MR's current
   [approval state](https://docs.gitlab.com/api/merge_request_approvals/) and respect required people,
   unresolved threads and merge checks. A pending required approval remains a human handoff.
4. Read `head_pipeline`. For both `required` and `any` on GitLab, require a successful
   target-project pipeline on the exact head. For a
   merged-results pipeline, fetch its merge ref and prove the pipeline commit's second parent is the
   candidate. Under `none:<reason>`, require an absent pipeline and the author's exact-SHA
   `codex-tuner-local-ci` note. A failed, pending or skipped pipeline blocks the merge.
5. Fetch the pinned target using the selected remote. Require its current tip to be an ancestor of
   the candidate. Check the project's squash policy permits the chosen strategy. Re-read the head,
   branches, project IDs, target tip, CI, approvals and notes before handoff and again immediately before
   merge. Require the original `target_branch`, `source_branch`, head SHA and open, non-draft state.
   Stop if the target changed, even at the same SHA. Pass the exact head and explicit squash
   setting in the [merge API](https://docs.gitlab.com/api/merge_requests/#merge-a-merge-request).

   ```bash
   glab api "$MR_API/merge" --hostname "$FORGE" --method PUT -f sha="$SHA" -F squash="$SQUASH"
   ```

   Set `SQUASH=true` for squash and `false` for merge. A handoff stops before this write and retains
   the complete checks above. Confirm the MR reports `merged` before reconciling the tracker.

## Local Git target

For a local handoff, preserve the user's checkout and return the evidence. A local merge is
fast-forward only. With a spec require `host: local`, `delivery: merge`, `merge: ff`,
`review: claude` or `review: local`, and `ci: none:<reason>`. Without one require the
default branch or agreed target and the owner's approval of the local CI substitute. Use your own verdict.
Use a clean committed candidate and its declared target. Verify as usual and run the named local
CI substitute. Save each record on the judged commit with
`git notes --ref=codex-tuner append -F "$FILE" "$SHA"`. The records are the verifier's exact-SHA
file, the verdict including any scope line, and `codex-tuner-local-ci: <SHA> <command and result>`.
For Claude approval, use only the first line from
`python3 "<plugin-root>/scripts/finish-review.py" "$ROUND_FILE"`, which converts the receipt
to `codex-tuner-verdict: APPROVE <SHA>`. On retry, append a verdict only if it
differs from the last recorded verdict or scope.

Use the local gate below for a preflight. Omit `--check-only` only when merge is authorized.
The gate checks the local target and notes, runs the companion check when declared, and
fast-forwards a clean target worktree or atomically advances an unchecked-out ref. A dirty target
stays with its owner.

```bash
# Choose one form.
python3 "<plugin-root>/scripts/local-merge.py" --check-only "$SHA" "$THREAD" "$BASE" "$SPEC"
python3 "<plugin-root>/scripts/local-merge.py" --check-only --no-spec "$BRANCH" "$TARGET" "$SHA" local "$BASE"
```

Confirm the target ref equals the reviewed SHA after the merge. This route performs no remote write.
