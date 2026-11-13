#!/usr/bin/env python3
"""Stage lightweight school Quest apps from their current local checkouts."""

import argparse
import json
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
from unicodedata import normalize
from urllib.parse import urlsplit

SCRIPT_DIR = Path(__file__).resolve().parent
R2_SOURCE = SCRIPT_DIR.parent / "App/HomeH1"
HEAVY_TASK = Path.home() / ".codex/bin/codex-heavy-task"
PROJECTS = {
    "drill": ("drill", "ConnectivityMonitor"),
    "chugaku": ("drill", "ConnectivityMonitor"),
    "koukou": ("koukou", "SchoolConnectivity"),
}
SKIP = {".DS_Store", ".git", "Assets.xcassets", "build", "build_out", "node_modules",
        "output", "reports", "exports", "xcuserdata", "__pycache__"}
# The elementary app's current gacha and story screens do not load these old MP4 data assets.
DRILL_UNUSED_VIDEOS = {
    "normal", "rare", "superRare", "ultraRare", "legendRare", "Rrare", "RsuperRare",
    "RultraRare", "RlegendRare", "gacha1", "test", "test1", "出会い", "物語のはじまり",
}


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"Expected one matching source fragment: {old[:120]!r}")
    return source.replace(old, new, 1)


def edit(file, transform):
    try:
        updated = transform(file.read_text())
    except ValueError as error:
        raise ValueError(f"{file.name}: {error}") from error
    file.write_text(updated)


def copy_project(source, target, name, app):
    ignore = lambda _directory, names: SKIP.intersection(names)
    shutil.copytree(source / app, target / app, ignore=ignore)
    shutil.copytree(source / f"{name}.xcodeproj", target / f"{name}.xcodeproj", ignore=ignore)
    for directory in ("drillTests", "drillUITests", "drill.xcworkspace"):
        if (source / directory).is_dir():
            shutil.copytree(source / directory, target / directory, ignore=ignore)
    if (source / "StoreKit.storekit").is_file():
        shutil.copy2(source / "StoreKit.storekit", target)


def remove_drill_unused_videos(catalog):
    for name in sorted(DRILL_UNUSED_VIDEOS):
        dataset = catalog / f"{name}.dataset"
        if not dataset.is_dir():
            continue
        media = [path for path in dataset.iterdir() if path.name != "Contents.json"]
        if len(media) == 1 and media[0].is_file() and media[0].suffix.lower() == ".mp4":
            shutil.rmtree(dataset)


def match_catalog_filenames(catalog):
    # FileManager can normalize Japanese filenames when copying. actool compares
    # the name in Contents.json to the actual file's spelling byte for byte.
    for image_set in catalog.rglob("*.imageset"):
        info = image_set / "Contents.json"
        contents = json.loads(info.read_bytes())
        filenames = {normalize("NFC", path.name): path.name for path in image_set.iterdir() if path.is_file()}
        modified = False
        for image in contents.get("images", []):
            name = image.get("filename")
            actual = filenames.get(normalize("NFC", name)) if name else None
            if actual is not None and actual != name:
                image["filename"] = actual
                modified = True
        if modified:
            info.write_text(json.dumps(contents, ensure_ascii=False, indent=2) + "\n")


def add_sources(project, filenames):
    def transform(source):
        ref = re.search(r"([A-F0-9]{24}) /\* AuthManager.swift \*/ = ", source)[1]
        build = re.search(r"([A-F0-9]{24}) /\* AuthManager.swift in Sources \*/ = ", source)[1]
        for index, name in enumerate(filenames, 1):
            new_ref = f"5C401000000000000000{index:04X}"
            new_build = f"5C402000000000000000{index:04X}"
            if new_ref in source or new_build in source:
                raise ValueError("Prototype source identifiers already exist")
            source = replace_once(source, "/* Begin PBXBuildFile section */",
                f"/* Begin PBXBuildFile section */\n\t\t{new_build} /* {name} in Sources */ = "
                f"{{isa = PBXBuildFile; fileRef = {new_ref} /* {name} */; }};")
            source = replace_once(source, "/* Begin PBXFileReference section */",
                f"/* Begin PBXFileReference section */\n\t\t{new_ref} /* {name} */ = "
                f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};')
            source = replace_once(source, f"{ref} /* AuthManager.swift */,",
                f"{ref} /* AuthManager.swift */,\n\t\t\t\t{new_ref} /* {name} */,")
            source = replace_once(source, f"{build} /* AuthManager.swift in Sources */,",
                f"{build} /* AuthManager.swift in Sources */,\n\t\t\t\t{new_build} /* {name} in Sources */,")
        return source
    edit(project, transform)


def integrate_backgrounds(app, name):
    home = app / ("SchoolHomeMenuView.swift" if name == "koukou" else "HomeH1Background.swift")
    def home_background(source):
        start = source.index("struct HomeH1Background: View")
        end = source.index("    static func layout(", start)
        body = re.sub(r"Image\((imageName|appearance\.theme\.imageName\([^\n]+\))\)\n\s*\.resizable\(\)"
                      r"(?:\n\s*\.interpolation\(\.high\))?",
                      r"R2Artwork(\1)", source[start:end])
        if "R2Artwork(imageName)" not in body:
            raise ValueError("Home background was not found")
        return source[:start] + body + source[end:]
    edit(home, home_background)

    routes = {
        "drill": [
            ("QuizView.swift", 'Image("\\(monsterBackground)")'),
            ("StoryQuizView.swift", 'Image("\\(backgroundName)")'),
            ("StoryView.swift", "Image(backgroundImageName(for: currentVisiblePosition))"),
        ],
        "chugaku": [
            ("QuizView.swift", 'Image(isInitialPractice ? "sansu1Background" : monsterBackground)'),
            ("StoryQuizView.swift", "Image(backgroundName)"),
            ("StoryView.swift", "Image(backgroundImageName(for: currentVisiblePosition))"),
        ],
        "koukou": [
            ("QuizView.swift", "Image(monsterBackground)"),
            ("StoryView.swift", "Image(imageName)"),
        ],
    }
    for filename, call in routes[name]:
        def background(source):
            if name == "koukou" and filename == "StoryView.swift":
                start = source.index("struct DungeonBackgroundView")
                end = source.index("\n}", start)
                area = source[start:end]
            else:
                start, end, area = 0, len(source), source
            pattern = re.escape(call) + r"\s*\.resizable\(\)"
            updated, count = re.subn(pattern, "R2Artwork" + call[5:], area)
            if count != 1:
                raise ValueError(f"Expected one resizable background, got {count}")
            return source[:start] + updated + source[end:]
        edit(app / filename, background)


def integrate_inventory(app, name, monitor):
    avatar_file = "AvatarSelection.swift" if name == "chugaku" else "AuthManager.swift"
    edit(app / avatar_file, lambda s: replace_once(s, "struct Avatar: Equatable", "struct Avatar: Codable, Equatable"))

    def manager(source):
        start = source.index("    func fetchAvatars(")
        end = source.index("    func updateUsedFlag(", start)
        fetch = source[start:end]
        if name == "drill":
            line = "                    self.hasFetchedAvatars = true"
            fetch = replace_once(fetch, line,
                "                    if newAvatars.count == Int(snapshot.childrenCount) {\n"
                "                        self.saveOfflineOwnedAvatars(self.avatars, userID: userId)\n"
                "                    }\n" + line)
        else:
            spaces = " " * (24 if name == "chugaku" else 20)
            line = f"{spaces}self.avatars = newAvatars"
            fetch = replace_once(fetch, line, line +
                f"\n{spaces}if newAvatars.count == Int(snapshot.childrenCount) {{\n"
                f"{spaces}    self.saveOfflineOwnedAvatars(newAvatars, userID: userId)\n{spaces}}}")
        source = source[:start] + fetch + source[end:]
        start = source.index("    func switchAvatar(")
        line = "                if !success { self.avatars = previousAvatars }"
        before, after = source[:start], source[start:]
        after = after.replace(line, line + """
                if success, let owned = self.offlineOwnedAvatars {
                    let selected = owned.map {
                        self.updateUsedFlag(for: $0, to: $0.name == newAvatar.name ? 1 : 0)
                    }
                    self.saveOfflineOwnedAvatars(selected, userID: userId)
                }""", 1)
        if after == source[start:]:
            raise ValueError("Companion selection callback was not found")
        return before + after
    edit(app / "AuthManager.swift", manager)

    def companions(source):
        source = source.replace("authManager.avatars", "displayedAvatars")
        source = replace_once(source, "    private var usedAvatar: Avatar? {", f"""
    @ObservedObject private var artworkConnectivity = {monitor}.shared

    private var displayedAvatars: [Avatar] {{
        artworkConnectivity.isConnected ? authManager.avatars : (authManager.offlineOwnedAvatars ?? [])
    }}

    private var usedAvatar: Avatar? {{""")
        source = replace_once(source, "            if selectedTab == 0 {", """            if !artworkConnectivity.isConnected && authManager.offlineOwnedAvatars == nil {
                Text("オンラインで所持おともを一度同期してください")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if selectedTab == 0 || !artworkConnectivity.isConnected {""")
        source = replace_once(source, 'Text(selectedTab == 0 ? "おとも一覧" : "持ち物")',
                              'Text(selectedTab == 0 || !artworkConnectivity.isConnected ? "おとも一覧" : "持ち物")')
        source = replace_once(source, 'tabButton(title: "持ち物", index: 1)',
                              'tabButton(title: "持ち物", index: 1).disabled(!artworkConnectivity.isConnected)')
        audit_guard = " && !InitialOnboardingAudit.isEnabled" if name == "drill" else ""
        start = source.index("        .onAppear {")
        end = source.index("        .alert(", start)
        source = source[:start] + f"""        .onAppear {{
            if artworkConnectivity.isConnected{audit_guard} {{ authManager.fetchAvatars {{}} }}
        }}
        .onChange(of: artworkConnectivity.isConnected) {{ connected in
            if connected{audit_guard} {{
                authManager.fetchAvatars {{}}
            }} else if !connected {{
                isPresentingCatalog = false
            }}
        }}
""" + source[end:]
        source = replace_once(source, "    private func switchAvatar(to avatar: Avatar) {",
                              "    private func switchAvatar(to avatar: Avatar) {\n        guard artworkConnectivity.isConnected else { return }")
        return replace_once(source, "            isPresentingCatalog = true",
                            "            if artworkConnectivity.isConnected { isPresentingCatalog = true }")
    edit(app / "AvatarListView.swift", companions)

    def tabs(source):
        if name == "koukou":
            source = replace_once(source,
                'if connectivity.isConnected { AvatarListView(isPresenting: $isPresentingAvatarList) }\n                    else { SchoolOfflineFeatureView(title: "おとも一覧") }',
                'AvatarListView(isPresenting: $isPresentingAvatarList)')
        else:
            pattern = r'if connectivity\.isConnected \{\s*(AvatarListView\(isPresenting: \$isPresentingAvatarList\))\s*\} else \{\s*OfflineUnavailableView\(featureName: "おとも一覧"\)\s*\}'
            source, count = re.subn(pattern, r"\1", source)
            if count != 1:
                raise ValueError("Companion tab was not found")
            if name == "drill":
                source = replace_once(source, "(selectedTab == .companions || selectedTab == .analysis)", "selectedTab == .analysis")
            else:
                source = replace_once(source, "(selectedTab == 2 || selectedTab == 3)", "selectedTab == 3")
        return source
    edit(app / "TopView.swift", tabs)

    if name == "chugaku":
        edit(app / "ContentView.swift", lambda s: s.replace("authManager.activeAvatar?", "visibleActiveAvatar?").replace(
            "    private var avatarName: String", """    private var visibleActiveAvatar: Avatar? {
        connectivity.isConnected ? authManager.activeAvatar : authManager.offlineOwnedAvatars?.first { $0.usedFlag == 1 }
    }

    private var avatarName: String""", 1))
    else:
        home_observer = f"@ObservedObject private var connectivity = {monitor}.shared\n\n    " if name == "koukou" else ""
        edit(app / "ContentView.swift", lambda s: replace_once(s,
            "    private var activeAvatar: Avatar? {\n        authManager.avatars.first(where: { $0.usedFlag == 1 })",
            f"""    {home_observer}private var activeAvatar: Avatar? {{
        if !connectivity.isConnected {{
            return authManager.offlineOwnedAvatars?.first {{ $0.usedFlag == 1 }}
        }}
        return authManager.avatars.first(where: {{ $0.usedFlag == 1 }})"""))


def stage(args):
    name = args.app
    app, monitor = PROJECTS[name]
    source = args.source_root / name
    target = args.output / name
    copy_project(source, target, name, app)
    app_path = target / app
    info = app_path / "Info.plist"
    with info.open("rb") as file:
        plist = plistlib.load(file)
    plist["ITQuestArtworkBaseURL"] = args.worker_url
    with info.open("wb") as file:
        plistlib.dump(plist, file, sort_keys=False)

    filenames = ("R2Artwork.swift", "R2ArtworkCache.swift", "OfflineOwnedAvatars.swift")
    artwork = (R2_SOURCE / filenames[0]).read_text().replace("ConnectivityMonitor.shared", f"{monitor}.shared")
    (app_path / filenames[0]).write_text(artwork)
    shutil.copy2(R2_SOURCE / filenames[1], app_path)
    (app_path / filenames[2]).write_text("""import Foundation

extension AuthManager {
    var offlineOwnedAvatars: [Avatar]? {
        guard let userID = currentUserId,
              let data = UserDefaults.standard.data(forKey: offlineAvatarsKey(userID)) else { return nil }
        return try? JSONDecoder().decode([Avatar].self, from: data)
    }

    func saveOfflineOwnedAvatars(_ avatars: [Avatar], userID: String) {
        guard currentUserId == userID, let data = try? JSONEncoder().encode(avatars) else { return }
        UserDefaults.standard.set(data, forKey: offlineAvatarsKey(userID))
    }

    private func offlineAvatarsKey(_ userID: String) -> String {
        "offlineOwnedAvatars.v1.\\(userID)"
    }
}
""")
    add_sources(target / f"{name}.xcodeproj/project.pbxproj", filenames)
    integrate_backgrounds(app_path, name)
    integrate_inventory(app_path, name, monitor)
    catalog = app_path / "Assets.xcassets"
    subprocess.run([HEAVY_TASK, "--", args.catalog_tool, "--catalog", source / app / "Assets.xcassets",
                    catalog, args.output / "r2/itquest-art-v1"], check=True)
    match_catalog_filenames(catalog)
    if name == "drill":
        remove_drill_unused_videos(catalog)
    print(f"Prepared {name}: {target}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", choices=PROJECTS)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--worker-url", required=True)
    parser.add_argument("--catalog-tool", type=Path, required=True)
    args = parser.parse_args()
    url = urlsplit(args.worker_url)
    if url.scheme != "https" or not url.hostname or url.username or url.password or url.query or url.fragment:
        parser.error("--worker-url must be an HTTPS base URL")
    stage(args)


if __name__ == "__main__":
    main()
