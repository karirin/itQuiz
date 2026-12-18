#!/usr/bin/env python3
"""Publish unchanged MP4s first, then atomically replace the original manifest.

Uses the existing gcloud login. No media conversion, IAM change or rule deployment.
Existing media filenames are immutable; use a new filename for a revised video.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.error
import urllib.parse
import urllib.request
import uuid
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "itquiz-9b027"
BUCKET = "itquiz-9b027.firebasestorage.app"
PREFIX = "learning-videos/itpassport-v1/"
REMOTE_MANIFEST = "manifest_v1.json"
DOWNLOAD_TOKEN = "5dce6319-8cd5-4dc7-858a-b066e63ef0ab"


def validate(source, manifest_path):
    data = manifest_path.read_bytes()
    assert len(data) < 2_000_000, "Manifest exceeds the app's catalog limit"
    catalog = json.loads(data)
    assert catalog["exam"] == "ITパスポート" and catalog["topics"], "Invalid exam/topics"
    files, ids = [], set()
    for topic in catalog["topics"]:
        assert all(isinstance(topic.get(key), str) and topic[key] for key in ["id", "title", "category"])
        assert topic["id"] and topic["id"] not in ids and topic["title"] and topic["category"]
        ids.add(topic["id"])
        for clip in [topic["main"]] + topic["shorts"]:
            name = clip["file"]
            assert isinstance(name, str)
            assert clip.get("title") is None or isinstance(clip["title"], str)
            assert name.endswith(".mp4") and not name.startswith(".") and ".." not in name
            assert "/" not in name and "\\" not in name and not any(unicodedata.category(c) == "Cc" for c in name)
            assert name not in files and type(clip["seconds"]) in (int, float) and 0 < clip["seconds"] < float("inf")
            assert (source / name).is_file(), f"Missing {name}"
            files.append(name)
    return data, files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--manifest", type=Path, required=True, help="Explicit source catalog, e.g. manifest_v1.json; never inferred from the video folder")
    parser.add_argument("--upload", action="store_true")
    parser.add_argument("--setup-storage", action="store_true", help="Create the missing default Firebase bucket once")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if args.upload:
        parser.error("公開URLによる旧配信への追加は終了しました。有料動画を再公開しないよう、publish-learning-video-access.py を使用してください。")
    manifest, files = validate(args.source, args.manifest)
    print(f"Validated {len(files)} MP4s / {sum((args.source / f).stat().st_size for f in files):,} bytes", flush=True)
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()

    def request(url, *, method="GET", data=None, headers=None, authenticated=True):
        headers = dict(headers or {})
        if authenticated:
            headers["Authorization"] = "Bearer " + token
        return urllib.request.urlopen(urllib.request.Request(url, data=data, headers=headers, method=method), timeout=120)

    if args.setup_storage:
        url = f"https://firebasestorage.googleapis.com/v1alpha/projects/{PROJECT}/defaultBucket"
        with request(url, method="POST", data=json.dumps({"location": "US-CENTRAL1"}).encode(),
                     headers={"Content-Type": "application/json"}) as response:
            result = json.load(response)
        print("Firebase Storage ready:", result.get("name"), flush=True)

    def metadata(name):
        url = f"https://storage.googleapis.com/storage/v1/b/{BUCKET}/o/" + urllib.parse.quote(PREFIX + name, safe="")
        try:
            with request(url) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            raise

    def upload(name, data, previous):
        boundary = uuid.uuid4().hex
        content_type = "application/json" if name == REMOTE_MANIFEST else "video/mp4"
        meta = {"name": PREFIX + name, "contentType": content_type,
                "cacheControl": "no-cache" if name == REMOTE_MANIFEST else "public,max-age=31536000,immutable",
                "metadata": {"firebaseStorageDownloadTokens": DOWNLOAD_TOKEN}}
        body = (f"--{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".encode()
                + json.dumps(meta).encode() + f"\r\n--{boundary}\r\nContent-Type: {content_type}\r\n\r\n".encode()
                + data + f"\r\n--{boundary}--\r\n".encode())
        generation = previous["generation"] if previous else "0"
        url = f"https://storage.googleapis.com/upload/storage/v1/b/{BUCKET}/o?uploadType=multipart&ifGenerationMatch={generation}"
        with request(url, method="POST", data=body, headers={"Content-Type": "multipart/related; boundary=" + boundary}) as response:
            return json.load(response)

    report = {"project": PROJECT, "bucket": BUCKET, "prefix": PREFIX,
              "sourceManifest": str(args.manifest.resolve()),
              "manifestSHA256": hashlib.sha256(manifest).hexdigest(),
              "topics": len(json.loads(manifest)["topics"]), "files": []}
    # Publish manifest last: no client can discover a half-uploaded topic.
    for name in files + [REMOTE_MANIFEST]:
        data = manifest if name == REMOTE_MANIFEST else (args.source / name).read_bytes()
        md5 = base64.b64encode(hashlib.md5(data).digest()).decode()
        existing = metadata(name)
        same = existing and existing.get("md5Hash") == md5
        if existing and not same and name != REMOTE_MANIFEST:
            raise SystemExit(f"Refusing to replace existing MP4 {name}; publish a new filename instead")
        if not same or (existing.get("metadata", {}).get("firebaseStorageDownloadTokens") != DOWNLOAD_TOKEN):
            if not args.upload:
                raise SystemExit(f"Not published: {name}; run with --upload")
            existing = upload(name, data, existing)
            print("Published", name, flush=True)
        # Anonymous URL verification includes Range requests required by AVPlayer.
        url = f"https://firebasestorage.googleapis.com/v0/b/{BUCKET}/o/" + urllib.parse.quote(PREFIX + name, safe="")
        url += "?alt=media&token=" + DOWNLOAD_TOKEN
        with request(url, authenticated=False) as response:
            digest = hashlib.sha256()
            while block := response.read(1024 * 1024):
                digest.update(block)
        assert digest.hexdigest() == hashlib.sha256(data).hexdigest(), f"Content mismatch: {name}"
        if name != REMOTE_MANIFEST:
            with request(url, headers={"Range": "bytes=0-1023"}, authenticated=False) as response:
                assert response.status == 206 and len(response.read()) == 1024, f"Range failed: {name}"
        report["files"].append({"name": name, "bytes": len(data), "sha256": digest.hexdigest(),
                                "generation": existing["generation"], "range": name != REMOTE_MANIFEST})
        print("Verified", name, flush=True)
    report["verified"] = True
    if args.report:
        args.report.write_text(json.dumps(report, indent=2) + "\n")
    print("PASS: unchanged videos, manifest and anonymous byte-range delivery", flush=True)


if __name__ == "__main__":
    main()
