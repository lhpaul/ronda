#!/usr/bin/env bash
# shellcheck shell=bash
# The MOCK_* variables are read by the sourced readiness fixture, which also
# defines the fixtures and counters used here.
# shellcheck disable=SC2034,SC2154
# test-readiness-check-exception.sh - human check exceptions for the
# readiness-label gate (#197).
# covers: scripts/development-workflow/apply-readiness-labels.sh
# covers: scripts/development-workflow/workflow-lib.sh
# covers: scripts/development-workflow/run-epic-audit-trail.sh
# covers: docs/workflow/development-workflow/protocols/93-automated-reviewer-loop-protocol.md
# duration: 60
#
# A failing non-reviewer check refuses readiness (ci-failing) unless a human
# with write access accepted exactly that check for exactly the current head
# with a readiness-check-exception:v1 marker. Every case that is not exactly
# that must stay fail-closed: another head, another check, a bot, an author
# without permission, a quoted marker, an unreadable comment read.

# shellcheck source=scripts/development-workflow/tests/lib/readiness-label-fixture.sh
source "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib/readiness-label-fixture.sh"

# Permission reads: wrap the fixture's temporary gh stub (the fixture file is
# not changed) so a login can answer like the real API does for a
# non-collaborator (HTTP 404 on stderr) or fail for another reason (HTTP 502).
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
    # Comment-read failure modes for the exception library (#197): a read
    # that fails, or one that succeeds with empty output.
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

# PR state: two red CI checks ("Ronda review", "Ronda dogfood") plus a green
# one, on a full 40-hex head. The ready-phase reviewer (bugbot) is clean.
_ci_state() {
  # $1 = conclusion of "Ronda review", $2 = conclusion of "Ronda dogfood"
  printf '{"headRefOid":"%s","headRefName":"%s","baseRefOid":"%s","labels":[],"statusCheckRollup":[{"__typename":"CheckRun","name":"Ronda review","workflowName":"Ronda","status":"COMPLETED","conclusion":"%s"},{"__typename":"CheckRun","name":"Ronda dogfood","workflowName":"Ronda","status":"COMPLETED","conclusion":"%s"},{"__typename":"CheckRun","name":"ShellCheck","workflowName":"ShellCheck","status":"COMPLETED","conclusion":"SUCCESS"}]}' \
    "$H40" "$_BRANCH" "$BASE_SHA" "$1" "$2"
}

# _exception <login> <user-type> <head> <checks-json> [by] [prefix]
_exception() {
  local login="$1" type="$2" head="$3" checks="$4" by="${5:-}" prefix="${6:-}"
  local by_field=""
  [ -z "$by" ] || by_field=",\"by\":\"$by\""
  jq -cn --arg login "$login" --arg type "$type" --arg prefix "$prefix" \
    --arg marker "<!-- readiness-check-exception:v1 {\"head\":\"$head\",\"checks\":$checks,\"reason\":\"Accepted: changes too large for the review model\"$by_field} -->" \
    '{id: 9001, html_url: "https://github.com/acme/widgets/pull/42#issuecomment-9001",
      created_at: "2026-01-03T00:00:00Z", user: {login: $login, type: $type},
      body: ($prefix + $marker + "\nFree text after the marker.")}'
}

MOCK_CHECK_RUNS="$_bugbot_ok"
MOCK_COMMENTS='[]'
MOCK_REVIEWS='[]'
MOCK_PERMS='maintainer=admin writer=write reader=read'
BOTH='["Ronda review","Ronda dogfood"]'

echo "=== Area 1: a valid exception for the current head covers the red checks ==="

MOCK_PR_JSON="$(_ci_state FAILURE FAILURE)"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
result="$(run_helper)"
run_test "covered_exit" "0" "${result%%|*}"
run_test "covered_result" "labeled" "$(field "$result" RESULT)"
run_test "covered_reason" "gate-passed" "$(field "$result" REASON)"
run_test "covered_failing_count_still_reported" "2" "$(field "$result" FAILING_CHECK_COUNT)"
run_test "covered_status" "covered" "$(field "$result" CHECK_EXCEPTION_STATUS)"
run_test "covered_count" "2" "$(field "$result" EXCEPTED_CHECK_COUNT)"
run_test "covered_names" "Ronda dogfood,Ronda review" "$(field "$result" EXCEPTED_CHECKS)"
run_test "covered_json_by" "maintainer" "$(field "$result" CHECK_EXCEPTIONS_JSON | jq -r '.[0].by')"
run_test "covered_json_head" "$H40" "$(field "$result" CHECK_EXCEPTIONS_JSON | jq -r '.[0].head')"
run_test "covered_json_comment" "https://github.com/acme/widgets/pull/42#issuecomment-9001" "$(field "$result" CHECK_EXCEPTIONS_JSON | jq -r '.[0].comment_url')"
run_test "covered_applies_label" "1" "$(grep -c 'add-label ready-for-human-review' "$_LABEL_LOG" || true)"

# Write permission is enough, and a matching optional "by" is accepted.
MOCK_ISSUE_COMMENTS="[$(_exception writer User "$H40" "$BOTH" writer)]"
result="$(run_helper)"
run_test "write_permission_with_by_labels" "labeled" "$(field "$result" RESULT)"

# Two humans, each accepting one check, together cover both.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '["Ronda review"]'),$(_exception writer User "$H40" '["Ronda dogfood"]' | jq -c '.id = 9002')]"
result="$(run_helper)"
run_test "split_exceptions_cover_both" "labeled" "$(field "$result" RESULT)"
run_test "split_exceptions_both_recorded" "2" "$(field "$result" CHECK_EXCEPTIONS_JSON | jq 'length')"

# --dry-run reports the same exception and mutates nothing.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
MOCK_DRY_RUN="true"
result="$(run_helper)"
MOCK_DRY_RUN="false"
run_test "dry_run_would_label" "would-label" "$(field "$result" RESULT)"
run_test "dry_run_status" "covered" "$(field "$result" CHECK_EXCEPTION_STATUS)"
run_test "dry_run_no_edit" "0" "$(edit_count)"

# ready-for-regression uses the same gate.
MOCK_LABEL="ready-for-regression"
result="$(run_helper)"
MOCK_LABEL="ready-for-human-review"
run_test "regression_label_covered" "labeled" "$(field "$result" RESULT)"

echo ""
echo "=== Area 2: anything else stays fail-closed ==="

_expect_refused() {
  local name="$1" status="$2"
  result="$(run_helper)"
  run_test "${name}_exit" "1" "${result%%|*}"
  run_test "${name}_reason" "ci-failing" "$(field "$result" REASON)"
  run_test "${name}_status" "$status" "$(field "$result" CHECK_EXCEPTION_STATUS)"
  run_test "${name}_no_label" "0" "$(grep -c 'add-label ready-for-human-review' "$_LABEL_LOG" || true)"
}

MOCK_PR_JSON="$(_ci_state FAILURE FAILURE)"
MOCK_ISSUE_COMMENTS='[]'
_expect_refused no_exception none

# A push voids the exception: it names the previous head.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$OTHER40" "$BOTH")]"
_expect_refused other_head none

# A short or uppercase head never matches.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "${H40:0:12}" "$BOTH")]"
_expect_refused short_head none

# Another check: only one of the two red checks is named.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '["Ronda review"]')]"
_expect_refused other_check partial
run_test "other_check_names_only_covered" "Ronda review" "$(field "$result" EXCEPTED_CHECKS)"

# Names are exact: no prefix or case-insensitive match.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '["Ronda","ronda review","Ronda dogfood"]')]"
_expect_refused inexact_name partial

# An empty checks list or a non-string entry is not a valid exception.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '[]')]"
_expect_refused empty_checks none
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '["Ronda review",7,"Ronda dogfood"]')]"
_expect_refused non_string_check none

# A blank reason is not a valid exception.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH" | jq -c '.body |= sub("Accepted: changes too large for the review model"; "  ")')]"
_expect_refused blank_reason none

# Author permission: read access, no access, and a bot are all ignored.
MOCK_ISSUE_COMMENTS="[$(_exception reader User "$H40" "$BOTH")]"
_expect_refused read_permission none
MOCK_ISSUE_COMMENTS="[$(_exception outsider User "$H40" "$BOTH")]"
_expect_refused no_permission none

# A non-collaborator (404) is only dropped: a valid exception still counts.
MOCK_ISSUE_COMMENTS="[$(_exception outsider User "$H40" "$BOTH"),$(_exception maintainer User "$H40" "$BOTH" | jq -c '.id = 9003')]"
result="$(run_helper)"
run_test "non_collaborator_does_not_block_valid_exception" "labeled" "$(field "$result" RESULT)"

# Any other failed permission read fails closed, even when another author's
# valid exception would cover every red check.
export MOCK_PERM_FAIL_LOGINS='writer'
MOCK_ISSUE_COMMENTS="[$(_exception writer User "$H40" "$BOTH"),$(_exception maintainer User "$H40" "$BOTH" | jq -c '.id = 9004')]"
_expect_refused permission_read_failure unreadable
export MOCK_PERM_FAIL_LOGINS=''
MOCK_PERMS='maintainer=admin writer=write reader=read github-actions[bot]=admin'
MOCK_ISSUE_COMMENTS="[$(_exception 'github-actions[bot]' Bot "$H40" "$BOTH")]"
_expect_refused bot_author none
MOCK_PERMS='maintainer=admin writer=write reader=read'

# "by" naming someone else is rejected.
MOCK_ISSUE_COMMENTS="[$(_exception writer User "$H40" "$BOTH" maintainer)]"
_expect_refused by_mismatch none

# The marker must open the comment: a quote of it does not count.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH" '' 'Summary quoting the marker: ')]"
_expect_refused quoted_marker none

# Not even leading blank lines may precede it: the marker is the first line.
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH" '' $'\n\n')]"
_expect_refused marker_after_blank_lines none

# An unreadable comment read covers nothing.
MOCK_ISSUE_COMMENTS='[{"broken"'
_expect_refused unreadable_comments unreadable
export MOCK_EXC_COMMENTS_MODE=fail
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
_expect_refused failed_comment_read unreadable
export MOCK_EXC_COMMENTS_MODE=empty
_expect_refused empty_comment_read none
export MOCK_EXC_COMMENTS_MODE=''

# A pending check is never excepted; ready-for-human-review still refuses it.
MOCK_PR_JSON="$(_ci_state FAILURE FAILURE | jq -c '.statusCheckRollup[2] |= (.status = "IN_PROGRESS" | .conclusion = null)')"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
result="$(run_helper)"
run_test "pending_not_excepted" "ci-pending" "$(field "$result" REASON)"

# Green CI reports no exception fields at all.
MOCK_PR_JSON="$(_ci_state SUCCESS SUCCESS)"
result="$(run_helper)"
run_test "green_ci_labels" "labeled" "$(field "$result" RESULT)"
run_test "green_ci_no_exception_fields" "0" "$(printf '%s\n' "${result#*|}" | grep -c '^\(CHECK_EXCEPTION_STATUS\|EXCEPTED_CHECK\|CHECK_EXCEPTIONS_JSON\)' || true)"
run_test "green_ci_no_comment_read" "0" "$(call_count 'issues/42/comments' | head -1)"

echo ""
echo "=== Area 3: the final pre-apply revalidation re-checks the exception ==="

# A check that turns red after the first read and is not named refuses.
MOCK_PR_JSON="$(_ci_state FAILURE SUCCESS)"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" '["Ronda review"]')]"
MOCK_REVALIDATE_PR_JSON="$(_ci_state FAILURE FAILURE)"
result="$(run_helper)"
run_test "revalidation_new_red_check_refuses" "reviewer-state-changed" "$(field "$result" REASON)"
run_test "revalidation_new_red_check_no_label" "0" "$(grep -c 'add-label ready-for-human-review' "$_LABEL_LOG" || true)"

# The excepted check went green on re-read: label applies, no exception claimed.
MOCK_REVALIDATE_PR_JSON="$(_ci_state SUCCESS SUCCESS)"
result="$(run_helper)"
run_test "revalidation_green_labels" "labeled" "$(field "$result" RESULT)"
run_test "revalidation_green_drops_exception" "" "$(field "$result" CHECK_EXCEPTION_STATUS)"
MOCK_REVALIDATE_PR_JSON=''

# The exception read happens before the final head check, which stays the
# last API call before the mutation.
MOCK_PR_JSON="$(_ci_state FAILURE FAILURE)"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
result="$(run_helper)"
run_test "order_head_check_precedes_edit" "head
edit" "$(order_log | grep -E '^(head|edit|issue-comments)$' | tail -2)"

# A push between the read and the mutation still refuses.
MOCK_FINAL_REVALIDATE_HEAD="$OTHER40"
result="$(run_helper)"
MOCK_FINAL_REVALIDATE_HEAD=''
run_test "push_before_apply_refuses" "head-changed-before-apply" "$(field "$result" REASON)"

echo ""
echo "=== Area 4: library helpers and the disposition ledger ==="

cover="$(workflow_readiness_check_exception_cover '["Ronda review",""]' '[{"checks":["Ronda review",""]}]')"
run_test "cover_empty_name_never_covered" '{"covered":["Ronda review"],"uncovered":[""]}' "$(printf '%s' "$cover" | jq -c '{covered, uncovered}')"
cover="$(workflow_readiness_check_exception_cover '["Ronda review"]' '[{"checks":["Ronda"]}]')"
run_test "cover_prefix_is_not_a_match" '{"covered":[],"uncovered":["Ronda review"]}' "$(printf '%s' "$cover" | jq -c '{covered, uncovered}')"

# The library refuses a non-40-hex head even when a marker names that head.
_lib_exceptions() {
  PATH="$_BIN:$PATH" MOCK_ISSUE_COMMENTS="$MOCK_ISSUE_COMMENTS" MOCK_PERMS="$MOCK_PERMS" \
    MOCK_CALL_LOG="$_CALL_LOG" MOCK_TMP_ROOT="$TMP_ROOT" \
    workflow_readiness_check_exceptions_json acme/widgets 42 "$1"
}
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
run_test "lib_accepts_hex_head" "1" "$(_lib_exceptions "$H40" | jq 'length')"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "${H40:0:12}" "$BOTH")]"
run_test "lib_rejects_non_hex_head" "1" "$(_lib_exceptions "${H40:0:12}" >/dev/null 2>&1; echo $?)"

# jq and read failures fail closed (#197, PR-Agent follow-up). Malformed
# comment JSON is also covered end to end by unreadable_comments above.
MOCK_ISSUE_COMMENTS='[{"broken"'
run_test "lib_malformed_comments_fails" "1" "$(_lib_exceptions "$H40" >/dev/null 2>&1; echo $?)"
MOCK_ISSUE_COMMENTS="[$(_exception maintainer User "$H40" "$BOTH")]"
run_test "lib_comment_read_failure_fails" "1" "$(MOCK_EXC_COMMENTS_MODE=fail _lib_exceptions "$H40" >/dev/null 2>&1; echo $?)"
run_test "lib_empty_comment_read_excepts_nothing" "[]" "$(MOCK_EXC_COMMENTS_MODE=empty _lib_exceptions "$H40")"
run_test "cover_malformed_failing_fails" "nonzero" "$(workflow_readiness_check_exception_cover '["Ronda review"' '[]' >/dev/null 2>&1 && echo zero || echo nonzero)"
run_test "cover_malformed_exceptions_fails" "nonzero" "$(workflow_readiness_check_exception_cover '["Ronda review"]' '[{"checks":' >/dev/null 2>&1 && echo zero || echo nonzero)"
run_test "cover_empty_exceptions_covers_nothing" '{"covered":[],"uncovered":["Ronda review"]}' "$(workflow_readiness_check_exception_cover '["Ronda review"]' '' | jq -c '{covered, uncovered}')"

disposition="$TMP_ROOT/disposition.json"
jq -n --arg head "$H40" '{scope_source:"item", item:{number:1,title:"t"},
  pr:{number:42,url:"u",title:"x",base:"develop",head_sha:$head},
  reviewer:{result:"clean"}, risk:{level:"low",reasons:[]},
  merge_authority:{delegated:true}, final_decision:{action:"merge",reason:"ok"},
  advisories:[], verification:{labels:["ready-for-human-review"], ci_result:"excepted",
    check_exceptions:[{head:$head, checks:["Ronda review","Ronda dogfood"], by:"maintainer",
      reason:"Accepted: changes too large", comment_url:"https://github.com/acme/widgets/pull/42#issuecomment-9001"}]}}' >"$disposition"
rendered="$("$REPO_ROOT/scripts/development-workflow/run-epic-audit-trail.sh" render-pr-disposition --input "$disposition")"
run_test "ledger_heading" "1" "$(grep -c '^- Human check exceptions:$' <<<"$rendered" || true)"
run_test "ledger_entry" "1" "$(grep -cF "  - \`Ronda review\`, \`Ronda dogfood\` on head \`$H40\` by \`maintainer\`: Accepted: changes too large" <<<"$rendered" || true)"
jq 'del(.verification.check_exceptions)' "$disposition" >"$disposition.none"
rendered="$("$REPO_ROOT/scripts/development-workflow/run-epic-audit-trail.sh" render-pr-disposition --input "$disposition.none")"
run_test "ledger_no_exceptions_no_heading" "0" "$(grep -c 'Human check exceptions' <<<"$rendered" || true)"

# shellcheck disable=SC2154 # Counters provided by the sourced fixture.
echo "$pass passed, $fail failed"
if [ "$fail" -ne 0 ]; then
  exit 1
fi
