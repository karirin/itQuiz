#!/usr/bin/env python3
"""Revoke legacy public tokens for premium clips; retain every video object.

The metadata backup supports rollback. Free short-one URLs remain available.
"""
import argparse
import json
from pathlib import Path
import subprocess
import urllib.error
import urllib.parse
import urllib.request


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("catalog", type=Path)
    parser.add_argument("report", type=Path)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--object", action="append", default=[], help="Retire only these explicit object paths")
    args = parser.parse_args()
    catalog = json.loads(args.catalog.read_text())
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    bucket = "itquiz-9b027.firebasestorage.app"
    base = "https://storage.googleapis.com/storage/v1/b/" + bucket + "/o/"
    report = json.loads(args.report.read_text()) if args.report.exists() else {"objects": []}
    saved = {item["name"]: item for item in report["objects"]}

    def request(name, data=None, version=None):
        url = base + urllib.parse.quote(name, safe="")
        if version:
            url += "?ifMetagenerationMatch=" + version
        body = json.dumps(data).encode() if data is not None else None
        headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
        with urllib.request.urlopen(urllib.request.Request(url, data=body, headers=headers,
                                                         method="PATCH" if data is not None else "GET"), timeout=30) as response:
            return json.load(response)

    names = args.object or [prefix + clip["file"]
        for prefix in ["learning-videos/itpassport-v1/", "learning-videos/v1/"]
        for topic in catalog["topics"] for clip in [topic["main"]] + topic["shorts"]
        if clip["access"] == "premium"]
    for name in names:
        assert name.startswith("learning-videos/") and name.endswith(".mp4") and ".." not in name
        try:
            before = request(name)
        except urllib.error.HTTPError as error:
            if error.code == 404:
                continue
            raise
        if name not in saved:
            saved[name] = {"name": name, "before": before}
            report["objects"].append(saved[name])
            args.report.write_text(json.dumps(report, indent=2))
        if args.apply:
            if before.get("metadata", {}).get("firebaseStorageDownloadTokens"):
                request(name, {"metadata": {"firebaseStorageDownloadTokens": None},
                               "cacheControl": "private,max-age=0,no-store"}, before["metageneration"])
            after = request(name)
            assert not after.get("metadata", {}).get("firebaseStorageDownloadTokens")
            assert after["generation"] == before["generation"] and after["md5Hash"] == before["md5Hash"]
            old_token = saved[name]["before"].get("metadata", {}).get("firebaseStorageDownloadTokens", "").split(",")[0]
            url = "https://firebasestorage.googleapis.com/v0/b/" + bucket + "/o/" + urllib.parse.quote(name, safe="")
            url += "?alt=media&token=" + urllib.parse.quote(old_token)
            try:
                with urllib.request.urlopen(urllib.request.Request(url, headers={"Range": "bytes=0-127"}), timeout=30):
                    raise AssertionError("Legacy URL is still public: " + name)
            except urllib.error.HTTPError as error:
                assert error.code in (401, 403), (name, error.code)
                saved[name]["anonymousHTTP"] = error.code
            saved[name]["revoked"] = True
            args.report.write_text(json.dumps(report, indent=2))
        print(json.dumps({"name": name, "revoked": saved[name].get("revoked", False)}), flush=True)


if __name__ == "__main__":
    main()
