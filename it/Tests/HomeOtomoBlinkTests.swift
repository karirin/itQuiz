import Foundation
import CoreGraphics
import ImageIO

@main
struct HomeOtomoBlinkTests {
    static func pixels(_ image: CGImage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }

    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let manifestURL = root.appendingPathComponent("GeneratedAssets/HomeOtomo/all-2026-10-28/manifest.json")
        let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as! [[String: Any]]
        let names = Set(rows.map { $0["name"] as! String })
        precondition(names.count == 153)
        precondition(Set(HomeOtomoBlinkCatalog.profiles.keys) == names, "Every companion needs an explicit review")
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let blink = HomeOtomoBlink(start: start)
        for (elapsed, frame) in [(-0.1, 0), (0, 1), (0.04, 1), (0.06, 2), (0.12, 2), (0.15, 1), (0.21, 0), (2, 0)] {
            precondition(blink.frameIndex(at: start.addingTimeInterval(elapsed)) == frame)
        }
        let tap = HomeOtomoHop(kind: .tap, start: start)
        let idle = HomeOtomoHop(kind: .idle, start: start)
        precondition(tap.blinkFrameIndex(at: start) == 0)
        precondition(tap.blinkFrameIndex(at: start.addingTimeInterval(0.17)) == 2)
        precondition(tap.blinkFrameIndex(at: start.addingTimeInterval(0.32)) == 0,
                     "Tap reactions must reopen their eyes before landing")
        precondition(idle.blinkFrameIndex(at: start.addingTimeInterval(0.17)) == 0)
        precondition(tap.pose(at: start.addingTimeInterval(0.35))!.lift > 0)
        precondition(tap.pose(at: start.addingTimeInterval(0.7)) == nil)

        var animated = 0, still = 0, frames = 0
        let began = Date()
        for row in rows {
            autoreleasepool {
                let name = row["name"] as! String
                let profile = HomeOtomoBlinkCatalog.profiles[name]!
                let sourceURL = root.appendingPathComponent(row["source"] as! String)
                let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil)!
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
                let original = pixels(image)
                let eyes = profile.eyes
                if eyes.isEmpty {
                    if case .still(let reason) = profile { precondition(!reason.isEmpty) }
                    let result = HomeOtomoBlinkRenderer.render(image, eyes: [], openness: 0.04)!
                    precondition(pixels(result) == original, "Still eyes must retain the original: \(name)")
                    still += 1
                    return
                }
                animated += 1
                var eyeMask = [Bool](repeating: false, count: image.width * image.height)
                for eye in eyes {
                    precondition(eye.x > 0 && eye.x < 256 && eye.y > 0 && eye.y < 256)
                    precondition(eye.width > 0 && eye.height > 0)
                    let c = abs(cos(eye.angle * .pi / 180)), s = abs(sin(eye.angle * .pi / 180))
                    let rx = eye.width * 0.85, ry = eye.height * 0.9
                    let boundX = c * rx + s * ry, boundY = s * rx + c * ry
                    let left = max(0, Int(floor((eye.x - boundX) / 256 * Double(image.width))))
                    let right = min(image.width - 1, Int(ceil((eye.x + boundX) / 256 * Double(image.width))))
                    let top = max(0, Int(floor((eye.y - boundY) / 256 * Double(image.height))))
                    let bottom = min(image.height - 1, Int(ceil((eye.y + boundY) / 256 * Double(image.height))))
                    for y in top...bottom { for x in left...right { eyeMask[y * image.width + x] = true } }
                }
                precondition(Double(eyeMask.filter { $0 }.count) / Double(eyeMask.count) < 0.15,
                             "Blink regions must stay local to eyes: \(name)")
                for openness in [0.5, 0.04] {
                    let rendered = HomeOtomoBlinkRenderer.render(image, eyes: eyes, openness: openness)!
                    precondition(rendered.width == image.width && rendered.height == image.height)
                    let output = pixels(rendered)
                    var changed = 0
                    for pixel in 0..<eyeMask.count {
                        let i = pixel * 4
                        precondition(original[i + 3] == output[i + 3], "Alpha/outline changed: \(name)")
                        let differs = (0..<3).contains { original[i + $0] != output[i + $0] }
                        if differs {
                            precondition(eyeMask[pixel], "Body pixel changed outside eyes: \(name)")
                            changed += 1
                        }
                    }
                    precondition(changed > 0, "Animated eyes need a visible change: \(name)")
                    frames += 1
                }
            }
        }
        let motion = try String(contentsOf: root.appendingPathComponent("App/HomeH1/HomeOtomoMotion.swift"), encoding: .utf8)
        precondition(!motion.contains("blinkImageName"), "Do not reintroduce generated full-body swaps")
        print("PASS: \(names.count) reviewed companions (\(animated) animated, \(still) original expressions)")
        print("PASS: \(frames) frames preserve every alpha value, source size, and every pixel outside eyes")
        print(String(format: "Render and pixel checks: %.2fs", Date().timeIntervalSince(began)))
    }
}
