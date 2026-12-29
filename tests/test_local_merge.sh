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
git commit --allow-empty -qm prod
git branch prod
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
if python3 "$GATE" --check-only --no-spec task main "$sha" local "$base" 2>"$TMP/error"; then exit 1; fi
grep -q 'declares branch task' "$TMP/error"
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
git update-ref refs/heads/main "$base" "$sha"
# A separate task, with no tracked delivery contract.
git switch -qc plain
git commit --allow-empty -qm plain
sha="$(git rev-parse HEAD)"
without_spec() { python3 "$GATE" --no-spec plain main "$@" "$sha" local "$base"; }
scope_approval() { note "codex-tuner-verdict: APPROVE $sha
codex-tuner-scope: plain main $base"; }
if without_spec --check-only 2>"$TMP/error"; then exit 1; fi
grep -q 'no codex-tuner notes' "$TMP/error"
note "codex-tuner-verified: $sha
[test] local fixture passed"
scope_approval
if without_spec --check-only 2>"$TMP/error"; then exit 1; fi
grep -q 'missing local CI evidence' "$TMP/error"
note "codex-tuner-local-ci: $sha Bash fixture exited 0"
note "codex-tuner-verdict: REQUEST_CHANGES $sha"
if without_spec --check-only 2>/dev/null; then echo "FAIL stale judgement without spec"; exit 1; fi
note "codex-tuner-verdict: APPROVE $sha"
if without_spec --check-only 2>/dev/null; then echo 'FAIL unscoped approval'; exit 1; fi
scope_approval
without_spec --check-only
for pair in "prod $base" "main $(git rev-parse prod)"; do
  read -r target comparison <<< "$pair"
  if python3 "$GATE" --check-only --no-spec plain "$target" "$sha" local "$comparison" 2>/dev/null; then
    echo 'FAIL approval reused for another target or base'; exit 1
  fi
done
if python3 "$GATE" --check-only --no-spec other main "$sha" local "$base" 2>/dev/null; then exit 1; fi
if python3 "$GATE" --check-only --no-spec plain main "$sha" local "$base" "$spec" 2>/dev/null; then exit 1; fi
if python3 "$GATE" --check-only "$sha" local "$base" 2>/dev/null; then exit 1; fi
without_spec
[ "$(git rev-parse refs/heads/main)" = "$sha" ]
# The local verdict receiver accepts the same object format as the candidate repository.
printf 'CODEX_CC_REQUIRED_REVIEW APPROVE thread=task head=%s tree=%s fingerprint=%064d base_sha=%s spec_path=%s\n' \
  "$sha" "$(git rev-parse HEAD^{tree})" 0 "$base" "$spec" > "$TMP/receipt"
python3 "$ROOT/plugins/codex-tuner/scripts/finish-review.py" "$TMP/receipt" | grep -Fq "codex-tuner-verdict: APPROVE $sha"
# Only real Markdown contracts count, even when Git suppresses diffs for them.
CHECK="$ROOT/plugins/codex-tuner/scripts/delivery_spec.py"
cat > guide.md <<'GUIDE'
```md
## Delivery
branch: example
target: main
```
GUIDE
cp guide.md fixture.sh
printf 'branch: example\ntarget: main\n' > pipeline.yml
printf '*.MD -diff\n' > .gitattributes
printf '```code``` text\n## Delivery\nbranch: covered\ntarget: main\ndelivery: local\n' > 'Tracked work.MD'
git add -- guide.md fixture.sh pipeline.yml .gitattributes 'Tracked work.MD'
git commit -qm 'candidate with examples'
tree="$(git rev-parse HEAD)"
git config color.grep always
git config grep.patternType fixed
python3 "$CHECK" --no-spec "$tree" example main
if python3 "$CHECK" --no-spec "$tree" covered main 2>"$TMP/error"; then echo 'FAIL missed tracked spec'; exit 1; fi
grep -Fq 'Tracked work.MD' "$TMP/error"
) ; done
echo "PASS local verification, refusal, preflight and pinned fast-forward"
