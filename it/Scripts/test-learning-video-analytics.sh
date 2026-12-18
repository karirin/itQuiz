#!/bin/sh
set -eu
VIDEO_ANALYTICS_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_ANALYTICS_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/video-analytics-tests.XXXXXX")
trap 'rm -rf "$VIDEO_ANALYTICS_TEST_DIR"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_ANALYTICS_ROOT/Quiz/LearningVideoCatalog.swift" \
  "$VIDEO_ANALYTICS_ROOT/Quiz/LearningVideoAnalytics.swift" \
  "$VIDEO_ANALYTICS_ROOT/Tests/LearningVideoAnalyticsTests.swift" \
  -o "$VIDEO_ANALYTICS_TEST_DIR/analytics-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_ANALYTICS_TEST_DIR/analytics-tests"
