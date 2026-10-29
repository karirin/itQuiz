#!/bin/sh
set -eu
SYNC_APP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SYNC_RULES_DIR=$(mktemp -d "${TMPDIR:-/tmp}/learning-sync-permissions.XXXXXX")
trap 'rm -rf "$SYNC_RULES_DIR"' EXIT HUP INT TERM
xcrun swiftc \
  "$SYNC_APP_ROOT/Quiz/QuizQuestion.swift" \
  "$SYNC_APP_ROOT/Quiz/ReviewQuestionContent.swift" \
  "$SYNC_APP_ROOT/Quiz/HomeLearningActivity.swift" \
  "$SYNC_APP_ROOT/Quiz/DailyReviewStore.swift" \
  "$SYNC_APP_ROOT/Quiz/DailyQuickQuizStore.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningEntryContext.swift" \
  "$SYNC_APP_ROOT/Quiz/ReviewAccessPolicy.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningAnalytics.swift" \
  "$SYNC_APP_ROOT/Quiz/LearningSyncQueue.swift" \
  "$SYNC_APP_ROOT/Tests/LearningSyncPermissionTests.swift" \
  -o "$SYNC_RULES_DIR/permission-tests"
cat > "$SYNC_RULES_DIR/firebase.json" <<'JSON'
{"database":{"rules":"rules.json"},"emulators":{"database":{"host":"127.0.0.1","port":9977},"hub":{"host":"127.0.0.1","port":9978},"logging":{"host":"127.0.0.1","port":9979},"ui":{"enabled":false},"singleProjectMode":true}}
JSON
printf '%s\n' '{"rules":{".read":false,".write":false}}' > "$SYNC_RULES_DIR/rules.json"
cd "$SYNC_RULES_DIR"
firebase emulators:exec --only database --project demo-itquiz-sync-permissions \
  --config "$SYNC_RULES_DIR/firebase.json" --non-interactive "\"$SYNC_RULES_DIR/permission-tests\""
