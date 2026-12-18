#!/usr/bin/env python3
"""Run through codex-heavy-task; subprocesses deliberately do not nest its lock."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='itquest-artwork-tests-') as temporary:
    executable = Path(temporary) / 'cache-tests'
    subprocess.run(['xcrun', 'swiftc', str(root / 'App/HomeH1/R2ArtworkCache.swift'),
                    str(root / 'Tests/R2ArtworkCacheTests.swift'), '-o', str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
subprocess.run(['node', '--test', '--test-concurrency=1',
                str(root / 'Scripts/r2-artwork-worker/worker.test.mjs')], check=True)
subprocess.run(['python3', str(root / 'Scripts/verify-production-artwork.py')], check=True)
