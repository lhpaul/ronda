#!/usr/bin/env bash
# shellcheck shell=bash
# The MOCK_* variables are read by the sourced readiness fixture, which also
# defines the fixtures and counters used here.
# shellcheck disable=SC2034,SC2154
# test-reviewer-waiver.sh - human waiver of a codex-github reviewer that never
# ran, for the readiness-label gate (#193).
# covers: scripts/development-workflow/apply-readiness-labels.sh
# covers: scripts/development-workflow/workflow-lib.sh
# covers: docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md
# duration: 60
#
# A machine-local override can exclude codex, so codex-github never runs while
# CI still requires it (reviewer-check-absent). A human with write access can
# record a waiver for exactly the current head with a reviewer-waiver:v1
# marker. Everything that is not exactly that stays fail-closed.

# shellcheck source=scripts/development-workflow/tests/lib/readiness-label-fixture.sh
source "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib/readiness-label-fixture.sh"

# Permission reads: wrap the fixture's gh stub so a login can answer like the
# real API does for a non-collaborator (HTTP 404) or fail otherwise (HTTP 502).
mv "$_BIN/gh" "$_BIN/gh-fixture"
cat >"$_BIN/gh" <<'WRAP'
#!/usr/bin/env bash
case "$*" in
  *"collaborators/"*"/permission"*)
    _pl="$(printf '%s' "$*" | sed -n 's#.*collaborators/\([^/]*\)/permission.*#\1#p')"
    for _l in ${MOCK_404_LOGINS:-}; do
      [ "$_l" = "$_pl" ] && { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
    done
    for _l in ${MOCK_PERM_FAIL_LOGINS:-}; do
      [ "$_l" = "$_pl" ] && { echo 'gh: Bad Gateway (HTTP 502)' >&2; exit 1; }
    done
    ;;
  *"issues/42/comments"*)
    case "${MOCK_EXC_COMMENTS_MODE:-}" in
      fail) echo 'gh: Bad Gateway (HTTP 502)' >&2; exit 1 ;;
      empty) exit 0 ;;
    esac
    ;;
esac
exec "$(dirname "$0")/gh-fixture" "$@"
WRAP
chmod +x "$_BIN/gh"
export MOCK_404_LOGINS='outsider'
export MOCK_PERM_FAIL_LOGINS=''

H40='aaaa111000000000000000000000000000000000'
OTHER40='bbbb222000000000000000000000000000000000'
# The synthesized occupancy timeline names the 40-character head (round 6).
export MOCK_OCC_HEAD_OID="$H40"

_codex_config="$TMP_ROOT/codex-waiver-config"
mkdir -p "$_codex_config"
printf 'review:\n  on_ready:\n    github:\n      - codex-github\n' >"$_codex_config/workflow.yaml"
_codex_yaml='review:
  on_ready:
    github:
      - codex-github'
MOCK_HEAD_CONFIG="$_codex_yaml"
MOCK_BASE_CONFIG="$_codex_yaml"
MOCK_CHECK_RUNS='{"check_runs":[]}'
MOCK_COMMENTS='[]'
MOCK_REVIEWS='[]'
MOCK_PERMS='maintainer=admin writer=write reader=read'
MOCK_PR_JSON="$(printf '{"headRefOid":"%s","headRefName":"%s","baseRefOid":"%s","labels":[],"statusCheckRollup":[]}' "$H40" "$_BRANCH" "$BASE_SHA")"

# _waiver <login> <user-type> <head> [platform] [by] [prefix]
_waiver() {
  local login="$1" type="$2" head="$3" platform="${4:-codex-github}" by="${5:-}" prefix="${6:-}"
  local by_field=""
  [ -z "$by" ] || by_field=",\"by\":\"$by\""
  jq -cn --arg login "$login" --arg type "$type" --arg prefix "$prefix" \
    --arg marker "<!-- reviewer-waiver:v1 {\"platform\":\"$platform\",\"head\":\"$head\",\"reason\":\"Local override excludes codex; claude approved\"$by_field} -->" \
    '{id: 9101, html_url: "https://github.com/acme/widgets/pull/42#issuecomment-9101",
      created_at: "2026-01-03T00:00:00Z", user: {login: $login, type: $type},
      body: ($prefix + $marker + "\nFree text after the marker.")}'
}

_labels() { grep -c 'add-label ready-for-human-review' "$_LABEL_LOG" || true; }

_expect_refused() {
  local name="$1" reason="${2:-reviewer-check-absent}"
  result="$(run_helper_platform "$_codex_config")"
  run_test "${name}_exit" "1" "${result%%|*}"
  run_test "${name}_reason" "$reason" "$(field "$result" REASON)"
  run_test "${name}_no_waiver_field" "" "$(field "$result" REVIEWER_WAIVER_PLATFORM)"
  # The refusal must not leak any waiver evidence: no waived report, no waiver JSON.
  run_test "${name}_no_waiver_json" "" "$(field "$result" REVIEWER_WAIVER_JSON)"
  run_test "${name}_report_not_waived" "0" "$(field "$result" REVIEWER_REPORT | grep -c ':waived' || true)"
  run_test "${name}_no_label" "0" "$(_labels)"
}

echo "=== Area 1: a valid waiver for the current head stands in for codex-github ==="

MOCK_ISSUE_COMMENTS='[]'
_expect_refused no_waiver

MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
result="$(run_helper_platform "$_codex_config")"
run_test "waived_exit" "0" "${result%%|*}"
run_test "waived_result" "labeled" "$(field "$result" RESULT)"
run_test "waived_reason" "gate-passed" "$(field "$result" REASON)"
run_test "waived_report" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"
run_test "waived_platform" "codex-github" "$(field "$result" REVIEWER_WAIVER_PLATFORM)"
run_test "waived_json_by" "maintainer" "$(field "$result" REVIEWER_WAIVER_JSON | jq -r '.by')"
run_test "waived_json_head" "$H40" "$(field "$result" REVIEWER_WAIVER_JSON | jq -r '.head')"
run_test "waived_json_comment" "https://github.com/acme/widgets/pull/42#issuecomment-9101" "$(field "$result" REVIEWER_WAIVER_JSON | jq -r '.comment_url')"
run_test "waived_applies_label" "1" "$(_labels)"

MOCK_ISSUE_COMMENTS="[$(_waiver writer User "$H40" codex-github writer)]"
result="$(run_helper_platform "$_codex_config")"
run_test "write_permission_with_by_labels" "labeled" "$(field "$result" RESULT)"

MOCK_LABEL="ready-for-regression"
result="$(run_helper_platform "$_codex_config")"
MOCK_LABEL="ready-for-human-review"
run_test "regression_label_waived" "labeled" "$(field "$result" RESULT)"

echo ""
echo "=== Area 2: anything else stays fail-closed ==="

MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$OTHER40")]"
_expect_refused other_head
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40" claude-code-action)]"
_expect_refused other_platform
MOCK_ISSUE_COMMENTS="[$(_waiver 'chatgpt-codex-connector[bot]' Bot "$H40")]"
_expect_refused bot_author
# A bot-typed author with write permission is still not a waiver author: only
# the comment user-type check refuses it (#193 round 3).
_bot_perm_saved="$MOCK_PERMS"
MOCK_PERMS="$MOCK_PERMS botwriter=write"
MOCK_ISSUE_COMMENTS="[$(_waiver botwriter Bot "$H40")]"
_expect_refused bot_type_with_write_not_waived
MOCK_PERMS="$_bot_perm_saved"
MOCK_ISSUE_COMMENTS="[$(_waiver reader User "$H40")]"
_expect_refused read_only_author
MOCK_ISSUE_COMMENTS="[$(_waiver outsider User "$H40")]"
_expect_refused non_collaborator
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40" codex-github writer)]"
_expect_refused by_mismatch
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40" codex-github '' 'Quoting an old note:\n')]"
_expect_refused marker_not_first_line
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40" | jq -c '.body |= sub("Local override excludes codex; claude approved"; "   ")')]"
_expect_refused blank_reason

# A permission read that fails for any reason but 404 withholds the waiver,
# even when another author's valid waiver exists.
MOCK_PERM_FAIL_LOGINS='writer'
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40"),$(_waiver writer User "$H40" | jq -c '.id = 9102 | .created_at = "2026-01-04T00:00:00Z"')]"
_expect_refused permission_read_fails
MOCK_PERM_FAIL_LOGINS=''

# An unreadable or empty comment read keeps the refusal.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_EXC_COMMENTS_MODE=empty
_expect_refused empty_comment_read
export MOCK_EXC_COMMENTS_MODE=''

# A blocking verdict on the head is never waived: the waiver only stands in
# for a reviewer that never ran.
MOCK_REVIEWS='[{"id":77,"user":{"login":"chatgpt-codex-connector[bot]"},"commit_id":"'"$H40"'","state":"CHANGES_REQUESTED","body":"","submitted_at":"2026-01-02T00:00:00Z"}]'
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"PullRequestReview","databaseId":77},{"__typename":"IssueComment","databaseId":9101}]'
_expect_refused blocking_review_not_waived blocking-findings
export MOCK_OCC_TIMELINE=''
MOCK_REVIEWS='[]'

# Codex P1 (#193 PR #200): a waiver covers a reviewer that never ran, not
# findings it already left. With a DISMISSED review (no qualifying current-head
# review) and open Codex findings, the waiver must not hide them.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
MOCK_REVIEWS='[{"id":78,"user":{"login":"chatgpt-codex-connector[bot]"},"commit_id":"'"$H40"'","state":"DISMISSED","body":"","submitted_at":"2026-01-02T00:00:00Z"}]'
_codex_thread() { # <resolved> <outdated> <author> <body>
  printf '[{"isResolved":%s,"isOutdated":%s,"comments":{"nodes":[{"author":{"login":"%s"},"body":"%s"}]}}]' "$1" "$2" "$3" "$4"
}
export MOCK_REVIEW_THREADS
MOCK_REVIEW_THREADS="$(_codex_thread false false 'chatgpt-codex-connector' 'P1 finding')"
_expect_refused waiver_unresolved_thread_still_blocks blocking-findings
# Positive controls: resolved, outdated, addressed, or foreign threads do not block.
MOCK_REVIEW_THREADS="$(_codex_thread true false 'chatgpt-codex-connector' 'P1 finding')"
result="$(run_helper_platform "$_codex_config")"
run_test "waiver_resolved_thread_waived" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"
MOCK_REVIEW_THREADS="$(_codex_thread false true 'chatgpt-codex-connector' 'P1 finding')"
result="$(run_helper_platform "$_codex_config")"
run_test "waiver_outdated_thread_waived" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"
MOCK_REVIEW_THREADS="$(_codex_thread false false 'someone-else' 'P1 finding')"
result="$(run_helper_platform "$_codex_config")"
run_test "waiver_foreign_thread_waived" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"
MOCK_REVIEW_THREADS='[]'
# An unresolved-thread read that fails escalates; it never grants the waiver.
export MOCK_REVIEW_THREADS_EXIT=1
result="$(run_helper_platform "$_codex_config")"
run_test "waiver_thread_read_fails_exit" "2" "${result%%|*}"
run_test "waiver_thread_read_fails_no_label" "0" "$(_labels)"
export MOCK_REVIEW_THREADS_EXIT=0
# An inline finding on this head blocks even with no thread record.
MOCK_COMMENTS='[{"id":501,"user":{"login":"chatgpt-codex-connector[bot]"},"commit_id":"'"$H40"'","created_at":"2026-01-02T00:00:00Z","body":"P1 inline finding"}]'
_expect_refused waiver_inline_finding_still_blocks blocking-findings
MOCK_COMMENTS='[]'
MOCK_REVIEWS='[]'

# An unavailability notice from the bot is never waived either.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40"),{\"id\":9200,\"user\":{\"login\":\"chatgpt-codex-connector[bot]\",\"type\":\"Bot\"},\"created_at\":\"2026-01-02T00:00:00Z\",\"body\":\"You have reached your Codex usage limits for code reviews.\"}]"
_expect_refused unavailability_not_waived reviewer-unavailable

# A usage-limit notice posted while an EARLIER head was the PR head does not
# block the current head: GitHub's timeline shows it before the current head's
# commit node, so it is outside the current occupancy (#193 round 2).
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40"),{\"id\":9201,\"user\":{\"login\":\"chatgpt-codex-connector[bot]\",\"type\":\"Bot\"},\"created_at\":\"2026-01-02T00:00:00Z\",\"body\":\"You have reached your Codex usage limits for code reviews.\"}]"
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$OTHER40"'"}},{"__typename":"IssueComment","databaseId":9201},{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment","databaseId":9101}]'
result="$(run_helper_platform "$_codex_config")"
run_test "stale_notice_earlier_head_exit" "0" "${result%%|*}"
run_test "stale_notice_earlier_head_waived" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"

# The same notice posted during the current occupancy still refuses.
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$OTHER40"'"}},{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment","databaseId":9101},{"__typename":"IssueComment","databaseId":9201}]'
_expect_refused current_occupancy_notice_not_waived reviewer-unavailable

# No head transition recorded for the current head: every notice counts (the
# unbounded fallback), so a notice on the timeline blocks the waiver.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40"),{\"id\":9202,\"user\":{\"login\":\"chatgpt-codex-connector[bot]\",\"type\":\"Bot\"},\"created_at\":\"2026-01-02T00:00:00Z\",\"body\":\"You have reached your Codex usage limits for code reviews.\"}]"
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$OTHER40"'"}},{"__typename":"IssueComment","databaseId":9202},{"__typename":"IssueComment","databaseId":9101}]'
_expect_refused no_transition_notice_not_waived reviewer-unavailable
export MOCK_OCC_TIMELINE=''

# An unreadable occupancy timeline escalates fail-closed: no waiver, no label.
export MOCK_OCC_TIMELINE=''
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_OCC_TIMELINE_EXIT=1
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_read_fails_not_waived_exit" "2" "${result%%|*}"
run_test "timeline_read_fails_reason" "codex-occupancy-timeline-fetch-failed" "$(field "$result" REASON)"
run_test "timeline_read_fails_no_waiver_field" "" "$(field "$result" REVIEWER_WAIVER_PLATFORM)"
run_test "timeline_read_fails_no_label" "0" "$(_labels)"
export MOCK_OCC_TIMELINE_EXIT=0

# A GraphQL error or a null pullRequest is an UNREADABLE timeline, never an empty
# one: it escalates fail-closed, with no waiver and no label (#193 round 5).
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_OCC_TIMELINE_RAW='[{"errors":[{"message":"Something went wrong"}],"data":{"repository":{"pullRequest":null}}}]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_graphql_error_exit" "2" "${result%%|*}"
run_test "timeline_graphql_error_reason" "codex-occupancy-timeline-parse-failed" "$(field "$result" REASON)"
run_test "timeline_graphql_error_no_waiver_field" "" "$(field "$result" REVIEWER_WAIVER_PLATFORM)"
run_test "timeline_graphql_error_no_label" "0" "$(_labels)"
export MOCK_OCC_TIMELINE_RAW='[{"data":{"repository":{"pullRequest":null}}}]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_null_pullrequest_exit" "2" "${result%%|*}"
run_test "timeline_null_pullrequest_no_label" "0" "$(_labels)"
# Each shape-guard disjunct has its own case (#193 round 6): GraphQL errors with a
# readable pullRequest, a non-array node list, and an empty page list.
export MOCK_OCC_TIMELINE_RAW='[{"errors":[{"message":"partial"}],"data":{"repository":{"pullRequest":{"timelineItems":{"nodes":[{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment","databaseId":9101}]}}}}}]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_errors_readable_exit" "2" "${result%%|*}"
run_test "timeline_errors_readable_no_label" "0" "$(_labels)"
export MOCK_OCC_TIMELINE_RAW='[{"data":{"repository":{"pullRequest":{"timelineItems":{"nodes":"oops"}}}}}]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_nodes_not_array_exit" "2" "${result%%|*}"
run_test "timeline_nodes_not_array_no_label" "0" "$(_labels)"
export MOCK_OCC_TIMELINE_RAW='[]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_empty_pages_exit" "2" "${result%%|*}"
run_test "timeline_empty_pages_no_label" "0" "$(_labels)"
unset MOCK_OCC_TIMELINE_RAW
# A waiver recorded during an EARLIER occupancy of the same head does not survive
# A -> B -> A (#193 round 6): its comment sits before the last A transition.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment","databaseId":9101},{"__typename":"PullRequestCommit","commit":{"oid":"'"$OTHER40"'"}},{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}}]'
_expect_refused waiver_from_earlier_occupancy_not_waived
# Positive control: the same waiver, recorded inside the current occupancy, stands.
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$OTHER40"'"}},{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment","databaseId":9101}]'
result="$(run_helper_platform "$_codex_config")"
run_test "waiver_current_occupancy_exit" "0" "${result%%|*}"
run_test "waiver_current_occupancy_waived" "codex-github:waived" "$(field "$result" REVIEWER_REPORT)"
export MOCK_OCC_TIMELINE=''
unset MOCK_OCC_TIMELINE_RAW

# A timeline comment node without a databaseId escalates; it never defaults to 0.
MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
export MOCK_OCC_TIMELINE='[{"__typename":"PullRequestCommit","commit":{"oid":"'"$H40"'"}},{"__typename":"IssueComment"}]'
result="$(run_helper_platform "$_codex_config")"
run_test "timeline_comment_without_id_exit" "2" "${result%%|*}"
run_test "timeline_comment_without_id_no_waiver_field" "" "$(field "$result" REVIEWER_WAIVER_PLATFORM)"
run_test "timeline_comment_without_id_no_label" "0" "$(_labels)"
export MOCK_OCC_TIMELINE=''

echo ""
echo "=== Area 3: the library rejects unsupported input ==="

MOCK_ISSUE_COMMENTS="[$(_waiver maintainer User "$H40")]"
_lib() {
  PATH="$_BIN:$PATH" MOCK_ISSUE_COMMENTS="$MOCK_ISSUE_COMMENTS" MOCK_PERMS="$MOCK_PERMS" \
    MOCK_CALL_LOG="$_CALL_LOG" MOCK_TMP_ROOT="$TMP_ROOT" \
    workflow_reviewer_waiver_json "$@"
}
_rc=0; _lib acme/widgets 42 "$H40" codex-github >/dev/null || _rc=$?; run_test "lib_valid_rc" "0" "$_rc"
_rc=0; _lib acme/widgets 42 "$H40" local-ai-reviewer >/dev/null || _rc=$?; run_test "lib_other_platform_rc" "1" "$_rc"
_rc=0; _lib acme/widgets 42 "abc123" codex-github >/dev/null || _rc=$?; run_test "lib_short_head_rc" "1" "$_rc"
_rc=0; _lib acme/widgets abc "$H40" codex-github >/dev/null || _rc=$?; run_test "lib_bad_pr_rc" "1" "$_rc"

echo ""
echo "=== Area 4: waiver_in_current_occupancy fails closed on every branch ==="

# Callers only test truthiness, so any non-zero status (jq's own codes included)
# is normalized to 1. The function is defined in the script under test, which is not sourceable, so
# load only its definition from the file. A missing definition fails every case.
_fn_src="$(awk '/^waiver_in_current_occupancy\(\) \{/{p=1} p{print} p&&/^\}/{exit}' "$REPO_ROOT/scripts/development-workflow/apply-readiness-labels.sh" 2>/dev/null || true)"
[ -n "$_fn_src" ] || _fn_src='waiver_in_current_occupancy() { return 2; }'
eval "$_fn_src"

_occ() { # <boundary_found> <occupancy_ids_json> <waiver_json>
  local _r=0
  _occupancy_boundary_found="$1" _occupancy_out="$2" waiver_in_current_occupancy "$3" || _r=1
  printf '%s' "$_r"
}
_W='{"comment_id":9101,"head":"x"}'
run_test "occ_in_set_true" "0" "$(_occ 1 '[9100,9101]' "$_W")"
run_test "occ_not_in_set_false" "1" "$(_occ 1 '[9100]' "$_W")"
run_test "occ_empty_set_false" "1" "$(_occ 1 '[]' "$_W")"
run_test "occ_no_boundary_false" "1" "$(_occ 0 '[9101]' "$_W")"
run_test "occ_boundary_unset_false" "1" "$(_r=0; unset _occupancy_boundary_found; _occupancy_out='[9101]' waiver_in_current_occupancy "$_W" || _r=1; printf '%s' "$_r")"
run_test "occ_null_comment_id_false" "1" "$(_occ 1 '[9101]' '{"comment_id":null}')"
run_test "occ_missing_comment_id_false" "1" "$(_occ 1 '[9101]' '{"head":"x"}')"
run_test "occ_missing_comment_id_not_defaulted" "1" "$(_occ 1 '[0]' '{"head":"x"}')"
run_test "occ_zero_comment_id_not_defaulted" "1" "$(_occ 1 '[]' '{"comment_id":0}')"
run_test "occ_unreadable_waiver_json_false" "1" "$(_occ 1 '[9101]' 'not json')"
run_test "occ_unreadable_set_false" "1" "$(_occ 1 'not json' "$_W")"
run_test "occ_empty_waiver_false" "1" "$(_occ 1 '[9101]' '')"

# shellcheck disable=SC2154 # Counters provided by the sourced fixture.
echo "$pass passed, $fail failed"
if [ "$fail" -ne 0 ]; then
  exit 1
fi
