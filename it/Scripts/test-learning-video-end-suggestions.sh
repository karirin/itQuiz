#!/bin/sh
set -eu
VIDEO_END_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_END_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/video-end-tests.XXXXXX")
trap 'rm -rf "$VIDEO_END_TEST_DIR"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_END_ROOT/Quiz/LearningVideoCatalog.swift" \
  "$VIDEO_END_ROOT/Quiz/LearningVideoEndSuggestions.swift" \
  "$VIDEO_END_ROOT/Tests/LearningVideoEndSuggestionsTests.swift" \
  -o "$VIDEO_END_TEST_DIR/end-suggestions-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_END_TEST_DIR/end-suggestions-tests" \
  "${1:-$VIDEO_END_ROOT/Tests/Fixtures/learning-videos-manifest.json}"
