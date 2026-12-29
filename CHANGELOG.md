# Changelog

## [0.15.0](https://github.com/clicktronix/codex-tuner/compare/v0.14.0...v0.15.0) (2026-12-29)


### Features

* **delivery:** check merges without a spec and set up heavy commands ([#44](https://github.com/clicktronix/codex-tuner/issues/44)) ([1cc7ca5](https://github.com/clicktronix/codex-tuner/commit/1cc7ca5505faf57befb0b418b8589734099cbd2d))

## [0.14.0](https://github.com/clicktronix/codex-tuner/compare/v0.13.0...v0.14.0) (2026-12-28)


### Features

* **delivery:** recheck target merges and final fixes with Claude ([#42](https://github.com/clicktronix/codex-tuner/issues/42)) ([016a0a7](https://github.com/clicktronix/codex-tuner/commit/016a0a7c83db97e7cefb125f3a96a51a1bd6dee6))

## [0.13.0](https://github.com/clicktronix/codex-tuner/compare/v0.12.0...v0.13.0) (2026-12-28)


### Features

* **spec:** plan defects, refactors and rollout from evidence ([#40](https://github.com/clicktronix/codex-tuner/issues/40)) ([5fa329e](https://github.com/clicktronix/codex-tuner/commit/5fa329ebb2731ccbfbbb2c152be15493b530eee2))

## [0.12.0](https://github.com/clicktronix/codex-tuner/compare/v0.11.0...v0.12.0) (2026-12-28)


### Features

* **delivery:** add a standalone skill for PR and MR delivery ([#37](https://github.com/clicktronix/codex-tuner/issues/37)) ([0b53a75](https://github.com/clicktronix/codex-tuner/commit/0b53a753ad2756e8b297daf4741e3a26b4b3647f))
* **verify:** check candidate evidence and trace recurring defects ([#39](https://github.com/clicktronix/codex-tuner/issues/39)) ([08083da](https://github.com/clicktronix/codex-tuner/commit/08083da2e3fab10a7c14a96491184e36c667dd01))


### Bug Fixes

* **delivery:** recheck candidates while waiting for merge readiness ([#36](https://github.com/clicktronix/codex-tuner/issues/36)) ([5cabe9f](https://github.com/clicktronix/codex-tuner/commit/5cabe9f8ee24a2b6531b5cb1a16255347d266b76))

## [0.11.0](https://github.com/clicktronix/codex-tuner/compare/v0.10.0...v0.11.0) (2026-12-24)


### Features

* **run:** check the delivery contract before review and the real target before the merge ([#34](https://github.com/clicktronix/codex-tuner/issues/34)) ([6706a29](https://github.com/clicktronix/codex-tuner/commit/6706a29d126fe6f299288e4ed136bddb3dd48af8))

## [0.10.0](https://github.com/clicktronix/codex-tuner/compare/v0.9.0...v0.10.0) (2026-12-16)


### ⚠ BREAKING CHANGES

* Use $codex-tuner:verify instead of $codex-tuner:verify-feature. The setup and run skills now include the guidance from agent-rules and task-flow.

### Features

* align the five Codex skills with cc-tuner ([#32](https://github.com/clicktronix/codex-tuner/issues/32)) ([b0cf4f2](https://github.com/clicktronix/codex-tuner/commit/b0cf4f20b92287f6dd4147985f38cd17f3b25ad8))

## [0.9.0](https://github.com/clicktronix/codex-tuner/compare/v0.8.2...v0.9.0) (2026-11-22)


### Features

* align agent workflows and enforce delivery boundaries ([#29](https://github.com/clicktronix/codex-tuner/issues/29)) ([e646a2b](https://github.com/clicktronix/codex-tuner/commit/e646a2bd158c8c863d2a9f048a92c0fbcab3a576))


### Bug Fixes

* drop the compatibility paragraph for companion 0.7.x ([#31](https://github.com/clicktronix/codex-tuner/issues/31)) ([5e9fbbf](https://github.com/clicktronix/codex-tuner/commit/5e9fbbf9360fcdeba1fd2c552d74b57938774d45))

## [0.8.2](https://github.com/clicktronix/codex-tuner/compare/v0.8.1...v0.8.2) (2026-11-08)


### Bug Fixes

* publish heavy slot owners atomically ([#28](https://github.com/clicktronix/codex-tuner/issues/28)) ([0301196](https://github.com/clicktronix/codex-tuner/commit/0301196c62c6cf31b98d977101a5f9543c18e922))


### Documentation

* require acceptance evidence and resource readiness ([#26](https://github.com/clicktronix/codex-tuner/issues/26)) ([fa2cedf](https://github.com/clicktronix/codex-tuner/commit/fa2cedf6ffc49485939475418beae2c469ca016b))

## [0.8.1](https://github.com/clicktronix/codex-tuner/compare/v0.8.0...v0.8.1) (2026-10-24)


### Documentation

* trim duplicated and over-long agent prose ([#23](https://github.com/clicktronix/codex-tuner/pull/23))

## [0.8.0](https://github.com/clicktronix/codex-tuner/compare/v0.7.0...v0.8.0) (2026-10-22)


### Features

* **run:** write the PR body with the pr skill ([#21](https://github.com/clicktronix/codex-tuner/issues/21)) ([b9db20e](https://github.com/clicktronix/codex-tuner/commit/b9db20e35aca6e55f2f1469b05e3bf24458f02d2))

## [0.7.0](https://github.com/clicktronix/codex-tuner/compare/v0.6.0...v0.7.0) (2026-10-22)


### Features

* own task resources and share heavy-check slots ([#19](https://github.com/clicktronix/codex-tuner/issues/19)) ([d6bfed7](https://github.com/clicktronix/codex-tuner/commit/d6bfed75e81ae7018f3f453cf4310b404d002aa8))

## [0.6.0](https://github.com/clicktronix/codex-tuner/compare/v0.5.0...v0.6.0) (2026-09-10)


### Features

* add agent-rules and repository setup ([#15](https://github.com/clicktronix/codex-tuner/issues/15)) ([1ca70f6](https://github.com/clicktronix/codex-tuner/commit/1ca70f6f5c050e650c038b165b97799b3ba51281))
* align run, task-flow, spec and merge.sh with the cc-tuner contract ([97fe301](https://github.com/clicktronix/codex-tuner/commit/97fe30122a5f44ea3a6c6b8c12bcf3e2ac94b61b))
* run setup as nodes with an instruction-cleanup boundary and a report ([5047dd8](https://github.com/clicktronix/codex-tuner/commit/5047dd8e9bb3c75ec8ca6babb431d36e1a62ce38))


### Bug Fixes

* close delivery contract gaps ([#13](https://github.com/clicktronix/codex-tuner/issues/13)) ([4d20548](https://github.com/clicktronix/codex-tuner/commit/4d20548ddf7b72e0689a8b70b8c7e51e962eb6d4))
* let the target advance under a reviewed candidate; publish verdicts after the PR exists ([d1f04b0](https://github.com/clicktronix/codex-tuner/commit/d1f04b0fa8972b4389bff3b3a9f08bb20122dd2f))

## [0.5.0](https://github.com/clicktronix/codex-tuner/compare/v0.4.0...v0.5.0) (2026-08-31)


### ⚠ BREAKING CHANGES

* remove the custom run-state, journal, workflow-contract, and scenario runtime in favor of Codex Goal mode and native plan state.

### Features

* use native goal delivery ([#11](https://github.com/clicktronix/codex-tuner/issues/11)) ([b59bc33](https://github.com/clicktronix/codex-tuner/commit/b59bc33794cd23e157757e10434dda61521b5eff))

## [0.4.0](https://github.com/clicktronix/codex-tuner/compare/v0.3.0...v0.4.0) (2026-08-11)


### Features

* harden the Codex lifecycle contract ([#9](https://github.com/clicktronix/codex-tuner/issues/9)) ([9102a4b](https://github.com/clicktronix/codex-tuner/commit/9102a4bc92a008d761095fff049825370a563fc4))

## [0.3.0](https://github.com/clicktronix/codex-tuner/compare/v0.2.0...v0.3.0) (2026-08-02)


### ⚠ BREAKING CHANGES

* align development flow with cc-tuner

### Features

* align development flow with cc-tuner ([d594bbf](https://github.com/clicktronix/codex-tuner/commit/d594bbf2c55e0abb766a900e2b302e7138f7ff97))
* integrate Matt Pocock skills into the Codex flow ([e4afc2e](https://github.com/clicktronix/codex-tuner/commit/e4afc2e283a656fb1cca0a5b49a032d806f93974))

## Changelog
