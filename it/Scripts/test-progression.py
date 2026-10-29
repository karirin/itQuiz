#!/usr/bin/env python3
"""Run progression regression suites; retain logs and the tested source hashes."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "Investigations/2026-10-24-progression/verification"
OUTPUT.mkdir(exist_ok=True)
commands = [
    ["python3", "Tests/ProgressionPersistenceTests.py"],
    ["python3", "Tests/ProgressionLevelUpTests.py"],
    ["python3", "Tests/FiveGachaTests.py"],
    ["python3", "Tests/DeepSeaGachaTests.py"],
    ["python3", "Tests/LimitedGachaTests.py"],
    ["python3", "Tests/DungeonBattleRegressionTests.py"],
    ["python3", "Scripts/test-dungeon-lifecycle.py"],
    ["python3", "Scripts/test-quiz-ad-return.py"],
    ["python3", "Tests/DungeonBattlePreloadTests.py"],
    ["python3", "Tests/DungeonDeveloperModeTests.py"],
    ["python3", "Scripts/test-learning-sync-integration.py"],
    ["sh", "Scripts/test-learning-sync.sh"],
]
results = []
for command in commands:
    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    name = Path(command[-1]).stem
    (OUTPUT / (name + ".log")).write_text(result.stdout)
    results.append({"command": command, "exitCode": result.returncode, "log": name + ".log"})
    print(("PASS " if result.returncode == 0 else "FAIL ") + command[-1], flush=True)
    if result.returncode: print(result.stdout[-5000:], flush=True)
(OUTPUT / "results.json").write_text(json.dumps(results, indent=2) + "\n")
paths = ["Managers/AuthManager.swift", "Quiz/ProgressionReward.swift", "Quiz/CoinBalanceStatus.swift",
         "Quiz/LearningSyncCoordinator.swift", "Quiz/QuizView.swift", "Quiz/QuizResultView.swift",
         "Quiz/StoryQuizView.swift", "Quiz/StoryUserQuizView.swift", "Quiz/StoryQuizResultView.swift", "Story/StoryView.swift"]
paths += [str(path.relative_to(ROOT)) for path in (ROOT / "Gacha").glob("*GachaView.swift")]
paths.append("Gacha/GachaManagerView.swift")
(OUTPUT / "source-hashes.json").write_text(json.dumps({name: hashlib.sha256((ROOT/name).read_bytes()).hexdigest() for name in paths}, indent=2) + "\n")
sys.exit(0 if all(result["exitCode"] == 0 for result in results) else 1)
