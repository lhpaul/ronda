#!/usr/bin/env bash
# covers: scripts/development-workflow/assemble-delegated-thread-evidence.sh
set -euo pipefail
script_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
cat > "$test_dir/gh" <<'PY'
#!/usr/bin/env python3
import json, os
head = 'a' * 40
marker = '<!-- ronda:finding v1 claim=' + 'a' * 64 + ' code=' + 'b' * 64 + ' -->'
node = {'id':'thread-1', 'path':'src/a.ts', 'line':3, 'isResolved':False, 'isOutdated':False,
        'comments':{'nodes':[{'databaseId':1, 'body':'**Blocking** — issue\n' + marker,
                              'author':{'login':'github-actions','__typename':'Bot'}}]}}
if os.environ.get('FAKE_FAILURE'):
    raise SystemExit(1)
if os.environ.get('FAKE_UNRELATED'):
    node['comments']['nodes'][0]['body'] = '**Blocking** — unrelated Actions thread'
print(json.dumps({'data':{'repository':{'pullRequest':{'headRefOid':head,
    'reviewThreads':{'nodes':[node], 'pageInfo':{'hasNextPage':False,'endCursor':None}}}}}}))
PY
chmod +x "$test_dir/gh"
cat > "$test_dir/workflow.yaml" <<'YAML'
review:
  on_draft:
    github: [pr-agent]
  on_ready:
    github: [pr-agent]
YAML
export PATH="$test_dir:$PATH" AI_DEV_WORKFLOW_CONFIG_FILE="$test_dir/workflow.yaml"
jq -n '{repository:"owner/repo",policy:{delegateReview:true,mayMerge:true,mayStartBacklog:true,maxRisk:"medium"}, item:{number:42,status:"In Development",group:"eligible"}, pr:{number:42,headRefName:"feature/42-test",baseRefName:"develop",headSha:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",isDraft:false,mergeStateStatus:"CLEAN",labels:["ready-for-human-review","ready-for-regression"],inScope:true,auditDispositionPresent:true}, reviewer:{status:"clean",blockingCount:0}, risk:{risk:"medium",mergePermitted:true,blockers:[]}, statusChecks:[], retained:"value"}' > "$test_dir/input.json"
"$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/output.json"
jq -e '.retained == "value" and .pr.threadEvidenceComplete == true and .pr.unresolvedBlockingThreads == 1 and .pr.blockingThreads[0].id == "thread-1"' "$test_dir/output.json" >/dev/null
"$script_dir/run-epic-delegated-gate.sh" --input "$test_dir/output.json" --json > "$test_dir/gate-result.json"
jq -e '.mergePermitted == false and any(.reasons[]; contains("thread-1") and contains("src/a.ts"))' "$test_dir/gate-result.json" >/dev/null || { cat "$test_dir/gate-result.json" >&2; exit 1; }
# Copy the assembler's count into the disposition and render the audit record.
jq '.scope_source="item 42" | .item.title="Thread evidence" | .pr.branch=.pr.headRefName | .pr.head_sha=.pr.headSha | .reviewer.result="clean" | .reviewer.blocking_count=0 | .risk.level="medium" | .merge_authority="human" | .final_decision="blocked" | .verification={thread_evidence_required:true,unresolved_thread_count:.pr.unresolvedBlockingThreads}' "$test_dir/output.json" > "$test_dir/disposition.json"
"$script_dir/run-epic-audit-trail.sh" render-pr-disposition --input "$test_dir/disposition.json" > "$test_dir/audit.md"
grep -Fq 'Unresolved thread count: 1' "$test_dir/audit.md"

# Evidence must belong to the same repository and PR even if the heads match.
for mutation in '.repository = "other/repo"' 'del(.repository)' '.pr.number = 43' 'del(.pr.number)' '.repo = "other/repo"'; do
  jq "$mutation" "$test_dir/input.json" > "$test_dir/wrong-identity.json"
  if "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/wrong-identity.json" --output "$test_dir/wrong-identity-output.json" >/dev/null 2>&1; then
    echo "wrong identity unexpectedly accepted: $mutation" >&2; exit 1
  fi
  test ! -e "$test_dir/wrong-identity-output.json"
done
# Isolated fail/pass pairs: vary only the evidence field under examination.
jq '.pr.unresolvedBlockingThreads = 0 | .pr.blockingThreads = []' "$test_dir/output.json" > "$test_dir/clear.json"
for field in incomplete stale invalid_count missing_count missing_threads unknown_classification zero_with_thread; do
  base_result="$test_dir/clear.json"
  case "$field" in
    incomplete) jq '.pr.threadEvidenceComplete = false' "$test_dir/clear.json" > "$test_dir/bad.json" ;;
    stale) jq '.pr.threadEvidenceHeadSha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' "$test_dir/clear.json" > "$test_dir/bad.json" ;;
    invalid_count) jq '.pr.unresolvedBlockingThreads = -1' "$test_dir/clear.json" > "$test_dir/bad.json" ;;
    missing_count) jq 'del(.pr.unresolvedBlockingThreads)' "$test_dir/clear.json" > "$test_dir/bad.json" ;;
    missing_threads) jq 'del(.pr.blockingThreads)' "$test_dir/clear.json" > "$test_dir/bad.json" ;;
    unknown_classification) base_result="$test_dir/output.json"; jq '.pr.blockingThreads[0].classification = "unknown"' "$test_dir/output.json" > "$test_dir/bad.json" ;;
    zero_with_thread) base_result="$test_dir/output.json"; jq '.pr.unresolvedBlockingThreads = 0' "$test_dir/output.json" > "$test_dir/bad.json" ;;
  esac
  "$script_dir/run-epic-delegated-gate.sh" --input "$test_dir/bad.json" --json > "$test_dir/bad-result.json"
  "$script_dir/run-epic-delegated-gate.sh" --input "$base_result" --json > "$test_dir/clear-result.json"
  if [ "$field" = invalid_count ]; then
    jq -e 'any(.reasons[]; contains("invalid thread count"))' "$test_dir/bad-result.json" >/dev/null
    jq -e 'all(.reasons[]; contains("invalid thread count") | not)' "$test_dir/clear-result.json" >/dev/null
  fi
  if [ "$field" = stale ]; then
    jq -e 'any(.reasons[]; contains("thread_evidence_stale"))' "$test_dir/bad-result.json" >/dev/null
    jq -e 'all(.reasons[]; contains("thread_evidence_stale") | not)' "$test_dir/clear-result.json" >/dev/null
  else
    jq -e 'any(.reasons[]; contains("thread_evidence_incomplete"))' "$test_dir/bad-result.json" >/dev/null
    jq -e 'all(.reasons[]; contains("thread_evidence_incomplete") | not)' "$test_dir/clear-result.json" >/dev/null
  fi
done

jq '.pr.headSha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' "$test_dir/input.json" > "$test_dir/stale.json"
if "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/stale.json" --output "$test_dir/stale-out.json" >/dev/null 2>&1; then
  echo 'stale head unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/stale-out.json"
cp "$test_dir/output.json" "$test_dir/failed-out.json"
if FAKE_FAILURE=1 "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/failed-out.json" >/dev/null 2>&1; then
  echo 'failed query unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/failed-out.json"
# pr-agent does not turn an unrelated Actions thread into a Ronda blocker.
FAKE_UNRELATED=1 "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/unrelated.json"
jq -e '.pr.threadEvidenceComplete == true and .pr.unresolvedBlockingThreads == 0' "$test_dir/unrelated.json" >/dev/null
# A valid empty platform list still admits complete Ronda evidence.
printf 'review:\n  on_draft:\n    github: []\n  on_ready:\n    github: []\n' > "$test_dir/empty-workflow.yaml"
AI_DEV_WORKFLOW_CONFIG_FILE="$test_dir/empty-workflow.yaml" "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/empty-platform-out.json"
jq -e '.pr.threadEvidenceComplete == true and .pr.unresolvedBlockingThreads == 1' "$test_dir/empty-platform-out.json" >/dev/null
# An unresolvable platform must fail instead of treating the login list as empty.
printf 'review:\n  on_draft:\n    github: [custom-reviewer]\n  on_ready:\n    github: []\n' > "$test_dir/unknown-reviewer.yaml"
if AI_DEV_WORKFLOW_CONFIG_FILE="$test_dir/unknown-reviewer.yaml" "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/unknown-output.json" >/dev/null 2>&1; then
  echo 'unknown reviewer unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/unknown-output.json"
printf 'review:\n  on_draft:\n    github: [bugbot, custom-reviewer]\n  on_ready:\n    github: []\n' > "$test_dir/mixed-reviewer.yaml"
if AI_DEV_WORKFLOW_CONFIG_FILE="$test_dir/mixed-reviewer.yaml" "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/mixed-output.json" >/dev/null 2>&1; then
  echo 'mixed known and unknown reviewers unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/mixed-output.json"
printf 'review:\n  on_draft:\n    github: [bugbot, pr-agent]\n  on_ready:\n    github: []\n' > "$test_dir/known-reviewer.yaml"
AI_DEV_WORKFLOW_CONFIG_FILE="$test_dir/known-reviewer.yaml" "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/known-output.json"
jq -e '.pr.threadEvidenceComplete == true and .pr.unresolvedBlockingThreads == 1' "$test_dir/known-output.json" >/dev/null
# A missing input must invalidate previous output as well.
cp "$test_dir/output.json" "$test_dir/early-failed-output.json"
if "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/missing-input.json" --output "$test_dir/early-failed-output.json" >/dev/null 2>&1; then
  echo 'missing input unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/early-failed-output.json"
# Different spellings of the same input must not delete the source.
cp "$test_dir/input.json" "$test_dir/alias-input.json"
if "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/alias-input.json" --output "$test_dir/./alias-input.json" >/dev/null 2>&1; then
  echo 'same input and output unexpectedly accepted' >&2; exit 1
fi
test -s "$test_dir/alias-input.json"
root="$(cd "$script_dir/../.." && pwd)"
for route in \
  docs/workflow/development-workflow/protocols/90-batch-orchestrate-work-protocol.md \
  docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md \
  docs/workflow/development-workflow/protocols/94-batch-merge-protocol.md \
  docs/workflow/development-workflow/protocols/95-run-epic-protocol.md \
  .agents/skills/run-items/SKILL.md \
  .agents/skills/run-epic/SKILL.md; do
  grep -Fq 'assemble-delegated-thread-evidence.sh' "$root/$route"
done
for route in \
  docs/workflow/development-workflow/protocols/91-orchestrate-work-protocol.md \
  docs/workflow/development-workflow/protocols/94-batch-merge-protocol.md \
  docs/workflow/development-workflow/protocols/95-run-epic-protocol.md; do
  grep -Fq -- '--input "$THREAD_GATE_FILE"' "$root/$route"
done
echo 'delegated thread evidence assembly tests passed'
