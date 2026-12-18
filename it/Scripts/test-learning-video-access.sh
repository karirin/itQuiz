#!/bin/sh
set -eu
VIDEO_ACCESS_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_ACCESS_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/video-access-tests.XXXXXX")
trap 'rm -rf "$VIDEO_ACCESS_TEST_DIR"' EXIT HUP INT TERM
sed '/^import StoreKit$/d; /^import FirebaseAuth$/d; /^import FirebaseCore$/d' \
  "$VIDEO_ACCESS_ROOT/Quiz/LearningVideoAccess.swift" > "$VIDEO_ACCESS_TEST_DIR/Access.swift"
for configuration in Debug Release; do
  if [ "$configuration" = Debug ]; then set -- -D DEBUG; else set --; fi
  /Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc -swift-version 5 "$@" \
    "$VIDEO_ACCESS_TEST_DIR/Access.swift" "$VIDEO_ACCESS_ROOT/Tests/LearningVideoAccessTests.swift" \
    -o "$VIDEO_ACCESS_TEST_DIR/$configuration"
  "$VIDEO_ACCESS_TEST_DIR/$configuration"
done
