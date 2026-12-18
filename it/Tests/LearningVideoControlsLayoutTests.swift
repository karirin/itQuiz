import Foundation
import AVFoundation

@main enum LearningVideoControlsLayoutTests {
    static func main() {
        // Logical sizes cover compact phones, cutouts in both landscape directions,
        // and iPads with horizontal or vertical letterboxing.
        let screens: [(String, CGSize, CGFloat, CGFloat, CGFloat)] = [
            ("SE", CGSize(width: 568, height: 320), 0, 0, 0),
            ("SE 2/3", CGSize(width: 667, height: 375), 0, 0, 0),
            ("Plus", CGSize(width: 736, height: 414), 0, 0, 0),
            ("mini", CGSize(width: 812, height: 375), 50, 50, 21),
            ("12/13/14", CGSize(width: 844, height: 390), 47, 47, 21),
            ("Pro", CGSize(width: 852, height: 393), 59, 59, 21),
            ("Pro Max", CGSize(width: 932, height: 430), 59, 59, 21),
            ("16 Pro Max", CGSize(width: 956, height: 440), 62, 62, 21),
            ("asymmetric left cutout", CGSize(width: 844, height: 390), 47, 0, 21),
            ("asymmetric right cutout", CGSize(width: 844, height: 390), 0, 47, 21),
            ("iPad mini", CGSize(width: 1133, height: 744), 0, 0, 20),
            ("iPad", CGSize(width: 1080, height: 810), 0, 0, 20),
            ("iPad Pro", CGSize(width: 1366, height: 1024), 0, 0, 20)
        ]
        let aspects = [CGSize(width: 1920, height: 1080), CGSize(width: 1440, height: 1080)]
        var checks = 0
        for (name, size, left, right, bottom) in screens {
            for aspect in aspects {
                let video = AVMakeRect(aspectRatio: aspect, insideRect: CGRect(origin: .zero, size: size))
                let bounds = LearningVideoControlsLayout.bounds(in: size, presentationSize: aspect,
                                                               safeLeft: left, safeRight: right, safeBottom: bottom)
                precondition(bounds.minX >= video.minX - 0.01, name)
                precondition(bounds.maxX <= video.maxX + 0.01, name)
                precondition(bounds.minX >= left, name)
                precondition(bounds.maxX <= size.width - right, name)
                precondition(bounds.maxY <= min(video.maxY, size.height - bottom) + 0.01, name)
                // The view adds 24pt horizontal and 12pt bottom padding inside these bounds.
                precondition(bounds.width - 48 >= 284, "Transport buttons must fit: \(name)")
                precondition(bounds.height - 12 >= 160, "Stacked controls must fit: \(name)")
                checks += 1
            }
            for invalid in [CGSize.zero, CGSize(width: CGFloat.nan, height: 1080), CGSize(width: 1920, height: 0)] {
                let bounds = LearningVideoControlsLayout.bounds(in: size, presentationSize: invalid,
                                                               safeLeft: left, safeRight: right, safeBottom: bottom)
                precondition(bounds.origin.x.isFinite && bounds.width.isFinite && bounds.height > 0)
                checks += 1
            }
        }
        let phone = LearningVideoControlsLayout.bounds(in: CGSize(width: 844, height: 390),
            presentationSize: CGSize(width: 1920, height: 1080), safeLeft: 47, safeRight: 47, safeBottom: 21)
        precondition(abs(phone.minX - (844 - 390 * 16 / 9) / 2) < 0.01)
        precondition(phone.minX + 24 > 99, "Timeline must start inside the picture, beyond the black bar")
        print("PASS: \(checks) layout cases across \(screens.count) phone/tablet sizes, aspect ratios, safe areas and loading states")
    }
}
