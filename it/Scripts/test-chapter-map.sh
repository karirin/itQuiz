#!/bin/sh
set -eu
MAP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MAP_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/chapter-map-tests.XXXXXX")
trap 'rm -rf "$MAP_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$MAP_ROOT/Story/AdventureWorld.swift" \
  "$MAP_ROOT/Story/AdventureStory.swift" \
  "$MAP_ROOT/Quiz/OtomoSkill.swift" \
  "$MAP_ROOT/Quiz/OtomoBattle.swift" \
  "$MAP_ROOT/Quiz/OtomoProgress.swift" \
  "$MAP_ROOT/Story/AdventureProgress.swift" \
  "$MAP_ROOT/Story/ChapterTwoStory.swift" \
  "$MAP_ROOT/Story/ChapterTwoProgress.swift" \
  "$MAP_ROOT/Story/ChapterStory.swift" \
  "$MAP_ROOT/Story/ChapterProgress.swift" \
  "$MAP_ROOT/Story/ChapterMapWorld.swift" \
  "$MAP_ROOT/Story/ChapterMapProgress.swift" \
  "$MAP_ROOT/Tests/ChapterMapTests.swift" \
  -o "$MAP_TEST_DIR/chapter-map-tests"
"$MAP_TEST_DIR/chapter-map-tests"
