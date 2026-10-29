"""Check pose selection and validate the installed learning monster artwork."""
from pathlib import Path
import json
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
names = sorted(set(names + [f'{category}Monster{tier}'
                          for category in ['itBasic', 'itStrategy', 'itTechnology', 'itManagement',
                                           'infoBasic', 'infoStrategy', 'infoTechnology', 'infoManagement',
                                           'appliedBasic', 'appliedStrategy', 'appliedTechnology',
                                           'appliedManagement', 'kikaku', 'sekkei', 'kaihatu',
                                           'unyouhoshu', 'computerSystem', 'softHard', 'netwarkTusin',
                                           'ESsecurity']
                          for tier in [1, 2]]))
for name in names:
    for state in ['attack', 'damage']:
        folder = root / 'Assets.xcassets/モンスター' / f'{name}-{state}.imageset'
        manifest = json.loads((folder / 'Contents.json').read_text())
        image = folder / manifest['images'][0]['filename']
        result = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', '-g', 'hasAlpha', str(image)], text=True)
        assert 'pixelWidth: 1254' in result and 'pixelHeight: 1254' in result and 'hasAlpha: yes' in result, image
print(f'PASS: all {len(names) * 2} learning pose assets have valid manifests, 1254×1254 pixels, and alpha')
