#!/usr/bin/env python3
"""Extract bundled stills. Run through codex-heavy-task; never downloads videos."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("source", type=Path, help="Original app_videos folder")
parser.add_argument("--manifest", type=Path, help="Published catalog, if different from the source folder")
parser.add_argument("--assets", type=Path, default=Path(__file__).resolve().parents[1] / "Assets.xcassets")
parser.add_argument("--report", type=Path, required=True)
args = parser.parse_args()
manifest = json.loads((args.manifest or args.source / "manifest.json").read_text())
clips = [clip for topic in manifest["topics"] for clip in [topic["main"], *topic["shorts"]]]
assert len({clip["file"] for clip in clips}) == len(clips)
for clip in clips:
    assert re.fullmatch(r"[a-zA-Z0-9_-]+\.mp4", clip["file"]), clip["file"]
    assert (args.source / clip["file"]).is_file(), clip["file"]
    assert clip["seconds"] > 0

records = []
for clip in clips:
    source = args.source / clip["file"]
    timestamp = min(12 if "_short" in source.stem else 18, clip["seconds"] * 0.4)
    name = "LearningVideoThumbnail_" + source.stem
    directory = args.assets / (name + ".imageset")
    directory.mkdir(parents=True, exist_ok=True)
    image = directory / "thumbnail.jpg"
    subprocess.run(["/opt/homebrew/bin/ffmpeg", "-hide_banner", "-loglevel", "error",
                    "-threads", "1", "-ss", str(timestamp), "-i", str(source),
                    "-frames:v", "1", "-vf", "scale=480:-2", "-q:v", "3", "-threads", "1", "-y", str(image)], check=True)
    assert image.stat().st_size > 1000
    (directory / "Contents.json").write_text(json.dumps({
        "images": [{"filename": image.name, "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    records.append({"file": clip["file"], "asset": name, "seconds": timestamp,
                    "sourceSHA256": hashlib.sha256(source.read_bytes()).hexdigest(),
                    "imageSHA256": hashlib.sha256(image.read_bytes()).hexdigest(),
                    "imageBytes": image.stat().st_size})
args.report.parent.mkdir(parents=True, exist_ok=True)
args.report.write_text(json.dumps(records, indent=2) + "\n")
print(f"Prepared {len(records)} thumbnails, {sum(r['imageBytes'] for r in records)} bytes")
