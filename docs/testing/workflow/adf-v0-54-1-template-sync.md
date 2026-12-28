# Template v0.54.1 sync evidence

Sync validation and dispositions are recorded below.

- Incoming template: v0.54.1, `9fa93537c4ccf815edf69513a8fb5f6d36832c7e`.
- Previous template: v0.52.0, `92d58fa31597e7abd34d4a99a1eae2ebcffcdf94`.
- Role: `single_repo`. The 37 listed paths were named declines in the automatic apply and manually merged; their ledger provenance was not advanced.
- Automatic apply: 76 additions, 120 direct updates, 29 clean merges, 41 local retained and 534 unchanged.
- For every shell path, checked that functions introduced locally relative to v0.52.0 and locally introduced durability, Ronda, completion, exception and reviewer-loop identifiers remain in the result. This identifier check supplements, and does not replace, behavior tests.

| Path | Effective upstream v0.52.0 base blob | Local verification |
| --- | --- | --- |
| `.agents/skills/run-item/agents/openai.yaml` | `9d1635649dbdced6435940a875b2fa1339c1ffe3` | Three-way merge; local content verification described below. |
| `.agents/skills/run-items/agents/openai.yaml` | `e35d672bf44ab8f5ef17e87d166d3eb913102416` | Three-way merge; local content verification described below. |
| `.codex/skills/workflow-item-orchestrator/agents/openai.yaml` | `fe629a91c4a34d287968be4b532ad38988c16286` | Three-way merge; local content verification described below. |
| `REVIEW.md` | `95006b968f8e61cf6d929e13e5fa5ec22e4156f1` | Three-way merge; local content verification described below. |
| `docs/best-practices/3-testing.md` | `38fa8ee2136dc843b35581078e9fcfddac37d0c3` | Three-way merge; local content verification described below. |
| `docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md` | `9a13a588e6a5f4aae87621e8bab66311c4621b25` | Three-way merge; local content verification described below. |
| `docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md` | `6987d2695cf9c392923af5b110e68c656782b7d2` | Three-way merge; local content verification described below. |
| `scripts/development-workflow/apply-readiness-labels.sh` | `99045bea8304e40bc744a8c6651eae7f3659658b` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/changelog-fragments.sh` | `4d56dd5da9c733a5376898c5c36f87b4d8619322` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/claude-code-action-reviewer.sh` | `8a337ce4bd3577d4ad9e6c053d318c0c225bff2a` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/coderabbit-cli-reviewer.sh` | `ad3c36f5581d36b974a7b7623bec51490f62a38d` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/item-completion-self-check.sh` | `08b5be0080bf032300ea3c4e951a66a02defd45b` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/local-ai-reviewer.sh` | `894549bedb523154535f245c2f999dec539ac888` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/local-codex-review-command.sh` | `4faffd44deecfbb09e6cd9719e186db8b0f47a39` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/local-http-review-command.sh` | `9336907f25b5972a20f9f516f5e5556491f1de7b` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/post-merge-cleanup.sh` | `3836cb474c73652159bb17e174e568049c98f9aa` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/post-merge-qa-scope.sh` | `81673698fb59d6f171eda4b92a833d9b32e9c0d7` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/pr-ci-loop.sh` | `5da7b869ee309733014f6eb12f610c19992789a4` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/pr-ownership-guard.sh` | `f827f2c8ed0a06db34439add3166e7881565b758` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/pr-review-loop.sh` | `dc2aadbb603ef79b0e3876a17cec292e4a565d8a` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/prepare-release-post-merge-cleanup.sh` | `3b55a55a34088a63f800bcdaccff6a1d25f27cc4` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/run-epic-audit-trail.sh` | `fdac5a2fc651ddd293fadf629921fd2f2e0f296d` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/scope-residual-gate.sh` | `084046d395eedfedd33293cd24514acc161325d2` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/security-advisory-classifier.sh` | `f1cdf9776f408fc0424994e9833c0e0898d4592d` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/select-test-suites.sh` | `6ebfc7b7bb68d2995a1dd469338dacd115920bce` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/spec-dispatch-context.sh` | `df6ec653d65c40362d47ca0eff34ad55b4800d64` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/lib/readiness-label-fixture.sh` | `7110619e979b90a6ac1ed530c4559c9f92e53f61` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/test-local-ai-reviewer.sh` | `27a36a1fe39957f81e1c0e0659672bb3aaa3569b` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/test-pr-review-loop-failure-paths-4.sh` | `97a6b36f6131a2d00f7e213b20801cf8ea77f1dd` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/test-pr-review-loop-staged-gates.sh` | `c586f451c2a115fa01627da188b329098b88c0aa` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/test-reviewer-waiver.sh` | `absent (empty base)` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/tests/test_runner_diagnostic_emitters.py` | `6e21cfe1d1001938838f209cf741582c2f6a424b` | Three-way merge; local content verification described below. |
| `scripts/development-workflow/validate-closing-keyword-scope.sh` | `378cda476e12759091cb94c43c3a3e9d695a98d6` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/workflow-batch-plan.sh` | `ab541cadb53f6d5935db774e568b040f8ab20c74` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/workflow-branch-push-guard.sh` | `605a96e6ae1cdca0e03b7d14d8f14504f67f44fe` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/workflow-lib.sh` | `ddc1b1832f19d36d79fe8a227324d5a2535f7b11` | Three-way merge; local introduced function and selected gate identifiers retained. |
| `scripts/development-workflow/workflow-next-action.sh` | `097ce1c7ad65534d05bf55dc740fa7681f80018f` | Three-way merge; local introduced function and selected gate identifiers retained. |

## Reviewer-loop combination

The local emission helper still delays the initial local finding until confirmation and captures durability state. It now computes the upstream #2293 prefix before emitting name and result. Numeric platforms retain `PLATFORM_<n>` and the second pass uses `LOCAL_SECOND_PASS_PLATFORM_*`. The local second-pass test expectations were renamed, with checks that no `PLATFORM_3_*` block appears.

## Provisional validation

- `test-pr-review-loop-staged-gates.sh`: 647 passed.
- `test-pr-review-loop-human-override.sh`: 77 passed, including #2293.
- `test-reviewer-waiver.sh`: 365 passed in the final harness run.
- `test-ronda-readiness-threads.sh`: passed.
- `test-apply-readiness-labels.sh`: 483 passed.
- `test-no-pipe-fed-quiet-grep.sh`: 8 passed after converting local durability lint to here-strings.
- `test-sync-template-mode-scopes.sh`: 43 passed; Python sync merge suite passed.

## Self-check stderr evidence

Ronda's `gh` fixture builds an enriched GraphQL payload inside command substitution. Its `fetch_failed` branch wrote `graphql unavailable` and exited inside that substitution, but the outer mock continued and returned empty stdout with success. The shared Ronda thread helper already propagates stderr from a genuinely failed `gh` call and keeps the gate fail-closed.

The fixture now propagates the command-substitution status. The assertion checks both the `unavailable_required` row and the stderr text with Ronda's `complete GraphQL thread evidence` evidence column. No readiness-blocking semantics changed. The stable self-check suite passed 237/237, the Ronda thread helper suite passed, and ShellCheck reported no warnings on the touched scripts.

The four readiness-label matrix parts passed 503, 476, 499 and 483 checks respectively (1,961 total). `select-test-suites.sh` selected all 187 workflow harnesses; all 187 harnesses passed across resumed runs after the documented fixture and integration adaptations.

The restarted `test-local-ai-reviewer.sh` suite passed all 613 tests.

## Approved special-handling workflows

On 2026-12-25, LH approved by name the manual merges of `.github/workflows/closing-keyword-scope.yml`, `.github/workflows/pr-policy.yml`, `.github/workflows/update-tracker-on-merge.yml` and `.github/workflows/workflow-tests.yml`. The tracker workflow retains Ronda's issue-closing condition and graduation closeout while adding `feat/` handling. The harness workflow adopts the 900-second configurable cap and 12 shards, retaining the nightly opt-in and pull request path filter. The four workflows pass actionlint and all workflow YAML files parse.

LH approved omitting `.github/workflows/pr-agent.yml`, because PR-Agent is absent from the shared reviewer configuration. These special-handling decisions are recorded without advancing per-path ledger provenance.

The upstream `test_workflow_concurrency_cancels_only_superseded_pushes` and its exclusive helper were declined with `pr-agent.yml`, as directed by LH on 2026-12-25; the current Ronda workflow has no upstream concurrency configuration. Reconsider this test when adopting that workflow. Other PR-Agent runtime tests remain intact.

The upstream #2242/#2229 large-summary SIGPIPE test was adapted to inspect the Step 8a checklist script extracted by Ronda #65 rather than an inline Protocol 91 block. Ronda already fixed the SIGPIPE issue in #167/#116. All five behavioral cases, the static guard and both planted-violation checks remain.

Upstream #2307/#1449 advisory `--paths-only` classification is combined with Ronda #206: it skips only current-head thread validation because it exits before full state classification. The `--pr` and `--input` modes retain the fail-closed thread gate.

The default-output fixture now carries valid #206 thread evidence; its expected `head_sha` changes from null to the fixture SHA. All other expected fields remain unchanged and outputs with and without `files` are compared.

On 2026-12-28 LH approved upstream zsh support #2249/#1860. The #66 test now verifies resolution from the checkout and another directory, and fail-closed behavior without a resolvable source; Bash checks remain. The suite passed 8/8.

For the non-shell conflict paths, compared Ronda changes against the v0.52.0 upstream base: local added lines remain exact in REVIEW.md, testing guidance and the diagnostic emitter test. The three prompts retain the local current-head Ronda thread requirement while incorporating advisory risk guidance; Protocol 91 retains the thread gate and adds Model Used; Protocol 93 incorporates the upstream waiver text while retaining the local waiver and occupancy requirements.

The changelog test's planted regression fixture was adjusted for Ronda's space after the here-string operator; it passed 35/35. The full 187-harness selection passed across the resumed runs, with failures investigated and rerun as documented; the zsh harness passed 8/8.

## Closing-keyword planted violations

On 2026-12-28, `test-validate-closing-keyword-scope.sh` passed 264/264. Its planted input at `scripts/development-workflow/tests/fixtures/1644-planted-violation-description.md:3` contains `Closes #97`: the validator reports `warn` and identifies issue #97 and its sole owner #101. Replacing that line with `Refs #97` makes the same validator return `silent` with no #97 row. The suite also plants changes to the workflow's fork guard, checkout refs, concurrency key and event gate, verifies each violation is detected, and verifies the restored baseline passes. These are isolated fixture executions; the CI workflow itself ran successfully for PR #214 on head `aecf489` (run 52300755798 was the earlier head's workflow run; use the latest PR check run for the current head).
