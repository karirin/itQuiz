#!/bin/sh
set -eu
STREAK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
STREAK_TEST_OUTPUT="$STREAK_ROOT/output/lime-streak-implementation/tests"
mkdir -p "$STREAK_TEST_OUTPUT"
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$STREAK_ROOT/LimeStreakShared/LimeStreakModel.swift" \
  "$STREAK_ROOT/Tests/LimeStreakTests.swift" \
  -o "$STREAK_TEST_OUTPUT/lime-streak-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$STREAK_TEST_OUTPUT/lime-streak-tests"
/Users/apple/.codex/bin/codex-heavy-task -- node --test --test-concurrency=2 \
  "$STREAK_ROOT/../functions/test/lime-streak-activities.test.js"
