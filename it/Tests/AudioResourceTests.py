"""Check the files that AudioManager loads by name from Bundle.main."""
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import unicodedata

ROOT = Path(__file__).resolve().parents[1]


def normalized(name):
    return unicodedata.normalize("NFC", name)


def bundled_mp3s():
    project = ROOT.parent / "it.xcodeproj/project.pbxproj"
    xml = subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", project])
    objects = plistlib.loads(xml)["objects"]
    app = next(item for item in objects.values()
               if item["isa"] == "PBXNativeTarget" and item["name"] == "it")
    resources = next(objects[key] for key in app["buildPhases"]
                     if objects[key]["isa"] == "PBXResourcesBuildPhase")
    for key in resources["files"]:
        ref = objects[key].get("fileRef")
        path = objects.get(ref, {}).get("path", "")
        if path.endswith(".mp3"):
            yield normalized(Path(path).name)


def main():
    source = (ROOT / "Managers/AudioManager.swift").read_text()
    names = re.findall(r'forResource:\s*"([^"]+)",\s*withExtension:\s*"mp3"', source)
    assert names, "No MP3 lookups found in AudioManager"
    bundled = list(bundled_mp3s())
    with tempfile.TemporaryDirectory() as tmp:
        for name in names:
            filename = normalized(name) + ".mp3"
            assert bundled.count(filename) == 1, f"Missing or duplicate app resource: {filename}"
            output = Path(tmp) / (name + ".wav")
            subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16",
                            ROOT / filename, output], check=True)
            assert output.stat().st_size > 1024, f"Empty audio: {filename}"
    print(f"PASS: {len(names)} AudioManager files included and decoded with Core Audio")


if __name__ == "__main__":
    main()
