#!/usr/bin/env python3
"""Check R2 inventory and upload only new, content-addressed artwork."""
from pathlib import Path
import argparse
import hashlib
import json
import mimetypes
import os
import tomllib
import urllib.error
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
ACCOUNT = '8861ac56bda3821f84ebc8962e73bd0e'
BUCKET = 'itquest-r2-prototype-20261111'
BASE = f'https://api.cloudflare.com/client/v4/accounts/{ACCOUNT}/r2/buckets/{BUCKET}/objects'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('objects', type=Path)
    parser.add_argument('--upload', action='store_true')
    parser.add_argument('--inventory-only', action='store_true')
    args = parser.parse_args()
    token = os.environ.get('CLOUDFLARE_API_TOKEN') or os.environ.get('CF_API_TOKEN')
    if not token:
        config = Path.home() / 'Library/Preferences/.wrangler/config/default.toml'
        token = tomllib.loads(config.read_text())['oauth_token']

    def request(url, data=None, content_type=None):
        headers = {'Authorization': 'Bearer ' + token}
        if content_type:
            headers['Content-Type'] = content_type
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers, data=data,
                                        method='PUT' if data is not None else 'GET'), timeout=45) as response:
                result = json.load(response)
        except urllib.error.HTTPError as error:
            raise SystemExit(f'Cloudflare HTTP {error.code}; R2 inventory/upload did not complete') from None
        if not result.get('success'):
            raise SystemExit('Cloudflare rejected the R2 inventory/upload request')
        return result

    inventory = {}
    params = {'prefix': 'itquest-art-v1/', 'per_page': 1000}
    while True:
        page = request(BASE + '?' + urllib.parse.urlencode(params))
        for item in page['result']:
            inventory[item['key'].split('/', 1)[1]] = item['size']
        cursor = page.get('result_info', {}).get('cursor')
        if not cursor:
            break
        params['cursor'] = cursor
    print(f'R2 inventory: {len(inventory)} objects', flush=True)
    if args.inventory_only:
        return
    manifest = json.loads((ROOT / 'RuntimeAssets.xcassets/R2ArtworkManifest.dataset/artwork.json').read_text())
    expected = {v['key']: v['bytes'] for v in manifest.values()}
    if any(expected[key] != inventory[key] for key in expected.keys() & inventory.keys()):
        raise SystemExit('Existing content-addressed R2 object has an unexpected length; refusing overwrite')
    missing = sorted(expected.keys() - inventory.keys())
    print(f'{len(manifest)} image names; {len(expected)} unique objects; {len(missing)} missing', flush=True)
    if missing and not args.upload:
        raise SystemExit('R2 is incomplete; run with --upload before releasing')
    for key in missing:
        data = (args.objects / key).read_bytes()
        if len(data) != expected[key] or hashlib.sha256(data).hexdigest() != key.split('.')[0]:
            raise SystemExit('Local R2 object failed its content hash')
        url = BASE + '/' + urllib.parse.quote('itquest-art-v1/' + key, safe='')
        request(url, data, mimetypes.guess_type(key)[0] or 'application/octet-stream')
        print('Uploaded ' + key, flush=True)
    print('PASS: every production artwork object is present in R2', flush=True)


if __name__ == '__main__':
    main()
