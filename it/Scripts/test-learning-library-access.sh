#!/bin/sh
set -eu
LIBRARY_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
LIBRARY_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/learning-library-tests.XXXXXX")
trap 'rm -rf "$LIBRARY_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc -swift-version 5 \
  "$LIBRARY_APP_ROOT/Quiz/QuizQuestion.swift" \
  "$LIBRARY_APP_ROOT/Quiz/LearningLibraryAccessPolicy.swift" \
  "$LIBRARY_APP_ROOT/Quiz/Glossary/GlossaryTerm.swift" \
  "$LIBRARY_APP_ROOT/Quiz/Glossary/GlossaryTermsStrategy.swift" \
  "$LIBRARY_APP_ROOT/Quiz/Glossary/GlossaryTermsManagement.swift" \
  "$LIBRARY_APP_ROOT/Quiz/Glossary/GlossaryTermsTechnology.swift" \
  "$LIBRARY_APP_ROOT/Quiz/Glossary/GlossaryBookmarkStore.swift" \
  "$LIBRARY_APP_ROOT/Tests/LearningLibraryAccessTests.swift" \
  -o "$LIBRARY_TEST_DIR/library-tests"
"$LIBRARY_TEST_DIR/library-tests"
xcrun swiftc -swift-version 5 \
  "$LIBRARY_APP_ROOT/Quiz/QuizQuestion.swift" \
  "$LIBRARY_APP_ROOT/Quiz/QuestionBookmarkSync.swift" \
  "$LIBRARY_APP_ROOT/Tests/QuestionBookmarkSyncTests.swift" \
  -o "$LIBRARY_TEST_DIR/bookmark-sync-tests"
"$LIBRARY_TEST_DIR/bookmark-sync-tests"
