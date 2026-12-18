#!/bin/sh
set -eu
VIDEO_LAYOUT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_LAYOUT_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/video-layout-tests.XXXXXX")
trap 'rm -rf "$VIDEO_LAYOUT_TEST_DIR"' EXIT HUP INT TERM
python3 - "$VIDEO_LAYOUT_ROOT" "$VIDEO_LAYOUT_TEST_DIR" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
source = (root / 'Quiz/LearningVideoPlayback.swift').read_text()
layout = source.split('enum LearningVideoControlsLayout {', 1)[1].split('struct LearningNativeVideoPlayer:', 1)[0]
(out / 'Layout.swift').write_text('import Foundation\nimport AVFoundation\nenum LearningVideoControlsLayout {' + layout)
PY
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_LAYOUT_TEST_DIR/Layout.swift" "$VIDEO_LAYOUT_ROOT/Tests/LearningVideoControlsLayoutTests.swift" \
  -o "$VIDEO_LAYOUT_TEST_DIR/layout-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_LAYOUT_TEST_DIR/layout-tests"
