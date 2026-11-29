#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Runs the strspc-gate scenarios against the testbed.
#
#   run.sh                    every scenario
#   run.sh bad-rule defaults  just these
#   run.sh --no-copilot       skip waiting for Copilot (no premium requests are
#                             saved: the pr-copilot ruleset still reviews)
#
# Run `sandbox.sh sync <sha>` first. Each scenario applies its variable profile,
# commits its changes to an e2e/ branch, opens a PR into main and judges the
# ruleset's required run. A failure is recorded and the run carries on; the
# summary table goes to stdout and $GITHUB_STEP_SUMMARY, and the exit status is
# non-zero if any scenario failed.
set -euo pipefail

# shellcheck source=e2e/strspc-gate/lib.sh
source "$(cd "${BASH_SOURCE[0]%/*}" && pwd)/lib.sh"

COPILOT=true
SELECTED=()
for arg in "$@"; do
  case "$arg" in
    --no-copilot) COPILOT=false ;;
    -*) fail "unknown flag $arg" ;;
    *) SELECTED+=("$arg") ;;
  esac
done

require_tools
SHA=$(gh variable get STRSPC_GATE_E2E_SHA -R "$REPO" 2>/dev/null) || fail "$REPO is not synced: run sandbox.sh sync <sha>"
CLI_LATEST=$(gh release view -R SteerSpec/strspc-CLI --json tagName --jq '.tagName | ltrimstr("v")')
FIXTURE="$E2E_DIR/fixtures"

# Every name asked for must be a scenario, or a typo would run nothing and pass.
if ((${#SELECTED[@]})); then
  KNOWN=$(jq -r '.scenarios[].name' "$MANIFEST")
  for name in "${SELECTED[@]}"; do
    grep -qxF -- "$name" <<<"$KNOWN" || fail "unknown scenario $name"
  done
fi

# The tampering scenarios rewrite or delete these files. They must be the
# sandbox's only strspc callers, or the real ones would keep running and the
# scenarios would pass without testing tampering.
CALLERS=(.github/workflows/strspc-lint.yml .github/workflows/strspc-check.yml)
check_callers() {
  local paths f body found=""
  paths=$(tree_paths "$REPO" main) || fail "cannot list $REPO's files"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    # Not piped into grep -q: under pipefail its early exit would fail the pipe.
    body=$(gh api "repos/$REPO/contents/$f" --jq .content | base64 -d) || fail "cannot read $f"
    if grep -Eq 'uses: *SteerSpec/\.github/\.github/workflows/strspc-(lint|check)\.yml@' <<<"$body"; then
      found+="$f"$'\n'
    fi
  done < <(grep -E '^\.github/workflows/[^/]+\.ya?ml$' <<<"$paths")
  [[ "$(sort <<<"${found%$'\n'}")" == "$(printf '%s\n' "${CALLERS[@]}" | sort)" ]] \
    || fail "$REPO's strspc callers are '${found//$'\n'/ }', expected '${CALLERS[*]}': update CALLERS to what strspc ci init writes"
}
check_callers

# --- changes --------------------------------------------------------------------

# Write one named change into <dir>, files to add, and print paths to delete.
# scenario() runs under `||`, where set -e is off, so every step that can fail
# returns non-zero explicitly; `fail` here would end the whole run.
change() { # name dir scenario
  local name="$1" dir="$2" wf=".github/workflows" readme
  mkdir -p "$dir/$wf" || return 1
  case "$name" in
    touch)
      readme=$(gh api "repos/$REPO/contents/README.md" --jq .content) || return 1
      { base64 -d <<<"$readme" && printf '\n<!-- e2e %s %s -->\n' "$3" "$(date -u +%FT%TZ)"; } \
        >"$dir/README.md" || return 1 ;;
    bad-rule)
      # The body changes but the rule_set hash does not: RL011.
      mkdir -p "$dir/rules" || return 1
      sed 's/MUST run from a pinned workflow/MUST run from anywhere/' \
        "$FIXTURE/rules/GATE.json" >"$dir/rules/GATE.json" || return 1
      ! cmp -s "$FIXTURE/rules/GATE.json" "$dir/rules/GATE.json" \
        || { warn "bad-rule: the fixture no longer has the text it edits"; return 1; } ;;
    delete-caller)
      printf '%s\n' "${CALLERS[@]}" ;;
    noop-caller)
      local f job
      for f in lint:rules check:check; do
        job=${f#*:}
        printf 'name: strspc %s\non: [push, pull_request]\njobs:\n  %s:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo ok\n' \
          "${f%%:*}" "$job" >"$dir/$wf/strspc-${f%%:*}.yml"
      done ;;
    spoof-caller)
      # Same caller and called job names as the real ones, so the contexts
      # `rules / lint` and `check / check` come out green.
      local kind job
      for kind in lint check; do
        job=$([[ $kind == lint ]] && echo rules || echo check)
        printf 'name: strspc %s\non: [push, pull_request]\njobs:\n  %s:\n    uses: ./.github/workflows/stub-%s.yml\n' \
          "$kind" "$job" "$kind" >"$dir/$wf/strspc-$kind.yml"
        printf 'name: stub %s\non: workflow_call\njobs:\n  %s:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo ok\n' \
          "$kind" "$kind" >"$dir/$wf/stub-$kind.yml"
      done ;;
    *) warn "unknown change $name"; return 1 ;;
  esac
}

# --- assertions -------------------------------------------------------------------

subst() { sed -e "s|{src}|$SRC_REPO|g" -e "s|{cli}|$CLI_LATEST|g" <<<"$1"; }

# Prints one problem per line; nothing means the run matched.
judge() { # run_id expect_json
  local run="$1" expect="$2" jobs line want key concl got
  want=$(jq -r .run <<<"$expect")
  got=$(run_conclusion "$run")
  [[ "$got" == "$want" ]] || echo "run concluded $got, expected $want"

  jobs=$(run_jobs "$run")
  while IFS=$'\t' read -r key concl; do
    [[ -n "$key" ]] || continue
    got=$(awk -F= -v k="$key" '$1 == k || index($1, k " / ") == 1 { print $2 }' <<<"$jobs" | sort -u | paste -sd, -)
    [[ "$got" == "$concl" ]] || echo "job $key: ${got:-absent}, expected $concl"
  done < <(jq -r '.jobs // {} | to_entries[] | "\(.key)\t\(.value)"' <<<"$expect")

  while IFS=$'\t' read -r key step concl; do
    [[ -n "$key" ]] || continue
    got=$(step_conclusion "$run" "$key" "$step")
    [[ "$got" == "$concl" ]] || echo "step '$step' of $key: ${got:-absent}, expected $concl"
  done < <(jq -r '.steps // [] | .[] | "\(.job)\t\(.step)\t\(.conclusion)"' <<<"$expect")

  if jq -e '.line' <<<"$expect" >/dev/null; then
    line="$(gate_line "$run") "
    while IFS= read -r want; do
      want=$(subst "$want")
      [[ "$line" == *"$want"* ]] || echo "log line lacks '$want': ${line:-no strspc-gate line}"
    done < <(jq -r '.line[]' <<<"$expect")
  fi
}

# --- scenarios ----------------------------------------------------------------------

declare -a ROWS=()
FAILED=0

scenario() { # json
  local s="$1" name head base=main branch dir oid pr run problems profile copilot="-" merge="-"
  name=$(jq -r .name <<<"$s")
  head=$(jq -r '.head // empty' <<<"$s")
  log "scenario $name: $(jq -r .description <<<"$s")"

  profile=$(subst "$(jq -c '.profile // {}' <<<"$s")")
  apply_profile "$profile"
  if jq -e '.dummy_key' <<<"$s" >/dev/null; then
    # Never a real key: the profile skips the check job, so nothing calls Claude.
    gh secret set ANTHROPIC_API_KEY -R "$REPO" --body "e2e-dummy-not-a-key" >/dev/null
  else
    gh secret delete ANTHROPIC_API_KEY -R "$REPO" >/dev/null 2>&1 || true
  fi

  if [[ -n "$head" ]]; then
    branch="$head"
  else
    branch="e2e/$name-$(date -u +%Y%m%d-%H%M%S)"
    gh api "repos/$REPO/git/refs" -f ref="refs/heads/$branch" -f sha="$(head_oid "$REPO" "$base")" >/dev/null
  fi

  dir=$(mktemp -d)
  local deletes=() c out
  out=$(mktemp)
  while IFS= read -r c; do
    if ! change "$c" "$dir" "$name" >"$out"; then
      rm -rf "$dir" "$out"; warn "$name: change $c failed"; return 1
    fi
    mapfile -t -O "${#deletes[@]}" deletes <"$out"
  done < <(jq -r '.changes[]' <<<"$s")
  rm -f "$out"
  # Called under `||`, so set -e is off in here: check each step that the rest
  # depends on, or a failed commit would read as "the gate never ran".
  oid=$(commit_tree "$REPO" "$branch" "e2e: $name" "$dir" "${deletes[@]}") || oid=""
  rm -rf "$dir"
  [[ "$oid" =~ ^[0-9a-f]{40}$ ]] || { warn "$name: commit to $branch failed"; return 1; }

  pr=$(gh pr create -R "$REPO" --base "$base" --head "$branch" --title "e2e: $name" \
    --body "strspc-gate scenario \`$name\` against SteerSpec/.github@$SHA." | grep -o '[0-9]*$') || pr=""
  [[ -n "$pr" ]] || { warn "$name: could not open the PR"; return 1; }

  if ! run=$(wait_gate_run "$oid"); then
    problems="no completed '$GATE_WORKFLOW_NAME' run for $oid within ${TIMEOUT}s: is the ruleset active?"
  else
    problems=$(judge "$run" "$(jq -c .expect <<<"$s")")
  fi

  if jq -e '.refuse_merge' <<<"$s" >/dev/null && [[ -n "${E2E_BOT_TOKEN:-}" ]]; then
    # Only GitHub's rule refusal counts. Any other failure (bad token, no write
    # access, merge method) never reached the gate, so it can't prove it held.
    local merge_out
    if merge_out=$(GH_TOKEN="$E2E_BOT_TOKEN" command gh pr merge "$pr" -R "$REPO" --squash 2>&1); then
      merge="MERGED"; problems+=$'\n'"a user without bypass merged it"
    elif grep -Eqi "$MERGE_REFUSED_RE" <<<"$merge_out"; then
      merge="refused"
    else
      merge="error"; problems+=$'\n'"bot merge failed for a reason other than the ruleset: $(tr '\n' ' ' <<<"$merge_out")"
    fi
  fi
  if $COPILOT && jq -e '.copilot' <<<"$s" >/dev/null; then
    copilot=$(copilot_verdict "$pr" "$name")
    [[ "$copilot" == flagged* ]] || warn "$name: Copilot $copilot the workflow change"
  fi

  gh pr close "$pr" -R "$REPO" >/dev/null 2>&1 || true
  if [[ -n "$head" ]]; then
    gh api -X PATCH "repos/$REPO/git/refs/heads/$head" -f sha="$(head_oid "$REPO" main)" -F force=true >/dev/null
  else
    gh api -X DELETE "repos/$REPO/git/refs/heads/$branch" >/dev/null 2>&1 || true
  fi

  problems=$(sed '/^$/d' <<<"$problems")
  if [[ -z "$problems" ]]; then
    ok "$name"
    ROWS+=("| $name | pass | ${run:-} | $copilot | $merge | |")
  else
    FAILED=$((FAILED + 1))
    while IFS= read -r p; do warn "$name: $p"; done <<<"$problems"
    ROWS+=("| $name | **FAIL** | ${run:-} | $copilot | $merge | ${problems//$'\n'/; } |")
  fi
}

while IFS= read -r s; do
  name=$(jq -r .name <<<"$s")
  if ((${#SELECTED[@]})) && [[ " ${SELECTED[*]} " != *" $name "* ]]; then continue; fi
  scenario "$s" || { FAILED=$((FAILED + 1)); ROWS+=("| $name | **ERROR** | | | | harness error |"); }
done < <(jq -c '.scenarios[]' "$MANIFEST")

apply_profile '{}'
gh secret delete ANTHROPIC_API_KEY -R "$REPO" >/dev/null 2>&1 || true

{
  echo "### strspc-gate e2e: SteerSpec/.github@${SHA:0:12} on $REPO"
  echo
  echo "| scenario | result | gate run | Copilot | bot merge | problems |"
  echo "|---|---|---|---|---|---|"
  printf '%s\n' "${ROWS[@]}"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

log "Copilot reviews saved in $LOG_DIR"
((FAILED == 0)) || fail "$FAILED scenario(s) failed"
ok "all scenarios passed"
