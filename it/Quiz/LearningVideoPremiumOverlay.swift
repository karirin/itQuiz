import SwiftUI
import UIKit
import Combine

private enum LearningVideoPremiumSheet: String, Identifiable {
    case plan
    var id: String { rawValue }
}

struct LearningVideoPremiumBackdrop: View {
    var body: some View {
        LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.82), .black.opacity(0.94)],
                       startPoint: .top, endPoint: .bottom)
    }
}

struct LearningVideoPremiumOverlay: View {
    @ObservedObject var playback: LearningVideoPlayback
    @ObservedObject private var appState = AppState.shared
    @State private var sheet: LearningVideoPremiumSheet?

    var body: some View {
        Group {
            if playback.showsPremiumGate {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 10) {
                            Image(systemName: "crown.fill")
                                .font(.body).foregroundStyle(Color(hex: "81d9bc"))
                                .accessibilityHidden(true)
                            if playback.item?.isShort == false {
                                Text("この先で学べること")
                                    .font(.caption.weight(.semibold)).foregroundStyle(Color(hex: "81d9bc"))
                                Text(playback.item?.premiumContinuation ?? "")
                                    .font(.subheadline.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("videos.premiumContinuation")
                            }
                            Text("続きはプレミアムプランで")
                                .font(.headline).fixedSize(horizontal: false, vertical: true)
                            Text("登録すると、すべての講座の本編とショートを最後まで視聴できます。")
                                .font(.caption).foregroundStyle(.white.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                playback.pause()
                                sheet = .plan
                            } label: {
                                HStack(spacing: 8) {
                                    Text("プレミアムプランを見る")
                                    Image(systemName: "chevron.right")
                                }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.horizontal, 12)
                                .background(Color(hex: "137f70"), in: RoundedRectangle(cornerRadius: 11))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("videos.premiumPlan")
                            if playback.item?.freePreview != nil {
                                Button { playback.replayFreePart() } label: {
                                    Label("無料部分をもう一度見る", systemImage: "arrow.counterclockwise")
                                        .font(.caption).frame(minHeight: 44)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.white.opacity(0.85))
                                .accessibilityIdentifier("videos.replayFreePart")
                            }
                        }
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .frame(maxWidth: 390)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                    .background {
                        if playback.item?.isShort != false { LearningVideoPremiumBackdrop() }
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("videos.premiumGate")
                }
            }
        }
        .sheet(item: $sheet, onDismiss: resumeIfSubscribed) { _ in
            PreView(audioManager: .shared, source: .learningVideo)
                .environmentObject(appState)
        }
        .onChange(of: appState.isSubscribed) { subscribed in
            if subscribed, sheet == nil { resumeIfSubscribed() }
        }
    }

    private func resumeIfSubscribed() {
        guard appState.isSubscribed, let item = playback.item else { return }
        playback.open(item, source: "premium_unlocked")
    }
}

/// AVKit reparents contentOverlayView during its native fullscreen transition.
/// Plain UIKit content can follow it without a child-controller hierarchy conflict.
@MainActor
final class LearningVideoNativePremiumOverlay: UIView {
    private var observation: AnyCancellable?
    private let fullscreenClose = UIButton(configuration: .plain())
    private let gradient = CAGradientLayer()

    init(playback: LearningVideoPlayback, showPlan: @escaping () -> Void, closeFullscreen: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = .clear
        let backdrop = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        backdrop.isUserInteractionEnabled = false
        addSubview(backdrop)
        gradient.colors = [0.5, 0.82, 0.94].map { UIColor.black.withAlphaComponent($0).cgColor }
        backdrop.contentView.layer.addSublayer(gradient)
        NSLayoutConstraint.activate([
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor), backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: topAnchor), backdrop.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        accessibilityIdentifier = "videos.premiumGate"
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(container)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        func text(_ value: String, style: UIFont.TextStyle, secondary: Bool = false) -> UILabel {
            let label = UILabel()
            label.text = value
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .white.withAlphaComponent(secondary ? 0.8 : 1)
            label.textAlignment = .center
            label.numberOfLines = 0
            return label
        }
        let continuationHeading = text("この先で学べること", style: .caption1, secondary: true)
        let continuation = text("", style: .subheadline)
        continuation.accessibilityIdentifier = "videos.premiumContinuation"
        stack.addArrangedSubview(continuationHeading)
        stack.addArrangedSubview(continuation)
        stack.addArrangedSubview(text("続きはプレミアムプランで", style: .headline))
        stack.addArrangedSubview(text("登録すると、すべての講座の本編とショートを最後まで視聴できます。", style: .caption1, secondary: true))
        var configuration = UIButton.Configuration.filled()
        configuration.title = "プレミアムプランを見る"
        configuration.image = UIImage(systemName: "chevron.right")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 8
        configuration.baseBackgroundColor = UIColor(red: 0.075, green: 0.498, blue: 0.439, alpha: 1)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .medium
        let plan = UIButton(configuration: configuration, primaryAction: UIAction { _ in showPlan() })
        plan.accessibilityIdentifier = "videos.premiumPlan"
        plan.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        stack.addArrangedSubview(plan)
        var replayConfiguration = UIButton.Configuration.plain()
        replayConfiguration.title = "無料部分をもう一度見る"
        replayConfiguration.baseForegroundColor = .white.withAlphaComponent(0.85)
        let replay = UIButton(configuration: replayConfiguration, primaryAction: UIAction { [weak playback] _ in
            playback?.replayFreePart()
        })
        replay.accessibilityIdentifier = "videos.replayFreePart"
        replay.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        stack.addArrangedSubview(replay)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            container.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            container.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            container.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            container.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            container.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor),
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 390),
            stack.topAnchor.constraint(greaterThanOrEqualTo: container.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -12)
        ])
        fullscreenClose.setImage(UIImage(systemName: "xmark"), for: .normal)
        fullscreenClose.tintColor = .white
        fullscreenClose.accessibilityLabel = "全画面表示を閉じる"
        fullscreenClose.accessibilityIdentifier = "videos.closeFullscreen"
        fullscreenClose.addAction(UIAction { _ in closeFullscreen() }, for: .touchUpInside)
        fullscreenClose.isHidden = true
        fullscreenClose.translatesAutoresizingMaskIntoConstraints = false
        addSubview(fullscreenClose)
        NSLayoutConstraint.activate([
            fullscreenClose.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 8),
            fullscreenClose.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 4),
            fullscreenClose.widthAnchor.constraint(equalToConstant: 44),
            fullscreenClose.heightAnchor.constraint(equalToConstant: 44)
        ])
        isHidden = !playback.showsPremiumGate && playback.previewTransitionProgress == 0
        scroll.isHidden = !playback.showsPremiumGate
        backdrop.alpha = playback.showsPremiumGate ? 1 : playback.previewTransitionProgress
        observation = playback.$showsPremiumGate.combineLatest(playback.$previewTransitionProgress, playback.$item)
            .receive(on: RunLoop.main).sink { [weak self] showing, progress, item in
                self?.isHidden = !showing && progress == 0
                self?.isUserInteractionEnabled = showing
                backdrop.alpha = showing ? 1 : progress
                scroll.isHidden = !showing
                continuationHeading.isHidden = item?.isShort != false
                continuation.isHidden = item?.isShort != false
                continuation.text = item?.premiumContinuation
                replay.isHidden = item?.freePreview == nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
    }

    func setFullscreenCloseVisible(_ visible: Bool) { fullscreenClose.isHidden = !visible }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class LearningVideoPlanHost<Content: View>: UIHostingController<Content> {
    var didClose: @MainActor () -> Void = {}
    private var closed = false

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !closed, isBeingDismissed || presentingViewController == nil {
            closed = true
            didClose()
        }
    }
}
