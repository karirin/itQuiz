#!/usr/bin/env python3
"""Run the production reward preloader against a deterministic SDK double."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Subscription/RewardView.swift").read_text()
start = source.index("final class QuizResultRewardAd:")
end = source.index("/// 画面が有効な間だけ先読みする。", start)
production = source[start:end]
fixture = (ROOT / "Tests/QuizResultRewardPreloadTests.swift").read_text()

with tempfile.TemporaryDirectory(prefix="it-result-reward-preload-") as tmp:
    main = Path(tmp) / "main.swift"
    main.write_text(fixture.replace("// INSERT_PRODUCTION_PRELOADER", production))
    for configuration in ("Debug", "Release"):
        binary = Path(tmp) / configuration
        flags = ["-D", "DEBUG"] if configuration == "Debug" else []
        subprocess.run(["swiftc", *flags, str(main), "-o", str(binary)], check=True)
        subprocess.run([str(binary)], check=True)
