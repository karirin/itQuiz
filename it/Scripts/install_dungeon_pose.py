"""Install downloaded ChatGPT attack/damage PNGs for a dungeon monster.

Usage: python3 Scripts/install_dungeon_pose.py <asset name> <attack.png> <damage.png>
"""
from pathlib import Path
import json, shutil, sys

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Assets.xcassets"
OUTPUT = ROOT / "output/imagegen/dungeon-motion-2026-10-16"


def main(name, attack, damage):
    base = next((p for p in (ASSETS / f"{name}.imageset", ASSETS / "ダンジョン系" / f"{name}.imageset") if p.is_dir()), None)
    if base is None:
        raise SystemExit(f"Unknown asset: {name}")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for state, src in (("attack", attack), ("damage", damage)):
        shutil.copy2(src, OUTPUT / f"{name}-{state}.png")
        d = base.parent / f"{name}-{state}.imageset"
        d.mkdir(exist_ok=True)
        shutil.copy2(src, d / "sprite.png")
        (d / "Contents.json").write_text(json.dumps(
            {"images": [{"filename": "sprite.png", "idiom": "universal"}],
             "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    print("installed", name)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    main(*sys.argv[1:])
