#!/usr/bin/env bash
# check() evals its condition later, so its single quotes are deliberate.
# shellcheck disable=SC2016

# Runs the "Resolve diff target" step of .github/workflows/strspc-check.yml
# against a scratch repository shaped like a pull_request checkout (HEAD is
# the merge commit of the PR into its base). With release-promotion the step
# must hand strspc a --diff-file that holds the PR's change minus rules-path;
# without it, the step must keep --pr. The script is read from the workflow
# with yq, so a change to the step is what gets tested.
#
# Usage: tests/strspc-check-promotion.sh   (needs bash, git, yq)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
wf="$root/.github/workflows/strspc-check.yml"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

step="$tmp/target.sh"
yq -r '.jobs.check.steps[] | select(.name == "Resolve diff target") | .run' "$wf" >"$step"
[[ -s "$step" && "$(cat "$step")" != null ]] || { echo "no 'Resolve diff target' step in $wf" >&2; exit 2; }

# base: main with a realm and some code. The PR (develop) adds a rule and
# changes code; HEAD is the merge commit, as actions/checkout gives it.
repo="$tmp/repo"
git init -q -b main "$repo"
cd "$repo"
git config user.email t@example.com; git config user.name t; git config commit.gpgsign false
mkdir -p rules src
echo '{"rules":[]}' >rules/X.json; echo one >src/a.txt
git add -A; git commit -qm base
base_sha=$(git rev-parse HEAD)
git switch -qc develop
echo '{"rules":[{"id":"X-001"}]}' >rules/X.json; echo two >src/a.txt; echo new >src/b.txt
# The PR's own attributes try to hide its code from the evaluator.
printf 'src/a.txt binary\nsrc/b.txt -diff\n' >.gitattributes
git add -A; git commit -qm change
git switch -q main
git merge -q --no-ff develop -m merge

failed=0
run() { # label release-promotion rules-path -> sets out, rc (label only reads well)
  out="$tmp/out"; : >"$out"; mkdir -p "$tmp/runner"
  rc=0
  GITHUB_OUTPUT="$out" RUNNER_TEMP="$tmp/runner" EVENT=pull_request PR_NUMBER=7 \
    BEFORE="" BASE="" DEFAULT_BRANCH=main BASE_SHA="$base_sha" \
    RELEASE_PROMOTION="$2" RULES_PATH="$3" bash "$step" >"$tmp/log" 2>&1 || rc=$?
}
get() { sed -n "s/^$1=//p" "$tmp/out"; }
check() { # label condition message
  if eval "$2"; then echo "ok   $1"; else failed=1; echo "FAIL $1: $3"; cat "$tmp/log"; fi
}

run "promotion" true rules/
f=$(get ref)
check "promotion: diff-file mode" '[[ $rc == 0 && $(get mode) == diff-file && $(get excluded) == rules/ ]]' "rc=$rc mode=$(get mode) excluded=$(get excluded)"
check "promotion: code kept" 'grep -q "^diff --git a/src/a.txt" "$f" && grep -q "^diff --git a/src/b.txt" "$f"' "src changes missing from $f"
check "promotion: .gitattributes can't hide code" '! grep -q "^Binary files" "$f" && grep -q "^+two" "$f" && grep -q "^+new" "$f"' "code hidden in $f"
check "promotion: realm left out" '! grep -q "rules/" "$f"' "rules/ still in $f"

run "promotion, no trailing slash" true rules
check "promotion: rules-path without slash" '[[ $rc == 0 && $(get excluded) == rules/ ]] && ! grep -q "rules/" "$(get ref)"' "rc=$rc excluded=$(get excluded)"

run "promotion, missing realm" true nope/
check "promotion: missing rules-path fails" '[[ $rc != 0 ]] && grep -q "is not a directory" "$tmp/log"' "rc=$rc"

run "not a promotion" false rules/
check "no promotion: --pr kept" '[[ $rc == 0 && $(get mode) == pr && $(get ref) == 7 && -z $(get excluded) ]]' "rc=$rc mode=$(get mode) ref=$(get ref)"

summary="$tmp/summary.sh"
yq -r '.jobs.check.steps[] | select(.name == "Summarize the evaluation") | .run' "$wf" >"$summary"
sum=$(GITHUB_STEP_SUMMARY=/dev/null HAS_KEY=true KEY_NAME=ANTHROPIC_API_KEY PROVIDER=claude FORK=false \
  DEPENDABOT=false STATIC_ONLY=false CORE_VERSION="" EXCLUDED=rules/ bash "$summary")
check "summary names the left-out realm" '[[ "$sum" == "strspc check: evaluated with claude; release promotion: rules/ left out of the evaluated diff" ]]' "got '$sum'"

exit $failed
