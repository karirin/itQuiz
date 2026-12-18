import Clarity
import SwiftUI
import UIKit

@MainActor
final class QuestReplay: ObservableObject {
    static let shared = QuestReplay()
    private let consentKey = "privacy.clarity.adultConsent.v1"
    private let projectID: String?
    var isConfigured: Bool { projectID != nil }
    private var policy = QuestReplayPolicy()
    private var initialized = false
    private var granted = false
    private var indicator: UIWindow?
    @Published private(set) var enabled = false
    @Published private(set) var available = false

    private init() {
#if DEBUG
        projectID = nil
#else
        let id = Bundle.main.object(forInfoDictionaryKey: "ITQuestClarityProjectID") as? String
        projectID = id?.range(of: "^[a-z0-9]+$", options: .regularExpression) == nil ? nil : id
#endif
        policy.consentAccount = UserDefaults.standard.string(forKey: consentKey)
    }

    func setAccount(_ account: String?) {
        guard policy.account != account else { return }
        policy.account = account
        available = projectID != nil && account?.isEmpty == false
        if policy.consentAccount != nil && !policy.authorized {
            setConsent(false)
        } else {
            enabled = policy.authorized && available
            reconcile()
        }
    }

    func setConsent(_ consent: Bool) {
        guard !consent || available else { return }
        // Keep the account check on this device. No Firebase identifier goes to Clarity.
        policy.consentAccount = consent ? policy.account : nil
        UserDefaults.standard.set(policy.consentAccount, forKey: consentKey)
        enabled = policy.authorized
        reconcile()
    }

    func setForeground(_ active: Bool) {
        policy.foreground = active
        reconcile()
    }

    func show(_ screen: QuestScreen?) {
        policy.screen = screen
        reconcile()
    }

    func privateInput(_ id: UUID, visible: Bool) {
        if visible { policy.privateInputs.insert(id) }
        else { policy.privateInputs.remove(id) }
        reconcile()
    }

    // Google Mobile Ads presents and dismisses its full-screen controllers on main.
    nonisolated static func advertising(_ owner: AnyObject, visible: Bool) {
        let id = ObjectIdentifier(owner)
        MainActor.assumeIsolated {
            if visible { shared.policy.presentingAds.insert(id) }
            else { shared.policy.presentingAds.remove(id) }
            shared.reconcile()
        }
    }

    private func reconcile() {
        guard let projectID, let name = policy.destination, showIndicator() else {
            if initialized {
                ClaritySDK.pause()
                if granted && !policy.authorized {
                    granted = false
                    ClaritySDK.consent(analyticsStorage: false)
                    ClaritySDK.pause()
                }
            }
            hideIndicator()
            return
        }

        if !initialized {
            guard ClaritySDK.initialize(config: ClarityConfig(projectId: projectID)) else {
                hideIndicator()
                return
            }
            initialized = true
            // Initialization is asynchronous. Re-check consent if the user left or
            // navigated away before the SDK started this or a later session.
            ClaritySDK.setOnSessionStartedCallback { _ in
                Task { @MainActor in QuestReplay.shared.reconcile() }
            }
        }
        if !granted {
            granted = ClaritySDK.consent(analyticsStorage: true)
            guard granted else {
                ClaritySDK.pause()
                hideIndicator()
                return
            }
        }
        ClaritySDK.setCurrentScreenName(name)
        if ClaritySDK.isPaused() { ClaritySDK.resume() }
    }

    // A non-key window keeps the notice visible over SwiftUI sheets and covers.
    private func showIndicator() -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        guard scenes.count == 1, let scene = scenes.first else { return false }
        if indicator?.windowScene === scene { return true }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.backgroundColor = .clear
        window.isUserInteractionEnabled = false
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        let badge = UILabel()
        badge.text = "  ● 操作記録中  "
        badge.textColor = .white
        badge.backgroundColor = UIColor(red: 0.68, green: 0.06, blue: 0.13, alpha: 1)
        badge.font = .systemFont(ofSize: 11, weight: .semibold)
        badge.layer.cornerRadius = 8
        badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor),
            badge.topAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.topAnchor),
            badge.heightAnchor.constraint(equalToConstant: 17)
        ])
        window.rootViewController = controller
        window.isHidden = false
        indicator = window
        return true
    }

    private func hideIndicator() {
        indicator?.isHidden = true
        indicator = nil
    }
}

private struct PrivateReplayInput: ViewModifier {
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content.clarityMask()
            .onAppear { QuestReplay.shared.privateInput(id, visible: true) }
            .onDisappear { QuestReplay.shared.privateInput(id, visible: false) }
    }
}

extension View {
    func privateReplayInput() -> some View { modifier(PrivateReplayInput()) }
}

struct ReplayConsentView: View {
    @ObservedObject private var replay = QuestReplay.shared
    @State private var confirmsConsent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("学習画面の操作記録").font(.title3.bold())
            Text("使いにくい箇所を見つけるため、同意した方の学習画面の配置、タップ、スクロール、画面の移動、端末情報をMicrosoft Clarityに送信します。開発者が操作の流れを再生して確認できます。")
            Text("対象は問題演習やダンジョンなど一部の画面です。記録中は画面上部に「操作記録中」と表示します。協力は任意で、いつでもここで停止できます。")
            Link("Microsoftのプライバシーに関する声明",
                 destination: URL(string: "https://privacy.microsoft.com/ja-jp/privacystatement")!)
            Toggle("学習画面の操作記録に協力する", isOn: Binding(
                get: { replay.enabled },
                set: { if $0 { confirmsConsent = true } else { replay.setConsent(false) } }
            ))
            .disabled(!replay.available)
            .accessibilityIdentifier("privacy.clarity")
            .alert("学習画面の操作記録に同意しますか？", isPresented: $confirmsConsent) {
                Button("キャンセル", role: .cancel) {}
                Button("18歳以上で同意する") { replay.setConsent(true) }
            } message: {
                Text("18歳以上の方が対象です。この端末での学習中の操作をMicrosoft Clarityに送信し、アプリの改善に使います。")
            }
        }
    }
}
