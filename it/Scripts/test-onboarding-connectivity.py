#!/usr/bin/env python3
"""Exercise production onboarding code with profile responses withheld or delayed."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Quiz/QuizView.swift").read_text()
marker = "private func prepareQuizPlayer()"
start = source.index(marker)
opening = source.index("{", start)
depth, end = 1, opening + 1
while depth:
    depth += (source[end] == "{") - (source[end] == "}")
    end += 1
method = source[start:end]
fixture = (ROOT / "Tests/OnboardingConnectivityTests.swift").read_text()
fixture = fixture.replace("// PRODUCTION_QUIZ_PREPARATION", method)

with tempfile.TemporaryDirectory(prefix="onboarding-connectivity-") as directory:
    directory = Path(directory)
    probe = directory / "OnboardingConnectivityTests.swift"
    probe.write_text(fixture)
    executable = directory / "onboarding-connectivity-tests"
    subprocess.run([
        "xcrun", "swiftc", str(ROOT / "App/InitialLearningFlow.swift"),
        str(probe), "-o", str(executable)
    ], check=True)
    subprocess.run([str(executable)], check=True)
