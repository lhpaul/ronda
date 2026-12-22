#!/usr/bin/env bash
# test-pr-label-readiness-checklist.sh - Fixture tests for Step 8a checklist script.
#
# covers: scripts/development-workflow/pr-label-readiness-checklist.sh

set -uo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH='' cd -- "$SCRIPT_DIR/../../.." && pwd)"
HELPER="$REPO_ROOT/scripts/development-workflow/pr-label-readiness-checklist.sh"

TMP_ROOT="$(mktemp -d)"
MOCK_BIN="$TMP_ROOT/bin"
mkdir -p "$MOCK_BIN"
trap 'rm -rf "$TMP_ROOT"' EXIT

PASS_COUNT=0
FAIL_COUNT=0
LAST_RUN_OUTPUT=""

run_test() {
  local name="$1"
  local expected="$2"
  local actual="$3"
  if [ "$actual" = "$expected" ]; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - expected '${expected}', got '${actual}'"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

run_expect_status() {
  local name="$1"
  local expected_status="$2"
  shift 2
  local output status=0
  set +e
  output="$(PATH="$MOCK_BIN:$PATH" "$@" 2>&1)"
  status=$?
  if [ "$status" -ne "$expected_status" ]; then
    echo "FAIL: $name - expected status ${expected_status}, got ${status}" >&2
    printf '%s\n' "$output" | sed 's/^/  /' >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    LAST_RUN_OUTPUT="$output"
    printf '%s\n' "$output"
    return
  fi
  echo "PASS: $name" >&2
  PASS_COUNT=$((PASS_COUNT + 1))
  LAST_RUN_OUTPUT="$output"
  printf '%s\n' "$output"
}

# The internal-review-gate freshness guard (Check 3.8) resolves the gate and
# head SHAs as real commits, so the fixture head is this checkout's HEAD.
HEAD_SHA="$(git -C "$REPO_ROOT" rev-parse HEAD)"
# REST check-run pages, the shape latest_check_runs_for_sha reads.
GREEN_CHECKS_PAGE='[{"total_count":1,"check_runs":[{"id":1,"name":"ShellCheck","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z","check_suite":{"id":1}}]}]'
FAILING_CHECKS_PAGE='[{"total_count":1,"check_runs":[{"id":1,"name":"ShellCheck","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z","check_suite":{"id":1}}]}]'
EMPTY_CHECKS_PAGE='[{"total_count":0,"check_runs":[]}]'
CLEAN_COMMENTS='{"comments":[{"body":"Automated Reviewer Loop Summary\nResult: clean","createdAt":"2026-01-01T00:00:00Z"}]}'

make_gh() {
  cat > "$MOCK_BIN/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
jq_filter=""
prev=""
for arg in "$@"; do
  [ "$prev" = "--jq" ] && jq_filter="$arg"
  prev="$arg"
done
emit_jq() {
  local payload="$1"
  if [ -n "$jq_filter" ]; then
    printf '%s\n' "$payload" | jq -r "$jq_filter"
  else
    printf '%s\n' "$payload"
  fi
}
case "$*" in
  *"auth status"*) exit 0 ;;
  *"repo view"*"nameWithOwner"*)
    emit_jq '{"nameWithOwner":"owner/repo"}'
    exit 0
    ;;
  *"pr view"*"--json labels,headRefOid"*)
    labels='[{"name":"ready-for-regression"}]'
    if [ -n "${MOCK_EDIT_LOG:-}" ] && grep -Fq -- '--add-label ready-for-human-review' "$MOCK_EDIT_LOG"; then
      labels='[{"name":"ready-for-regression"},{"name":"ready-for-human-review"}]'
    fi
    jq -nc --arg head "$MOCK_HEAD_SHA" --argjson labels "$labels" '{headRefOid:$head,labels:$labels}'
    exit 0
    ;;
  *"pr view"*"headRefOid"*)
    emit_jq "{\"headRefOid\":\"${MOCK_HEAD_SHA:?MOCK_HEAD_SHA is not set}\"}"
    exit 0
    ;;
  *"pr view"*"isDraft"*)
    emit_jq "{\"isDraft\":${MOCK_IS_DRAFT:-false}}"
    exit 0
    ;;
  *"pr view"*"comments"*)
    # The live --jq filter returns the latest summary body string, not JSON.
    if [[ "$jq_filter" == *"Step 7a Internal Review Gate Summary"* ]]; then
      # Check 3.8 reads the latest Step 7a gate summary body.
      printf '%s\n' "### Step 7a Internal Review Gate Summary

**Verdict**: APPROVED
**Gate-approved commit**: \`${MOCK_GATE_SHA:-$MOCK_HEAD_SHA}\`"
    elif [ -n "$jq_filter" ]; then
      if [ -n "${MOCK_SUMMARY_FILE:-}" ]; then
        cat "$MOCK_SUMMARY_FILE"
      else
        printf '%s\n' "Automated Reviewer Loop Summary
Result: clean"
      fi
    else
      emit_jq "${MOCK_COMMENTS_JSON:-{\"comments\":[]}}"
    fi
    exit 0
    ;;
  *"pr view"*"labels"*)
    if [ -n "${MOCK_LABELS+set}" ]; then
      printf '%s\n' "$MOCK_LABELS"
    else
      printf '%s\n' "ready-for-regression"
    fi
    exit 0
    ;;
  *"pr view"*"body"*)
    emit_jq '{"body":"Implementation PR body"}'
    exit 0
    ;;
  *"pr view"*"headRefName"*)
    # Also answers pr-ownership-guard.sh (head branch + head repository).
    emit_jq "{\"number\":42,\"headRefName\":\"${MOCK_HEAD_BRANCH:-feature/test}\",\"baseRefName\":\"develop\",\"title\":\"test\",\"headRepositoryOwner\":{\"login\":\"owner\"},\"headRepository\":{\"name\":\"repo\"},\"isCrossRepository\":false}"
    exit 0
    ;;
  *"pr diff"*)
    printf 'src/example.ts\n'
    exit 0
    ;;
  *"issues/"*"/comments"*)
    emit_jq '[]'
    exit 0
    ;;
  *graphql*)
    if [[ "$*" == *reviewThreads* ]]; then
      [ "${MOCK_THREAD_FAILURE:-0}" = 0 ] || exit 1
      # Default kept outside ${...:-...}: braces in that word would leave
      # stray "}" after a non-empty MOCK_THREADS_GRAPHQL.
      payload="${MOCK_THREADS_GRAPHQL:-}"
      [ -n "$payload" ] || payload='{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[]}}}}}'
      payload="$(printf '%s' "$payload" | jq -c --arg head "${MOCK_THREAD_HEAD:-$MOCK_HEAD_SHA}" '.data.repository.pullRequest.headRefOid=$head | .data.repository.pullRequest.reviewThreads.pageInfo={hasNextPage:false,endCursor:null} | .data.repository.pullRequest.reviewThreads.nodes |= (to_entries | map(.key as $i | .value | .id=("id-"+($i|tostring)) | .path="file.ts" | .line=1 | .comments.nodes[0].databaseId=($i+1) | .comments.nodes[0].author.__typename="Bot"))')"
      if [ -n "$jq_filter" ]; then
        emit_jq "$payload"
      else
        printf '%s\n' "$payload"
      fi
      exit 0
    fi
    echo "unexpected graphql query" >&2
    exit 1
    ;;
  *"/check-runs"*)
    if [ -z "${MOCK_CHECK_RUN_PAGES:-}" ]; then
      echo "MOCK_CHECK_RUN_PAGES is not set" >&2
      exit 1
    fi
    printf '%s\n' "$MOCK_CHECK_RUN_PAGES"
    exit 0
    ;;
  *"/actions/runs"*)
    printf '%s\n' '[{"workflow_runs":[]}]'
    exit 0
    ;;
  *"/status"*)
    printf '%s\n' '[{"state":"success","statuses":[]}]'
    exit 0
    ;;
  *"pr edit"*)
    if [ -n "${MOCK_EDIT_LOG:-}" ]; then
      printf '%s\n' "$*" >> "$MOCK_EDIT_LOG"
    fi
    exit 0 ;;
  *"pr comment"*) exit 0 ;;
  *"api -X PATCH"*) exit 0 ;;
esac
printf 'unexpected gh: %s\n' "$*" >&2
exit 1
GH
  chmod +x "$MOCK_BIN/gh"
}

make_gh

SUCCESS_EVIDENCE="$TMP_ROOT/success.env"
cat > "$SUCCESS_EVIDENCE" <<EOF
POST_CLEAN_RECHECK=1
POST_CLEAN_SETTLED=1
POST_CLEAN_HEAD_SHA=$HEAD_SHA
LOCAL_AI_CONFIGURED=0
REVIEWER_LOOP_SKIPPED_NO_PLATFORMS=false
EOF

STALE_EVIDENCE="$TMP_ROOT/stale.env"
cat > "$STALE_EVIDENCE" <<EOF
POST_CLEAN_RECHECK=1
POST_CLEAN_SETTLED=1
POST_CLEAN_HEAD_SHA=bbbb2220000000000000000000000000000000b
LOCAL_AI_CONFIGURED=0
EOF

echo ""
echo "=== pr-label-readiness-checklist.sh ==="

run_expect_status "success_path_exit_0" 0 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
run_test "success_emits_readiness_head_sha" "READINESS_HEAD_SHA=$HEAD_SHA" "$(grep '^READINESS_HEAD_SHA=' <<<"$LAST_RUN_OUTPUT" || true)"

# File-backed 1 MiB summaries avoid OS environment/argument size limits (#116).
# Put the verdict first so an early grep exit exercises the SIGPIPE hazard.
# CI checks out a detached head. Use a local fixture branch so ownership
# verification and label mutation exercise the same path on CI and locally.
fixture_repo="$TMP_ROOT/large-summary-repo"
git clone --quiet --shared --no-checkout "$REPO_ROOT" "$fixture_repo"
git -C "$fixture_repo" checkout --quiet -b feature/test "$HEAD_SHA"
cp -R "$REPO_ROOT/scripts/development-workflow" "$fixture_repo/scripts/"
HELPER="$fixture_repo/scripts/development-workflow/pr-label-readiness-checklist.sh"
fixture_branch=feature/test
cd "$fixture_repo"
for verdict in clean skipped needs_fixes; do
  summary_file="$TMP_ROOT/large-$verdict.txt"
  {
    printf 'Automated Reviewer Loop Summary\nResult: %s\n' "$verdict"
    awk 'BEGIN { for (i=0; i<16384; i++) print "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" }'
  } > "$summary_file"
  edit_log="$TMP_ROOT/edits-$verdict.txt"
  : > "$edit_log"
  expected_status=0
  [ "$verdict" != needs_fixes ] || expected_status=7
  run_expect_status "large_${verdict}_status" "$expected_status" \
    env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_HEAD_BRANCH="$fixture_branch" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" \
    MOCK_SUMMARY_FILE="$summary_file" MOCK_EDIT_LOG="$edit_log" \
    MOCK_LABELS="ready-for-regression" \
    bash "$HELPER" 42 --branch "$fixture_branch" --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --repo-root "$fixture_repo" >/dev/null
  label_applied=false
  if grep -Fq -- '--add-label ready-for-human-review' "$edit_log"; then
    label_applied=true
  fi
  expected_label=true
  [ "$verdict" != needs_fixes ] || expected_label=false
  run_test "large_${verdict}_readiness_label" "$expected_label" "$label_applied"

  if [ "$verdict" = skipped ]; then
    run_expect_status "large_skipped_needs_no_settle_evidence" 0 \
      env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_HEAD_BRANCH="$fixture_branch" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" \
      LOCAL_AI_CONFIGURED=0 MOCK_SUMMARY_FILE="$summary_file" MOCK_LABELS="ready-for-regression" \
      bash "$HELPER" 42 --branch "$fixture_branch" --repo owner/repo --no-label-mutation --repo-root "$fixture_repo" >/dev/null
  fi
done
cd "$REPO_ROOT"
HELPER="$REPO_ROOT/scripts/development-workflow/pr-label-readiness-checklist.sh"

run_expect_status "draft_pr_exit_1" 1 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_IS_DRAFT=true MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

run_expect_status "ci_failing_exit_5" 5 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$FAILING_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

run_expect_status "no_checks_exit_5" 5 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$EMPTY_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

run_expect_status "missing_regression_label_exit_2" 2 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

# #2183: feat/* and backport/* are implementation branches through the shared
# workflow_branch_is_implementation classifier, so they need the regression label.
for impl_branch in feat/test backport/test; do
  run_expect_status "missing_regression_label_${impl_branch%%/*}_exit_2" 2 \
    env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_HEAD_BRANCH="$impl_branch" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="" \
    bash "$HELPER" 42 --branch "$impl_branch" --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
done

run_expect_status "unsettled_verdict_exit_12" 12 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

run_expect_status "stale_post_clean_head_exit_12" 12 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$STALE_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

# The PR number belongs to another branch: nothing may be changed (#1444).
run_expect_status "pr_not_owned_exit_14" 14 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_HEAD_BRANCH="feature/other" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

run_fails_contains() {
  local name="$1"
  local expected="$2"
  shift 2
  local output status=0
  set +e
  output="$(PATH="$MOCK_BIN:$PATH" "$@" 2>&1)"
  status=$?
  set -e
  if [ "$status" -ne 0 ] && grep -Fq -- "$expected" <<< "$output"; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - expected failure containing '${expected}' (status=${status})"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

run_fails_contains "requires_branch_flag" "--branch is required" \
  bash "$HELPER" 42 --repo owner/repo --repo-root "$REPO_ROOT"

# #201: the pre-Check-4 thread gate counts only threads opened by the
# configured reviewer bots, so its messages must name them and never claim
# that every review thread on the PR is resolved.
thread_node() {
  printf '{"isResolved":false,"isOutdated":false,"comments":{"nodes":[{"author":{"login":"%s"},"body":"Blocking finding"}]}}' "$1"
}
threads_payload() {
  printf '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[%s]}}}}}' "$1"
}

# An unresolved thread from an author outside the configured reviewer bots
# (the Ronda dogfood reviewer posts as github-actions) is not counted.
run_expect_status "unconfigured_author_thread_not_gated_exit_0" 0 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  MOCK_THREADS_GRAPHQL="$(threads_payload "$(thread_node github-actions)")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
thread_gate_ok="$(grep -F '✅ Complete GraphQL thread evidence' <<<"$LAST_RUN_OUTPUT" || true)"
run_test "thread_gate_success_names_configured_bots" "true" \
  "$(grep -Fq 'coderabbitai, devin-ai-integration, greptile-apps, and chatgpt-codex-connector' <<<"$thread_gate_ok" && echo true || echo false)"
run_test "thread_gate_success_states_exclusions" "true" \
  "$(grep -Fq 'other bot authors are not checked' <<<"$thread_gate_ok" && echo true || echo false)"
run_test "thread_gate_success_no_resolved_claim" "false" \
  "$(grep -Fq 'resolved. ' <<<"$thread_gate_ok" && echo true || echo false)"
run_test "thread_gate_success_no_all_threads_claim" "false" \
  "$(grep -Fqi 'all review threads resolved' <<<"$LAST_RUN_OUTPUT" && echo true || echo false)"

# An unresolved thread from a configured reviewer bot still blocks (exit 4),
# and the error names the bots it counted.
run_expect_status "configured_bot_thread_blocks_exit_4" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  MOCK_THREADS_GRAPHQL="$(threads_payload "$(thread_node coderabbitai),$(thread_node github-actions)")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
run_test "thread_gate_error_counts_only_configured_bots" "true" \
  "$(grep -Fq 'configured_bot: id-0 file.ts:1' <<<"$LAST_RUN_OUTPUT" && echo true || echo false)"

# A Ronda finding stays blocking even when its opening comment says Addressed.
marker_claim="$(printf 'a%.0s' {1..64})"
marker_code="$(printf 'b%.0s' {1..64})"
ronda_node="$(jq -nc --arg claim "$marker_claim" --arg code "$marker_code" '{isResolved:false,isOutdated:false,comments:{nodes:[{author:{login:"github-actions"},body:("**Blocking** — finding\n\n<!-- ronda:finding v1 claim="+$claim+" code="+$code+" -->\n✅ Addressed")}]}}')"
run_expect_status "ronda_addressed_still_blocks" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  MOCK_THREADS_GRAPHQL="$(threads_payload "$ronda_node")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
run_test "ronda_blocker_identified" "true" \
  "$(grep -Fq 'ronda: id-0 file.ts:1' <<<"$LAST_RUN_OUTPUT" && echo true || echo false)"
for state in isResolved isOutdated; do
  cleared_node="$(printf '%s' "$ronda_node" | jq -c --arg state "$state" '.[$state]=true')"
  run_expect_status "ronda_${state}_clears" 0 \
    env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
    MOCK_THREADS_GRAPHQL="$(threads_payload "$cleared_node")" \
    bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
done
edit_log="$TMP_ROOT/ronda-edit.log"
: > "$edit_log"
run_expect_status "ronda_stale_label_refused" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS=$'ready-for-regression\nready-for-human-review' MOCK_EDIT_LOG="$edit_log" \
  MOCK_THREADS_GRAPHQL="$(threads_payload "$ronda_node")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --repo-root "$REPO_ROOT" >/dev/null
run_test "ronda_stale_label_removed" "true" "$(grep -Fq -- '--remove-label ready-for-human-review' "$edit_log" && echo true || echo false)"
edit_log="$TMP_ROOT/ronda-error-edit.log"
: > "$edit_log"
run_expect_status "ronda_missing_evidence_stale_label_refused" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_THREAD_FAILURE=1 MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS=$'ready-for-regression\nready-for-human-review' MOCK_EDIT_LOG="$edit_log" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --repo-root "$REPO_ROOT" >/dev/null
run_test "ronda_missing_evidence_stale_label_removed" "true" "$(grep -Fq -- '--remove-label ready-for-human-review' "$edit_log" && echo true || echo false)"
# Even when Step 7 was skipped, a current Ronda finding remains blocking.
NO_PLATFORM_EVIDENCE="$TMP_ROOT/no-platform.env"
cat > "$NO_PLATFORM_EVIDENCE" <<EOF
POST_CLEAN_RECHECK=0
POST_CLEAN_RECHECK_SKIP_REASON=no_thread_posting_platforms
POST_CLEAN_HEAD_SHA=$HEAD_SHA
LOCAL_AI_CONFIGURED=0
REVIEWER_LOOP_SKIPPED_NO_PLATFORMS=true
EOF
run_expect_status "no_platform_ronda_blocks" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" MOCK_THREADS_GRAPHQL="$(threads_payload "$ronda_node")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$NO_PLATFORM_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
cleared_node="$(printf '%s' "$ronda_node" | jq -c '.isResolved=true')"
run_expect_status "no_platform_ronda_resolved_passes" 0 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" MOCK_THREADS_GRAPHQL="$(threads_payload "$cleared_node")" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$NO_PLATFORM_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null
run_expect_status "thread_evidence_other_head_fails_closed" 4 \
  env MOCK_HEAD_SHA="$HEAD_SHA" MOCK_THREAD_HEAD="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" MOCK_CHECK_RUN_PAGES="$GREEN_CHECKS_PAGE" MOCK_COMMENTS_JSON="$CLEAN_COMMENTS" MOCK_LABELS="ready-for-regression" \
  bash "$HELPER" 42 --branch feature/test --repo owner/repo --evidence-file "$SUCCESS_EVIDENCE" --no-label-mutation --repo-root "$REPO_ROOT" >/dev/null

echo ""
echo "${PASS_COUNT} passed, ${FAIL_COUNT} failed"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
