#!/bin/sh
set -eu
JOURNEY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
JOURNEY_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/chapter-journey-tests.XXXXXX")
trap 'rm -rf "$JOURNEY_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$JOURNEY_ROOT/Story/AdventureWorld.swift" \
  "$JOURNEY_ROOT/Story/AdventureStory.swift" \
  "$JOURNEY_ROOT/Quiz/OtomoSkill.swift" \
  "$JOURNEY_ROOT/Quiz/OtomoBattle.swift" \
  "$JOURNEY_ROOT/Quiz/OtomoProgress.swift" \
  "$JOURNEY_ROOT/Story/AdventureProgress.swift" \
  "$JOURNEY_ROOT/Story/ChapterTwoStory.swift" \
  "$JOURNEY_ROOT/Story/ChapterTwoProgress.swift" \
  "$JOURNEY_ROOT/Story/ChapterStory.swift" \
  "$JOURNEY_ROOT/Story/ChapterProgress.swift" \
  "$JOURNEY_ROOT/Story/ChapterMapWorld.swift" \
  "$JOURNEY_ROOT/Story/ChapterMapProgress.swift" \
  "$JOURNEY_ROOT/Tests/ChapterJourneyTests.swift" \
  -o "$JOURNEY_TEST_DIR/chapter-journey-tests"
"$JOURNEY_TEST_DIR/chapter-journey-tests"
