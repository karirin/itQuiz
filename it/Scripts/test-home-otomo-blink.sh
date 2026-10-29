#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d -t home-otomo-blink)"
trap 'rm -rf "$TEMP"' EXIT
python3 - "$ROOT/App/HomeH1/HomeOtomoMotion.swift" "$TEMP/MotionTypes.swift" <<'PY'
import sys
from pathlib import Path
source = Path(sys.argv[1]).read_text()
parts = ['import Foundation\nimport CoreGraphics\n']
for name in ['struct HomeOtomoPose:', 'struct HomeOtomoHop:']:
    start = source.index(name)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    parts.append(source[start:end])
Path(sys.argv[2]).write_text('\n'.join(parts))
PY
xcrun swiftc -O "$ROOT/App/HomeH1/HomeOtomoBlink.swift" "$TEMP/MotionTypes.swift" "$ROOT/Tests/HomeOtomoBlinkTests.swift" -o "$TEMP/tests"
"$TEMP/tests" "$ROOT"
