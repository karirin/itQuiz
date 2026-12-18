import SwiftUI

extension View {
    func learningModeUpdateNotice(isPresented: Bool, onShown: @escaping () -> Void,
                                  onOpen: @escaping (AdditionalExam?) -> Void,
                                  onLater: @escaping () -> Void) -> some View {
        accessibilityHidden(isPresented)
            .allowsHitTesting(!isPresented)
            .overlay {
                if isPresented {
                    GeometryReader { geometry in
                        ZStack {
                            Color.black.opacity(0.68)
                                .ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture { }
                            LearningModeUpdateNoticeCard(onOpen: onOpen, onLater: onLater)
                                .frame(width: min(400, max(0, geometry.size.width - 32)),
                                       height: min(680, max(0, geometry.size.height - 64)))
                                .onAppear(perform: onShown)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityIdentifier("learningUpdate.overlay")
                }
            }
    }
}

/// 動画のお知らせと同じ色・角丸を使い、本文だけをスクロールして操作ボタンを残す。
struct LearningModeUpdateNoticeCard: View {
    let onOpen: (AdditionalExam?) -> Void
    let onLater: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24

    private var surface: Color { colorScheme == .dark ? HomeH1Palette.videoNoticeDarkSurface : .white }
    private var ink: Color { colorScheme == .dark ? .white : HomeH1Palette.videoNoticeInk }
    private var secondary: Color { colorScheme == .dark ? .white.opacity(0.75) : HomeH1Palette.videoNoticeSecondary }
    private var accent: Color { colorScheme == .dark ? HomeH1Palette.videoNoticeHighlight : HomeH1Palette.videoNoticeAccent }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    introduction
                    qualifications
                    monsterLevel
                }
                .padding(20)
            }
            .accessibilityIdentifier("learningUpdate.content")

            VStack(spacing: 4) {
                Button { onOpen(nil) } label: {
                    Text("追加した資格を見る")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .padding(.vertical, 8)
                        .background(HomeH1Palette.videoNoticeAccent,
                                    in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("learningUpdate.open")

                Button(action: onLater) {
                    Text("あとで")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("learningUpdate.later")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(surface)
        }
        .background(surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
        .accessibilityIdentifier("learningUpdate.card")
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("アップデートのお知らせ", systemImage: "sparkles")
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(accent.opacity(0.1), in: Capsule())

            Text("4つの資格を追加しました")
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("learningUpdate.title")
            Text("モンスターのレベルも表示されるようになりました")
                .font(.subheadline)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var qualifications: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("追加した資格")
                .font(.headline)
                .foregroundStyle(ink)
                .accessibilityAddTraits(.isHeader)
            Text("各資格4分野・400問を学習できます")
                .font(.subheadline)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(AdditionalExam.allCases, id: \.rawValue) { exam in
                Button { onOpen(exam) } label: {
                    HStack(spacing: 10) {
                        Image("\(exam.categories[0].id)Monster1")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 42, height: 42)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(exam.rawValue.uppercased())
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(accent)
                            Text(exam.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(exam.title)
                .accessibilityHint("この資格を学習モードで開きます")
                .accessibilityIdentifier("learningUpdate.exam.\(exam.rawValue)")
            }
        }
    }

    private var monsterLevel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("モンスターにレベルを表示")
                .font(.headline)
                .foregroundStyle(ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("learningUpdate.monsterLevel")
            Text("バトル中に、モンスターのレベルを確認できるようになりました")
                .font(.subheadline)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
            PracticeEnemyHealthPanel(hp: 100, maximum: 100, title: "モンスター", level: 10)
                .accessibilityLabel("モンスターのレベル表示の例")
            Text("レベル表示の例")
                .font(.caption)
                .foregroundStyle(secondary)
        }
    }
}

extension AdditionalExam {
    var learningQualification: LearningQualification {
        switch self {
        case .securityManagement: return .securityManagement
        case .securitySpecialist: return .securitySpecialist
        case .networkSpecialist: return .networkSpecialist
        case .databaseSpecialist: return .databaseSpecialist
        }
    }
}
