<div align="center">

<img src="https://steerspec.dev/assets/logo-transparent.svg" alt="SteerSpec logo" width="96" height="96">

# SteerSpec community health files

**Org-wide defaults and the public profile for the [SteerSpec](https://github.com/SteerSpec) organization.**

[![CI](https://github.com/SteerSpec/.github/actions/workflows/ci.yml/badge.svg)](https://github.com/SteerSpec/.github/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

[Contents](#contents) · [How defaults apply](#how-defaults-apply) · [Branches and releases](#branches-and-releases) · [Wiring a repository](#wiring-a-repository) · [Trusted strspc gate](#trusted-strspc-gate) · [Contributing](#contributing)

</div>

This repository holds the community health files GitHub applies to every SteerSpec repository that
doesn't define its own, plus the README rendered on the organization page. For the project itself,
visit [steerspec.dev](https://steerspec.dev).

## Contents

| File | Purpose |
| ---- | ------- |
| [`profile/README.md`](profile/README.md) | The public organization profile |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | How to propose changes |
| [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) | Community standards |
| [`SECURITY.md`](SECURITY.md) | How to report a vulnerability |
| [`LICENSE`](LICENSE) | Apache 2.0 |
| [`.github/workflows/`](.github/workflows) | CI: markdown lint, link integrity, SteerSpec checks, the gate e2e on promotions, PR auto-approve, release sync-back |
| [`.github/workflows/strspc-commitlint.yml`](.github/workflows/strspc-commitlint.yml) | Reusable commit-message lint for pull requests, against the caller's commitlint config; skips Dependabot PRs |
| [`.github/workflows/strspc-required.yml`](.github/workflows/strspc-required.yml) | The SteerSpec checks as a trusted gate, required by an org ruleset so a PR can't rewrite them |
| [`e2e/strspc-gate/`](e2e/strspc-gate) | End-to-end tests of that gate in a testbed org |
| [`rules/`](rules) | The `dev.steerspec.github` realm: rules for the reusable workflows (`RWF`) and the gate (`REQGATE`) |
| [`.strspc/config.yaml`](.strspc/config.yaml) | The rule sources `strspc check` resolves here: core and this realm |

Like every SteerSpec repository that ships platform code, this one owns its rules as a realm, and CI
validates the realm on each pull request. The rules and check jobs in [`ci.yml`](.github/workflows/ci.yml)
call the local copies of `strspc-lint.yml` and `strspc-check.yml`, so a pull request runs its own
version of them. Edit `rules/` only through the `strspc` CLI, so hashes stay consistent.

## How defaults apply

A repository inherits these files unless it ships its own copy. A repo's own file always wins, so
override per repo whenever the org default doesn't fit.

## Branches and releases

`develop` is the default branch. Pull requests go to `develop` and are squashed, so the PR title
becomes the commit release-please reads. A `chore: promote develop to main` pull request, merged with
a merge commit, carries the bundle to `main`. release-please then opens a release PR; merging it tags
`vX.Y.Z`, moves `v1`, and opens a pull request that syncs the release back into `develop`.

Callers that pin `@main` see only promoted workflows, and callers that pin `@v1` only released ones.
Release tags cannot be moved or deleted, and only the steerspec-sync App, used by the release
workflow, can move `v1`.

## Wiring a repository

Don't write the callers of the reusable SteerSpec workflows by hand. In the repository, run:

```bash
strspc ci init            # realm repo → strspc-lint.yml; other repos → strspc-check.yml + .strspc/config.yaml
strspc ci init --dry-run  # print the files instead of writing them
```

A repository with `rules/realm.json` gets `.github/workflows/strspc-lint.yml`, which validates the
realm, lints its entities and checks lifecycle transitions. Any other repository gets
`.github/workflows/strspc-check.yml` and a `.strspc/config.yaml` naming the rules it consumes. Pass
`--rules-source` to point a consumer at a realm, `--workflow-ref` to pin a ref of this repository
(default `v1`), `--cli-version` to pin a strspc release, and `--force` to regenerate existing files. Without
`--cli-version`, the workflows install the release named by the `STRSPC_CLI_VERSION` variable, or
the latest one, so one organization variable can hold every repository on a known-good release.
The next strspc release adds `strspc ci update`, which rewrites those workflows from the current
templates and keeps their inputs. The
[CLI's CI guide](https://github.com/SteerSpec/strspc-CLI/blob/main/docs/render-and-ci.md#continuous-integration)
has every flag.

These callers run from the PR's head, so the PR they check can change them. To make the checks a gate,
add the trusted gate below.

## Trusted strspc gate

A repository's own `strspc-lint` and `strspc-check` callers run from the PR's head, so the PR they
check can rewrite or delete them. For a gate a PR can't weaken, an org ruleset requires
[`strspc-required.yml`](.github/workflows/strspc-required.yml) through a `workflows` rule pinned to
`refs/tags/v1`; GitHub reads that file at the pinned ref. Its header has the ruleset setup.

The gate evaluates each PR with the provider's key, so a gated repository's own `strspc-check` caller
passes no key: otherwise the same PR is evaluated, and billed, twice. Keyless, it stays a structural
check on the PR, as non-blocking feedback. `strspc ci init --kind consumer --gated` writes it that way.

Each gated repository configures the gate with repository variables, which only its admins can set:

| Variable | Default | Effect |
| -------- | ------- | ------ |
| `STRSPC_RULES_PATH` | `rules/` | Realm directory |
| `STRSPC_CORE` | `false` | `true` for the core realm |
| `STRSPC_REFS` | `false` | `true` validates the rule ids Markdown files cite |
| `STRSPC_REFS_ALLOW_STATE` | `D` | States a citation may name; `none` allows none |
| `STRSPC_REFS_EXCLUDE` | none | Globs the citation check skips |
| `STRSPC_CLI_VERSION` | `latest` | strspc release. The repository's own `strspc-lint` and `strspc-check` callers use it too, unless they pass `cli-version` |
| `STRSPC_LINT` | runs | `false` skips the realm lint |
| `STRSPC_CHECK` | runs | `false` skips `strspc check` |
| `STRSPC_REQUIRE_EVALUATOR` | required | When the config names an evaluator, a same-repository PR without the provider's key (`ANTHROPIC_API_KEY`, `OPENAI_API_KEY` for `openai`, or `OPENROUTER_API_KEY` for `openrouter`; `ollama` needs none) fails the check. `false` lets it run static-only. A fork PR only warns, and runs static-only unless the provider is `ollama`, which reads no key |
| `STRSPC_RELEASE_BRANCH` | none | Branch whose PRs into `main` skip the lifecycle diff and leave the realm out of the evaluated diff |

The gate is fail-closed: a repository with no variables runs both jobs with the defaults. Setting both
`STRSPC_LINT` and `STRSPC_CHECK` to `false`, with `STRSPC_REFS` unset, ungates the repository.

**`STRSPC_RELEASE_BRANCH`.** The lifecycle diff (`strspc diff`) rejects skipped lifecycle steps. A
promotion PR such as `develop → main` aggregates steps that were each diffed on their way into
`develop`, so the diff would misread it. Set `STRSPC_RELEASE_BRANCH=develop` in every repository that
promotes `develop` to `main`; the diff is then skipped only on a PR from that branch, in the same
repository, into `main`. Unset, every PR is diffed: a branch name proves nothing by itself, and in a
repository without `develop` a writer could create one to skip the diff. Name a branch only if the
ruleset covers it, so it changes only through PRs that were themselves diffed.

The same PRs also leave `STRSPC_RULES_PATH` out of the diff `strspc check` evaluates
(`release-promotion` in `strspc-check.yml`). From strspc 1.59.0 rule files reach the evaluator, and a
promotion folds a rule's Draft add and its later promotion into one change, which a lifecycle rule
reads as a violation. On a promotion the evaluator therefore doesn't judge rule files; each of those
changes was judged on its own PR into `develop`. The job summary says when the realm was left out.

**What `strspc check` and the citation check read.** Both run in the gate's check job, which reads
`.strspc/config.yaml`, and every local rule source and local realm dependency it names, from the PR's
base. A PR therefore can't point them at empty rules, drop dependencies or clear `fail_on`. The rule
files of the realm at `STRSPC_RULES_PATH` stay the PR's copy, because the same gate lints them and
diffs their lifecycle: a rule the PR adds is checked, and can be cited, in that PR. The realm's
`realm.json` manifests, sub-realms' included, come from the base, so a dependency bump applies from
the next PR. With `STRSPC_LINT=false` nothing vouches
for the realm, so it is read from the base too. A change to the config or to the other sources applies
from the next PR. A repository's first config needs a merge with bypass, or `STRSPC_CHECK=false`
until it lands, and so does a new realm or sub-realm manifest. Rule sources can't contain symlinks.

## Contributing

Changes here affect every repository in the org, so keep them small and open a pull request. See
[`CONTRIBUTING.md`](CONTRIBUTING.md).
