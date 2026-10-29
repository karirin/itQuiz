import Foundation

@main
enum HomeBackgroundAppearanceTests {
    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message)
            checks += 1
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, year: Int = 2026) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
        }

        let themeCases: [(Int, Int, HomeBackgroundTheme)] = [
            (1, 1, .newYear), (1, 7, .newYear), (1, 8, .winter), (2, 28, .winter),
            (3, 1, .spring), (5, 31, .spring), (6, 1, .summer),
            (8, 2, .summer), (8, 3, .summerFestival), (8, 23, .summerFestival), (8, 24, .summer),
            (9, 1, .autumn), (10, 10, .autumn), (10, 11, .halloween), (10, 31, .halloween),
            (11, 1, .autumn), (11, 30, .autumn), (12, 1, .winter), (12, 7, .winter),
            (12, 8, .christmas), (12, 28, .christmas), (12, 29, .winter), (12, 31, .winter)
        ]
        for year in [2026, 2027, 2028] {
            for (month, day, expected) in themeCases {
                check(HomeBackgroundAppearance.resolve(date: date(month, day, year: year), calendar: calendar).theme == expected,
                      "季節・イベントの開始終了と毎年の繰り返し: \(year)/\(month)/\(day)")
            }
        }
        check(HomeBackgroundAppearance.resolve(date: date(2, 29, year: 2028), calendar: calendar).theme == .winter,
              "うるう日も冬")
        check(HomeBackgroundAppearance.resolve(date: date(10, 10, 23, 59), calendar: calendar).theme == .autumn,
              "ハロウィンは開始日の0時から")
        check(HomeBackgroundAppearance.resolve(date: date(10, 31, 23, 59), calendar: calendar).theme == .halloween,
              "ハロウィンは最終日の23:59も表示")

        let times: [(Int, Int, HomeBackgroundTimeOfDay)] = [
            (0, 0, .night), (4, 59, .night), (5, 0, .morning), (8, 59, .morning),
            (9, 0, .day), (15, 59, .day), (16, 0, .evening), (18, 59, .evening),
            (19, 0, .night), (23, 59, .night)
        ]
        for (hour, minute, expected) in times {
            check(HomeBackgroundAppearance.resolve(date: date(6, 15, hour, minute), calendar: calendar).timeOfDay == expected,
                  "時間帯の境界: \(hour):\(minute)")
        }

        var losAngeles = calendar
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let sameInstant = date(10, 11, 0)
        let tokyo = HomeBackgroundAppearance.resolve(date: sameInstant, calendar: calendar)
        let overseas = HomeBackgroundAppearance.resolve(date: sameInstant, calendar: losAngeles)
        check(tokyo.theme == .halloween && tokyo.timeOfDay == .night, "東京では10月11日深夜")
        check(overseas.theme == .autumn && overseas.timeOfDay == .morning, "端末の現地日付・時刻に合わせる")
        let newYear = date(1, 1, 0, year: 2027)
        check(HomeBackgroundAppearance.resolve(date: newYear, calendar: calendar).theme == .newYear, "日本では新年")
        check(HomeBackgroundAppearance.resolve(date: newYear, calendar: losAngeles).theme == .winter, "現地で前年ならお正月を出さない")
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = calendar.timeZone
        check(HomeBackgroundAppearance.resolve(date: sameInstant, calendar: japanese).theme == .halloween,
              "端末の暦が和暦でも季節は西暦の月日で選ぶ")

        let pureTimes: [(Double, HomeBackgroundTimeOfDay)] = [
            (0, .night), (3, .night), (4.5, .night), (5, .morning), (6, .morning),
            (8.5, .morning), (9, .day), (12, .day), (15.5, .day),
            (16, .evening), (17.5, .evening), (18.5, .evening), (19, .night), (24, .night)
        ]
        for (hour, expected) in pureTimes {
            let blend = HomeBackgroundBlend.at(hour: hour)
            check(blend.from == expected && blend.to == expected && blend.progress == 0,
                  "通常の時間帯は専用の画像をそのまま表示: \(hour)")
        }
        let transitions: [(Double, HomeBackgroundTimeOfDay, HomeBackgroundTimeOfDay)] = [
            (4.75, .night, .morning), (8.75, .morning, .day),
            (15.75, .day, .evening), (18.75, .evening, .night)
        ]
        for (hour, from, to) in transitions {
            let blend = HomeBackgroundBlend.at(hour: hour)
            check(blend.from == from && blend.to == to && blend.progress == 0.5,
                  "切り替えの中間は前後の画像が半分ずつ: \(hour)")
        }
        for (hour, expected) in [(3.0, 1.0), (4.75, 0.5), (5.0, 0.0), (12.0, 0.0),
                                 (18.5, 0.0), (18.75, 0.5), (19.0, 1.0), (24.0, 1.0)] {
            check(HomeBackgroundBlend.at(hour: hour).nightOpacity == expected,
                  "星の明るさは夜景の切り替えに追従する: \(hour)")
        }
        func weight(_ time: HomeBackgroundTimeOfDay, in blend: HomeBackgroundBlend) -> Double {
            (blend.from == time ? 1 - blend.progress : 0) + (blend.to == time ? blend.progress : 0)
        }
        check(HomeBackgroundBlend.at(hour: 0) == HomeBackgroundBlend.at(hour: 24), "日付変更時に絵が切り替わらない")
        var previous = HomeBackgroundBlend.at(hour: 0)
        for minute in 1...1440 {
            let blend = HomeBackgroundBlend.at(hour: Double(minute) / 60)
            check(blend.progress.isFinite && (0...1).contains(blend.progress), "画像の混合率は有効な範囲")
            var total = 0.0
            for time in HomeBackgroundTimeOfDay.allCases {
                let current = weight(time, in: blend)
                check((0...1).contains(current), "時間帯ごとの画像の寄与は0〜1")
                check(abs(current - weight(time, in: previous)) < 0.051, "毎分の切り替えと境界が連続する")
                total += current
            }
            check(abs(total - 1) < 0.000001, "前後の画像を混ぜても背景を不透明に保つ")
            previous = blend
        }
        for boundary in [5.0, 9.0, 16.0, 19.0] {
            let before = HomeBackgroundBlend.at(hour: boundary - 1 / 3600)
            let after = HomeBackgroundBlend.at(hour: boundary)
            for time in HomeBackgroundTimeOfDay.allCases {
                check(abs(weight(time, in: before) - weight(time, in: after)) < 0.000001,
                      "切り替え完了時の1秒前後で絵が跳ねない")
            }
        }
        check(HomeBackgroundBlend.at(hour: -1) == HomeBackgroundBlend.at(hour: 0), "負の時刻は0時に制限")
        check(HomeBackgroundBlend.at(hour: 25) == HomeBackgroundBlend.at(hour: 24), "24時より後は24時に制限")
        check(HomeBackgroundBlend.at(hour: .nan) == HomeBackgroundBlend.at(hour: 12), "無効な時刻は昼に戻す")

        check(HomeBackgroundTheme.standard.imageName == nil && HomeBackgroundTheme.summer.imageName == nil,
              "標準と夏は元の背景を使う")
        var imageNames = Set<String>()
        for theme in HomeBackgroundTheme.allCases {
            for time in HomeBackgroundTimeOfDay.allCases {
                let name = theme.imageName(for: time)
                imageNames.insert(name)
                check(name == (theme.imageName ?? "HomeH1BackgroundMeadow") + time.imageSuffix,
                      "季節と時間帯を組み合わせた画像を選ぶ")
                if theme == .summer {
                    check(name == HomeBackgroundTheme.standard.imageName(for: time), "標準と夏は全時間帯で共通の草原")
                }
            }
        }
        check(imageNames.count == 32, "8種類の風景×4つの時間帯の画像を使う")
        check(HomeBackgroundTheme.standard.imageName(for: .morning, defaultImageName: "CustomMeadow") == "CustomMeadowMorning",
              "標準のカスタム背景にも時間帯の接尾辞を付ける")
        let screenshot = HomeBackgroundAppearance.resolve(date: date(10, 29, 3, 4), calendar: calendar)
        check(screenshot.theme.imageName(for: screenshot.blend.from) == "HomeBackgroundMeadowHalloweenNight",
              "スクリーンショットの日時にはハロウィン夜景を選択")
        print("Home background appearance: \(checks) checks passed")
    }
}
