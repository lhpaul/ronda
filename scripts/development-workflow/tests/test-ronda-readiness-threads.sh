#!/usr/bin/env bash
# covers: scripts/development-workflow/ronda-readiness-threads.sh
set -euo pipefail
script_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
cat > "$test_dir/gh" <<'PY'
#!/usr/bin/env python3
import json, os, sys
head = 'a' * 40
marker = '<!-- ronda:finding v1 claim=' + 'a'*64 + ' code=' + 'b'*64 + ' -->'
body = '**Blocking** — a finding\n\n' + marker + '\n✅ Addressed'
node = {'id': 'thread-1', 'path': 'src/a.ts', 'line': 1, 'isResolved': False, 'isOutdated': False,
        'comments': {'nodes': [{'databaseId': 1, 'body': body, 'author': {'login': 'github-actions', '__typename': 'Bot'}}]}}
mode = os.environ.get('FAKE_CASE', 'blocking')
if mode == 'resolved': node['isResolved'] = True
if mode == 'unrelated': node['comments']['nodes'][0]['body'] = '**Blocking** — unrelated'
if mode == 'missing': node['comments']['nodes'] = []
if mode == 'duplicate': node['comments']['nodes'][0]['body'] += '\n<!-- ronda:finding malformed -->'
if mode == 'second_page':
    if 'cursor=next' in sys.argv:
        nodes, info = [node], {'hasNextPage': False, 'endCursor': None}
    else:
        nodes, info = [], {'hasNextPage': True, 'endCursor': 'next'}
else:
    nodes, info = [node], {'hasNextPage': False, 'endCursor': None}
print(json.dumps({'data': {'repository': {'pullRequest': {'headRefOid': head, 'reviewThreads': {'nodes': nodes, 'pageInfo': info}}}}}))
PY
chmod +x "$test_dir/gh"
export PATH="$test_dir:$PATH"
run() { "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '[]' --match-mode configured_exact; }
for case_name in blocking second_page; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 1 and .distinct_blocking == 1 and .threads[0].id == "thread-1"' >/dev/null
done
for case_name in resolved unrelated duplicate; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 0' >/dev/null
done
if FAKE_CASE=missing run >/dev/null 2>&1; then
  printf 'missing opening comment unexpectedly succeeded\n' >&2
  exit 1
fi
printf 'readiness thread helper tests passed\n'
