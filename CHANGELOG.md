# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.0] - 2026-12-04

### Added

- **Refuted findings are not re-posted** (#174): a `/ronda refuted` reply from
  an owner, member or collaborator on a resolved Ronda thread suppresses the
  same claim on the same path while the cited code is unchanged. Inline comments
  carry a hidden marker for this, and the summary counts suppressed findings.
  Merely resolved threads suppress nothing; prompt and default model unchanged.
- **Head-bound human exceptions in readiness** (#193, #197): a human with write
  access can accept named failing checks (`readiness-check-exception:v1`) or
  waive a codex-github reviewer that never ran (`reviewer-waiver:v1`) for one
  head. A push, a bot author or an unreadable read voids the exception.
- **Quality evidence tooling**: miss-verdict provenance separating human review
  from owner-accepted drafts (#139); exclusion evidence and `--plant-fixture`
  in the non-publishing control pass (#142); the spec/plan miss experiment
  replay, `npm run quality:spec-plan-experiment` (#143); and the
  repository-context recall and cost campaign (#132).
- **Review model studies** (#183, #191): Qwen and DeepSeek candidates measured
  on the #143 spec/plan miss corpus. Both recommend keeping
  `qwen-plus-2025-12-01` as the default; no default model or prompt changed.

### Changed

- **Repository-context compiles stop at their budget** (#131): the compiler runs
  in a per-pass worker that is terminated when the time budget, pass deadline
  or webhook watchdog runs out, so a slow compile no longer freezes the server.
- **Dogfood passes run v0.3.0 with the sweep and repository context on**
  (#135), pinned to the `qwen-plus-2025-12-01` snapshot.
- **Sensitive-value benchmark seed** credits a secret reaching a log, and
  benchmark records keep the redacted body of unmatched findings (#124).
- **Workflow framework synced from template v0.45.0 to v0.52.0** (#160, #169,
  #172, #181, #194), preserving Ronda's review policy, credential and evidence
  guards and local safeguards.
- **Cheaper Cursor subagent models** (#171).

### Fixed

- **Repository context skips built-ins, globals and external imports** (#153):
  a pass with nothing in the repository to resolve now reports
  `nothing_to_resolve` instead of "Repository context unavailable", and the
  check run reports a `Non-repository references skipped` count.
- **A refuted "credential in error message" finding is no longer re-posted on
  every push** (#158).
- **The "Review failed" check run names an invalid `RONDA_EXCLUDE_PATH_GLOBS`
  setting** without echoing its value (#141).
- **Miss capture records the head Codex actually reviewed**
  (`original_commit_id`) (#140).
- **PR-Agent no longer reviews committed campaign and benchmark JSON** (#122).
- **The adoption guide documents what fork pull requests receive** on each
  trigger (#127).
- **Workflow gates**: no SIGPIPE false negatives on large outputs (#116, #168);
  the expensive-reviewer gate no longer deadlocks on the completion guard or
  `policy` check (#149, #151); a slower PR policy run no longer overwrites a
  newer guard `success` (#196); only the implementing PR closes an item and sets
  it to Merged (#125); the readiness thread gate names the reviewer bots it
  counts (#201).

## [0.3.0] - 2026-10-01

### Added

- **Category-forced review sweep** (#105): a review pass can sweep a recorded,
  evidence-justified category list (`sweep-categories-v1`). Off by default;
  enable with `RONDA_SWEEP_MODE` / the `sweep_mode` workflow input. Per-category
  records appear on the check-run output and logs, the summary states the
  activation and list version, and a bad enablement value never fails a pass.
  The benchmark gains four real-theme seeds and a harder credential-pattern
  case. Sweep-off/on recall, variance, precision and cost evidence, recorded on
  the pinned snapshot `qwen-plus-2025-12-01`, ships with it.
- **Read-only repository context with symbol-level resolution** (#106): a pass
  may read the definitions its changed lines depend on at the reviewed head,
  within operator budgets. Off by default; never used for a fork-originated head.
- **Ronda reviews this repository's own pull requests** (#103, #109):
  `ronda-review-dogfood.yml` runs on every non-draft PR targeting `develop`, and
  a collaborator's `/ronda review` comment starts a pass on the current head.
  Requires the `RONDA_MODEL_API_KEY` secret. Concurrency is per job and per PR,
  so a manual pass waits behind an automatic one instead of publishing a second
  check run. The adoption doc's caller snippet gets the same fix and warns not
  to name the caller job `Ronda review`.
- **Quality and cost baseline** (#101): reproducible baseline over merged PRs
  #93-#100 (`quality:report` rollup, per-PR Actions cost and convergence, ranked
  defect categories).
- **External-review miss evidence** (#136): 170 captured miss records from PRs
  #107, #115, #117, #118 and #119 with a quality report split by PR kind. It is
  the v0.2.0 baseline (no sweep, no repository context) from Ronda's own
  repository, with owner-accepted batch verdicts rather than per-record
  adjudication; 29 findings refused by the reviewed-head check are counted.

### Fixed

- **PR-Agent fails loudly without a model credential** (#104): the workflow now
  fails at a `Require model credential` step when `DEEPSEEK_API_KEY` is empty
  instead of reporting `success` with nothing published.
- **Generated and recorded-evidence files excluded from review** (#134): a
  path-exclusion step runs before prompt construction: fixed defaults
  (lockfiles, generated/minified output, patchless/binary files) plus
  configured globs (`RONDA_EXCLUDE_PATH_GLOBS` / `excludePathGlobs` /
  `exclude_path_globs`). Excluded files are named in the summary, and an
  all-excluded PR still publishes a summary saying so. The repository-context
  resolver refuses excluded same-PR dependencies too.

## [0.2.0] - 2026-09-23

### Added

- **Local webhook service** (#25): GitHub App webhook entrypoint for running Ronda review passes on operator-owned hardware, with safe recovery of stranded in-progress jobs (#58).
- **Review quality tooling** (#24, #31, #35, #56): Precision fixtures, same-head comparison collection/summary, and an operator report that rolls up comparison and miss evidence into outcome buckets.
- **Capture external-review misses** (#53): Durable, privacy-bounded eval records for adjudicated external findings, with fail-closed sensitive-content scanning and fresh resolvability at report time.
- **Durability and idempotency review mode** (#54): Implementation-stage review mode with deterministic path activation, operator overrides, dual-surface visibility, and seeded regression fixtures.
- **Authoritative docs in review passes** (#55): Bounded constitution, architecture, adoption, and review-contract excerpts attached to governed changes with binding vs advisory labels.
- **Local reviewer timeout diagnostics** (#57): Classify local infrastructure failures separately from missing clean evidence; require explicit justification for forced Codex GitHub runs.
- **Isolating planted violations** (#63): Align REVIEW.md, Protocol 03, and Step 7a reviewers on per-assertion isolating plants.

### Changed

- **Default ready-phase reviewer** (#49): Local draft review followed by Codex GitHub (replacing Bugbot as the default).
- **Surface local reviewer findings** (#64): Redacted blocking finding locations and messages in the reviewer-loop summary and durable history.
- **Step 8a readiness checklist** (#65): Protocol 91 Checks 0–4 run via `pr-label-readiness-checklist.sh` with fixture tests.

### Fixed

- **Review-quality corpus and summary** (#29, #33, #37, #41, #43, #45, #47): Expand the same-head comparison corpus (including downstream samples) and keep unclear Ronda-clean / other-findings cases visible as false-clean candidates.
- **Reviewer-loop guard refresh** (#39): Refresh the PR-scoped completion guard status after a reviewer-loop summary is persisted.
- **`/run-epic` audit trail false booleans** (#60): Render recorded `false` policy values literally instead of blank.
- **Retrospective metrics ownership** (#62): Archive template-inherited retro rows so Ronda trend analysis starts from this repo's history.
- **Workflow repo root under zsh** (#66): Fail closed when `BASH_SOURCE` is unavailable instead of resolving to filesystem root.
- **Local reviewer loop** (#69): Escalate contradictory or unconfirmed local `needs_fixes` responses instead of creating false blockers.

## [0.1.0] - 2026-09-10

### Added

- **Ronda v0 GitHub review** (#2): ship a reusable GitHub Actions workflow that
  posts one comment-only pull-request review and one `Ronda review` check run per
  head SHA, using a configurable OpenAI-compatible model vendor.
- **Review recall benchmark** (#15): add seeded defect fixtures and a
  `benchmark:recall` command for measuring review recall, misses, false
  positives, model identity, reviewed target, and run timestamp.
- **Project bootstrap**: establish the Ronda constitution, domain docs,
  GitHub Project #11 tracking, and ADF workflow configuration for this
  repository.

### Fixed

- **Reusable workflow startup** (#9): derive review timeouts in a setup job so
  the workflow parses correctly and keeps the outer Actions timeout behind
  Ronda's in-process pass deadline.
- **GitHub-phase timeout handling** (#11): classify aborted GitHub API calls as
  `timed_out` failures and publish a failure check run when the triggering event
  already supplied a head SHA.
- **Adoption and smoke-test accuracy** (#13): document caller-side token
  permissions, private reusable-workflow access, and the local PAT limitation
  for GitHub check-run creation.
- **Reviewer-loop lock scope** (#6): key workflow reviewer-loop locks by
  repository and pull request so same-numbered PRs in different repositories do
  not block each other.
- **PR policy readiness checks** (#16): ignore stale PR policy check runs when
  deciding current-head readiness, while preserving the reviewer-loop guard that
  blocks readiness until review evidence exists.

[Unreleased]: https://github.com/lhpaul/ronda/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/lhpaul/ronda/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/lhpaul/ronda/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/lhpaul/ronda/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/lhpaul/ronda/releases/tag/v0.1.0
