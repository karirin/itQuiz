#!/usr/bin/env python3
"""Prepare a review file from freshly downloaded rules; never deploys anything."""
from pathlib import Path
import json
import sys

root = Path(__file__).resolve().parents[1]
if len(sys.argv) != 3:
    raise SystemExit('Usage: prepare-local-cloud-backup-rules.py CURRENT_RULES_JSON OUTPUT_JSON')
current = json.loads(Path(sys.argv[1]).read_text())
baseline = json.loads((root / 'docs/cloud-backup/database-rules.baseline.json').read_text())
if current != baseline:
    raise SystemExit('The live rules changed since review. Preserve them and review the merge again; no output written.')
patch = json.loads((root / 'docs/cloud-backup/database-rules.patch.json').read_text())
patch['rules']['.read'] = False
patch['rules']['.write'] = False
patch['rules']['$legacy'] = {'.read': True, '.write': True}
output = Path(sys.argv[2])
with output.open('x') as stream:
    json.dump(patch, stream, ensure_ascii=False, indent=2)
    stream.write('\n')
print('Prepared owner-only backup rules. No deployment performed.')
