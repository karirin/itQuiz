#!/usr/bin/env python3
"""Compile the production story screen stat projections, including growth-only updates."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
HEAVY='/Users/apple/.codex/bin/codex-heavy-task'
def declaration(file,marker):
 source=(ROOT/file).read_text();start=source.index(marker);opening=source.index('{',start);end=opening+1;depth=1
 while depth:
  depth+=(source[end]=='{')-(source[end]=='}');end+=1
 return source[start:end]
swift='import Foundation\n'+(ROOT/'Quiz/OtomoProgress.swift').read_text()
swift+=declaration('Managers/AuthManager.swift','struct Avatar:')+'\n'
swift+=declaration('Story/AdventureProgress.swift','struct AdventurePlayerStats:')+'\n'
swift+='''
final class Auth { var level = 21; var avatars: [Avatar] = [] }
final class Store { var isPreview = false }
'''
for index,file in enumerate(['Story/StoryAdventureView.swift','Story/ChapterMapView.swift']):
 swift+=f'''final class View{index} {{
 let authManager = Auth(); let store = Store(); let avatarName = "ネッキー"
 var selectedCompanion: Avatar? {{ authManager.avatars.first {{ $0.usedFlag == 1 }} }}
 '''+declaration(file,'private var currentPlayerStats:').replace('private var','var')+'\n}\n'
 swift+=f'''
do {{
 let view = View{index}()
 let xp = (1..<23).reduce(0) {{ $0 + 100 + ($1 - 1) * 25 }}
 view.authManager.avatars = [Avatar(name: "ネッキー", attack: 100, health: 130, usedFlag: 1, count: 1, otomoExperience: xp)]
 let first = view.currentPlayerStats
 precondition(first.companionLevel == 23 && first.monsterDifficulty.level == 25)
 view.authManager.level = 41
 view.authManager.avatars[0].otomoExperience = (1..<33).reduce(0) {{ $0 + 100 + ($1 - 1) * 25 }}
 let second = view.currentPlayerStats
 precondition(first != second && second.companionLevel == 33 && second.monsterDifficulty.level == 47)
 // Even when rounded attack/HP stay the same, a level change must trigger onChange.
 view.authManager.avatars = [Avatar(name: "ネッキー", attack: 1, health: 1, usedFlag: 1, count: 1)]
 let weakBefore = view.currentPlayerStats
 view.authManager.avatars[0].otomoExperience = 100
 let weakAfter = view.currentPlayerStats
 precondition(weakBefore.companionAttack == weakAfter.companionAttack && weakBefore.companionHP == weakAfter.companionHP)
 precondition(weakBefore != weakAfter && weakAfter.companionLevel == 2)
 view.store.isPreview = true
 precondition(view.currentPlayerStats.level == 1 && view.currentPlayerStats.companionLevel == 1)
}}
'''
swift+='print("Story growth refresh: both production views retain companion levels and trigger growth-only updates")\n'
with tempfile.TemporaryDirectory(prefix='story-growth-refresh-') as folder:
 folder=Path(folder);(folder/'main.swift').write_text(swift)
 subprocess.run([HEAVY,'--','xcrun','swiftc',str(folder/'main.swift'),'-o',str(folder/'tests')],check=True)
 subprocess.run([HEAVY,'--',str(folder/'tests')],check=True)
