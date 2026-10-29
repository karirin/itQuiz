"""Exercise catalog reuse and artwork fallback without Firebase or a UI session."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


gacha = (ROOT / "Gacha/GachaView.swift").read_text()
illustrated = (ROOT / "App/IllustratedView.swift").read_text()
artwork = (ROOT / "Gacha/LimitedGachaView.swift").read_text()
swift = r"""
import Foundation
struct Color {
    init(hex: String) {}
    init(red: Double, green: Double, blue: Double) {}
    static let gray = Color(hex: ""), blue = gray, cyan = gray, purple = gray, pink = gray, white = gray
    static let orange = gray, yellow = gray, red = gray
    func opacity(_ value: Double) -> Self { self }
}
enum UnitPoint { case topLeading, bottomTrailing }
struct LinearGradient { init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {} }
enum GachaCatalogTier: Int { case normal, rare, superRare, ultraRare, legendRare, mythicRare, ultimateRare }
var catalogBuildCount = 0
struct UIImage {
    static var lookups = 0
    init?(named name: String) {
        Self.lookups += 1
        guard name == "魔女ネッキー" else { return nil }
    }
}
"""
swift += (ROOT / "Gacha/LimitedGachaEvent.swift").read_text() + "\n"
for marker in ["enum GachaRarity:", "enum GachaMode {", "class GachaManager {", "extension GachaRarity {"]:
    swift += declaration(gacha, marker) + "\n"

build = declaration(illustrated, "private static func buildAllItems()")
instrumented = build.replace("-> [Item] {", "-> [Item] {\n        catalogBuildCount += 1", 1)
data = illustrated[illustrated.index("    // MARK: - Data"):illustrated.index("    // MARK: - State")]
swift += "struct IllustratedView {\n"
swift += declaration(illustrated, "struct Item:") + "\n"
swift += declaration(illustrated, "enum Rarity:") + "\n" + data + instrumented + "\n}\n"
swift += declaration(illustrated, "private extension IllustratedView.Rarity {") + "\n"
swift += declaration(artwork, "enum OtomoArtwork {") + "\n"
# The old work is kept only as a timing reference; the catalog and all its data are production code.
swift += "struct UncachedCatalog { typealias Item = IllustratedView.Item; typealias Rarity = IllustratedView.Rarity\n"
swift += build.replace("private static", "static", 1) + "\n}\n"
swift += r"""
let first = IllustratedView().allItems
precondition(!first.isEmpty && Set(first.map(\.name)).count == first.count)
let expected = Set(first.map(\.name))
let cachedStart = ProcessInfo.processInfo.systemUptime
for _ in 0..<1000 {
    let view = IllustratedView()
    precondition(view.allItems.count == first.count)
    precondition(IllustratedView.rarityByName.count == first.count)
}
let cachedMS = (ProcessInfo.processInfo.systemUptime - cachedStart) * 1000
precondition(catalogBuildCount == 1, "Recreating a navigation destination must reuse the catalog")
precondition(Set(IllustratedView.rarityByName.keys) == expected)
for event in LimitedGachaEvent.allCases {
    for companion in event.companions {
        precondition(expected.contains(companion.name), "Seasonal characters must stay in the catalog")
    }
}
let uncachedStart = ProcessInfo.processInfo.systemUptime
for _ in 0..<1000 { precondition(UncachedCatalog.buildAllItems().count == first.count) }
let uncachedMS = (ProcessInfo.processInfo.systemUptime - uncachedStart) * 1000
for item in GachaManager(mode: .normal).catalogItems {
    precondition(OtomoArtwork.imageName(for: item.name) == item.name)
}
precondition(UIImage.lookups == 0, "Ordinary artwork must not allocate UIImages to resolve names")
precondition(OtomoArtwork.imageName(for: "魔女ネッキー") == "魔女ネッキー")
precondition(OtomoArtwork.imageName(for: "おばけピョン吉") == "ピョン吉")
precondition(OtomoArtwork.imageName(for: "創世の極煌竜エーテル") == "questionmark.circle.fill")
print("Tab performance checks passed: \(first.count) characters, one catalog build across 1,000 destinations")
print(String(format: "Catalog work (1,000 repetitions): uncached %.2f ms, reused %.2f ms", uncachedMS, cachedMS))
"""
with tempfile.TemporaryDirectory(prefix="tab-performance-") as temporary:
    source = Path(temporary) / "main.swift"
    binary = Path(temporary) / "tests"
    source.write_text(swift)
    subprocess.run(["xcrun", "swiftc", str(source), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
