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
if mode == 'outdated': node['isOutdated'] = True
if mode == 'deleted_author': node['comments']['nodes'][0]['author'] = None
if mode == 'missing_author': del node['comments']['nodes'][0]['author']
if mode == 'human_author': node['comments']['nodes'][0]['author']['__typename'] = 'User'
if mode == 'configured':
    node['comments']['nodes'][0]['author']['login'] = 'other-bot[bot]'
    node['comments']['nodes'][0]['body'] = 'A configured reviewer finding'
if mode == 'invalid_marker': node['comments']['nodes'][0]['body'] = body.replace('a'*64, 'A'*64)
if mode == 'unrelated': node['comments']['nodes'][0]['body'] = '**Blocking** — unrelated'
if mode == 'missing': node['comments']['nodes'] = []
if mode == 'duplicate': node['comments']['nodes'][0]['body'] += '\n<!-- ronda:finding malformed -->'
if mode in ('second_page', 'repeat_cursor', 'missing_cursor', 'later_failure', 'head_drift'):
    if 'cursor=next' in sys.argv:
        if mode == 'later_failure': sys.exit(1)
        if mode == 'head_drift': head = 'b' * 40
        nodes, info = [node], {'hasNextPage': mode == 'repeat_cursor', 'endCursor': 'next' if mode == 'repeat_cursor' else None}
    else:
        nodes, info = [], {'hasNextPage': True, 'endCursor': None if mode == 'missing_cursor' else 'next'}
else:
    nodes, info = [node], {'hasNextPage': False, 'endCursor': None}
if mode == 'invalid_json':
    print('not json')
    sys.exit(0)
if mode == 'graphql_error':
    print(json.dumps({'errors': [{'message': 'inaccessible'}]}))
    sys.exit(0)
print(json.dumps({'data': {'repository': {'pullRequest': {'headRefOid': head, 'reviewThreads': {'nodes': nodes, 'pageInfo': info}}}}}))
PY
chmod +x "$test_dir/gh"
export PATH="$test_dir:$PATH"
run() { "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '[]' --match-mode configured_exact; }
for case_name in blocking second_page; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 1 and .distinct_blocking == 1 and .threads[0].id == "thread-1"' >/dev/null
done
for case_name in resolved outdated deleted_author human_author invalid_marker unrelated duplicate; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 0' >/dev/null
done
for case_name in missing missing_author repeat_cursor missing_cursor later_failure head_drift invalid_json graphql_error; do
  if FAKE_CASE="$case_name" run >/dev/null 2>&1; then
    printf '%s unexpectedly succeeded\n' "$case_name" >&2
    exit 1
  fi
done
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot"]' --match-mode suffix_equivalent | jq -e '.configured_bot == 1' >/dev/null
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot"]' --match-mode configured_exact | jq -e '.configured_bot == 0' >/dev/null
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot[bot]"]' --match-mode fixed_plain | jq -e '.configured_bot == 1' >/dev/null
printf 'readiness thread helper tests passed\n'
