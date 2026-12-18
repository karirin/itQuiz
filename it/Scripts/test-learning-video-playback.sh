#!/bin/sh
set -eu
VIDEO_PLAYBACK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VIDEO_PLAYBACK_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/video-playback-tests.XXXXXX")
trap 'rm -rf "$VIDEO_PLAYBACK_TEST_DIR"' EXIT HUP INT TERM
python3 - "$VIDEO_PLAYBACK_ROOT" "$VIDEO_PLAYBACK_TEST_DIR" <<'PY'
from pathlib import Path
import re, sys
root, out = map(Path, sys.argv[1:])
source = (root / 'Quiz/LearningVideoPlayback.swift').read_text().split('struct LearningNativeVideoPlayer:')[0]
source = '\n'.join(line for line in source.splitlines() if 'try? AVAudioSession.sharedInstance()' not in line and 'AppAudioSessionCoordinator.configure()' not in line)
source, count = re.subn(r'        notifications.append\(NotificationCenter.default.addObserver\(forName: AVAudioSession.interruptionNotification,.*?\n        \}\)', '', source, flags=re.S)
assert count == 1, 'Audio interruption setup changed; update the macOS test adaptation'
(out / 'PlaybackModel.swift').write_text(source)
catalog = (root / 'Quiz/LearningVideoCatalog.swift').read_text().replace('enum LearningVideoDelivery {', 'enum UnusedProductionVideoDelivery {')
(out / 'Catalog.swift').write_text(catalog)
PY
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc \
  "$VIDEO_PLAYBACK_TEST_DIR/Catalog.swift" \
  "$VIDEO_PLAYBACK_ROOT/Quiz/LearningVideoStore.swift" \
  "$VIDEO_PLAYBACK_ROOT/Quiz/LearningVideoAnalytics.swift" \
  "$VIDEO_PLAYBACK_TEST_DIR/PlaybackModel.swift" \
  "$VIDEO_PLAYBACK_ROOT/Tests/LearningVideoPlaybackTests.swift" \
  -o "$VIDEO_PLAYBACK_TEST_DIR/playback-tests"
/Users/apple/.codex/bin/codex-heavy-task -- "$VIDEO_PLAYBACK_TEST_DIR/playback-tests" \
  "$VIDEO_PLAYBACK_ROOT/Assets.xcassets/common_video.dataset/common_video.mp4"
