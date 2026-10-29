#if DEBUG
import SwiftUI

struct DebugQuestionNavigation: View {
    /// App Storeのプレビュー動画を撮るときは、開発者用の操作を画面に出さない。
    static var isHiddenForRecording: Bool {
        ProcessInfo.processInfo.arguments.contains("-AppPreviewRecording")
    }


    let questionIndex: Int
    let questionCount: Int
    let isEnabled: Bool
    let onMove: (Int) -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button {
                onMove(-1)
            } label: {
                Label("前へ", systemImage: "chevron.left")
                    .frame(minHeight: 44)
            }
            .disabled(!isEnabled || questionIndex <= 0)
            .accessibilityLabel("前の問題へ")
            .accessibilityIdentifier("quiz.debug.previousQuestion")

            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text("開発者モード")
                    .font(.caption2)
                Text("\(questionIndex + 1) / \(questionCount)")
                    .font(.subheadline.monospacedDigit())
            }
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)

            Button {
                onMove(1)
            } label: {
                HStack(spacing: 6) {
                    Text("次へ")
                    Image(systemName: "chevron.right")
                }
                .frame(minHeight: 44)
            }
            .disabled(!isEnabled || questionIndex + 1 >= questionCount)
            .accessibilityLabel("次の問題へ")
            .accessibilityIdentifier("quiz.debug.nextQuestion")
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.borderless)
        .padding(.horizontal, 20)
        .background(.regularMaterial)
    }
}
#endif
