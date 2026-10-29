#!/usr/bin/env python3
"""Exercise actual process death through adb; use a disposable test installation."""
import argparse
import io
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import tarfile
import tempfile
import time
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--reset-test-data", action="store_true", required=True,
                    help="Required acknowledgement: clear jp.itquiz.android data on the selected test device")
parser.add_argument("--serial", required=True)
parser.add_argument("--output", type=Path, default=Path("captures/process-death"))
args = parser.parse_args()
package = "jp.itquiz.android"
sdk = Path(os.environ.get("ANDROID_HOME", Path.home() / "Library/Android/sdk"))
adb = shutil.which("adb") or str(sdk / "platform-tools/adb")
args.output.mkdir(parents=True, exist_ok=True)

def command(*parts):
    return subprocess.check_output([adb, "-s", args.serial, *parts], timeout=40)

def shell(*parts):
    return command("shell", *parts).decode().strip()

def launch():
    shell("am", "start", "-W", "-n", package + "/.MainActivity")

def nodes():
    shell("uiautomator", "dump", "/sdcard/itquiz-test-window.xml")
    return list(ET.fromstring(command("exec-out", "cat", "/sdcard/itquiz-test-window.xml")).iter("node"))

def find_text(label, scroll=False):
    for attempt in range(10):
        for node in nodes():
            if node.attrib.get("text") == label:
                bounds = [int(n) for n in re.findall(r"\d+", node.attrib["bounds"])]
                if len(bounds) == 4 and bounds[2] > bounds[0] and bounds[3] > bounds[1]:
                    return bounds
        if scroll:
            shell("input", "swipe", "540", "1900", "540", "800", "300")
        else:
            time.sleep(0.3)
    raise AssertionError("Text not visible: " + label)

def tap(label, scroll=False):
    left, top, right, bottom = find_text(label, scroll)
    shell("input", "tap", str((left + right) // 2), str((top + bottom) // 2))

def snapshot():
    # No background writers exist in this offline slice. Read only after UI settles.
    archive = command("exec-out", "run-as", package, "tar", "cf", "-", "databases")
    with tempfile.TemporaryDirectory(prefix="itquiz-state-") as directory:
        root = Path(directory)
        with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
            for name in ("databases/itquiz.db", "databases/itquiz.db-wal"):
                try:
                    data = tar.extractfile(name).read()
                    (root / Path(name).name).write_bytes(data)
                except KeyError:
                    pass
        with sqlite3.connect(root / "itquiz.db") as db:
            db.row_factory = sqlite3.Row
            return {table: [dict(row) for row in db.execute(f"SELECT * FROM {table} ORDER BY {order}")]
                    for table, order in (("sessions", "id"), ("session_questions", "sessionId, ordinal"),
                                         ("answers", "sessionId, ordinal"), ("launch_state", "ownerId"))}

def wait_state(predicate):
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        state = snapshot()
        if predicate(state):
            return state
        time.sleep(0.2)
    raise AssertionError("State did not settle")

def capture(name):
    (args.output / (name + ".png")).write_bytes(command("exec-out", "screencap", "-p"))

def restart_and_compare(name, expected, label):
    old_pid = shell("pidof", package)
    shell("am", "force-stop", package)
    launch()
    find_text(label)
    new_pid = shell("pidof", package)
    assert old_pid != new_pid, "Process did not change"
    assert snapshot() == expected, "Persisted session changed after process death"
    capture(name)
    print("PASS", name, "(new process)", flush=True)

shell("am", "force-stop", package)
assert shell("pm", "clear", package) == "Success"
launch()
find_text("分野を選んで演習")
capture("01-home")
tap("基礎", scroll=True)
find_text("1 / 5 問")
state = snapshot()
restart_and_compare("02-question-restored", state, "1 / 5 問")

for ordinal in range(5):
    question = state["session_questions"][ordinal]
    choices = json.loads(question["choicesJson"])
    choice = (question["correctIndex"] + 1) % 4 if ordinal == 0 else question["correctIndex"]
    tap(choices[choice], scroll=True)
    state = wait_state(lambda s: s["sessions"][0]["phase"] == "explanation")
    if ordinal == 0:
        restart_and_compare("03-explanation-restored", state, "解説")
        find_text("解説", scroll=True)
        capture("04-explanation")
    tap("結果を見る" if ordinal == 4 else "次の問題へ", scroll=True)
    state = wait_state(lambda s: s["sessions"][0]["phase"] == ("completed" if ordinal == 4 else "question"))
    if ordinal < 4:
        find_text(f"{ordinal + 2} / 5 問")

assert len(state["answers"]) == 5
assert sum(a["isCorrect"] for a in state["answers"]) == 4
restart_and_compare("05-result-restored", state, "4 / 5")
tap("ホームに戻る")
find_text("分野を選んで演習")
state = snapshot()
restart_and_compare("06-home-restored", state, "分野を選んで演習")
tap("4 / 5 正解", scroll=True)
find_text("4 / 5")
final = snapshot()
assert len(final["answers"]) == 5 and len(final["sessions"]) == 1
report = dict(status="passed", device=args.serial, api=shell("getprop", "ro.build.version.sdk"),
              cases=["question process death", "explanation process death", "result process death", "home process death", "history reopen without double counting"],
              answerCount=5, correctCount=4, sessionCount=1)
(args.output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
print(json.dumps(report, ensure_ascii=False), flush=True)
