#!/usr/bin/env bash
# covers: scripts/development-workflow/ronda-readiness-threads.sh
set -euo pipefail
script_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
cat > "$test_dir/gh" <<'PY'
#!/usr/bin/env python3
import json, os, sys, time
head = 'a' * 40
marker = '<!-- ronda:finding v1 claim=' + 'a'*64 + ' code=' + 'b'*64 + ' -->'
body = os.environ.get('FAKE_BODY', '**Blocking** — a finding\n\n' + marker + '\n✅ Addressed')
node = {'id': 'thread-1', 'path': 'src/a.ts', 'line': 1, 'isResolved': False, 'isOutdated': False,
        'comments': {'nodes': [{'databaseId': 1, 'body': body, 'author': {'login': 'github-actions', '__typename': 'Bot'}}]}}
mode = os.environ.get('FAKE_CASE', 'blocking')
if mode == 'timeout': time.sleep(35)
if mode == 'resolved': node['isResolved'] = True
if mode == 'outdated': node['isOutdated'] = True
if mode == 'deleted_author': node['comments']['nodes'][0]['author'] = None
if mode == 'missing_author': del node['comments']['nodes'][0]['author']
if mode == 'empty_login': node['comments']['nodes'][0]['author']['login'] = ''
if mode == 'empty_typename': node['comments']['nodes'][0]['author']['__typename'] = ''
if mode == 'human_author': node['comments']['nodes'][0]['author']['__typename'] = 'User'
if mode == 'configured':
    node['comments']['nodes'][0]['author']['login'] = 'other-bot[bot]'
    node['comments']['nodes'][0]['body'] = 'A configured reviewer finding'
if mode == 'refuted': node['comments']['nodes'].append({'body': '/ronda refuted', 'author': {'login': 'maintainer', '__typename': 'User'}})
if mode == 'marker_in_reply':
    node['comments']['nodes'][0]['body'] = '**Blocking** — finding'
    node['comments']['nodes'].append({'body': marker, 'author': {'login': 'github-actions', '__typename': 'Bot'}})
if mode == 'severity_in_reply':
    node['comments']['nodes'][0]['body'] = '**Important** — finding\n' + marker
    node['comments']['nodes'].append({'body': '**Blocking** — finding', 'author': {'login': 'github-actions', '__typename': 'Bot'}})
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
for case_name in blocking second_page refuted; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 1 and .distinct_blocking == 1 and .threads[0].id == "thread-1"' >/dev/null
done
for case_name in resolved outdated deleted_author human_author invalid_marker unrelated duplicate marker_in_reply severity_in_reply; do
  FAKE_CASE="$case_name" run | jq -e '.ronda_blocking == 0' >/dev/null
done
for case_name in missing missing_author empty_login empty_typename repeat_cursor missing_cursor later_failure head_drift invalid_json graphql_error timeout; do
  if FAKE_CASE="$case_name" run >/dev/null 2>&1; then
    printf '%s unexpectedly succeeded\n' "$case_name" >&2
    exit 1
  fi
done
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot"]' --match-mode suffix_equivalent | jq -e '.configured_bot == 1' >/dev/null
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot"]' --match-mode configured_exact | jq -e '.configured_bot == 0' >/dev/null
FAKE_CASE=configured "$script_dir/ronda-readiness-threads.sh" --repo owner/repo --pr 42 --configured-logins-json '["other-bot[bot]"]' --match-mode fixed_plain | jq -e '.configured_bot == 1' >/dev/null
# Keep the shell fixture suite runnable in dependency-free workflow CI. When
# tsx is installed, also compare with the actual TypeScript producer/parser.
node_options=()
if node -e "require.resolve('tsx')" >/dev/null 2>&1; then
  node_options+=(--import tsx)
  export RONDA_TEST_TSX_AVAILABLE=1
else
  export RONDA_TEST_TSX_AVAILABLE=0
  printf 'TypeScript parity comparison skipped: tsx not installed; running shell fixtures\n'
fi
node ${node_options[@]+"${node_options[@]}"} --input-type=module - "$test_dir/fixtures.json" <<'JS'
import { writeFileSync } from 'node:fs';
let renderFindingMarker;
let parseFindingMarker;
if (process.env.RONDA_TEST_TSX_AVAILABLE === '1') {
  ({renderFindingMarker, parseFindingMarker} = await import('./src/review/refutation-marker.ts'));
}
const hashes = {claim: 'a'.repeat(64), code: 'b'.repeat(64)};
const marker = renderFindingMarker ? renderFindingMarker(hashes) : `<!-- ronda:finding v1 claim=${hashes.claim} code=${hashes.code} -->`;
const header = '**Blocking** — título 🐟';
const fixtures = [
  ['valid', `${header}\n${marker}`, true, true],
  ['crlf', `${header}\r\n${marker}`, true, true],
  ['leading space title', `**Blocking** —  title\n${marker}`, true, true],
  ['leading newline title', `**Blocking** — \ntitle\n${marker}`, true, true],
  ['empty title', `**Blocking** — \n${marker}`, true, true],
  ['lowercase severity', `**blocking** — title\n${marker}`, true, false],
  ['severity in body', `title\n**Blocking** — title\n${marker}`, true, false],
  ['severity in title', `**Important** — Blocking\n${marker}`, true, false],
  ['no marker', header, false, false],
  ['wrong version', `${header}\n${marker.replace('v1', 'v2')}`, false, false],
  ['invalid hex', `${header}\n${marker.replace('a'.repeat(64), 'g'.repeat(64))}`, false, false],
  ['short hash', `${header}\n${marker.replace('a'.repeat(64), 'a'.repeat(63))}`, false, false],
  ['two markers', `${header}\n${marker}\n${marker}`, false, false],
  ['malformed only', `${header}\n<!-- ronda:finding malformed -->`, false, false],
  ['valid plus malformed', `${header}\n${marker}\n<!-- ronda:finding malformed -->`, true, false],
  ['uppercase divergence', `${header}\n${marker}\n${marker.replace('a'.repeat(64), 'A'.repeat(64))}`, true, false],
];
if (parseFindingMarker) {
  for (const [name, body, expected] of fixtures) {
    if (Boolean(parseFindingMarker(body)) !== expected) throw new Error(`TypeScript parser: ${name}`);
  }
}
writeFileSync(process.argv[2], JSON.stringify(fixtures));
JS
python3 - "$test_dir/fixtures.json" "$script_dir/ronda-readiness-threads.sh" <<'PYCOMPARE'
import json, os, subprocess, sys
for name, body, _, expected in json.load(open(sys.argv[1], encoding='utf-8')):
    env = dict(os.environ, FAKE_CASE='blocking', FAKE_BODY=body)
    output = subprocess.check_output([sys.argv[2], '--repo', 'owner/repo', '--pr', '42',
        '--configured-logins-json', '[]', '--match-mode', 'configured_exact'], env=env, text=True)
    assert (json.loads(output)['ronda_blocking'] == 1) == expected, name
PYCOMPARE
printf 'readiness thread helper tests passed\n'
