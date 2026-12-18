#!/usr/bin/env python3
"""Probe the deployed authorization boundary without a purchase or analytics event."""
import json
import plistlib
from pathlib import Path
import urllib.error
import urllib.request

root = Path(__file__).resolve().parents[1]
config = plistlib.loads((root / "GoogleService-Info.plist").read_bytes())
api_key = config["API_KEY"]
endpoint = "https://us-central1-itquiz-9b027.cloudfunctions.net/learningVideoAccess"
report = {}


def post(url, data, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    try:
        with urllib.request.urlopen(urllib.request.Request(url, json.dumps(data).encode(), headers=headers), timeout=45) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


status, result = post(endpoint, {"data": {"file": "dns.mp4", "signedTransaction": "forged" * 10}})
assert status == 401 and result["error"]["status"] == "UNAUTHENTICATED", (status, result)
report["unauthenticated"] = status
status, signup = post("https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + api_key, {"returnSecureToken": True})
assert status == 200, (status, signup)
try:
    for label, data, expected in [
        ("forgedPurchase", {"file": "dns.mp4", "signedTransaction": "forged" * 10}, "PERMISSION_DENIED"),
        ("clientBoolean", {"file": "dns.mp4", "isSubscribed": True}, "INVALID_ARGUMENT"),
        ("pathTraversal", {"file": "../dns.mp4", "signedTransaction": "forged" * 10}, "INVALID_ARGUMENT"),
    ]:
        status, result = post(endpoint, {"data": data}, signup["idToken"])
        assert status in (400, 403) and result["error"]["status"] == expected, (label, status, result)
        report[label] = {"http": status, "status": expected}
finally:
    status, result = post("https://identitytoolkit.googleapis.com/v1/accounts:delete?key=" + api_key, {"idToken": signup["idToken"]})
    assert status == 200, "Temporary probe account cleanup failed"
    report["probeAccountDeleted"] = True
(root / "output/video-premium-20261208/production-auth-verification.json").write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
