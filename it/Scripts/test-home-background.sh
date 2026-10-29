#!/bin/sh
set -eu
BACKGROUND_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BACKGROUND_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/home-background-tests.XXXXXX")
trap 'rm -rf "$BACKGROUND_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$BACKGROUND_APP_ROOT/App/HomeH1/HomeBackgroundAppearance.swift" \
  "$BACKGROUND_APP_ROOT/Tests/HomeBackgroundAppearanceTests.swift" \
  -o "$BACKGROUND_TEST_DIR/home-background-tests"
"$BACKGROUND_TEST_DIR/home-background-tests"
python3 - "$BACKGROUND_APP_ROOT" <<'PY'
import json
import pathlib
import sys

assets = pathlib.Path(sys.argv[1]) / "Assets.xcassets"
names = ["HomeH1BackgroundMeadow"] + [
    "HomeBackgroundMeadow" + theme
    for theme in ["Spring", "Autumn", "Winter", "NewYear", "SummerFestival", "Halloween", "Christmas"]
]
for name in names:
    for suffix in ["Morning", "", "Evening", "Night"]:
        folder = assets / (name + suffix + ".imageset")
        catalog = json.loads((folder / "Contents.json").read_text())
        image = folder / catalog["images"][0]["filename"]
        assert image.is_file() and image.stat().st_size > 0, image
        assert image.read_bytes().startswith((b"\x89PNG\r\n\x1a\n", b"\xff\xd8")), image
print("Home time backgrounds: 32 asset references verified")
PY
