# Smoke Test Runbook: Category-Forced Review Sweep

> **Historical 2026-12-07 campaign update:** The new records and results are in [sweep-effect-evidence.md](sweep-effect-evidence.md#campaign-of-7-december-2026-historical-121-124). All 40 requests reported the requested dated model, but no provider attestation of an immutable hosted artifact was found. The 30 runs were individually invoked and assembled, which does not satisfy this runbook’s run-position pairing procedure. AC8 and AC9 remained unchecked at that time. The figures below describe the 29 September campaign.

> **2026-12-09 campaign:** [Paired evidence](sweep-effect-evidence.md#paired-campaign-of-9-december-2026-121) meets AC8/AC9 on the maintainer-accepted inference described there; this runbook is **SIGNED OFF** on that stated basis. The provider has not explicitly guaranteed immutability.

> **Historical spend:** USD 0.161628 is a non-conservative estimate because actual input usage was not captured. It does not establish compliance with the spending limits; LH will verify actual spend using Alibaba usage. This does not change the paired-comparison sign-off.

**Feature**: Category-forced review sweep, scoped on real-PR evidence
**Spec**: [`../../specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md`](../../specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md)
**Implementation plan**: [`../../specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md`](../../specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md)
**Created in**: Plan Ready stage

> No design assets. Ronda has no user interface, issue #105 has no design asset
> section, and the development folder has no `assets/` directory.

---

## Prerequisites

Before running this smoke test:

- [ ] The implementation branch for issue #105 is checked out.
- [ ] `npm ci` has been run at the repository root.
- [ ] `npm run typecheck`, `npm run lint`, and `npm test` pass locally.
- [ ] For the real-model campaign (Steps 8–10): a model credential is available
      through `RONDA_MODEL_API_KEY` or the local operator config file, and the
      model version is recorded immutably with the results.
- [ ] No model credential or raw sensitive value is committed; new fixture
      seeds use non-functional credential-shaped data only.

---

## Test Data

| Item | Value |
| --- | --- |
| Recorded sweep category list | `docs/testing/ronda/sweep-categories.json` (`sweep-categories-v1`) |
| Seeded benchmark fixture | `tests/fixtures/recall-benchmark/` (13 original + 5 new seeds) |
| Original-fixture control | `tests/fixtures/recall-benchmark/original-thirteen/` (the pre-extension `manifest.json` + `patches.json`, 13 seeds) |
| Precision fixture | `harmless-session-refactor` (expected clean) |
| Cost baseline for comparison | `docs/testing/ronda/cost-convergence-baseline-2026-09-23.md` |
| Enablement knob | `RONDA_SWEEP_MODE` env var / `sweep_mode` workflow input / `sweepMode` config key |

---

## Smoke Test Steps

### Step 1: Sweep off reproduces non-sweep behavior

**Maps to**: Acceptance Criterion 18

1. Run a review pass (fixture-response mode or a real smoke PR) with
   `RONDA_SWEEP_MODE` unset.
2. Inspect the review body, check-run output, and logs.

**Expected result**: No sweep statement in the summary, no per-category record,
no list read, indistinguishable from the same pass before this feature.

### Step 2: Sweep enabled — record on both surfaces

**Maps to**: Acceptance Criteria 1, 3, 20

1. Run a review pass with `RONDA_SWEEP_MODE=on` against a fixture that produces
   findings.
2. Inspect the review summary, the check-run output, and the logs.

**Expected result**: The review summary states the sweep was active and the
list version `sweep-categories-v1` — and nothing else about categories. The
check-run output and the logs each carry the per-category record: every
category on the list with `produced_findings` or `produced_none`, every
published finding with the categories it was recorded against (or
`uncategorized`), plus the uncategorized finding count. No per-category section
appears in the review body. One review published, one check run, no push/merge.

**Also verify the degraded records reach the same surfaces** (Steps 3 and 4
below): a completing pass whose enablement value was unrecognized, or whose
list failed validation, publishes its ordinary non-sweep review and carries its
degraded record — the unrecognized-enablement statement, or
`sweep-did-not-run` with the reason and no list version — in the **successful
review check run** as well as the logs. Neither appears in the review body.

### Step 3: Enablement vocabulary and precedence

**Maps to**: Acceptance Criterion 18

1. Run passes with `RONDA_SWEEP_MODE` set to `on`, `1`, `TRUE`, `off`, `0`,
   `default`, `  ` (whitespace), and `banana` (unrecognized).
2. For the unrecognized case, inspect the logs and check-run output.

**Expected result**: `on`/`1`/`TRUE` run the sweep; `off`/`0`/`default`,
absent, and whitespace-only run the ordinary review with no record; `banana`
runs the ordinary review and records that the enablement value was
unrecognized — without the raw value appearing anywhere, on the logs **and the
successful review check run**. An unrecognized non-empty value at a
higher-precedence source is not replaced by a recognized lower-precedence
value (spot-check env over config file).

### Step 4: Malformed category list degrades

**Maps to**: Acceptance Criteria 2, 19

There is no operator-facing list path to repoint — production loading is fixed
to the repository artifact, and the plan adds no config key for it. The seam is
the loader's test-only `path` option, so this step is a targeted automated
test rather than a manual repoint:

1. Run the loader/validator suite, which injects each malformed shape through
   `loadSweepList({ path })` against a temporary copy written outside the repo
   (never committed):

   ```bash
   npx tsx --test tests/unit/review/sweep-categories.test.ts
   ```

   Every variant AC19 names must return `{ ok: false, reason }` — unreadable
   file, non-JSON, missing/blank version, no categories, a blank field, a zero
   or non-integer count, missing/empty/non-string `matchTerms`, duplicate
   identifiers.

2. Run the pass-orchestration suite, which drives the AC19 branch end to end
   through the same seam:

   ```bash
   npx tsx --test tests/unit/core/run-review-pass.test.ts
   ```

   Assert on the degrade path: with a malformed list and `sweepMode: "on"`, the
   pass produces the ordinary non-sweep review and check run, emits
   `sweep-did-not-run` with the reason and no list version, and neither throws
   nor skips publication. Also assert the boundary: the same malformed list
   with a failure raised **after** the failed load but **before** the review
   request (drive the authoritative-document fetch to throw) emits no
   `sweep-did-not-run` and no sweep metadata on any surface — the invalid-list
   record is held pending exactly as the unrecognized-enablement record is, and
   released only once the request is issued.

**Expected result**: Both suites pass. Every malformed variant is rejected
without throwing, and the pass-level test shows the sweep degrading to a
complete, publishable non-sweep review with `sweep-did-not-run` logged **and
carried on the successful check-run output** (reason shown, no list version),
while the pre-request failure of the same malformed list carries none of it.

### Step 5: Passes that end before the review request emit no sweep metadata

**Maps to**: Acceptance Criterion 1

1. Trigger an automatic pass on a draft pull request.
2. Trigger an automatic pass on a head whose check run already exists.
3. Run a sweep-enabled pass that fails **after the changed files are read but
   before the review request is issued** — an authoritative-document fetch that
   raises a GitHub error is the natural fixture, since that fetch sits between
   `readChangedFiles` and `deps.model.complete`. A missing model credential or a
   config load error exercises the same rule one stage earlier.

**Expected result**: All three are indistinguishable from the same outcome in a
non-sweep run — no per-category record, no activation statement, no
sweep metadata of any kind, and for case 3 no `sweep-did-not-run` record either.
AC1 draws the boundary at the review request the pass issued, not at the
changed-files read: a pass that dies between the two reached no category, so a
degraded record there would report a sweep consideration the spec says does not
exist. The existing skip and failure paths govern these passes unchanged.

### Step 6: Terminal failure after the review request records not-determined

**Maps to**: Acceptance Criterion 1

1. Run a sweep-enabled pass against a fixture whose model call fails after the
   review request is issued — an invalid credential rejected by the model API is
   the natural fixture, since the request reaches the model before the rejection.
   The boundary is the issued request, not the changed-files read: a failure
   between the two belongs to Step 5 and owes no record at all.
2. Inspect the logs and the check run.

**Expected result**: The failure check run's outcome is a failure (not a
review), so the per-category record is on the logs only, with every category
the pass's request carried recorded as `not_determined`. No category the pass
did not reach appears, and no second review is published.

This step covers the failure that precedes the review becoming public. Where a
failure lands **after** publication (`reviewPublished` guard, or the
post-publication check-run write), the record instead carries the ordinary
`produced_findings`/`produced_none` outcomes — the pass did classify — on the
logs plus whatever per-category surface that write produced. The unit suite
asserts both cases; this step exercises the pre-publication one directly.

### Step 7: New fixture seeds present and matched

**Maps to**: Acceptance Criteria 12, 13, 14

1. Inspect `tests/fixtures/recall-benchmark/manifest.json`.
2. Confirm seeds exist for state reconstruction from API evidence, external
   output parsing, guard fails open, record identity, and at least one harder
   credential-pattern case whose `harderThan` metadata names which of AC13's
   four ways it differs by and the canonical baseline form.
3. Run the benchmark in fixture-response mode with a response covering the new
   seeds.

**Expected result**: Every new seed is classified (found or missed, never
invisible), the clean precision fixture stays clean, and no real credential
value appears in any fixture or output.

### Paired campaign procedure (#121)

Use one `--paired-suite` invocation for all three fixture legs. It alternates off and on at each
run position, writes both arms and any partial failure to one JSON file, and
stops on a failure. Use the same attestation and budget ledger for all three
legs. The ledger must already exist as a JSON object with an empty `calls`
array in a private file under `/tmp`. Each request reserves UTF-8 input bytes
plus 1,024 chat-framing tokens and the output-token cap before dispatch. This
input bound assumes byte-based tokenization and at most 1,024 framing tokens;
the endpoint must satisfy those assumptions. The ledger reconciles provider
input and output usage, and stops if input usage exceeds the bound. Missing usage
or a failed request keeps at least the reservation, which is not necessarily the
actual charge. When valid input and output usage are both available on an
over-cap or reasoning failure, the ledger records them and the greater of their
cost and the reservation. Failed or uncertain entries prevent reuse of the
ledger. Never run two campaign invocations concurrently with the same ledger;
serialization applies within one invocation only. The guard checks that the finish reason is present, not that it is `stop`; the operator must inspect it before accepting results. Invalid responses retain the reservation and record any usable token counts, including reported input above the assumed bound.
The allowance is an operational assumption, not a provider guarantee. Alibaba
documents [chat-template overhead](https://www.alibabacloud.com/help/en/model-studio/text-generation)
and [input/output usage fields](https://www.alibabacloud.com/help/en/model-studio/qwen-api-via-openai-chat-completions),
but does not establish a 1,024-token maximum for this hosted snapshot. A bound
violation is detectable only after a billed call and cannot undo an overrun.
The ledger assumes the international endpoint's first input-price tier for
`qwen-plus-2025-12-01`: USD 0.40 per million input tokens and USD 4 per million
output tokens (the thinking-mode rate), as listed in
[Alibaba's model pricing](https://www.alibabacloud.com/help/en/model-studio/model-pricing).
The operator must confirm the endpoint, tier and current prices before running
the campaign; a different region or higher rate invalidates the budget bound.
The output reservation additionally assumes thinking is disabled and that the
requested output cap bounds all billable output, including any reasoning. If
the provider violates these assumptions or reports output usage above the cap,
the recorded amount can understate the charge; stop and verify provider
usage before any further campaign.
The output cap is 16,000 answer tokens with thinking explicitly disabled;
both settings are recorded in both configurations. `--expected-model` selects the
campaign model and requires every provider-reported identity to match it.
Budgeted requests within each run are serialized, including precision fixtures;
queue time counts against that run’s single pass deadline. A manifest with more
precision fixtures may therefore time out more often, so compare failure and
timing patterns across arms before admitting the evidence. Inspect every request's reported model and finish
reason, including truncation, before determining admissibility. Never resume an
uncertain or partial campaign as if it were complete.

```bash
npx tsx src/cli/recall-benchmark.ts --paired-suite --runs 5 \
  --expected-model qwen-plus-2025-12-01 --version-attestation "<recorded basis>" \
  --budget-ledger /tmp/ronda-121-paired-budget.json \
  --output-file docs/testing/ronda/sweep-paired
```

The output prefix creates extended, original-thirteen and precision files;
each contains both arms. The historical separate-arm invocations do not establish pairing.

### Step 8: Recall and variance campaign

**Maps to**: Acceptance Criterion 8

1. Run the single paired suite above with at least five runs per arm. It runs
   the extended, original-thirteen control and precision legs in sequence,
   alternating off/on at each run position. The same attestation applies to
   all arms and is recorded when each run is written.
2. Record all results from the three suite files in
   `docs/testing/ronda/sweep-effect-evidence.md`; do not hand-assemble arms.

Each suite file is an object with `off` and `on` arrays, one record per
attempted run. A failure record carries the fixture and configuration and the
redacted failure detail. The suite writes the partial file and stops at the
first failure; an unsettled request also stops it. Treat a partial file as
partial evidence and never silently discard attempted runs. Compare the two
arrays by position: each pair must have equal fixture and configuration blocks
apart from `sweepMode`. The original-thirteen leg uses its own manifest and
patch hashes and shares the benchmark ID with the extended fixture.
On the model
identity: read each request's own reported value from the record, never the
configured alias and never a single value carried over from another request —
the alias is mutable, and unbudgeted precision fixtures can run concurrently, so a
shared-client "last response" value can belong to a different fixture. A block
that restates the alias, omits the field, or shows differing reported values
across the run set is the case this check exists to catch: record it as
**unattested**, and report the comparison as inconclusive — the run set then
supports no same-configuration claim, so do not write one. Verify the
version-attestation basis is recorded alongside it: the reported identity is
evidence of what the endpoint returned, not proof it is immutable, so the
comparison is admissible only when the operator has recorded that the endpoint
pins a frozen model artifact and every request's reported value matches it.

**Expected result**: The evidence records per-run recall, lowest and highest
recall, the population-standard-deviation of per-run recall, per-defect
found/missed counts, sample count, immutable model version, reviewed target,
run timestamps, and fixture version **and effective review configuration read
from the runs' own identity blocks** for both configurations; the paired arms
are shown to differ only by `sweepMode`; the model version read from the blocks
is each request's own provider-reported one — never the configured alias and
never a single value carried across requests — with the unavailable,
alias-restating, or run-set-inconsistent case recorded as unattested rather
than backfilled, and the version-attestation basis recorded next to it, so a
run set without one is reported as an inconclusive comparison carrying no
same-configuration claim; the
original-thirteen subset is read from each extended run record's
`originalThirteenSubset` block — the subset inside every extended-fixture run,
reported per run and separately from the standalone original-thirteen control —
and is
shown to have run against its own inputs; the
historical 2026-09-10 baseline is labeled non-comparable with no figure read
against it; the record states no recall target and no variance ceiling are
defined; and the record carries **AC17's regression-gate statement** — that the
seeded benchmark is not a regression gate until the AC12/AC13 seeds exist, that
the operator may declare the extended fixture ready to serve as a gate basis
once they do with the declaration recorded (Use Case 5), and that what a
restored gate rejects is a deferred decision, so the declaration makes no
benchmark result pass or fail. `sweep-effect-evidence.md` is this statement's
single authoritative home; `sweep-real-pr-evidence.md` (Step 12) does not also
carry it.

### Step 9: Precision campaign

**Maps to**: Acceptance Criteria 9, 10

1. The paired suite above runs the precision fixtures with the same sample
   count and effective review configuration as the recall legs. It does not
   use `--precision-response-file`, which would bypass model inference.
2. Read unexpected-finding counts and per-fixture clean status from its
   precision file.

**Expected result**: Sweep-on unexpected findings are attributed to their
category (or categories, or uncategorized) from the per-category record;
sweep-off findings are unattributed; the strict no-tolerance regression test
result is stated with the counts that decided it; the evidence records the
category-list version — read from `sweepListVersion` on each sweep-on run
record, the same version the pass recorded for AC3 — and the effective review
configuration used.

### Step 10: Cost campaign

**Maps to**: Acceptance Criterion 11

1. Read the model-calls-per-pass and elapsed-time-per-pass figures the
   benchmark output recorded for both configurations in Steps 8–9.
2. Place them against the per-PR convergence figures in
   `docs/testing/ronda/cost-convergence-baseline-2026-09-23.md`.

**Expected result**: Both configurations' figures are recorded, the
comparative claim (if made) uses the paired-by-run-position averaged
differences, and the record states no cost ceiling applies.

### Step 11: Recorded category list is operator-readable

**Maps to**: Acceptance Criteria 4, 5, 6, 7

1. Open `docs/testing/ronda/sweep-categories.json`.
2. Read, for each category, its identifier, display label, description,
   failure shape, evidence source, finding-instance count, and the
   `matchTerms` array the deterministic classifier matches against.
3. Read the excluded candidates, the sub-themes below the candidate boundary,
   the version, activation date, and revision history.

**Expected result**: Every field is stated (none inferred from another's
text); the counting-unit statement (finding instances, not distinct defects)
is present; every candidate is either swept or excluded with a rationale;
exactly one current version `sweep-categories-v1` activated 2026-09-27 with
one initial revision-history entry.

### Step 12: Real-PR evidence record is at the honest tier

**Maps to**: Acceptance Criteria 15, 16

1. Open `docs/testing/ronda/sweep-real-pr-evidence.md`.
2. Read the tier label, counted-pull-request total, and the caveats.

**Expected result**: The tier is `fixture_only` with zero counted pull
requests at ship time; the own-repository label and independence caveat are
present; no real-PR effect claim appears. The record's transition rules also
state the **list-revision restart**: a revision restarts the counted
pull-request total at zero while the tier follows its own rule — unchanged at
`fixture_only` and `real_pr_provisional`, demoted to `real_pr_provisional`
from `real_pr_measured` — with the count written against the new list version
and the prior version's count kept as the prior version's evidence rather than
carried forward.

### Last Step: Validate & Shut Down

- Verify every assertion in the checklist below is met.
- Record the campaign results (Steps 8–10) in the committed evidence doc.

---

## Assertions Checklist

Each checkbox maps to an acceptance criterion from the spec.

- [x] AC1: every sweep pass reaching review execution records per-category
      outcomes on the AC1-assigned surfaces; a degraded pass records
      `sweep-did-not-run` or the unrecognized-enablement record on the same
      surfaces (the successful review check run and the logs); skips and
      failures before the review request is issued emit nothing; terminal
      failures after the request record `not_determined` on the logs only; no
      record in the review body.
- [x] AC2: one review per head SHA, no PR mutation, unchanged draft-skip and
      supersede behavior with the sweep enabled.
- [x] AC3: review summary states sweep activation and list version; non-sweep
      passes say neither.
- [x] AC4/AC5/AC6/AC7: recorded list fields, counting unit, complete candidate
      accounting, single current version, revision history.
- [x] AC8: paired recall and variance evidence recorded on the maintainer-accepted snapshot basis; five runs per arm, per-run and per-defect results, subset and fresh control in the evidence.
- [x] AC9: paired precision evidence and category attribution recorded; both arms clean, strict result NOT REGRESSED.
- [x] AC10: no manufactured finding per category; clean pass stays clean.
- [x] AC11: model calls and elapsed time per pass for both configurations,
      compared against the recorded per-PR figures.
- [x] AC12/AC13: fixture seeds for the four real themes and the harder
      credential-pattern case with `harderThan` metadata.
- [x] AC14: no real or usable credential value in any evidence or fixture.
- [x] AC15/AC16: evidence tier labeled honestly at `fixture_only`; no real-PR
      effect claim; own-repository caveat present.
- [x] AC17: documentation states the regression-gate status and the deferred
      gate contract.
- [x] AC18: enablement matrix behaves exactly as the spec's gate table states,
      including the unrecognized-value record without the raw value.
- [x] AC19: malformed or missing list degrades to a non-sweep review without
      failing the pass or suppressing publication.
- [x] AC20: every published finding appears in the per-category record against
      one or more categories or as uncategorized.

---

## Seed Data Reference

The following seed data must be present:

| Entity | Scenario | How to load |
| --- | --- | --- |
| Sweep category list | `sweep-categories-v1`, five categories | Committed at `docs/testing/ronda/sweep-categories.json` |
| Extended benchmark fixture | 13 original + 5 new seeded defects | Committed at `tests/fixtures/recall-benchmark/manifest.json` and `patches.json` |
| Precision fixture | `harmless-session-refactor`, expected clean | Same manifest |
| Malformed list variant | One malformed copy for Step 4 | Injected by the unit suites through the `loadSweepList({ path })` test seam, from a temporary copy outside the repo; never committed |

---

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Sweep never runs with `RONDA_SWEEP_MODE` set | The effective value resolved to a recognized off value, or the value was unrecognized (recorded in the logs) | Check the logs' unrecognized-enablement record; use a recognized on/off value. Note an empty or whitespace-only value at a higher-precedence source is **not** a cause: AC18 defers it to the next non-empty source, so the sweep still runs when that source resolves to `on` |
| `sweep-did-not-run` in logs with a valid-looking list | The list fails AC19 validation (duplicate identifier, blank field, zero count) | Read the logged reason and fix the list file |
| Per-category record on logs but not the check run | The pass's check-run write produced no review-outcome check run (failure or superseded path) | Expected AC1 behavior — not a bug |
| Campaign runs fail mid-way | Model outage or rate limiting | Keep the emitted file: the failed run left a **failure record** at its array position (with its `failure.reason` and redacted message) and the other runs are intact, so the campaign is partial, not lost. Record the partial results with timestamps and the failure reason in the evidence doc; never silently drop attempted runs from the evidence. The paired suite stops at the first failure and retains the partial file; do not hand-combine runs or retry without the required operator authorization. An unsettled request also stops the suite. |

---

## Known Limitations

- Steps 8–10 need a real model credential and are operator-run; their results
  are committed evidence, not CI.
- The provider describes a dated snapshot but does not explicitly guarantee
  immutability or provide an artifact hash. LH accepted the inference from the
  snapshot/dynamic distinction on 2026-12-09; AC8 and AC9 use that disclosed
  basis, with no independent per-request immutable identifier.
- Five runs per arm cannot resolve small effects. Recall counts only findings
  credited by the lexical matcher; differences are not attributed to the sweep.
- The 29 September and 7 December campaigns are historical and retain their own
  pairing and attestation limitations. Their timing and seed-level results do
  not describe the 9 December paired suite.
- The benchmark never applies the durability mode: `durabilityMode` and
  `durabilityModeDefault` are recorded configuration values, and every record
  carries `durabilityModeApplied: false`.
- The 29 September campaign replaced an earlier set (run at `0542d9e`) whose fixture pinned
  the `external-output-parsing-lossy` patch before it was rewritten; in that set
  the seed's defect was not in its patch and the seed was found in 0 of the 20
  runs that contain it. The set before it was superseded likewise for
  `credential-pattern-gap-camel` (0 of 20). Neither earlier set's figures are used.
- The real-PR tier (Step 12) cannot complete at implementation time by
  design — the ten-PR count accumulates over time; the record exists to keep
  the tier honest, not to promote it.

---

## Sign-off

The current sign-off uses the 9 December 2026 paired suite at runner commit
`0eb7b11`, using the earlier character-based ledger without input-usage reconciliation, recorded in [extended](sweep-2026-12-09-paired-extended.json),
[original-thirteen](sweep-2026-12-09-paired-original-thirteen.json), and
[precision](sweep-2026-12-09-paired-precision.json) files. Steps 8–10 in the
results table below refer to that suite. The deterministic checks were rerun
on 10 December at `3a045e1d49ed7e1066c8b025b7430af059393e02`: the full
local suite passed 897/897, including the fixture and evidence credential scans.
The offline Step 7 fixture-response run found 17 of 18 seeds, missed
`invalid-range-parsing`, had zero false positives, and kept the precision
fixture clean with zero false positives. No provider was called.
The subsequent changes affect documentation only; the cited commit is the final code commit, avoiding a self-referential documentation commit.

### Historical 29 September test provenance

Executed 2026-09-29 against the feature, not against the evidence pull request
that carries this runbook. Tested commit: `5d4b413e41cb95be6c9effab18ecd21b108a2be3`
on `feature/105-category-forced-review-sweep` (#118). Steps 1-7 and 11-12 are
deterministic and were re-run at that commit, in a worktree of it; the suite
counts and the fixture-response figures below are that commit's (the full
`npm test` run there: 491 pass / 0 fail). The historical Steps 8-10 needed a real model
credential and were recorded as historical evidence: the six `sweep-*.json`
campaign files beside this runbook, 30 runs (5 per file) on the pinned provider
snapshot `qwen-plus-2025-12-01`, run on 2026-09-29 between 2026-09-29T11:09:27.506Z and
2026-09-29T11:10:50.133Z. Their driver was `5d4b413`, the tested commit itself, so the
executable source, fixtures, and category list the campaign ran are the tested
commit's, and the `fixture` blocks in the records carry the manifest and patch
hashes of that commit's fixtures. These records replace an earlier set (run at
`0542d9e`) recorded against the fixture before the
`external-output-parsing-lossy` patch was rewritten; that set is superseded.

The tested commit lives on the feature branch (#118) and is not on `develop`
until #118 merges, so this evidence names an implementation, fixtures, and tests
that the target branch does not yet hold. That order is deliberate and cannot be
reversed: the six campaign records add about 200 KB of patch text, which would
push #118 past the review patch budget (`maxPatchChars`, 400000) if they rode
with it, so they land first and #118 then merges `develop`. Until #118 merges,
every command in this runbook needs the #118 checkout, and the records' `fixture`
hashes match #118's fixtures, not the ones on `develop`.

The evidence pull request (the follow-up that re-records the campaign against
the reworked `external-output-parsing-lossy` seed) ships documents and data
only, so its own head has nothing for these steps to execute. That historical sign-off attested the tested commit above, not the later
evidence pull request. The current deterministic rerun and its tested commit
are recorded at the start of this sign-off section.

| Step | Result (Pass/Fail/Skip) | Notes |
| --- | --- | --- |
| 1 | Pass | Sweep off reproduces non-sweep behavior; `tests/unit/core/run-review-pass.test.ts` 44 pass / 0 fail. |
| 2 | Pass | Sweep enabled records per-category outcomes on both AC1 surfaces; same suite, 44 / 0. |
| 3 | Pass | Enablement vocabulary and precedence, including the unrecognized value recorded without the raw value; same suite, 44 / 0. |
| 4 | Pass | Malformed list degrades to a non-sweep review without failing the pass; `tests/unit/review/sweep-categories.test.ts` 25 pass / 0 fail, plus the degradation arms of `run-review-pass`. |
| 5 | Pass | Passes ending before the review request emit no sweep metadata; `run-review-pass` 44 / 0. |
| 6 | Pass | Terminal failure after the review request records `not_determined` on the logs only; `run-review-pass` 44 / 0. |
| 7 | Pass | Offline fixture-response run at `3a045e1d49ed7e1066c8b025b7430af059393e02`: 18 seeds, 17 found, `invalid-range-parsing` missed, zero false positives; `harmless-session-refactor` clean with zero false positives. The full suite at the same commit passed 897/897 including fixture and evidence credential-pattern scans. |
| 8 | Pass | The 2026-12-09 paired suite recorded five runs per arm per leg, 40 matching reported identities and no truncations. Configuration and fixture blocks match except for sweepMode; immutable status rests on the disclosed inference accepted by LH. See the current evidence for per-run recall, per-defect counts and population SD. |
| 9 | Pass | Five paired precision runs per arm; all clean, zero unexpected findings, strict result NOT REGRESSED. The same maintainer-accepted model basis applies; category list sweep-categories-v1. |
| 10 | Pass | New paired suite recorded one call per recall pass and two per precision pass in both arms; paired difference zero. Per-run elapsed values and paired means appear in current evidence. No per-PR Ronda pass cost exists in the recorded baseline. |
| 11 | Pass | `sweep-categories.json` carries all seven fields per category, the counting-unit statement (finding instances, not distinct defects), 7 excluded candidates with rationale, 7 below-boundary sub-themes, one current version `sweep-categories-v1` activated 2026-09-27 with one initial revision-history entry. |
| 12 | Pass | Tier `fixture_only`, counted pull requests `0`, list version `sweep-categories-v1`; independence caveat, own-repository label, adjudication and terminal-miss code values, and all transition rules present. `tests/unit/testing/evidence-records.test.ts` 16 pass / 0 fail. AC15's real-PR tier is deferred by construction. |

**Result: SIGNED OFF.** Steps 1–12 pass on the recorded evidence. AC8 and AC9 use the 2026-12-09 paired campaign and LH's explicitly accepted inference that the dated snapshot is frozen; Alibaba does not explicitly guarantee immutability, and no artifact hash or per-request fingerprint is available. The campaign has no truncations and does not establish a causal sweep effect. Historical results above retain their original limitations.
