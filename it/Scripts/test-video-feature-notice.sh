#!/bin/sh
set -eu
VIDEO_NOTICE_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_NOTICE_OUT=$(mktemp -d "${TMPDIR:-/tmp}/video-feature-notice-tests.XXXXXX")
trap 'rm -rf "$VIDEO_NOTICE_OUT"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_NOTICE_ROOT/App/InitialLearningFlow.swift" \
  "$VIDEO_NOTICE_ROOT/App/HomeH1/VideoFeatureNoticeState.swift" \
  "$VIDEO_NOTICE_ROOT/App/HomeH1/LearningModeUpdateNoticeState.swift" \
  "$VIDEO_NOTICE_ROOT/Tests/VideoFeatureNoticeTests.swift" \
  -o "$VIDEO_NOTICE_OUT/notice-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_NOTICE_OUT/notice-tests"
