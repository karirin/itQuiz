#!/usr/bin/env python3
"""Exercise the production advertising consent coordinator with deferred SDK callbacks.

Run through /Users/apple/.codex/bin/codex-heavy-task -- python3 SCRIPT.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "App/itApp.swift").read_text()
start = source.index("final class AdvertisingPrivacyCoordinator:")
end = source.index("\nenum NotificationPermissionCoordinator", start)
production = source[start:end].replace("private init() {}", "init() {}")
fixture = (ROOT / "Tests/AdvertisingPrivacyTests.swift").read_text()

with tempfile.TemporaryDirectory(prefix="it-advertising-privacy-") as directory:
    source_path = Path(directory) / "PrivacyTests.swift"
    binary_path = Path(directory) / "privacy-tests"
    source_path.write_text(fixture.replace("// INSERT_PRODUCTION_COORDINATOR", production))
    subprocess.run(["swiftc", "-parse-as-library", str(source_path), "-o", str(binary_path)], check=True)
    subprocess.run([str(binary_path)], check=True)
