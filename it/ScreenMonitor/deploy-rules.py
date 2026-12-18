"""Apply the presence rules to the isolated instance, never the default app database."""
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.request
import urllib.error

HOST = "https://itquiz-9b027-presence.firebaseio.com"
RULES = HOST + "/.settings/rules.json"
TOKEN = subprocess.check_output(["gcloud", "auth", "print-access-token", "--quiet"], text=True).strip()
HEADERS = {"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"}
source = (Path(__file__).parent / "database.rules.json").read_bytes()


def current():
    with urllib.request.urlopen(urllib.request.Request(RULES, headers=HEADERS), timeout=20) as reply:
        return json.loads("".join(line for line in reply.read().decode().splitlines()
                                  if not line.strip().startswith("/* Visit https://firebase.google.com/")))


expected = json.loads(source)
before = current()
if before != expected:
    # Only migrate the reviewed original 47-screen rules, or a locked empty database.
    previous = hashlib.sha256(json.dumps(before, sort_keys=True).encode()).hexdigest()
    if before != {"rules": {".read": False, ".write": False}} and previous != "62896672b4a6d78a88fa47062acc0b6292b8eabc91ab8f95284554035895dbb1":
        raise SystemExit("Unexpected existing rules. Review the changes first.")
    with urllib.request.urlopen(urllib.request.Request(RULES, headers=HEADERS, data=source, method="PUT"), timeout=20) as reply:
        print("PUT", HOST, reply.status)
if current() != expected:
    raise SystemExit("Deployed rules differ from the local version")
try:
    urllib.request.urlopen(HOST + "/active.json", timeout=10)
except urllib.error.HTTPError as error:
    if error.code not in (401, 403):
        raise
else:
    raise SystemExit("Unexpected anonymous read access")
print("PASS remote rules match and unauthenticated reads are denied")
