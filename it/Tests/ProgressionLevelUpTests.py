"""Run both production result-view level-up consumers, including delayed appearance."""
from pathlib import Path
import subprocess
import tempfile
ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


source = r'''
import Foundation
@propertyWrapper final class Box<T> { var wrappedValue: T; init(wrappedValue: T) { self.wrappedValue = wrappedValue } }
struct DispatchQueue {
    static let main = DispatchQueue()
    static var delayed: [() -> Void] = []
    func asyncAfter(deadline: DispatchTime, execute: @escaping () -> Void) { Self.delayed.append(execute) }
    static func fire() { let work = delayed; delayed = []; work.forEach { $0() } }
}
final class Audio { var sounds = 0; func playLevelUpSound() { sounds += 1 } }
'''
source += declaration((ROOT/'Quiz/ProgressionReward.swift').read_text(), 'struct ProgressionLevelUp:') + '\n'
source += 'final class AuthManager { var levelUpEvent: ProgressionLevelUp?\n'
source += declaration((ROOT/'Managers/AuthManager.swift').read_text(), 'func consumeLevelUpEvent()') + '\n}\n'
checks = ''
for name in ['QuizResultView', 'StoryQuizResultView']:
    source += 'struct ' + name + 'Probe {\n' + r'''
    let authManager: AuthManager
    let audioManager = Audio()
    @Box var isPresenting = true
    @Box var isPresentingMistakeRetry = false
    @Box var showSubFlag = false
    @Box var isHandlingResultExit = false
    @Box var isInitialDiagnostic = false
    @Box var levelBeforeLevelUp: Int?
    @Box var showLevelUpModal = false
'''
    source += declaration((ROOT/'Quiz'/f'{name}.swift').read_text(), 'private func presentPendingLevelUp()').replace('private func', 'func') + '\n}\n'
    checks += f'''
do {{
    let a = AuthManager(), p = {name}Probe(authManager: AuthManager())
    let view = {name}Probe(authManager: a)
    a.levelUpEvent = ProgressionLevelUp(id: "first", previousLevel: 1, level: 2)
    view.presentPendingLevelUp(); DispatchQueue.fire()
    check(view.audioManager.sounds == 1 && view.showLevelUpModal && view.levelBeforeLevelUp == 1, "pending notice on appearance: {name}")
    view.presentPendingLevelUp(); DispatchQueue.fire()
    check(view.audioManager.sounds == 1, "reappearance does not repeat: {name}")
    a.levelUpEvent = ProgressionLevelUp(id: "second", previousLevel: 2, level: 3)
    view.presentPendingLevelUp(); DispatchQueue.fire()
    check(view.audioManager.sounds == 2 && view.levelBeforeLevelUp == 2, "second level notifies: {name}")
    view.isPresentingMistakeRetry = true
    a.levelUpEvent = ProgressionLevelUp(id: "child", previousLevel: 3, level: 4)
    view.presentPendingLevelUp()
    check(a.levelUpEvent != nil, "hidden parent cannot steal notice: {name}")
    view.isPresentingMistakeRetry = false
    view.presentPendingLevelUp(); view.isPresenting = false; DispatchQueue.fire()
    check(view.audioManager.sounds == 2, "late popup cannot play after exit: {name}")
    _ = p
}}
'''
source += 'var checks = 0\nfunc check(_ value: Bool, _ text: String) { checks += 1; precondition(value, text) }\n' + checks
source += 'print("Progression level-up UI callbacks: \\(checks) checks passed")\n'
with tempfile.TemporaryDirectory(prefix='progression-level-up-') as directory:
    folder = Path(directory)
    (folder/'main.swift').write_text(source)
    subprocess.run(['xcrun','swiftc','-swift-version','5',str(folder/'main.swift'),'-o',str(folder/'test')],check=True)
    subprocess.run([str(folder/'test')],check=True)
