import SwiftUI

@main struct SwipeBackFixture: App {
    var body: some Scene { WindowGroup { FixtureHome() } }
}
struct FixtureHome: View {
    @State private var modal = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Text("Home").accessibilityIdentifier("home")
                NavigationLink("Push", destination: FixtureDetail(level: 1))
                NavigationLink("Guarded", destination: FixtureGuarded())
                NavigationLink("Header only", destination: FixtureHeaderOnly())
                Button("Modal") { modal = true }
            }
        }
        .fullScreenCover(isPresented: $modal) { FixtureModal() }
    }
}
struct FixtureDetail: View {
    let level: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 30) {
            Text("Detail \(level)").accessibilityIdentifier("detail.\(level)")
            Button("Back") { dismiss() }
            NavigationLink("Next", destination: FixtureDetail(level: level + 1))
            ScrollView(.horizontal) {
                HStack { ForEach(0..<20) { Text("Item \($0)").frame(width: 120, height: 80) } }
            }.accessibilityIdentifier("horizontal")
            ScrollView { VStack { ForEach(0..<50) { Text("Row \($0)").frame(height: 45) } } }
                .accessibilityIdentifier("vertical")
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .interactiveSwipeBackEnabled()
    }
}
struct FixtureModal: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Text("Modal root").accessibilityIdentifier("modal.root")
                Button("Back") { dismiss() }
                NavigationLink("Modal next", destination: FixtureDetail(level: 10))
            }
        }
        .interactiveSwipeBackEnabled(onBack: { dismiss() })
    }
}
struct FixtureGuarded: View {
    @Environment(\.dismiss) private var dismiss
    @State private var enabled = false
    @State private var confirming = false
    @State private var count = 0
    var body: some View {
        VStack(spacing: 32) {
            Text("Guarded").accessibilityIdentifier("guarded")
            Text("Exit requests: \(count)").accessibilityIdentifier("requests")
            Button(enabled ? "Disable" : "Enable") { enabled.toggle() }
            Button("Back") { requestExit() }.disabled(!enabled)
            if confirming { Button("Confirm exit") { dismiss() } }
        }
        .navigationBarBackButtonHidden(true)
        .interactiveSwipeBackEnabled(enabled, onBack: requestExit)
    }
    private func requestExit() { count += 1; confirming = true }
}

/// A small shared header must register a screen-wide gesture, exactly once.
struct FixtureHeaderOnly: View {
    @Environment(\.dismiss) private var dismiss
    @State private var count = 0
    var body: some View {
        VStack(spacing: 32) {
            HStack {
                Button("Back") { count += 1 }
                    .interactiveSwipeBackEnabled(onBack: { count += 1 })
                Spacer()
            }
            Text("Header requests: \(count)").accessibilityIdentifier("header.requests")
            Spacer()
            Button("Close") { dismiss() }
        }
        .navigationBarBackButtonHidden(true)
        .interactiveSwipeBackEnabled()
        .interactiveSwipeBackEnabled(false, onBack: {})
    }
}
