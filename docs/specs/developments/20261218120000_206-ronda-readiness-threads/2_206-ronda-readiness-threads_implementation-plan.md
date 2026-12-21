# Ronda dogfood threads in readiness — Implementation Plan

**Spec**: [Approved spec](1_206-ronda-readiness-threads_specs.md)
**Smoke test runbook**: [Offline readiness smoke](../../../testing/workflow/206-ronda-readiness-threads.smoke-test.md)

## Summary

**Approach**: Add a repository-local, read-only thread-evidence helper used at each readiness boundary. It will fetch and validate the complete thread connection and classify Ronda dogfood findings separately from existing reviewer-bot classification; consumers retain their own existing handling of other feedback. Exercise the composed paths with fake GitHub responses and update the workflow documentation; propose the equivalent configuration upstream without modifying the upstream repository.

**Estimated complexity**: M. The gate has several callers, pagination and failure cases, and must preserve existing bot behavior.

**Dependencies**: The merged #206 spec and the existing #174 marker format. GitHub GraphQL is a runtime dependency. No database, UI, deployment, Action, workflow-file, model or prompt change is planned.

## Verification Log

Source and operational evidence was checked at base revision `6d00aec490347ad6a5c004d64ec29fce4552fdf4`. The delegated-gate consumer search was refreshed at plan revision `33c8a7e87bae7d5709ec00616ab14ac413e064b4`.

| Check | Reproducible command | Result and implication |
| --- | --- | --- |
| Base | `git rev-parse HEAD` | `6d00aec490347ad6a5c004d64ec29fce4552fdf4`; spec PR #211 is merged. |
| Marker contract | `rg -n 'MARKER_PATTERN|MARKER_VERSION|HASH_HEX_LENGTH|parseFindingMarker' src/review/refutation-marker.ts` | Existing v1 format uses one match, lowercase hex, and 64-character claim and code fields; use it as the source for valid marker fixtures. The spec additionally excludes malformed or duplicate marker material. |
| Producer label | `rg -n 'severityLabel|renderFindingMarker' src/core/run-review-pass.ts` | The producer renders the severity at the start of the finding and emits the marker; matching is limited to the first line and valid marker. |
| Readiness callers | `rg -l 'reviewThreads|unresolvedBlockingThreads|check_unresolved_threads|unresolved.*thread' scripts/development-workflow --glob '!**/tests/**' --glob '!*.md'` | Nine paths: `apply-readiness-labels.sh`, `run-epic-audit-trail.sh`, `run-epic-delegated-gate.sh`, `pr-label-readiness-checklist.sh`, `run-epic-risk-classifier.sh`, `pr-review-loop.sh`, `codex-github-evidence-lib.sh`, `codex-github-reviewer.sh`, and `item-completion-self-check.sh`; their dispositions follow below. The checklist currently reads one page and defaults an empty count to zero. |
| Tests | `rg --files scripts/development-workflow/tests | rg 'readiness|self-check|pr-review-loop'` | Existing checklist, label-helper, completion-check and loop harnesses exist; extend the relevant ones and add focused helper tests. |
| Full guidance search | `rg -l 'reviewThreads|unresolvedBlockingThreads|check_unresolved_threads|unresolved.*thread' docs/workflow/development-workflow --glob '*.md'` | Protocols 03, 90–93 and 95; guardrails documents; and Codex, Claude, Ronda, Haystack, Greptile and CodeRabbit integration guides contain matching terms. Dispositions are listed below. |
| Guidance mirrors | `rg -n 'reviewThreads|unresolved.*thread' docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md docs/workflow/development-workflow/protocols/92-pr-readiness-signal-protocol.md docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md` | Readiness and independent verification describe thread gates; update applicable statements without changing unrelated reviewer-loop semantics. |
| Delegated gate consumers | `rg -l --hidden -g '!.git' -g '!node_modules/**' -g '!docs/specs/**' -g '!scripts/development-workflow/tests/**' 'run-epic-delegated-gate\.sh' .` | Includes Protocols 91, 94 and 95, `/run-items` command and skill copies, `/run-epic` command and skill copies, orchestrator guidance, guardrails and supporting scripts; the dispositions below identify their roles. Historical testing results and synchronization metadata are evidence, not live call sites. |
| Resolver variants | `rg -n 'bot_login_for_platform|configured_thread_bot_logins_json' scripts/development-workflow/{workflow-lib.sh,item-completion-self-check.sh,pr-review-loop.sh}` | Existing library maps `pr-agent` to Actions; completion check and loop deliberately do not. Preserve both semantics with distinct function names. |
| Open PR scope | `gh pr list --repo lhpaul/ronda --state open --json number,title,headRefName,files --limit 100` | At plan start, no open PR returned a changed path under `scripts/development-workflow/`; recheck before implementation if this assumption changes. |

## Cross-Cutting Operational Assumption Check

| Assumption surface | Recorded value | Authoritative source | Verified at | Bounded cross-check scope | Result |
| --- | --- | --- | --- | --- | --- |
| Artifact owner and base | Single repository `lhpaul/ronda`, base `develop` | Invocation and `.ai-dev-workflow.yaml` | 2026-12-21, `6d00aec` | Current item #206 and open PRs with workflow-script changes | Verified |
| Review identity | Ronda dogfood Actions bot; marker and first-line severity are required | Approved #206 spec and producer/marker sources | 2026-12-21, `6d00aec` | Current item #206 and same-surface open PRs | Verified |

The fixed Ronda marker and first-line severity are repository-owned producer contracts, not an inferred distribution of third-party prose. GitHub response shape is validated as structured data; unknown or incomplete evidence fails closed. No external prose is parsed as a fixed output set.

## Layer-by-Layer Changes

### Shared thread evidence

- [ ] Add `scripts/development-workflow/ronda-readiness-threads.sh`, called with `--repo owner/name --pr number --configured-logins-json JSON --match-mode MODE`. On complete evidence exit 0 and emit one JSON object containing integer `ronda_blocking`, integer `configured_bot`, integer `distinct_blocking` (unique IDs in the union of both classifications), `threads` (one entry per classification per blocking thread, with `classification` equal to `ronda` or `configured_bot`, stable `id`, and `path` and `line` when present; emit both classifications when they overlap), `opening_comment_ids` (all retrieved opening comment database IDs for the existing REST cross-check), and `head_sha`; on unavailable or incomplete evidence exit 2 with a diagnostic on stderr and no success JSON. A positive count is a valid result and each caller maps it to its own blocking outcome. `MODE` is one of `fixed_plain` (checklist: existing fixed GraphQL logins and stripped Codex login), `suffix_equivalent` (label helper: the supplied bot login and its existing suffixed/plain alternatives) or `configured_exact` (completion check: the existing expanded configured login list, including both suffix variants where the caller already supplies them; loop: an empty list because its existing configured counts remain authoritative). The caller supplies the same list it uses today. Unknown modes and invalid arguments exit 2; callers treat every nonzero exit as failure. Include the thread ID in error diagnostics when known. The label helper may pass an empty login list because it consumes only `ronda_blocking`. Do not add a new dependency on model credentials or run product code. Fetch every GraphQL `reviewThreads` page with page information and the opening comment's body, author login, author type, thread identity, resolution and outdated state. Validate GraphQL errors, objects, required booleans, page cursors, opening comments and response types; absent, malformed, incomplete, repeated-cursor or capped evidence returns an error, never zero. Bind evidence to a stable live PR head before and after collection; head drift is an error requiring re-evaluation. A complete empty connection is valid.
- [ ] Apply the new Ronda rule to the **opening** comment only: GitHub Actions bot account (including GitHub's suffix-free GraphQL login), first-line `**Blocking** — <title>`, exactly one valid Ronda marker, unresolved and not outdated. Count case-insensitive marker-shaped prefixes matching `<!--` followed by optional whitespace then `ronda:finding`; exactly one such opening must also be the single well-formed, case-sensitive v1 marker. Reject an additional malformed opening even if one valid marker exists. Text in body or replies cannot establish severity. `/ronda refuted` and `✅ Addressed` do not clear this classification. Resolved or outdated threads do not block after complete evidence is established. Report a stable thread identifier and location sufficient for the operator to act.
- [ ] Keep configured reviewer classification equivalent to the existing caller: unresolved current configured-bot threads remain blockers except for its existing `✅ Addressed` treatment. Do not grant the Ronda exception to unrelated Actions activity. Shared read failures now block readiness for every caller, as explicitly approved. Return separate Ronda and existing-bot counts so overlapping categories cannot be silently double-counted or suppress a blocker.

### Readiness callers and mirrors

- [ ] `pr-label-readiness-checklist.sh`: replace the single-page, empty-to-zero pre-Check-4 path with both helper counts. Evaluate dogfood even when Step 7 has no configured thread-posting platform; preserve the meaning of the existing skip for other reviewers. Print identified dogfood blockers, block Check 4 for a positive count, and report errors without applying readiness. AC1–AC6, AC8.
- [ ] `apply-readiness-labels.sh`: use the helper’s Ronda count at the direct `ready-for-human-review` entry point before any readiness-label write, independent of configured reviewer platforms. Keep `ready-for-regression` and existing reviewer scans intact; those scans retain their own bot classification and maximum-of-thread-and-in-window-scan rule. A failure or positive dogfood blocker refuses application; tests must invoke the composed helper rather than only a classifier. AC1–AC6, AC8.
- [ ] `item-completion-self-check.sh`: whenever `--require-review-threads true` is selected, use the helper for dogfood, configured-bot thread counts and all opening comment IDs even when all configured platforms are classified as no-thread platforms or the existing no-login shortcut would otherwise apply; report blockers as discrepancies and unreadable or incomplete evidence as `unavailable_required`. Retain configured-bot REST-only checks and do not mark a blocked PR verified. AC1–AC6, AC8.
- [ ] `pr-review-loop.sh`: call the helper before aggregate clean and in the post-clean thread recheck; a Ronda blocker yields the existing `needs_fixes`/unresolved-thread result, and incomplete evidence yields the existing escalation. On the early no-platform path, call the helper before returning `skipped/not_configured`: return that skip only with complete evidence and no Ronda blocker; return `needs_fixes` for a blocker or escalate for incomplete evidence. Apply the same check before aggregate clean and post-clean recheck, even when configured platforms do not post threads. Keep configured reviewer filtering and all unrelated verdicts unchanged. Confirm all discovered call sites by a fresh search before readiness and record any excluded path with rationale.
- [ ] Update the protocol and operator explanations listed below, including local ownership and the upstream proposal. No cross-cutting checklist category is introduced; existing guidance mirrors the changed readiness decision. AC6–AC7.

Every refusal path (checklist, direct label helper, completion check, reviewer loop, and delegated gate) reports each Ronda blocker by stable thread ID and available location; assert those details in the composed tests.

### Other thread consumers

The readiness label is applied only by the guarded path above, and merge readiness must use current evidence rather than a stale zero:

| Search result | Disposition and composed behavior |
| --- | --- |
| `run-epic-delegated-gate.sh` | It requires the readiness label and currently defaults a missing `unresolvedBlockingThreads` to zero. Require `.pr.unresolvedBlockingThreads` (nonnegative integer), `.pr.threadEvidenceComplete` (boolean `true`), and `.pr.threadEvidenceHeadSha` (40-character current head matching the existing resolved PR head (`.pr.headSha // .pr.head_sha // .pr.headRefOid`); retain all three aliases) in its `--input` contract; missing, invalid or stale evidence blocks rather than defaults. Add `scripts/development-workflow/assemble-delegated-thread-evidence.sh --repo owner/name --pr number --input gate-input.json --output gate-input-with-threads.json`: it preserves the input object, runs the shared helper, verifies its head against the PR head, and writes those three `.pr` fields and `.pr.blockingThreads` (the shared helper’s classified thread entries) before the delegated-gate call. Require `.pr.blockingThreads` to be an array whose unique ID count equals `unresolvedBlockingThreads`, whose classifications are only `ronda` or `configured_bot`, and whose Ronda entries carry an ID and location when available; the gate identifies each Ronda entry by ID and location in its blocking result. The count is the size of the union of blocking thread identifiers across both classifications, not their sum; a failure exits 2 without producing usable output. Preserve deterministic offline `--input` evaluation and test the real assembler-to-gate path with fake GitHub responses. |
| `run-epic-risk-classifier.sh` | It consumes unresolved counts as risk evidence, not a readiness label. Keep `--input` mode offline and require the resolved count `.reviewer.unresolved_blocking_threads // .unresolved_blocking_threads` (nonnegative integer), `.reviewer.thread_evidence_complete` (boolean `true`), and `.reviewer.thread_evidence_head_sha` (40-character head matching the existing resolved top-level head `.head_sha // .headRefOid`) there as well; retain both head aliases and the existing `.unresolved_blocking_threads` count alias when the nested count is absent, but always require the two new nested evidence fields; this changes the former missing-count default, so update its documented JSON example and existing input fixtures. Have `--pr` mode call the shared helper and use its `distinct_blocking` value; a missing, stale or failed result blocks classification rather than defaulting to zero. Test both the `--pr` composition and supplied-input failure cases. |
| `run-epic-audit-trail.sh` | It renders supplied audit evidence; no independent thread query or readiness decision. The delegated caller supplies the validated `distinct_blocking` as `unresolved_thread_count`; missing evidence must block before audit assembly rather than render `unknown`. Test the rendered audit. |
| `codex-github-evidence-lib.sh` and `codex-github-reviewer.sh` | Their thread reads correlate Codex-specific review evidence, not Ronda readiness. Retain their existing bot-specific behavior; test that the new shared gate is separately required before the readiness label. |
| `pr-review-loop.sh`, `pr-label-readiness-checklist.sh`, `apply-readiness-labels.sh`, `item-completion-self-check.sh` | Integrate as specified above; each caller's configured-bot login list and matching mode stay unchanged. |
| Shared-helper callers | The checklist consumes both counts. The label helper adds only `ronda_blocking` to its existing reviewer scans. The completion check consumes both counts and `opening_comment_ids` before its existing REST-only scan. The reviewer loop uses its existing configured counts plus the new Ronda count. Add the completion check’s configured-platform and login-variant resolver to existing `scripts/development-workflow/workflow-lib.sh` under new names such as `completion_thread_bot_login_for_platform` and `completion_configured_thread_bot_logins_json`; preserve its existing mapping, including no login for `pr-agent`. Do not replace the existing `bot_login_for_platform`, whose different mapping is used by label application. The completion check, assembler and classifier use the new shared resolver and pass `configured_exact`. Add a regression with `pr-agent` configured proving unrelated Actions threads do not become configured-bot blockers. Inability to resolve configuration is an error. |
| Protocols 90 and 91 | Replace independent completion/readiness thread assertions with the shared helper contract, including pagination and fail-closed behavior; retain separate existing reviewer checks. |
| Protocols 94 and 95; `/run-items` and `/run-epic` command/skill copies in `.agents`, `.claude`, `.cursor` | Update each gate caller to invoke the evidence assembler and pass the resulting complete current-head gate input; test single, explicit-list, epic and batch-merge routes. Update orchestrator guidance and guardrails mirrors that prescribe assembling this input. |
| Additional named gate references | Update `.agents/skills/run-items/agents/openai.yaml` and `.claude/agents/orchestrator.md`, `.cursor/agents/orchestrator.md` if they direct gate assembly; inspect `AGENTS.md`, `REVIEW.md`, `docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md` and `docs/workflow/development-workflow/guardrails-enforcement.md`, retaining references that do not construct merge input (Protocol 93 uses a different subcommand). `apply-readiness-labels.sh` and `run-epic-risk-classifier.sh` mentions are comments; `security-advisory-classifier.sh` lists a protected path; the gate script defines itself. Historical `docs/testing/**` records and `.ai-dev-workflow.sync-state.json` are not live call sites. Record each disposition. |
| Protocols 92 and 93; guardrails documents | Update readiness and delegated-evidence instructions to use the shared result and require complete current-head evidence. Existing stop conditions and merge authority remain unchanged. |
| Protocol 03 and integration guides (Codex, Claude, Ronda, Haystack, Greptile, CodeRabbit) | Retain platform-specific review semantics. Adjust only a statement that asserts general readiness without the shared gate; record each inspected match and rationale in residual evidence. |

## Decision matrix and precedence

| Input | Result | Caller action |
| --- | --- | --- |
| Fetch error, malformed page, missing opening comment, unread page or changed head | Indeterminate | Fail closed, identify the failure and escalate when it persists. |
| Complete evidence and qualifying unresolved, current dogfood thread | Blocking | Refuse readiness and identify the thread. |
| Complete evidence and resolved/outdated thread, nonqualifying author, absent/invalid marker or non-blocking label | Not blocked by the new rule | Continue evaluating existing gates. |
| Complete evidence and no threads | No thread blocker | Continue evaluating existing gates. |

Incomplete evidence takes precedence over all thread states. Existing configured-bot blockers and all other readiness gates remain independent and additive. `/ronda refuted` and `✅ Addressed` alone do not change the Ronda row. Mirror surfaces: the checklist, direct label helper, completion verification, loop readiness assertions, delegated merge evidence, and Protocols 90–95 and the `/run-items` and `/run-epic` command and skill mirrors as applicable. No new status label is introduced.

## Testing Strategy

Use offline shell/integration tests with fake `gh` responses, plus a focused parser test. The case groups below are indicative, not a binding count; equivalent cases may be substituted if each stated behavior is demonstrated. Seed deterministic JSON responses under the relevant test fixtures or generate them in the harness, without copying live PR text or secrets.

### Parser-risk: concrete inputs and unit-test mapping

Add a focused helper test in `scripts/development-workflow/tests/test-ronda-readiness-threads.sh`. Map each class to an assertion: exact valid v1 marker and first-line Blocking; lowercase/incorrect severity and Blocking in body/title/reply; absent marker; wrong version, invalid hex and wrong hash lengths; multiple valid markers, valid plus malformed marker, and malformed marker alone; unrelated bot and human lookalike; null author; CRLF and Unicode title; missing opening comment; resolved, outdated and refuted-but-unresolved threads. Generate valid fixtures with `renderFindingMarker` and compare shell and TypeScript parsers on fixtures where both definitions agree. Explicitly assert the intended divergence for a valid marker plus an uppercase-hex marker that does not match the TypeScript pattern: TypeScript accepts its valid match, while the stricter readiness rule rejects it. Verify exactly the allowed first-line producer form and treat all other marker material as nonqualifying; the deleted-author case is nonqualifying when the opening comment and required evidence are otherwise complete. There are no new suppression directives: refutation replies do not change this gate.

### Composed gates and proof

- Extend `test-pr-label-readiness-checklist.sh`, `test-apply-readiness-labels.sh`, and `test-item-completion-self-check.sh` to assert a planted current Blocking Ronda thread prevents readiness, then pass the same inputs after resolution or outdated state. Use the actual entry points, not copied conditions. Test no configured platform and direct-label application as well as the normal checklist. This is the required planted-violation proof: record the concrete test and source line, failing with the blocker and passing when removed.
- Extend `test-pr-review-loop.sh` for no-platform, pre-clean and post-clean paths; extend `test-run-epic-delegated-gate.sh` and `test-run-epic-risk-classifier.sh` for gate and classifier composition, and add `test-assemble-delegated-thread-evidence.sh` for assembler-to-gate behavior. Use fake `gh` responses. Test the executable assembler-to-gate composition at script level; verify each single-item, explicit-list, epic and batch-merge documentation route with assertions that its prescribed gate call invokes the assembler and passes its output.
- Update shared fake responses in `scripts/development-workflow/tests/lib/readiness-label-fixture.sh` and `scripts/development-workflow/tests/test-protocol-91-readiness-checklist.sh` to provide full valid paginated thread, author and opening-comment shapes rather than stubbing the helper. Run readiness-label and consumer-readiness matrix parts 1–4, partition coverage, `test-readiness-check-exception.sh`, `test-reviewer-waiver.sh`, `test-consumer-tree-test-gating.sh`, and `test-protocol-91-readiness-checklist.sh` against those fakes.
- Test two or more GraphQL pages, an empty first page, cursor repetition, missing cursor, GraphQL errors, invalid JSON, missing comment, head drift and an inaccessible later page. Incomplete evidence must refuse readiness rather than produce zero. Assert existing configured-bot `✅ Addressed`, outdated and unresolved behavior remains unchanged.
- Exercise each discovered caller with shared evidence and check its externally visible refusal, error and success result; verify that an unrelated Actions thread never blocks under the new rule. Add regression coverage for REST-only configured-bot comments where that path already exists.
- Run `python3 scripts/lint/lint-graphql-query-literals.py scripts` and record the result. A human operator must execute the new read-only GraphQL query once against a real repository with appropriately scoped read access, record only non-sensitive result/command evidence, and without invoking Ronda or a model. Under this item’s restrictions the agent must not use a write-capable `GITHUB_TOKEN` or model credentials for a live run; if only those credentials are available, leave this proof to LH.
- Run the focused shell tests, `npm ci`, `npm run typecheck`, `npm run lint`, `npm test`, the repository markdown checks and the offline smoke runbook. Do not use real Ronda model calls or mutate review threads to test.

**Concurrent-event-source classification**: Not applicable. This work does not add listeners, concurrent queues or shared mutable runtime state. The helper uses read-only evidence and rejects head drift.

## Seed Data

| Entity | Scenario | Location |
| --- | --- | --- |
| Review-thread responses | Qualifying, nonqualifying, resolved, outdated, incomplete and paginated synthetic pages | Focused helper and existing shell-test fixtures |

## Documentation Updates

- `docs/workflow/development-workflow/protocols/90-batch-orchestrate-work-protocol.md` — independent batch readiness verification.
- `docs/workflow/development-workflow/protocols/94-batch-merge-protocol.md` and the `/run-items` and `/run-epic` command and skill mirrors — assemble fresh gate evidence on every delegated route.
- `docs/workflow/development-workflow/protocols/95-run-epic-protocol.md` — assemble and require fresh delegated-gate thread evidence.
- `docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md` — checklist, independent verification and evidence-failure behavior.
- `docs/workflow/development-workflow/protocols/92-pr-readiness-signal-protocol.md` — dogfood gate and operator handling.
- `docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md` — clarify only readiness assertions that rely on thread checks.
- Record the concrete ADF upstream proposal in `docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md`; no upstream PR is in scope.
- `REVIEW.md`, `AGENTS.md`, project architecture and best-practices need no new general policy; recheck during implementation if the implementation changes their stated contracts.

## Risks & Mitigations

| Risk | Mitigation |
| --- | --- |
| False readiness on incomplete pages or a changed head | Validate every page and head, fail closed, test failures at each composed entry point. |
| Unrelated Actions comments or non-blocking findings block | Require bot identity, exact first-line severity and valid marker; test negative cases. |
| Existing reviewer treatment changes | Preserve caller-specific configured-bot classification; regression-test existing Addressed and outdated behavior. |
| Divergence from upstream ADF | Keep change local and record an upstream proposal with the same observable contract. |

## Implementation Order

1. Build and test the read-only thread evidence/classification helper and parser cases; record the source revision and test results (AC1–AC5, AC8).
2. In one coordinated change integrate the helper into the checklist, direct label application, completion verification and reviewer loop; implement the delegated evidence assembler, gate and risk-classifier contracts, and audit feed. Update every single-item, explicit-list, epic and batch-merge caller, including Protocols 90–95 and the command, skill, orchestrator and guardrail mirrors. Record a residual call-site search (AC1–AC6, AC8).
3. Update both shared GraphQL fakes to the complete response shape and run their matrix, exception, waiver, consumer-tree and Protocol 91 suites listed above. Run planted-violation proof through the composed readiness path in both directions and all offline regression tests (AC1–AC6, AC8).
4. Update the applicable workflow documentation and the upstream proposal (AC6–AC7).
5. Add `changelog.d/206.changed.ronda-readiness-threads.md` with a Keep a Changelog `Changed` entry using the repository's bold-title format, then run the full requested verification and offline smoke runbook.
