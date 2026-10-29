//
//  ReviewView.swift
//  osimono
//
//  Created by Apple on 2025/07/08.
//

import SwiftUI
import StoreKit
import FirebaseAnalytics

/// レビュー依頼の記録はStoreKitの呼び出し時に行う。表示・投稿の有無は取得できない。
@MainActor
final class ReviewRequestManager {
    static let shared = ReviewRequestManager()
    private let policy = AppReviewPolicy()

    private init() {}

    func recordAppUse(now: Date = Date()) {
        policy.recordAppUse(now: now)
    }

    func recordQuizCompletion(source: ReviewPromptSource, correctCount: Int,
                              questionCount: Int, didCompleteGoal: Bool) -> Bool {
        policy.recordQuizCompletion(source: source, correctCount: correctCount,
                                    questionCount: questionCount, didCompleteGoal: didCompleteGoal)
    }

    func claimReviewRequest(source: ReviewPromptSource, now: Date = Date()) -> Bool {
        // 待機中に別の結果画面から依頼された場合も、直前に再判定する。
        guard policy.isEligible(now: now),
              LaunchPromptGate.shared.claim(),
              policy.markReviewRequested(now: now) else { return false }

        Analytics.logEvent("review_prompt_requested", parameters: [
            "source": source.rawValue,
            "app_version": policy.currentVersion,
            "completed_quiz_count": policy.completedQuizCount,
            "days_since_first_use": policy.daysSinceFirstUse(at: now)
        ])
        return true
    }
}

/// 画面遷移・バックグラウンド移行・他のモーダル表示で待機をキャンセルする。
private struct AchievementReviewRequestModifier: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @Binding var isEligible: Bool
    let canPresent: Bool
    let source: ReviewPromptSource

    private var isReady: Bool {
        isEligible && canPresent && scenePhase == .active
    }

    func body(content: Content) -> some View {
        content.task(id: isReady) { @MainActor in
            guard isReady else { return }
            do {
                try await Task.sleep(nanoseconds: 2_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, isReady else { return }
            isEligible = false
            if ReviewRequestManager.shared.claimReviewRequest(source: source) {
                requestReview()
            }
        }
    }
}

extension View {
    func achievementReviewRequest(isEligible: Binding<Bool>, canPresent: Bool,
                                  source: ReviewPromptSource) -> some View {
        modifier(AchievementReviewRequestModifier(isEligible: isEligible,
                                                  canPresent: canPresent, source: source))
    }
}

struct ReviewView: View {
    @ObservedObject var authManager = AuthManager.shared
    @Binding var isPresented: Bool
    @Binding var helpFlag: Bool
    @State var toggle = false
    @State private var text: String = ""
    @State private var showAlert = false
    @State private var activeAlert: ActiveAlert?
    @State private var animateIn = false
    
    enum ActiveAlert: Identifiable {
        case satisfied, dissatisfied
        
        var id: Int {
            hashValue
        }
    }
    
    var body: some View {
        ZStack {
            // 背景のブラー効果
            Color.black.opacity(0.3)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    closeModal()
                }
            
            VStack(spacing: 0) {
                // ヘッダー部分
                VStack(spacing: 16) {
                    // アイコン
                    ZStack {
                        Circle()
                            .fill(LinearGradient(
                                gradient: Gradient(colors: [Color.blue.opacity(0.8), Color.purple.opacity(0.8)]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .frame(width: 70, height: 70)
                        
                        Image(systemName: "heart.fill")
                            .font(.title2)
                            .foregroundColor(.white)
                    }
                    .scaleEffect(animateIn ? 1.0 : 0.8)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: animateIn)
                    
                    // タイトル
                    Text("フィードバックをお聞かせください")
                        .font(.system(size: isSmallDevice() ? 20 : 22, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                        .opacity(animateIn ? 1.0 : 0.0)
                        .animation(.easeInOut(duration: 0.5).delay(0.2), value: animateIn)
                    
                    Text("あなたの体験を教えてください")
                        .font(.system(size: isSmallDevice() ? 14 : 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .opacity(animateIn ? 1.0 : 0.0)
                        .animation(.easeInOut(duration: 0.5).delay(0.3), value: animateIn)
                }
                .padding(.top, 30)
                .padding(.horizontal, 20)
                
                // 選択肢ボタン
                VStack(spacing: 20) {
                    // 満足ボタン
                    Button(action: {
                        generateHapticFeedback()
                        optOutIfRequested()
                        activeAlert = .satisfied
                    }) {
                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(Color.green.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: "face.smiling")
                                    .font(.title2)
                                    .foregroundColor(.green)
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("満足")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("アプリの使い心地が良い")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.gray)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .scaleEffect(animateIn ? 1.0 : 0.9)
                    .opacity(animateIn ? 1.0 : 0.0)
                    .animation(.easeInOut(duration: 0.4).delay(0.4), value: animateIn)
                    
                    // 不満ボタン
                    Button(action: {
                        generateHapticFeedback()
                        optOutIfRequested()
                        activeAlert = .dissatisfied
                    }) {
                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(Color.orange.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: "face.dashed")
                                    .font(.title2)
                                    .foregroundColor(.orange)
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("不満")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("改善してほしい点がある")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.gray)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .scaleEffect(animateIn ? 1.0 : 0.9)
                    .opacity(animateIn ? 1.0 : 0.0)
                    .animation(.easeInOut(duration: 0.4).delay(0.5), value: animateIn)
                }
                .padding(.top, 30)
                .padding(.horizontal, 20)
                
                // トグル設定
                VStack(spacing: 12) {
                    Divider()
                        .padding(.horizontal, 20)
                    
                    HStack {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                        
                        Text("今後は表示しない")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Toggle("", isOn: $toggle)
                            .toggleStyle(SwitchToggleStyle(tint: .blue))
                            .scaleEffect(0.9)
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.top, 20)
                .padding(.bottom, 30)
                .opacity(animateIn ? 1.0 : 0.0)
                .animation(.easeInOut(duration: 0.4).delay(0.6), value: animateIn)
            }
            .frame(width: isSmallDevice() ? 340 : 380)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(.systemGray6))
                    .shadow(color: .black.opacity(0.1), radius: 20, x: 0, y: 10)
            )
            .scaleEffect(animateIn ? 1.0 : 0.9)
            .opacity(animateIn ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: animateIn)
            
            // 閉じるボタン
            VStack {
                HStack {
                    Spacer()
                    Button(action: closeModal) {
                        ZStack {
                            Circle()
                                .fill(Color.black.opacity(0.1))
                                .frame(width: 36, height: 36)
                            
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                        }
                    }
                    .offset(x: -10, y: 10)
                }
                Spacer()
            }
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .satisfied:
                return Alert(
                    title: Text("ありがとうございます！！"),
                    message: Text("いただいた回答を今後のサービス改善に活用します🙇‍♂️"),
                    dismissButton: .default(Text("OK")) {
                        isPresented = false
                    }
                )
            case .dissatisfied:
                return Alert(
                    title: Text("回答ありがとうございます！"),
                    message: Text("サービス向上のためご意見お聞かせください🙇‍♂️"),
                    dismissButton: .default(Text("OK")) {
                        helpFlag = true
                        isPresented = false
                    }
                )
            }
        }
        .onAppear {
            withAnimation {
                animateIn = true
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                // print(store.productList)
            }
        }
    }
    
    private func closeModal() {
        generateHapticFeedback()
        optOutIfRequested()
        
        withAnimation(.easeInOut(duration: 0.3)) {
            animateIn = false
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isPresented = false
        }
    }

    private func optOutIfRequested() {
        guard toggle else { return }
        authManager.optOutOfCurrentFeedbackPrompts()
    }
    
    func isSmallDevice() -> Bool {
        return UIScreen.main.bounds.width < 390
    }
}

#Preview {
    ReviewView(isPresented: .constant(true), helpFlag: .constant(true))
}
