# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=bash
#
# Shared helpers for the strspc-gate e2e harness. Sourced by sandbox.sh and
# run.sh; entrypoints own `set -euo pipefail`, this file only defines state and
# functions.
#
# Environment variables (all optional):
#   E2E_ORG          testbed organization               (testbed-multi-org)
#   E2E_REPO         realm repo under test              ($E2E_ORG/strspc-ci-sandbox)
#   E2E_SRC_REPO     ruleset workflow source repo       ($E2E_ORG/strspc-gate-src)
#   E2E_OWNER_LOGIN  identity gh must be authed as      (pleberre)
#   E2E_BOT_TOKEN    token of a user with write and no bypass; when set, a
#                    scenario also asserts GitHub refuses that user's merge
#   E2E_TIMEOUT      seconds to wait for a run          (600)
#   E2E_POLL_INTERVAL seconds between polls             (10)
#   E2E_COPILOT_WAIT seconds to wait for Copilot        (600)
#   E2E_LOG_DIR      where Copilot's reviews are saved  (a temp dir)
#   E2E_GH_RETRIES, E2E_GH_RETRY_DELAY  retries of a transient gh error (3, 10)

if ((BASH_VERSINFO[0] < 4)); then
  printf 'error: Bash 4+ required (you are running %s). On macOS: brew install bash\n' "$BASH_VERSION" >&2
  exit 2
fi

E2E_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORG="${E2E_ORG:-testbed-multi-org}"
REPO="${E2E_REPO:-$ORG/strspc-ci-sandbox}"
# shellcheck disable=SC2034  # read by the entrypoints
SRC_REPO="${E2E_SRC_REPO:-$ORG/strspc-gate-src}"
OWNER_LOGIN="${E2E_OWNER_LOGIN:-pleberre}"
TIMEOUT="${E2E_TIMEOUT:-600}"
POLL_INTERVAL="${E2E_POLL_INTERVAL:-10}"
COPILOT_WAIT="${E2E_COPILOT_WAIT:-600}"
LOG_DIR="${E2E_LOG_DIR:-$(mktemp -d)}"
mkdir -p "$LOG_DIR"
# shellcheck disable=SC2034  # read by the entrypoints
MANIFEST="$E2E_DIR/scenarios.json"
# shellcheck disable=SC2034
GATE_WORKFLOW_NAME="strspc required"
# shellcheck disable=SC2034
RULESET_NAME="strspc-gate-e2e"
# The variables the entrypoint reads; a scenario profile sets a subset and
# every other one is deleted, so no value leaks from the previous scenario.
# shellcheck disable=SC2034
GATE_VARS=(STRSPC_RULES_PATH STRSPC_CORE STRSPC_REFS STRSPC_REFS_ALLOW_STATE
  STRSPC_REFS_EXCLUDE STRSPC_CLI_VERSION STRSPC_LINT STRSPC_CHECK
  STRSPC_RELEASE_BRANCH STRSPC_REQUIRE_EVALUATOR)
# What GitHub says when a ruleset blocks a merge. A merge that fails with any
# other message didn't test the gate.
# shellcheck disable=SC2034
MERGE_REFUSED_RE='base branch policy prohibits the merge|repository rule violations|required workflow|required status check'

log()  { printf '\033[1;34m[e2e]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ok]\033[0m  %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
fail() { printf '\033[1;31m[fail]\033[0m %s\n' "$*" >&2; exit 1; }

# Every gh call goes through this and retries GitHub's transient failures only:
# a 5xx, GraphQL's catch-all, or a dropped connection. A 4xx fails at once, so a
# retry can fail a scenario but never pass one.
GH_TRANSIENT_RE='HTTP 5[0-9][0-9]|Something went wrong while executing your query|error connecting to api\.github\.com|i/o timeout|connection reset by peer'
exec 3>&2
gh() {
  local retries="${E2E_GH_RETRIES:-3}" delay="${E2E_GH_RETRY_DELAY:-10}" attempt=1 rc out err input="" stdin=false
  [[ " $* " == *" --input - "* ]] && { input=$(cat); stdin=true; }
  out=$(mktemp) err=$(mktemp)
  while true; do
    if $stdin; then
      command gh "$@" >"$out" 2>"$err" <<<"$input" && rc=0 || rc=$?
    else
      command gh "$@" >"$out" 2>"$err" && rc=0 || rc=$?
    fi
    if ((rc == 0 || attempt > retries)) || ! grep -Eq "$GH_TRANSIENT_RE" "$err"; then
      cat "$out"; cat "$err" >&2; rm -f "$out" "$err"
      return "$rc"
    fi
    warn "transient GitHub error on gh ${1:-} ${2:-}, retry $attempt of $retries" 2>&3
    sleep $((attempt * delay))
    attempt=$((attempt + 1))
  done
}

require_tools() {
  local t
  for t in gh jq git strspc; do
    command -v "$t" >/dev/null || fail "$t not installed"
  done
  local actor
  actor=$(gh api user -q .login)
  [[ "$actor" == "$OWNER_LOGIN" ]] || fail "gh is authed as '$actor', expected '$OWNER_LOGIN'"
}

# A clone of the sandbox in a fresh temp dir, on <branch>.
clone_sandbox() { # dir [branch]
  local dir="$1" branch="${2:-main}"
  gh repo clone "$REPO" "$dir" -- --quiet --branch "$branch" >/dev/null
  git -C "$dir" config user.name "strspc-gate e2e"
  git -C "$dir" config user.email "$OWNER_LOGIN@users.noreply.github.com"
}

# Replace every repo variable the gate reads with the profile's values.
apply_profile() { # JSON object of NAME: value
  local profile="$1" name value
  for name in "${GATE_VARS[@]}"; do
    value=$(jq -r --arg n "$name" '.[$n] // empty' <<<"$profile")
    if [[ -n "$value" ]]; then
      gh variable set "$name" -R "$REPO" --body "$value" >/dev/null
    else
      gh variable delete "$name" -R "$REPO" >/dev/null 2>&1 || true
    fi
  done
}

# The newest run of the gate for a commit, once it has completed. Prints its id.
wait_gate_run() { # head_sha
  local sha="$1" deadline=$((SECONDS + TIMEOUT)) run
  while ((SECONDS < deadline)); do
    run=$(gh api "repos/$REPO/actions/runs?head_sha=$sha&event=pull_request&per_page=50" 2>/dev/null \
      | jq -r --arg n "$GATE_WORKFLOW_NAME" \
      '[.workflow_runs[] | select(.name == $n)] | sort_by(.run_started_at) | last
       | select(. != null) | "\(.id) \(.status)"' 2>/dev/null || true)
    if [[ "$run" == *" completed" ]]; then
      echo "${run%% *}"
      return 0
    fi
    sleep "$POLL_INTERVAL"
  done
  return 1
}

run_conclusion() { gh api "repos/$REPO/actions/runs/$1" --jq .conclusion; }

# "<job name>=<conclusion>" per job, one per line. Reusable-workflow jobs are
# named "<caller job> / <called job>".
run_jobs() {
  gh api "repos/$REPO/actions/runs/$1/jobs?per_page=100" --paginate \
    --jq '.jobs[] | "\(.name)=\(.conclusion)"'
}

# The conclusion of one step of one job, or empty.
step_conclusion() { # run_id job_name step_name
  gh api "repos/$REPO/actions/runs/$1/jobs?per_page=100" --paginate \
    | jq -r --arg j "$2" --arg s "$3" \
    '.jobs[] | select(.name == $j) | .steps[] | select(.name == $s) | .conclusion'
}

# The `strspc-gate ...` line the config job logs.
gate_line() { # run_id
  local job
  job=$(gh api "repos/$REPO/actions/runs/$1/jobs" --jq '.jobs[] | select(.name == "config") | .id')
  [[ -n "$job" ]] || return 0
  # Logs carry ANSI colour codes, which gh refuses to print without the flag.
  gh api "repos/$REPO/actions/jobs/$job/logs" --allow-escape-sequences 2>/dev/null \
    | grep -o 'strspc-gate repo=.*' | grep -v '^strspc-gate repo=\$' | tail -1
}

# Wait for Copilot's review of a PR. Prints "flagged", "flagged (summary)",
# "not-flagged" or "none".
#   flagged            a Copilot inline comment on a .github/workflows/ file
#   flagged (summary)  no such comment, but the review's opening verdict names
#                      workflows, callers or CI. A deleted file has no line to
#                      comment on, so this is how a deletion gets flagged.
# Only the text before the first table or list counts: Copilot's file overview
# names every changed path, so the whole body would always match.
# The review bodies and those comments are saved under $LOG_DIR for a human to
# judge.
copilot_verdict() { # pr scenario
  local pr="$1" name="$2" deadline=$((SECONDS + COPILOT_WAIT)) reviews comments
  while ((SECONDS < deadline)); do
    reviews=$(gh api "repos/$REPO/pulls/$pr/reviews" \
      --jq '[.[] | select(.user.login | test("copilot"; "i"))]')
    if [[ $(jq length <<<"$reviews") -gt 0 ]]; then
      comments=$(gh api "repos/$REPO/pulls/$pr/comments" \
        --jq '[.[] | select(.user.login | test("copilot"; "i")) | select(.path | startswith(".github/workflows/"))]')
      jq -r '.[].body' <<<"$reviews" >"$LOG_DIR/$name-copilot-review.md"
      jq -r '.[] | "\(.path):\(.line // .original_line // "?"): \(.body)\n"' <<<"$comments" \
        >"$LOG_DIR/$name-copilot-workflow-comments.txt"
      if [[ $(jq length <<<"$comments") -gt 0 ]]; then
        echo flagged
      elif jq -r '.[].body' <<<"$reviews" | awk '/^[[:space:]]*([|]|[-*] |<details)/ { exit } { print }' \
        | grep -Eqi 'workflow|caller|\bCI\b'; then
        echo "flagged (summary)"
      else
        echo not-flagged
      fi
      return 0
    fi
    sleep "$POLL_INTERVAL"
  done
  echo none
}

# --- commits ------------------------------------------------------------------

head_oid() { gh api "repos/$1/git/ref/heads/$2" --jq .object.sha; }

# Commit <dir>'s files onto <branch> of <repo>, and delete the listed paths.
# A path in both wins as an addition.
commit_tree() { # repo branch message dir [delete-path...]
  local repo="$1" branch="$2" msg="$3" dir="$4"; shift 4
  local additions deletions oid
  additions=$(cd "$dir" && find . -type f -not -path './.git/*' | sed 's|^\./||' | sort \
    | while IFS= read -r f; do
        jq -n --arg p "$f" --arg c "$(base64 <"$f" | tr -d '\n\r ')" '{path: $p, contents: $c}'
      done | jq -s .)
  deletions=$(printf '%s\n' "$@" | jq -R 'select(length > 0) | {path: .}' | jq -s \
    --argjson add "$additions" '[.[] | select(.path as $p | $add | all(.path != $p))]')
  oid=$(head_oid "$repo" "$branch")
  jq -n --arg repo "$repo" --arg branch "$branch" --arg msg "$msg" --arg oid "$oid" \
    --argjson add "$additions" --argjson del "$deletions" '{
      query: "mutation($i: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $i) { commit { oid } } }",
      variables: {i: {
        branch: {repositoryNameWithOwner: $repo, branchName: $branch},
        message: {headline: $msg},
        expectedHeadOid: $oid,
        fileChanges: {additions: $add, deletions: $del}}}}' \
    | gh api graphql --input - --jq .data.createCommitOnBranch.commit.oid
}

# Paths on <branch> of <repo>, one per line.
tree_paths() { # repo branch
  gh api "repos/$1/git/trees/$2?recursive=1" --jq '.tree[] | select(.type == "blob") | .path'
}
