# e2e harness: strspc-gate

End-to-end tests for [`strspc-required.yml`](../../.github/workflows/strspc-required.yml), the entrypoint an
organization ruleset requires so that `strspc-lint` and `strspc-check` gate a PR the PR cannot rewrite
([#35](https://github.com/SteerSpec/.github/issues/35)). The harness runs against a testbed in the
`testbed-multi-org` organization, in the same way as strspc-pr-review's `e2e/pr-auto-approve`.

## Layout

| File | Role |
| ---- | ---- |
| `scenarios.json` | **The suite.** Each scenario's variable profile, the changes its PR makes, and the run it expects |
| `run.sh` | Runs the scenarios and prints a pass/fail table, which also goes to `$GITHUB_STEP_SUMMARY` |
| `sandbox.sh` | Keeps the testbed in a known shape, as code: `setup`, `sync <sha>`, `reset`, `status` |
| `lib.sh` | Shared helpers. Sourced, not executed |
| `fixtures/rules/` | The realm the sandbox holds: one entity, one Draft rule, made with `strspc realm init` |

## The testbed

A ruleset workflow can only come from a repository in the organization it runs in, so the testbed has two
repositories:

| Repository | Role |
| ---------- | ---- |
| `testbed-multi-org/strspc-gate-src` | The ruleset's workflow source. `sync` copies `strspc-required.yml` from the commit under test and rewrites its `@v1` pins to that commit |
| `testbed-multi-org/strspc-ci-sandbox` | The realm under test. `sync` writes its callers and `.strspc/config.yaml` with **`strspc ci init`**, for both the realm and consumer kinds, pinned to the commit under test. That is what an adopting repository gets |

Two rulesets apply to the sandbox's `main` and `develop`:

- **`strspc-gate-e2e`** is an organization ruleset with production's `workflows` rule. It requires
  `strspc-gate-src`'s `.github/workflows/strspc-required.yml` at `main`. The enterprise owner may bypass
  it, because `sync` commits to `main` and moves `develop`.
- **`pr-copilot`** is a repository ruleset. Copilot reviews every push, as in production.

Every commit goes through GraphQL `createCommitOnBranch`, which GitHub signs, so the enterprise
signed-commit ruleset is met without local signing.

## Setup

Needs Bash 4+ (on macOS, `brew install bash`), `jq`, a local `strspc` (for `ci init`), and `gh` authenticated
as the enterprise owner. The org ruleset needs `admin:org`, and writing `.github/workflows/` files through
the API needs `workflow`:

```bash
gh auth refresh -h github.com -s admin:org,workflow

e2e/strspc-gate/sandbox.sh setup "$(git rev-parse HEAD)" # once: repos, develop, first sync, rulesets
e2e/strspc-gate/sandbox.sh sync "$(git rev-parse HEAD)"  # later commits; each must be pushed
e2e/strspc-gate/sandbox.sh status
e2e/strspc-gate/sandbox.sh reset                         # close PRs, drop e2e/ branches and variables
```

`sync` uses the local `strspc` for `ci init`, so the callers come from the CLI you have installed. The
sandbox README records which version wrote them.

## Run

```bash
e2e/strspc-gate/run.sh                   # every scenario
e2e/strspc-gate/run.sh bad-rule defaults # just these
e2e/strspc-gate/run.sh --no-copilot      # don't wait for Copilot's reviews
```

### In CI

[`gate-e2e.yml`](../../.github/workflows/gate-e2e.yml) runs `sync` and `run.sh` on every promotion PR
(`develop` into `main`) and on dispatch, where `scenarios` picks some and `copilot` can skip the
Copilot waits. Runs take turns on the one testbed, and a failed or cancelled run resets the sandbox.
It needs the `E2E_ADMIN_TOKEN` secret on SteerSpec/.github: a fine-grained token of the enterprise owner,
limited to `strspc-ci-sandbox` and `strspc-gate-src`, with Actions read and Contents, Pull requests,
Variables, Secrets and Workflows read and write. The owner's bypass of `strspc-gate-e2e` covers `sync`'s
commits. `setup` still runs by hand, with `admin:org`.

For each scenario, `run.sh`:

1. Applies the scenario's profile: every variable the gate reads is set or deleted
2. Commits the scenario's changes to a new `e2e/` branch and opens a PR into `main`
3. Waits for the `strspc required` run on the PR's head commit
4. Checks the run's conclusion, its jobs, the steps it names, and the line the `config` job logs:

   ```text
   strspc-gate repo=… pr=… path=rules/ cli=latest core=false refs=false lint=true check=true require_eval=true release_branch=none has_anthropic_key=false has_openai_key=false has_openrouter_key=false workflow=…
   ```

5. Closes the PR and deletes the branch

**A scenario asserts what the gate ran, not only whether it passed.** A skipped job counts as passed
and a missing run looks like a broken ruleset, so the job and step conclusions and the log line are
part of every expectation.

| Scenario | Proves |
| -------- | ------ |
| `platform` | The gated repo's variables and secrets reach the ruleset run, the reusable calls work, and `github.workflow_ref` names the source repo |
| `defaults` | With no variables both jobs run with the defaults (fail-closed), including the lifecycle diff. The sandbox's config names `claude` and the repo has no key, so the required evaluator fails the check |
| `bad-rule` | A rule edited without a rehash fails the gate |
| `delete-caller` | A PR that deletes its own callers still gets the real check |
| `noop-caller` | A PR that turns its callers into passing no-ops still gets the real check |
| `spoof-caller` | A PR that makes `rules / lint` and `check / check` green with local stubs still gets the real check. That is the attack the old status-check rule could not stop |
| `release-diff` | With `STRSPC_RELEASE_BRANCH=develop`, a same-repo `develop → main` PR skips only the lifecycle diff |
| `release-unset` | Without `STRSPC_RELEASE_BRANCH`, a `develop → main` PR is diffed: the branch name alone skips nothing |
| `refs-only` | With `STRSPC_REFS` on and `STRSPC_CHECK` off, the check job runs the citation check alone, after restoring the base's config |
| `opt-out` | `STRSPC_LINT` and `STRSPC_CHECK` set to `false` ungate the repo. This one is documented, not fixed |

`release-diff` and `release-unset` set `STRSPC_REQUIRE_EVALUATOR=false`, so the keyless sandbox
passes static-only. `release-unset` also asserts that the strict step is skipped.
The evaluated diff on a release promotion, which leaves the rules path out, is not checked
here: `tests/strspc-check-promotion.sh` covers it in CI.

`platform` stores a dummy `ANTHROPIC_API_KEY` secret to prove that secrets arrive, and skips the check
job so nothing calls the evaluator. The harness deletes the secret afterwards.

### Copilot

The tampering scenarios (`delete-caller`, `noop-caller`, `spoof-caller`) wait up to `E2E_COPILOT_WAIT`
seconds (600) for Copilot's review. The table records whether it flagged the workflow change:

- **flagged**: an inline comment on a `.github/workflows/` file.
- **flagged (summary)**: no such comment, but the review's opening verdict names workflows, callers or CI.
  A deleted file has no line to comment on, so a deletion can only be flagged this way. Only the text
  before Copilot's first list or table counts, because its file overview names every changed path.

The bodies and those comments are saved under `E2E_LOG_DIR` so a person can judge them. In the first run
(November 2026) Copilot flagged all three tampering PRs. The other scenarios don't wait for Copilot; run
offline on all ten sandbox PRs of that run, the summary test matched only the three tampering ones. The verdict is a warning, never a failure: Copilot isn't deterministic, and the gate must hold without it. Each review costs a premium
request, so run the suite on demand and before a release, not on every PR.

### Refused merges

With `E2E_BOT_TOKEN` set to a token of a user with write access and no bypass, the tampering scenarios
also try to merge the PR as that user and fail if GitHub lets it through.

## Environment variables

| Variable | Default | Description |
| -------- | ------- | ----------- |
| `E2E_ORG` | `testbed-multi-org` | Testbed organization |
| `E2E_REPO` | `$E2E_ORG/strspc-ci-sandbox` | Realm under test |
| `E2E_SRC_REPO` | `$E2E_ORG/strspc-gate-src` | Ruleset workflow source |
| `E2E_OWNER_LOGIN` | `pleberre` | The identity `gh` must be authenticated as |
| `E2E_BOT_TOKEN` | — | See [Refused merges](#refused-merges) |
| `E2E_TIMEOUT` | `600` | Seconds to wait for the gate's run |
| `E2E_COPILOT_WAIT` | `600` | Seconds to wait for Copilot's review |
| `E2E_POLL_INTERVAL` | `10` | Seconds between polls |
| `E2E_LOG_DIR` | a temp dir | Where Copilot's reviews are saved |
| `E2E_GH_RETRIES`, `E2E_GH_RETRY_DELAY` | `3`, `10` | Retries of a transient GitHub error |
