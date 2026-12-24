#!/usr/bin/env bash
# covers: scripts/development-workflow/pr-review-loop.sh
set -euo pipefail
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${TEST_PR_REVIEW_LOOP_ORIGIN:-$0}")" && pwd)"
# shellcheck source=scripts/development-workflow/tests/lib/pr-review-loop-harness.sh
source "$SCRIPT_DIR/lib/pr-review-loop-harness.sh" "$@"
pr_num=$((100000 + $$))
fixture_root="$MOCK_BIN/ronda-fixture"
mkdir -p "$fixture_root"
mkdir -p "$fixture_root/scripts"
cp -R "$REPO_ROOT/scripts/development-workflow" "$fixture_root/scripts/"
printf '#!/usr/bin/env bash\nexit 99\n' > "$fixture_root/scripts/development-workflow/local-ai-reviewer.sh"
config="$fixture_root/.ai-dev-workflow.yaml"
printf 'review:\n  on_draft:\n    github: []\n  on_ready:\n    github: []\n' > "$config"
export AI_DEV_WORKFLOW_CONFIG_FILE="$config" MOCK_GH_HEAD_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export MOCK_GH_OWNERSHIP_BRANCH=fix/1408-demo
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 0 ] || printf '%s\n' "$output" >&2
run_test "no_platform_clean_status" 0 "$status"
run_contains "no_platform_clean_skipped" 'RESULT=skipped' "$output"
run_contains "no_platform_thread_telemetry" 'RONDA_BLOCKING_THREADS_JSON=[]' "$output"
marker="<!-- ronda:finding v1 claim=$(printf 'a%.0s' {1..64}) code=$(printf 'b%.0s' {1..64}) -->"
export MOCK_RONDA_GRAPHQL
MOCK_RONDA_GRAPHQL="$(jq -nc --arg marker "$marker" '{data:{repository:{pullRequest:{headRefOid:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",reviewThreads:{pageInfo:{hasNextPage:false,endCursor:null},nodes:[{id:"thread-1",path:"src/a.ts",line:3,isResolved:false,isOutdated:false,comments:{nodes:[{databaseId:1,author:{login:"github-actions",__typename:"Bot"},body:("**Blocking** — issue\n"+$marker)}]}}]}}}}}')"
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "no_platform_blocker_status" 1 "$status"
[[ "$output" == *REASON=* ]] || printf '%s\n' "$output" >&2
run_contains "no_platform_blocker_reason" 'REASON=unresolved_review_threads' "$output"
run_contains "no_platform_blocker_id" 'thread-1' "$output"
run_contains "no_platform_blocker_location" 'src/a.ts' "$output"
# The pre-clean audit still blocks when the post-clean settle is disabled or in compare mode.
for mode in skip compare; do
  set +e
  if [ "$mode" = skip ]; then
    output="$(cd "$fixture_root" && SKIP_POST_CLEAN_RECHECK=1 HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
  else
    output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" --compare 2>&1)"
  fi
  status=$?
  set -e
  run_test "${mode}_preclean_blocker_status" 1 "$status"
  run_contains "${mode}_preclean_blocker_reason" 'REASON=unresolved_review_threads' "$output"
done
saved_ronda_graphql="$MOCK_RONDA_GRAPHQL"
MOCK_RONDA_GRAPHQL="$(printf '%s' "$saved_ronda_graphql" | jq -c '.data.repository.pullRequest.headRefOid="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"')"
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "moved_head_status" 1 "$status"
run_contains "moved_head_reason" 'REASON=head_moved_during_run' "$output"
MOCK_RONDA_GRAPHQL="$saved_ronda_graphql"
MOCK_GH_HEAD_SHA=''
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "missing_start_head_status" 2 "$status"
run_contains "missing_start_head_unavailable" 'REASON=review_thread_audit_failed' "$output"
MOCK_GH_HEAD_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export MOCK_RONDA_LATE_GRAPHQL="$MOCK_RONDA_GRAPHQL" MOCK_RONDA_COUNTER_FILE="$MOCK_BIN/ronda-counter"
unset MOCK_RONDA_GRAPHQL
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "no_platform_late_status" 1 "$status"
run_contains "no_platform_late_reason" 'REASON=late_review_threads' "$output"
run_contains "no_platform_late_count" 'LATE_THREADS_FOUND=1' "$output"
run_contains "no_platform_late_preclean_count" 'UNRESOLVED_THREAD_COUNT=0' "$output"
run_contains "no_platform_late_blocking_count" 'BLOCKING_COUNT=1' "$output"
summary_body="$(jq -r '.body // ""' "$MOCK_GH_SUMMARY_STORE")"
run_test "no_platform_late_history_count" yes "$(grep -Eq '"late_threads_found":[[:space:]]*1' <<<"$summary_body" && echo yes || echo no)"
run_test "no_platform_preclean_history_count" yes "$(grep -Eq '"unresolved_thread_count":[[:space:]]*0' <<<"$summary_body" && echo yes || echo no)"
run_test "no_platform_late_history_blockers" yes "$(grep -Eq '"blocking_count":[[:space:]]*1' <<<"$summary_body" && echo yes || echo no)"
unset MOCK_RONDA_LATE_GRAPHQL MOCK_RONDA_COUNTER_FILE
export MOCK_RONDA_GRAPHQL_EXIT=1 THREAD_AUDIT_MAX_RETRIES=1
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "no_platform_failure_status" 2 "$status"
run_contains "no_platform_failure_reason" 'REASON=review_thread_audit_failed' "$output"
run_contains "no_platform_failure_unavailable" 'UNRESOLVED_THREAD_COUNT=-1' "$output"
unset MOCK_RONDA_GRAPHQL_EXIT THREAD_AUDIT_MAX_RETRIES
printf 'review:\n  on_draft:\n    github: [haystack]\n  on_ready:\n    github: []\n' > "$config"
python3 - "$fixture_root/scripts/development-workflow/pr-review-loop.sh" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text()
needle = 'for index in "${!platforms[@]}"; do'
assert text.count(needle) == 1
stub = '''run_platform_review() {
  if [ "${MOCK_PLATFORM_RESULT:-clean}" = needs_fixes ]; then
    printf 'RESULT=needs_fixes\\nREASON=blocking_feedback\\nCOMMENT_COUNT=1\\nBLOCKING_COUNT=1\\nSUGGESTION_COUNT=0\\nBLOCKING_1_PATH=CHANGELOG.md\\nBLOCKING_1_LINE=1\\nBLOCKING_1_BODY=cosmetic typo\\n'
  else
    printf 'RESULT=clean\\nCOMMENT_COUNT=0\\nBLOCKING_COUNT=0\\nSUGGESTION_COUNT=0\\n'
  fi
}
'''
path.write_text(text.replace(needle, stub + needle))
PY
# Configured-platform pre-clean failure must escalate, while complete empty evidence passes.
export THREAD_AUDIT_MAX_RETRIES=1 MOCK_RONDA_GRAPHQL_EXIT=1
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "platform_preclean_failure_status" 2 "$status"
run_contains "platform_preclean_failure_reason" 'REASON=review_thread_audit_failed' "$output"
unset MOCK_RONDA_GRAPHQL_EXIT
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "platform_preclean_complete_status" 0 "$status"
run_contains "platform_preclean_complete_result" 'RESULT=clean' "$output"

# Each post-clean path must reject a failed subsequent snapshot. A complete
# empty snapshot differs only in the late response and passes the same path.
for platform in none haystack coderabbit; do
  if [ "$platform" = none ]; then
    printf 'review:\n  on_draft:\n    github: []\n  on_ready:\n    github: []\n' > "$config"
  else
    printf 'review:\n  on_draft:\n    github: [%s]\n  on_ready:\n    github: []\n' "$platform" > "$config"
  fi
  export MOCK_CONFIGURED_THREAD_GRAPHQL='{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}'
  export POST_CLEAN_SETTLE_WINDOW=1 POST_CLEAN_SETTLE_QUIET=1 POST_CLEAN_POLL=1 POST_CLEAN_REQUIRE_REVIEW=0
  export MOCK_RONDA_COUNTER_FILE="$MOCK_BIN/post-clean-$platform-counter"
  rm -f "$MOCK_RONDA_COUNTER_FILE"
  export MOCK_RONDA_LATE_GRAPHQL='{}'
  set +e
  output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
  status=$?
  set -e
  run_test "${platform}_postclean_failure_status" 2 "$status"
  run_contains "${platform}_postclean_failure_reason" 'REASON=post_clean_recheck_thread_audit_failed' "$output"
  rm -f "$MOCK_RONDA_COUNTER_FILE"
  unset MOCK_RONDA_LATE_GRAPHQL
  set +e
  output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
  status=$?
  set -e
  run_test "${platform}_postclean_complete_status" 0 "$status"
  if [ "$platform" = none ]; then expected='RESULT=skipped'; else expected='RESULT=clean'; fi
  run_contains "${platform}_postclean_complete_result" "$expected" "$output"
done
unset MOCK_RONDA_COUNTER_FILE THREAD_AUDIT_MAX_RETRIES
printf 'review:\n  on_draft:\n    github: [haystack]\n  on_ready:\n    github: []\n' > "$config"
# A valid snapshot on a newer head is a rerun, not an unavailable-evidence escalation.
MOCK_RONDA_GRAPHQL="$(printf '%s' "$saved_ronda_graphql" | jq -c '.data.repository.pullRequest.headRefOid="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"')"
export MOCK_RONDA_GRAPHQL
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "platform_moved_head_status" 1 "$status"
run_contains "platform_moved_head_reason" 'REASON=head_moved_during_run' "$output"
unset MOCK_RONDA_GRAPHQL
MOCK_RONDA_LATE_GRAPHQL="$(jq -nc --arg marker "$marker" '{data:{repository:{pullRequest:{headRefOid:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",reviewThreads:{pageInfo:{hasNextPage:false,endCursor:null},nodes:[{id:"thread-1",path:"src/a.ts",line:3,isResolved:false,isOutdated:false,comments:{nodes:[{databaseId:1,author:{login:"github-actions",__typename:"Bot"},body:("**Blocking** — issue\n"+$marker)}]}}]}}}}}')"
export MOCK_RONDA_LATE_GRAPHQL
export MOCK_RONDA_COUNTER_FILE="$MOCK_BIN/ronda-platform-counter"
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "no_thread_platform_late_status" 1 "$status"
run_contains "no_thread_platform_late_reason" 'REASON=late_review_threads' "$output"
run_contains "no_thread_platform_late_count" 'LATE_THREADS_FOUND=1' "$output"
run_contains "no_thread_platform_late_no_settle" 'POST_CLEAN_RECHECK=0' "$output"
printf 'review:\n  on_draft:\n    github: [coderabbit]\n  on_ready:\n    github: []\n' > "$config"
export MOCK_RONDA_COUNTER_FILE="$MOCK_BIN/ronda-settle-counter"
export MOCK_CONFIGURED_THREAD_GRAPHQL='{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}'
export POST_CLEAN_SETTLE_WINDOW=1 POST_CLEAN_SETTLE_QUIET=1 POST_CLEAN_POLL=1 POST_CLEAN_REQUIRE_REVIEW=0
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "thread_platform_late_status" 1 "$status"
run_contains "thread_platform_late_reason" 'REASON=late_review_threads' "$output"
run_contains "thread_platform_late_count" 'LATE_THREADS_FOUND=1' "$output"
run_contains "thread_platform_late_settle" 'POST_CLEAN_RECHECK=1' "$output"
printf 'review:\n  on_draft:\n    github: [ronda]\n  on_ready:\n    github: []\n' > "$config"
export MOCK_RONDA_GRAPHQL="$MOCK_RONDA_LATE_GRAPHQL" RONDA_BOT_LOGIN=github-actions
unset MOCK_RONDA_LATE_GRAPHQL MOCK_RONDA_COUNTER_FILE
export MOCK_CONFIGURED_THREAD_GRAPHQL='{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"thread-1","isResolved":false,"isOutdated":false,"firstComment":{"nodes":[{"author":{"login":"github-actions"},"body":"Blocking finding"}]}}]}}'
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "overlap_status" 1 "$status"
run_contains "overlap_unresolved_count_once" 'UNRESOLVED_THREAD_COUNT=1' "$output"
run_contains "overlap_blocking_count_once" 'BLOCKING_COUNT=1' "$output"
export MOCK_PLATFORM_RESULT=needs_fixes
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
[ "$status" -eq 1 ] || printf '%s\n' "$output" >&2
run_test "small_finding_with_ronda_status" 1 "$status"
run_contains "small_finding_ronda_remains_blocking" 'UNRESOLVED_THREAD_COUNT=1' "$output"
run_contains "small_finding_adds_thread_blocker" 'BLOCKING_COUNT=2' "$output"
run_contains "small_finding_does_not_stop" 'SMALL_FINDINGS_STOP=0' "$output"
MOCK_RONDA_GRAPHQL="$(printf '%s' "$MOCK_RONDA_GRAPHQL" | jq -c '.data.repository.pullRequest.headRefOid="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"')"
set +e
output="$(cd "$fixture_root" && HARNESS_MODE=0 "${RONDA_TEST_BASH:-bash}" "$fixture_root/scripts/development-workflow/pr-review-loop.sh" "$pr_num" --repo acme/widgets --branch fix/1408-demo --repo-root "$fixture_root" 2>&1)"
status=$?
set -e
run_test "small_finding_moved_head_status" 1 "$status"
run_contains "small_finding_moved_head_reason" 'REASON=head_moved_during_run' "$output"
printf '\nTests: %s passed, %s failed\n' "$PASS_COUNT" "$FAIL_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
