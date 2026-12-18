#!/bin/sh
set -eu
REVIEW_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
REVIEW_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/home-otomo-lines-tests.XXXXXX")
trap 'rm -rf "$REVIEW_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$REVIEW_APP_ROOT/Quiz/QuizQuestion.swift" \
  "$REVIEW_APP_ROOT/Quiz/OtomoWeekExperiment.swift" \
  "$REVIEW_APP_ROOT/Quiz/InitialPracticeContent.swift" \
  "$REVIEW_APP_ROOT/Quiz/ReviewQuestionContent.swift" \
  "$REVIEW_APP_ROOT/Quiz/HomeLearningActivity.swift" \
  "$REVIEW_APP_ROOT/Quiz/DailyReviewStore.swift" \
  "$REVIEW_APP_ROOT/Quiz/DailyQuickQuizStore.swift" \
  "$REVIEW_APP_ROOT/Quiz/LearningEntryContext.swift" \
  "$REVIEW_APP_ROOT/Quiz/LearningLibraryAccessPolicy.swift" \
  "$REVIEW_APP_ROOT/Gacha/LimitedGachaEvent.swift" \
  "$REVIEW_APP_ROOT/App/HomeH1/HomeOtomoSuggestion.swift" \
  "$REVIEW_APP_ROOT/App/HomeH1/HomeOtomoSpeechStyle.swift" \
  "$REVIEW_APP_ROOT/App/HomeH1/HomeOtomoLines.swift" \
  "$REVIEW_APP_ROOT/Tests/HomeOtomoLinesTests.swift" \
  -o "$REVIEW_TEST_DIR/home-otomo-lines-tests"
"$REVIEW_TEST_DIR/home-otomo-lines-tests"
