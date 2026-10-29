#!/bin/sh
set -eu
APP_REVIEW_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP_REVIEW_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/app-review-tests.XXXXXX")
trap 'rm -rf "$APP_REVIEW_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$APP_REVIEW_ROOT/Quiz/AppReviewPolicy.swift" \
  "$APP_REVIEW_ROOT/Tests/AppReviewPolicyTests.swift" \
  -o "$APP_REVIEW_TEST_DIR/app-review-tests"
"$APP_REVIEW_TEST_DIR/app-review-tests"
