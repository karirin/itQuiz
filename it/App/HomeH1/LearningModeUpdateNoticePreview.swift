#if DEBUG
import SwiftUI
import UIKit

/// 隔離した表示確認。既読フラグと学習記録は変更しない。
struct LearningModeUpdateNoticePreview: View {
    @State private var isPresented = true

    var body: some View {
        Color(red: 0.83, green: 0.9, blue: 0.85)
            .learningModeUpdateNotice(isPresented: isPresented, onShown: {},
                                     onOpen: { _ in isPresented = false },
                                     onLater: { isPresented = false })
            .task {
                guard ProcessInfo.processInfo.arguments.contains("-CaptureLearningModeUpdateNotice") else { return }
                do {
                    try captureCards()
                } catch {
                    NSLog("LEARNING_UPDATE_CAPTURE_FAILED %@", String(describing: error))
                }
            }
    }

    @MainActor private func captureCards() throws {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LearningModeUpdateNoticePreview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scenarios: [(String, CGFloat, CGFloat, ColorScheme, DynamicTypeSize)] = [
            ("light", 390, 744, .light, .large),
            ("dark", 390, 744, .dark, .large),
            ("large-text", 375, 600, .light, .accessibility5)
        ]
        var files = [String]()
        for (name, width, height, scheme, typeSize) in scenarios {
            let renderer = ImageRenderer(content:
                Color(red: 0.83, green: 0.9, blue: 0.85)
                    .overlay {
                        LearningModeUpdateNoticeCard(onOpen: { _ in }, onLater: {})
                            .frame(width: min(400, width - 32), height: min(680, height - 64))
                    }
                    .frame(width: width, height: height)
                    .environment(\.colorScheme, scheme)
                    .environment(\.dynamicTypeSize, typeSize)
            )
            renderer.scale = 2
            guard let data = renderer.uiImage?.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            let filename = "\(name).png"
            try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
            files.append(filename)
        }
        let manifest: [String: Any] = ["files": files, "presentationFlagsChanged": false,
                                       "renderer": "SwiftUI ImageRenderer on iPhone"]
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("manifest.json"), options: .atomic)
        NSLog("LEARNING_UPDATE_CAPTURE_SAVED %@", directory.path)
    }
}
#endif
