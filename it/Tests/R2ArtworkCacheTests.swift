import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

private final class TestArtworkProtocol: URLProtocol, @unchecked Sendable {
    static let payload = png(red: 128)
    static let object = objectForPNG(payload)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if request.url?.host == "offline.example" {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let matches = request.url?.absoluteString == "https://assets.example/itquest-art-v1/" + Self.object.key
        let status = request.url?.host == "limited.example" ? 429 : matches ? 200 : 404
        let response = HTTPURLResponse(url: request.url!, statusCode: status,
                                       httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if matches { client?.urlProtocol(self, didLoad: Self.payload) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private func png(red: UInt8, width: Int = 1, height: Int = 1) -> Data {
    let pixels = Data(repeating: red, count: width * height * 4)
    let provider = CGDataProvider(data: pixels as CFData)!
    let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    let output = NSMutableData()
    let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
    return output as Data
}

private func objectForPNG(_ data: Data) -> R2ArtworkObject {
    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    return R2ArtworkObject(key: hash + ".png", bytes: data.count)
}

@main
struct R2ArtworkCacheTests {
    static func main() async throws {
        precondition(R2ArtworkCache.byteLimit == 100_000_000)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let data = [png(red: 1), png(red: 2), png(red: 3)]
        let objects = data.map(objectForPNG)
        let limit = data.map(\.count).sorted().suffix(2).reduce(0, +)
        let cache = R2ArtworkCache(directory: directory, limit: limit)
        try await cache.store(data[0], for: objects[0])
        try await cache.store(data[1], for: objects[1])
        let oldest = directory.appendingPathComponent(objects[1].key)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)],
                                              ofItemAtPath: oldest.path)
        let refreshed = try await cache.read(objects[0])
        precondition(refreshed == data[0])
        try await cache.store(data[2], for: objects[2])
        let evicted = try await cache.read(objects[1])
        let recent = try await cache.read(objects[2])
        precondition(evicted == nil && recent == data[2])
        try await cache.store(data[0], for: objects[1])
        let wrongHash = try await cache.read(objects[1])
        precondition(wrongHash == nil)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
        let bytes = try files.reduce(0) { total, file in
            total + (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        }
        precondition(bytes <= limit)

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TestArtworkProtocol.self]
        let loader = R2ArtworkLoader(baseURL: URL(string: "https://assets.example/itquest-art-v1"),
                                     cache: cache, session: URLSession(configuration: config))
        let offlineMiss = await loader.imageData(for: TestArtworkProtocol.object, allowsDownload: false)
        precondition(offlineMiss == nil)
        let online = await loader.imageData(for: TestArtworkProtocol.object, allowsDownload: true)
        precondition(online == TestArtworkProtocol.payload)
        let offlineHit = await loader.imageData(for: TestArtworkProtocol.object, allowsDownload: false)
        precondition(offlineHit == TestArtworkProtocol.payload)
        let missing = await loader.imageData(for: objectForPNG(png(red: 250)), allowsDownload: true)
        precondition(missing == nil)

        let portrait = png(red: 240, width: 200, height: 300)
        let portraitObject = objectForPNG(portrait)
        let portraitDirectory = directory.appendingPathComponent("portraits")
        let portraitCache = R2ArtworkCache(directory: portraitDirectory)
        let portraitLoader = R2ArtworkLoader(baseURL: nil, cache: portraitCache, session: .shared)
        try await portraitCache.store(portrait, for: portraitObject)
        let small = await portraitLoader.image(for: portraitObject, maxPixelSize: 90, allowsDownload: false)
        let full = await portraitLoader.image(for: portraitObject, maxPixelSize: nil, allowsDownload: false)
        precondition(small?.width == 60 && small?.height == 90)
        precondition(full?.width == 200 && full?.height == 300)
        try FileManager.default.removeItem(at: portraitDirectory)
        let reused = await portraitLoader.image(for: portraitObject, maxPixelSize: 90, allowsDownload: false)
        precondition(reused === small, "A warm render must reuse decoded pixels without reading disk")

        for host in ["limited.example", "offline.example"] {
            let emptyCache = R2ArtworkCache(directory: directory.appendingPathComponent(host))
            let unavailableLoader = R2ArtworkLoader(baseURL: URL(string: "https://\(host)/itquest-art-v1"),
                                                    cache: emptyCache, session: URLSession(configuration: config))
            let unavailable = await unavailableLoader.imageData(for: TestArtworkProtocol.object, allowsDownload: true)
            precondition(unavailable == nil)
            let saved = try await emptyCache.read(TestArtworkProtocol.object)
            precondition(saved == nil)
            // A known-good cached image remains usable while delivery is unavailable.
            try await emptyCache.store(TestArtworkProtocol.payload, for: TestArtworkProtocol.object)
            let reused = await unavailableLoader.imageData(for: TestArtworkProtocol.object, allowsDownload: true)
            precondition(reused == TestArtworkProtocol.payload)
        }

        print("PASS: HTTPS path, empty offline cache, HTTP 429, transport outage, cached reuse during outage, digest validation, and cache limit")
    }
}
