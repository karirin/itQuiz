import Foundation

enum HomeBackgroundTimeOfDay: String, CaseIterable, Identifiable {
    case morning, day, evening, night

    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: return "朝"
        case .day: return "昼"
        case .evening: return "夕方"
        case .night: return "夜"
        }
    }

    var imageSuffix: String {
        switch self {
        case .morning: return "Morning"
        case .day: return ""
        case .evening: return "Evening"
        case .night: return "Night"
        }
    }

    static func at(hour: Double) -> Self {
        switch hour {
        case 5..<9: return .morning
        case 9..<16: return .day
        case 16..<19: return .evening
        default: return .night
        }
    }
}

enum HomeBackgroundTheme: String, CaseIterable, Identifiable {
    case standard, spring, summer, autumn, winter
    case newYear, summerFestival, halloween, christmas

    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return "標準の草原"
        case .spring: return "春・桜"
        case .summer: return "夏・新緑"
        case .autumn: return "秋・紅葉"
        case .winter: return "冬・雪景色"
        case .newYear: return "お正月"
        case .summerFestival: return "夏祭り"
        case .halloween: return "ハロウィン"
        case .christmas: return "クリスマス"
        }
    }

    /// 標準と夏は元の草原をそのまま使う。
    var imageName: String? {
        switch self {
        case .standard, .summer: return nil
        case .spring: return "HomeBackgroundMeadowSpring"
        case .autumn: return "HomeBackgroundMeadowAutumn"
        case .winter: return "HomeBackgroundMeadowWinter"
        case .newYear: return "HomeBackgroundMeadowNewYear"
        case .summerFestival: return "HomeBackgroundMeadowSummerFestival"
        case .halloween: return "HomeBackgroundMeadowHalloween"
        case .christmas: return "HomeBackgroundMeadowChristmas"
        }
    }

    /// すべての時間帯で同じ構図を使い、標準と夏は草原を共用する。
    func imageName(for timeOfDay: HomeBackgroundTimeOfDay,
                   defaultImageName: String = "HomeH1BackgroundMeadow") -> String {
        (imageName ?? defaultImageName) + timeOfDay.imageSuffix
    }

    static func at(month: Int, day: Int) -> Self {
        // 季節よりイベントを優先。夏祭り・ハロウィン・クリスマスは限定ガチャと同じ期間。
        switch (month, day) {
        case (1, 1...7): return .newYear
        case (8, 3...23): return .summerFestival
        case (10, 11...31): return .halloween
        case (12, 8...28): return .christmas
        default: break
        }
        switch month {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }
}

struct HomeBackgroundBlend: Equatable {
    let from: HomeBackgroundTimeOfDay
    let to: HomeBackgroundTimeOfDay
    let progress: Double

    /// 星も夜景の混合率に合わせ、夕方・朝への切り替え時に急に現れないようにする。
    var nightOpacity: Double {
        (from == .night ? 1 - progress : 0) + (to == .night ? progress : 0)
    }

    /// 各時間帯が始まる直前の30分で、次の絵へ滑らかに切り替える。
    /// 日付が変わる瞬間は同じ夜景を保つ。
    static func at(hour: Double) -> Self {
        let keyframes: [(Double, HomeBackgroundTimeOfDay)] = [
            (0, .night), (4.5, .night), (5, .morning),
            (8.5, .morning), (9, .day),
            (15.5, .day), (16, .evening),
            (18.5, .evening), (19, .night), (24, .night)
        ]
        let hour = hour.isFinite ? min(max(hour, 0), 24) : 12
        for index in 1..<keyframes.count {
            let (endHour, end) = keyframes[index]
            guard hour <= endHour else { continue }
            let (startHour, start) = keyframes[index - 1]
            if start == end || hour == endHour {
                return .init(from: end, to: end, progress: 0)
            }
            let fraction = (hour - startHour) / (endHour - startHour)
            // 両端の傾きを0にして、切り替え始めと終わりの変化を穏やかにする。
            let progress = fraction * fraction * (3 - 2 * fraction)
            return .init(from: start, to: end, progress: progress)
        }
        return .init(from: .night, to: .night, progress: 0)
    }
}

struct HomeBackgroundAppearance {
    let theme: HomeBackgroundTheme
    let timeOfDay: HomeBackgroundTimeOfDay
    let blend: HomeBackgroundBlend

    static func resolve(date: Date, calendar: Calendar = .current) -> Self {
        // 季節は西暦の月日で決め、時間帯・日付は端末のタイムゾーンに合わせる。
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        let components = local.dateComponents([.month, .day, .hour, .minute, .second], from: date)
        let hour = Double(components.hour ?? 12)
            + Double(components.minute ?? 0) / 60
            + Double(components.second ?? 0) / 3600
        return .init(
            theme: .at(month: components.month ?? 6, day: components.day ?? 1),
            timeOfDay: .at(hour: hour),
            blend: .at(hour: hour)
        )
    }
}
