#!/bin/zsh
set -eu
cd "$(dirname "$0")"
out="$PWD/../output/screen-monitor-mac"
app="$out/ITクエスト 利用状況.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$out/AppIcon.iconset"
/Users/apple/.codex/bin/codex-heavy-task -- swiftc -O -target "$(uname -m)-apple-macosx14.0" -parse-as-library \
  ../Quiz/QuestScreen.swift Activity.swift Analytics.swift PresenceClient.swift Dashboard.swift ModeAudience.swift MonitorApp.swift \
  -o "$app/Contents/MacOS/QuestMonitor"
cp Info.plist "$app/Contents/Info.plist"
icon=(../Assets.xcassets/AppIcon.appiconset/*.png)
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$icon[1]" --out "$out/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" "$icon[1]" --out "$out/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$out/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
