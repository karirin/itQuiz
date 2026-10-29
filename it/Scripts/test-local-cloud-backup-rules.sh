#!/bin/sh
set -eu
BACKUP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BACKUP_RULES_DIR=$(mktemp -d "${TMPDIR:-/tmp}/local-cloud-backup-rules.XXXXXX")
trap 'rm -rf "$BACKUP_RULES_DIR"' EXIT HUP INT TERM
if [ -z "${JAVA_HOME:-}" ] && [ -x '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java' ]; then
    export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
fi
python3 - "$BACKUP_RULES_DIR" <<'PYPORT'
from pathlib import Path
import socket, json, sys
sockets = [socket.socket() for _ in range(3)]
for sock in sockets: sock.bind(('127.0.0.1', 0))
ports = [sock.getsockname()[1] for sock in sockets]
folder = Path(sys.argv[1])
(folder / 'port').write_text(str(ports[0]))
(folder / 'firebase.json').write_text(json.dumps({"database": {"rules": "rules.json"}, "emulators": {
    "database": {"host": "127.0.0.1", "port": ports[0]},
    "hub": {"host": "127.0.0.1", "port": ports[1]},
    "logging": {"host": "127.0.0.1", "port": ports[2]}, "ui": {"enabled": False}, "singleProjectMode": True}}))
for sock in sockets: sock.close()
PYPORT
export ITQUIZ_BACKUP_TEST_PORT=$(cat "$BACKUP_RULES_DIR/port")
printf '%s\n' '{"rules":{".read":false,".write":false}}' > "$BACKUP_RULES_DIR/rules.json"
cd "$BACKUP_RULES_DIR"
firebase emulators:exec --only database --project demo-itquiz-local-backup --config "$BACKUP_RULES_DIR/firebase.json" --non-interactive "python3 \"$BACKUP_ROOT/Tests/LocalCloudBackupRulesTests.py\" && ITQUIZ_BACKUP_RULESET=rollout python3 \"$BACKUP_ROOT/Tests/LocalCloudBackupRulesTests.py\""
