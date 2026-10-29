import SwiftUI
import FirebaseAuth

struct LocalCloudBackupView: View {
    @ObservedObject private var backup = LocalCloudBackupCoordinator.shared
    @ObservedObject private var glossary = GlossaryBookmarkStore.shared
    @State private var confirmation: Action?
    @State private var errorMessage: String?

    private enum Action: Identifiable {
        case restore(LocalBackupEnvelope), replace(LocalBackupEnvelope), assignGlossary(String)
        var id: String {
            switch self { case .restore(let value): return "restore-" + value.revision
            case .replace(let value): return "replace-" + value.revision
            case .assignGlossary(let uid): return "assign-glossary-" + uid }
        }
    }

    var body: some View {
        List {
            if !LocalCloudBackupCoordinator.isEnabled {
                Section {
                    Text("クラウド保存は準備中です。現在の記録はこれまでどおり保存されています。")
                }
            }
            Section {
                Text("冒険と端末内の復習記録は、端末に保存しながらクラウドにも自動保存します。別端末では、同じApple IDで連携したアカウントにログインしてから、保存内容を確認して復元してください。")
                Text("コイン・レベル・所持品・報酬はサーバーの最新情報を使います。コース進捗と問題ブックマークは、従来の同期を続けます。")
                    .font(.footnote).foregroundStyle(.secondary)
                if Auth.auth().currentUser?.isAnonymous != false {
                    NavigationLink("機種変更の前にApple IDと連携", destination: AccountLinkView())
                }
            }
            if backup.restorePending {
                Section {
                    Text("復元を予約しました。アプリを終了して開き直すと反映します。復元が終わるまで学習や冒険を進めず、アプリを開き直してください。")
                    Button("復元の予約を取り消す", role: .cancel) {
                        do { try backup.cancelPendingRestore() } catch { errorMessage = error.localizedDescription }
                    }
                }
            }
            if glossary.hasUnassignedLegacyBookmarks {
                Section("以前の用語ブックマーク") {
                    Text("以前の記録にはアカウントの情報がないため、この端末に残しています。自分の記録であることを確認してから、クラウド保存の対象に追加できます。")
                    Button("現在のアカウントに追加…") {
                        if let uid = backup.userID { confirmation = .assignGlossary(uid) }
                    }
                        .disabled(backup.isBusy || backup.restorePending)
                }
            }
            ForEach(LocalBackupSection.allCases) { section in
                sectionRow(section)
            }
            Section {
                Button("クラウドの保存内容を確認") { Task { await backup.refresh() } }
                    .disabled(backup.isBusy || backup.restorePending)
                Button("この端末の変更を保存") { backup.saveChanges() }
                    .disabled(backup.isBusy || backup.restorePending)
                if backup.isBusy { ProgressView("確認・保存中") }
            } footer: {
                Text("両端末で記録が変わった場合は自動上書きを止めます。端末の音・通知・既読設定、ダンジョンの一時効果・途中戦闘、未送信の実績・報酬はこの復元の対象外です。通信が切れている間は端末内だけに保存されます。")
            }
        }
        .navigationTitle("クラウド保存・復元")
        .navigationBarTitleDisplayMode(.inline)
        .task { await backup.refresh() }
        .sheet(item: $confirmation) { action in
            confirmationView(action)
        }
        .alert("操作を完了できませんでした", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button("閉じる", role: .cancel) {} } message: { Text(errorMessage ?? "") }
    }

    private func sectionRow(_ section: LocalBackupSection) -> some View {
        Section(section.title) {
            Text(backup.messages[section] ?? "保存内容を確認してください")
                .font(.footnote).foregroundStyle(.secondary)
            if let saved = backup.cloud[section] {
                Text(LocalCloudBackupContent.summary(saved))
                Text("保存日時：\(Date(timeIntervalSince1970: saved.savedAt).formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote)
                Text("保存サイズ：\(ByteCountFormatter.string(fromByteCount: Int64((try? saved.payload.encoded().count) ?? 0), countStyle: .file))")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("このクラウド記録を復元…") { confirmation = .restore(saved) }
                    .disabled(backup.isBusy || backup.restorePending)
                Button("この端末の記録で保存し直す…") { confirmation = .replace(saved) }
                    .disabled(backup.isBusy || backup.restorePending)
            }
        }
    }

    @ViewBuilder
    private func confirmationView(_ action: Action) -> some View {
        NavigationStack {
            List {
                switch action {
                case .assignGlossary(let uid):
                    Section("以前の用語ブックマーク") {
                        Text("この端末に残っている用語ブックマークを、現在ログインしているアカウントの記録として保存します。別の方の記録でないことを確認してください。")
                        Button("自分の記録として追加する") {
                            do { try backup.assignLegacyGlossary(expectedUserID: uid); confirmation = nil }
                            catch { confirmation = nil; errorMessage = error.localizedDescription }
                        }
                    }
                case .restore(let saved):
                    Section(saved.section.title) {
                        Text(LocalCloudBackupContent.summary(saved))
                        Text("クラウドの保存日時：\(Date(timeIntervalSince1970: saved.savedAt).formatted(date: .abbreviated, time: .shortened))")
                        Text("この項目の端末内記録を、選んだ保存内容に置き換えます。現在の記録は復旧用に端末へ退避します。反映はアプリの次回起動時です。")
                        Button("復元を予約する") {
                            do { try backup.stageRestore(saved); confirmation = nil }
                            catch { confirmation = nil; errorMessage = error.localizedDescription }
                        }
                    }
                case .replace(let saved):
                    Section(saved.section.title) {
                        Text("この項目のクラウド記録を、今の端末の記録に置き換えます。確認後に別端末が保存した場合は、置き換えずに中止します。")
                        Button("この端末の記録を採用する") {
                            Task {
                                do { try await backup.saveLocalReplacing(saved); confirmation = nil }
                                catch { confirmation = nil; errorMessage = error.localizedDescription }
                            }
                        }.disabled(backup.isBusy)
                    }
                }
            }
            .navigationTitle("保存内容の確認")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { confirmation = nil } } }
        }
    }
}
