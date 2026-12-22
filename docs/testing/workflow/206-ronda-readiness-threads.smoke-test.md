# Smoke Test Runbook: Ronda readiness threads

**Feature**: Ronda dogfood thread readiness
**Spec**: [Approved spec](../../specs/developments/20261218120000_206-ronda-readiness-threads/1_206-ronda-readiness-threads_specs.md)
**Created in**: Plan Ready stage
**Updated in**: In Development stage

## Prerequisites

- [ ] Dependencies installed and focused shell tests available.
- [ ] Use only synthetic fake GitHub responses; no model, live review or thread mutation.

## Test Data

| Item | Value |
| --- | --- |
| PR evidence | Synthetic pages with valid Ronda and configured-bot threads |
| Failures | Missing comments, unread page, malformed response and head drift |

## Smoke Test Steps

### Step 1: Planted blocker and clearing

**Maps to**: AC1, AC2, AC6

Run `bash scripts/development-workflow/tests/test-pr-label-readiness-checklist.sh`, `bash scripts/development-workflow/tests/test-apply-readiness-labels.sh`, `bash scripts/development-workflow/tests/test-item-completion-self-check.sh`, `bash scripts/development-workflow/tests/test-pr-review-loop.sh` and `bash scripts/development-workflow/tests/test-assemble-delegated-thread-evidence.sh` with a current Blocking Ronda thread; repeat resolved and outdated. Also start with a readiness label present and test both a blocker and incomplete evidence. Expected: every refusal identifies the thread and location when available; the checklist and direct label helper remove a stale readiness label, and cleared threads no longer block by this rule.

### Step 2: Refutation and unrelated activity

**Maps to**: AC3, AC4

Run `bash scripts/development-workflow/tests/test-ronda-readiness-threads.sh` for cases with refuted and `✅ Addressed` unresolved findings, absent, malformed or duplicate markers, non-Blocking severity, marker or severity only in replies, and unrelated Actions threads. Also run `bash scripts/development-workflow/tests/test-pr-label-readiness-checklist.sh` with a refuted but unresolved fixture. Expected: refuted and Addressed findings still block through the composed gate, while the unrelated cases do not block under the new rule.

### Step 3: Existing reviewers

**Maps to**: AC5

Run `bash scripts/development-workflow/tests/test-ronda-readiness-threads.sh` and `bash scripts/development-workflow/tests/test-item-completion-self-check.sh`, `bash scripts/development-workflow/tests/test-pr-label-readiness-checklist.sh`, `bash scripts/development-workflow/tests/test-apply-readiness-labels.sh` and `bash scripts/development-workflow/tests/test-pr-review-loop.sh` for configured-bot unresolved, addressed, resolved and outdated regression cases, including `pr-agent` configured with an unrelated Actions thread. Expected: existing treatment is preserved.

### Step 4: Complete evidence and all routes

**Maps to**: AC6, AC8

Run `bash scripts/development-workflow/tests/test-ronda-readiness-threads.sh`, `bash scripts/development-workflow/tests/test-pr-review-loop.sh`, `bash scripts/development-workflow/tests/test-run-epic-risk-classifier.sh`, `bash scripts/development-workflow/tests/test-run-epic-delegated-gate.sh` and `bash scripts/development-workflow/tests/test-assemble-delegated-thread-evidence.sh` for pagination past 100 threads and incomplete page, missing comment, invalid JSON and head-drift cases; exercise loop no-platform, pre-clean and post-clean, assembler-to-gate, classifier `--pr` and input-failure cases. Run `bash scripts/development-workflow/tests/test-run-epic-audit-trail.sh` and `python3 scripts/development-workflow/tests/test_runner_diagnostic_emitters.py` for audit validation, plus the executable assembler-to-gate test and documentation checks for single-item, explicit-list, epic and batch-merge routes. Expected: complete evidence is evaluated, missing evidence fails closed and identifies affected threads when known.

### Step 5: Upstream proposal

**Maps to**: AC7

Run `bash scripts/development-workflow/tests/test-ronda-readiness-upstream-proposal.sh` and read `docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md` after implementation. For future `/sync-template` runs, inspect per-path results and rerun `test-pr-label-readiness-checklist.sh`, `test-apply-readiness-labels.sh`, `test-item-completion-self-check.sh`, `test-pr-review-loop.sh`, `test-ronda-readiness-threads.sh` and `test-assemble-delegated-thread-evidence.sh` as a regression safety net. The sync reads the template commit’s manifest and uses `.ai-dev-workflow.sync-state.json` baselines: local edits are retained when upstream is unchanged, and concurrent edits may require manual conflict resolution. The three new Ronda files are retained while the template has no paths with the same names. Expected: the proposal records this warning and the rule, all readiness regressions pass, and no upstream PR is required.

## Assertions Checklist

- [ ] AC1: Qualifying current unresolved thread blocks.
- [ ] AC2: Resolved and outdated threads clear this rule.
- [ ] AC3: Refutation or Addressed alone does not clear.
- [ ] AC4: Unrelated and nonqualifying threads do not block by this rule.
- [ ] AC5: Existing configured-bot semantics remain intact.
- [ ] AC6: Refusal identifies every dogfood blocker and available location.
- [ ] AC7: The local upstream proposal is documented.
- [ ] AC8: Incomplete evidence fails closed and pagination is complete.

## Seed Data Reference

Fixtures are generated in the focused test harnesses; no real PR content or credentials are needed.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Missing test command | Implementation incomplete | Complete the named focused harnesses first. |

## Known Limitations

The runbook is offline. A human must separately verify the read-only GraphQL query with appropriate read access as described in the plan.
