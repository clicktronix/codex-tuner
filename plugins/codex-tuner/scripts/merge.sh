#!/usr/bin/env bash
# Checked merge boundary for codex-tuner.
#
# merge.sh --no-spec <branch> <target> [--check-only] [--ci <mode>] <pr> <strategy> <sha> <base-sha>
# merge.sh [--check-only] [--ci required|any|none:<reason>] <pr> <squash|merge> <candidate-sha> <review-thread> <base-sha> <spec-path>
set -u

GH="${CODEX_TUNER_GH:-gh}"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"

die() { printf 'codex-tuner merge: %s\n' "$1" >&2; exit 1; }

# The mode passed must be the spec's; a spec without `ci` means required.
NO_SPEC=""
CHECK_ONLY=""
CI_MODE=required
CI_REASON=""
while :; do
  case "${1:-}" in
    --no-spec)
      [ -z "$NO_SPEC" ] && [ -n "${2:-}" ] && [ -n "${3:-}" ] || die "--no-spec needs one source and target"
      NO_SPEC=1; BRANCH="$2"; TARGET="$3"; shift 3 ;;
    --check-only) CHECK_ONLY=1; shift ;;
    --ci)
      [ -n "${2:-}" ] || die "--ci needs a mode: required, any, or none:<reason>"
      case "$2" in
        required|any) CI_MODE="$2" ;;
        none:?*)      [[ "${2#none:}" =~ [^[:space:]] ]] || die "--ci none needs a reason"
                      CI_MODE=none; CI_REASON="${2#none:}" ;;
        none|none:)   die "--ci none needs a reason: --ci 'none:<why this repository runs no CI>'" ;;
        *)            die "unknown --ci mode '$2' (expected required, any, or none:<reason>)" ;;
      esac
      shift 2 ;;
    *) break ;;
  esac
done

PR="${1:-}"; STRATEGY="${2:-}"; SHA="${3:-}"
if [ -n "$NO_SPEC" ]; then
  [ "$#" -eq 4 ] || die "usage: merge.sh --no-spec <branch> <target> [--check-only] [--ci <mode>] <pr> <strategy> <sha> <base-sha>"
  BASE="$4"
  [ "$BRANCH" != "$TARGET" ] && git check-ref-format "refs/heads/$BRANCH" && git check-ref-format "refs/heads/$TARGET" \
    || die "expected distinct source and target branches"
else
  THREAD="${4:-}"; BASE="${5:-}"; SPEC="${6:-}"
  [ -n "$THREAD" ] && [ -n "$BASE" ] && [ -n "$SPEC" ] \
    || die "usage: merge.sh [--check-only] [--ci <mode>] <pr> <strategy> <sha> <thread> <base> <spec>"
  [ "$#" -le 6 ] || die "too many arguments: flags go before <pr>"
  case "$THREAD" in --*) die "'$THREAD' looks like a flag, but it is in the review-thread position — flags go before <pr>" ;; esac
fi
case "$PR" in ''|0|*[!0-9]*) die "pull request must be a positive number" ;; esac
[ "$PR" -gt 0 ] 2>/dev/null || die "pull request must be a positive number"
case "$STRATEGY" in squash|merge) ;; *) die "strategy must be squash or merge" ;; esac
command -v jq >/dev/null 2>&1 || die "jq is required"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a Git repository"
cd "$ROOT" || exit 1
clean() {
  local changes
  changes="$(git status --porcelain -uall --ignore-submodules=none)" && [ -z "$changes" ]
}
clean || die "candidate worktree is not clean"
[ "$(git rev-parse HEAD)" = "$SHA" ] || die "current HEAD is not candidate $SHA"
[[ "$BASE" =~ ^[a-f0-9]+$ ]] && [ "${#BASE}" = "${#SHA}" ] || die "expected full base SHA"
if [ -n "$NO_SPEC" ]; then
  python3 "$SCRIPTS/delivery_spec.py" --no-spec "$SHA" "$BRANCH" "$TARGET" || exit 1
  REVIEW=local
  DELIVERY=merge
else
  CONTRACT="$(python3 "$SCRIPTS/delivery_spec.py" "$SHA" "$SPEC")" || exit 1
  spec_field() { jq -r --arg key "$1" '.[$key] // ""' <<< "$CONTRACT"; }
  BRANCH="$(spec_field branch)"
  TARGET="$(spec_field target)"
  HOST="$(spec_field host)"
  [ "${HOST:-github}" = github ] || die "use the spec's $HOST delivery route"
  DELIVERY="$(spec_field delivery)"
  case "$DELIVERY" in ''|merge) ;; *) [ -n "$CHECK_ONLY" ] || die "spec delivery is $DELIVERY; merge is reserved" ;; esac
  REVIEW="$(spec_field review)"
  SPEC_CI="$(spec_field ci)"
  REQUESTED_CI="$CI_MODE${CI_REASON:+:$CI_REASON}"
  [ "$REQUESTED_CI" = "${SPEC_CI:-required}" ] || die "CI mode differs from the spec: got '$REQUESTED_CI', spec has '${SPEC_CI:-required}'"
  SPEC_MERGE="$(spec_field merge)"
  [ -z "$SPEC_MERGE" ] || [ "$SPEC_MERGE" = "$STRATEGY" ] || die "strategy differs from the spec"
fi

DEST="$(python3 "$SCRIPTS/destination.py")" || die "cannot resolve delivery remote"
IFS=$'\t' read -r REMOTE FORGE PROJECT <<< "$DEST"
REPO="$FORGE/$PROJECT"
pr() { "$GH" pr "$@" --repo "$REPO"; }
api() { "$GH" api "$@" --hostname "$FORGE"; }
ERR="$(mktemp "${TMPDIR:-/tmp}/codex-tuner-merge.XXXXXX")" || die "cannot create a temporary file"
trap 'rm -f "$ERR"' EXIT
reason() { grep -m1 . "$ERR"; }
PRJSON="$(pr view "$PR" --json state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid 2>"$ERR")" \
  || die "cannot resolve pull request '$PR': $(reason)"
jq -e '.state == "OPEN" and .isCrossRepository == false' <<< "$PRJSON" >/dev/null \
  || die "expected an open PR in the delivery project"
jq -e '.isDraft == false' <<< "$PRJSON" >/dev/null || die "the PR is still a draft"
[ "$BRANCH" = "$(jq -r '.headRefName // empty' <<< "$PRJSON")" ] || die "PR source differs from the expected branch"
HEAD_SHA="$(printf '%s' "$PRJSON" | jq -r '.headRefOid // empty')"
BASE_REF="$(printf '%s' "$PRJSON" | jq -r '.baseRefName // empty')"
[ "$HEAD_SHA" = "$SHA" ] \
  || die "the head of $PR is ${HEAD_SHA:-unknown}, not candidate $SHA"
[ -n "$BASE_REF" ] && [ "$BASE_REF" = "$TARGET" ] \
  || die "the base of $PR is ${BASE_REF:-unknown}, not expected target $TARGET"
# The review base stays fixed while the delivery target advances. Both must be in this history.
[ "$BASE" != "$SHA" ] || die "reviewed base $BASE must be a proper ancestor of the candidate, not the candidate itself"
git -C "$ROOT" merge-base --is-ancestor "$BASE" "$SHA" 2>/dev/null \
  || die "reviewed base $BASE is not an ancestor of candidate $SHA"
# The PR's baseRefOid is the base GitHub recorded, not the target's tip, so the remote is asked. Nothing
# is fetched: a tip this repository does not have cannot be in the candidate's history.
check_target() {
  local tip
  tip="$(git -C "$ROOT" ls-remote --exit-code "$REMOTE" "refs/heads/$BASE_REF" 2>"$ERR")" \
    || die "cannot read the target $BASE_REF from $REMOTE: $(reason)"
  tip="${tip%%[[:space:]]*}"
  git -C "$ROOT" merge-base --is-ancestor "$tip" "$SHA" 2>/dev/null \
    || die "the target advanced to $tip and candidate $SHA does not include it — integrate the target, re-verify affected evidence, obtain approval for the new candidate, then merge"
  if [ -n "$NO_SPEC" ]; then
    git merge-base --is-ancestor "$BASE" "$tip" || die "comparison base is outside the target history"
  fi
}
check_target

case "$CI_MODE" in
  required) CI_SELECT="--required"; CI_LABEL="required" ;;
  *)        CI_SELECT="";           CI_LABEL="reported" ;;
esac
NONE_REPORTED=""
# Unquoted on purpose: an empty CI_SELECT must expand to no argument at all, not to an empty one.
# shellcheck disable=SC2086
if ! CHECKS="$(pr checks "$PR" $CI_SELECT --json name,bucket 2>"$ERR")"; then
  if grep -Eq 'no( required)? checks reported' "$ERR"; then
    NONE_REPORTED=1
    CHECKS='[]'
  elif jq -e 'type == "array" and length > 0 and all(.[]; has("bucket"))' <<< "$CHECKS" >/dev/null 2>&1; then
    : # gh also returns nonzero for pending/failed checks with complete JSON results.
  else
    die "cannot read $CI_LABEL CI checks for $SHA"
  fi
fi
TOTAL="$(jq -er 'if type == "array" then length else error("expected checks") end' <<< "$CHECKS")" || die "invalid CI checks response"

ME="$(api user --jq .login 2>/dev/null)" \
  || die "cannot identify the authenticated GitHub account"
[ -n "$ME" ] && [ "$ME" != null ] || die "missing GitHub account identity"
if [ -n "$DELIVERY" ] || [ "$CI_MODE" = none ]; then
  COMMENTS="$(api "repos/$PROJECT/issues/$PR/comments" --paginate --slurp)" || die "cannot read PR evidence"
fi
if [ -n "$DELIVERY" ]; then
  jq -e --arg sha "$SHA" --arg me "$ME" '
    any(.[][]; .user.login == $me and (.body | startswith("codex-tuner-verified: " + $sha + "\n"))
        and (.body | split("\n")[1:] | any(test("[^[:space:]]"))))' <<< "$COMMENTS" >/dev/null \
    || die "missing verification evidence for $SHA"
fi
check_reviews() {
  local REVIEWS OBJECTIONS VERDICT scope=""
  if [ -n "$NO_SPEC" ]; then scope="codex-tuner-scope: $BRANCH $TARGET $BASE"; fi
  REVIEWS="$(api "repos/$PROJECT/pulls/$PR/reviews" --paginate --slurp)" || die "cannot read PR review records"
  # An owner's, member's or collaborator's standing request for changes stops the merge: the latest review of
  # each such account that approves, requests changes or is dismissed is that account's standing. The user's own
  # account counts too, since codex-tuner only comments.
  OBJECTIONS="$(jq -r '
    [.[][] | select(((.author_association // "") | IN("OWNER", "MEMBER", "COLLABORATOR")) and ((.state // "") | IN("APPROVED", "CHANGES_REQUESTED", "DISMISSED")))]
    | group_by(.user.login) | map(sort_by(.submitted_at // "", .id) | last | select(.state == "CHANGES_REQUESTED") | .user.login)
    | join(", ")' <<< "$REVIEWS")" || die "cannot read PR review records"
  [ -z "$OBJECTIONS" ] \
    || die "$OBJECTIONS requested changes on $PR. Answer the review and ask for another one, or have the user dismiss it on GitHub"
  VERDICT="$(jq -r --arg scope "$scope" --arg sha "$SHA" --arg me "$ME" '
    [.[][] | select(.commit_id == $sha and .user.login == $me and .state == "COMMENTED")
      | . + {first: ((.body // "") | split("\n")[0] | sub("[ \\t\\r]+$"; ""))}
      | select(.first == ("codex-tuner-verdict: APPROVE " + $sha)
            or .first == ("codex-tuner-verdict: REQUEST_CHANGES " + $sha))]
    | sort_by(.submitted_at, .id) | last
    | ((.body // "") | split("\n")[1] // "" | sub("\\r$";"")) as $second
    | if .first == ("codex-tuner-verdict: APPROVE " + $sha)
        and (if $scope == "" then ($second | startswith("codex-tuner-scope:")) else $second != $scope end)
      then "scope changed" else .first // "" end' <<< "$REVIEWS")"
  case "$VERDICT" in
    "codex-tuner-verdict: APPROVE $SHA") ;;
    "") die "no codex-tuner verdict from $ME on $SHA" ;;
    *) die "the latest codex-tuner verdict on $SHA is not an approval: $VERDICT" ;;
  esac
}
check_reviews

if [ "$CI_MODE" = none ]; then
  { [ -n "$NONE_REPORTED" ] || [ "${TOTAL:-0}" -eq 0 ]; } 2>/dev/null \
    || die "requested 'ci: none' but $TOTAL check(s) are reported on $SHA — a waiver covers CI that does not exist, never CI that ran. Use required or any as the repository requires."
  # Only the delivery account can attest to the local substitute.
  LOCAL_CI="$(printf '%s' "$COMMENTS" | jq -r --arg sha "$SHA" --arg me "$ME" '
    [ .[][] | select(.user.login == $me)
      | . + {first: ((.body // "") | (split("\n")[0] // "") | sub("[ \t\r]+$"; ""))}
      | select(.first | test("^codex-tuner-local-ci: " + $sha + " \\S.*$"))
      | "\(.first)   — " + (.user.login // "unknown") ]
    | last // ""')"
  [ -n "$LOCAL_CI" ] \
    || die "'ci: none' waives CI on $SHA, so what stood in for it has to be on the record. Write a file whose
  first line is 'codex-tuner-local-ci: $SHA <the command that ran, and what it returned>', then run:
  $GH pr comment $PR --repo $REPO --body-file <that file>"
  printf 'codex-tuner merge: no CI reported on %s; merging under a recorded waiver: %s\n' "$SHA" "$CI_REASON" >&2
  printf 'codex-tuner merge: local verification claimed on the pull request: %s\n' "$LOCAL_CI" >&2
else
  [ "${TOTAL:-0}" -gt 0 ] 2>/dev/null || die "no $CI_LABEL CI checks ran on $SHA — absent CI is unproven CI. Run CI on this commit or correct the CI mode to match the repository."
  # A skipped check (a job whose `if:` was false) counts neither way, as on GitHub; at least one
  # selected check must have passed.
  BAD="$(printf '%s' "$CHECKS" | jq -r '[.[] | select(.bucket != "pass" and .bucket != "skipping")] | length')"
  [ "${BAD:-1}" -eq 0 ] 2>/dev/null || die "$BAD of $TOTAL $CI_LABEL checks are not passing"
  PASSED="$(printf '%s' "$CHECKS" | jq -r '[.[] | select(.bucket == "pass")] | length')"
  [ "${PASSED:-0}" -gt 0 ] 2>/dev/null || die "all $TOTAL $CI_LABEL CI checks on $SHA were skipped, so no CI ran on it. Run an applicable validation workflow on this candidate, or hand it off with CI unproved and merge pending."
fi

read_current_pr() {
  STATE="$(pr view "$PR" --json state,isDraft,isCrossRepository,headRefOid,baseRefName,headRefName,reviewDecision,mergeStateStatus 2>"$ERR")" \
    || die "cannot re-read pull request '$PR' after CI: $(reason)"
  jq -e --arg head "$SHA" --arg target "$TARGET" --arg branch "$BRANCH" '
    .headRefOid == $head and .baseRefName == $target
    and .headRefName == $branch
    and .state == "OPEN" and .isCrossRepository == false and .isDraft == false' <<< "$STATE" >/dev/null \
    || die "PR head or base changed while merge readiness was checked, or the PR is no longer ready"
}
read_current_pr
# Poll for both paths. A conflict or incomplete response cannot establish readiness.
for _ in 1 2 3; do
  jq -e '.mergeStateStatus != "UNKNOWN"' <<< "$STATE" >/dev/null && break
  sleep 1
  read_current_pr
done
MERGE_STATE="$(jq -r '.mergeStateStatus // empty' <<< "$STATE")"
case "$MERGE_STATE" in
  CLEAN|HAS_HOOKS|BEHIND|UNSTABLE|BLOCKED) ;;
  UNKNOWN) die "GitHub has not computed mergeability for $PR yet; retry" ;;
  *) die "cannot merge $PR with mergeStateStatus=${MERGE_STATE:-missing}" ;;
esac
[ "$(git -C "$ROOT" rev-parse HEAD)" = "$SHA" ] && clean \
  || die "local candidate changed during checks"
if [ "${REVIEW:-claude}" = claude ]; then
  bash "$SCRIPTS/check-review.sh" "$THREAD" "$SHA" "$BASE" "$SPEC" >/dev/null || exit 1
fi
# The authenticated verdict and other reviewers' standing can change while we wait.
check_reviews
# Last, because the checks above take time and --match-head-commit pins only the PR head.
check_target

if [ -n "$CHECK_ONLY" ]; then
  DECISION="$(jq -r '"reviewDecision=\(.reviewDecision | select(. != null and . != "") // "none") mergeStateStatus=\(.mergeStateStatus // "unknown")"' <<< "$STATE")"
  printf 'GitHub: %s\n' "$DECISION"
  RESULT="would merge"
  if [ "$MERGE_STATE" = BLOCKED ]; then
    printf 'GitHub blocks %s: it waits for an approval, a check, another branch rule or the merge queue\n' "$PR"
    RESULT="codex-tuner checks passed for"
  fi
  review_label="required review"
  if [ -n "$NO_SPEC" ]; then review_label="local review without spec"; fi
  printf '%s %s (--%s) at %s: %s, public verdict, CI (--ci %s), base, and head are current\n' \
    "$RESULT" "$PR" "$STRATEGY" "$SHA" "$review_label" "$CI_MODE"
  exit 0
fi

rm -f "$ERR"
exec "$GH" pr merge "$PR" --"$STRATEGY" --match-head-commit "$SHA" --repo "$REPO"
