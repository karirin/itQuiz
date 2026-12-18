import SwiftUI
import UIKit

enum R2ArtworkCatalog {
    private static let manifest: [String: R2ArtworkObject]? = {
        guard let asset = NSDataAsset(name: "R2ArtworkManifest") else { return nil }
        return try? JSONDecoder().decode([String: R2ArtworkObject].self, from: asset.data)
    }()

    static var isPrototype: Bool { manifest != nil }

    static func object(named name: String) -> R2ArtworkObject? {
        manifest?[name.precomposedStringWithCanonicalMapping]
    }
}

struct R2Artwork: View {
    let name: String
    let isVisible: Bool
    let displayWidth: CGFloat?

    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @State private var loaded: (key: String, pixels: Int?, image: UIImage)?

    private struct LoadKey: Equatable {
        let name: String
        let isVisible: Bool
        let isConnected: Bool
        let pixels: Int?
    }

    init(_ name: String, isVisible: Bool = true, displayWidth: CGFloat? = nil) {
        self.name = name
        self.isVisible = isVisible
        self.displayWidth = displayWidth
    }

    var body: some View {
        let object = R2ArtworkCatalog.object(named: name)
        let pixels = displayWidth.map { max(1, Int(ceil($0 * displayScale))) }
        let image = loaded.flatMap { $0.key == object?.key ? $0.image : nil }
        return (image.map { Image(uiImage: $0) } ?? Image(name))
            .resizable()
            .interpolation(.high)
            .task(id: LoadKey(name: name, isVisible: isVisible, isConnected: connectivity.isConnected, pixels: pixels)) {
                if loaded?.key != object?.key { loaded = nil }
                guard isVisible, let object, loaded == nil || loaded?.pixels != pixels,
                      let decoded = await R2ArtworkLoader.shared.image(for: object, maxPixelSize: pixels,
                                                                      allowsDownload: connectivity.isConnected),
                      !Task.isCancelled else { return }
                loaded = (object.key, pixels, UIImage(cgImage: decoded))
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-R2ArtworkQA") {
                    NSLog("R2_QA_ARTWORK_RENDERED %@ %@", name, object.key)
                }
#endif
            }
    }
}
