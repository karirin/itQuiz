import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Run from it/ for IT Quest, or use --catalog for a staged school project.
let arguments = CommandLine.arguments
let catalogOnly = arguments.dropFirst().first == "--catalog"
let productionCatalog = arguments.dropFirst().first == "--production-catalog"
let catalogArguments = catalogOnly || productionCatalog
guard catalogArguments ? arguments.count == 5 : (2...3).contains(arguments.count) else {
    fatalError("Usage: prepare-r2-artwork OUTPUT_DIRECTORY [R2_HTTPS_BASE_URL] or --catalog/--production-catalog INPUT_CATALOG OUTPUT_CATALOG OBJECT_DIRECTORY")
}
let files = FileManager.default
let source = URL(fileURLWithPath: files.currentDirectoryPath, isDirectory: true)
let root = source.deletingLastPathComponent()
let output = URL(fileURLWithPath: arguments[1], isDirectory: true)
let app = output.appendingPathComponent("it", isDirectory: true)
let objects = catalogArguments ? URL(fileURLWithPath: arguments[4], isDirectory: true)
    : output.appendingPathComponent("r2/itquest-art-v1", isDirectory: true)
let inputCatalog = catalogArguments ? URL(fileURLWithPath: arguments[2], isDirectory: true)
    : source.appendingPathComponent("Assets.xcassets")
let catalog = catalogArguments ? URL(fileURLWithPath: arguments[3], isDirectory: true)
    : app.appendingPathComponent("Assets.xcassets")
let baseURL = !catalogOnly && arguments.count == 3 ? URL(string: arguments[2]) : nil

func children(_ url: URL) throws -> [URL] {
    try files.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
}
func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
    try encoder.encode(value).write(to: url)
}

struct RemoteObject: Codable {
    let key: String
    let bytes: Int
}

func lightweightPNG(_ imageURL: URL, maxDimension: Int) -> Data? {
    guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
          CGImageSourceGetCount(source) == 1,
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int,
          max(width, height) > maxDimension,
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: maxDimension
          ] as CFDictionary) else { return nil }

    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
}

let omitted: Set<String> = [
    "StoryForestWorldPreviewIllustration", "StoryForestWorldPreviewIllustrationOverview",
    "StoryForestWorldSharpBackground", "StoryForestWorldPreviewDiorama",
    "StoryForestWorldPreviewVivid", "StoryForestWorldPreviewWatercolor",
    "common_video", "gacha1", "test", "test1", "出会い", "物語のはじまり"
]
var entries: [String: RemoteObject] = [:]
var resized = 0

func stageCatalog(_ from: URL, _ to: URL, namespace: String = "") throws {
    try files.createDirectory(at: to, withIntermediateDirectories: true)
    for item in try children(from) {
        let suffix = item.pathExtension
        let name = item.deletingPathExtension().lastPathComponent.precomposedStringWithCanonicalMapping
        let destination = to.appendingPathComponent(item.lastPathComponent)
        if !catalogOnly, omitted.contains(name), suffix == "imageset" || suffix == "dataset" { continue }
        if suffix == "imageset" {
            try files.createDirectory(at: destination, withIntermediateDirectories: false)
            let infoURL = item.appendingPathComponent("Contents.json")
            var info: [String: Any]
            if catalogOnly && !files.fileExists(atPath: infoURL.path) {
                let images = try children(item).filter { ["png", "jpeg", "jpg", "heic"].contains($0.pathExtension.lowercased()) }
                guard images.count == 1 else {
                    throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: infoURL.path])
                }
                info = ["images": [["filename": images[0].lastPathComponent, "idiom": "universal"]],
                        "info": ["author": "xcode", "version": 1]]
            } else {
                info = try JSONSerialization.jsonObject(with: Data(contentsOf: infoURL)) as! [String: Any]
            }
            let imageEntries = info["images"] as? [[String: Any]] ?? []
            let populated = imageEntries.filter { $0["filename"] != nil }
            let canDeliverOriginal = populated.count == 1
                && (populated[0]["idiom"] as? String) == "universal"
                && Set(populated[0].keys).isSubset(of: ["filename", "idiom", "scale"])
            let filenames = Set(imageEntries.compactMap { $0["filename"] as? String })
            var replacements: [String: String] = [:]
            let keepOriginal = name.hasPrefix("Premium") || name.hasPrefix("Paywall")
                || name.hasPrefix("Question") || name.hasPrefix("StoryForestWorldTall")
                // Imageで直接表示する文字入りのホームボタンは原寸で同梱する。
                || ["HomeDungeonButtonLandscapeV2", "HomeTrainingButtonLandscapeV2",
                    "HomeLearningVideoClassroomTeal", "HomeRankedLeagueCitrineFestival",
                    "DungeonIntroductionJourney"].contains(name)
                || name.contains("図解")
            for filename in filenames.sorted() {
                let original = item.appendingPathComponent(filename)
                let ext = original.pathExtension.lowercased()
                guard files.fileExists(atPath: original.path) else { continue }
                let bytes = (try original.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
                let isBackground = name.localizedCaseInsensitiveContains("background")
                    || name.contains("背景") || name.hasPrefix("limited-card-") || name.hasPrefix("limited-banner-")
                let maxDimension = isBackground ? 780 : 420
                if !keepOriginal, ["png", "jpeg", "jpg", "heic"].contains(ext), bytes >= 100_000,
                   let fallback = lightweightPNG(original, maxDimension: maxDimension), fallback.count < bytes {
                    let fallbackName = "fallback-\(replacements.count).png"
                    replacements[filename] = fallbackName
                    try fallback.write(to: destination.appendingPathComponent(fallbackName))
                    resized += 1
                    if canDeliverOriginal, bytes <= 24_000_000, !catalogOnly || isBackground {
                        let hash = SHA256.hash(data: try Data(contentsOf: original, options: .mappedIfSafe))
                        let objectName = hash.map { String(format: "%02x", $0) }.joined() + "." + ext
                        let target = objects.appendingPathComponent(objectName)
                        if !files.fileExists(atPath: target.path) { try files.copyItem(at: original, to: target) }
                        entries[namespace + name] = RemoteObject(key: objectName, bytes: bytes)
                    }
                } else {
                    try files.copyItem(at: original, to: destination.appendingPathComponent(filename))
                }
            }
            info["images"] = imageEntries.map { entry in
                var entry = entry
                if let filename = entry["filename"] as? String, let fallback = replacements[filename] {
                    entry["filename"] = fallback
                }
                return entry
            }
            try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys])
                .write(to: destination.appendingPathComponent("Contents.json"))
        } else if suffix.isEmpty, try item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            let infoURL = item.appendingPathComponent("Contents.json")
            let info = (try? Data(contentsOf: infoURL)).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            let namespaced = (info?["properties"] as? [String: Any])?["provides-namespace"] as? Bool == true
            try stageCatalog(item, destination, namespace: namespace + (namespaced ? name + "/" : ""))
        } else {
            try files.copyItem(at: item, to: destination)
        }
    }
}

guard files.fileExists(atPath: inputCatalog.path), !files.fileExists(atPath: catalogArguments ? catalog.path : output.path) else {
    fatalError("Run from it/ with a new output directory.")
}
if !catalogArguments && arguments.count == 3 {
    guard let baseURL, baseURL.scheme == "https", baseURL.host != nil,
          baseURL.user == nil, baseURL.password == nil, baseURL.query == nil, baseURL.fragment == nil
    else { fatalError("Use the HTTPS base URL of the R2 bucket.") }
}
try files.createDirectory(at: objects, withIntermediateDirectories: true)

if !catalogArguments {
    try files.createDirectory(at: app, withIntermediateDirectories: true)
    let sourceProject = root.appendingPathComponent("it.xcodeproj")
    let stagedProject = output.appendingPathComponent("it.xcodeproj")
    try files.createDirectory(at: stagedProject, withIntermediateDirectories: false)
    try files.copyItem(at: sourceProject.appendingPathComponent("project.pbxproj"),
                       to: stagedProject.appendingPathComponent("project.pbxproj"))
    let stagedProjectFile = stagedProject.appendingPathComponent("project.pbxproj")
    let stagedSettings = try String(contentsOf: stagedProjectFile, encoding: .utf8)
        .replacingOccurrences(of: "path = RuntimeAssets.xcassets;", with: "path = Assets.xcassets;")
    try stagedSettings.write(to: stagedProjectFile, atomically: true, encoding: .utf8)
    try files.copyItem(at: sourceProject.appendingPathComponent("xcshareddata"),
                       to: stagedProject.appendingPathComponent("xcshareddata"))
    let workspaceData = stagedProject.appendingPathComponent("project.xcworkspace/xcshareddata")
    try files.createDirectory(at: workspaceData, withIntermediateDirectories: true)
    let lock = sourceProject.appendingPathComponent("project.xcworkspace/xcshareddata/swiftpm")
    if files.fileExists(atPath: lock.path) {
        try files.copyItem(at: lock, to: workspaceData.appendingPathComponent("swiftpm"))
    }
    let storeKit = root.appendingPathComponent("StoreKit.storekit")
    if files.fileExists(atPath: storeKit.path) {
        try files.createSymbolicLink(at: output.appendingPathComponent(storeKit.lastPathComponent), withDestinationURL: storeKit)
    }
    let sourceDirectories: Set<String> = [
        "App", "Fonts", "Gacha", "Guerrilla", "ManagerList", "Managers", "Modal", "Preview Content",
        "Quiz", "Ranking", "Scripts", "Settings", "Story", "Subscription", "User"
    ]
    for item in try children(source) where sourceDirectories.contains(item.lastPathComponent)
        || ["swift", "mp3", "entitlements"].contains(item.pathExtension) || item.lastPathComponent == "GoogleService-Info.plist" {
        try files.createSymbolicLink(at: app.appendingPathComponent(item.lastPathComponent), withDestinationURL: item)
    }
    let info = try Data(contentsOf: source.appendingPathComponent("Info.plist"))
    var plist = try PropertyListSerialization.propertyList(from: info, format: nil) as! [String: Any]
    plist["ITQuestArtworkBaseURL"] = baseURL?.absoluteString
    try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        .write(to: app.appendingPathComponent("Info.plist"))
}

try stageCatalog(inputCatalog, catalog)
let manifest = catalog.appendingPathComponent("R2ArtworkManifest.dataset")
try files.createDirectory(at: manifest, withIntermediateDirectories: false)
try writeJSON(entries, to: manifest.appendingPathComponent("artwork.json"))
let manifestInfo = #"{"data":[{"filename":"artwork.json","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#
try Data(manifestInfo.utf8).write(to: manifest.appendingPathComponent("Contents.json"))
if productionCatalog {
    func fingerprints(_ directory: URL) throws -> [String: String] {
        let enumerator = files.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey],
                                          options: [.skipsHiddenFiles])!
        var result: [String: String] = [:]
        for case let file as URL in enumerator {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let relative = String(file.path.dropFirst(directory.path.count + 1))
            result[relative] = SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe))
                .map { String(format: "%02x", $0) }.joined()
        }
        return result
    }
    try writeJSON(["source": fingerprints(inputCatalog), "runtime": fingerprints(catalog)],
                  to: catalog.deletingPathExtension().appendingPathExtension("fingerprint.json"))
}
print("Prepared \(resized) lightweight renditions, \(entries.count) remote references and \(try children(objects).count) R2 objects.")
