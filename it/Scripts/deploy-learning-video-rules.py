#!/usr/bin/env python3
"""Deploy the deny-all client rules to the dedicated video bucket only."""
import json
from pathlib import Path
import subprocess
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "itquiz-9b027"
BUCKET = "itquiz-9b027.firebasestorage.app"


def main():
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json",
               "x-goog-user-project": PROJECT}
    base = "https://firebaserules.googleapis.com/v1/projects/" + PROJECT

    def request(url, data=None, method=None):
        body = json.dumps(data).encode() if data is not None else None
        with urllib.request.urlopen(urllib.request.Request(url, data=body, headers=headers, method=method), timeout=30) as response:
            return json.load(response)

    release_url = base + "/releases/firebase.storage/" + BUCKET
    try:
        previous = request(release_url)
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
        previous = None
    source = {"files": [{"name": "storage.learning-videos.rules",
                         "content": (ROOT / "storage.learning-videos.rules").read_text()}]}
    validation = request(base + ":test", {"source": source, "testSuite": {"testCases": []}}, "POST")
    assert not validation.get("issues"), validation
    ruleset = request(base + "/rulesets", {"source": source}, "POST")
    body = {"name": "projects/" + PROJECT + "/releases/firebase.storage/" + BUCKET,
            "rulesetName": ruleset["name"]}
    if previous:
        request(release_url, {"release": body, "updateMask": "ruleset_name"}, "PATCH")
    else:
        request(base + "/releases", body, "POST")
    readback = request(release_url)
    assert readback["rulesetName"] == ruleset["name"]
    report = {"validation": validation, "release": readback}
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
