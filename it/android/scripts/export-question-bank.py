#!/usr/bin/env python3
"""Export the Swift literals without reinterpreting Swift strings or shuffling answers."""
import hashlib
import json
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
ANDROID = ROOT / "android"
NAMES = ("Basic", "Technology", "Strategy", "Management")
sources = [ROOT / "Quiz/QuizQuestion.swift"] + [
    ROOT / f"Quiz/ITPassportQuestionBank{name}.swift" for name in NAMES
]
with tempfile.TemporaryDirectory(prefix="itquiz-export-") as temporary:
    temp = pathlib.Path(temporary)
    main = temp / "main.swift"
    main.write_text('''import Foundation
enum ITPassportQuestionBank {}
let banks: [String: [QuizQuestion]] = [
    "basic": ITPassportQuestionBank.basic,
    "technology": ITPassportQuestionBank.technology,
    "strategy": ITPassportQuestionBank.strategy,
    "management": ITPassportQuestionBank.management
]
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(banks))
''')
    subprocess.run(["xcrun", "swiftc", *map(str, sources), str(main), "-o", str(temp / "export")], check=True)
    banks = json.loads(subprocess.check_output([str(temp / "export")]))

fixtures = json.loads((ROOT / "Tests/Fixtures/it-passport-bank-digest.json").read_text())
entries = []
for name in NAMES:
    category = name.lower()
    bank = banks[category]
    canonical = [[q["question"], q["choices"], q["correctAnswerIndex"], q["explanation"]] for q in bank]
    digest = hashlib.sha256(json.dumps(canonical, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()
    assert len(bank) == fixtures[category]["count"] and digest == fixtures[category]["sha256"], category
    for index, question in enumerate(bank):
        identity = [question["question"], question["choices"], question["correctAnswerIndex"]]
        stable = hashlib.sha256(json.dumps(identity, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()[:24]
        assert question["id"] == "it." + stable
        assert len(question["choices"]) == 4 and 0 <= question["correctAnswerIndex"] < 4
        entries.append(dict(question, category=category, sourceOrdinal=index))

source_digest = hashlib.sha256(b"".join(p.read_bytes() for p in sources)).hexdigest()
payload = dict(schemaVersion=1, contentVersion=source_digest, questions=entries)
destination = ANDROID / "app/src/main/assets/questions.json"
destination.parent.mkdir(parents=True, exist_ok=True)
destination.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")
manifest = dict(gitHead=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                contentVersion=source_digest, files={str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
                categoryCounts={k: len(v) for k, v in banks.items()},
                entries=len(entries), uniqueQuestionIDs=len({q["id"] for q in entries}))
(ANDROID / "content-manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
print(f"Verified and exported {len(entries)} entries / {manifest['uniqueQuestionIDs']} question IDs")
