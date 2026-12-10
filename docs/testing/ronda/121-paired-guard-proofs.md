# Paired campaign guard proofs (#121)

These isolating planted-violation checks were run on 2026-12-10 at commit
`d366b5cdda5d50f00f6e0ccbdf47a5c715bc30e7` using the proof script and
paired-mode implementation in this PR. Reproduce them from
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
| ledger calls type | src/cli/campaign-budget.ts:28 | rejected | accepted |
| ledger non-finite cost | src/cli/campaign-budget.ts:28 | rejected | accepted |
| ledger negative cost | src/cli/campaign-budget.ts:28 | rejected | accepted |
| uncertain ledger | src/cli/campaign-budget.ts:31 | rejected | accepted |
| failed ledger | src/cli/campaign-budget.ts:31 | rejected | accepted |
| per-call reservation | src/cli/campaign-budget.ts:38 | rejected | accepted |
| total reservation | src/cli/campaign-budget.ts:38 | rejected | accepted |
| missing input usage | src/cli/campaign-budget.ts:70 | rejected | accepted |
| negative input usage | src/cli/campaign-budget.ts:70 | rejected | accepted |
| missing token usage | src/cli/campaign-budget.ts:71 | rejected | accepted |
| negative token usage | src/cli/campaign-budget.ts:71 | rejected | accepted |
| excess token usage | src/cli/campaign-budget.ts:61 | rejected | accepted |
| missing finish reason | src/cli/campaign-budget.ts:73 | rejected | accepted |
| empty finish reason | src/cli/campaign-budget.ts:73 | rejected | accepted |
| whitespace finish reason | src/cli/campaign-budget.ts:73 | rejected | accepted |
| post-call cost | src/cli/campaign-budget.ts:80 | rejected | accepted |
| post-total cost | src/cli/campaign-budget.ts:80 | rejected | accepted |
| input bound exceeded | src/cli/campaign-budget.ts:81 | rejected | accepted |
| model identity | src/cli/campaign-budget.ts:82 | rejected | accepted |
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
The over-cap unit test additionally asserts that the early rejection records
the usage and marks the ledger failed, distinguishing it from the later usage
validation with the same error message.

The dogfood finding `03cce7c925f7` does not describe the current bound:
`campaign-budget.ts:34` calculates it with `Buffer.byteLength` for both inputs,
and the post-call check compares usage to that same bound. The separate
`inputChars` ledger field is descriptive and does not control the bound. The
finding `eb894ee3ddae` overlooks the preceding `Number.isSafeInteger` check,
which rejects NaN, booleans, missing values, and non-integers before the sign
or upper-bound checks. The finish-reason findings were addressed by rejecting
missing, null, empty, and whitespace-only reasons before completing the ledger.
