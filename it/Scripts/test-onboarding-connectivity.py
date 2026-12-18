#!/usr/bin/env python3
"""Exercise production onboarding code with profile responses withheld or delayed."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
def declaration(path, marker):
    source = (ROOT / path).read_text()
    start = source.index(marker)
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


fixture = (ROOT / "Tests/OnboardingConnectivityTests.swift").read_text()
preparation = declaration("Quiz/QuizView.swift", "private func prepareQuizPlayer()")
# SwiftUI's value-type view becomes a class in this probe, which needs explicit closure captures.
for seconds in (1, 8):
    preparation = preparation.replace(
        f"DispatchQueue.main.asyncAfter(deadline: .now() + {seconds}) {{",
        f"DispatchQueue.main.asyncAfter(deadline: .now() + {seconds}) {{ [self] in")
fixture = fixture.replace("// PRODUCTION_QUIZ_PREPARATION",
    preparation + "\n" +
    declaration("Quiz/QuizView.swift", "private func prepareLocalQuizPlayer()"))
fixture = fixture.replace("// PRODUCTION_NAME_REGISTRATION",
    declaration("Managers/AuthManager.swift", "func registerUserName("))
fixture = fixture.replace("// PRODUCTION_INITIAL_RESULT_COMPLETION",
    declaration("Quiz/QuizResultView.swift", "private func logGrowthCompletionIfNeeded()"))

with tempfile.TemporaryDirectory(prefix="onboarding-connectivity-") as directory:
    directory = Path(directory)
    probe = directory / "OnboardingConnectivityTests.swift"
    probe.write_text(fixture)
    executable = directory / "onboarding-connectivity-tests"
    subprocess.run([
        "xcrun", "swiftc", str(ROOT / "App/InitialLearningFlow.swift"), str(ROOT / "Quiz/OtomoProgress.swift"),
        str(probe), "-o", str(executable)
    ], check=True)
    subprocess.run([str(executable)], check=True)
