#!/usr/bin/env bash
# covers: docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md
set -euo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
proposal="$root/docs/workflow/development-workflow/integrations/ronda-readiness-upstream-proposal.md"
verify_proposal() {
  local candidate="$1"
  test -f "$candidate" || return 1
  grep -Fq 'exactly' "$candidate" &&
  grep -Fq 'Ronda v1 finding marker' "$candidate" &&
  grep -Fq 'fail closed' "$candidate" &&
  grep -Fq 'template commit' "$candidate" &&
  grep -Fq 'local_retained' "$candidate" &&
  grep -Fq 'conflict' "$candidate"
}
missing="$(mktemp -d)"
trap 'rmdir "$missing"' EXIT
if verify_proposal "$missing/proposal.md"; then
  echo 'missing proposal unexpectedly accepted' >&2
  exit 1
fi
verify_proposal "$proposal"
printf 'Ronda readiness upstream proposal checks passed\n'
