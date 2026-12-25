#!/usr/bin/env bash
# test-workflow-lib-repo-root-sourcing.sh — repo-root resolution when sourcing workflow-lib.
#
# Covers #66 and upstream #2249: resolve correctly under zsh and fail closed
# when no library source is available.
#
# Usage: bash scripts/development-workflow/tests/test-workflow-lib-repo-root-sourcing.sh
# covers: scripts/development-workflow/workflow-lib.sh

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH='' cd -- "$SCRIPT_DIR/../../.." && pwd)"
LIB_PATH="$REPO_ROOT/scripts/development-workflow/workflow-lib.sh"

PASS_COUNT=0
FAIL_COUNT=0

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

run_exit() {
  local name="$1"
  local expected="$2"
  shift 2
  local status=0
  set +e
  "$@" >/dev/null 2>&1
  status=$?
  set -e
  if [ "$status" -eq "$expected" ]; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - expected exit ${expected}, got ${status}"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

run_stdout_empty_on_failure() {
  local name="$1"
  shift
  local stdout=""
  local stderr=""
  local status=0
  set +e
  stdout="$("$@" 2>/dev/null)"
  status=$?
  set -e
  if [ "$status" -ne 0 ] && [ -z "$stdout" ]; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - expected non-zero exit and empty stdout"
    printf 'Status: %s\nStdout: %q\n' "$status" "$stdout"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

run_stderr_contains() {
  local name="$1"
  local needle="$2"
  shift 2
  local stderr=""
  local status=0
  set +e
  stderr="$("$@" 2>&1 >/dev/null)"
  status=$?
  set -e
  if grep -Fq -- "$needle" <<< "$stderr"; then
    echo "PASS: $name"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "FAIL: $name - stderr missing '${needle}'"
    printf 'Status: %s\nStderr:\n%s\n' "$status" "$stderr"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

if [ ! -f "$REPO_ROOT/.ai-dev-workflow.yaml" ]; then
  echo "FAIL: expected workflow manifest at $REPO_ROOT/.ai-dev-workflow.yaml"
  exit 1
fi

if ! command -v zsh >/dev/null 2>&1; then
  echo "SKIP: zsh not available — repo-root sourcing tests require zsh"
  exit 0
fi

zsh_repo_root() {
  zsh -c "source '$LIB_PATH'; workflow_repo_root"
}

zsh_config_exists() {
  zsh -c "source '$LIB_PATH'; workflow_config_exists"
}

bash_repo_root() {
  bash -c "source '$LIB_PATH'; workflow_repo_root"
}

run_test \
  "zsh sourcing resolves repo root to checkout" \
  "$(CDPATH='' cd -- "$REPO_ROOT" && pwd -P)" \
  "$(zsh_repo_root)"

run_test \
  "zsh sourcing resolves repo root from another directory" \
  "$(CDPATH='' cd -- "$REPO_ROOT" && pwd -P)" \
  "$(cd / && zsh_repo_root)"

run_test \
  "zsh workflow_repo_root must not return filesystem root" \
  "not-slash" \
  "$(if [ "$(zsh_repo_root)" = "/" ]; then printf '%s' slash; else printf '%s' not-slash; fi)"

run_exit "zsh workflow_config_exists finds configuration" 0 zsh_config_exists

zsh_unresolvable_root() {
  zsh -c "source '$LIB_PATH'; unset _WORKFLOW_LIB_DIR; workflow_repo_root"
}
run_stderr_contains "zsh missing source provides guidance" "BASH_SOURCE[0] is unset" zsh_unresolvable_root
run_stdout_empty_on_failure "zsh missing source fails closed without a path" zsh_unresolvable_root

resolved="$(bash_repo_root)"
run_test \
  "bash workaround resolves repo root to checkout" \
  "$(CDPATH='' cd -- "$REPO_ROOT" && pwd -P)" \
  "$resolved"

# shellcheck source=scripts/development-workflow/workflow-lib.sh
source "$LIB_PATH"
run_test \
  "bash script sourcing resolves repo root to checkout" \
  "$(CDPATH='' cd -- "$REPO_ROOT" && pwd -P)" \
  "$(workflow_repo_root)"

echo ""
echo "Results: ${PASS_COUNT} passed, ${FAIL_COUNT} failed"
if [ "$FAIL_COUNT" -gt 0 ]; then
  exit 1
fi
