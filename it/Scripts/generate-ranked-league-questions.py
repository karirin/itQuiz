#!/usr/bin/env python3
"""Export an evenly sampled IT Passport question bank for server-side league scoring."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STRING = r'"(?:\\.|[^"\\])*"'
QUESTION = re.compile(
    rf'QuizQuestion\(\s*id:\s*({STRING}),\s*question:\s*({STRING}),'
    rf'\s*choices:\s*(\[(?:\s*{STRING}\s*,?)*\s*\]),'
    rf'\s*correctAnswerIndex:\s*(\d+),\s*explanation:\s*({STRING})\s*\)'
)


def read_bank(path):
    # The production bank uses JSON-compatible quoted Swift literals.
    source = re.sub(STRING + r'|//[^\n]*|/\*[\s\S]*?\*/',
                    lambda match: match[0] if match[0].startswith('"') else ' ', path.read_text())
    rows = []
    for question in QUESTION.finditer(source):
        id_value, prompt, choices, answer, explanation = question.groups()
        rows.append({"id": json.loads(id_value), "prompt": json.loads(prompt),
                     "choices": json.loads(choices), "correctAnswerIndex": int(answer),
                     "explanation": json.loads(explanation)})
    assert len(rows) == len(re.findall(r'\bQuizQuestion\s*\(', source)), path
    return rows

questions = []
for section in ("Basic", "Technology", "Strategy", "Management"):
    path = ROOT / f"Quiz/ITPassportQuestionBank{section}.swift"
    rows = read_bank(path)
    valid = [row for row in rows if row["id"] and len(row["choices"]) == 4
             and len(set(row["choices"])) == 4 and 0 <= row["correctAnswerIndex"] < 4]
    for index in range(24):
        questions.append(valid[index * len(valid) // 24])

assert len({row["id"] for row in questions}) == len(questions) == 96
assert all(row["prompt"] and row["explanation"] for row in questions)
output = ROOT.parent / "functions/ranked-league-questions.json"
output.write_text("[\n" + ",\n".join(json.dumps(row, ensure_ascii=False) for row in questions) + "\n]\n")
