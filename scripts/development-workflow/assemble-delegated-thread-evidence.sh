#!/usr/bin/env bash
# Assemble current-head thread evidence without publishing to GitHub.
set -euo pipefail
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=scripts/development-workflow/workflow-lib.sh
source "$SCRIPT_DIR/workflow-lib.sh"
repo='' pr='' input='' output=''
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo 'missing argument value' >&2; exit 2; }
  case "$1" in
    --repo) repo="$2" ;;
    --pr) pr="$2" ;;
    --input) input="$2" ;;
    --output) output="$2" ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
[ -n "$repo" ] && [ -n "$pr" ] && [ -n "$input" ] && [ -n "$output" ] && [ "$input" != "$output" ] || { echo 'invalid arguments' >&2; exit 2; }
[ ! "$input" -ef "$output" ] || { echo 'input and output refer to the same file' >&2; exit 2; }
# Invalidate prior output before collecting fresh evidence; failure must not leave stale proof.
rm -f -- "$output" || exit 2
[ -f "$input" ] || { echo 'input file unavailable' >&2; exit 2; }
# A head SHA is not unique to one PR or repository: bind both identities too.
if ! jq -e --arg repo "$repo" --arg pr "$pr" '
  (.pr.number | type == "number" and . > 0 and floor == . and tostring == $pr) and
  ([.repository?, .repo?, .githubRepo?, .github_repo?, .pr.repository?, .productRepo.githubRepo?, .productRepo.github_repo?] |
   map(select(. != null)) | length > 0 and all(.[]; type == "string" and length > 0 and ascii_downcase == ($repo | ascii_downcase)))
' "$input" >/dev/null; then
  echo 'gate input repository or PR identity missing or mismatched' >&2
  exit 2
fi
logins="$(completion_configured_thread_bot_logins_json)" || { echo 'reviewer configuration unavailable' >&2; exit 2; }
if [ "$(printf '%s' "$logins" | jq -r 'length')" -eq 0 ] && ! completion_configured_platforms_all_no_thread --allow-empty; then
  echo 'no configured reviewer logins' >&2
  exit 2
fi
evidence="$("$SCRIPT_DIR/ronda-readiness-threads.sh" --repo "$repo" --pr "$pr" --configured-logins-json "$logins" --match-mode configured_exact)" || exit 2
head="$(jq -er '.pr.headSha // .pr.head_sha // .pr.headRefOid' "$input")" || exit 2
[ "$(printf '%s' "$evidence" | jq -r '.head_sha')" = "$head" ] || { echo 'thread evidence head mismatch' >&2; exit 2; }
temporary="$(mktemp "${output}.XXXXXX")" || exit 2
trap 'rm -f "$temporary"' EXIT
jq --argjson evidence "$evidence" '.pr.unresolvedBlockingThreads=$evidence.distinct_blocking | .pr.threadEvidenceComplete=true | .pr.threadEvidenceHeadSha=$evidence.head_sha | .pr.blockingThreads=$evidence.threads' "$input" > "$temporary" || exit 2
mv "$temporary" "$output" || exit 2
