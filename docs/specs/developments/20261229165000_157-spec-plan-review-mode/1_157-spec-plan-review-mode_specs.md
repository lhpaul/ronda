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
   review continues and the check says so; if it exceeds the context budget,
   the check fails before a model call.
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
- An omitted blocking finding makes the check fail, so it cannot be mistaken
  for a clean pass. If the remaining findings cannot fit in the check output,
  Ronda fails the check before publishing the review rather than silently
  dropping or truncating them.
- This replaces the existing requirement to publish every finding in the review
  for spec and plan passes only. The one-review-per-head and comment-only
  contracts continue to apply.
- The 15-minute maximum applies only to spec and plan passes. Both supported
  ingress paths must allow the pass to complete or report failure, including
  a timeout, without an outer job deadline preempting that outcome. An
  explicitly shorter operator-configured pass deadline remains effective;
  no deadline may make a spec/plan pass run longer than 15 minutes. This does
  not change implementation or default-stage timeouts. Workflow edits are
  limited to changes needed to implement this approved timing behavior; Action
  changes and unrelated workflow changes require a separate LH decision.
- The #157 comparison and validation campaign is limited to USD 0.50 per
  paid request, USD 8 total and 16 paid requests. The 16-request limit has
  been reached; no further paid request is part of this campaign.
- The valid #143 rerun reported about 3.8 clearly false findings per Max pass,
  above its limit of one. The approved selection rule selects Max, while this
  precision risk remains for human review; the cap does not establish that
  published findings are correct.
- The second judge's sampled labels are evidence, not ground truth. The ten
  selected cases remain pending LH's manual decisions.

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
- [ ] An omitted blocking finding fails the check. If the complete remainder
      cannot fit in check output, the check fails before review publication.
- [ ] A plan review uses the same-item approved spec from `develop` when
      present. If absent, the review proceeds and the check reports its
      absence. If too large, the check fails before the model is called.
- [ ] An explicitly shorter operator pass timeout remains effective; both
      ingress paths allow the pass to finish or publish its timeout failure
      without an outer deadline preempting it.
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
