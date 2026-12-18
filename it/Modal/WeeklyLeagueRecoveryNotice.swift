import FirebaseDatabase
import SwiftUI

extension WeeklyLeagueRecoveryNotice {
    @MainActor
    static func load(for userID: String) async throws -> Self? {
        try await load(for: userID, defaults: .standard) { uid in
            let snapshot = try await Database.database().reference()
                .child("users").child(uid).child("weeklyLeagueW46RecoveryCoins").getData()
            return snapshot.value as? Int
        }
    }

    @MainActor
    func reservePresentation() async throws -> Bool {
        try await reservePresentation(defaults: .standard) { uid, installation in
            // Wait for the server to accept the reservation before presenting the sheet.
            try await Database.database().reference()
                .child("weeklyLeagueW46NoticePresentations").child(uid).setValue(installation)
        }
    }
}

struct WeeklyLeagueRecoveryNoticeSheet: View {
    let notice: WeeklyLeagueRecoveryNotice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "trophy.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text("週間リーグの報酬をお届けしました")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("+\(notice.coins.formatted()) コイン")
                        .font(.title.bold().monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel("\(notice.coins.formatted())コインを付与しました")
                    Text("2026年11月16日締めの週間リーグ報酬を、コイン残高に反映しました。お待たせしました。")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("お知らせ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .onAppear { notice.markRead() }
        .accessibilityIdentifier("weeklyLeagueRecoveryNotice")
    }
}

#if DEBUG
struct WeeklyLeagueRecoveryNoticeSheet_Previews: PreviewProvider {
    static var previews: some View {
        WeeklyLeagueRecoveryNoticeSheet(notice: .init(userID: "preview", coins: 300))
    }
}
#endif
