import Foundation

@main
struct AppUpdateTests {
    static func main() {
        func date(_ value: String) -> Date {
            ISO8601DateFormatter().date(from: value)!
        }
        let empty = Data()
        let release = AppUpdate.latest
        let releaseRead = AppUpdateReadState.markingRead(release.id, in: empty)
        let start = date("2026-10-11T00:00:00+09:00")
        let end = date("2026-11-01T00:00:00+09:00")
        func next(_ date: Date, read: Data = Data(), presented: Data = Data(), legacy: String = "") -> AppUpdate? {
            AppUpdateReadState.nextAutomaticUpdate(at: date, readIDs: read,
                                                  presentedIDs: presented, legacyPresentedID: legacy)
        }

        assert(AppUpdate.eventUpdates(at: start.addingTimeInterval(-1)).map(\.id)
            != AppUpdate.eventUpdates(at: start).map(\.id))
        let halloween = AppUpdate.eventUpdates(at: start).first!
        assert(halloween.title.contains(LimitedGachaEvent.halloween.title))
        assert(halloween.categoryLabel == "期間限定イベント")
        assert(halloween.features.contains { $0.message == LimitedGachaEvent.halloween.periodText(at: start) })
        assert(halloween.features.contains { $0.message.contains("1000コイン") })
        assert(AppUpdate.eventUpdates(at: end.addingTimeInterval(-1)).first?.id == halloween.id)
        assert(AppUpdate.eventUpdates(at: end).isEmpty)
        assert(next(start, read: releaseRead)?.id == halloween.id)

        // 表示直後の終了・再起動でも、詳細画面の既読処理に依存せず一度だけ表示する。
        let suite = "appUpdateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(AppUpdateReadState.markingRead(halloween.id, in: empty),
                     forKey: AppUpdateReadState.automaticPresentationIDsKey)
        let relaunched = UserDefaults(suiteName: suite)!
        let presented = relaunched.data(forKey: AppUpdateReadState.automaticPresentationIDsKey)!
        assert(next(start, read: releaseRead, presented: presented) == nil)
        assert(next(end.addingTimeInterval(-1), read: releaseRead, presented: presented) == nil)
        assert(next(start, read: AppUpdateReadState.markingRead(halloween.id, in: releaseRead)) == nil)

        // 翌年の季節イベントと、翌月の極煌祭はそれぞれ新しい開催として案内する。
        let nextYear = date("2027-10-11T00:00:00+09:00")
        let nextHalloween = next(nextYear, read: releaseRead, presented: presented)!
        assert(nextHalloween.id != halloween.id)
        let festivalStart = date("2026-11-17T00:00:00+09:00")
        assert(next(festivalStart.addingTimeInterval(-1), read: releaseRead) == nil)
        let festival = next(festivalStart, read: releaseRead)!
        assert(festival.title.contains(LimitedGachaEvent.divineFestival.title))
        assert(festival.features.contains { $0.message == "11月17日〜11月30日 23:59（日本時間）" })
        assert(festival.features.contains { $0.message.contains("2000コイン") })
        let oldFestivalStart = date("2026-11-24T00:00:00+09:00")
        let oldFestivalID = "limited-gacha-divineFestival-\(Int64(oldFestivalStart.timeIntervalSince1970))"
        assert(festival.id == oldFestivalID)
        let festivalPresented = AppUpdateReadState.markingRead(festival.id, in: presented)
        assert(next(date("2026-11-30T23:59:59+09:00"), read: releaseRead, presented: festivalPresented) == nil)
        assert(next(date("2026-12-01T00:00:00+09:00"), read: releaseRead, presented: festivalPresented)?.id != festival.id)

        // イベント告知を閉じた後も未読の通常アップデートを案内し、旧版の表示済み状態も引き継ぐ。
        assert(next(start, presented: presented)?.id == release.id)
        assert(next(start, presented: presented, legacy: release.id) == nil)
        assert(next(end)?.id == release.id)
        assert(next(end, legacy: release.id) == nil)
        assert(next(end, presented: AppUpdateReadState.markingRead(release.id, in: presented)) == nil)
        assert(AppUpdate.history(at: start).map(\.id) == [halloween.id] + AppUpdate.history.map(\.id))
        assert(AppUpdate.history(at: end).map(\.id) == AppUpdate.history.map(\.id))
        assert(release.categoryLabel == "バージョン \(release.version!)")

        print("AppUpdateTests passed")
    }
}
