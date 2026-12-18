#!/usr/bin/env python3
"""Prepare free excerpts and publish a separate, access-controlled video edition.

Run preparation through codex-heavy-task; --prepared uploads only. Source files and the old catalog remain unchanged.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.parse
import urllib.request
import urllib.error

BUCKET = "itquiz-9b027.firebasestorage.app"
TOKEN = "5dce6319-8cd5-4dc7-858a-b066e63ef0ab"
PUBLIC = "learning-videos/access-v1/"
PRIVATE = "learning-videos/premium-v1/"
ORIGINAL = "learning-videos/itpassport-v1/"


EXAMS = {"manifest.json": "ITパスポート", "manifest-fe.json": "基本情報技術者試験",
         "manifest-ap.json": "応用情報技術者試験"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("edition", type=Path)
    parser.add_argument("--upload", action="store_true")
    parser.add_argument("--only-topic", action="append", default=[])
    parser.add_argument("--manifest-name", default="manifest.json", choices=EXAMS)
    parser.add_argument("--media-only", action="store_true", help="Stage and verify all media without publishing the catalog")
    parser.add_argument("--publish-manifest-only", action="store_true", help="Publish a catalog only after a successful media-only run")
    parser.add_argument("--prepared", action="store_true", help="Skip media preparation after a successful preparation-only run")
    args = parser.parse_args()
    assert not (args.media_only and args.publish_manifest_only)
    manifest_path = args.edition / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    expected_exam = EXAMS[args.manifest_name]
    if args.upload:
        assert manifest["exam"] == expected_exam, "Catalog destination does not match exam"
    selected = set(args.only_topic)
    assert selected <= {topic["id"] for topic in manifest["topics"]}, "Unknown selected topic"
    media = []
    for topic in manifest["topics"]:
        if selected and topic["id"] not in selected:
            continue
        main_clip = topic["main"]
        preview = main_clip["preview"]
        output = args.edition / preview["file"]
        if not args.prepared and not output.exists():
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-threads", "1", "-i", str(args.source / main_clip["file"]),
                            "-t", str(preview["seconds"]), "-map", "0:v:0", "-map", "0:a:0",
                            "-c", "copy", "-movflags", "+faststart", str(output)], check=True)
        if not args.prepared:
            info = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                                       "-of", "json", str(output)]))
            duration = float(info["format"]["duration"])
            assert abs(duration - preview["seconds"]) < .15, (preview, duration)
        else:
            assert output.is_file(), "Prepare media with codex-heavy-task before upload"
        media.append((PUBLIC + preview["file"], output, True, False))
        for clip in [main_clip] + topic["shorts"]:
            free = clip["access"] == "free"
            media.append(((PUBLIC if free else PRIVATE) + clip["file"], args.source / clip["file"], free, True))
    if not args.upload:
        print(json.dumps({"prepared": len(manifest["topics"]), "objects": len(media)}))
        return
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    base = "https://storage.googleapis.com/storage/v1/b/" + BUCKET + "/o/"

    def request(url, method="GET", data=None, content_type="application/json", missing_ok=False):
        if isinstance(data, dict):
            data = json.dumps(data).encode()
        headers = {"Authorization": "Bearer " + token, "Content-Type": content_type,
                   "x-goog-user-project": "itquiz-9b027"}
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data=data, method=method, headers=headers), timeout=90) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if missing_ok and error.code == 404:
                return None
            raise RuntimeError(str(error.code) + ": " + error.read().decode()) from None

    def metadata(name, free, content_type="video/mp4"):
        return {"name": name, "contentType": content_type,
                "cacheControl": "no-cache" if content_type == "application/json" else
                    "public,max-age=3600" if free else "private,max-age=0,no-store",
                "metadata": {"firebaseStorageDownloadTokens": TOKEN} if free else {}}

    def upload(name, file, meta, generation="0"):
        boundary = "itquest-video-access-boundary"
        body = ("--" + boundary + "\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n" + json.dumps(meta) +
                "\r\n--" + boundary + "\r\nContent-Type: " + meta["contentType"] + "\r\n\r\n").encode()
        body += file.read_bytes() + ("\r\n--" + boundary + "--\r\n").encode()
        return request("https://storage.googleapis.com/upload/storage/v1/b/" + BUCKET +
                       "/o?uploadType=multipart&ifGenerationMatch=" + generation + "&name=" + urllib.parse.quote(name, safe=""), "POST", body,
                       "multipart/related; boundary=" + boundary)

    manifest_name = PUBLIC + args.manifest_name
    manifest_object = base + urllib.parse.quote(manifest_name, safe="")
    previous_manifest = request(manifest_object, missing_ok=True)
    if selected:
        assert previous_manifest, "A partial publication requires an existing verified catalog"
        remote_catalog = request(manifest_object + "?alt=media&generation=" + previous_manifest["generation"])
        assert [topic for topic in remote_catalog["topics"] if topic["id"] not in selected] == [
            topic for topic in manifest["topics"] if topic["id"] not in selected], "Unselected catalog entries changed"
    report_path = args.edition / "delivery-media.json"
    if args.publish_manifest_only:
        staged = json.loads(report_path.read_text())
        assert staged["manifestSHA256"] == hashlib.sha256(manifest_path.read_bytes()).hexdigest()
        assert len(staged["objects"]) == len(media)
        for entry in staged["objects"]:
            current = request(base + urllib.parse.quote(entry["file"], safe=""))
            assert current["md5Hash"] == entry["md5"] and current["generation"] == entry["generation"]
            assert bool(current.get("metadata", {}).get("firebaseStorageDownloadTokens")) == entry["free"]
        media = []
    report = []
    for name, file, free, copy in media:
        expected = base64.b64encode(hashlib.md5(file.read_bytes()).digest()).decode()
        encoded = urllib.parse.quote(name, safe="")
        meta = metadata(name, free)
        previous = request(base + encoded, missing_ok=True)
        if previous:
            assert previous["md5Hash"] == expected, "Refusing to overwrite an existing lesson: " + name
        if copy and manifest["exam"] == "ITパスポート" and "_short" in file.stem:
            source = urllib.parse.quote(ORIGINAL + file.name, safe="")
            original = request(base + source, missing_ok=True)
            if original:
                assert original["md5Hash"] == expected, "Published source changed: " + file.name
        if not previous:
            check = upload(name, file, meta)
        else:
            desired_token = TOKEN if free else None
            if previous.get("cacheControl") != meta["cacheControl"] or previous.get("metadata", {}).get("firebaseStorageDownloadTokens") != desired_token:
                request(base + encoded + "?ifMetagenerationMatch=" + previous["metageneration"], "PATCH",
                        {"cacheControl": meta["cacheControl"], "metadata": {"firebaseStorageDownloadTokens": desired_token}})
                check = request(base + encoded)
            else:
                check = previous
        assert check["md5Hash"] == expected
        assert bool(check.get("metadata", {}).get("firebaseStorageDownloadTokens")) == free
        public_url = "https://firebasestorage.googleapis.com/v0/b/" + BUCKET + "/o/" + encoded + "?alt=media&token=" + TOKEN
        anonymous_status = None
        try:
            with urllib.request.urlopen(urllib.request.Request(public_url, headers={"Range": "bytes=0-127"}), timeout=30) as response:
                anonymous_status = response.status
                response.read(128)
        except urllib.error.HTTPError as error:
            anonymous_status = error.code
        assert anonymous_status == 206 if free else anonymous_status in (401, 403)
        report.append({"file": name, "md5": expected, "free": free, "anonymousHTTP": anonymous_status, "generation": check["generation"], "uploaded": not bool(previous)})
        print(json.dumps(report[-1]), flush=True)
    if not args.publish_manifest_only:
        report_path.write_text(json.dumps({"objects": report, "manifestSHA256": hashlib.sha256(manifest_path.read_bytes()).hexdigest()}, indent=2))
    if args.media_only:
        return
    publication = upload(manifest_name, manifest_path, metadata(manifest_name, True, "application/json"),
           previous_manifest["generation"] if previous_manifest else "0")
    report_name = "delivery-cutoff-update.json" if selected else "delivery.json"
    public_manifest = "https://firebasestorage.googleapis.com/v0/b/" + BUCKET + "/o/" + urllib.parse.quote(manifest_name, safe="") + "?alt=media&token=" + TOKEN
    with urllib.request.urlopen(public_manifest, timeout=30) as response:
        assert response.status == 200 and response.read() == manifest_path.read_bytes()
    publication_report = {"objects": report, "manifest": manifest, "manifestGeneration": publication["generation"], "verifiedPublicCatalog": True}
    (args.edition / report_name).write_text(json.dumps(publication_report, indent=2))
    print(json.dumps({"publishedCatalog": manifest_name, "topics": len(manifest["topics"]), "generation": publication["generation"]}), flush=True)


if __name__ == "__main__":
    main()
