#!/bin/sh
set -eu
VIDEO_PRACTICE_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_PRACTICE_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/learning-video-practice.XXXXXX")
trap 'rm -rf "$VIDEO_PRACTICE_TEST_DIR"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- python3 -B "$VIDEO_PRACTICE_ROOT/QuestionSources/VideoPractice/build.py" --check
/Users/apple/.codex/bin/codex-heavy-task -- python3 -B "$VIDEO_PRACTICE_ROOT/Tests/LearningVideoPracticeBankTests.py"
cp "$VIDEO_PRACTICE_ROOT/Quiz/LearningVideoPracticeBank.json" "$VIDEO_PRACTICE_TEST_DIR/"
# Compile the actual dungeon lists and level identifiers without initializing SwiftUI.
{
  echo 'import Foundation'
  sed -n '/^enum QuizLevel:/,/^}/p' "$VIDEO_PRACTICE_ROOT/App/PentagonShape.swift"
  echo 'struct ITDungeonBank {'
  sed -n '/^    let quizBeginnerList:/,/^    ]/p; /^    private var extendedQuizList:/,/^    }/p' \
    "$VIDEO_PRACTICE_ROOT/Story/StoryITListView.swift" | sed 's/private var extendedQuizList/var extendedQuizList/'
  echo '}'
  echo 'struct InfoDungeonBank {'
  sed -n '/^    let quizBeginnerList:/,/^    ]/p' "$VIDEO_PRACTICE_ROOT/Quiz/QuizList/StoryInfoListView.swift"
  echo '}'
  # ITストラテジストの学習モード一覧(動画の確認問題の出典)
  for STRATEGIST_LIST in Kikaku Sekkei Kaihatu UnyouHoshu; do
    echo "struct Strategist${STRATEGIST_LIST}Bank {"
    sed -n '/^    let quizBeginnerList:/,/^    ]/p' "$VIDEO_PRACTICE_ROOT/Quiz/QuizList/QuizSystem${STRATEGIST_LIST}ListView.swift"
    echo '}'
  done
} > "$VIDEO_PRACTICE_TEST_DIR/PracticeSupport.swift"
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc -j 4 \
  "$VIDEO_PRACTICE_TEST_DIR/PracticeSupport.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/QuizQuestion.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/LearningVideoCatalog.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ReviewQuestionContent.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/DailyReviewStore.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/DailyQuickQuizStore.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/HomeLearningActivity.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/LearningEntryContext.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ReviewAccessPolicy.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/VideoStudyQuestions.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ITPassportQuestionBankBasic.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ITPassportQuestionBankTechnology.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ITPassportQuestionBankStrategy.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/ITPassportQuestionBankManagement.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/FundamentalQuestionBankBasic.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/FundamentalQuestionBankTechnology.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/FundamentalQuestionBankStrategy.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/FundamentalQuestionBankManagement.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/AppliedQuestionBank.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/AppliedQuestionBankBasic.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/AppliedQuestionBankTechnology.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/AppliedQuestionBankStrategy.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/AppliedQuestionBankManagement.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/LearningVideoPracticeQuestions.swift" \
  "$VIDEO_PRACTICE_ROOT/Quiz/LearningVideoPracticePreviewSession.swift" \
  "$VIDEO_PRACTICE_ROOT/Tests/VideoStudyQuestionsTests.swift" \
  "$VIDEO_PRACTICE_ROOT/Tests/LearningVideoPracticeQuestionsTests.swift" \
  -o "$VIDEO_PRACTICE_TEST_DIR/practice-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_PRACTICE_TEST_DIR/practice-tests" \
  "$VIDEO_PRACTICE_ROOT/Tests/Fixtures"
