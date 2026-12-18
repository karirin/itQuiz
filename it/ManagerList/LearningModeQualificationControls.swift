import FirebaseDatabase
import SwiftUI

enum LearningQualification: String, CaseIterable {
    case itPassport, basicInfo, appliedInfo, strategy, embedded
    case securityManagement, securitySpecialist, networkSpecialist, databaseSpecialist

    static let selectionPreferenceKey = "learning.qualification"

    var title: String {
        switch self {
        case .itPassport: return "ITパスポート"
        case .basicInfo: return "基本情報技術者"
        case .appliedInfo: return "応用情報技術者"
        case .strategy: return "ITストラテジスト"
        case .embedded: return "エンベデッドシステムスペシャリスト"
        case .securityManagement: return "情報セキュリティマネジメント"
        case .securitySpecialist: return "情報処理安全確保支援士"
        case .networkSpecialist: return "ネットワークスペシャリスト"
        case .databaseSpecialist: return "データベーススペシャリスト"
        }
    }

    var tabTitle: String {
        switch self {
        case .itPassport: return title
        case .basicInfo: return "基本情報"
        case .appliedInfo: return "応用情報"
        case .strategy: return "IT戦略"
        case .embedded: return "組込み"
        case .securityManagement: return "セキュリティ管理"
        case .securitySpecialist: return "支援士"
        case .networkSpecialist: return "ネットワーク"
        case .databaseSpecialist: return "データベース"
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .itPassport: return QuizColors.itPassport
        case .basicInfo: return QuizColors.basicInfo
        case .appliedInfo: return QuizColors.appliedInfo
        case .strategy: return QuizColors.strategy
        case .embedded: return QuizColors.es
        case .securityManagement: return QuizColors.itPassport
        case .securitySpecialist: return QuizColors.strategy
        case .networkSpecialist: return QuizColors.basicInfo
        case .databaseSpecialist: return QuizColors.strategy
        }
    }

    func foreground(for scheme: ColorScheme) -> Color {
        switch self {
        case .itPassport: return Color(hex: scheme == .dark ? "8ce8c9" : "08786c")
        case .basicInfo: return Color(hex: scheme == .dark ? "a9d5ff" : "245f9f")
        case .appliedInfo: return Color(hex: scheme == .dark ? "ffc0d9" : "984463")
        case .strategy: return Color(hex: scheme == .dark ? "dcc8ff" : "65489d")
        case .embedded: return Color(hex: scheme == .dark ? "ffb8c9" : "9e455e")
        case .securityManagement: return Color(hex: scheme == .dark ? "8ce8c9" : "08786c")
        case .securitySpecialist, .databaseSpecialist: return Color(hex: scheme == .dark ? "dcc8ff" : "65489d")
        case .networkSpecialist: return Color(hex: scheme == .dark ? "a9d5ff" : "245f9f")
        }
    }
}

struct LearningModeQualificationTabs: View {
    let selection: LearningQualification
    let onSelect: (LearningQualification) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                tabs
                    .padding(.horizontal, 1)
                    .padding(.vertical, 5)
            }
            .onAppear { scroll.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { qualification in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    scroll.scrollTo(qualification, anchor: .center)
                }
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 8) {
            ForEach(LearningQualification.allCases, id: \.self) { qualification in
                if qualification == .itPassport {
                    tab(qualification)
                        .learningTourTarget(.qualification)
                        .accessibilityIdentifier("learningTour.selectITPassport")
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(
                                    key: ITPassportTabFrame.self,
                                    value: geometry.frame(in: .global)
                                )
                            }
                        }
                } else {
                    tab(qualification)
                        .accessibilityIdentifier("learning.mode.\(qualification.rawValue)")
                }
            }
        }
    }

    private func tab(_ qualification: LearningQualification) -> some View {
        let isSelected = selection == qualification
        return Button {
            onSelect(qualification)
        } label: {
            Text(qualification.tabTitle)
                .font(.footnote.weight(isSelected ? .bold : .semibold))
                .fixedSize(horizontal: true, vertical: true)
                .foregroundStyle(isSelected ? qualification.foreground(for: colorScheme) : Color.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .learningModeGlassSurface(gradient: qualification.gradient, cornerRadius: 24)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(qualification.foreground(for: colorScheme).opacity(isSelected ? 0.55 : 0), lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(qualification.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .id(qualification)
    }
}

private struct ITPassportTabFrame: PreferenceKey {
    static let defaultValue = CGRect.zero

    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

extension LearningModeQualificationTabs {
    func onITPassportFrameChange(_ action: @escaping (CGRect) -> Void) -> some View {
        onPreferenceChange(ITPassportTabFrame.self, perform: action)
    }
}

struct LearningModeReviewActions: View {
    let reviewSubtitle: String
    let reviewEnabled: Bool
    let reviewIdentifier: String
    let onReview: () -> Void
    let onWeakness: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .subheadline) private var buttonHeight = 64.0

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        layout {
            actionButton(
                title: "復習問題", subtitle: reviewSubtitle,
                icon: "arrow.counterclockwise", tint: Color(hex: colorScheme == .dark ? "ffb9da" : "8f3e69"),
                gradient: QuizColors.review, action: onReview
            )
            .disabled(!reviewEnabled)
            .opacity(reviewEnabled ? 1 : 0.65)
            .accessibilityIdentifier(reviewIdentifier)

            actionButton(
                title: "苦手克服", subtitle: "全資格から復習",
                icon: "scope", tint: LearningQualification.basicInfo.foreground(for: colorScheme),
                gradient: QuizColors.basicInfo, action: onWeakness
            )
            .accessibilityIdentifier("learning.mode.weakness")
        }
        .padding(.horizontal, 16)
    }

    private func actionButton(
        title: String, subtitle: String, icon: String, tint: Color, gradient: LinearGradient,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(gradient.opacity(0.16), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: buttonHeight)
            .learningModeGlassSurface(gradient: gradient, cornerRadius: 16)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
    }
}

@MainActor
final class LearningModeReviewCountStore: ObservableObject {
    @Published private(set) var count: Int?

    func refresh(path: String, userID: String?, useRemote: Bool, localCount: Int = 0) async {
        guard useRemote, let userID, !userID.isEmpty else {
            count = localCount
            return
        }
        count = nil
        let reference = Database.database().reference().child(path).child(userID)
        let snapshot = try? await reference.getData()
        guard !Task.isCancelled else { return }
        count = max(localCount, Int(snapshot?.childrenCount ?? 0))
    }
}

#Preview("復習・苦手克服") {
    VStack(spacing: 12) {
        LearningModeQualificationTabs(selection: .itPassport, onSelect: { _ in })
            .padding(.horizontal, 16)
        LearningModeReviewActions(
            reviewSubtitle: "12問", reviewEnabled: true, reviewIdentifier: "learning.it.review",
            onReview: {}, onWeakness: {}
        )
        LearningModeReviewActions(
            reviewSubtitle: "復習問題なし", reviewEnabled: false, reviewIdentifier: "learning.info.review",
            onReview: {}, onWeakness: {}
        )
    }
    .padding(.vertical, 12)
    .background { LearningModeGlassBackground() }
}
