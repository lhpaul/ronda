# Ronda dogfood threads in readiness — Spec

## Overview

Tracker: [#206](https://github.com/lhpaul/ronda/issues/206).

Ronda's dogfood reviews can leave current, unresolved blocking findings on a pull request while the readiness gate reports it ready for human review. The gate must account for those findings in this repository, preserving its existing treatment of other reviewer bots. This work also records a proposal for the upstream ADF framework; it does not change upstream repositories.

The GitHub Actions bot is displayed as `github-actions[bot]`; its login may appear without the suffix on GitHub surfaces and must identify a bot account. Dogfood means Ronda reviewing this repository’s own pull requests through GitHub Actions. The thread rule applies to this repository’s pull requests and is additive to any separately configured Ronda reviewer verdict.

## Use Cases

### Evaluate pull request readiness

**Actor**: Pull request author or workflow operator.

**Preconditions**: A pull request is being evaluated for the `ready-for-human-review` signal whether it has review threads or not.

**Steps**:

1. The readiness gate evaluates the configured reviewer threads and Ronda dogfood threads.
2. The operator inspects any blocking threads and addresses them through the normal review process.
3. The gate is evaluated again after the thread state changes.

**Postconditions**: A current, unresolved dogfood thread whose finding is marked **Blocking** prevents the ready signal. A resolved or outdated dogfood thread does not block on that basis.

**Information shown**: The readiness result identifies the relevant reviewer threads when they prevent readiness.

**Actions available**: The operator can address or refute a finding and resolve its thread using the existing review process.

**Considerations**: A `/ronda refuted` reply followed by resolution removes a false positive from this gate. A reply alone does not resolve the thread.

## Business Rules

- A thread blocks under this rule only when its opening comment is authored by `github-actions[bot]` and contains both a valid `<!-- ronda:finding ... -->` marker and a first-line **Blocking** label in Ronda’s rendered form (`**Blocking** — <title>`), and the thread is unresolved and not outdated. The label in a title, body or later reply does not establish severity. The marker follows the existing Ronda refutation marker definition; malformed or duplicated markers do not qualify. Findings without the marker are not covered by a compatibility rule.
- A dogfood thread that is resolved or outdated does not block under this rule. A dogfood finding of another severity does not block under this rule.
- A `/ronda refuted` reply or text such as `✅ Addressed` does not itself resolve a thread. Once the thread is resolved, it no longer blocks; existing refutation behavior remains unchanged.
- Existing configured reviewer bots retain their prior thread classification. The shared thread query must prevent readiness if it fails or provides incomplete evidence, even though this changes the previous outcome for a failed or incomplete shared query. Other `github-actions[bot]` activity must not be treated as a blocking Ronda finding solely because of its author.
- The change is local to Ronda. Document a proposal for making the equivalent behavior available upstream in ADF; do not change an upstream repository as part of this item.

## Operational Visibility

The readiness result makes a blocking dogfood thread visible to the operator and must not claim the relevant review threads are clear while one remains blocking.

## Acceptance Criteria

- [ ] AC1: A current, unresolved thread whose opening comment is authored by `github-actions[bot]` and contains both a valid Ronda finding marker and the first-line **Blocking** label prevents `ready-for-human-review`.
- [ ] AC2: Resolving that thread or making it outdated removes that thread as a blocker, subject to all other readiness conditions.
- [ ] AC3: A `/ronda refuted` reply or `✅ Addressed` text alone leaves an unresolved, current blocking thread in the gate; resolving it removes that thread from the gate.
- [ ] AC4: A thread without the marker or without the first-line **Blocking** label in its opening comment does not block under the new rule, including when a later reply contains either; unrelated `github-actions[bot]` threads do not block under the new rule.
- [ ] AC5: Existing configured reviewer-bot threads retain their prior gating behavior, including their current resolution and outdated handling.
- [ ] AC6: The readiness result identifies each dogfood blocking thread that prevents readiness and does not report the affected threads clear.
- [ ] AC7: Repository documentation or the item report includes an ADF upstream proposal without opening an upstream PR.
- [ ] AC8: When the shared thread query fails or evidence is incomplete, including missing opening comments or unread thread pages, the gate reports the failure and does not assert readiness. More than 100 threads are fully evaluated; configured bots retain their existing classification.

## Out of Scope (MVP)

- Blocking findings without a marker, including when cited code cannot be read, and findings published only in a review summary without a thread do not block under this rule.
- Changing Ronda's finding generation, prompt, default model, review publication, or refutation behavior.
- Changing GitHub workflows, the Action, or other repositories.
- Automatically posting refutations or resolving threads.
- Changing the readiness rules for configured reviewer bots other than the dogfood rule above.

## Proposal for ADF upstream

Offer a configurable Ronda dogfood readiness rule that counts current, unresolved **Blocking** findings separately from the existing reviewer-bot rules. Preserve existing bot behavior, distinguish findings from unrelated Actions comments, and document that a refutation requires thread resolution to clear readiness. Upstream adoption and design remain an ADF decision.

## Readiness decision matrix

The new rule is additive: an existing reviewer-bot blocker or any other existing readiness condition still prevents readiness even when the dogfood column permits continuation. Thread state is evaluated from current GitHub evidence; if the shared query fails or its evidence is incomplete, readiness must not be asserted. Incomplete evidence includes missing opening comments or unread pages of threads; more than 100 threads must be fully retrieved rather than silently truncated.

| Dogfood evidence | Outcome | Next action |
| --- | --- | --- |
| Current and unresolved; opening comment has `github-actions[bot]`, the Ronda marker and a first-line **Blocking** label | Blocks readiness | Address or refute and resolve the thread, then re-evaluate. |
| Resolved or outdated | Does not block under the new rule | Continue evaluating all other readiness conditions. |
| Current and unresolved, with an opening author other than the Actions bot, without a valid marker (including missing, malformed or duplicate markers) or without a first-line **Blocking** label in the opening comment, or unrelated Actions activity | Does not block under the new rule | Continue evaluating all other readiness conditions. |
| Shared query fails, opening comments are missing, or thread pages remain unread | Readiness cannot be established | Report the failure and re-evaluate when evidence is available. |

Incomplete evidence takes precedence over all other rows, including resolved or outdated threads with missing opening comments. A complete result with no threads has no dogfood blocker. If evidence remains unavailable, identify the affected thread when possible and escalate to a human. A refutation reply or `✅ Addressed` text without resolution leaves the first row unchanged. The readiness signal and its explanation must agree with this decision; existing reviewer-bot rules and all other readiness gates remain independent inputs. No new user-facing status is introduced.

## Brief coverage

| Approved objective | Coverage |
| --- | --- |
| Block current unresolved dogfood Blocking findings | AC1, AC2, AC6 |
| Clear false positives after refutation and resolution | AC3 |
| Preserve existing bot rules and exclude unrelated Actions activity | AC4, AC5 |
| Local change and upstream proposal | AC7 and Out of Scope |
| Do not assert readiness without required evidence | AC8 |

The readiness checklist, readiness-label application, independent completion verification, reviewer-loop thread checks and the corresponding workflow protocols are mirror surfaces that must agree with the applicable rule. The implementation plan determines which surfaces require changes without broadening this scope.
