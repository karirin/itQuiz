#!/bin/sh
set -eu
UPDATE_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
UPDATE_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/app-update-tests.XXXXXX")
trap 'rm -rf "$UPDATE_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$UPDATE_APP_ROOT/Gacha/LimitedGachaEvent.swift" \
  "$UPDATE_APP_ROOT/Modal/AppUpdate.swift" \
  "$UPDATE_APP_ROOT/Tests/AppUpdateTests.swift" \
  -o "$UPDATE_TEST_DIR/app-update-tests"
"$UPDATE_TEST_DIR/app-update-tests"
