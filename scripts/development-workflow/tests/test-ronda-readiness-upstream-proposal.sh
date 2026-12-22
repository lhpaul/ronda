#!/usr/bin/env bash
# covers: docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md
set -euo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
proposal="$root/docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md"
test -f "$proposal"
grep -Fq 'exactly' "$proposal"
grep -Fq 'Ronda v1 finding marker' "$proposal"
grep -Fq 'fail closed' "$proposal"
grep -Fq 'template commit' "$proposal"
grep -Fq 'local_retained' "$proposal"
grep -Fq 'conflict' "$proposal"
printf 'Ronda readiness upstream proposal checks passed\n'
