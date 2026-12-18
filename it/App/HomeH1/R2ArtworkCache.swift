import CryptoKit
import Foundation
import ImageIO

struct R2ArtworkObject: Decodable, Equatable {
    let key: String
    let bytes: Int

    var isValid: Bool {
        let parts = key.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].utf8.count == 64
            && parts[0].utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
            && ["png", "jpg", "jpeg", "heic"].contains(parts[1])
            && (1...24_000_000).contains(bytes)
    }

    func matches(_ data: Data) -> Bool {
        guard data.count == bytes else { return false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return key.hasPrefix(digest + ".")
    }
}

actor R2ArtworkCache {
    static let byteLimit = 100_000_000
    private let directory: URL
    private let limit: Int
    private let files = FileManager.default

    init(directory: URL, limit: Int = R2ArtworkCache.byteLimit) {
        self.directory = directory
        self.limit = limit
    }

    func read(_ object: R2ArtworkObject) throws -> Data? {
        guard object.isValid, object.bytes <= limit else { return nil }
        let url = directory.appendingPathComponent(object.key)
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        guard object.matches(data) else {
            try files.removeItem(at: url)
            return nil
        }
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return data
    }

    func store(_ data: Data, for object: R2ArtworkObject) throws {
        guard object.isValid, object.bytes <= limit, object.matches(data),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return }
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if try read(object) != nil { return }

        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
            .compactMap { url -> (url: URL, bytes: Int, lastUsed: Date)? in
                let values = try url.resourceValues(forKeys: keys)
                guard values.isRegularFile == true, let bytes = values.fileSize else { return nil }
                return (url, bytes, values.contentModificationDate ?? .distantPast)
            }
            .sorted { $0.lastUsed < $1.lastUsed }
        var bytesUsed = entries.reduce(0) { $0 + $1.bytes }
        for entry in entries where bytesUsed + data.count > limit {
            try files.removeItem(at: entry.url)
            bytesUsed -= entry.bytes
        }
        try data.write(to: directory.appendingPathComponent(object.key), options: .atomic)
    }
}

actor R2ArtworkLoader {
    static let shared = R2ArtworkLoader(baseURL: configuredURL, cache: sharedCache, session: defaultSession)

    private let baseURL: URL?
    private let cache: R2ArtworkCache
    private let session: URLSession

    private static let configuredURL: URL? = {
        guard let rawURL = Bundle.main.object(forInfoDictionaryKey: "ITQuestArtworkBaseURL") as? String,
              let url = URL(string: rawURL), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        return url.appendingPathComponent("itquest-art-v1", isDirectory: true)
    }()
    private static let sharedCache = R2ArtworkCache(directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ITQuestR2Artwork-v1", isDirectory: true))
    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 2
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 20
        configuration.allowsConstrainedNetworkAccess = false
        return URLSession(configuration: configuration)
    }()
    private var requests: [String: Task<Data?, Never>] = [:]
    private var retryAfter: [String: Date] = [:]
    private let images = NSCache<NSString, CGImage>()

    init(baseURL: URL?, cache: R2ArtworkCache, session: URLSession) {
        self.baseURL = baseURL
        self.cache = cache
        self.session = session
        images.totalCostLimit = 48 * 1024 * 1024
    }

    /// Decode on the loader actor. Returning to a screen can reuse its display-ready pixels.
    func image(for object: R2ArtworkObject, maxPixelSize: Int?, allowsDownload: Bool) async -> CGImage? {
        let cacheKey = "\(object.key):\(maxPixelSize ?? 0)" as NSString
        if let image = images.object(forKey: cacheKey) { return image }
        guard !Task.isCancelled,
              let data = await imageData(for: object, allowsDownload: allowsDownload),
              !Task.isCancelled else { return nil }
        // Another view may have finished decoding the same image while awaiting the file.
        if let image = images.object(forKey: cacheKey) { return image }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let longestSide = max(width, height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(longestSide, maxPixelSize ?? longestSide),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        images.setObject(image, forKey: cacheKey, cost: image.bytesPerRow * image.height)
        return image
    }

    func imageData(for object: R2ArtworkObject, allowsDownload: Bool) async -> Data? {
        guard object.isValid else { return nil }
        if let saved = try? await cache.read(object) { return saved }
        guard allowsDownload, let baseURL, Date() >= retryAfter[object.key, default: .distantPast] else { return nil }
        if let request = requests[object.key] { return await request.value }
        let url = baseURL.appendingPathComponent(object.key)
        let request = Task { [session, cache] () -> Data? in
            do {
                let (temporaryFile, response) = try await session.download(from: url)
                defer { try? FileManager.default.removeItem(at: temporaryFile) }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      http.url?.scheme == "https", http.url?.host == url.host,
                      try temporaryFile.resourceValues(forKeys: [.fileSizeKey]).fileSize == object.bytes else { return nil }
                let data = try Data(contentsOf: temporaryFile)
                guard object.matches(data) else { return nil }
                try? await cache.store(data, for: object)
                return data
            } catch {
                return nil
            }
        }
        requests[object.key] = request
        let data = await request.value
        requests[object.key] = nil
        retryAfter[object.key] = data == nil ? Date().addingTimeInterval(60) : nil
        return data
    }
}
