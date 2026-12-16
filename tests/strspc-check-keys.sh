#!/usr/bin/env bash
# Runs the key-selection steps of .github/workflows/strspc-check.yml (Detect
# evaluator key, Require the evaluator, Summarize the evaluation) over a table
# of configs and secrets, so a change that picks the wrong key, enforces the
# wrong one or reports the wrong mode fails CI. The scripts are read from the
# workflow itself with yq, and the `if:` of the Require step is mirrored here.
#
# Usage: tests/strspc-check-keys.sh   (needs bash, yq; run from anywhere)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
wf="$root/.github/workflows/strspc-check.yml"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

step() { # name -> script file
  local f="$tmp/$(tr -c 'a-zA-Z0-9' _ <<<"$1").sh"
  NAME="$1" yq -r '.jobs.check.steps[] | select(.name == strenv(NAME)) | .run' "$wf" >"$f"
  [[ -s "$f" && "$(cat "$f")" != null ]] || { echo "no step '$1' in $wf" >&2; exit 2; }
  echo "$f"
}
detect=$(step "Detect evaluator key")
require=$(step "Require the evaluator")
summary=$(step "Summarize the evaluation")

failed=0
# provider ("-" = no evaluator key in the config), ANTHROPIC set, OPENAI set,
# OPENROUTER set, static-only, fork, then the expected has_key, key_name, Require result
# (skip, ok or fail) and summary.
while IFS='|' read -r provider anth oai ort static fork want_has want_key want_req want_sum; do
  [[ -z "$provider" || "$provider" == \#* ]] && continue
  case_dir="$tmp/case"; rm -rf "$case_dir"; mkdir -p "$case_dir/.strspc"
  if [[ "$provider" == - ]]; then
    printf 'rules: []\n' >"$case_dir/.strspc/config.yaml"
  else
    printf 'evaluator:\n  provider: "%s"\n' "$provider" >"$case_dir/.strspc/config.yaml"
  fi
  label="provider=$provider anthropic=$anth openai=$oai openrouter=$ort static-only=$static fork=$fork"

  out="$case_dir/out"; : >"$out"
  (cd "$case_dir" && GITHUB_OUTPUT="$out" HAS_ANTHROPIC_KEY=$anth HAS_OPENAI_KEY=$oai HAS_OPENROUTER_KEY=$ort \
    STATIC_ONLY=$static FORK=$fork DEPENDABOT=false bash "$detect")
  get() { sed -n "s/^$1=//p" "$out"; }
  has=$(get has_key); key=$(get key_name); prov=$(get provider)

  # The Require step's `if:`, with require-evaluator and check set.
  req=skip; msg=""
  if [[ "$static" != true && "$has" != true && "$prov" != null ]]; then
    if msg=$(PROVIDER=$prov KEY_NAME=$key FORK=$fork DEPENDABOT=false bash "$require"); then req=ok; else req=fail; fi
  fi
  sum=$(GITHUB_STEP_SUMMARY=/dev/null HAS_KEY=$has KEY_NAME=$key PROVIDER=$prov FORK=$fork \
    DEPENDABOT=false STATIC_ONLY=$static bash "$summary")

  problems=()
  [[ "$has" == "$want_has" ]] || problems+=("has_key=$has, want $want_has")
  [[ "$key" == "$want_key" ]] || problems+=("key_name=$key, want $want_key")
  [[ "$req" == "$want_req" ]] || problems+=("require=$req, want $want_req")
  [[ "$req" == skip || "$msg" == *"$want_key"* ]] || problems+=("require message names no $want_key: $msg")
  [[ "$sum" == "strspc check: $want_sum" ]] || problems+=("summary '$sum', want 'strspc check: $want_sum'")
  if ((${#problems[@]})); then
    failed=1; echo "FAIL $label"; printf '  %s\n' "${problems[@]}"
  else
    echo "ok   $label"
  fi
done <<'EOF'
# provider|anthropic|openai|openrouter|static|fork|has_key|key_name|require|summary
claude|true|false|false|false|false|true|ANTHROPIC_API_KEY|skip|evaluated with claude
claude|false|true|false|false|false|false|ANTHROPIC_API_KEY|fail|static-only (ANTHROPIC_API_KEY unavailable)
openai|false|true|false|false|false|true|OPENAI_API_KEY|skip|evaluated with openai
openai|true|true|false|false|false|true|OPENAI_API_KEY|skip|evaluated with openai
openai|true|false|false|false|false|false|OPENAI_API_KEY|fail|static-only (OPENAI_API_KEY unavailable)
openai|true|false|false|false|true|false|OPENAI_API_KEY|ok|static-only (fork pull request: no secrets)
OpenAI|false|true|false|false|false|true|OPENAI_API_KEY|skip|evaluated with openai
openai|false|true|false|true|false|false|OPENAI_API_KEY|skip|static-only (static-only input)
x;y|true|false|false|false|false|true|ANTHROPIC_API_KEY|skip|evaluated with invalid
-|true|false|false|false|false|true|ANTHROPIC_API_KEY|skip|static-only (evaluator.provider: null)
-|false|true|false|false|false|false|ANTHROPIC_API_KEY|skip|static-only (evaluator.provider: null)
openrouter|false|false|true|false|false|true|OPENROUTER_API_KEY|skip|evaluated with openrouter
openrouter|true|true|true|false|false|true|OPENROUTER_API_KEY|skip|evaluated with openrouter
openrouter|true|true|false|false|false|false|OPENROUTER_API_KEY|fail|static-only (OPENROUTER_API_KEY unavailable)
openrouter|false|false|false|false|true|false|OPENROUTER_API_KEY|ok|static-only (fork pull request: no secrets)
OpenRouter|false|false|true|false|false|true|OPENROUTER_API_KEY|skip|evaluated with openrouter
openrouter|false|false|true|true|false|false|OPENROUTER_API_KEY|skip|static-only (static-only input)
claude|false|false|true|false|false|false|ANTHROPIC_API_KEY|fail|static-only (ANTHROPIC_API_KEY unavailable)
openai|false|false|true|false|false|false|OPENAI_API_KEY|fail|static-only (OPENAI_API_KEY unavailable)
ollama|false|false|false|false|false|true||skip|evaluated with ollama (no key)
Ollama|true|true|true|false|false|true||skip|evaluated with ollama (no key)
ollama|false|false|false|false|true|true||skip|evaluated with ollama (no key)
ollama|false|false|false|true|false|false||skip|static-only (static-only input)
EOF
exit $failed
