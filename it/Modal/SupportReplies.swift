import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct SupportReply: Identifiable {
    let id: String
    let message: String
    let inquiry: String
    let sentAt: Date
    var unread: Bool
}

// Only the operator writes replies. Read markers are local to this account and device.
@MainActor
final class SupportInbox: ObservableObject {
    @Published private(set) var replies: [SupportReply] = []
    private var owner: String?
    private var listener: ListenerRegistration?
    private var generation = UUID()

    deinit { listener?.remove() }

    var unread: [SupportReply] { replies.filter(\.unread) }

    func observe(_ uid: String?) {
        listener?.remove()
        listener = nil
        generation = UUID()
        owner = uid
        replies = []
        guard let uid, !uid.isEmpty, Auth.auth().currentUser?.uid == uid else { return }
        let token = generation
        listener = Firestore.firestore().collection("supportInboxes").document(uid)
            .collection("replies").order(by: "sentAt", descending: true)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, _ in
                guard let self, self.generation == token else { return }
                guard let snapshot, Auth.auth().currentUser?.uid == uid else {
                    self.replies = []
                    return
                }
                // Don't surface cached private text before the server has checked access.
                guard !snapshot.metadata.isFromCache else { return }
                self.replies = snapshot.documents.compactMap { doc in
                    let data = doc.data()
                    guard let message = data["message"] as? String, !message.isEmpty,
                          let inquiry = data["inquiry"] as? String,
                          let sentAt = data["sentAt"] as? Timestamp else { return nil }
                    let key = self.readKey(uid, doc.documentID)
                    return SupportReply(id: doc.documentID, message: message, inquiry: inquiry,
                                        sentAt: sentAt.dateValue(), unread: !UserDefaults.standard.bool(forKey: key))
                }
            }
    }

    private func readKey(_ uid: String, _ id: String) -> String { "support.read.\(uid).\(id)" }

    func markRead(_ id: String) {
        guard let owner, Auth.auth().currentUser?.uid == owner,
              let i = replies.firstIndex(where: { $0.id == id && $0.unread }) else { return }
        UserDefaults.standard.set(true, forKey: readKey(owner, id))
        replies[i].unread = false
    }
}

private struct ReplyCountKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    var unreadSupportReplies: Int {
        get { self[ReplyCountKey.self] }
        set { self[ReplyCountKey.self] = newValue }
    }
}

struct SupportReplyBanner: View {
    let replyID: String?
    let open: () -> Void
    @State private var visible = false
    @AppStorage("support.lastBanner") private var lastBanner = ""

    var body: some View {
        ZStack {
            if visible, let replyID, lastBanner == replyID {
                Button(action: open) {
                    HStack(spacing: 12) {
                        Image(systemName: "envelope.fill").foregroundStyle(.orange)
                        Text("運営から返信が届きました").font(.headline)
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.top, 72)
            } else {
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .task(id: replyID) {
            visible = false
            guard let replyID, lastBanner != replyID else { return }
            do {
                try await Task.sleep(nanoseconds: 500_000_000)
                lastBanner = replyID
                visible = true
                try await Task.sleep(nanoseconds: 5_000_000_000)
                visible = false
            } catch { return }
        }
    }
}

struct SupportReplySheet: View {
    @ObservedObject var inbox: SupportInbox
    @State var selectedID: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let reply = inbox.replies.first(where: { $0.id == selectedID }) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            Image("SplashCompanionSlime").resizable().scaledToFit()
                                .frame(width: 50, height: 50)
                                .background(.yellow.opacity(0.18), in: Circle())
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("ITクエスト運営").font(.headline)
                                Text(reply.sentAt, format: .dateTime.month().day().hour().minute())
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                        Text(verbatim: reply.message).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                        DisclosureGroup("送信したお問い合わせを見る") {
                            Text(verbatim: reply.inquiry).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        }
                        .font(.subheadline).padding(12)
                        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(18)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                    .padding(16)
                    .id(reply.id)
                    .onAppear { inbox.markRead(reply.id) }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("お問い合わせへの返信")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if inbox.replies.count > 1 {
                        Menu("履歴") {
                            ForEach(inbox.replies) { reply in
                                Button {
                                    selectedID = reply.id
                                } label: {
                                    Text("\(reply.unread ? "未読 " : "")\(reply.sentAt.formatted(date: .numeric, time: .shortened)) \(reply.inquiry.prefix(14))")
                                }
                            }
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill") }
                        .accessibilityLabel("閉じる")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { dismiss() } label: {
                    Text("閉じる").font(.headline).foregroundStyle(Color(red: 0.21, green: 0.16, blue: 0.10))
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Color(red: 1, green: 0.72, blue: 0.11), in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.black.opacity(0.8), lineWidth: 2))
                }
                .padding(18).background(Color(.systemGroupedBackground))
            }
        }
        .onChange(of: inbox.replies.map(\.id)) { ids in
            if !ids.contains(selectedID) { dismiss() }
        }
    }
}

struct SupportReplyHistoryButton: View {
    @ObservedObject var inbox: SupportInbox
    @State private var selected: SupportReply?

    var body: some View {
        if !inbox.replies.isEmpty {
            Button("返信") { selected = inbox.unread.first ?? inbox.replies.first }
                .sheet(item: $selected) { reply in
                    SupportReplySheet(inbox: inbox, selectedID: reply.id)
                }
        }
    }
}
