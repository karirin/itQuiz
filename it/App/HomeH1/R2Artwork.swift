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
    var isVisible = true

    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @State private var loaded: (key: String, image: UIImage)?
    private var object: R2ArtworkObject? { R2ArtworkCatalog.object(named: name) }

    private struct LoadKey: Equatable {
        let name: String
        let isVisible: Bool
        let isConnected: Bool
    }

    init(_ name: String, isVisible: Bool = true) {
        self.name = name
        self.isVisible = isVisible
    }

    var body: some View {
        artwork
            .resizable()
            .interpolation(.high)
            .task(id: LoadKey(name: name, isVisible: isVisible, isConnected: connectivity.isConnected)) {
                if loaded?.key != object?.key { loaded = nil }
                guard isVisible, let object, loaded == nil,
                      let data = await R2ArtworkLoader.shared.imageData(for: object, allowsDownload: connectivity.isConnected),
                      !Task.isCancelled, let image = UIImage(data: data) else { return }
                loaded = (object.key, image)
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-R2ArtworkQA") {
                    NSLog("R2_QA_ARTWORK_RENDERED %@ %@", name, object.key)
                }
#endif
            }
    }

    private var artwork: Image {
        if let loaded, loaded.key == object?.key { return Image(uiImage: loaded.image) }
        return Image(name)
    }
}
