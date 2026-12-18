import Foundation
import CoreGraphics
import ImageIO
import CryptoKit

struct PromptSet: Decodable {
    struct Asset: Decodable {
        let name: String
        let level: String
        let kind: String
    }
    let assets: [Asset]
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let prompts = try JSONDecoder().decode(PromptSet.self, from: Data(contentsOf:
    root.appendingPathComponent("output/qualification-artwork-20261211/prompts.json")))
precondition(prompts.assets.count == 48)
precondition(Set(prompts.assets.map(\.level)).count == 16)
var hashes = Set<String>()
var results = [[String: Any]]()
for asset in prompts.assets {
    let group = asset.kind == "monster" ? "モンスター" : "背景"
    let directory = root.appendingPathComponent("Assets.xcassets/\(group)/\(asset.name).imageset")
    let contents = try JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent("Contents.json"))) as! [String: Any]
    let images = contents["images"] as! [[String: Any]]
    precondition(images.count == 1 && images[0]["idiom"] as? String == "universal", asset.name)
    let file = directory.appendingPathComponent(images[0]["filename"] as! String)
    let data = try Data(contentsOf: file)
    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    precondition(hashes.insert(hash).inserted, "Reused artwork: \(asset.name)")
    let source = CGImageSourceCreateWithData(data as CFData, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let width = image.width, height = image.height
    precondition(width >= 800 && height >= 800, "Source too small: \(asset.name)")
    var result: [String: Any] = ["name": asset.name, "width": width, "height": height, "sha256": hash]
    if asset.kind == "monster" {
        precondition(abs(Double(width) / Double(height) - 1) < 0.08, "Monster framing: \(asset.name)")
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var transparent = 0, visible = 0, edgeVisible = 0
        for y in 0..<height {
            for x in 0..<width {
                let alpha = pixels[(y * width + x) * 4 + 3]
                if alpha == 0 { transparent += 1 }
                if alpha > 20 {
                    visible += 1
                    if x < 4 || y < 4 || x >= width - 4 || y >= height - 4 { edgeVisible += 1 }
                }
            }
        }
        let fraction = Double(transparent) / Double(width * height)
        precondition(fraction > 0.15 && fraction < 0.9, "True alpha required: \(asset.name)")
        precondition(visible > width * height / 10 && edgeVisible == 0, "Clipped or empty sprite: \(asset.name)")
        result["transparentFraction"] = fraction
    } else {
        let aspect = Double(height) / Double(width)
        precondition(aspect >= 1.6 && aspect <= 2.5, "Portrait background required: \(asset.name)")
    }
    results.append(result)
}
let report = root.appendingPathComponent("output/qualification-artwork-20261211/asset-verification.json")
try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]).write(to: report)
print("Verified 48 distinct new source images: 16 portrait backgrounds and 32 transparent full-body monsters")
