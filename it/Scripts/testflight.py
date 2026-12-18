"""ITクエストの内部テスト専用。引数なしで App Store Connect の接続だけを確認する。"""

import argparse
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
import zipfile


SETTINGS = Path.home() / ".appstoreconnect/itQuiz-TestFlight"
APP_ID = "6469339499"
BUNDLE_ID = "Swift-Beginners-app.it"
TEAM_ID = "F3XS565TSX"


def private_file(path):
    if (path.is_symlink() or not path.is_file() or path.stat().st_uid != os.getuid()
            or path.stat().st_mode & 0o077):
        sys.exit(f"{path.name} の配置と所有者、アクセス権（600）を確認してください")
    return path


def credentials():
    if (SETTINGS.is_symlink() or not SETTINGS.is_dir() or SETTINGS.stat().st_uid != os.getuid()
            or SETTINGS.stat().st_mode & 0o077):
        sys.exit("TestFlight 設定フォルダの所有者とアクセス権（700）を確認してください")
    config = json.loads(private_file(SETTINGS / "config.json").read_text())
    kid = config["keyId"]
    if not re.fullmatch(r"[A-Z0-9]{10}", kid):
        sys.exit("Key ID を確認してください")
    key = private_file(SETTINGS / f"AuthKey_{kid}.p8")
    return ["--api-key", kid, "--api-issuer", str(uuid.UUID(config["issuer"])),
            "--p8-file-path", str(key)]


def check_access(auth):
    result = subprocess.run(["xcrun", "altool", "--generate-jwt", *auth],
                            capture_output=True, text=True)
    # 一部の Xcode では JWT が標準エラーに出る。どちらの出力もログに残さない。
    token = re.search(r"eyJ[\w-]+\.[\w-]+\.[\w-]+", result.stdout + "\n" + result.stderr)
    if result.returncode or not token:
        sys.exit("altool で認証トークンを作成できませんでした")
    request = urllib.request.Request(
        f"https://api.appstoreconnect.apple.com/v1/apps/{APP_ID}?fields%5Bapps%5D=bundleId")
    request.add_unredirected_header("Authorization", "Bearer " + token.group())
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            app = json.load(response)["data"]
    except urllib.error.HTTPError as error:
        sys.exit(f"App Store Connect でアプリを確認できませんでした (HTTP {error.code})")
    except urllib.error.URLError as error:
        sys.exit(f"App Store Connect への接続に失敗しました ({error.reason})")
    if app["id"] != APP_ID or app["attributes"]["bundleId"] != BUNDLE_ID:
        sys.exit("対象アプリが一致しません")
    print("App Store Connect 認証成功", BUNDLE_ID, flush=True)


def check_ipa(ipa):
    options = plistlib.loads(ipa.with_name("ExportOptions.plist").read_bytes())
    if options.get("teamID") != TEAM_ID or options.get("testFlightInternalTestingOnly") is not True:
        sys.exit("チームまたは内部テスト用の書き出し設定が一致しません")
    with zipfile.ZipFile(ipa) as archive:
        info = plistlib.loads(archive.read("Payload/it.app/Info.plist"))
    if info.get("CFBundleIdentifier") != BUNDLE_ID or info.get("TFInternalTestingOnly") is not True:
        sys.exit("ITクエストの内部テスト用 IPA を指定してください")
    print(f"内部テスト用 {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--validate", type=Path, metavar="IPA", help="既存の IPA を検証")
    actions.add_argument("--upload", type=Path, metavar="IPA", help="既存の IPA を内部テストに送信")
    args = parser.parse_args()
    ipa = args.validate or args.upload
    if ipa:
        check_ipa(ipa)
    auth = credentials()
    check_access(auth)
    if ipa:
        command = ["--validate-app", str(ipa)] if args.validate else ["--upload-package", str(ipa), "--wait"]
        helper = Path.home() / ".codex/bin/codex-heavy-task"
        os.execv(helper, [str(helper), "--", "xcrun", "altool", *command, *auth])


if __name__ == "__main__":
    main()
