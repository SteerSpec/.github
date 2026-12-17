# Changelog

## [1.11.1](https://github.com/SteerSpec/.github/compare/v1.11.0...v1.11.1) (2026-12-17)


### Bug Fixes

* **strspc-check:** leave the rules path out of the evaluated diff on release promotions ([#93](https://github.com/SteerSpec/.github/issues/93)) ([a82cb67](https://github.com/SteerSpec/.github/commit/a82cb67b29a17af6ee9796a88dde1b803cd8e9ab))

## [1.11.0](https://github.com/SteerSpec/.github/compare/v1.10.1...v1.11.0) (2026-12-17)


### Features

* **strspc-check:** add OPENROUTER_API_KEY, and ollama with no key ([#88](https://github.com/SteerSpec/.github/issues/88)) ([6c2862e](https://github.com/SteerSpec/.github/commit/6c2862ecb8c61a636a8c258e7813dd6279c98214))


### Workflows

* re-evaluate PRs when the org's strspc required workflow finishes ([#89](https://github.com/SteerSpec/.github/issues/89)) ([d8b1c33](https://github.com/SteerSpec/.github/commit/d8b1c3306203b766d3c225ffb1569e8c52441bbc))


### Documentation

* say a gated repo's own strspc-check caller stays keyless ([#86](https://github.com/SteerSpec/.github/issues/86)) ([489c509](https://github.com/SteerSpec/.github/commit/489c5094dd3cebfacb6b029f8e18a55be5b4954e))

## [1.10.1](https://github.com/SteerSpec/.github/compare/v1.10.0...v1.10.1) (2026-12-15)


### Workflows

* run the strspc-gate e2e on promotion PRs ([#82](https://github.com/SteerSpec/.github/issues/82)) ([34c7d5c](https://github.com/SteerSpec/.github/commit/34c7d5cd7d365f7ea07112608b55d12a2b789ea3))

## [1.10.0](https://github.com/SteerSpec/.github/compare/v1.9.0...v1.10.0) (2026-12-15)


### Features

* let STRSPC_CLI_VERSION hold the CLI in strspc-check and strspc-lint ([#78](https://github.com/SteerSpec/.github/issues/78)) ([485b1f4](https://github.com/SteerSpec/.github/commit/485b1f4ee8d617b47d3e2372f9eab8960a0e26ed))


### Bug Fixes

* **e2e:** declare the core dependency in the gate fixture realm ([#77](https://github.com/SteerSpec/.github/issues/77)) ([f0bac8b](https://github.com/SteerSpec/.github/commit/f0bac8b81096fee1ac0f762b84a17ed9c944ef45))

## [1.9.0](https://github.com/SteerSpec/.github/compare/v1.8.0...v1.9.0) (2026-12-14)


### Features

* add a core-version input to strspc-check and strspc-lint for a latest-core canary ([#71](https://github.com/SteerSpec/.github/issues/71)) ([1b01e87](https://github.com/SteerSpec/.github/commit/1b01e8769155aecb1bfc1b617c6bc815ad98c442))
* **strspc-check:** pick the evaluator key from the provider, adding OPENAI_API_KEY ([#70](https://github.com/SteerSpec/.github/issues/70)) ([1320c06](https://github.com/SteerSpec/.github/commit/1320c062c71ef81b25c9f0d8b72b1666c21f2843))
* **strspc-lint:** pass core-version to strspc realm validate ([#73](https://github.com/SteerSpec/.github/issues/73)) ([d0d7c90](https://github.com/SteerSpec/.github/commit/d0d7c905778d1e50a2ac0bf4b9bb4750c7d2e9db))


### Bug Fixes

* **rules:** name the provider's key in RWF-005 and REQGATE-006 ([#72](https://github.com/SteerSpec/.github/issues/72)) ([b7bd09f](https://github.com/SteerSpec/.github/commit/b7bd09f682ca7cf94abd30f2f0deb2a5b0f73009))

## [1.8.0](https://github.com/SteerSpec/.github/compare/v1.7.1...v1.8.0) (2026-12-10)


### Features

* **strspc-check:** pass JEV_API_KEY to the evaluating step for evaluator.triage ([94faa53](https://github.com/SteerSpec/.github/commit/94faa539072f809489dded1754d23fd559e5da41))


### Workflows

* sync auto-approve caller to v1.14.0 ([#65](https://github.com/SteerSpec/.github/issues/65)) ([f9c1563](https://github.com/SteerSpec/.github/commit/f9c15631bf24d9f2d679ae657a517e3cc2c17215))

## [1.7.1](https://github.com/SteerSpec/.github/compare/v1.7.0...v1.7.1) (2026-12-03)


### Bug Fixes

* **rules:** exempt a Dependabot pull request from REQGATE-006 ([#61](https://github.com/SteerSpec/.github/issues/61)) ([5c58832](https://github.com/SteerSpec/.github/commit/5c58832b05a8f2508d46ee2f23ba3fc303bd5e00))

## [1.7.0](https://github.com/SteerSpec/.github/compare/v1.6.0...v1.7.0) (2026-12-03)


### Features

* add a reusable commitlint workflow that skips Dependabot PRs ([#57](https://github.com/SteerSpec/.github/issues/57)) ([4a995d3](https://github.com/SteerSpec/.github/commit/4a995d396dc1a1abb5459e93825ef9de51860b6e))


### Bug Fixes

* **strspc-check:** run static-only with a warning on a Dependabot run ([#56](https://github.com/SteerSpec/.github/issues/56)) ([02c9a13](https://github.com/SteerSpec/.github/commit/02c9a131df06ffd12ba39026101d240889511c23))

## [1.6.0](https://github.com/SteerSpec/.github/compare/v1.5.0...v1.6.0) (2026-12-02)


### Features

* fail the strspc gate when a configured evaluator has no key ([#52](https://github.com/SteerSpec/.github/issues/52)) ([e8dd4e2](https://github.com/SteerSpec/.github/commit/e8dd4e20752807288005936d7bdc4ddcbc979019))


### Workflows

* evaluate changes with the claude provider ([#50](https://github.com/SteerSpec/.github/issues/50)) ([0065d71](https://github.com/SteerSpec/.github/commit/0065d71795d8037fbbb96124188ba37962754647))

## [1.5.0](https://github.com/SteerSpec/.github/compare/v1.4.0...v1.5.0) (2026-11-30)


### Features

* add the dev.steerspec.github realm for the workflows and gate ([#42](https://github.com/SteerSpec/.github/issues/42)) ([8b18c8b](https://github.com/SteerSpec/.github/commit/8b18c8b871cf437c3cfebcf1625c3f8c20dff88f))
* run the strspc-required gate on this repository too ([#44](https://github.com/SteerSpec/.github/issues/44)) ([4731040](https://github.com/SteerSpec/.github/commit/4731040e786791996ca683d76e475d23875b2a45))


### Bug Fixes

* abandon RWF-002, the pull_request_target rule ([#43](https://github.com/SteerSpec/.github/issues/43)) ([5115267](https://github.com/SteerSpec/.github/commit/51152676cf36f97c9eb4ca61ca6dddc6a6ac0b3a))


### Documentation

* point the README at strspc ci init ([#41](https://github.com/SteerSpec/.github/issues/41)) ([1bb5c3c](https://github.com/SteerSpec/.github/commit/1bb5c3cac4d7342c60adc25d5fa93163fdc2d01c))

## [1.4.0](https://github.com/SteerSpec/.github/compare/v1.3.2...v1.4.0) (2026-11-29)


### Features

* add a required-workflow entrypoint for trusted strspc gates ([#36](https://github.com/SteerSpec/.github/issues/36)) ([cfef2a7](https://github.com/SteerSpec/.github/commit/cfef2a715261efc936afc4c225c0b22daca95292))


### Workflows

* sync auto-approve caller to v1.12.3 ([#37](https://github.com/SteerSpec/.github/issues/37)) ([273fa56](https://github.com/SteerSpec/.github/commit/273fa5637730d934b10cc3cec35f17411d214b7a))

## [1.3.2](https://github.com/SteerSpec/.github/compare/v1.3.1...v1.3.2) (2026-11-28)


### Bug Fixes

* create the sync branch when it does not exist yet ([#30](https://github.com/SteerSpec/.github/issues/30)) ([350df2d](https://github.com/SteerSpec/.github/commit/350df2df40c707913587fca50e7866771977dbdb))

## [1.3.1](https://github.com/SteerSpec/.github/compare/v1.3.0...v1.3.1) (2026-11-28)


### Workflows

* move v1 with the App token the tag ruleset allows ([b455c30](https://github.com/SteerSpec/.github/commit/b455c30529dfc0add0c36ecbb923b55924cfd9e6))
* release from main and promote from develop ([ddf0813](https://github.com/SteerSpec/.github/commit/ddf0813bac2d2f28894b2b056d64a7d6affe63b3))
* release from main and promote from develop ([bfc0231](https://github.com/SteerSpec/.github/commit/bfc02315e81ca8041dfa65b9b3a5c665b43a8b70))

## [1.3.0](https://github.com/SteerSpec/.github/compare/v1.2.1...v1.3.0) (2026-11-27)


### Features

* add a reusable workflow that syncs a release back into develop ([2bafe9a](https://github.com/SteerSpec/.github/commit/2bafe9a2e364a5fefac7adb97ebe5d39970b5381))
* add a reusable workflow that syncs a release back into develop ([73a285f](https://github.com/SteerSpec/.github/commit/73a285f2c768f7383513bdb15d64c41df3bb2901))


### Bug Fixes

* keep a sync branch with commits of its own when closing a stale PR ([a68e3a4](https://github.com/SteerSpec/.github/commit/a68e3a4c70f344556087aa37bedf5e3e83d1f5cc))

## [1.2.1](https://github.com/SteerSpec/.github/compare/v1.2.0...v1.2.1) (2026-11-07)


### Documentation

* **readme:** show the transparent logo ([07fb14a](https://github.com/SteerSpec/.github/commit/07fb14accf4950b5e3270b4720044d9dcc74881e))
* **readme:** show the transparent logo ([6cfcd94](https://github.com/SteerSpec/.github/commit/6cfcd94d54b5fed4511423f69c02fc8ab1d26f31))

## [1.2.0](https://github.com/SteerSpec/.github/compare/v1.1.1...v1.2.0) (2026-11-01)


### Features

* **deps-bump:** commit _schema files synced by realm dep upgrade ([4f37788](https://github.com/SteerSpec/.github/commit/4f37788ebff573d214e75223213171a8f3829cb6))
* **deps-bump:** commit _schema files synced by realm dep upgrade ([b4cc02f](https://github.com/SteerSpec/.github/commit/b4cc02fc75990e3560cc15a25f3ee810a15d88c0))


### Bug Fixes

* **deps-bump:** commit schema bytes from the core release, not the artifact ([50bdd85](https://github.com/SteerSpec/.github/commit/50bdd85900ad28835c3fcdb47de73b3ad8f10176))

## [1.1.1](https://github.com/SteerSpec/.github/compare/v1.1.0...v1.1.1) (2026-11-01)


### Workflows

* move the caller header to v1.10.0 ([578c149](https://github.com/SteerSpec/.github/commit/578c149e88038c74aaddc8bbecb5779d9e3de255))
* sync auto-approve caller to the v1.10.0 template ([4ca033d](https://github.com/SteerSpec/.github/commit/4ca033db93ade7fc2309154611162b5950b50d90))
* sync auto-approve caller to the v1.10.0 template ([be0b8a8](https://github.com/SteerSpec/.github/commit/be0b8a83df7c68dbb6702e6e301e82687b7c44f7))

## [1.1.0](https://github.com/SteerSpec/.github/compare/v1.0.0...v1.1.0) (2026-11-01)


### Features

* **strspc-lint:** add a refs-exclude input ([26b006a](https://github.com/SteerSpec/.github/commit/26b006a1035dba279c52f65dcf18f6174a9aaa05))
* **strspc-lint:** add a refs-exclude input ([d2af2d6](https://github.com/SteerSpec/.github/commit/d2af2d6718e460d8db1614d16a84941f905c7bd0))


### Workflows

* **release:** move v1 through release-please ([b5baaa7](https://github.com/SteerSpec/.github/commit/b5baaa72dff84b42467826070e489ae7f374c65e))
* **release:** move v1 through release-please ([016fd3c](https://github.com/SteerSpec/.github/commit/016fd3cc949a34f14b68f388f7a015774cdfc5f0))
* **strspc-lint:** add an optional refs step ([340f773](https://github.com/SteerSpec/.github/commit/340f773c611e6aafe5df46429c83b9c8c2a15a5a))
* **strspc-lint:** add an optional refs step ([595232b](https://github.com/SteerSpec/.github/commit/595232b1c5bf07108384b6229322558d73313f00))
* **strspc-lint:** pass a token to the refs step ([1796a73](https://github.com/SteerSpec/.github/commit/1796a73474df5d783a403a22614493badcf1b570))


### Documentation

* address review — tap trust step, drop disconnected graph node, drop stale spec version ([746c681](https://github.com/SteerSpec/.github/commit/746c681192fef949edb7f3aa94075b5f0a782d02))
* restyle org profile and repo README ([8d20755](https://github.com/SteerSpec/.github/commit/8d2075595f08cf48e8646bccd625fb1e0eef2851))
* restyle org profile and repo README ([b8ddad0](https://github.com/SteerSpec/.github/commit/b8ddad01747568edfe9fef5afb72d8737f68fe3b))
