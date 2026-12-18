#!/bin/zsh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/itquest-presence.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
if [[ -z "${JAVA_HOME:-}" && -x '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java' ]]; then
  export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
fi
python3 - "$tmp" <<'PY'
from pathlib import Path
import json, socket, sys
sockets = [socket.socket() for _ in range(3)]
for sock in sockets:
    sock.bind(("127.0.0.1", 0))
emulators = {name: {"host": "127.0.0.1", "port": sock.getsockname()[1]}
             for name, sock in zip(["database", "hub", "logging"], sockets)}
emulators["ui"] = {"enabled": False}
(Path(sys.argv[1]) / "firebase.json").write_text(json.dumps({"emulators": emulators, "database": {"rules": "rules.json"}}))
PY
cp database.rules.json "$tmp/rules.json"
script="$PWD/Tests/Rules.py"
audience="$PWD/Tests/Audience.cjs"
cd "$tmp"
/Users/apple/.codex/bin/codex-heavy-task -- firebase emulators:exec --only database --project demo-itquest-presence --config firebase.json "python3 \"$script\" && node \"$audience\""
