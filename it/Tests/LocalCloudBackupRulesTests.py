#!/usr/bin/env python3
"""Run only against the local demo emulator. Never accepts a production host."""
from pathlib import Path
import base64
import json
import time
import os
import urllib.request
import urllib.error

ROOT = Path(__file__).resolve().parents[1]
PORT = int(os.environ['ITQUIZ_BACKUP_TEST_PORT'])
assert 1024 <= PORT <= 65535
ORIGIN = f'http://127.0.0.1:{PORT}'
PROJECT = 'demo-itquiz-local-backup'
NAMESPACE = PROJECT + '-default-rtdb'
checks = 0

def token(uid):
    def part(value):
        return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')
    now = int(time.time())
    return part({'alg': 'none', 'typ': 'JWT'}) + '.' + part({
        'iss': 'https://securetoken.google.com/' + PROJECT, 'aud': PROJECT,
        'auth_time': now, 'iat': now, 'exp': now + 3600, 'sub': uid, 'user_id': uid,
        'firebase': {'sign_in_provider': 'custom', 'identities': {}}}) + '.'

def request(method, path, value=None, uid=None, admin=False, etag=None):
    url = ORIGIN + path + '.json?ns=' + NAMESPACE
    if uid:
        url += '&auth=' + token(uid)
    headers = {'Content-Type': 'application/json'}
    if admin:
        headers['Authorization'] = 'Bearer owner'
    if method == 'GET':
        headers['X-Firebase-ETag'] = 'true'
    if etag:
        headers['if-match'] = etag
    req = urllib.request.Request(url, data=None if value is None else json.dumps(value).encode(),
                                 method=method, headers=headers)
    try:
        response = urllib.request.urlopen(req, timeout=10)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        return response.status, json.loads(response.read()), response.headers.get('ETag')

def check(value, message):
    global checks
    checks += 1
    assert value, message

ruleset = os.environ.get('ITQUIZ_BACKUP_RULESET', 'patch')
assert ruleset in ('patch', 'rollout')
rules = json.loads((ROOT / f'docs/cloud-backup/database-rules.{ruleset}.json').read_text())
request('DELETE', '/', admin=True)
# Real existing profile permissions are separate; emulate owner-only access.
rules['rules']['users'] = {'$uid': {'.read': 'auth != null && auth.uid === $uid',
                                  '.write': 'auth != null && auth.uid === $uid'}}
check(request('PUT', '/.settings/rules', rules, admin=True)[0] == 200, 'Rules compile')
request('PUT', '/users/alice', {'level': 7}, admin=True)
request('PUT', '/users/bob', {'level': 3}, admin=True)
path = '/localBackupsV1/alice/chapter1'
value = {'schema': 1, 'userID': 'alice', 'section': 'chapter1', 'revision': 'one',
         'encoding': 'deflate', 'payload': 'eyJmaWVsZHMiOnt9fQ==', 'checksum': 'a' * 64, 'savedAt': time.time()}
check(request('PUT', path, value, uid='alice')[0] == 200, 'Owner can save')
check(request('GET', path, uid='alice')[0] == 200, 'Owner can read')
check(request('GET', path, uid='bob')[0] == 401, 'Other user cannot read')
check(request('PUT', path, value, uid='bob')[0] == 401, 'Other user cannot write')
check(request('GET', path)[0] == 401, 'Signed out cannot read')
check(request('GET', '/localBackupsV1', uid='alice')[0] == 401, 'No all-user download')
for field, bad in [('schema', 2), ('userID', 'bob'), ('section', 'chapter2'),
                   ('checksum', 'invalid'), ('payload', 'x' * 1000001)]:
    altered = dict(value, **{field: bad})
    check(request('PUT', path, altered, uid='alice')[0] == 401, 'Reject invalid ' + field)
check(request('PUT', '/localBackupsV1/alice/userMoney', value, uid='alice')[0] == 401, 'No arbitrary section')
check(request('PUT', path, dict(value, extra='bad'), uid='alice')[0] == 401, 'No arbitrary fields')
status, _, old_tag = request('GET', path, uid='alice')
updated = dict(value, revision='two')
check(request('PUT', path, updated, uid='alice', etag=old_tag)[0] == 200, 'First CAS succeeds')
check(request('PUT', path, value, uid='alice', etag=old_tag)[0] == 412, 'Concurrent stale CAS rejected')
check(request('GET', path, uid='alice')[1]['revision'] == 'two', 'Stale device cannot roll back save')
check(request('PATCH', '/', {'users/alice': None, 'localBackupsV1/alice': None,
                           'localBackupDisabledV1/alice': True}, uid='alice')[0] == 200, 'Atomic account and backup deletion')
check(request('PUT', path, value, uid='alice')[0] == 401, 'Queued saves cannot resurrect a deleted account')
request('PUT', '/users/alice', {'level': 1}, admin=True)
check(request('PUT', path, value, uid='alice')[0] == 401, 'Deletion tombstone prevents stale backup resurrection even with new profile')
check(request('DELETE', '/localBackupDisabledV1/alice', uid='alice')[0] == 401, 'Client cannot remove deletion tombstone')
check(request('GET', '/users/bob', uid='bob')[1] == {'level': 3}, 'Deletion preserves another account')
if ruleset == 'rollout':
    check(request('PUT', '/legacyExistingFeature/example', {'value': 1}, uid='bob')[0] == 200, 'Legacy path writes preserved')
    check(request('GET', '/legacyExistingFeature/example', uid='alice')[0] == 200, 'Legacy path reads preserved')
    check(request('GET', '/', uid='alice')[0] == 401, 'Root cannot bypass private branches')
print(f'LocalCloudBackupRulesTests {ruleset} passed ({checks} checks)')
