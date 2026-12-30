# Spec and plan review mode — Spec

## Overview

Ronda reviews specification and implementation-plan pull requests using a
checklist tailored to their review stage and the stronger model selected by the
#157 experiment. The change addresses document-review misses while keeping the
existing implementation-review behavior. Reviewers receive a bounded set of
prioritized findings and can inspect the remainder in the check output.

## Use Cases

### Use Case 1: Review a specification or plan

**Actor**: Pull-request author and Ronda.

**Preconditions**: A pull request enters Ronda's existing specification or plan
review stage and a review pass is admitted under the existing rules.

**Steps**:

1. Ronda reviews the changed material against the applicable specification or
   implementation-plan checklist. A plan review uses the approved spec for the
   same item from `develop` as context when it exists. If it is missing, the
   review continues and the check says so; if it exceeds the approved-spec
   budget, the check fails before a model call.
2. Ronda uses the selected stronger model and verifies the identity reported
   by the model service.
3. After applying existing suppression and refutation rules, Ronda orders
   findings by severity and prepares up to ten for the review, with the
   remaining findings in check output.
4. If the remaining findings do not fit in the check output, Ronda fails the
   check before publishing a review. Otherwise it publishes the review and
   records the remainder; a blocking finding outside the ten fails the check.

**Postconditions**: The author can inspect the selected review findings and
any remaining findings for the same head SHA. The check accurately reports the
pass outcome.

**Considerations**: If the expected model identity is absent or different, the
pass fails rather than presenting a fallback model's output as the selected
model's review. A pass is bounded to 15 minutes; timeout is a failure, not a
clean review. The inference response is streamed so a long reasoning phase is
not limited by a five-minute response-header wait.

### Use Case 2: Review an implementation pull request

**Actor**: Pull-request author and Ronda.

**Preconditions**: The existing stage resolution classifies the pull request
as an implementation review or as the default stage.

**Steps**: Ronda performs the existing review for that stage with its existing
model selection, prompt, timeout and publication behavior.

**Postconditions**: The spec/plan mode does not change implementation or
default-stage review behavior.

### Use Case 3: Evaluate the evidence before release

**Actor**: Maintainer and LH.

**Preconditions**: The committed comparison and second-judge sample are
available.

**Steps**: The maintainer reads the model comparison and second-judge report.
LH reviews the ten identified sample cases and records his own decisions.

**Postconditions**: The implementation PR lists the ten cases for LH to
confirm, without treating the second judge's labels as LH's decisions.

## Business Rules

- Stage classification uses the existing review-stage rules. The new mode is
  limited to specification and implementation-plan pull requests; default and
  implementation stages retain their existing behavior.
- The comparison recovered one of 29 recorded misses on the intermediate
  model, below the approved 50% threshold. The selected stronger model is
  Qwen 3.8 Max. The requested dated model is `qwen3.8-max-2026-09-02` and the
  sole accepted service-reported identity is `qwen3.8-max-0902`; missing or
  different identities fail the pass. For these stages the selected model
  overrides the configured model name; the configured endpoint is retained,
  and an endpoint that cannot provide the selected model fails the pass.
- Specification reviews use the specification checklist; plan reviews use
  the plan checklist. The checklist comes from the Ronda version running the
  pass, not from untrusted reviewed-repository content. A missing checklist or
  required section fails the pass before a model call.
- For spec and plan passes, existing suppression and refutation rules run
  before the cap. Retained findings are ordered by severity, highest first;
  ties retain their original order. At most ten appear in the published review.
  Every remaining finding appears in check output with its severity, location,
  title and body. Severity counts cover all retained findings. The review
  states how many were omitted and where to find them.
- An omitted blocking finding makes the check fail with the distinct visible
  reason `Omitted blocking findings`; the review has already been published and
  the check retains all omitted findings and the complete severity counts.
  Existing consumers treat this failed check as an escalation, not as an
  ordinary fixer-loop finding. A blocking finding within the published ten
  alone does not fail an otherwise successful check. This is a spec/plan-only
  exception to the existing convention that a failed check means no review was
  published and that severity does not affect check outcome.
- If the remaining findings cannot fit in the check output, Ronda fails the
  check with `Finding remainder too large` before publishing the review rather
  than silently dropping or truncating findings. The check output has exactly
  one parseable severity-count line after findings have been parsed, in the
  existing consumer format `Blocking: N, Important: N, Nit: N`. Each `N` is
  one to nine ASCII decimal digits; labels, order, punctuation and spaces are
  literal. Counts represent all retained findings. Finding text must not
  introduce another candidate severity-count line. Render the complete check
  `output.summary`, including fixed text, counts and all remaining findings,
  before publication. It fits only if its UTF-8 encoding is at most 65,535
  bytes; otherwise fail before publishing, without truncating. This conservative
  byte bound also respects GitHub's documented 65,535-character summary limit.
- Plan context is the unique approved spec in the same development-item folder
  on `develop`, identified by the plan's exact relative development-item folder
  path and item identifier. Search only that folder for the item's approved
  spec; other folders with the same item identifier are not candidates. Multiple
  matching specs within that folder are ambiguous. No match is the
  missing-spec case and is reported as a warning while review continues.
  Multiple matches fail with `Approved spec ambiguous`; an unreadable or
  failed lookup fails with `Approved spec unavailable`. Both fail before the
  model call and are not reported as absence. The approved-spec budget is
  200,000 UTF-16 code units of decoded spec text (JavaScript string length),
  independent of the existing general documentation budget;
  exceeding it fails the check before the model call with `Approved spec too
  large`. A missing required checklist fails with `Checklist unavailable` and
  an unverified model identity fails with `Model identity mismatch`.
- The implementation updates the adoption guide and business-domain rules to
  explain the capped review, check outcomes and consumer escalation behavior.
  It also updates software architecture, the built-in webhook default and
  the local webhook guide example to reflect the approved timing and cap.
- This replaces the existing requirement to publish every finding in the review
  for spec and plan passes only. The one-review-per-head and comment-only
  contracts continue to apply.
- The 15-minute maximum applies only to spec and plan passes. Both supported
  ingress paths must allow the pass to complete or report failure, including
  a timeout, without an outer job deadline preempting that outcome. An
  unset spec/plan pass deadline is 15 minutes; explicitly shorter operator
  deadlines remain effective, while longer values are capped at 15 minutes.
  Built-in and workflow defaults are not explicit operator choices; both
  ingress paths distinguish an unset value from an explicitly chosen shorter
  value. Measure the effective pass deadline from the start of the review job
  or ingress operation, including preparation before the model call. The outer
  deadline must be at least the effective pass deadline plus 120 seconds for
  cancellation and check publication; equality is sufficient. If the outer
  deadline is shorter, fail before the model call and before review publication
  with `Outer time limit too short`; the check directs consumers to escalate.
  The two-minute margin follows the existing workflow backstop and is an
  operational allowance, not a guarantee against external outages. This does
  not change implementation or default-stage timeouts. Workflow edits are
  limited to changes needed to implement this approved timing behavior; Action
  changes and unrelated workflow changes require a separate LH decision.
- The #157 comparison and validation campaign is limited to USD 0.50 per
  paid request, USD 8 total and 16 paid requests. The 16-request limit has
  been reached; no further paid request is part of this campaign.
- Five of the 24 successful historical Max passes lasted longer than 15
  minutes. Streaming does not establish faster inference, so the approved
  deadline may cause timeouts; one additional historical attempt errored.
- The valid #143 rerun reported about 3.8 clearly false findings per Max pass,
  above its limit of one. The approved selection rule selects Max, while this
  precision risk remains for human review; the cap does not establish that
  published findings are correct.
- The second judge's sampled labels are evidence, not ground truth. The ten
  selected cases remain pending LH's manual decisions.

## Pass outcomes

The table applies to spec and plan stages; normal current-head and publication
rules still apply. Earlier rows take precedence over later rows when more than
one condition is present.

| Condition | Review published | Check outcome and visible reason | Consumer action |
| --- | --- | --- | --- |
| Outer time limit too short | No | Failure: `Outer time limit too short` before the model call | Escalate |
| Checklist missing | No | Failure: `Checklist unavailable` | Escalate |
| Plan spec lookup ambiguous or unreadable | No | Failure: `Approved spec ambiguous` or `Approved spec unavailable` | Escalate |
| Plan spec exceeds its budget | No | Failure: `Approved spec too large` | Escalate |
| Plan spec absent | Determined by later rows | Warning: approved spec missing | Continue review |
| Pass timeout or other model failure | No | Existing timeout or model-failure reason | Escalate |
| Model identity mismatch | No | Failure: `Model identity mismatch` | Escalate |
| Remainder does not fit check output | No | Failure: `Finding remainder too large` | Escalate |
| Other existing failure before review publication | No | Existing failure reason | Escalate |
| No other failure; an omitted finding is blocking | Yes | Failure: `Omitted blocking findings`, with complete remainder and counts | Escalate |
| No other failure or omitted blocking finding | Yes | Success, with any remainder and all retained counts | Existing review-loop behavior |

## Operational Visibility

- The check output identifies the pass outcome and makes findings omitted from
  the review visible without requiring another model call.
- A timeout, model failure or model identity mismatch is visible as a failure;
  none may be reported as a clean review.
- The committed evidence records the sampled heads, findings, second-judge
  results, request usage, spending calculations, and limitations.

## Acceptance Criteria

- [ ] A spec-stage pass uses the spec checklist and selected stronger model;
      a plan-stage pass uses the plan checklist and selected stronger model.
- [ ] The applicable checklist comes from the running Ronda version; a missing
      required checklist section fails the pass before a model call.
- [ ] A successful spec/plan pass accepts exactly the service-reported model
      identity `qwen3.8-max-0902`; missing or any other identity fails.
- [ ] A spec/plan pass uses streaming and ends within 15 minutes, with a
      timeout reported as failure.
- [ ] Given more than ten findings, the review contains the ten highest
      severity findings, preserving original order for equal severity, and the
      check output contains every remaining finding.
- [ ] Given ten or fewer findings, all findings are present in the review and
      none are lost due to the cap.
- [ ] Suppressed and refuted findings are removed before ranking. The review
      states the omitted count and check location; severity counts include all
      retained findings, and each omitted entry shows severity, location,
      title and body.
- [ ] An omitted blocking finding fails the check with `Omitted blocking
      findings`, retains the full remainder and counts, and tells consumers to
      escalate; an otherwise successful pass with blocking findings only in
      the published ten retains the existing success conclusion.
- [ ] If the complete remainder cannot fit in check output, the check fails
      with `Finding remainder too large` before review publication. The check
      has exactly one severity-count line in the specified existing consumer
      format. The complete UTF-8 encoded summary fits at 65,535 bytes and
      fails at 65,536 bytes, including fixed text and findings.
- [ ] A plan review uses the same-item approved spec from `develop` when
      present. If absent, the review proceeds and the check reports its
      absence. A unique same-item spec within 200,000 characters is supplied;
      multiple matches or read failures fail before the model is called. A
      spec over that budget fails with `Approved spec too large` before the
      model is called. Measure the decoded text in UTF-16 code units; test
      supplementary Unicode characters at the boundary. Match the exact
      relative folder and item; duplicate matches within it fail as ambiguous.
- [ ] On both ingress paths, an unset spec/plan timeout gives 15 minutes, an
      explicitly shorter value is honored, and a longer one is capped at 15.
      Defaults are distinguishable from explicit choices. Both paths allow
      the pass to finish or report timeout failure without an outer deadline
      preempting it; an inadequate outer limit fails with `Outer time limit too
      short` before a model call and before review publication. Test the
      effective deadline plus 120 seconds and one unit below that threshold,
      including preparation time on both ingress paths.
- [ ] The implementation updates the adoption and local-webhook guides,
      business-domain rules, software architecture and webhook default to
      describe and support the revised outcomes and timing.
- [ ] Implementation- and default-stage model selection, prompt, timeout and
      publication behavior remain unchanged.
- [ ] The campaign evidence records actual reported token usage including
      reasoning, calculates cost at disclosed prices, and identifies incomplete
      or unusable results without treating them as clean.
- [ ] A fixed-seed sample of 30 of the 423 unmatched rerun findings has a
      second judge's real, plausible or clearly-false assessment, with the
      aggregate comparison and its limitations recorded.
- [ ] The implementation PR lists the ten fixed selected cases, including each
      finding and second-judge assessment, for LH to confirm manually; no
      assessment is represented as LH's decision before he makes it.
- [ ] No campaign request exceeds USD 0.50, total campaign spending does not
      exceed USD 8, and at most 16 paid requests are made.

## Out of Scope (MVP)

- Changing implementation-stage model or prompt selection.
- Publishing fixes or changing a reviewed pull request's branch.
- Treating the historical sample as a general guarantee of review precision.
- Additional paid campaign requests beyond the 16 already recorded.
