# Proposal: carry Ronda blocking threads into readiness

The downstream Ronda workflow requires an unresolved, current review thread to
block readiness when its opening comment is authored by the GitHub Actions bot,
starts with the producer's `**Blocking**` severity line, and contains exactly
one valid Ronda v1 finding marker. A reply or `/ronda refuted` does not resolve
the thread. Existing configured-reviewer rules remain independent.

The proposed upstream integration would use a complete paginated read-only
thread snapshot tied to the current PR head for each readiness and delegated
merge decision. It should fail closed on incomplete, invalid, inaccessible or
stale evidence, deduplicate thread IDs, and report blocking IDs and locations.
Consumers should preserve their existing configured-reviewer behavior.

This is a local proposal; no upstream PR is implied. Before adopting it upstream,
review the Ronda-specific marker contract and keep the generic workflow usable
by projects that do not run Ronda.

## Template sync

`/sync-template` reads the manifest from the selected template commit, not the
local `sync-manifest.yaml`. Per-path three-way merges use the baselines in
`.ai-dev-workflow.sync-state.json`: unchanged upstream content retains local
edits (`local_retained`); concurrent changes use `git merge-file` and can require
manual conflict resolution (`conflict`). New Ronda-specific files remain local
while no template path has the same name. Inspect future same-named upstream
files and run the readiness and sync regression suites after each sync.
