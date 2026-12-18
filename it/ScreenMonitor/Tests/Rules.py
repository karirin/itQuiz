"""Exercise production rules with synthetic identities on a local demo emulator only."""
import base64
import json
import os
import re
import time
import urllib.error
import urllib.request
from pathlib import Path

PROJECT = "demo-itquest-presence"
HOST = os.environ["FIREBASE_DATABASE_EMULATOR_HOST"]
assert re.fullmatch(r"127\.0\.0\.1:\d+", HOST)
SESSION = "1220ED64-890A-4371-BE51-3A25BB5F0484"
DEST = "/active/alice/" + SESSION
HERE = Path(__file__).resolve().parents[1]
STAMP = {".sv": "timestamp"}


def token(uid):
    def encode(value):
        return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip("=")
    now = int(time.time())
    payload = {"iss": "https://securetoken.google.com/" + PROJECT, "aud": PROJECT,
               "auth_time": now, "iat": now, "exp": now + 3600, "sub": uid, "user_id": uid,
               "firebase": {"sign_in_provider": "custom", "identities": {}}}
    return encode({"alg": "none", "typ": "JWT"}) + "." + encode(payload) + "."


def call(method, path, value=None, user="alice", allowed=False):
    url = f"http://{HOST}{path}.json?ns={PROJECT}-default-rtdb"
    headers = {"Content-Type": "application/json"}
    if user == "admin":
        headers["Authorization"] = "Bearer owner"
    elif user:
        url += "&auth=" + token(user)
    request = urllib.request.Request(url, method=method, headers=headers,
                                     data=json.dumps(value).encode() if value is not None else None)
    try:
        reply = urllib.request.urlopen(request, timeout=10)
    except urllib.error.HTTPError as error:
        reply = error
    with reply:
        body = json.loads(reply.read())
        assert reply.status == (200 if allowed else 401), (method, path, reply.status, body)
        return body


rules = json.loads((HERE / "database.rules.json").read_text())
call("PUT", "/.settings/rules", rules, user="admin", allowed=True)
data = {"screen": "home", "at": STAMP}
call("PUT", DEST, data, user=None)
call("PUT", DEST, data, user="bob")
call("PUT", "/active/alice/invalid", data)
call("PUT", "/users/alice", data)
for path in ["/screenAudienceV1", "/screenAudienceV1/summary", "/screenAudienceV1/members", "/screenAudienceV1/key"]:
    for user in [None, "alice"]:
        call("GET", path, user=user)
        call("PUT", path, data, user=user)
for bad in [{"screen": "home"}, {"at": STAMP}, dict(data, at=100), dict(data, screen="free text"),
            dict(data, uid="alice"), dict(data, screen=32), dict(data, **{".priority": "extra"})]:
    call("PUT", DEST, bad)
catalog = (HERE.parent / "Quiz/QuestScreen.swift").read_text().split("enum QuestPresence")[0]
screens = [s for row in re.findall(r"^    case (.*)$", catalog, re.M) for s in row.split(", ")]
assert screens and len(screens) == len(set(screens))
numbered = {"basicsGuide", "basicsQuestion", "basicsBoss", "basicsRetry", "basicsExplanation", "basicsClear", "basicsGameOver"}
for screen in screens:
    if screen in numbered:
        call("PUT", DEST, dict(data, screen=screen))
        for index in range(1, 17):
            call("PUT", DEST, dict(data, screen=f"{screen}:{index}"), allowed=True)
    else:
        call("PUT", DEST, dict(data, screen=screen), allowed=True)
for invalid in ["practice:1", "basicsAreas:1", "basicsQuestion:0", "basicsQuestion:01", "basicsClear:17",
                "basicsBoss:1:2", "basicsQuestion:free", "basicsLesson", "modeLeague"]:
    call("PUT", DEST, dict(data, screen=invalid))
for path in ["/active", "/active/alice", DEST, DEST + "/screen"]:
    for user in [None, "alice", "bob"]:
        call("GET", path, user=user)
call("PATCH", DEST, {"screen": "home", "at": 0})
call("DELETE", DEST, user="bob")
snapshot = call("GET", "/active", user="admin", allowed=True)
assert snapshot["alice"][SESSION]["screen"] == screens[-1]
assert isinstance(snapshot["alice"][SESSION]["at"], int)
call("DELETE", DEST, allowed=True)
assert call("GET", "/active", user="admin", allowed=True) is None
print(f"PASS {len(screens)} screens, ownership, schema, timestamps, read isolation, cleanup")
