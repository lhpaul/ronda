#!/usr/bin/env bash
# Read-only, paginated readiness evidence. Never turn incomplete evidence into zero.
set -euo pipefail
exec python3 - "$@" <<'PY'
import argparse
import json
import re
import subprocess
import sys

QUERY = '''query($owner:String!, $name:String!, $number:Int!, $cursor:String) {
  repository(owner:$owner, name:$name) { pullRequest(number:$number) {
    headRefOid
    reviewThreads(first:100, after:$cursor) {
      pageInfo { hasNextPage endCursor }
      nodes { id path line isResolved isOutdated
        comments(first:1) { nodes { databaseId body author { login __typename } } }
      }
    }
  } }
}'''
MARKER = re.compile(r'<!-- ronda:finding v1 claim=[0-9a-f]{64} code=[0-9a-f]{64} -->')
PREFIX = re.compile(r'<!--\s*ronda:finding', re.IGNORECASE)
SEVERITY = re.compile(r'^\*\*Blocking\*\* — .*$')
SHA = re.compile(r'^[0-9a-f]{40}$')


def fail(message):
    print('readiness thread evidence unavailable: ' + message, file=sys.stderr)
    raise SystemExit(2)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--repo', required=True)
    parser.add_argument('--pr', required=True, type=int)
    parser.add_argument('--configured-logins-json', required=True)
    parser.add_argument('--match-mode', required=True, choices=('fixed_plain', 'configured_exact', 'suffix_equivalent'))
    args = parser.parse_args()
    try:
        owner, repo = args.repo.split('/')
        logins = json.loads(args.configured_logins_json)
        if not owner or not repo or args.pr <= 0 or not isinstance(logins, list) or any(not isinstance(x, str) for x in logins):
            raise ValueError('invalid repository, PR or login list')
    except (ValueError, json.JSONDecodeError) as exc:
        fail(str(exc))

    def page(cursor):
        command = ['gh', 'api', 'graphql', '-f', 'query=' + QUERY, '-f', 'owner=' + owner,
                   '-f', 'name=' + repo, '-F', 'number=' + str(args.pr)]
        if cursor is not None:
            command += ['-f', 'cursor=' + cursor]
        try:
            result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False, timeout=30)
        except subprocess.TimeoutExpired:
            fail('GraphQL request timed out')
        if result.returncode:
            detail = result.stderr.strip()
            fail('GraphQL request failed' + (': ' + detail if detail else ''))
        try:
            data = json.loads(result.stdout)
            if not isinstance(data, dict) or data.get('errors'):
                raise ValueError('GraphQL errors or invalid response')
            pr = data['data']['repository']['pullRequest']
            head = pr['headRefOid']
            connection = pr['reviewThreads']
            if not isinstance(head, str) or not SHA.fullmatch(head) or not isinstance(connection, dict):
                raise ValueError('invalid head or thread connection')
            return head, connection
        except (ValueError, TypeError, KeyError, json.JSONDecodeError) as exc:
            fail(str(exc))

    def login_matches(login):
        if args.match_mode == 'suffix_equivalent':
            strip = lambda value: value.removesuffix('[bot]')
            return strip(login) in [strip(item) for item in logins]
        return login in logins

    cursor = None
    seen = set()
    ids = []
    threads = []
    head = None
    for _ in range(100):
        current, connection = page(cursor)
        if head is None:
            head = current
        if current != head:
            fail('head changed during collection')
        try:
            nodes = connection['nodes']
            info = connection['pageInfo']
            if not isinstance(nodes, list) or not isinstance(info, dict) or type(info.get('hasNextPage')) is not bool:
                raise ValueError('invalid page data')
            for node in nodes:
                tid = node.get('id') if isinstance(node, dict) else None
                if not isinstance(tid, str) or not tid:
                    raise ValueError('missing thread ID')
                if type(node.get('isResolved')) is not bool or type(node.get('isOutdated')) is not bool:
                    raise ValueError('missing state for thread ' + tid)
                comments = node.get('comments')
                entries = comments.get('nodes') if isinstance(comments, dict) else None
                if not isinstance(entries, list) or not entries or not isinstance(entries[0], dict):
                    raise ValueError('missing opening comment for thread ' + tid)
                comment = entries[0]
                if 'author' not in comment:
                    raise ValueError('missing author for thread ' + tid)
                database_id, body, author = comment.get('databaseId'), comment.get('body'), comment.get('author')
                if type(database_id) is not int or database_id <= 0 or not isinstance(body, str):
                    raise ValueError('invalid opening comment for thread ' + tid)
                if author is not None and (not isinstance(author, dict) or not isinstance(author.get('login'), str) or not author['login'] or not isinstance(author.get('__typename'), str) or not author['__typename']):
                    raise ValueError('invalid author for thread ' + tid)
                ids.append(database_id)
                if node['isResolved'] or node['isOutdated'] or author is None:
                    continue
                login = author['login']
                record = {'id': tid, 'path': node.get('path'), 'line': node.get('line')}
                first_line = body.split('\n', 1)[0].rstrip('\r')
                if (author['__typename'] == 'Bot' and login in ('github-actions', 'github-actions[bot]')
                        and SEVERITY.fullmatch(first_line) and len(PREFIX.findall(body)) == 1
                        and len(MARKER.findall(body)) == 1):
                    threads.append(dict(record, classification='ronda'))
                if login_matches(login) and '✅ Addressed' not in body:
                    threads.append(dict(record, classification='configured_bot'))
            if not info['hasNextPage']:
                break
            cursor = info.get('endCursor')
            if not isinstance(cursor, str) or not cursor or cursor in seen:
                raise ValueError('invalid or repeated page cursor')
            seen.add(cursor)
        except (ValueError, TypeError, KeyError) as exc:
            fail(str(exc))
    else:
        fail('page cap exceeded')
    final_head, _ = page(None)
    if final_head != head:
        fail('head changed after collection')
    output = {'head_sha': head, 'opening_comment_ids': ids, 'threads': threads,
              'ronda_blocking': sum(t['classification'] == 'ronda' for t in threads),
              'configured_bot': sum(t['classification'] == 'configured_bot' for t in threads),
              'distinct_blocking': len({t['id'] for t in threads})}
    print(json.dumps(output, separators=(',', ':')))


if __name__ == '__main__':
    main()
PY
