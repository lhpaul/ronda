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
jq -n '{pr:{headSha:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}, retained:"value"}' > "$test_dir/input.json"
"$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/output.json"
jq -e '.retained == "value" and .pr.threadEvidenceComplete == true and .pr.unresolvedBlockingThreads == 1 and .pr.blockingThreads[0].id == "thread-1"' "$test_dir/output.json" >/dev/null
jq '.pr.headSha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' "$test_dir/input.json" > "$test_dir/stale.json"
if "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/stale.json" --output "$test_dir/stale-out.json" >/dev/null 2>&1; then
  echo 'stale head unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/stale-out.json"
if FAKE_FAILURE=1 "$script_dir/assemble-delegated-thread-evidence.sh" --repo owner/repo --pr 42 --input "$test_dir/input.json" --output "$test_dir/failed-out.json" >/dev/null 2>&1; then
  echo 'failed query unexpectedly accepted' >&2; exit 1
fi
test ! -e "$test_dir/failed-out.json"
echo 'delegated thread evidence assembly tests passed'
