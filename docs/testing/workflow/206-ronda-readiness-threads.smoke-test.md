# Ronda dogfood readiness threads — offline smoke test

Use the committed automated fixtures and fake GitHub responses. Do not publish reviews, refutations, labels or thread resolutions, and do not invoke a live Ronda model.

1. Run the focused thread-helper, readiness-checklist, direct label-helper and completion-self-check tests named in the implementation plan. Confirm a planted unresolved, current Blocking Ronda thread prevents readiness.
2. Run the matching resolved and outdated cases. Confirm the planted thread no longer blocks and unrelated existing gates still apply.
3. Run the multi-page and failed/missing-page cases. Confirm all pages are evaluated and incomplete evidence fails closed.
4. Run the no-configured-platform reviewer-loop case and the delegated evidence-assembler-to-gate case with fake GitHub responses. Confirm a Ronda blocker or incomplete evidence prevents readiness in both paths.
5. Run the existing configured-bot regression cases and the repository typecheck, lint and test commands. Record the commit SHA and results in the implementation PR.

The automated composed-gate tests also cover the single-item, explicit-list, epic and batch-merge routes, plus risk-classifier `--pr` composition and supplied-input failures; run those tests with the focused smoke case.

The focused smoke also asserts that refuted and `✅ Addressed` unresolved Ronda threads still block, unrelated Actions threads and severity only in a reply do not, and the reviewer loop refuses both aggregate-clean and post-clean paths when a qualifying blocker exists. Each refusal identifies the thread and available location.
