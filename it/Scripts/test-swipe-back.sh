#!/bin/bash
# Usage: Scripts/test-swipe-back.sh <iOS simulator UUID>
# Requires Xcode and the xcodeproj Ruby gem. The fixture uses the production modifier.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIMULATOR_ID="${1:?Usage: $0 <iOS simulator UUID>}"
WORK="$(mktemp -d -t it-swipe-back)"
trap 'rm -rf "$WORK"' EXIT
cp "$ROOT/Tests/Fixtures/SwipeBackApp.swift" "$WORK/Fixture.swift"
cp "$ROOT/Tests/SwipeBackGestureUITests.swift" "$WORK/SwipeBackGestureUITests.swift"
python3 - "$ROOT/QuizDesignSystem.swift" "$WORK/Gesture.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = source.index('// MARK: - Standard Navigation Back Button')
end = source.index('// MARK: - プレビュー', start)
Path(sys.argv[2]).write_text('import SwiftUI\nimport UIKit\nfunc generateHapticFeedback() {}\n' + source[start:end])
PY
ruby - "$WORK" <<'RUBY'
require 'xcodeproj'
root = ARGV.fetch(0)
p = Xcodeproj::Project.new("#{root}/SwipeBack.xcodeproj")
app = p.new_target(:application, 'SwipeBackFixture', :ios, '16.4')
ui = p.new_target(:ui_test_bundle, 'SwipeBackUITests', :ios, '16.4')
ui.add_dependency(app)
['Fixture.swift', 'Gesture.swift'].each { |f| app.source_build_phase.add_file_reference(p.main_group.new_file(f)) }
ui.source_build_phase.add_file_reference(p.main_group.new_file('SwipeBackGestureUITests.swift'))
[app, ui].each do |target|
  target.build_configurations.each do |c|
    c.build_settings['SWIFT_VERSION'] = '5.0'
    c.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
    c.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    c.build_settings['TARGETED_DEVICE_FAMILY'] = '1,2'
    c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = target == app ? 'jp.itquiz.SwipeBackFixture' : 'jp.itquiz.SwipeBackFixtureUITests'
    c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.4'
    if target == app
      c.build_settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
      c.build_settings['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
    else
      c.build_settings['TEST_TARGET_NAME'] = 'SwipeBackFixture'
    end
  end
end
p.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_test_target(ui)
scheme.set_launch_target(app)
scheme.save_as(p.path, 'SwipeBack')
RUBY
xcodebuild -project "$WORK/SwipeBack.xcodeproj" -scheme SwipeBack \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath "$WORK/build" -parallel-testing-enabled NO test
