#!/usr/bin/env python3
"""Grant or revoke video-only developer access using administrator credentials."""
import argparse
import json
import subprocess
import time
import urllib.parse
import urllib.request

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--uid", required=True, help="Firebase account ID of the development device")
parser.add_argument("--days", type=int, default=90)
parser.add_argument("--disable", action="store_true")
args = parser.parse_args()
if not args.uid or "/" in args.uid or not 1 <= args.days <= 365:
    parser.error("Specify one Firebase UID and a duration between 1 and 365 days")
project = "itquiz-9b027"
endpoint = (f"https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents/"
            "learningVideoDevelopers/" + urllib.parse.quote(args.uid, safe=""))
now = int(time.time() * 1000)
fields = {
    "enabled": {"booleanValue": not args.disable},
    "expiresAt": {"integerValue": str(now if args.disable else now + args.days * 86400000)},
    "updatedAt": {"integerValue": str(now)},
}
token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
request = urllib.request.Request(endpoint, json.dumps({"fields": fields}).encode(), method="PATCH",
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
with urllib.request.urlopen(request, timeout=30) as response:
    saved = json.load(response)["fields"]
assert all(saved[key] == value for key, value in fields.items())
print(json.dumps({"project": project, "enabled": not args.disable, "expiresAt": fields["expiresAt"]["integerValue"],
                  "readbackVerified": True}))
