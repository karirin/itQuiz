#!/usr/bin/env python3
"""Reject stale or oversized release assets before an archive can be uploaded."""
from pathlib import Path
import hashlib
import json
import os
import plistlib
import subprocess
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1]


def fingerprints(directory):
    return {
        str(path.relative_to(directory)): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in directory.rglob('*')
        if path.is_file() and not any(p.startswith('.') for p in path.relative_to(directory).parts)
    }


def verify(app=None):
    expected = json.loads((ROOT / 'RuntimeAssets.fingerprint.json').read_text())
    for key, folder in [('source', 'Assets.xcassets'), ('runtime', 'RuntimeAssets.xcassets')]:
        actual = fingerprints(ROOT / folder)
        if actual != expected[key]:
            changed = sorted(k for k in actual.keys() | expected[key].keys()
                             if actual.get(k) != expected[key].get(k))
            raise ValueError(f'{folder} changed; regenerate production artwork: {changed[:8]}')
    catalog = ROOT / 'RuntimeAssets.xcassets'
    manifest = json.loads((catalog / 'R2ArtworkManifest.dataset/artwork.json').read_text())
    if not manifest:
        raise ValueError('The production artwork manifest is empty')
    if app:
        info = plistlib.loads((app / 'Info.plist').read_bytes())
        if info.get('ITQuestArtworkBaseURL') != 'https://itquest-r2-prototype.karirin419.workers.dev':
            raise ValueError('The release artwork URL is missing or unexpected')
        asset_bytes = (app / 'Assets.car').stat().st_size
        app_bytes = sum(p.stat().st_size for p in app.rglob('*') if p.is_file() and not p.is_symlink())
        if asset_bytes > 450_000_000 or app_bytes > 550_000_000:
            raise ValueError(f'Release exceeds size budget: Assets.car={asset_bytes}, app={app_bytes}')
        assets = json.loads(subprocess.check_output(['xcrun', 'assetutil', '--info', str(app / 'Assets.car')]))
        names = {unicodedata.normalize('NFC', a.get('Name', '')) for a in assets}
        missing = set(manifest) - names
        if 'R2ArtworkManifest' not in names or missing:
            raise ValueError(f'Compiled release artwork is incomplete: {sorted(missing)[:8]}')
        print(f'PASS: compiled manifest and {len(manifest)} bundled fallbacks; '
              f'Assets.car={asset_bytes}, app={app_bytes} bytes')
    print('PASS: production artwork matches current source and generated catalog')


if __name__ == '__main__':
    try:
        app = Path(sys.argv[1]) if len(sys.argv) > 1 else None
        if app is None and os.environ.get('TARGET_BUILD_DIR'):
            app = Path(os.environ['TARGET_BUILD_DIR']) / os.environ['WRAPPER_NAME']
        verify(app)
    except Exception as error:
        print(f'error: {error}', file=sys.stderr)
        sys.exit(1)
