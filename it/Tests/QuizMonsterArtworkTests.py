"""Check pose selection and validate the installed learning monster artwork."""
from pathlib import Path
import json
import hashlib
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'Quiz/QuizMonsterMotion.swift').read_text()
start = source.index('enum QuizMonsterArtworkState {')
opening = source.index('{', start)
end, depth = opening + 1, 1
while depth:
    depth += (source[end] == '{') - (source[end] == '}')
    end += 1
checks = '''
func pose(_ enabled: Bool = true, _ damaged: Bool = false, _ attacking: Bool = false,
          _ attack: Bool = true, _ damage: Bool = true) -> QuizMonsterArtworkState {
    .resolve(isEnabled: enabled, isDamaged: damaged, isAttacking: attacking,
             hasAttack: attack, hasDamage: damage)
}
assert(pose() == .idle)
assert(pose(true, false, true) == .attack)
assert(pose(true, true, false) == .damage)
assert(pose(true, true, true) == .damage)
assert(pose(false, true, true) == .idle)
assert(pose(true, false, true, false) == .idle)
assert(pose(true, true, true, true, false) == .idle)
assert(pose(true, false, false) == .idle)
print("PASS: idle, attack, damage, interruption priority, pause, missing artwork, recovery")
'''
with tempfile.TemporaryDirectory() as directory:
    swift = Path(directory) / 'main.swift'
    swift.write_text(source[start:end] + '\n' + checks)
    subprocess.run(['swift', str(swift)], check=True)

names = ['computerSystemMonster1', 'computerSystemMonster2', 'softHardMonster1',
         'softHardMonster2', 'infoStrategyMonster1', 'itTechnologyMonster2', 'kaihatuMonster1']
additional_categories = re.findall(r'\.init\(level: \.(\w+),', (root / 'Quiz/AdditionalExamCatalog.swift').read_text())
assert len(additional_categories) == len(set(additional_categories)) == 16
additional_names = {f'{category}Monster{tier}' for category in additional_categories for tier in [1, 2]}
names = sorted(set(names + [f'{category}Monster{tier}'
                          for category in ['itBasic', 'itStrategy', 'itTechnology', 'itManagement',
                                           'infoBasic', 'infoStrategy', 'infoTechnology', 'infoManagement',
                                           'appliedBasic', 'appliedStrategy', 'appliedTechnology',
                                           'appliedManagement', 'kikaku', 'sekkei', 'kaihatu',
                                           'unyouhoshu', 'computerSystem', 'softHard', 'netwarkTusin',
                                           'ESsecurity'] + additional_categories
                          for tier in [1, 2]]))
pose_hashes = set()
runtime_manifest = json.loads((root / 'RuntimeAssets.xcassets/R2ArtworkManifest.dataset/artwork.json').read_text())
for name in names:
    for state in ['attack', 'damage']:
        folder = root / 'Assets.xcassets/モンスター' / f'{name}-{state}.imageset'
        manifest = json.loads((folder / 'Contents.json').read_text())
        image = folder / manifest['images'][0]['filename']
        digest = hashlib.sha256(image.read_bytes()).hexdigest()
        # Legacy exams intentionally share some sprites; the new 32 monsters have unique poses.
        if name in additional_names:
            assert digest not in pose_hashes, f'Reused pose artwork: {name}-{state}'
            pose_hashes.add(digest)
        idle = folder.parent / f'{name}.imageset'
        idle_manifest = json.loads((idle / 'Contents.json').read_text())
        idle_image = idle / next(entry['filename'] for entry in idle_manifest['images'] if 'filename' in entry)
        if name in additional_names:
            assert digest != hashlib.sha256(idle_image.read_bytes()).hexdigest(), f'Idle artwork reused: {name}-{state}'
        runtime_folder = root / 'RuntimeAssets.xcassets/モンスター' / folder.name
        runtime = json.loads((runtime_folder / 'Contents.json').read_text())
        assert (runtime_folder / runtime['images'][0]['filename']).is_file(), runtime_folder
        assert runtime_manifest[f'{name}-{state}']['key'].split('.')[0] == digest, f'Stale remote pose: {name}-{state}'
        result = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', '-g', 'hasAlpha', str(image)], text=True)
        assert 'pixelWidth: 1254' in result and 'pixelHeight: 1254' in result and 'hasAlpha: yes' in result, image
print(f'PASS: all {len(names) * 2} learning pose assets have valid manifests, 1254×1254 pixels, and alpha')
print('PASS: 64 additional-exam poses are distinct from idle artwork; all bundled fallbacks and remote hashes match')
