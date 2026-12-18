#!/bin/zsh
set -eu
cd "$(dirname "$0")"
out="$PWD/../output/screen-monitor-mac"
mkdir -p "$out"
# Reuse the iOS publisher verbatim apart from its two SDK imports.
sed '/^import Firebase/d' ../Quiz/QuestScreenPresence.swift > "$out/PublisherUnderTest.swift"
/Users/apple/.codex/bin/codex-heavy-task -- swiftc -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
  ../Quiz/QuestScreen.swift Activity.swift Analytics.swift PresenceClient.swift "$out/PublisherUnderTest.swift" Tests/PresenceLifecycle.swift Tests/Checks.swift -o "$out/checks"
/Users/apple/.codex/bin/codex-heavy-task -- "$out/checks" "$@"
