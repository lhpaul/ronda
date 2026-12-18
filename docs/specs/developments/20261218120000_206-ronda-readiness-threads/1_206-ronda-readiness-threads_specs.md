# Ronda dogfood threads in readiness — Spec

## Overview

Tracker: [#206](https://github.com/lhpaul/ronda/issues/206).

Ronda's dogfood reviews can leave current, unresolved blocking findings on a pull request while the readiness gate reports it ready for human review. The gate must account for those findings in this repository, preserving its existing treatment of other reviewer bots. This work also records a proposal for the upstream ADF framework; it does not change upstream repositories.

Dogfood means Ronda reviewing this repository’s own pull requests through GitHub Actions. The thread rule applies to this repository’s pull requests and is additive to any separately configured Ronda reviewer verdict.

## Use Cases

### Evaluate pull request readiness

**Actor**: Pull request author or workflow operator.

**Preconditions**: A pull request is being evaluated for the `ready-for-human-review` signal and has review threads.

**Steps**:

1. The readiness gate evaluates the configured reviewer threads and Ronda dogfood threads.
2. The operator inspects any blocking threads and addresses them through the normal review process.
3. The gate is evaluated again after the thread state changes.

**Postconditions**: A current, unresolved dogfood thread whose finding is marked **Blocking** prevents the ready signal. A resolved or outdated dogfood thread does not block on that basis.

**Information shown**: The readiness result identifies the relevant reviewer threads when they prevent readiness.

**Actions available**: The operator can address or refute a finding and resolve its thread using the existing review process.

**Considerations**: A `/ronda refuted` reply followed by resolution removes a false positive from this gate. A reply alone does not resolve the thread.

## Business Rules

- A thread authored by `github-actions[bot]` with a finding marked **Blocking** blocks readiness while it is both unresolved and not outdated.
- A dogfood thread that is resolved or outdated does not block under this rule. A dogfood finding of another severity does not block under this rule.
- A `/ronda refuted` reply does not itself resolve a thread. Once the thread is resolved, it no longer blocks; existing refutation behavior remains unchanged.
- Threads from the existing configured reviewer bots continue to be evaluated exactly as before. Other `github-actions[bot]` activity must not be treated as a blocking Ronda finding solely because of its author.
- The change is local to Ronda. Document a proposal for making the equivalent behavior available upstream in ADF; do not change an upstream repository as part of this item.

## Operational Visibility

The readiness result makes a blocking dogfood thread visible to the operator and must not claim the relevant review threads are clear while one remains blocking.

## Acceptance Criteria

- [ ] AC1: A current, unresolved `github-actions[bot]` thread with a finding marked **Blocking** prevents `ready-for-human-review`.
- [ ] AC2: Resolving that thread or making it outdated removes that thread as a blocker, subject to all other readiness conditions.
- [ ] AC3: A `/ronda refuted` reply alone leaves an unresolved, current blocking thread in the gate; resolving it removes that thread from the gate.
- [ ] AC4: Current, unresolved dogfood threads marked with a non-blocking severity and unrelated `github-actions[bot]` threads do not block under the new rule.
- [ ] AC5: Existing configured reviewer-bot threads retain their prior gating behavior, including their current resolution and outdated handling.
- [ ] AC6: The readiness result explains when a dogfood blocking thread prevents readiness and does not report the affected threads clear.
- [ ] AC7: Repository documentation or the item report includes an ADF upstream proposal without opening an upstream PR.
- [ ] AC8: When required thread evidence cannot be established, the gate reports the failure and does not assert readiness.

## Out of Scope (MVP)

- Changing Ronda's finding generation, prompt, default model, review publication, or refutation behavior.
- Changing GitHub workflows, the Action, or other repositories.
- Automatically posting refutations or resolving threads.
- Changing the readiness rules for configured reviewer bots other than the dogfood rule above.

## Proposal for ADF upstream

Offer a configurable Ronda dogfood readiness rule that counts current, unresolved **Blocking** findings separately from the existing reviewer-bot rules. Preserve existing bot behavior, distinguish findings from unrelated Actions comments, and document that a refutation requires thread resolution to clear readiness. Upstream adoption and design remain an ADF decision.

## Readiness decision matrix

The new rule is additive: an existing reviewer-bot blocker or any other existing readiness condition still prevents readiness even when the dogfood column permits continuation. Thread state is evaluated from current GitHub evidence; if the information needed to evaluate it cannot be established, readiness must not be asserted on that evidence.

| Dogfood evidence | Outcome | Next action |
| --- | --- | --- |
| Current, unresolved, marked **Blocking** | Blocks readiness | Address or refute and resolve the thread, then re-evaluate. |
| Resolved or outdated | Does not block under the new rule | Continue evaluating all other readiness conditions. |
| Current and unresolved, with a non-blocking severity, or unrelated Actions activity | Does not block under the new rule | Continue evaluating all other readiness conditions. |
| Required thread evidence unavailable or indeterminate | Readiness cannot be established | Report the failure and re-evaluate when evidence is available. |

A refutation reply without resolution leaves the first row unchanged. The readiness signal and its explanation must agree with this decision; existing reviewer-bot rules and all other readiness gates remain independent inputs. No new user-facing status is introduced.

## Brief coverage

| Approved objective | Coverage |
| --- | --- |
| Block current unresolved dogfood Blocking findings | AC1, AC2, AC6 |
| Clear false positives after refutation and resolution | AC3 |
| Preserve existing bot rules and exclude unrelated Actions activity | AC4, AC5 |
| Local change and upstream proposal | AC7 and Out of Scope |
| Do not assert readiness without required evidence | AC8 |

The readiness checklist, readiness-label application, independent completion verification, reviewer-loop thread checks and the corresponding workflow protocols are mirror surfaces that must agree with the applicable rule. The implementation plan determines which surfaces require changes without broadening this scope.
