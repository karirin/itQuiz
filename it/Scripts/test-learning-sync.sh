#!/bin/sh
set -eu
SYNC_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SYNC_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/learning-sync-tests.XXXXXX")
trap 'rm -rf "$SYNC_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$SYNC_APP_ROOT/Quiz/QuizQuestion.swift" \
  "$SYNC_APP_ROOT/Quiz/ReviewQuestionContent.swift" \
  "$SYNC_APP_ROOT/Quiz/HomeLearningActivity.swift" \
  "$SYNC_APP_ROOT/Quiz/DailyReviewStore.swift" \
  "$SYNC_APP_ROOT/Quiz/DailyQuickQuizStore.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningEntryContext.swift" \
  "$SYNC_APP_ROOT/Quiz/ReviewAccessPolicy.swift" \
  "$SYNC_APP_ROOT/Quiz/ReviewSyncPayload.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningAnalytics.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningSyncQueue.swift" \
  "$SYNC_APP_ROOT/Tests/LearningSyncTests.swift" \
  -o "$SYNC_TEST_DIR/learning-sync-tests"
"$SYNC_TEST_DIR/learning-sync-tests"
