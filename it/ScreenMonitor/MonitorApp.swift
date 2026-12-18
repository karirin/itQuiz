import SwiftUI

@main
struct MonitorApp: App {
    var body: some Scene {
        Window("ITクエスト 利用状況", id: "activity") {
            MonitorWindow()
        }
        .defaultSize(width: 820, height: 720)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private struct MonitorWindow: View {
    @State private var client = PresenceClient()
    @State private var snapshot: ActivitySnapshot?
    @State private var error: String?
    @State private var period = ActivityPeriod.week
    @State private var source = UsageSource.analytics
    private var effectiveSource: UsageSource { period == .live ? .presence : source }
    @State private var requestID: UUID?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Dashboard(period: $period, source: $source,
                  snapshot: snapshot?.period == period && snapshot?.source == effectiveSource ? snapshot : nil,
                  error: error, loading: requestID != nil) {
            Task { await refresh(period, effectiveSource) }
        }
        .task(id: phase == .background ? nil : period.rawValue + effectiveSource.rawValue) { [period, effectiveSource] in
            guard phase != .background else { return }
            error = nil
            while !Task.isCancelled {
                await refresh(period, effectiveSource)
                let interval = effectiveSource == .analytics ? 300 : period.refreshSeconds
                do { try await Task.sleep(for: .seconds(error == nil ? interval : 30)) }
                catch { return }
            }
        }
    }

    private func refresh(_ selected: ActivityPeriod, _ selectedSource: UsageSource) async {
        guard !Task.isCancelled, period == selected, effectiveSource == selectedSource else { return }
        let id = UUID()
        requestID = id
        defer { if requestID == id { requestID = nil } }
        do {
            let latest = try await client.snapshot(period: selected, source: selectedSource)
            guard !Task.isCancelled, requestID == id, period == selected, effectiveSource == selectedSource else { return }
            snapshot = latest
            error = nil
        } catch {
            guard !Task.isCancelled, requestID == id, period == selected, effectiveSource == selectedSource else { return }
            snapshot = nil
            self.error = (error as? MonitorFailure ?? (selectedSource == .analytics ? .analyticsUnavailable : .unavailable)).errorDescription
        }
    }
}
