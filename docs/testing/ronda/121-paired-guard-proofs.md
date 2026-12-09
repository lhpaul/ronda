# Paired campaign guard proofs (#121)

These isolating planted-violation checks were run on 2026-12-09 using the
proof script and paired-mode implementation in this PR. Reproduce them from
the repository root with:

```bash
npx tsx docs/testing/ronda/121-paired-guard-proof.ts
```

The script uses in-memory model doubles, an injected fake HTTP response and
fresh temporary ledgers; it makes no network or provider calls. Each row uses
one invalid input and then its corrected counterpart. The first must throw the expected guard-specific error and
the second must succeed; the script exits nonzero if either direction fails.
The exact input changes are in the named cases in the script. Location refers
to the guard whose decision is exercised, not to a claimed provider response.
The observed run exited zero and printed:

| Isolated violation | Guard location | Planted | Corrected |
| --- | --- | --- | --- |
| ledger calls type | src/cli/campaign-budget.ts:26 | rejected | accepted |
| ledger negative cost | src/cli/campaign-budget.ts:26 | rejected | accepted |
| per-call reservation | src/cli/campaign-budget.ts:32 | rejected | accepted |
| total reservation | src/cli/campaign-budget.ts:32 | rejected | accepted |
| missing token usage | src/cli/campaign-budget.ts:37 | rejected | accepted |
| negative token usage | src/cli/campaign-budget.ts:37 | rejected | accepted |
| excess token usage | src/cli/campaign-budget.ts:38 | rejected | accepted |
| missing finish reason | src/cli/campaign-budget.ts:38 | rejected | accepted |
| post-call cost | src/cli/campaign-budget.ts:47 | rejected | accepted |
| post-total cost | src/cli/campaign-budget.ts:47 | rejected | accepted |
| model identity | src/cli/campaign-budget.ts:50 | rejected | accepted |
| reasoning content | src/inference/openai-compatible-client.ts:116 | rejected | accepted |
| reasoning tokens | src/inference/openai-compatible-client.ts:116 | rejected | accepted |
| missing ledger | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| missing output | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| missing attestation | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| blank attestation | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| fixture recall response | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| fixture precision response | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| previous summary | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| missing expected model | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| conflicting sweep mode | src/cli/recall-benchmark.ts:1617 | rejected | accepted |
| unpaired ledger | src/cli/recall-benchmark.ts:1614 | rejected | accepted |
| unpaired model | src/cli/recall-benchmark.ts:1614 | rejected | accepted |
| suite quality | src/cli/recall-benchmark.ts:1742 | rejected | accepted |
| suite manifest | src/cli/recall-benchmark.ts:1742 | rejected | accepted |
| suite patches | src/cli/recall-benchmark.ts:1742 | rejected | accepted |
| suite expected model | src/cli/recall-benchmark.ts:1742 | rejected | accepted |
| suite output | src/cli/recall-benchmark.ts:1742 | rejected | accepted |

The unit tests additionally verify rejected pre-dispatch calls do not reach the
model, the ledger retains reservations on timeout and failed responses, and
concurrent calls serialize. The evidence proves the code paths on fixtures; it
does not attest an invoice or establish a causal sweep effect.
