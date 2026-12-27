#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GATE="$ROOT/plugins/codex-tuner/scripts/local-merge.py"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
formats=(sha1)
if git init -q --object-format=sha256 "$TMP/probe" 2>/dev/null; then formats+=(sha256); fi
for format in "${formats[@]}"; do (
git init -q --object-format="$format" -b main "$TMP/repo-$format"
cd "$TMP/repo-$format"
git config user.name test
git config user.email test@example.invalid
git commit --allow-empty -qm base
base="$(git rev-parse HEAD)"
git worktree add -q -b task "$TMP/worktree-$format"
cd "$TMP/worktree-$format"
spec='Документы задачи.md'
printf 'candidate default\n' > local.cfg
cat > norev.md <<'EOF'
## Delivery
branch: task
target: main
host: local
merge: ff
delivery: merge
ci: none:local fixture
EOF
for variant in nomerge nodelivery; do
  { printf '## Delivery\nbranch: task\ntarget: main\nhost: local\nreview: local\nci: none:local fixture\n'
    [ "$variant" = nomerge ] && printf 'delivery: local\n' || printf 'merge: ff\n'; } > "$variant.md"
done
cat > "$spec" <<'EOF'
## Delivery
branch: task
target: main
host: local
merge: ff
delivery: merge
review: local
ci: none:local fixture
EOF
git add -- "$spec" norev.md nomerge.md nodelivery.md local.cfg
git commit -qm candidate
sha="$(git rev-parse HEAD)"
gate() { python3 "$GATE" "$@" "$sha" local "$base" "$spec"; }
note() { git notes --ref=codex-tuner append -m "$1" "$sha"; }
if gate --check-only 2>"$TMP/error"; then exit 1; fi
grep -q 'no codex-tuner notes' "$TMP/error"
if python3 "$GATE" --check-only "$sha" local "$base" norev.md 2>"$TMP/error"; then exit 1; fi
grep -q 'needs review' "$TMP/error"
if python3 "$GATE" --check-only "$sha" local "$base" nomerge.md 2>"$TMP/error"; then exit 1; fi
grep -q 'local delivery needs host: local, merge: ff' "$TMP/error"
if python3 "$GATE" --check-only "$sha" local "$base" nodelivery.md 2>"$TMP/error"; then exit 1; fi
grep -q 'host: local needs delivery: local or merge' "$TMP/error"
git -C "$TMP/repo-$format" commit --allow-empty -qm advance
if gate --check-only 2>"$TMP/error"; then echo "FAIL advanced target passed"; exit 1; fi
grep -q 'the target advanced' "$TMP/error"
git -C "$TMP/repo-$format" reset -q --hard "$base"
note "codex-tuner-verdict: APPROVE $sha"
note "codex-tuner-verified: $sha"
if gate --check-only 2>"$TMP/error"; then echo "FAIL a marker without a record passed"; exit 1; fi
grep -q 'missing exact-candidate verification' "$TMP/error"
note "codex-tuner-verdict: APPROVE $sha"
if gate --check-only 2>"$TMP/error"; then echo "FAIL another marker stood in for the record"; exit 1; fi
grep -q 'missing exact-candidate verification' "$TMP/error"
note "codex-tuner-verified: $sha

[test] local fixture passed"
if gate --check-only 2>"$TMP/error"; then echo "FAIL lost local CI"; exit 1; fi
grep -q 'missing local CI evidence' "$TMP/error"
note "codex-tuner-local-ci: $sha Bash fixture exited 0"
note "codex-tuner-verdict: REQUEST_CHANGES $sha"
if gate --check-only 2>/dev/null; then echo "FAIL stale judgement"; exit 1; fi
note "codex-tuner-verdict: APPROVE $sha"
gate --check-only
unrelated="$(git commit-tree -m unrelated "$(git mktree </dev/null)")"
if python3 "$GATE" --check-only "$sha" local "$unrelated" "$spec" 2>"$TMP/error"; then echo "FAIL an unrelated review base passed"; exit 1; fi
grep -q 'not an ancestor' "$TMP/error"
[ "$(git rev-parse main)" = "$base" ]
touch "$TMP/repo-$format/personal-edit"
if gate 2>/dev/null; then echo "FAIL dirty target advanced"; exit 1; fi
[ -f "$TMP/repo-$format/personal-edit" ] && [ "$(git rev-parse main)" = "$base" ]
rm "$TMP/repo-$format/personal-edit"
# A file the owner keeps ignored is not listed as dirty, and the candidate that starts tracking its path
# must not replace it: the preflight and the merge report the same refusal.
printf 'owner secret\n' > "$TMP/repo-$format/local.cfg"
printf 'local.cfg\n' >> "$(git rev-parse --git-common-dir)/info/exclude"
for flag in --check-only ''; do
  if gate $flag 2>"$TMP/error"; then echo "FAIL an ignored file of the owner was replaced (${flag:-merge})"; exit 1; fi
  grep -q 'local.cfg' "$TMP/error"
  [ "$(cat "$TMP/repo-$format/local.cfg")" = 'owner secret' ] && [ "$(git rev-parse main)" = "$base" ]
done
rm "$TMP/repo-$format/local.cfg"
# On a disk that ignores case the same file has another name for the owner: preflight must agree with Git.
printf 'owner secret\n' > "$TMP/repo-$format/LOCAL.cfg"
printf 'LOCAL.cfg\n' >> "$(git rev-parse --git-common-dir)/info/exclude"
if [ -e "$TMP/repo-$format/local.cfg" ]; then
  if gate --check-only 2>"$TMP/error"; then echo "FAIL preflight missed LOCAL.cfg"; exit 1; fi
  grep -q 'LOCAL.cfg' "$TMP/error"
  if gate 2>"$TMP/error"; then echo "FAIL an ignored file in another case was replaced"; exit 1; fi
  [ "$(cat "$TMP/repo-$format/LOCAL.cfg")" = 'owner secret' ] && [ "$(git rev-parse main)" = "$base" ]
fi
rm "$TMP/repo-$format/LOCAL.cfg"
gate
[ "$(git -C "$TMP/repo-$format" rev-parse HEAD)" = "$sha" ]
test -f "$TMP/repo-$format/$spec"
# The same exact candidate with a target checked out nowhere uses compare-and-swap.
git -C "$TMP/repo-$format" checkout -q --detach main
git update-ref refs/heads/main "$base" "$sha"
gate
[ "$(git rev-parse refs/heads/main)" = "$sha" ]
# The local verdict receiver accepts the same object format as the candidate repository.
printf 'CODEX_CC_REQUIRED_REVIEW APPROVE thread=task head=%s tree=%s fingerprint=%064d base_sha=%s spec_path=%s\n' \
  "$sha" "$(git rev-parse HEAD^{tree})" 0 "$base" "$spec" > "$TMP/receipt"
python3 "$ROOT/plugins/codex-tuner/scripts/finish-review.py" "$TMP/receipt" | grep -Fq "codex-tuner-verdict: APPROVE $sha"
) ; done
echo "PASS local verification, refusal, preflight and pinned fast-forward"
