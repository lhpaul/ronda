# Spec/plan model comparison (#157)

Comparison of `qwen3.6-plus-2026-04-02` with the existing #143
`qwen3.8-max-2026-09-02` experiment, both on the spec/plan prompt. The
comparison uses the committed eight-head manifest and its 29 recorded misses.
Each new prompt hash matches the #143 arm C prompt for the same head.

| Model | Recorded misses recovered | Runs | Interpretation |
| --- | --- | --- | --- |
| Qwen 3.6 Plus | 1 of 29 (3.4%) | One usable pass on each head; one empty-result retry on `a244cabd` | Below the 50% selection threshold. |
| Qwen 3.8 Max, historical #143 | 15 of 29 (51.7%) across any of three runs per head | Three runs per head | Historical single-run recoveries were 8, 14 and 12; unequal repetition means the aggregate is not an equal-effort comparison. |

The intermediate match is finding 1 (zero-based) on `8c28ba8c`, “Define
adjudication outcome code for human-only defects”, matching miss
`15abc9766ee4` (the human-only terminal miss record). This is a single
adjudicator's match and should not be mistaken for an independently verified
precision estimate. The remaining seven usable outputs did not name any of
their respective recorded misses. Several findings request a Document Quality
Gate log in the PR description; #143 intentionally omitted the description for
all arms, so those findings are not counted as recoveries.

The approved rule selects Qwen Max because the intermediate result is below
50%. This is a result for one usable pass per head, not a claim that additional
runs could never raise its recovery. Historical C had three repetitions per
head. Quality evidence in #143 also reports false findings; choosing Max on
recall does not establish its precision. A separate second-judge sample and LH's
manual review remain necessary.

## Cost and execution evidence

Ten paid requests in this experiment: eight usable Plus passes, one Plus
empty-output attempt, and one new Max pass. Total calculated at published
Singapore international on-demand token prices: **USD 0.582076**. The maximum
single calculated charge was **USD 0.181138**. Each usage record retains
prompt, completion and reasoning token counts; reasoning is included in the
completion count. These amounts apply published prices to measured provider
usage, without cache discounts or taxes; actual billing may differ.

| Model / attempt | Input tokens | Output tokens, including reasoning | Reasoning tokens | USD |
| --- | ---: | ---: | ---: | ---: |
| Plus `a691d010` | 12,051 | 7,227 | 6,944 | 0.0277065 |
| Plus `90a694ea` | 32,372 | 8,564 | 8,448 | 0.041878 |
| Plus `40b89f74` | 32,244 | 5,704 | 5,579 | 0.033234 |
| Plus `8c28ba8c` | 30,896 | 9,706 | 9,231 | 0.044566 |
| Plus `8a637efc` | 30,406 | 6,648 | 6,510 | 0.035147 |
| Plus `a244cabd`, empty | 55,643 | 13,386 | 13,386 | 0.0679795 |
| Plus `e991d21c` | 48,676 | 8,513 | 7,891 | 0.049877 |
| Plus `a244cabd`, retry | 55,643 | 8,764 | 8,561 | 0.0541135 |
| Max `a691d010` | 12,089 | 26,160 | 23,776 | 0.181138 |
| Plus `194f66e5` | 57,347 | 5,921 | 5,465 | 0.0464365 |

The provider reported the exact requested Plus ID and reported
`qwen3.8-max-0902` for the dated Max request. Each pass streamed and had a
15-minute deadline. The final Plus request's input budget used an empirical
estimate of half its UTF-8 byte count rather than a guaranteed token bound;
its actual input was 57,347 tokens. All actual token-based costs were below
USD 0.50, and total cost was below USD 8. The requests used the no-write GitHub
adapter; no GitHub write was attempted.

Raw pass records are `spec-plan-experiment-157-*.jsonl`; corresponding
`spec-plan-experiment-157-*-usage.json` files record usage and reservations.
