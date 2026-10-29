#!/bin/sh
set -eu
BACKUP_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BACKUP_TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/local-cloud-backup-tests.XXXXXX")
trap 'rm -rf "$BACKUP_TEST_DIR"' EXIT HUP INT TERM
xcrun swiftc "$BACKUP_ROOT/Quiz/LocalCloudBackup.swift" "$BACKUP_ROOT/Tests/LocalCloudBackupTests.swift" -o "$BACKUP_TEST_DIR/backup-tests"
"$BACKUP_TEST_DIR/backup-tests"
