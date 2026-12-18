import Foundation
import CoreGraphics

/// 元絵を256×256に換算した目の中心・大きさ。体や顔の輪郭には触れない。
struct HomeOtomoEye {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    var angle: Double = 0

    init(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ angle: Double = 0) {
        self.x = x; self.y = y; self.width = width; self.height = height; self.angle = angle
    }
}

enum HomeOtomoBlinkProfile {
    case eyes([HomeOtomoEye])
    /// 元から目閉じ、無機物のセンサー、細かすぎる目は元絵を保つ。
    case still(String)

    var eyes: [HomeOtomoEye] {
        if case .eyes(let eyes) = self { return eyes }
        return []
    }
}

struct HomeOtomoBlink: Equatable {
    let start: Date
    static let duration: TimeInterval = 0.20

    /// 閉じる45ms → 閉じた状態80ms → 開く75ms。
    func frameIndex(at date: Date) -> Int {
        switch date.timeIntervalSince(start) {
        case 0..<0.045: return 1
        case 0.045..<0.125: return 2
        case 0.125..<Self.duration: return 1
        default: return 0
        }
    }
}

/// 全身の生成差分を使わず、同じ元絵の目だけを縦方向に閉じる。
/// 目の外の画素・全画素のアルファ値・画像サイズは変えない。
enum HomeOtomoBlinkRenderer {
    static func render(_ image: CGImage, eyes: [HomeOtomoEye], openness: Double) -> CGImage? {
        guard !eyes.isEmpty, openness >= 0, openness < 1 else { return image }
        let width = image.width, height = image.height
        let stride = width * 4
        var original = [UInt8](repeating: 0, count: stride * height)
        let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let didDraw = original.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: stride,
                                          space: colorSpace, bitmapInfo: info) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard didDraw else { return nil }
        var output = original
        for eye in eyes {
            guard !Task.isCancelled else { return nil }
            let cx = eye.x / 256 * Double(width), cy = eye.y / 256 * Double(height)
            let eyeWidth = eye.width / 256 * Double(width)
            let eyeHeight = eye.height / 256 * Double(height)
            let rx = eyeWidth * 0.85, ry = eyeHeight * 0.90
            let innerY = eyeHeight * 0.5
            let angle = eye.angle * .pi / 180
            let c = cos(angle), s = sin(angle)
            let boundX = abs(c) * rx + abs(s) * ry
            let boundY = abs(s) * rx + abs(c) * ry
            let left = max(0, Int(floor(cx - boundX))), right = min(width - 1, Int(ceil(cx + boundX)))
            let top = max(0, Int(floor(cy - boundY))), bottom = min(height - 1, Int(ceil(cy + boundY)))
            guard left <= right, top <= bottom else { continue }
            // 閉じ切ったときの線も元の瞳の色を使う。ハイライトが点として残るのを防ぐ。
            var lidColor = [Double](repeating: 0, count: 3)
            var darkest = Double.greatestFiniteMagnitude
            if openness < 0.1 {
                for y in max(0, Int(cy - eyeHeight * 0.35))...min(height - 1, Int(cy + eyeHeight * 0.35)) {
                    for x in max(0, Int(cx - eyeWidth * 0.35))...min(width - 1, Int(cx + eyeWidth * 0.35)) {
                        let i = y * stride + x * 4
                        guard original[i + 3] > 200 else { continue }
                        let color = (0..<3).map { Double(original[i + $0]) / Double(original[i + 3]) }
                        let brightness = color.reduce(0, +)
                        if brightness < darkest { darkest = brightness; lidColor = color }
                    }
                }
            }
            for y in top...bottom {
                guard !Task.isCancelled else { return nil }
                for x in left...right {
                    let dx = Double(x) - cx, dy = Double(y) - cy
                    let localX = c * dx + s * dy, localY = -s * dx + c * dy
                    let edgeX = abs(localX) / rx
                    guard edgeX < 1, abs(localY) < ry else { continue }
                    // 目の両端では変形を滑らかにゼロへ戻す。
                    let t = min(1, max(0, (edgeX - 0.65) / 0.35))
                    let fade = t * t * (3 - 2 * t)
                    let scale = max(0.04, openness + (1 - openness) * fade)
                    let compressedY = innerY * scale
                    let distance = abs(localY)
                    let sampleDistance: Double
                    if distance < compressedY {
                        sampleDistance = distance / scale
                    } else {
                        // まぶたの周りは同じ元絵の隣接画素でつなぐ。
                        sampleDistance = innerY + (distance - compressedY) / (ry - compressedY) * (ry - innerY)
                    }
                    let sampleY = localY < 0 ? -sampleDistance : sampleDistance
                    let sx = min(Double(width - 1), max(0, cx + c * localX - s * sampleY))
                    let sy = min(Double(height - 1), max(0, cy + s * localX + c * sampleY))
                    let x0 = Int(sx), y0 = Int(sy)
                    let x1 = min(width - 1, x0 + 1), y1 = min(height - 1, y0 + 1)
                    let fx = sx - Double(x0), fy = sy - Double(y0)
                    let destination = y * stride + x * 4
                    let a = original[destination + 3]
                    // 透明な輪郭をまたぐ変形はしない（顔や体の外形を固定）。
                    let sampleAlpha = (Double(original[y0 * stride + x0 * 4 + 3]) * (1 - fx) + Double(original[y0 * stride + x1 * 4 + 3]) * fx) * (1 - fy)
                        + (Double(original[y1 * stride + x0 * 4 + 3]) * (1 - fx) + Double(original[y1 * stride + x1 * 4 + 3]) * fx) * fy
                    guard a > 0, sampleAlpha >= Double(a) * 0.5 else { continue }
                    for channel in 0..<3 {
                        let p00 = Double(original[y0 * stride + x0 * 4 + channel])
                        let p10 = Double(original[y0 * stride + x1 * 4 + channel])
                        let p01 = Double(original[y1 * stride + x0 * 4 + channel])
                        let p11 = Double(original[y1 * stride + x1 * 4 + channel])
                        let value = (p00 * (1 - fx) + p10 * fx) * (1 - fy) + (p01 * (1 - fx) + p11 * fx) * fy
                        output[destination + channel] = UInt8(clamping: Int(min(Double(a), value / sampleAlpha * Double(a)).rounded()))
                    }
                    if openness < 0.1, abs(localX) < eyeWidth * 0.48 {
                        let u = localX / (eyeWidth * 0.48)
                        let curveY = eyeHeight * (0.06 - 0.12 * u * u)
                        let thickness = max(0.7, eyeHeight * 0.075)
                        let coverage = min(1, max(0, thickness + 0.5 - abs(localY - curveY)))
                        for channel in 0..<3 {
                            let value = Double(output[destination + channel]) * (1 - coverage)
                                + lidColor[channel] * Double(a) * coverage
                            output[destination + channel] = UInt8(clamping: Int(value.rounded()))
                        }
                    }
                }
            }
        }
        let data = Data(output) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: stride, space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: info),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

enum HomeOtomoBlinkCatalog {
    static let profiles: [String: HomeOtomoBlinkProfile] = [
        "ネッキー": .eyes([.init(72, 115, 24, 32), .init(125, 121, 30, 35)]),
        "ピョン吉": .eyes([.init(82, 92, 24, 32), .init(138, 101, 30, 34)]),
        "ルイーカ": .eyes([.init(86, 106, 18, 26), .init(141, 107, 20, 26)]),
        "もりこう": .eyes([.init(94, 99, 22, 22), .init(141, 98, 24, 22)]),
        "うっさん": .eyes([.init(96, 109, 12, 18), .init(130, 109, 12, 18)]),
        "キリキリン": .eyes([.init(87, 58, 5, 10), .init(118, 60, 10, 13)]),
        "カゲロウ": .eyes([.init(82, 135, 25, 18, -15)]),
        "ライム": .eyes([.init(94, 134, 31, 46), .init(165, 130, 30, 46)]),
        "ラオン": .eyes([.init(80, 95, 25, 34), .init(138, 96, 30, 34)]),
        "レッドドラゴン": .eyes([.init(69, 88, 13, 28, -10), .init(126, 90, 30, 33)]),
        "ブルードラゴン": .eyes([.init(58, 77, 8, 18), .init(100, 78, 24, 25)]),
        "レインボードラゴン": .eyes([.init(61, 76, 8, 18), .init(100, 77, 24, 25)]),
        "忍太": .still("覆面と小さな目の境界を保つ"),
        "ぴょこん": .eyes([.init(52, 110, 13, 20, -10), .init(117, 108, 30, 27, -20)]),
        "かみ蔵": .still("細かな顔の描線を保つ"),
        "キャット夫人": .eyes([.init(67, 63, 10, 6), .init(91, 63, 10, 6)]),
        "ミッチー": .eyes([.init(88, 109, 22, 16, 20), .init(140, 108, 24, 16, -15)]),
        "ライム兄": .eyes([.init(99, 100, 21, 17, 10), .init(155, 98, 23, 17, -10)]),
        "幸福のパンダ": .still("元から閉じた笑顔"),
        "英雄デル": .still("全身画の小さな目を保つ"),
        "覚醒 ライム": .eyes([.init(94, 132, 30, 46), .init(164, 126, 30, 46)]),
        "七福神 玉": .still("元から閉じた笑顔"),
        "七福神 福天丸": .still("元から閉じた笑顔"),
        "七福神 金満徳": .still("元から閉じた笑顔"),
        "メカマウス": .still("まぶたのない発光センサー"),
        "メカドック": .still("まぶたのない発光センサー"),
        "メカベアー": .still("まぶたのない発光センサー"),
        "ロボン": .still("発光するディスプレイ"),
        "ロボノコ": .still("発光するディスプレイ"),
        "ロボカー": .still("発光するディスプレイ"),
        "バースト": .still("元から笑顔のディスプレイ"),
        "古代ロボ マーク": .still("単眼の発光センサー"),
        "メカライオネル": .still("まぶたのない発光センサー"),
        "ロボ長 バーグ": .still("まぶたのない発光センサー"),
        "悪意ロボ ルーク": .still("元から閉じた笑顔"),
        "究極完全体バーグ": .still("まぶたのない発光センサー"),
        "天狗丸": .still("小さな目と眉の描線を保つ"),
        "神龍子": .still("小さな横顔の描線を保つ"),
        "雷神太郎": .still("小さな目と眉の描線を保つ"),
        "風神次郎": .still("小さな目と眉の描線を保つ"),
        "阿修羅王": .still("小さな目と眉の描線を保つ"),
        "不動明王": .still("小さな目と眉の描線を保つ"),
        "毘沙門天": .still("小さな目と眉の描線を保つ"),
        "天照大神": .still("全身画の小さな目を保つ"),
        "月読命": .still("全身画の小さな目を保つ"),
        "須佐之男命": .still("全身画の小さな目を保つ"),
        "大国主命": .still("全身画の小さな目を保つ"),
        "創世神イザナギ": .still("全身画の小さな目を保つ"),
        "蒼龍の子 ソウ": .eyes([.init(82, 92, 14, 23), .init(128, 94, 28, 28)]),
        "白虎の子 ライ": .eyes([.init(89, 81, 18, 27), .init(128, 93, 28, 28)]),
        "朱雀の雛 スザク丸": .eyes([.init(94, 94, 19, 28), .init(138, 94, 26, 30)]),
        "玄武の童 ゲンブ": .eyes([.init(67, 94, 25, 36), .init(127, 95, 35, 38), .init(175, 114, 11, 10)]),
        "麒麟": .eyes([.init(87, 92, 16, 25), .init(129, 96, 23, 25)]),
        "鳳凰": .eyes([.init(109, 73, 7, 15), .init(129, 73, 17, 16)]),
        "応龍": .eyes([.init(98, 65, 7, 11), .init(122, 65, 14, 13)]),
        "朱雀": .eyes([.init(109, 72, 7, 15), .init(129, 73, 17, 16)]),
        "玄武": .eyes([.init(92, 121, 20, 14)]),
        "青龍": .eyes([.init(99, 72, 7, 10), .init(122, 72, 14, 13)]),
        "白虎": .eyes([.init(79, 92, 13, 18), .init(110, 92, 23, 20)]),
        "黄龍": .eyes([.init(99, 72, 5, 9), .init(118, 73, 14, 10)]),
        "灯クラゲ ルミ": .eyes([.init(84, 101, 24, 31), .init(143, 116, 30, 34, 20)]),
        "メンダコ メロ": .eyes([.init(119, 132, 32, 17, 10), .init(187, 151, 24, 17, 20)]),
        "チョウチン魚 ピカリ": .still("目が体の輪郭まで連続している深海魚"),
        "ヨロイエビ ガンゾ": .eyes([.init(79, 100, 6, 15), .init(122, 122, 25, 30)]),
        "宝石ガニ クリスタ": .eyes([.init(130, 130, 13, 17), .init(168, 123, 13, 18, 20)]),
        "影鮫 シャドウ": .eyes([.init(173, 158, 17, 13, 35)]),
        "古代海亀 グランシェル": .eyes([.init(47, 59, 14, 12)]),
        "幽灯鯨 ファントム": .eyes([.init(73, 58, 12, 9, 25)]),
        "大王烏賊 クラーケン": .eyes([.init(116, 121, 12, 26, 15), .init(155, 136, 19, 21, 35)]),
        "深淵海蛇 アビス": .still("小さな横顔の描線を保つ"),
        "海皇鎧魚 ダンクル": .still("装甲の間の小さな目を保つ"),
        "深海王 リヴァイアス": .still("小さな横顔の描線を保つ"),
        "赤鬼ライム": .eyes([.init(98, 117, 25, 39), .init(158, 116, 25, 38)]),
        "まめまる": .still("元から閉じた笑顔"),
        "福鈴こま犬": .eyes([.init(101, 96, 19, 22), .init(147, 86, 22, 25)]),
        "恵方巻きパンダ": .still("元から閉じた笑顔"),
        "節福うさぎ・こはる": .still("元から閉じた笑顔"),
        "豆まきメカマウス": .still("まぶたのない発光センサー"),
        "影鬼クロベ": .eyes([.init(86, 103, 21, 25), .init(132, 115, 23, 25)]),
        "雷鬼・雷神太郎": .still("小さな目と眉の描線を保つ"),
        "白狐の福使い": .eyes([.init(111, 85, 14, 23, -10), .init(147, 96, 23, 18, 15)]),
        "鬼面クラゲ・ルミ": .eyes([.init(86, 105, 24, 31), .init(145, 122, 30, 35, 20)]),
        "鬼門の青龍": .eyes([.init(104, 72, 8, 12), .init(127, 71, 15, 15)]),
        "金棒鬼ガルマ": .eyes([.init(105, 82, 14, 19), .init(138, 70, 17, 19, -10)]),
        "鬼王・焔牙": .still("兜と小さな目の描線を保つ"),
        "新入生ライム": .eyes([.init(102, 116, 23, 32), .init(151, 115, 23, 32)]),
        "桜の精さくらん": .eyes([.init(124, 105, 25, 27, 15), .init(165, 120, 27, 29, 20)]),
        "花びらモモン": .eyes([.init(78, 91, 23, 29), .init(119, 106, 28, 29)]),
        "花守りのキャット夫人": .eyes([.init(88, 59, 12, 6), .init(119, 58, 12, 6)]),
        "春風こもり": .eyes([.init(78, 102, 17, 20), .init(111, 108, 19, 20)]),
        "新入生メカマウス": .still("まぶたのない発光センサー"),
        "花時計ティック": .eyes([.init(124, 105, 23, 26, 15), .init(159, 121, 21, 26, 15)]),
        "桜風神次郎": .still("小さな目と眉の描線を保つ"),
        "桜灯のユラ": .eyes([.init(81, 96, 17, 25, 10), .init(124, 106, 21, 28)]),
        "花灯りメンダコ・メロ": .eyes([.init(119, 133, 31, 17, 10), .init(187, 151, 24, 18, 20)]),
        "桜舞う鳳凰": .eyes([.init(108, 73, 7, 15), .init(129, 75, 17, 16)]),
        "花守獣フロラ": .still("花と小さな横顔の描線を保つ"),
        "千年桜の主・桜姫": .still("全身画の小さな目を保つ"),
        "金魚ライム": .eyes([.init(94, 134, 31, 46), .init(165, 130, 30, 46)]),
        "提灯ほたる": .eyes([.init(119, 97, 20, 26, -5), .init(167, 105, 18, 25, 5)]),
        "屋台ねずみチュロ": .eyes([.init(101, 92, 14, 20)]),
        "屋台パンダ": .still("元から閉じた笑顔"),
        "盆踊りコハク": .still("元から閉じた笑顔"),
        "提灯メカドック": .still("まぶたのない発光センサー"),
        "水風船ぷくり": .eyes([.init(103, 126, 16, 25), .init(150, 124, 18, 25)]),
        "祭りの雷神太郎": .still("小さな目と眉の描線を保つ"),
        "星祭りの織姫": .still("全身画の小さな目を保つ"),
        "金魚すくいメロ": .eyes([.init(96, 121, 30, 15, 10), .init(154, 137, 22, 16, 20)]),
        "夜空の朱雀": .eyes([.init(108, 74, 7, 15), .init(126, 78, 17, 15)]),
        "夜空獣ホシガルマ": .still("小さな横顔と発光模様を保つ"),
        "花火龍・天華": .still("小さな横顔の描線を保つ"),
        "かぼちゃライム": .eyes([.init(93, 138, 30, 45), .init(166, 136, 30, 44)]),
        "おばけピョン吉": .eyes([.init(82, 94, 24, 33), .init(137, 103, 30, 35)]),
        "キャンディールイーカ": .eyes([.init(78, 98, 22, 30), .init(146, 106, 28, 32)]),
        "黒猫うっさん": .eyes([.init(94, 105, 11, 16), .init(128, 105, 12, 17)]),
        "魔女ネッキー": .eyes([.init(78, 114, 25, 33), .init(130, 122, 30, 34)]),
        "ミイラもりこう": .eyes([.init(92, 97, 25, 27, -10), .init(148, 97, 26, 27)]),
        "コウモリキリキリン": .eyes([.init(91, 55, 5, 10), .init(117, 55, 11, 14)]),
        "仮面ミッチー": .eyes([.init(92, 110, 24, 14, 15), .init(142, 110, 26, 15, -15)]),
        "狼男ライム兄": .eyes([.init(106, 105, 22, 18, 10), .init(162, 104, 22, 18, -10)]),
        "呪術師キャット夫人": .eyes([.init(67, 72, 10, 6), .init(92, 72, 10, 6)]),
        "吸血鬼ラオン": .eyes([.init(81, 95, 25, 34), .init(138, 97, 30, 34)]),
        "悪夢の騎士デル": .still("全身画の小さな目を保つ"),
        "月影レインボードラゴン": .eyes([.init(61, 78, 8, 18), .init(101, 78, 24, 25)]),
        "スノーライム": .eyes([.init(96, 109, 26, 40), .init(160, 111, 26, 40)]),
        "雪だるまノエル": .still("石でできた目"),
        "星鈴ミニベル": .eyes([.init(95, 131, 19, 25), .init(148, 135, 19, 25)]),
        "雪遊びパンダ": .still("元から閉じた笑顔"),
        "お菓子職人クッキ": .eyes([.init(102, 121, 17, 22), .init(147, 113, 17, 22)]),
        "配送メカマウス": .still("まぶたのない発光センサー"),
        "雪原キツネ・フロスト": .eyes([.init(96, 109, 20, 22), .init(144, 96, 17, 23, 15)]),
        "聖夜の神龍子": .still("小さな横顔の描線を保つ"),
        "贈り物の妖精リボン": .eyes([.init(120, 122, 18, 18, 15), .init(144, 133, 15, 18, 15)]),
        "星灯クラゲ・ルミ": .eyes([.init(84, 101, 24, 31), .init(143, 116, 30, 34, 20)]),
        "聖夜の鳳凰": .eyes([.init(109, 72, 7, 15), .init(129, 74, 17, 16)]),
        "聖夜守護獣グラン": .still("角の飾りと小さな目の描線を保つ"),
        "極光龍オーロリア": .still("全身画の小さな目を保つ"),
        "星詠みポラリ": .eyes([.init(109, 85, 12, 17), .init(136, 94, 19, 18)]),
        "朝焼けのクオン": .eyes([.init(132, 108, 23, 18, 10)]),
        "天輪のシエル": .eyes([.init(143, 90, 17, 20), .init(165, 98, 13, 18)]),
        "流星灯ナギ": .eyes([.init(66, 106, 18, 15, -10)]),
        "白銀のテトラ": .eyes([.init(43, 106, 11, 17), .init(68, 112, 20, 15)]),
        "虹環のミル": .eyes([.init(119.5, 79.7, 11, 12.5, -20), .init(142.3, 71.8, 10.4, 12, -20)]),
        "静寂のカナタ": .eyes([.init(111, 85, 12, 10, -5), .init(138, 85, 12, 10, 5)]),
        "黄昏のオルフェ": .eyes([.init(128.5, 75, 10.5, 11, -20), .init(150, 67.5, 8.5, 10, -20)]),
        "天秤のアストラ": .eyes([.init(101, 86, 15, 17), .init(131, 95, 22, 20)]),
        "万華鏡ヴェラ": .still("全身画の小さな目を保つ"),
        "彗星のリュミナ": .eyes([.init(102, 74, 12, 9, 25)]),
        "虚空のソラ": .eyes([.init(94, 102, 16, 13, 20), .init(116, 97, 17, 17, -10)]),
        "星海王アウレリオ": .eyes([.init(70, 80, 15, 9, 20)]),
        "時護神クロノア": .eyes([.init(63, 89, 11, 18), .init(95, 96, 23, 18)]),
        "創世の極煌竜エーテル": .still("全身画の小さな目を保つ"),
        "ふっくん": .eyes([.init(83.8, 67.1, 12, 20), .init(127, 68.3, 16, 20.5)]),
    ]
}

#if canImport(UIKit)
import UIKit

/// 元絵の解像度を保った3フレームを使い回す。毎秒のTimeline更新では画像を作らない。
final class HomeOtomoBlinkFrames: Sendable {
    let imageName: String
    let images: [UIImage]

    private static let cache: NSCache<NSString, HomeOtomoBlinkFrames> = {
        let cache = NSCache<NSString, HomeOtomoBlinkFrames>()
        cache.countLimit = 3
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    private init(imageName: String, images: [UIImage]) {
        self.imageName = imageName
        self.images = images
    }

    static func load(imageName: String) -> HomeOtomoBlinkFrames? {
        if let cached = cache.object(forKey: imageName as NSString) { return cached }
        guard let eyes = HomeOtomoBlinkCatalog.profiles[imageName]?.eyes, !eyes.isEmpty,
              let original = UIImage(named: imageName), let source = original.cgImage,
              let half = HomeOtomoBlinkRenderer.render(source, eyes: eyes, openness: 0.5),
              let closed = HomeOtomoBlinkRenderer.render(source, eyes: eyes, openness: 0.04) else { return nil }
        let frames = HomeOtomoBlinkFrames(imageName: imageName, images: [
            original,
            UIImage(cgImage: half, scale: original.scale, orientation: original.imageOrientation),
            UIImage(cgImage: closed, scale: original.scale, orientation: original.imageOrientation)
        ])
        cache.setObject(frames, forKey: imageName as NSString, cost: source.width * source.height * 4 * 3)
        return frames
    }
}
#endif
