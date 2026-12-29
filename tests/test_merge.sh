#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MERGE="$ROOT/plugins/codex-tuner/scripts/merge.sh"
T="$(mktemp -d)"
export TMPDIR="$T"
trap 'rm -rf "$T"' EXIT
REPO="$T/repo"; BIN="$T/bin"; REVIEWER="$T/reviewer"
mkdir -p "$REPO/docs" "$BIN" "$REVIEWER/scripts" "$REVIEWER/.codex-plugin"
printf '{"name":"codex-cc-triage","version":"0.7.1"}\n' > "$REVIEWER/.codex-plugin/plugin.json"
export CODEX_HOME="$T/codex-home"

(
  cd "$REPO"
  git init -q -b main
  git config user.email test@example.com
  git config user.name test
  git remote add origin https://example.invalid/team/repo.git
  git config protocol.https.allow never
  printf 'base\n' > base.txt
  git add base.txt
  git commit -qm base
  printf '# Spec\n\n## Delivery\ntarget: main\nbranch: task\n' > docs/spec.md
  for field in host review delivery; do
    { cat docs/spec.md; printf '%s: one\n%s: two\n' "$field" "$field"; } > "docs/dupe-$field.md"
  done
  cp docs/spec.md 'docs/План работы.md'
  { cat docs/spec.md; printf 'ci: any\n'; } > docs/any.md
  { cat docs/spec.md; printf 'ci: none:manual\n'; } > docs/none.md
  { cat docs/spec.md; printf 'ci: none:manual runner, minutes are paid\n'; } > docs/paid.md
  { cat docs/spec.md; printf 'merge: squash\nci: any — all reported checks on the candidate\n'; } > docs/legacy.md
  printf '# Spec\n\n## Delivery\ntarget: main\nbranch: task\nhost: github\ndelivery: draft\nreview: local\nmerge: squash\nci: required\n' > docs/draft.md
  printf '# Spec\n\n## Delivery\ntarget: main\nbranch: task\nhost: github\nreview: claude\nmerge: squash\nci: none:no hosted runner — tests run locally\n' > docs/dash.md
  printf 'candidate\n' > feature.txt
  git add docs feature.txt
  git commit -qm candidate
)
SHA="$(git -C "$REPO" rev-parse HEAD)"
BASE="$(git -C "$REPO" rev-parse HEAD^)"
# An advanced target: a commit on top of the reviewed base that the candidate does NOT contain.
(
  cd "$REPO"
  git checkout -q -b advanced "$BASE"
  printf 'advanced\n' > advanced.txt
  git add advanced.txt
  git commit -qm 'target advanced'
  git checkout -q main
)
ADVANCED="$(git -C "$REPO" rev-parse advanced)"
# A tag that carries the target's name must not stand in for the branch.
git -C "$REPO" tag advanced "$BASE"
# The target as the forge's remote serves it: fetched, never read from the PR's recorded base.
git -C "$REPO" branch base-tip "$BASE"
REAL_GIT="$(command -v git)"
cat > "$BIN/git" <<SH
#!/usr/bin/env bash
# Only remote reads are redirected: "origin <target>" becomes the fixture and the target the test serves.
args=("\$@"); ref="\${TEST_TARGET:-base-tip}"; reading=""
for i in "\${!args[@]}"; do
  if [ "\$reading" ]; then
    case "\${args[i]}" in origin) args[i]="$REPO" ;; main) args[i]="\$ref" ;; refs/heads/main) args[i]="refs/heads/\$ref" ;; esac
  elif [ "\${args[i]}" = fetch ] || [ "\${args[i]}" = ls-remote ]; then
    reading="\${args[i]}"
    n=0; [ ! -f "$T/read-count" ] || n="\$(cat "$T/read-count")"; n=\$((n + 1)); echo "\$n" > "$T/read-count"
    if [ "\${TEST_MOVE_BASE_AFTER_CHECK:-}" = 1 ] && [ "\$n" -gt 1 ]; then ref=advanced; fi
    [ ! -f "$T/advanced-during-review" ] || ref=advanced
  fi
done
"$REAL_GIT" "\${args[@]}"; rc=\$?
# Another process in this worktree fetches between a read and its use.
if [ "\$reading" = fetch ] && [ "\${TEST_FOREIGN_FETCH:-}" = 1 ]; then
  printf '%s\t\tbranch task\n' "\$TEST_SHA" > "$REPO/.git/FETCH_HEAD"
fi
exit "\$rc"
SH
chmod +x "$BIN/git"

cat > "$REVIEWER/scripts/review-state.sh" <<'SH'
#!/usr/bin/env bash
[ -z "${TEST_REVIEW_FAIL:-}" ] || exit 1
[ -z "${TEST_REVIEW_ADVANCES:-}" ] || touch "$TEST_REVIEW_ADVANCES"
printf 'CODEX_CC_REQUIRED_REVIEW APPROVE thread=%s head=%s tree=%s fingerprint=%064d base_sha=%s spec_path=%s\n' "$2" "$TEST_SHA" "${TEST_TREE:-$(git rev-parse HEAD^{tree})}" 0 "$TEST_BASE" "${TEST_MARKER_SPEC:-docs/spec.md}"
SH
chmod +x "$REVIEWER/scripts/review-state.sh"

cat > "$BIN/codex" <<'SH'
#!/usr/bin/env bash
if [ "${TEST_VERSION:-}" = legacy ]; then
  printf '{"installed":[{"pluginId":"codex-cc-triage@codex-cc-triage","installed":true,"enabled":true,"source":{"path":"%s"}}]}\n' "$TEST_REVIEWER"
  exit 0
fi
printf '{"installed":[{"pluginId":"codex-cc-triage@codex-cc-triage","installed":true,"enabled":true,"version":"%s","source":{"path":"%s"}}]}\n' "${TEST_VERSION:-0.7.1}" "$TEST_REVIEWER"
SH
chmod +x "$BIN/codex"

cat > "$BIN/gh" <<'SH'
#!/usr/bin/env bash
case "$1" in
  pr) [[ " $* " = *' --repo example.invalid/team/repo '* ]] || exit 7 ;;
  api) [[ " $* " = *' --hostname example.invalid '* ]] || exit 7 ;;
esac
case "$1 $2" in
  'pr view')
    if [ -n "${TEST_PR_VIEW_ERROR:-}" ]; then printf '%b\n' "$TEST_PR_VIEW_ERROR" >&2; exit 1; fi
    count=0
    [ ! -f "$TEST_PR_VIEW_COUNT" ] || count="$(cat "$TEST_PR_VIEW_COUNT")"
    count=$((count + 1)); printf '%s\n' "$count" > "$TEST_PR_VIEW_COUNT"
    head="${TEST_HEAD:-$TEST_SHA}"
    if [ -n "${TEST_MOVE_AFTER_CHECK:-}" ] && [ "$count" -gt "$TEST_MOVE_AFTER_CHECK" ]; then
      head=0000000000000000000000000000000000000000
    fi
    base="$TEST_BASE"
    state="${TEST_MERGE_STATE-CLEAN}"
    if [ -n "${TEST_UNKNOWN_UNTIL:-}" ] && [ "$count" -gt 1 ] && [ "$count" -le "$TEST_UNKNOWN_UNTIL" ]; then state=UNKNOWN; fi
    target="${TEST_PR_BASE_REF:-main}"
    if [ "${TEST_RETARGET_AFTER_CHECK:-}" = 1 ] && [ "$count" -gt 1 ]; then target=other; fi
    fields=""; previous=""
    for argument in "$@"; do [ "$previous" != --json ] || fields="$argument"; previous="$argument"; done
    # Like gh, answer only the fields that were asked for.
    printf '{"state":"OPEN","isDraft":%s,"isCrossRepository":false,"baseRefName":"%s","baseRefOid":"%s","headRefName":"%s","headRefOid":"%s","reviewDecision":"%s","mergeStateStatus":"%s"}\n' "${TEST_DRAFT:-false}" "$target" "$base" "${TEST_BRANCH:-task}" "$head" "${TEST_REVIEW_DECISION-APPROVED}" "$state" |
      jq -c --arg fields "$fields" 'with_entries(select(.key as $key | $fields | split(",") | index($key)))'
    ;;
  'api repos/team/repo/issues/1/comments')
    sha="$TEST_SHA"
    case "${TEST_LOCAL_CI:-}" in
      1|other) ;;
      stale) sha=0000000000000000000000000000000000000000 ;;
      *) sha="" ;;
    esac
    user=tester
    [ "${TEST_LOCAL_CI:-}" != other ] || user=stranger
    jq -nc --arg sha "$sha" --arg user "$user" --arg verified "${TEST_VERIFIED:-}" '
      [[(if $sha != "" then {user:{login:$user},body:("codex-tuner-local-ci: " + $sha + " make test → ok")} else empty end),
        (if $verified != "" then {user:{login:"tester"},body:("codex-tuner-verified: " + $verified + "\ntest passed")} else empty end)]]'
    ;;
  'api repos/team/repo/pulls/1/reviews')
    if [ -n "${TEST_LATE_REVIEW:-}" ] && [ "$(cat "$TEST_PR_VIEW_COUNT")" -ge 3 ]; then
      jq -nc --arg sha "$TEST_SHA" --arg state "$TEST_LATE_REVIEW" '
        [[{id:12,user:{login:"tester"},commit_id:$sha,state:"COMMENTED",submitted_at:"2026-08-31T00:00:00Z",
           body:("codex-tuner-verdict: APPROVE " + $sha)},
          {id:13,user:{login:"tester"},commit_id:$sha,state:$state,author_association:"OWNER",
           submitted_at:"2026-09-01T00:00:00Z",body:("codex-tuner-verdict: REQUEST_CHANGES " + $sha)}]]'
      exit 0
    fi
    jq -nc --arg sha "$TEST_SHA" --arg verdict "${TEST_VERDICT:-APPROVE}" --arg scope "${TEST_SCOPE:-review}" --argjson extra "${TEST_OTHER_REVIEWS:-[]}" '
      [[{id:12,user:{login:"tester"},commit_id:$sha,state:"COMMENTED",submitted_at:"2026-08-31T00:00:00Z",
         body:("codex-tuner-verdict: " + $verdict + " " + $sha + "\n" + $scope)}] + $extra]'
    ;;
  'api user') printf 'tester\n' ;;
  'pr checks')
    # Record whether --required was passed so a test can prove the mode selected the right query.
    [ -z "${TEST_CHECKS_ARGV:-}" ] || printf '%s\n' "$*" > "$TEST_CHECKS_ARGV"
    if [ "${TEST_NO_CHECKS:-}" = 1 ]; then
      case "$*" in *--required*) printf 'no required checks reported on the branch\n' >&2 ;;
                   *)            printf 'no checks reported on the branch\n' >&2 ;; esac
      exit 1
    fi
    if [ -n "${TEST_CHECKS_JSON:-}" ]; then
      printf '%s\n' "$TEST_CHECKS_JSON"
    else
      printf '[{"name":"test","bucket":"%s"}]\n' "${TEST_CHECK_BUCKET:-pass}"
    fi
    exit "${TEST_CHECK_RC:-0}"
    ;;
  'pr merge')
    [ "$3" = 1 ] && [ "$4" = --squash ] && [ "$5" = --match-head-commit ] \
      && [ "$6" = "$TEST_SHA" ] || exit 3
    printf 'merged\n'
    ;;
  *) printf 'unexpected gh call: %s\n' "$*" >&2; exit 2 ;;
esac
SH
chmod +x "$BIN/gh"

# Leading arguments are flags placed before --check-only, so a test can pass --ci <mode>.
# TEST_CAND overrides the candidate SHA (default: the fixture's original candidate).
run_merge() {
  rm -f "$T/pr-view-count" "$T/read-count" "$T/advanced-during-review"
  local cand="${TEST_CAND:-$SHA}" mode=--check-only
  if [ "${TEST_REAL_MERGE:-}" = 1 ]; then mode=""; fi
  (cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$cand" TEST_BASE="${TEST_REVIEW_BASE:-$BASE}" \
    TEST_PR_VIEW_COUNT="$T/pr-view-count" \
    TEST_PR_BASE_REF="${TEST_PR_BASE_REF:-main}" TEST_REVIEWER="$REVIEWER" \
    TEST_MOVE_AFTER_CHECK="${TEST_MOVE_AFTER_CHECK:-}" \
    TEST_MOVE_BASE_AFTER_CHECK="${TEST_MOVE_BASE_AFTER_CHECK:-}" \
    TEST_CHECKS_ARGV="$T/checks-argv" \
    "$MERGE" "$@" $mode "${TEST_PR:-1}" squash "$cand" task-review \
    "${TEST_ARG_BASE:-$BASE}" "${TEST_SPEC:-docs/spec.md}")
}

without_spec() {
  rm -f "$T/pr-view-count" "$T/read-count"
  local branch="${TEST_BRANCH:-plain}"
  (cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$SHA" TEST_BASE="$BASE" TEST_BRANCH="$branch" \
    TEST_PR_VIEW_COUNT="$T/pr-view-count" TEST_REVIEW_FAIL=1 TEST_SCOPE="${TEST_SCOPE:-codex-tuner-scope: $branch main $BASE}" \
    "$MERGE" --no-spec "$branch" main "$@" 1 squash "$SHA" "$BASE")
}
if TEST_BRANCH=task TEST_VERIFIED="$SHA" without_spec --check-only 2>"$T/error"; then exit 1; fi
grep -q "declares branch task" "$T/error"
TEST_VERIFIED="$SHA" without_spec --check-only | grep -q 'would merge'
[ "$(TEST_VERIFIED="$SHA" without_spec --ci any)" = merged ]
for change in "TEST_VERIFIED=$BASE" TEST_VERIFIED= TEST_CHECK_BUCKET=fail TEST_VERDICT=REQUEST_CHANGES \
    TEST_RETARGET_AFTER_CHECK=1 TEST_MOVE_AFTER_CHECK=1 TEST_MOVE_BASE_AFTER_CHECK=1 TEST_PR_BASE_REF=other \
    TEST_DRAFT=true TEST_NO_CHECKS=1 TEST_SCOPE=missing "TEST_SCOPE=codex-tuner-scope: plain prod $BASE" \
    "TEST_SCOPE=codex-tuner-scope: other main $BASE" "TEST_SCOPE=codex-tuner-scope: plain main $SHA"; do
  if (export TEST_VERIFIED="$SHA"; export "$change"; without_spec) 2>"$T/error"; then
    echo "FAIL --no-spec accepted $change"; exit 1
  fi
done
if TEST_VERIFIED="$SHA" without_spec --ci "none:   " 2>"$T/error"; then exit 1; fi
TEST_NO_CHECKS=1 TEST_VERIFIED="$SHA" TEST_LOCAL_CI=1 without_spec --ci none:manual --check-only | grep -q 'would merge'

output="$(run_merge)"
printf '%s' "$output" | grep -q 'required review, public verdict, CI (--ci required), base, and head are current'
grep -q -- '--required' "$T/checks-argv" || { echo "FAIL default mode did not query required checks" >&2; exit 1; }

rm -f "$T/pr-view-count"
output="$(cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$SHA" TEST_BASE="$BASE" \
  TEST_PR_VIEW_COUNT="$T/pr-view-count" TEST_REVIEWER="$REVIEWER" \
  "$MERGE" 1 squash "$SHA" task-review "$BASE" docs/spec.md)"
[ "$output" = merged ] || { echo "FAIL checked merge did not use the atomic head pin" >&2; exit 1; }
[ -z "$(ls "$T" | grep '^codex-tuner-merge\.')" ] || { echo "FAIL the merge left its temporary file behind" >&2; exit 1; }

if TEST_NO_CHECKS=1 run_merge 2>"$T/error"; then
  echo "FAIL absent required CI passed" >&2
  exit 1
fi
grep -q 'absent CI is unproven CI' "$T/error"

# A spec without ci: means required: the caller cannot choose or waive the mode.
for mode in any none:manual; do
  if TEST_NO_CHECKS=1 TEST_LOCAL_CI=1 run_merge --ci "$mode" 2>"$T/error"; then
    echo "FAIL a spec without ci: accepted --ci $mode" >&2; exit 1
  fi
  grep -q "CI mode differs from the spec: got '$mode', spec has 'required'" "$T/error"
done

# --ci any: every reported check, at least one, queried WITHOUT --required.
export TEST_SPEC=docs/any.md TEST_MARKER_SPEC=docs/any.md
output="$(run_merge --ci any)"
printf '%s' "$output" | grep -q 'CI (--ci any)'
if grep -q -- '--required' "$T/checks-argv"; then
  echo "FAIL --ci any still queried only required checks" >&2; exit 1
fi
if TEST_NO_CHECKS=1 run_merge --ci any 2>"$T/error"; then
  echo "FAIL --ci any passed with no reported checks" >&2
  exit 1
fi
grep -q 'no reported CI checks ran' "$T/error"
if TEST_CHECK_BUCKET=fail run_merge --ci any 2>"$T/error"; then
  echo "FAIL --ci any passed a failing reported check" >&2
  exit 1
fi
grep -q 'reported checks are not passing' "$T/error"

# --ci none:<reason>: only with zero reported checks AND an exact-SHA local-CI comment.
TEST_SPEC=docs/paid.md TEST_MARKER_SPEC=docs/paid.md
output="$(TEST_NO_CHECKS=1 TEST_LOCAL_CI=1 run_merge --ci 'none:manual runner, minutes are paid' 2>"$T/error")"
printf '%s' "$output" | grep -q 'CI (--ci none)'
grep -q 'merging under a recorded waiver: manual runner, minutes are paid' "$T/error"
grep -q 'local verification claimed on the pull request: codex-tuner-local-ci:' "$T/error"
TEST_SPEC=docs/none.md TEST_MARKER_SPEC=docs/none.md
if TEST_NO_CHECKS=1 run_merge --ci none:manual 2>"$T/error"; then
  echo "FAIL --ci none passed without a local-CI record" >&2
  exit 1
fi
grep -q 'has to be on the record' "$T/error"
# The hint is copied with a check's output pasted in: inside --body "..." the shell would expand
# backticks and $(...) from that output, so the record goes through a file.
grep -q -- '--body-file' "$T/error" || { echo "FAIL local-CI hint does not use --body-file" >&2; exit 1; }
if grep -q -- '--body ' "$T/error"; then echo "FAIL local-CI hint passes the record inline" >&2; exit 1; fi
if TEST_NO_CHECKS=1 TEST_LOCAL_CI=stale run_merge --ci none:manual 2>"$T/error"; then
  echo "FAIL --ci none accepted a local-CI record for another SHA" >&2
  exit 1
fi
grep -q 'has to be on the record' "$T/error"
if TEST_LOCAL_CI=1 run_merge --ci none:manual 2>"$T/error"; then
  echo "FAIL --ci none waived a check that actually ran" >&2
  exit 1
fi
grep -q 'a waiver covers CI that does not exist, never CI that ran' "$T/error"
if TEST_CHECK_BUCKET=fail TEST_LOCAL_CI=1 run_merge --ci none:manual 2>"$T/error"; then
  echo "FAIL --ci none waived a failing check" >&2
  exit 1
fi
grep -q 'never CI that ran' "$T/error"
unset TEST_SPEC TEST_MARKER_SPEC

# Mode grammar and flag placement.
if run_merge --ci none 2>"$T/error"; then
  echo "FAIL --ci none without a reason passed" >&2; exit 1
fi
grep -q 'needs a reason' "$T/error"
if run_merge --ci bogus 2>"$T/error"; then
  echo "FAIL unknown --ci mode passed" >&2; exit 1
fi
grep -q "unknown --ci mode 'bogus'" "$T/error"
if (cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$SHA" TEST_BASE="$BASE" \
      TEST_PR_VIEW_COUNT="$T/pr-view-count" TEST_REVIEWER="$REVIEWER" \
      "$MERGE" --check-only 1 squash "$SHA" task-review "$BASE" docs/spec.md --ci any) 2>"$T/error"; then
  echo "FAIL a flag after the positionals was accepted" >&2; exit 1
fi
grep -q 'too many arguments' "$T/error"
if (cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$SHA" TEST_BASE="$BASE" \
      TEST_PR_VIEW_COUNT="$T/pr-view-count" TEST_REVIEWER="$REVIEWER" \
      "$MERGE" --check-only 1 squash "$SHA" --ci "$BASE" docs/spec.md) 2>"$T/error"; then
  echo "FAIL a flag in the thread position was accepted" >&2; exit 1
fi
grep -q 'looks like a flag' "$T/error"

if TEST_VERDICT=REQUEST_CHANGES run_merge 2>"$T/error"; then
  echo "FAIL REQUEST_CHANGES passed" >&2
  exit 1
fi
grep -q 'not an approval' "$T/error"

# Another account's standing request for changes stops the merge, whatever the verdict says.
# Only each account's latest approving, requesting or dismissing review counts.
review() { printf '{"id":%s,"user":{"login":"%s"},"author_association":"%s","commit_id":"old","state":"%s","submitted_at":"%s","body":""}' "$1" "$2" "${5:-MEMBER}" "$3" "$4"; }
if TEST_OTHER_REVIEWS="[$(review 20 alice CHANGES_REQUESTED 2026-08-30T00:00:00Z)]" run_merge 2>"$T/error"; then
  echo "FAIL another account's request for changes passed" >&2; exit 1
fi
grep -q 'alice requested changes on 1' "$T/error"
if TEST_OTHER_REVIEWS="[$(review 20 tester CHANGES_REQUESTED 2026-08-30T00:00:00Z)]" run_merge 2>"$T/error"; then
  echo "FAIL the user's own request for changes passed" >&2; exit 1
fi
grep -q 'tester requested changes on 1' "$T/error"
for later in APPROVED DISMISSED; do
  TEST_OTHER_REVIEWS="[$(review 20 alice CHANGES_REQUESTED 2026-08-30T00:00:00Z),$(review 21 alice "$later" 2026-08-30T01:00:00Z)]" run_merge >/dev/null \
    || { echo "FAIL a later $later review did not clear the request for changes" >&2; exit 1; }
done
if TEST_OTHER_REVIEWS="[$(review 20 alice APPROVED 2026-08-30T00:00:00Z),$(review 21 alice CHANGES_REQUESTED 2026-08-30T01:00:00Z),$(review 22 bob COMMENTED 2026-08-30T02:00:00Z)]" run_merge 2>"$T/error"; then
  echo "FAIL a later request for changes was hidden by an earlier approval" >&2; exit 1
fi
grep -q 'alice requested changes' "$T/error"
# Only people with a stake count: a stranger's request for changes on a public repository does not hold a merge.
TEST_OTHER_REVIEWS="[$(review 20 mallory CHANGES_REQUESTED 2026-08-30T00:00:00Z NONE),$(review 21 eve CHANGES_REQUESTED 2026-08-30T00:00:00Z CONTRIBUTOR)]" run_merge >/dev/null \
  || { echo "FAIL a request for changes from a stranger blocked the merge" >&2; exit 1; }
for who in OWNER COLLABORATOR; do
  if TEST_OTHER_REVIEWS="[$(review 20 alice CHANGES_REQUESTED 2026-08-30T00:00:00Z "$who")]" run_merge 2>"$T/error"; then
    echo "FAIL a request for changes from a $who passed" >&2; exit 1
  fi
done
TEST_OTHER_REVIEWS="[$(review 21 alice CHANGES_REQUESTED 2026-08-30T00:00:00Z),$(review 22 alice COMMENTED 2026-08-30T01:00:00Z),$(review 23 alice APPROVED 2026-08-30T02:00:00Z)]" run_merge >/dev/null \
  || { echo "FAIL a comment-only review or a later approval did not clear the request" >&2; exit 1; }

if TEST_HEAD=0000000000000000000000000000000000000000 run_merge 2>"$T/error"; then
  echo "FAIL moved PR head passed" >&2
  exit 1
fi
grep -q 'not candidate' "$T/error"

if TEST_REVIEW_BASE=0000000000000000000000000000000000000000 run_merge 2>"$T/error"; then
  echo "FAIL mismatched review base passed" >&2
  exit 1
fi
grep -q 'does not cover thread, candidate, and spec' "$T/error"

# The target advanced after the review was opened — an ordinary long task. Two halves, both real:
# equality of the PR's current base with the reviewed base was a dead end (a re-approved, integrated
# candidate could never merge), but a candidate that does NOT yet contain the advanced target must
# still be refused: the head pin protects the head, and GitHub would merge a tree nobody reviewed.
# The PR's recorded base (baseRefOid) is not the target: it stays at the reviewed base here, as
# GitHub leaves it, so only a fetch of the target sees the move.
if TEST_TARGET=advanced run_merge 2>"$T/error"; then
  echo "FAIL a candidate that does not include the advanced target was accepted" >&2
  exit 1
fi
grep -q 'does not include it' "$T/error"
if TEST_TARGET=advanced TEST_FOREIGN_FETCH=1 run_merge 2>"$T/error"; then
  echo "FAIL another process's fetch hid an advanced target" >&2
  exit 1
fi
grep -q 'does not include it' "$T/error"
# gh's own reason for a failed read reaches the user, not a guess about forks.
if TEST_PR_VIEW_ERROR='Unknown JSON field: "reviewDecision"\nAvailable fields:\n  url' run_merge 2>"$T/error"; then
  echo "FAIL a failed pull request read passed" >&2; exit 1
fi
grep -q 'cannot resolve pull request .1.: Unknown JSON field: "reviewDecision"$' "$T/error"
# GitHub's own verdict on mergeability is shown. A PR that only GitHub blocks passed the plugin's checks,
# and the preflight says both without calling it mergeable.
printf '%s' "$(run_merge)" | grep -q 'reviewDecision=APPROVED mergeStateStatus=CLEAN'
printf '%s' "$(TEST_REVIEW_DECISION= run_merge)" | grep -q 'reviewDecision=none '
output="$(TEST_REVIEW_DECISION=REVIEW_REQUIRED TEST_MERGE_STATE=BLOCKED run_merge)" \
  || { echo "FAIL a PR waiting only on GitHub failed the preflight" >&2; exit 1; }
printf '%s' "$output" | grep -q 'reviewDecision=REVIEW_REQUIRED mergeStateStatus=BLOCKED'
printf '%s' "$output" | grep -q 'codex-tuner checks passed'
printf '%s' "$output" | grep -q 'merge queue'
if printf '%s' "$output" | grep -q 'would merge'; then echo "FAIL a blocked PR reported as mergeable" >&2; exit 1; fi
# GitHub computes mergeability on demand: UNKNOWN is read again, and never reported as mergeable.
TEST_UNKNOWN_UNTIL=2 run_merge >/dev/null || { echo "FAIL a state that settled on the second read was refused" >&2; exit 1; }
if TEST_UNKNOWN_UNTIL=2 TEST_MOVE_AFTER_CHECK=2 run_merge 2>"$T/error"; then
  echo 'FAIL head changed while waiting for mergeability'; exit 1
fi
grep -q 'PR head or base changed' "$T/error"
if TEST_UNKNOWN_UNTIL=9 run_merge 2>"$T/error"; then
  echo "FAIL an uncomputed merge state passed the preflight" >&2; exit 1
fi
grep -q 'has not computed mergeability' "$T/error"
for real in 0 1; do
  for late in COMMENTED CHANGES_REQUESTED; do
    if TEST_REAL_MERGE="$real" TEST_UNKNOWN_UNTIL=2 TEST_LATE_REVIEW="$late" run_merge 2>"$T/error"; then
      echo "FAIL ignored $late after UNKNOWN"; exit 1
    fi
    if [ "$late" = COMMENTED ]; then grep -q 'is not an approval' "$T/error"
    else grep -q 'requested changes' "$T/error"; fi
  done
  for state in DIRTY ""; do
    if TEST_REAL_MERGE="$real" TEST_MERGE_STATE="$state" run_merge 2>"$T/error"; then
      echo "FAIL accepted mergeStateStatus=$state"; exit 1
    fi
    grep -q 'cannot merge 1 with mergeStateStatus=' "$T/error"
  done
done
# A review checker that fails without output leaves no dangling reason.
if TEST_REVIEW_FAIL=1 run_merge 2>"$T/error"; then echo "FAIL a failed review check passed" >&2; exit 1; fi
grep -q "did not approve thread 'task-review'$" "$T/error"
output="$(cd "$REPO" && PATH="$BIN:$PATH" TEST_SHA="$SHA" TEST_BASE="$BASE" TEST_MERGE_STATE=BLOCKED \
  TEST_PR_VIEW_COUNT="$T/pr-view-count" TEST_REVIEWER="$REVIEWER" \
  "$MERGE" 1 squash "$SHA" task-review "$BASE" docs/spec.md)"
[ "$output" = merged ] || { echo "FAIL the merge itself was refused on a state GitHub decides" >&2; exit 1; }
# A target that cannot be fetched is named as such.
if TEST_TARGET=no-such-branch run_merge 2>"$T/error"; then
  echo "FAIL an unfetchable target passed" >&2
  exit 1
fi
grep -q 'cannot read the target main from origin' "$T/error"

if TEST_REVIEW_ADVANCES="$T/advanced-during-review" run_merge 2>"$T/error"; then
  echo "FAIL a target that advanced during the review check passed" >&2
  exit 1
fi
grep -q 'the target advanced to' "$T/error"

if TEST_PR_BASE_REF=develop run_merge 2>"$T/error"; then
  echo "FAIL PR base branch outside the spec passed" >&2
  exit 1
fi
grep -q 'not expected target main' "$T/error"

if TEST_ARG_BASE="$SHA" TEST_REVIEW_BASE="$SHA" run_merge 2>"$T/error"; then
  echo "FAIL candidate accepted as its own review base" >&2
  exit 1
fi
grep -q 'must be a proper ancestor of the candidate' "$T/error"

if TEST_PR='--repo=other/repository' run_merge 2>"$T/error"; then
  echo "FAIL option-like PR identifier passed" >&2
  exit 1
fi
grep -q 'pull request must be a positive number' "$T/error"

for bucket in fail pending cancel; do
  if TEST_CHECK_BUCKET="$bucket" run_merge 2>"$T/error"; then
    echo "FAIL $bucket required CI passed" >&2
    exit 1
  fi
  grep -q 'required checks are not passing' "$T/error"
done

# A skipped check (a job whose `if:` was false) counts neither way, as on GitHub; at least one
# selected check must pass, and pending, failed or cancelled ones still block.
for mode in required any; do
  if [ "$mode" = any ]; then export TEST_SPEC=docs/any.md TEST_MARKER_SPEC=docs/any.md; fi
  output="$(TEST_CHECKS_JSON='[{"name":"test","bucket":"pass"},{"name":"deploy-docs","bucket":"skipping"}]' run_merge --ci "$mode")" \
    || { echo "FAIL a pass plus a skipped $mode check did not merge" >&2; exit 1; }
  printf '%s' "$output" | grep -q "CI (--ci $mode)"
  if TEST_CHECKS_JSON='[{"name":"test","bucket":"skipping"},{"name":"e2e","bucket":"skipping"}]' run_merge --ci "$mode" 2>"$T/error"; then
    echo "FAIL all skipped $mode checks passed" >&2; exit 1
  fi
  grep -q 'were skipped, so no CI ran' "$T/error"
  if TEST_CHECKS_JSON='[{"name":"test","bucket":"pass"},{"name":"e2e","bucket":"pending"}]' TEST_CHECK_RC=8 run_merge --ci "$mode" 2>"$T/error"; then
    echo "FAIL a pass plus a pending $mode check passed" >&2; exit 1
  fi
  grep -q '1 of 2 .* checks are not passing' "$T/error"
done
unset TEST_SPEC TEST_MARKER_SPEC

if TEST_CHECK_BUCKET=pending TEST_CHECK_RC=8 run_merge 2>"$T/error"; then
  echo "FAIL gh pending response passed"; exit 1
fi
grep -q 'required checks are not passing' "$T/error"

if TEST_MOVE_AFTER_CHECK=1 run_merge 2>"$T/error"; then
  echo "FAIL moved PR head passed check-only revalidation" >&2
  exit 1
fi
grep -q 'changed while merge readiness was checked' "$T/error"

if TEST_MOVE_BASE_AFTER_CHECK=1 run_merge 2>"$T/error"; then
  echo "FAIL a target that advanced after the checks passed check-only revalidation" >&2
  exit 1
fi
grep -q 'the target advanced to' "$T/error"

TEST_VERSION=legacy TEST_SPEC=docs/legacy.md TEST_MARKER_SPEC=docs/legacy.md run_merge --ci any >/dev/null
if TEST_VERSION=8.0.0 run_merge 2>"$T/error"; then echo 'FAIL registry version mismatch accepted'; exit 1; fi
grep -q 'does not match' "$T/error"
cache="$CODEX_HOME/plugins/cache/codex-cc-triage/codex-cc-triage/8.0.0"
mkdir -p "$cache"
cp -R "$REVIEWER/." "$cache"
printf '{"name":"codex-cc-triage","version":"8.0.0"}\n' > "$cache/.codex-plugin/plugin.json"
TEST_VERSION=8.0.0 run_merge >/dev/null
for field in host review delivery; do
  if TEST_SPEC="docs/dupe-$field.md" run_merge 2>"$T/error"; then echo "FAIL ambiguous $field"; exit 1; fi
  grep -q "duplicate or empty spec field $field" "$T/error"
done
output="$(TEST_SPEC='docs/План работы.md' TEST_MARKER_SPEC='docs/План работы.md' run_merge)"
[[ "$output" = *'would merge 1'* ]]
for envcase in wrong-tree wrong-spec; do
  if [ "$envcase" = wrong-tree ]; then export TEST_TREE="$BASE"; else export TEST_MARKER_SPEC='docs/wrong plan.md'; fi
  if run_merge 2>"$T/error"; then echo "FAIL $envcase passed" >&2; exit 1; fi
  grep -q 'does not cover' "$T/error"
  unset TEST_TREE TEST_MARKER_SPEC
done
if TEST_SPEC=docs/draft.md run_merge 2>"$T/error"; then echo 'FAIL unverified new-format spec passed' >&2; exit 1; fi
grep -q 'missing verification evidence' "$T/error"
TEST_SPEC=docs/draft.md TEST_VERIFIED="$SHA" run_merge >/dev/null
if TEST_SPEC=docs/draft.md run_merge --ci any 2>"$T/error"; then echo 'FAIL weaker CI mode passed' >&2; exit 1; fi
grep -q 'CI mode differs' "$T/error"
if (cd "$REPO" && "$MERGE" 1 squash "$SHA" local "$BASE" docs/draft.md) 2>"$T/error"; then echo 'FAIL draft authorized merge' >&2; exit 1; fi
grep -q 'merge is reserved' "$T/error"
# The reason of ci: none:<reason> is free text: a spaced dash inside it is not a description to cut.
TEST_SPEC=docs/dash.md TEST_MARKER_SPEC=docs/dash.md TEST_NO_CHECKS=1 TEST_LOCAL_CI=1 \
  run_merge --ci 'none:no hosted runner — tests run locally' >/dev/null \
  || { echo 'FAIL a ci reason with a dash differs from itself' >&2; exit 1; }
if TEST_SPEC=docs/dash.md TEST_MARKER_SPEC=docs/dash.md TEST_NO_CHECKS=1 TEST_LOCAL_CI=1 run_merge --ci 'none:other' 2>"$T/error"; then
  echo 'FAIL another ci reason passed' >&2; exit 1
fi
grep -q "CI mode differs from the spec: got 'none:other', spec has 'none:no hosted runner — tests run locally'" "$T/error"
if TEST_NO_CHECKS=1 TEST_LOCAL_CI=other run_merge --ci none:manual 2>"$T/error"; then echo 'FAIL another author supplied local CI' >&2; exit 1; fi
git -C "$REPO" remote set-url --add --push origin https://example.invalid/team/other.git
if run_merge 2>"$T/error"; then echo 'FAIL split fetch/push routes passed' >&2; exit 1; fi
grep -q 'fetch and push' "$T/error"
git -C "$REPO" config --unset-all remote.origin.pushurl

if TEST_RETARGET_AFTER_CHECK=1 run_merge 2>"$T/error"; then echo 'FAIL PR retargeted to a different branch at the same SHA'; exit 1; fi
grep -q 'changed while merge readiness was checked' "$T/error"
if TEST_DRAFT=true run_merge 2>"$T/error"; then echo 'FAIL draft reported ready to merge'; exit 1; fi
grep -q 'still a draft' "$T/error"

# The integrated half: after the workflow merges the advanced target into the candidate and the new
# SHA is approved, the reviewed base is still a proper ancestor and the target is now inside the
# candidate — this is the path the old equality check made impossible. Last, because it moves HEAD.
(
  cd "$REPO"
  git merge -q --no-edit refs/heads/advanced
)
INTEGRATED="$(git -C "$REPO" rev-parse HEAD)"
output="$(TEST_CAND="$INTEGRATED" TEST_TARGET=advanced run_merge)"
printf '%s' "$output" | grep -q "would merge 1 (--squash) at $INTEGRATED" \
  || { echo "FAIL an integrated, re-approved candidate was blocked by the advanced target: $output" >&2; exit 1; }

echo "PASS merge"
