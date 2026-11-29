#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Keeps the strspc-gate testbed in a known shape, as code.
#
#   sandbox.sh setup <sha>   once, as the enterprise owner with admin:org and
#                            workflow scopes: repos, branches, a first sync,
#                            then the rulesets (the gate's file must exist first)
#   sandbox.sh sync <sha>    put SteerSpec/.github at <sha> under test
#   sandbox.sh reset         close PRs, delete e2e/ branches and gate variables,
#                            put develop back on main
#   sandbox.sh status        show what is under test
#
# Two repos, because a ruleset workflow must come from a repo in the org it
# runs in:
#   $SRC_REPO  holds .github/workflows/strspc-required.yml, copied from <sha>
#              with its @v1 pins rewritten to @<sha>. The org ruleset requires it.
#   $REPO      the realm under test. Its callers are written by `strspc ci init`
#              pinned to <sha>, as an adopting repository would get them.
#
# Every commit goes through GraphQL createCommitOnBranch, which GitHub signs,
# so the enterprise signed-commit ruleset is met without local signing.
# Everything is idempotent.
set -euo pipefail

# shellcheck source=e2e/strspc-gate/lib.sh
source "$(cd "${BASH_SOURCE[0]%/*}" && pwd)/lib.sh"

UPSTREAM=SteerSpec/.github
GATE_PATH=.github/workflows/strspc-required.yml

# --- setup --------------------------------------------------------------------

ensure_repo() { # full name
  if ! gh api "repos/$1" >/dev/null 2>&1; then
    log "creating $1"
    gh repo create "$1" --public --add-readme \
      --description "strspc-gate e2e testbed (SteerSpec/.github e2e/strspc-gate)" >/dev/null
  fi
}

ensure_branch() { # repo branch from
  if ! gh api "repos/$1/git/ref/heads/$2" >/dev/null 2>&1; then
    gh api "repos/$1/git/refs" -f ref="refs/heads/$2" -f sha="$(head_oid "$1" "$3")" >/dev/null
  fi
}

# Create or replace a ruleset by name. <scope> is "orgs/<org>" or "repos/<repo>".
put_ruleset() { # scope json
  local scope="$1" body="$2" name id
  name=$(jq -r .name <<<"$body")
  # includes_parents=false: a repo listing would also show org rulesets.
  id=$(gh api "$scope/rulesets?includes_parents=false" | jq -r --arg n "$name" '.[] | select(.name == $n) | .id')
  if [[ -n "$id" ]]; then
    gh api -X PUT "$scope/rulesets/$id" --input - <<<"$body" >/dev/null
  else
    gh api -X POST "$scope/rulesets" --input - <<<"$body" >/dev/null
  fi
  ok "ruleset $name on $scope"
}

setup() { # sha
  local sha="${1:?usage: sandbox.sh setup <sha>}"
  require_tools
  ensure_repo "$SRC_REPO"
  ensure_repo "$REPO"
  ensure_branch "$REPO" develop main
  sync "$sha"

  local src_id
  src_id=$(gh api "repos/$SRC_REPO" --jq .id)

  # The gate: production's rule, scoped to the sandbox. The enterprise owner
  # may bypass it, because sync and reset commit to main and move develop;
  # scenarios judge the required run itself, and E2E_BOT_TOKEN's refused merge.
  put_ruleset "orgs/$ORG" "$(jq -n --arg name "$RULESET_NAME" --arg repo "${REPO#*/}" \
    --arg path "$GATE_PATH" --argjson src "$src_id" '{
      name: $name, target: "branch", enforcement: "active",
      bypass_actors: [{actor_id: null, actor_type: "EnterpriseOwner", bypass_mode: "always"}],
      conditions: {
        ref_name: {include: ["refs/heads/main", "refs/heads/develop"], exclude: []},
        repository_name: {include: [$repo], exclude: [], protected: false}},
      rules: [{type: "workflows", parameters: {
        do_not_enforce_on_create: false,
        workflows: [{path: $path, repository_id: $src, ref: "refs/heads/main"}]}}]}')"

  # Production's automatic Copilot review, so tampering PRs get one.
  put_ruleset "repos/$REPO" "$(jq -n '{
      name: "pr-copilot", target: "branch", enforcement: "active", bypass_actors: [],
      conditions: {ref_name: {include: ["refs/heads/main", "refs/heads/develop"], exclude: []}},
      rules: [{type: "copilot_code_review",
               parameters: {review_draft_pull_requests: false, review_on_push: true}}]}')"
  ok "setup done; now: run.sh"
}

# --- sync ---------------------------------------------------------------------

sync() { # sha
  local sha="${1:?usage: sandbox.sh sync <sha>}" work
  require_tools
  sha=$(gh api "repos/$UPSTREAM/commits/$sha" --jq .sha) \
    || fail "$sha is not a pushed commit of $UPSTREAM"
  work=$(mktemp -d)

  # 1. The entrypoint, pinned to the commit under test.
  mkdir -p "$work/src/.github/workflows"
  gh api "repos/$UPSTREAM/contents/$GATE_PATH?ref=$sha" --jq .content | base64 -d \
    | sed "s|\(SteerSpec/\.github/\.github/workflows/[a-z-]*\.yml\)@v1|\1@$sha|" \
    >"$work/src/$GATE_PATH"
  grep -q "@$sha" "$work/src/$GATE_PATH" || fail "no @v1 pin rewritten in $GATE_PATH"
  printf '# strspc-gate-src\n\nRuleset workflow source for the strspc-gate e2e testbed. Synced from %s@%s.\n' \
    "$UPSTREAM" "$sha" >"$work/src/README.md"
  commit_tree "$SRC_REPO" main "e2e: sync $sha" "$work/src" >/dev/null
  ok "$SRC_REPO: $GATE_PATH at $sha"

  # 2. The realm, with the callers `strspc ci init` writes for both kinds.
  mkdir -p "$work/realm"
  cp -R "$E2E_DIR/fixtures/rules" "$work/realm/rules"
  (cd "$work/realm" \
    && strspc ci init --kind realm --branch main --workflow-ref "$sha" >/dev/null \
    && strspc ci init --kind consumer --branch main --workflow-ref "$sha" >/dev/null)
  # shellcheck disable=SC2016  # literal backticks
  printf '# strspc-ci-sandbox\n\nRealm under test for the strspc-gate e2e testbed. Synced from %s@%s with `strspc ci init` (%s).\n' \
    "$UPSTREAM" "$sha" "$(strspc --version | head -1)" >"$work/realm/README.md"
  local stale
  stale=$(comm -23 <(tree_paths "$REPO" main | sort) \
    <(cd "$work/realm" && find . -type f | sed 's|^\./||' | sort))
  # shellcheck disable=SC2086  # one path per word
  commit_tree "$REPO" main "e2e: sync $sha" "$work/realm" $stale >/dev/null
  gh api -X PATCH "repos/$REPO/git/refs/heads/develop" -f sha="$(head_oid "$REPO" main)" -F force=true >/dev/null
  gh variable set STRSPC_GATE_E2E_SHA -R "$REPO" --body "$sha" >/dev/null
  ok "$REPO: realm and ci init callers at $sha; develop on main"
  rm -rf "$work"
}

# --- reset / status -------------------------------------------------------------

reset() {
  require_tools
  local pr ref
  # Without --delete-branch: a release-diff PR has develop as its head. The e2e/
  # branches are deleted below, and develop is put back on main.
  for pr in $(gh pr list -R "$REPO" --state open --json number --jq '.[].number'); do
    gh pr close "$pr" -R "$REPO" >/dev/null || true
  done
  for ref in $(gh api "repos/$REPO/git/matching-refs/heads/e2e/" --jq '.[].ref'); do
    gh api -X DELETE "repos/$REPO/git/$ref" >/dev/null || true
  done
  apply_profile '{}'
  gh secret delete ANTHROPIC_API_KEY -R "$REPO" >/dev/null 2>&1 || true
  ensure_branch "$REPO" develop main
  gh api -X PATCH "repos/$REPO/git/refs/heads/develop" -f sha="$(head_oid "$REPO" main)" -F force=true >/dev/null
  ok "reset $REPO"
}

status() {
  echo "sandbox:   $REPO (sha under test: $(gh variable get STRSPC_GATE_E2E_SHA -R "$REPO" 2>/dev/null || echo none))"
  echo "source:    $SRC_REPO ($(gh api "repos/$SRC_REPO/contents/$GATE_PATH" --jq .content 2>/dev/null \
    | base64 -d | grep -o 'strspc-lint.yml@[0-9a-f]*' | head -1 || echo 'not synced'))"
  echo "ruleset:   $(gh api "orgs/$ORG/rulesets" 2>/dev/null \
    | jq -r --arg n "$RULESET_NAME" '.[] | select(.name == $n) | "\(.name) (\(.enforcement))"' || echo 'needs admin:org')"
  echo "variables:"; gh variable list -R "$REPO" | sed 's/^/  /'
  echo "open PRs:"; gh pr list -R "$REPO" --state open | sed 's/^/  /'
}

case "${1:-}" in
  setup) shift; setup "$@" ;;
  sync) shift; sync "$@" ;;
  reset) reset ;;
  status) status ;;
  *) sed -n '4,12p' "$0"; exit 2 ;;
esac
