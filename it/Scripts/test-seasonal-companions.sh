#!/bin/sh
set -eu
SEASONAL_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SEASONAL_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/seasonal-companion-tests.XXXXXX")
trap 'rm -rf "$SEASONAL_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$SEASONAL_APP_ROOT/Gacha/LimitedGachaEvent.swift" \
  "$SEASONAL_APP_ROOT/Quiz/OtomoSkill.swift" \
  "$SEASONAL_APP_ROOT/Quiz/OtomoBattle.swift" \
  "$SEASONAL_APP_ROOT/Tests/SeasonalCompanionIntegrationTests.swift" \
  -o "$SEASONAL_TEST_DIR/seasonal-companions"
"$SEASONAL_TEST_DIR/seasonal-companions" "$SEASONAL_APP_ROOT/../functions/seasonal-companion-skills.json"
