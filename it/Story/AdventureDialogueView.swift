import SwiftUI

/// A self-contained dialogue stage. It reads existing art and receives actions
/// from the adventure store, so previews never need authentication or Firebase.
struct AdventureDialogueView: View {
    let playback: AdventureStoryPlayback
    let avatarName: String
    let onAdvance: () -> Void
    let onPrevious: () -> Void
    let onSkip: () -> Void

    var body: some View {
        let scene = playback.bookmark.scene
        StoryDialogueView(
            chapterLabel: "第1章 · はじまりの森", title: scene.title, location: scene.location,
            lines: scene.lines, page: playback.bookmark.page, isReplay: playback.isReplay,
            artwork: scene.artwork, background: "StoryForestWorldTallBackdrop",
            backgroundAnchor: scene == .port ? .topTrailing : .bottomLeading,
            finalTitle: scene.destinationTitle, avatarName: avatarName,
            onAdvance: onAdvance, onPrevious: onPrevious, onSkip: onSkip)
    }
}

/// Shared conversation screen for every chapter.
struct StoryDialogueView: View {
    let chapterLabel: String
    let title: String
    let location: String
    let lines: [AdventureStoryLine]
    let page: Int
    let isReplay: Bool
    let artwork: String?
    var fallbackSymbol = "book.closed.fill"
    let background: String
    var backgroundAnchor: UnitPoint = .bottomLeading
    let finalTitle: String
    let avatarName: String
    let onAdvance: () -> Void
    let onPrevious: () -> Void
    let onSkip: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .body) private var minimumReadingHeight: CGFloat = 96

    private let cream = Color(red: 0.98, green: 0.96, blue: 0.88)
    private let gold = Color(red: 0.89, green: 0.76, blue: 0.47)
    private var line: AdventureStoryLine { lines[min(max(0, page), lines.count - 1)] }
    private var isLastPage: Bool { page == lines.count - 1 }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 600 || dynamicTypeSize.isAccessibilitySize
            ScrollViewReader { outerProxy in
            ScrollView {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 12) {
                        header
                        dialogueCard.padding(.horizontal, 20)
                        Text(isReplay ? "旅の記録を読み返しています" : "物語は自動で保存されます")
                            .font(.caption2).foregroundColor(cream.opacity(0.72))
                            .padding(.vertical, 12)
                    }.frame(maxWidth: 680).frame(maxWidth: .infinity)
                } else {
                StoryDialogueLayout(availableHeight: geometry.size.height,
                    compact: compact, hidesArtwork: dynamicTypeSize.isAccessibilitySize,
                    minimumReadingHeight: minimumReadingHeight) {
                    header
                    if !dynamicTypeSize.isAccessibilitySize {
                        GeometryReader { slot in
                            stage(height: min(380, max(0, slot.size.height - 10)))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                    } else { Color.clear.accessibilityHidden(true) }
                    dialogueCard.padding(.horizontal, 20)
                    Text(isReplay ? "旅の記録を読み返しています" : "物語は自動で保存されます")
                        .font(.caption2).foregroundColor(cream.opacity(0.72))
                        .padding(.top, 13).padding(.bottom, 12)
                }
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
            }.scrollIndicators(.hidden)
             .onChange(of: page) { value in
                 if dynamicTypeSize.isAccessibilitySize { outerProxy.scrollTo(value, anchor: .top) }
             }
            }
        }
        .background {
            GeometryReader { geometry in
                R2Artwork(background)
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(1.4, anchor: backgroundAnchor)
                    .blur(radius: 1.5)
                    .overlay(Color(red: 0.04, green: 0.13, blue: 0.1).opacity(0.35))
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.55), .clear, AdventurePalette.deep.opacity(0.96)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    .clipped()
            }
            .ignoresSafeArea().accessibilityHidden(true)
        }
        .background(AdventurePalette.deep.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(chapterLabel, systemImage: "book.closed")
                    .font(.system(size: 11, weight: .semibold)).tracking(1)
                    .foregroundColor(cream.opacity(0.85))
                Spacer(minLength: 8)
                Button(action: onSkip) {
                    Text(isReplay ? "閉じる" : "スキップ")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(.black.opacity(0.25), in: Capsule())
                        .overlay(Capsule().strokeBorder(cream.opacity(0.25)))
                }
                .buttonStyle(.plain).foregroundColor(cream)
                .accessibilityIdentifier("adventure.story.skip")
            }
            Text(title)
                .font(.system(.title, design: .serif, weight: .bold))
                .foregroundColor(cream).shadow(color: .black.opacity(0.45), radius: 5, y: 2)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Capsule().fill(gold).frame(width: 20, height: 2)
                Text(location).font(.caption).foregroundColor(cream.opacity(0.8))
            }
        }
        .padding(.horizontal, 24).padding(.top, 8)
    }

    private func stage(height: CGFloat) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .bottom) {
                Ellipse().fill(gold.opacity(0.15))
                    .frame(width: width * 0.9, height: 70).blur(radius: 22)
                    .offset(y: -10)
                Group {
                    if let artwork {
                        Image(artwork).resizable().scaledToFit()
                    } else {
                        Image(systemName: fallbackSymbol).resizable().scaledToFit()
                            .foregroundColor(cream.opacity(0.9)).padding(height * 0.18)
                    }
                }
                    .frame(width: min(width * 0.64, 285), height: height * 0.88)
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 10)
                    .brightness(line.speaker.isCompanion ? -0.12 : 0)
                    .scaleEffect(line.speaker.isCharacter ? 1.04 : 1)
                    .offset(x: width * 0.16, y: -height * 0.12)
                Image(otomo: avatarName)
                    .resizable().scaledToFit()
                    .frame(width: min(width * 0.47, 225), height: height * 0.65)
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 8)
                    .brightness(line.speaker.isCharacter ? -0.15 : 0)
                    .scaleEffect(line.speaker.isCompanion ? 1.04 : 1)
                    .offset(x: -width * 0.21, y: 0)
            }
            .frame(width: width, height: geometry.size.height, alignment: .bottom)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: page)
            .accessibilityHidden(true)
        }
        .frame(height: height).padding(.horizontal, 20).padding(.bottom, 10)
    }

    private var dialogueSpeaker: some View {
        HStack(spacing: 9) {
            Image(systemName: line.speaker.isCompanion ? "pawprint.fill" : "sparkle")
                .foregroundColor(AdventurePalette.leaf)
            Text(line.speaker.name(companion: avatarName))
                .font(.headline).foregroundColor(AdventurePalette.deep)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    private var dialoguePage: some View {
        Text("\(page + 1) / \(lines.count)")
            .font(.caption.monospacedDigit()).foregroundColor(AdventurePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("\(lines.count)ページ中、\(page + 1)ページ目")
    }
    @ViewBuilder private var dialogueHeading: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) { dialogueSpeaker; dialoguePage }
        } else {
            HStack(spacing: 9) { dialogueSpeaker; Spacer(minLength: 8); dialoguePage }
        }
    }
    private var previousDialogueButton: some View {
                Button(action: onPrevious) {
                    Image(systemName: "arrow.left").font(.system(size: 15, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(AdventurePalette.deep.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain).foregroundColor(AdventurePalette.deep)
                .disabled(page == 0).opacity(page == 0 ? 0.3 : 1)
                .accessibilityLabel("前のセリフ").accessibilityIdentifier("adventure.story.previous")

    }
    private var nextDialogueButton: some View {
                Button(action: onAdvance) {
                    HStack(spacing: 8) {
                        Text(isLastPage ? (isReplay ? "物語一覧へ" : finalTitle) : "つづきを読む")
                            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                        Image(systemName: isLastPage ? "arrow.right" : "chevron.right")
                    }
                    .font(.system(.subheadline, weight: .semibold))
                    .padding(.horizontal, 16).frame(minHeight: 46)
                    .foregroundColor(cream)
                    .background(AdventurePalette.deep, in: Capsule())
                }
                .buttonStyle(.plain).accessibilityIdentifier("adventure.story.next")

    }
    @ViewBuilder private var dialogueNavigation: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                previousDialogueButton
                nextDialogueButton.frame(maxWidth: .infinity)
            }
        } else {
            HStack(spacing: 12) { previousDialogueButton; Spacer(minLength: 0); nextDialogueButton }
        }
    }

    private var dialogueText: some View {
                    Text(line.text)
                        .font(.system(.body, design: .serif, weight: .medium))
                        .lineSpacing(8).foregroundColor(AdventurePalette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(page)
                        .accessibilityIdentifier("adventure.story.dialogue")
                        .accessibilityLabel("\(line.speaker.name(companion: avatarName))。\(line.text)")
    }

    private var dialogueCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            dialogueHeading
            Rectangle().fill(AdventurePalette.deep.opacity(0.12)).frame(height: 1)
            if dynamicTypeSize.isAccessibilitySize {
                dialogueText
            } else {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(line.text)
                        .font(.system(.body, design: .serif, weight: .medium))
                        .lineSpacing(8).foregroundColor(AdventurePalette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(page)
                        .accessibilityIdentifier("adventure.story.dialogue")
                        .accessibilityLabel("\(line.speaker.name(companion: avatarName))。\(line.text)")
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onAdvance)
                .onChange(of: page) { value in proxy.scrollTo(value, anchor: .top) }
            }
            }
            dialogueNavigation
        }
        .padding(22)
        .background(cream, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(gold.opacity(0.65)))
        .shadow(color: .black.opacity(0.25), radius: 22, y: 12)
        .environment(\.colorScheme, .light)
    }
}


/// Keep dialogue controls inside the viewport; extra-large text can scroll the full page.
private struct StoryDialogueLayout: Layout {
    let availableHeight: CGFloat
    let compact: Bool
    let hidesArtwork: Bool
    let minimumReadingHeight: CGFloat

    private func heights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        let natural = ProposedViewSize(width: width, height: nil)
        let header = subviews[0].sizeThatFits(natural).height
        let footer = subviews[3].sizeThatFits(natural).height
        let minimumCard = subviews[2].sizeThatFits(.init(width: width, height: 0)).height + minimumReadingHeight
        let remaining = max(0, availableHeight - header - footer)
        let preferred = hidesArtwork ? max(0, remaining - 12)
            : (compact ? remaining * 0.8 : min(330, remaining * 0.64))
        let card = max(minimumCard, preferred)
        let stage = hidesArtwork ? 12 : max(0, remaining - card)
        return [header, stage, card, footer]
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        return CGSize(width: width, height: max(availableHeight, heights(width: width, subviews: subviews).reduce(0, +)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (index, height) in heights(width: bounds.width, subviews: subviews).enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                                 proposal: .init(width: bounds.width, height: height))
            y += height
        }
    }
}

#if DEBUG
struct AdventureDialogueView_Previews: PreviewProvider {
    static var previews: some View {
        AdventureDialogueView(playback: .init(bookmark: .init(scene: .departure, page: 1), isReplay: false),
                              avatarName: "ネッキー", onAdvance: {}, onPrevious: {}, onSkip: {})
            .previewDisplayName("旅立ちの会話")
        AdventureDialogueView(playback: .init(bookmark: .init(scene: .guardian, page: 1), isReplay: true),
                              avatarName: "ネッキー", onAdvance: {}, onPrevious: {}, onSkip: {})
            .environment(\.dynamicTypeSize, .accessibility3)
            .previewDisplayName("大きな文字で読み返す")
    }
}
#endif
