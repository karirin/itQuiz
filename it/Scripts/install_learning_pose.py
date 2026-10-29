"""Install the newest Safari ChatGPT two-image download for a learning monster.

Usage: python3 Scripts/install_learning_pose.py infoBasicMonster1
"""

from pathlib import Path
import json
import shutil
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Assets.xcassets/モンスター"
OUTPUT = ROOT / "output/imagegen/learning-motion-2026-10-13"
DOWNLOADS = Path("/Users/apple/Desktop/KazokuBoard/promo/manga-kaji/images")


def main(name: str) -> None:
    original = ASSETS / f"{name}.imageset/Contents.json"
    if not original.is_file():
        raise SystemExit(f"Unknown monster: {name}")

    attacks = sorted(DOWNLOADS.glob("ChatGPT 画像 *-1.png"), key=lambda path: path.stat().st_mtime)
    damages = sorted(DOWNLOADS.glob("ChatGPT 画像 *-2.png"), key=lambda path: path.stat().st_mtime)
    if not attacks or not damages:
        raise SystemExit("No complete ChatGPT image pair found")
    attack, damage = attacks[-1], damages[-1]
    if abs(attack.stat().st_mtime - damage.stat().st_mtime) > 10:
        raise SystemExit(f"Download times do not match: {attack}, {damage}")

    for state, source in (("attack", attack), ("damage", damage)):
        details = subprocess.check_output(
            ["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", str(source)],
            text=True,
        )
        if not all(value in details for value in ("pixelWidth: 1254", "pixelHeight: 1254", "hasAlpha: yes")):
            raise SystemExit(f"Invalid image: {source}\n{details}")
        OUTPUT.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, OUTPUT / f"{name}-{state}.png")
        imageset = ASSETS / f"{name}-{state}.imageset"
        imageset.mkdir(exist_ok=True)
        shutil.copy2(source, imageset / "sprite.png")
        (imageset / "Contents.json").write_text(
            json.dumps(
                {"images": [{"filename": "sprite.png", "idiom": "universal"}],
                 "info": {"author": "xcode", "version": 1}},
                ensure_ascii=False,
                indent=2,
            ) + "\n"
        )
    print(f"Installed {name}: {attack.name}, {damage.name}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(sys.argv[1])
