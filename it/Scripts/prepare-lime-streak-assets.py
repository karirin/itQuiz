#!/usr/bin/env python3
"""Split the approved four-pose atlases into small, transparent iOS images."""
import json
from pathlib import Path
import re
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
source_folder = root / 'output/widget-concepts/lime-emotions'
catalog = root / 'LimeStreakShared/LimeStreakAssets.xcassets'
catalog.mkdir(parents=True, exist_ok=True)
(catalog / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}))
manifest = json.loads((source_folder / 'generation-prompts.json').read_text())
for item in manifest['variants']:
    source = source_folder / f"lime-{item['key']}-emotions.png"
    metadata = subprocess.check_output(['/usr/bin/sips', '-g', 'pixelWidth', '-g', 'pixelHeight', str(source)], text=True)
    width = int(re.search(r'pixelWidth: (\d+)', metadata).group(1))
    height = int(re.search(r'pixelHeight: (\d+)', metadata).group(1))
    assert width == height and width % 2 == 0, (source, width, height)
    half = width // 2
    outputs = []
    for phase, position in manifest['states'].items():
        destination = catalog / f"LimeStreak-{item['key']}-{phase}.imageset"
        destination.mkdir(exist_ok=True)
        image = destination / 'lime.png'
        outputs.append((phase, position, image))
        (destination / 'Contents.json').write_text(json.dumps({
            'images': [{'filename': 'lime.png', 'idiom': 'universal', 'scale': '2x'}],
            'info': {'author': 'xcode', 'version': 1}
        }, indent=2))
    if '--force' in sys.argv or any(not image.exists() for _, _, image in outputs):
        filters = ['[0:v]split=4[a][b][c][d]']
        arguments = ['/opt/homebrew/bin/ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                     '-i', str(source), '-filter_complex_threads', '1']
        for label, (phase, position, image) in zip('abcd', outputs):
            filters.append(f'[{label}]crop={half}:{half}:{position["column"] * half}:{position["row"] * half},scale=224:224[{phase}]')
        arguments += ['-filter_complex', ';'.join(filters)]
        for phase, position, image in outputs:
            arguments += ['-map', f'[{phase}]', '-frames:v', '1', '-threads', '1', str(image)]
        subprocess.run(arguments, check=True)
    print(item['key'], flush=True)
print('Prepared 80 pose assets, each 112pt at 2x.', flush=True)
