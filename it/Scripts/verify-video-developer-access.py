#!/usr/bin/env python3
"""Verify deployed developer access with a temporary account and revocable grant."""
import json
import plistlib
from pathlib import Path
import subprocess
import time
import urllib.error
import urllib.request

root = Path(__file__).resolve().parents[1]
api_key = plistlib.loads((root / "GoogleService-Info.plist").read_bytes())["API_KEY"]
endpoint = "https://us-central1-itquiz-9b027.cloudfunctions.net/learningVideoAccess"
admin_token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
report = {}


def call(url, data=None, token=None, method="POST"):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = urllib.request.Request(url, json.dumps(data).encode() if data is not None else None,
                                     headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def denied(data, token, expected):
    status, result = call(endpoint, {"data": data}, token)
    assert result.get("error", {}).get("status") == expected, (status, result.get("error"))
    return {"http": status, "status": expected}


status, account = call("https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + api_key,
                       {"returnSecureToken": True})
assert status == 200, "Temporary Firebase account creation failed"
grant_url = ("https://firestore.googleapis.com/v1/projects/itquiz-9b027/databases/(default)/documents/"
             "learningVideoDevelopers/" + account["localId"])
grant_created = False
try:
    data = {"file": "dns.mp4", "developerMode": True}
    report["unauthenticated"] = denied(data, None, "UNAUTHENTICATED")
    report["unregistered"] = denied(data, account["idToken"], "PERMISSION_DENIED")
    expires = int(time.time() * 1000) + 600000
    grant = {"fields": {"enabled": {"booleanValue": True}, "expiresAt": {"integerValue": str(expires)}}}
    status, _ = call(grant_url, grant, account["idToken"], "PATCH")
    assert status == 403, "A client must never register itself as a developer"
    report["clientCannotGrantAccess"] = status
    status, _ = call(grant_url, grant, admin_token, "PATCH")
    assert status == 200, "Administrator grant creation failed"
    grant_created = True
    report["registeredPlayback"] = {}
    for file in ["dns.mp4", "dns_short2.mp4", "dns_short3.mp4"]:
        status, result = call(endpoint, {"data": {"file": file, "developerMode": True}}, account["idToken"])
        assert status == 200 and "url" in result.get("result", {}), (file, status, result.get("error"))
        assert int(time.time() * 1000) < result["result"]["expiresAt"] <= expires
        request = urllib.request.Request(result["result"]["url"], headers={"Range": "bytes=0-31"})
        with urllib.request.urlopen(request, timeout=45) as response:
            chunk = response.read(64)
            assert response.status == 206 and len(chunk) == 32 and b"ftyp" in chunk
            report["registeredPlayback"][file] = {"http": response.status, "bytes": len(chunk), "mp4": True}
    report["pathTraversal"] = denied({"file": "../dns.mp4", "developerMode": True}, account["idToken"], "INVALID_ARGUMENT")
    report["purchaseStillRequired"] = denied({"file": "dns.mp4", "isSubscribed": True}, account["idToken"], "INVALID_ARGUMENT")
    status, _ = call(grant_url, token=admin_token, method="DELETE")
    assert status == 200, "Grant cleanup failed"
    grant_created = False
    report["revokedDeveloper"] = denied(data, account["idToken"], "PERMISSION_DENIED")
    report["forgedPurchase"] = denied({"file": "dns.mp4", "signedTransaction": "forged" * 10},
                                      account["idToken"], "PERMISSION_DENIED")
finally:
    if grant_created:
        status, _ = call(grant_url, token=admin_token, method="DELETE")
        assert status == 200, "Temporary grant cleanup failed"
    status, _ = call("https://identitytoolkit.googleapis.com/v1/accounts:delete?key=" + api_key,
                     {"idToken": account["idToken"]})
    assert status == 200, "Temporary account cleanup failed"
    report["temporaryAccountAndGrantDeleted"] = True
output = root / "output/video-developer-playback-20261208"
output.mkdir(parents=True, exist_ok=True)
(output / "production-verification.json").write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
