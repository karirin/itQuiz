#!/usr/bin/env python3
"""Freeze and verify the narrowly scoped video-premium release inputs/artifact."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import subprocess

root = Path(__file__).resolve().parents[1]
out = root / "output/video-premium-20261208"
source = out / "release-source"
files = ["Quiz/LearningVideoCatalog.swift", "Quiz/LearningVideoStore.swift", "Quiz/LearningVideoPlayback.swift",
         "Quiz/LearningVideoLibraryView.swift", "Quiz/LearningVideoAccess.swift", "Quiz/LearningVideoPremiumOverlay.swift",
         "App/PreView.swift", "Info.plist"]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--freeze", action="store_true")
args = parser.parse_args()


def digest(file):
    result = hashlib.sha256()
    with file.open("rb") as data:
        while block := data.read(1024 * 1024):
            result.update(block)
    return result.hexdigest()


if args.freeze:
    baseline = json.loads((root / "output/learning-videos-29-20261207/source-manifest.json").read_text())
    actual = {str(p.relative_to(source)): digest(p) for p in source.rglob("*") if p.is_file()}
    changed = {key for key, value in actual.items() if baseline.get(key) != value}
    assert changed == {"it/" + name for name in files}, changed
    assert not set(baseline) - set(actual), "Release inputs removed"
    for name in files[:-1]:
        assert (root / name).read_bytes() == (source / "it" / name).read_bytes(), name
    original_info = plistlib.loads((root / "output/learning-videos-29-20261207/release-source/it/Info.plist").read_bytes())
    new_info = plistlib.loads((source / "it/Info.plist").read_bytes())
    original_info["ITQuestVideoManifestURL"] = new_info["ITQuestVideoManifestURL"]
    assert new_info == original_info, "Unexpected release plist change"
    (out / "source-manifest.json").write_text(json.dumps(actual, indent=2))
    print(json.dumps({"inputs": len(actual), "changed": sorted(changed)}))
else:
    expected = json.loads((out / "source-manifest.json").read_text())
    actual = {str(p.relative_to(source)): digest(p) for p in source.rglob("*") if p.is_file()}
    assert expected == actual, "Frozen release inputs changed"
    app = out / "IT-10.29-25.xcarchive/Products/Applications/it.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    widget = plistlib.loads((app / "PlugIns/LimeStreakWidgets.appex/Info.plist").read_bytes())
    assert info["CFBundleShortVersionString"] == "10.29" and info["CFBundleVersion"] == "25"
    assert widget["CFBundleShortVersionString"] == "10.29" and widget["CFBundleVersion"] == "25"
    assert info["CFBundleIdentifier"] == "Swift-Beginners-app.it"
    assert "learning-videos%2Faccess-v1%2Fmanifest.json" in info["ITQuestVideoManifestURL"]
    config = plistlib.loads((app / "GoogleService-Info.plist").read_bytes())
    assert config["PROJECT_ID"] == "itquiz-9b027"
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
    assets = json.loads(subprocess.check_output(["xcrun", "assetutil", "--info", str(app / "Assets.car")]))
    names = {item.get("Name") for item in assets}
    thumbnails = json.loads((root / "output/learning-videos-29-20261207/thumbnails.json").read_text())
    assert len(thumbnails) == 116 and all(item["asset"] in names for item in thumbnails)
    lesson_files = {clip["file"] for topic in json.loads((root / "../functions/learning-video-catalog.json").read_text())["topics"]
                    for clip in [topic["main"]] + topic["shorts"] + [topic["main"]["preview"]]}
    assert not [p for p in app.rglob("*.mp4") if p.name in lesson_files]
    subprocess.run(["python3", str(source / "it/Scripts/verify-production-artwork.py"), str(app)], check=True)
    report = {"version": "10.29", "build": "25", "inputs": len(actual), "signature": "deep strict passed",
              "compiledThumbnails": 116, "bundledLessonMP4s": 0, "project": config["PROJECT_ID"], "appReviewSubmitted": False}
    (out / "archive-verification.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report))
