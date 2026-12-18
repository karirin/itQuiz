#!/bin/sh
set -eu
VIDEO_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/learning-video-tests.XXXXXX")
trap 'rm -rf "$VIDEO_TEST_DIR"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_APP_ROOT/Quiz/LearningVideoCatalog.swift" \
  "$VIDEO_APP_ROOT/Quiz/LearningVideoStore.swift" \
  "$VIDEO_APP_ROOT/Tests/LearningVideoCatalogTests.swift" \
  -o "$VIDEO_TEST_DIR/catalog-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_TEST_DIR/catalog-tests" \
  "${1:-$VIDEO_APP_ROOT/Tests/Fixtures/learning-videos-manifest.json}" \
  "${2:-$VIDEO_APP_ROOT/Tests/Fixtures/learning-videos-access-manifest.json}"

/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_APP_ROOT/Quiz/LearningVideoCatalog.swift" \
  "$VIDEO_APP_ROOT/Quiz/LearningVideoStore.swift" \
  "$VIDEO_APP_ROOT/Quiz/LearningVideoEndSuggestions.swift" \
  "$VIDEO_APP_ROOT/Tests/LearningVideoExamTests.swift" \
  -o "$VIDEO_TEST_DIR/exam-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_TEST_DIR/exam-tests" "$VIDEO_APP_ROOT"
