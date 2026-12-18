import SwiftUI
import UIKit

/// Lives above the existing player surface; finishing a lesson does not dismiss
/// or recreate the player, including while it fills the landscape screen.
struct LearningVideoEndOverlay: View {
    let item: LearningVideoItem
    let suggestions: [LearningVideoEndSuggestion]
    let select: (LearningVideoItem, String) -> Void
    let replay: () -> Void
    var practice: (() -> Void)? = nil
    @State private var expanded = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if expanded {
                Color.black.opacity(item.isShort ? 0.94 : 0.86).ignoresSafeArea()
                GeometryReader { geometry in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 12) {
                                Text("続けて学ぶ").font(.caption).foregroundStyle(.white.opacity(0.8))
                                Spacer()
                                Button { expanded = false } label: {
                                    Image(systemName: "xmark").frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("動画の候補を閉じる")
                                .accessibilityIdentifier("videos.hideEndSuggestions")
                            }
                            if let practice {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(item.topicTitle + "の確認問題").font(.headline)
                                    Button(action: practice) {
                                        HStack {
                                            Label("確認問題を\(LearningVideoPracticeQuestions.questionCount(for: item.topicID))問解く", systemImage: "checklist")
                                            Spacer(minLength: 8)
                                            Image(systemName: "chevron.right")
                                        }
                                        .fontWeight(.semibold)
                                        .padding(16)
                                        .frame(minHeight: 52)
                                        .background(Color(red: 0.07, green: 0.42, blue: 0.35),
                                                    in: RoundedRectangle(cornerRadius: 14))
                                    }
                                    .accessibilityIdentifier("videos.startPractice")
                                }
                            }
                            if !suggestions.isEmpty {
                                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                                    ForEach(suggestions) { suggestion in candidate(suggestion) }
                                }
                            }
                            HStack(spacing: 12) {
                                Button(action: replay) {
                                    Label("もう一度見る", systemImage: "arrow.counterclockwise")
                                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                }
                                .accessibilityIdentifier("videos.replayEnded")
                                Spacer(minLength: 0)
                                Text("視聴済み").font(.caption).foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 56)
                        .padding(.bottom, 20)
                        .frame(maxWidth: 680)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                }
                .accessibilityIdentifier("videos.endSuggestions")
            } else {
                Button { expanded = true } label: {
                    Label("次の動画・おすすめ", systemImage: "rectangle.stack")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(.black.opacity(0.82), in: Capsule())
                }
                .accessibilityIdentifier("videos.showEndSuggestions")
                .padding(20)
            }
        }
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .onChange(of: item.id) { _ in expanded = true }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0), spacing: 16),
              count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    private func candidate(_ suggestion: LearningVideoEndSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(suggestion.heading).font(.subheadline.weight(.semibold))
            Button {
                select(suggestion.item, suggestion.heading == "次の動画" ? "end_next" : "end_recommendation")
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    thumbnail(suggestion.item)
                    Text(suggestion.item.title).font(.subheadline.weight(.semibold))
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Text(suggestion.completed ? "視聴済み" : "未視聴")
                        .font(.caption).foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("videos.endSuggestion." + suggestion.id)
            .accessibilityLabel(suggestion.heading + " " + suggestion.item.title + " " + suggestion.item.clip.durationLabel)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func thumbnail(_ item: LearningVideoItem) -> some View {
        ZStack {
            Color(white: 0.12)
            if let image = UIImage(named: "LearningVideoThumbnail_" + String(item.id.dropLast(4)).replacingOccurrences(of: "_r20261211", with: "")) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "play.rectangle").font(.largeTitle).foregroundStyle(.white.opacity(0.8))
            }
        }
        .aspectRatio(item.isShort ? 9 / 16 : 16 / 9, contentMode: .fit)
        .overlay(alignment: .bottomTrailing) {
            Text(item.clip.durationLabel).font(.caption2.monospacedDigit().weight(.medium))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
                .padding(5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

#if DEBUG
/// Opt-in UI tests use an injected local clip and isolated progress/analytics. This does
/// not grant access to any protected media or run outside the preview route.
enum LearningVideoEndQAFixture {
    static var enabled: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-LearningVideoPreview") && arguments.contains("-VideoEndQA")
    }

    static func videoURL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learning-video-end-qa.mp4")
        guard FileManager.default.fileExists(atPath: url.path) else { throw LearningVideoError.unavailable }
        return url
    }
}
#endif
