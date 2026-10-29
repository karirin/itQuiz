import SwiftUI

/// Balance errors offer a retry instead of being reported as insufficient coins.
struct CoinBalanceStatusModifier: ViewModifier {
    @Binding var error: String?
    let reload: () -> Void
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .alert("コインを読み込めませんでした", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )) {
                Button("再読み込み", action: reload)
                Button("閉じる", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .onChange(of: authManager.money) { _ in reload() }
            .onChange(of: authManager.user?.uid) { _ in reload() }
            .onChange(of: connectivity.isConnected) { connected in if connected { reload() } }
            .onChange(of: scenePhase) { phase in if phase == .active { reload() } }
    }
}
