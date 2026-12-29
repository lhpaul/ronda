# Spec/plan finding population provenance (#157)

The 291 figure belongs to the superseded #143 experiment. At commit `80b2266`,
the original results report 291 plausible and 120 real unmatched findings.
That experiment used the then-current PR description for historical heads and
was superseded because that description contained decisions made after those
heads. Its raw records are retained in
`spec-plan-experiment-143-superseded-current-pr-body.jsonl`.

The valid rerun omitted the PR description in all arms. Its report,
`spec-plan-experiment-results-143.md`, states that arm C had 423 unmatched
findings: 206 real, 125 plausible and 92 clearly false. Thus the reported
population that is not clearly false is **331**, comprising 206 real and 125
plausible. The 331 and 291 counts refer to different experiments and different
categories; subtracting 291 from 331 does not measure a change in a common
cohort.

## Reconstructed inventory

`spec-plan-157-unmatched-inventory.jsonl` enumerates the 423 unmatched
findings in the valid rerun. It was reconstructed from the 24 successful arm C
records in `spec-plan-experiment-143.jsonl`: 458 findings less the 35 unique
(head, run, zero-based finding index) tuples in the arm C match table. The
failed `8a637efc` run 3 attempt is excluded; its later successful retry is
included. Each row stores the full head SHA, run, zero-based finding index,
finding and `originalVerdict: unavailable`, sorted by head SHA, run and index.
The UTF-8 file's SHA-256 is
`6d221232360ba2b1c0d69009b830d6a5e249e12eb0129e1745b520d68091ca58`.

The raw rerun records contain findings, not per-finding real/plausible/false
verdicts. The results report contains aggregate counts and matched-finding
identifiers, not the unmatched verdict mapping. Repository history inspected
for #143 does not contain an individual scoring artifact. Consequently the
331 members cannot be identified from these sources, and a fixed-seed sample
of 15 original real plus 15 original plausible findings cannot be reproduced.
The original stratified request therefore could not be reproduced. LH then
approved a uniform sample of 30 from all 423, without stratification or
reclassifying the population. The fixed seed, sample identities and
second-judge classifications are recorded in
[the second-judge report](spec-plan-157-second-judge.md). Its categories are
new assessments, not recovered original labels.
