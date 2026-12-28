#!/usr/bin/env bash
# test-protocol-91-readiness-checklist.sh - Step 8a/8a.1 executable-snippet regression coverage.
#
# Step 8a Checks 0-4 live in pr-label-readiness-checklist.sh; protocol 91 keeps
# the invocation, exit-code table, infrastructure scan, and Step 8a.1 re-check.
#
# covers: scripts/development-workflow/pr-label-readiness-checklist.sh
# covers: docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
PROTOCOL="$REPO_ROOT/docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md"
CHECKLIST="$REPO_ROOT/scripts/development-workflow/pr-label-readiness-checklist.sh"
THREAD_HELPER="$REPO_ROOT/scripts/development-workflow/ronda-readiness-threads.sh"

PASS_COUNT=0
FAIL_COUNT=0

run_test() {
  local name="$1"
  local expected="$2"
  local actual="$3"

  if [ "$expected" = "$actual" ]; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - expected '$expected', got '$actual'"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

[ -f "$PROTOCOL" ] || { echo "FAIL: protocol 91 not found at $PROTOCOL"; exit 1; }
[ -f "$CHECKLIST" ] || { echo "FAIL: checklist script not found at $CHECKLIST"; exit 1; }

# --- 1. Every embedded GraphQL query is brace-balanced -----------------------
_balance_report="$(python3 - "$PROTOCOL" "$CHECKLIST" "$THREAD_HELPER" <<'PY'
import re
import sys

bad = []
count = 0
pattern = re.compile(r"gh api graphql -f query='(?P<query>[^']*)'")
for path in sys.argv[1:]:
    text = open(path, encoding="utf-8").read()
    helper_pattern = re.compile(r"QUERY = '''(?P<query>.*?)'''", re.DOTALL)
    for match in list(pattern.finditer(text)) + list(helper_pattern.finditer(text)):
        count += 1
        query = match.group("query")
        line = text.count("\n", 0, match.start()) + 1
        depth = 0
        lowest = 0
        for char in query:
            if char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                lowest = min(lowest, depth)
        if depth != 0 or lowest < 0:
            bad.append(f"{path}:{line}: net brace depth {depth}, minimum {lowest}")

if count == 0:
    print("no-graphql-queries-found")
elif bad:
    print("; ".join(bad))
else:
    print(f"balanced:{count}")
PY
)"
run_test "graphql_queries_brace_balanced" "balanced:1" "$_balance_report"

# --- 2. Protocol routes to script; checklist body not duplicated -------------
_invoke_count="$(grep -c 'pr-label-readiness-checklist.sh' "$PROTOCOL" || true)"
run_test "protocol_invokes_checklist_script" "1" "$( [ "$_invoke_count" -ge 1 ] && echo 1 || echo 0 )"

if grep -q 'NORMALIZED_CHECKS_JSON=' "$PROTOCOL"; then
  _inline_ci_dedupe_in_protocol="yes"
else
  _inline_ci_dedupe_in_protocol="no"
fi
run_test "protocol_has_no_inline_ci_dedupe_block" "no" "$_inline_ci_dedupe_in_protocol"

# --- 3. Extracted script normalizes stale duplicate check-runs ---------------
# The dedupe lives in workflow-lib.sh (latest_check_runs_for_sha); the script
# must use it rather than carry its own copy.
if grep -q 'latest_check_runs_for_sha "$REPO" "$HEAD_SHA"' "$CHECKLIST" &&
   ! grep -q '__check_key' "$CHECKLIST"; then
  _dedupes_check_runs="yes"
else
  _dedupes_check_runs="no"
fi
run_test "step_8a_dedupes_check_runs_by_key" "yes" "$_dedupes_check_runs"

# Runnable gates derive owner/repo from TARGET_REPO in the extracted script.
_uses_derived_owner="$(grep -c -- 'ronda-readiness-threads.sh" --repo "\$TARGET_REPO"' "$CHECKLIST" || true)"
run_test "checklist_script_passes_derived_owner_repo" "1" "$_uses_derived_owner"
_derives_repo="$(grep -c "owner, repo = args.repo.split('/')" "$THREAD_HELPER" || true)"
run_test "checklist_script_derives_repo_from_target_repo" "1" "$_derives_repo"

if grep -q 'TARGET_REPO=$(repo_slug)' "$CHECKLIST"; then
  _target_repo_defined="yes"
else
  _target_repo_defined="no"
fi
run_test "target_repo_resolved_in_checklist_script" "yes" "$_target_repo_defined"

# --- 4. The extracted checklist parses as bash --------------------------------
_syntax_error="$(bash -n "$CHECKLIST" 2>&1 || true)"
run_test "step_8a_checklist_parses_as_bash" "" "$_syntax_error"

# --- 4. Planted-violation proof (REVIEW.md) ---------------------------------
# An extra closing brace in a GraphQL query must fail check 1; the real helper
# (checked above as graphql_queries_brace_balanced) is the pass direction.
_PLANT_TMP="$(mktemp -d)"
_PLANT_PROTOCOL="$_PLANT_TMP/protocol-91-planted.md"
cp "$THREAD_HELPER" "$_PLANT_PROTOCOL"
python3 - "$_PLANT_PROTOCOL" <<'PY'
import re
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
pattern = re.compile(r"QUERY = '''(?P<query>.*?)'''", re.DOTALL)
match = pattern.search(text)
if not match:
    raise SystemExit("planted-helper: no graphql query found")
broken = match.group("query") + "}"
text = text[: match.start("query")] + broken + text[match.end("query") :]
open(path, "w", encoding="utf-8").write(text)
PY

_planted_balance="$(python3 - "$_PLANT_PROTOCOL" <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
pattern = re.compile(r"QUERY = '''(?P<query>.*?)'''", re.DOTALL)
bad = []
count = 0
for match in pattern.finditer(text):
    count += 1
    query = match.group("query")
    depth = 0
    lowest = 0
    for char in query:
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            lowest = min(lowest, depth)
    if depth != 0 or lowest < 0:
        bad.append("unbalanced")
if count == 0:
    print("no-graphql-queries-found")
elif bad:
    print("unbalanced")
else:
    print("balanced")
PY
)"
run_test "planted_graphql_extra_brace_fails" "unbalanced" "$_planted_balance"
rm -rf "$_PLANT_TMP"
unset _PLANT_TMP _PLANT_PROTOCOL _planted_balance

# --- 5. Check 0.5 / 0.6 survive a summary larger than the pipe buffer --------
# Issue #2229: `echo "$LOOP_SUMMARY_BODY" | grep -Eiq ...` under pipefail let
# grep -q exit on its first match and close the pipe, so echo died of SIGPIPE
# (141) on an ~87 KB summary and check 0.5 called a clean summary non-clean.
# Execute the shipped check 0.5 block and the check 0.6 skipped-detection
# condition against a ~1 MB summary under `set -euo pipefail`.
_sigpipe_report="$(python3 - "$CHECKLIST" <<'PYTEST'
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

protocol = Path(sys.argv[1]).read_text(encoding="utf-8")
def pipe_fed_sites(text):
    return [n for n, line in enumerate(text.splitlines(), 1)
            if re.search(r'echo\s+"\$LOOP_SUMMARY_BODY"\s*\|', line)]

assert pipe_fed_sites(protocol) == [], ("pipe-fed LOOP_SUMMARY_BODY grep remains", pipe_fed_sites(protocol))
# Planted-violation proof for the static guard: re-introduce the pre-#2229
# check 0.5 pipe on its own line and require the guard to report that line.
_static_plant_line = protocol.splitlines().index(
    next(line for line in protocol.splitlines() if line.startswith("# Check 0.5:"))
) + 2
_static_plant = protocol.splitlines()
_static_plant.insert(_static_plant_line - 1, 'echo "$LOOP_SUMMARY_BODY" | grep -Eiq clean')  # workflow-shell-guard: allow SH006 - deliberate planted violation fixture, never executed
assert pipe_fed_sites("\n".join(_static_plant)) == [_static_plant_line], "static guard missed planted pipe"
print("PASS: static_pipe_guard_planted_violation_detected", file=sys.stderr)
check05 = "# Check 0.5:" + protocol.split("# Check 0.5:", 1)[1].split("# Check 0.6:", 1)[0]
skipped_if = next(
    line for line in protocol.splitlines()
    if line.startswith('if [ "${REVIEWER_LOOP_SKIPPED_NO_PLATFORMS:-false}" = "true" ]')
    and "LOOP_SUMMARY_BODY" in line
)
check06 = skipped_if + "\n  echo SETTLE_SKIPPED\nelse\n  echo SETTLE_APPLIES\nfi\n"
padding = ("x" * 99 + "\n") * 10000  # ~1 MB, far above any pipe buffer
stub = 'gh() { cat "$SUMMARY_FILE"; }\nPR_NUMBER=2229\n'

def run(code, body):
    with tempfile.TemporaryDirectory(prefix="protocol91-sigpipe-") as directory:
        summary = Path(directory) / "summary"
        summary.write_text(body)
        env = dict(os.environ, SUMMARY_FILE=str(summary))
        env.pop("REVIEWER_LOOP_SKIPPED_NO_PLATFORMS", None)
        result = subprocess.run(["bash", "-c", "set -euo pipefail\n" + stub + code],
                                env=env, text=True, capture_output=True)
        return result.returncode, result.stdout

clean = "## Automated Reviewer Loop Summary\nResult: clean\n" + padding
dirty = "## Automated Reviewer Loop Summary\nResult: escalate\n" + padding
skipped = "## Automated Reviewer Loop Summary\nResult: skipped\n" + padding
small = "## Automated Reviewer Loop Summary\nResult: clean\n"

cases = [
    ("check05_large_clean_passes", check05, clean, 0, "clean/skipped"),
    ("check05_small_clean_passes", check05, small, 0, "clean/skipped"),
    ("check05_large_non_clean_blocks", check05, dirty, 7, "not clean/skipped"),
    ("check06_large_skipped_detected", check05 + check06, skipped, 0, "SETTLE_SKIPPED"),
    ("check06_large_clean_applies", check05 + check06, clean, 0, "SETTLE_APPLIES"),
]
for name, code, body, want_rc, want_text in cases:
    rc, out = run(code, body)
    assert rc == want_rc and want_text in out, (name, rc, out[-300:])
    print(f"PASS: {name}", file=sys.stderr)

# Planted-violation proof: restoring the pipe must reproduce the false block.
needle = "<<< \"$LOOP_SUMMARY_BODY\"; then"
assert needle in check05
planted = check05.replace(
    "] && grep -Eiq", '] && echo "$LOOP_SUMMARY_BODY" | grep -Eiq', 1
).replace(" <<< \"$LOOP_SUMMARY_BODY\"; then", "; then", 1)
assert planted != check05
rc, out = run(planted, clean)
assert rc == 7, ("planted pipe did not reproduce SIGPIPE false block", rc, out[-300:])
print("PASS: check05_planted_pipe_reproduces_false_block", file=sys.stderr)
print(f"verified:{len(cases) + 2}")
PYTEST
)"
run_test "check05_check06_large_summary_sigpipe_safe" "verified:7" "$_sigpipe_report"

echo ""
# --- 9. Execute the actual Protocol 91 ready-transition preflight ------------
# Execute the shipped fenced block with isolated loop/ownership/GitHub mocks.
# The loop telemetry is authoritative; a checkout config must not replace it.
_ready_transition_report="$(python3 - "$PROTOCOL" <<'PYTEST'
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

protocol = Path(sys.argv[1]).read_text(encoding="utf-8")
section = protocol.split("<!-- protocol-91-ready-transition:start -->", 1)[1].split(
    "<!-- protocol-91-ready-transition:end -->", 1
)[0]
snippet = re.search(r"```bash\n(.*?)\n```", section, re.S).group(1)
snippet = snippet.replace("PR_NUMBER=<pr_number>", "PR_NUMBER=1864").replace(
    "BRANCH=<branch_name>", "BRANCH=fix/1864-draft-ready-preflight"
)
head = "a" * 40
other = "b" * 40
cases = [
    ("clean", True), ("blocked", False), ("missing", False),
    ("duplicate", True), ("conflicting", False), ("conflicting-first", False), ("malformed", False), ("stale", False),
    ("moved", False), ("missing-mode", False), ("wrong-mode", False),
    ("nonzero", False), ("head-failed", False), ("empty-head", False),
    ("ownership-failed", False), ("skipped-configured", False),
    ("skipped-empty", True), ("skipped-wrong-reason", False),
    ("no-ready", True), ("no-ready-resume", True), ("full-failed", False),
    ("no-ready-unknown-state", False), ("no-ready-blocked", False),
    ("equals-result", False), ("equals-mode", False), ("duplicate-head", False),
    ("missing-ready", False), ("malformed-ready", False), ("duplicate-ready", False),
    ("missing-count", False), ("malformed-count", False), ("duplicate-count", False),
    ("base-ready-checkout-empty", True), ("base-empty-checkout-ready", True),
    ("skipped-empty-no-ready", True), ("no-ready-ownership-changed", False),
    ("hotfix-skip", False), ("release-skip", True), ("fix-release-skip", False),
    ("hotfix-wrong-branch", False), ("hotfix-wrong-pr", False),
    ("hotfix-duplicate-pr", False),
]

def run_case(root, name, code=snippet):
    if name.startswith("hotfix-"):
        code = code.replace("BRANCH=fix/1864-draft-ready-preflight", "BRANCH=hotfix/1864-draft-ready-preflight")
    elif name == "release-skip":
        code = code.replace("BRANCH=fix/1864-draft-ready-preflight", "BRANCH=release/v1.0.0")
    trace = root / "trace"
    trace.write_text("")
    # Deliberately conflicting checkout policy: the loop has already resolved
    # the PR-base policy and is the only source for ready ownership.
    (root / ".ai-dev-workflow.yaml").write_text(
        "review:\n  on_ready:\n    github: " + (
            "[local-ai-reviewer]\n" if name == "base-empty-checkout-ready" else "[]\n"
        )
    )
    env = dict(os.environ, PATH=f"{root / 'bin'}:{os.environ['PATH']}",
               TEST_TRACE=str(trace), TEST_CASE=name)
    result = subprocess.run(["bash", "-c", code], cwd=root, env=env,
                            text=True, capture_output=True)
    return result.returncode, trace.read_text().splitlines(), result.stdout

with tempfile.TemporaryDirectory(prefix="protocol91-ready-") as directory:
    root = Path(directory)
    scripts = root / "scripts/development-workflow"
    scripts.mkdir(parents=True)
    (root / "bin").mkdir()
    files = {
        scripts / "pr-ownership-guard.sh": '''#!/usr/bin/env bash
[[ "$TEST_CASE" != ownership-failed ]] || exit 1
if [[ "$TEST_CASE" == no-ready-ownership-changed ]] && grep -q '^draft$' "$TEST_TRACE"; then exit 1; fi
''',
        root / "bin/gh": f'''#!/usr/bin/env bash
if [[ "$1 $2" == "pr ready" ]]; then
  echo manual-ready >> "$TEST_TRACE"
  exit 0
fi
if [[ " $* " == *" --json isDraft "* ]]; then
  case "$TEST_CASE" in
    no-ready-resume) echo false ;;
    no-ready-unknown-state) echo null ;;
    *) echo true ;;
  esac
  exit 0
fi
if [[ "$TEST_CASE" == head-failed ]]; then exit 1; fi
if [[ "$TEST_CASE" == empty-head ]]; then echo ""; exit 0; fi
if [[ "$TEST_CASE" == moved ]] && grep -q '^draft$' "$TEST_TRACE"; then
  echo {other}
else
  echo {head}
fi
''',
        scripts / "pr-review-loop.sh": f'''#!/usr/bin/env bash
if [[ " $* " != *" --draft-github-only "* ]]; then
  echo full >> "$TEST_TRACE"
  [[ "$TEST_CASE" != full-failed ]]
  exit $?
fi
echo draft >> "$TEST_TRACE"
case "$TEST_CASE" in
  hotfix-*|release-skip|fix-release-skip)
    printf 'RESULT=skipped\\nREASON=release_pr\\n'
    case "$TEST_CASE" in
      hotfix-wrong-pr) echo PR_NUMBER=999 ;;
      hotfix-duplicate-pr) printf 'PR_NUMBER=999\\nPR_NUMBER=1864\\n' ;;
      *) echo PR_NUMBER=1864 ;;
    esac
    if [[ "$TEST_CASE" == hotfix-wrong-branch ]]; then
      echo BRANCH=hotfix/other
    else
      echo "BRANCH=$3"
    fi
    exit 0
    ;;
esac
if [[ "$TEST_CASE" == nonzero ]]; then
  printf 'RESULT=escalate\\nREASON=rate_limited\\nRATE_LIMIT_RESET=1791640778\\n'
  exit 2
fi
case "$TEST_CASE" in
  missing-mode) ;;
  wrong-mode) echo DRAFT_GITHUB_ONLY=0 ;;
  equals-mode) echo DRAFT_GITHUB_ONLY=1=invalid ;;
  *) echo DRAFT_GITHUB_ONLY=1 ;;
esac
case "$TEST_CASE" in
  missing-ready) ;;
  malformed-ready) echo READY_PHASE_ENABLED=1=invalid ;;
  duplicate-ready) printf 'READY_PHASE_ENABLED=0\\nREADY_PHASE_ENABLED=1\\n' ;;
  no-ready*|base-empty-checkout-ready|skipped-empty-no-ready) echo READY_PHASE_ENABLED=0 ;;
  *) echo READY_PHASE_ENABLED=1 ;;
esac
case "$TEST_CASE" in
  missing-count) ;;
  malformed-count) echo PLATFORM_COUNT=one ;;
  duplicate-count) printf 'PLATFORM_COUNT=1\\nPLATFORM_COUNT=1\\n' ;;
  skipped-empty*) echo PLATFORM_COUNT=0 ;;
  *) echo PLATFORM_COUNT=1 ;;
esac
case "$TEST_CASE" in
  blocked|no-ready-blocked) echo RESULT=needs_fixes ;;
  missing) ;;
  duplicate) printf 'RESULT=clean\\nRESULT=clean\\n' ;;
  conflicting) printf 'RESULT=clean\\nRESULT=needs_fixes\\n' ;;
  conflicting-first) printf 'RESULT=needs_fixes\\nRESULT=clean\\n' ;;
  malformed) echo RESULT=clean-extra ;;
  equals-result) echo RESULT=clean=invalid ;;
  skipped-wrong-reason) printf 'RESULT=skipped\\nREASON=unavailable\\n' ;;
  skipped-*) printf 'RESULT=skipped\\nREASON=not_configured\\n' ;;
  *) echo RESULT=clean ;;
esac
if [[ "$TEST_CASE" == stale ]]; then
  echo POST_CLEAN_HEAD_SHA={other}
else
  [[ "$TEST_CASE" != duplicate-head ]] || echo POST_CLEAN_HEAD_SHA={other}
  echo POST_CLEAN_HEAD_SHA={head}
fi
''',
    }
    for path, content in files.items():
        path.write_text(content)
        path.chmod(0o755)
    for name, allowed in cases:
        rc, trace, output = run_case(root, name)
        if name in {"no-ready", "base-empty-checkout-ready", "skipped-empty-no-ready", "release-skip"}:
            expected = ["draft", "manual-ready", "full"]
        elif allowed or name == "full-failed":
            expected = ["draft", "full"]
        elif name in {"ownership-failed", "head-failed", "empty-head"}:
            expected = []
        else:
            expected = ["draft"]
        assert (rc == 0) == allowed, (name, rc, trace, output)
        assert trace == expected, (name, expected, trace)
        if name == "nonzero":
            assert "REASON=rate_limited" in output and "RATE_LIMIT_RESET=1791640778" in output
        print(f"PASS: ready_transition_{name}", file=sys.stderr)
    # Plant premature conversion at the exact draft-loop invocation line.
    plant = snippet.replace('DRAFT_GATE_OUTPUT=$(', 'gh pr ready "$PR_NUMBER"\nDRAFT_GATE_OUTPUT=$(', 1)
    assert plant != snippet
    rc, trace, _ = run_case(root, "clean", plant)
    assert rc == 0 and trace != ["draft", "full"] and "manual-ready" in trace
    print("PASS: ready_transition_premature_conversion_plant_rejected", file=sys.stderr)
    rc, trace, _ = run_case(root, "clean")
    assert rc == 0 and trace == ["draft", "full"]
    print("PASS: ready_transition_plant_removed_passes", file=sys.stderr)
print(f"verified:{len(cases) + 2}")
PYTEST
)"
run_test "ready_transition_executable_matrix_and_plant" "verified:44" "$_ready_transition_report"


# Both nested helper paths must keep verdicts observable on stderr only.
_nested_report="$(python3 - "$REPO_ROOT/scripts/development-workflow/pr-review-loop.sh" <<'PYTEST'
from pathlib import Path
import os
import subprocess
import sys
import tempfile

source = Path(sys.argv[1]).read_text()
function = source.split("restore_regression_label_if_missing() {", 1)[1].split(
    "\ndoc_branch_default_max_wait()", 1
)[0]
function = "restore_regression_label_if_missing() {" + function
# The function classifies the branch through workflow-lib.sh (#2183); load the
# real branch_prefix / workflow_branch_is_implementation definitions rather
# than a stub so the extract keeps the production classification.
lib = (Path(sys.argv[1]).parent / "workflow-lib.sh").read_text()
classifiers = ""
for name in ("branch_prefix", "workflow_branch_is_implementation"):
    body = lib.split("\n" + name + "() {\n", 1)[1].split("\n}\n", 1)[0]
    classifiers += name + "() {\n" + body + "\n}\n"
function = classifiers + function
with tempfile.TemporaryDirectory(prefix="nested-result-") as directory:
    root = Path(directory)
    helper = root / "apply-readiness-labels.sh"
    helper.write_text('printf "RESULT=labeled\\nREASON=synthetic\\n"\nexit "$HELPER_RC"\n')
    stubs = r'''
workflow_diagnostic() { printf '%s\n' "$*"; }
workflow_command_with_safe_stderr() { "$@"; }
workflow_local_config_root() { printf '%s\n' "$SCRIPT_DIR"; }
gh() {
  case "$*" in
    *labels*) printf '%s\n' "$HAS_LABEL" ;;
    *headRefOid*) printf 'synthetic-head\n' ;;
    api*) return 1 ;;
    *) return 99 ;;
  esac
}
repo_slug() { printf 'synthetic/repo\n'; }
'''
    for present in ("true", "false"):
        for rc in ("0", "1"):
            env = dict(os.environ, SCRIPT_DIR=str(root), HAS_LABEL=present, HELPER_RC=rc)
            code = stubs + function + '\nrestore_regression_label_if_missing 42 fix/42-synthetic\nprintf "RESULT=clean\\n"\n'
            result = subprocess.run(["bash", "-euo", "pipefail", "-c", code],
                                    cwd=root, env=env, text=True, capture_output=True)
            assert result.returncode == 0, result.stderr
            assert result.stdout == "RESULT=clean\n", result.stdout
            assert "RESULT=labeled" in result.stderr, result.stderr
            if rc == "1":
                assert "refused or failed" in result.stderr, result.stderr
            # Prove detection of the original leak without any real mutations.
            planted = code.replace('--label "ready-for-regression" >&2;',
                                   '--label "ready-for-regression";')
            assert planted != code
            broken = subprocess.run(["bash", "-euo", "pipefail", "-c", planted],
                                    cwd=root, env=env, text=True, capture_output=True)
            assert broken.stdout != "RESULT=clean\n", broken.stdout
print("verified:4")
PYTEST
)"
run_test "nested_helper_single_result_and_failure_diagnostics" "verified:4" "$_nested_report"

# Run the documented late-thread snippet with fake helper, guard, and GitHub.
_late_thread_report="$(python3 - "$PROTOCOL" <<'PYTEST'
from pathlib import Path
import os, re, subprocess, sys, tempfile
text = Path(sys.argv[1]).read_text(encoding="utf-8")
section = text.split("### 8a.1:", 1)[1].split("**Interpretation**:", 1)[0]
code = re.search(r"```bash\n(.*?)\n```", section, re.S).group(1)
with tempfile.TemporaryDirectory() as temporary:
    root = Path(temporary)
    scripts = root / "scripts/development-workflow"
    scripts.mkdir(parents=True)
    (root / "bin").mkdir()
    (scripts / "ronda-readiness-threads.sh").write_text("""#!/bin/bash
[ "${CASE:-}" != helper_fail ] || exit 2
printf '{"head_sha":"%s","distinct_blocking":%s,"threads":[{"id":"thread-1","path":"x","line":1}]}' "${EVIDENCE_HEAD:-aaa}" "${EVIDENCE_BLOCKING:-0}"
""")
    (scripts / "pr-ownership-guard.sh").write_text("""#!/bin/bash
[ "${CASE:-}" != guard_fail ]
""")
    gh = root / "bin/gh"
    gh.write_text("""#!/bin/bash
if [ "$1" = pr ] && [ "$2" = view ]; then
  [ "${CASE:-}" != head_fail ] || exit 1
  printf '%s' "${LIVE_HEAD:-aaa}"
elif [ "$1" = pr ] && [ "$2" = edit ]; then
  case " $* " in
    *" --remove-label "*) printf removed >> "$REMOVAL_LOG" ;;
    *" --add-label "*) printf added >> "$REMOVAL_LOG" ;;
    *) exit 9 ;;
  esac
else exit 9
fi
""")
    gh.chmod(0o755)
    for case, evidence, expected, actions, blocking in [
        ("clean", "aaa", 0, "", "0"), ("helper_fail", "aaa", 4, "removed", "0"),
        ("stale", "bbb", 4, "removed", "0"), ("head_fail", "aaa", 4, "removed", "0"),
        ("guard_fail", "bbb", 14, "", "0"), ("blocker", "aaa", 6, "removedadded", "1"),
    ]:
        log = root / "removal.log"
        log.unlink(missing_ok=True)
        env = dict(os.environ, PATH=str(root / "bin") + os.pathsep + os.environ["PATH"],
                   TARGET_REPO="owner/repo", PR_NUMBER="42", BRANCH="feature/42-test",
                   CASE=case, EVIDENCE_HEAD=evidence, EVIDENCE_BLOCKING=blocking, REMOVAL_LOG=str(log))
        result = subprocess.run(["bash", "-euo", "pipefail", "-c", code], cwd=root, env=env, capture_output=True, text=True)
        assert result.returncode == expected, (case, result.returncode, result.stderr)
        assert (log.read_text() if log.exists() else "") == actions, (case, result.stderr)
print("verified:6")
PYTEST
)"
run_test "late_thread_evidence_removes_readiness_guarded" "verified:6" "$_late_thread_report"

echo "${PASS_COUNT} passed, ${FAIL_COUNT} failed"

if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
