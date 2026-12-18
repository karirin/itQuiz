#!/bin/sh
set -eu
OTOMO_BALANCE_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
OTOMO_BALANCE_TMP=$(mktemp -d "${TMPDIR:-/tmp}/otomo-balance.XXXXXX")
trap 'rm -rf "$OTOMO_BALANCE_TMP"' EXIT HUP INT TERM
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$OTOMO_BALANCE_ROOT/Story/AdventureWorld.swift" \
  "$OTOMO_BALANCE_ROOT/Story/AdventureStory.swift" \
  "$OTOMO_BALANCE_ROOT/Quiz/OtomoSkill.swift" \
  "$OTOMO_BALANCE_ROOT/Quiz/OtomoBattle.swift" \
  "$OTOMO_BALANCE_ROOT/Quiz/OtomoProgress.swift" \
  "$OTOMO_BALANCE_ROOT/Story/AdventureProgress.swift" \
  "$OTOMO_BALANCE_ROOT/Quiz/ProgressionReward.swift" \
  "$OTOMO_BALANCE_ROOT/Tests/OtomoBalanceTests.swift" \
  -o "$OTOMO_BALANCE_TMP/tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$OTOMO_BALANCE_TMP/tests"
