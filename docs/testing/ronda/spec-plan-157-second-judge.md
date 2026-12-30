# Independent second-judge sample (#157)

The fixed-seed sample draws 30 findings uniformly without replacement from the 423 unmatched findings of the valid #143 arm C rerun. It does not reconstruct the unavailable original per-finding labels. The source inventory and its provenance are in [population provenance](spec-plan-157-population-provenance.md).

The sample seed is `ronda-157-second-judge-2026-12-29-v1`: rank identities by SHA-256 of the seed, a NUL byte, and `headSha:run:findingIndex`; take the first 30. The complete identities and findings are in [the sample JSON](spec-plan-157-judge-sample.json).

The second judge was `qwen3.6-plus-2026-04-02`, distinct from arm C’s generating model. The model identity of the original #143 human/agent adjudicator is not recorded, so independence from that adjudicator cannot be established. It received the complete referenced document at each historical head; for plan batches it also received only the first 110,000 characters of the approved spec, explicitly marked truncated. It was instructed to mark insufficient evidence plausible and to treat PR-description-log complaints as artifacts of the replay’s intentionally absent description. The six raw responses and usage records are `spec-plan-157-judge-{1..6}-{response,usage}.json`.

| Category | Second judge: sample of 30 | Original #143 aggregate: 423 |
| --- | ---: | ---: |
| Real | 19/30 (63.3%) | 206/423 (48.7%) |
| Plausible | 9/30 (30.0%) | 125/423 (29.6%) |
| Clearly false | 2/30 (6.7%) | 92/423 (21.7%) |

The judge sometimes asserted facts outside the supplied evidence: for example, S16 claims a checklist requirement although the checklist was not included in its judge prompt. Treat its explanations and labels as unverified, and do not infer that a finding is correct merely from a `real` label.

These are distributions from a small sample and two different adjudications, not a matched agreement rate. Several samples repeat or closely relate to findings on the same head, so they are not independent defect-level observations. Context and category definitions may also differ. Neither the sample percentages nor the differences establish the precision of future reviews.

## All 30 classifications

| ID | Head | Run / finding index | Judge | Finding |
| --- | --- | --- | --- | --- |
| S01 | `90a694ea` | 2 / 3 | clearly_false | Define an objective category-membership test for AC15(d) |
| S02 | `a244cabd` | 3 / 14 | real | Broaden credential scan to all feature evidence |
| S03 | `e991d21c` | 2 / 5 | real | Add post-publication terminal failure coverage |
| S04 | `194f66e5` | 1 / 17 | plausible | Reassess parser-risk addendum for classifyFindings |
| S05 | `194f66e5` | 2 / 21 | real | Replace vague documentation update conditions |
| S06 | `194f66e5` | 2 / 7 | real | Split terminal-failure AC1 assertion into result-established cases |
| S07 | `a244cabd` | 1 / 2 | real | Align degraded-record emission boundary with the spec |
| S08 | `e991d21c` | 2 / 8 | real | Specify initial category matchTerms or deterministic derivation |
| S09 | `8a637efc` | 1 / 0 | clearly_false | Add missing Document Quality Gate log and Matrix coherence preflight |
| S10 | `40b89f74` | 1 / 24 | plausible | Clarify AC9 precision requirements when multiple precision fixtures exist |
| S11 | `e991d21c` | 2 / 13 | real | Complete evidence-tier matrix revision behavior |
| S12 | `a244cabd` | 3 / 7 | real | Resolve claim that default --runs output is identical |
| S13 | `90a694ea` | 1 / 3 | plausible | Define behavior for supersession before review execution |
| S14 | `194f66e5` | 3 / 7 | real | Correct code sample's terminal-failure outcome |
| S15 | `e991d21c` | 3 / 12 | real | Include AC8 metadata in benchmark output shape |
| S16 | `a244cabd` | 2 / 0 | real | Add missing plan-authoring-rigor outcome record |
| S17 | `8c28ba8c` | 2 / 20 | real | Define non-sensitive counts |
| S18 | `8a637efc` | 3 / 13 | plausible | Define run pairing keys for cost comparisons |
| S19 | `8c28ba8c` | 2 / 13 | plausible | Remove ambiguity about sweep-off-only reviews in counted evidence |
| S20 | `194f66e5` | 2 / 15 | real | Verify or flag current-code line-number claims |
| S21 | `194f66e5` | 2 / 8 | real | Move evidence-artifact credential scan after the artifacts exist |
| S22 | `8c28ba8c` | 2 / 5 | plausible | Specify enablement key and recognized on/off values |
| S23 | `194f66e5` | 2 / 19 | plausible | Clarify degraded-record logging for superseded passes |
| S24 | `90a694ea` | 3 / 20 | plausible | Clarify only two tests are gating wording |
| S25 | `8c28ba8c` | 3 / 14 | real | Define unexpected findings for precision fixtures |
| S26 | `8c28ba8c` | 2 / 8 | plausible | Clarify duplicate outcomes outside sweep claim |
| S27 | `a691d010` | 2 / 18 | real | Reconcile plural harder credential variants with AC13 |
| S28 | `40b89f74` | 2 / 2 | real | Define terminal miss recording for a recorded sweep-off control |
| S29 | `194f66e5` | 3 / 19 | real | Correct step reference for fixture snapshot |
| S30 | `8c28ba8c` | 1 / 20 | real | Clarify the two gating tests for default enablement |

## Ten cases for LH to review

Selection is independent of judge verdicts: seed `ronda-157-lh-check-2026-12-29-v1`; take the minimum hash per head, then the two smallest remaining hashes. The [selection record](spec-plan-157-lh-sample.json) fixes the IDs. Each case remains **pending LH**; judge labels and explanations below are not human confirmations.

### S02 — Broaden credential scan to all feature evidence

- Source: [a244cabd / docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md](https://github.com/lhpaul/ronda/blob/a244cabd81e27645ba87311893267e365c0927f1/docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md); run 3, finding 14 (zero-based).
- Finding: Testing scenario 7 scans seeds and committed evidence/fixture files under the benchmark tree. AC14 applies to quality evidence produced by this feature, which also includes docs/testing/ronda/sweep-effect-evidence.md and docs/testing/ronda/sweep-real-pr-evidence.md. Expand the scan scope or state why those evidence files are excluded.
- Second judge: **real** — Testing Strategy scenario 7 restricts the credential scan to files 'under the benchmark tree', while AC14 applies to all quality evidence produced by the feature, excluding the new markdown evidence files in docs/testing/ronda/ from the automated scan.
- LH decision: pending.

### S03 — Add post-publication terminal failure coverage

- Source: [e991d21c / docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md](https://github.com/lhpaul/ronda/blob/e991d21c556228526c84876ac0dac773f98aabe8/docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md); run 2, finding 5 (zero-based).
- Finding: Testing Strategy scenario 5 and the smoke Assertions Checklist describe terminal failure after review execution as not_determined on logs only. That omits the AC1 post-publication failure case, which records ordinary outcomes. Add or fix unit and smoke expectations for post-publication failures.
- Second judge: **real** — Testing Strategy scenario 5 asserts terminal failure after review execution records 'not_determined on logs only', directly contradicting Spec AC1 which mandates recording ordinary produced-findings/produced-none outcomes for post-publication failures.
- LH decision: pending.

### S05 — Replace vague documentation update conditions

- Source: [194f66e5 / docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md](https://github.com/lhpaul/ronda/blob/194f66e5f3d469bc897e78ce4058c4883fa93ca0/docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md); run 2, finding 21 (zero-based).
- Finding: Documentation Updates uses conditional wording such as if that file's conventions require it, only if those docs enumerate every review mode, and unless the developer adds a benchmark:sweep script. State the exact decision or the concrete verification step that will decide each documentation target.
- Second judge: **real** — Documentation Updates section uses conditional phrasing ('if that file's conventions require it', 'only if') without concrete decision criteria.
- LH decision: pending.

### S09 — Add missing Document Quality Gate log and Matrix coherence preflight

- Source: [8a637efc / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/8a637efc47e64344f3f0fb6616cc2eab328da712/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 1, finding 0 (zero-based).
- Finding: The PR description is absent, so there is no current Document Quality Gate log. The checklist requires this log for spec PRs. Because the spec contains stateful constructs such as evidence-tier transitions and a decision-gate consistency matrix, the log should also include a Matrix coherence preflight row with the six-check audit summary or a reasoned Not applicable. Add the log to the PR description.
- Second judge: **clearly_false** — Depends on a PR-description gate log when the replay deliberately provided no PR description.
- LH decision: pending.

### S13 — Define behavior for supersession before review execution

- Source: [90a694ea / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/90a694eabddd7a1d3a45d741c85e45d0c19df7b6/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 1, finding 3 (zero-based).
- Finding: AC1 treats a pass superseded before publication as a completed pass whose record is on the logs, while AC2 says supersede behavior is unchanged. The spec does not say what happens if supersession ends the pass before review execution. Since AC1 says pre-review skips emit no sweep metadata, clarify whether a superseded-before-execution pass emits no sweep metadata or some other record.
- Second judge: **plausible** — AC1 classifies superseded passes as completion cases that reach review execution, but does not explicitly state the behavior if supersession terminates the pass before review execution begins, leaving an unaddressed edge case despite general pre-review skip rules.
- LH decision: pending.

### S17 — Define non-sensitive counts

- Source: [8c28ba8c / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/8c28ba8c8f42b22cb569f6d4a6d25002886be8e0/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 2, finding 20 (zero-based).
- Finding: Operational Visibility says logs record non-sensitive counts but does not say which counts are included or what makes them non-sensitive. Define the allowed log contents or reference the existing logging rule.
- Second judge: **real** — Operational Visibility > Logs mentions recording 'non-sensitive counts' but provides no definition, enumeration, or reference to an existing logging rule.
- LH decision: pending.

### S22 — Specify enablement key and recognized on/off values

- Source: [8c28ba8c / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/8c28ba8c8f42b22cb569f6d4a6d25002886be8e0/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 2, finding 5 (zero-based).
- Finding: AC18 defers the concrete configuration key name and exact recognized on/off values to planning. That leaves the operator enablement contract untestable as written because an implementer or tester cannot know what configuration surface or vocabulary is valid. Either state the key and allowed values, or reference an existing documented switch precisely enough to test.
- Second judge: **plausible** — AC18 explicitly defers the key name and exact values to planning ('the concrete key name is a planning decision'), making the testability complaint a matter of process preference rather than a definitive spec defect.
- LH decision: pending.

### S23 — Clarify degraded-record logging for superseded passes

- Source: [194f66e5 / docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md](https://github.com/lhpaul/ronda/blob/194f66e5f3d469bc897e78ce4058c4883fa93ca0/docs/specs/developments/20260925143028_105-category-forced-review-sweep/2_105-category-forced-review-sweep_implementation-plan.md); run 2, finding 19 (zero-based).
- Finding: run-review-pass steps 1-2 hold degraded records and describe their emission on the success path, while step 5 says superseded-before-publication passes log their per-category record. It does not explicitly say that superseded passes with an unrecognized-enablement or invalid-list degraded record log that degraded record. AC1 assigns the record to the logs for completion without a review check run, so make the degraded superseded case explicit.
- Second judge: **plausible** — Step 5 mentions logging the per-category record for superseded passes but omits explicit handling of degraded records held from steps 1-2.
- LH decision: pending.

### S27 — Reconcile plural harder credential variants with AC13

- Source: [a691d010 / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/a691d010a5bbefe2e77b1750f634d26b95c152f6/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 2, finding 18 (zero-based).
- Finding: Use Case 5 says the operator adds harder credential-pattern variants, while AC13 requires at least one harder case. Align the requirement and acceptance criterion.
- Second judge: **real** — Use Case 5 step 2 and postconditions specify adding 'harder credential-pattern variants' (plural), directly conflicting with AC13's requirement for 'at least one credential-pattern case' (singular), creating a verifiable textual inconsistency in the requirement scope.
- LH decision: pending.

### S28 — Define terminal miss recording for a recorded sweep-off control

- Source: [40b89f74 / docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md](https://github.com/lhpaul/ronda/blob/40b89f74c8fd1c723d2ef121e88af7bb7a3bb03f/docs/specs/developments/20260925143028_105-category-forced-review-sweep/1_105-category-forced-review-sweep_specs.md); run 2, finding 2 (zero-based).
- Finding: AC15(b) and the Terminal miss record section require only sweep_enabled_miss and external_review_miss when all compared reviewers report no findings but human adjudication records a defect. A recorded sweep-off control is also a compared reviewer, but its miss has no terminal record. Add a control miss code or define how the control miss is terminally recorded so comparative recall and cost can be computed.
- Second judge: **real** — The Terminal miss record section promises an entry for each compared reviewer's miss but only defines codes for sweep_enabled_miss and external_review_miss, omitting a code for the sweep-off control which the Business Rules explicitly list as a compared reviewer.
- LH decision: pending.

## Cost and limits

Six second-judge requests cost USD 0.191047 at published international on-demand token rates. With the earlier comparison, all 16 authorized experiment requests total USD 0.773123; the largest single request was USD 0.181138. Reasoning tokens are included in completion tokens. The actual invoice can differ due to cache discounts or taxes. The 16-pass ceiling has been reached; no further paid requests are authorized by this experiment.
