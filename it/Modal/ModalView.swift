//
//  ModalView.swift
//  it
//
//  Created by hashimo ryoya on 2023/10/04.
//  Updated with modern design
//

import SwiftUI

struct ModalView: View {
    @Binding var isSoundOn: Bool
    @Binding var isPresented: Bool
    @Binding var isPresenting: Bool
    @ObservedObject var audioManager: AudioManager
    @ObservedObject var authManager = AuthManager.shared
    @Binding var showHomeModal: Bool
    @Binding var tutorialNum: Int
    @State private var isDaily: Bool = false
    var pauseTimer: () -> Void
    var resumeTimer: () -> Void
    @Binding var userFlag: Int
    var exitTitle = "ホームに戻る"
    var exitIcon = "house.fill"
    var onExit: (() -> Void)? = nil
    var onHelp: (() -> Void)? = nil
    var allowsExit = true
    var isPauseMenu = true
    var usesPracticeMenuStyle = false
    @Environment(\.presentationMode) var presentationMode
    
    // アニメーション用
    @State private var showContent = false
    @State private var buttonScale: [Bool] = [false, false, false]
    
    var body: some View {
        ZStack {
            // 背景オーバーレイ
            (usesPracticeMenuStyle ? ModalDesignTokens.backgroundOverlay : Color.black.opacity(0.5))
                .ignoresSafeArea()
                .onTapGesture {
                    dismissModal()
                }
            
            Group {
                if usesPracticeMenuStyle { practiceMenu }
                else { pauseMenu }
            }
            .scaleEffect(showContent ? 1 : 0.9)
            .opacity(showContent ? 1 : 0)
        }
        .onAppear {
            pauseTimer()
            if userFlag == 0 {
                isSoundOn = true
            } else {
                isSoundOn = false
            }
            
            // アニメーション開始
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                showContent = true
            }
            
            // ボタンの順次アニメーション
            if !usesPracticeMenuStyle {
                for i in 0..<3 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + Double(i) * 0.1) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            buttonScale[i] = true
                        }
                    }
                }
            }
        }
    }

    private var pauseMenu: some View {
        VStack(spacing: 0) {
            // ヘッダー
            ZStack {
                // グラデーション背景
                LinearGradient(
                    colors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                VStack(spacing: 8) {
                    Image(systemName: isPauseMenu ? "pause.circle.fill" : "gearshape.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)

                    Text(isPauseMenu ? "一時停止" : "設定")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .padding(.vertical, 24)
            }
            .frame(height: 120)

            // メニューボタン
            VStack(spacing: 12) {
                // ホームに戻るボタン
                if allowsExit {
                    MenuButton(
                        icon: "house.fill",
                        title: exitTitle,
                        iconColor: Color(hex: "FF6B6B"),
                        action: exit
                    )
                    .scaleEffect(buttonScale[0] ? 1 : 0.8)
                    .opacity(buttonScale[0] ? 1 : 0)
                }

                // 解説画面表示/非表示ボタン
                MenuButton(
                    icon: isSoundOn ? "eye.slash.fill" : "eye.fill",
                    title: isSoundOn ? "解説画面を非表示" : "解説画面を表示",
                    iconColor: Color(hex: "4ECDC4"),
                    action: toggleExplanation
                )
                .scaleEffect(buttonScale[1] ? 1 : 0.8)
                .opacity(buttonScale[1] ? 1 : 0)

                // ヘルプボタン
                MenuButton(
                    icon: "questionmark.circle.fill",
                    title: "ヘルプを表示",
                    iconColor: Color(hex: "FFE66D"),
                    action: openHelp
                )
                .scaleEffect(buttonScale[2] ? 1 : 0.8)
                .opacity(buttonScale[2] ? 1 : 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)

            // クイズに戻るボタン
            Button(action: dismissModal) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("クイズに戻る")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(12)
                .shadow(color: Color(hex: "667eea").opacity(0.4), radius: 8, y: 4)
            }
            .buttonStyle(ScaleButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Color.white)
        .cornerRadius(24)
        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
        .padding(.horizontal, 32)
    }

    private var practiceMenu: some View {
        VStack(spacing: 0) {
            HStack {
                Text("メニュー").font(.system(size: 20, weight: .bold))
                Spacer()
                Button(action: dismissModal) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Color(.systemGray5), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("クイズに戻る")
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 14)

            Divider().padding(.horizontal, 16)

            VStack(spacing: 12) {
                if allowsExit {
                    MenuButton(icon: exitIcon, title: exitTitle, iconColor: .blue,
                               usesPracticeStyle: true, action: exit)
                }
                MenuButton(
                    icon: isSoundOn ? "eye.slash.fill" : "eye.fill",
                    title: isSoundOn ? "解説画面を非表示" : "解説画面を表示",
                    iconColor: .purple, usesPracticeStyle: true, toggleState: !isSoundOn, action: toggleExplanation
                )
                MenuButton(icon: "questionmark.circle.fill", title: "ヘルプ", iconColor: .orange,
                           usesPracticeStyle: true, action: openHelp)
            }
            .padding(20)
        }
        .frame(maxWidth: 320)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
        .padding(.horizontal, 20)
    }

    private func exit() {
        generateHapticFeedback()
        if let onExit { onExit() }
        else { isPresenting = false }
        audioManager.playReturnSound()
    }

    private func toggleExplanation() {
        generateHapticFeedback()
        isSoundOn.toggle()
        audioManager.playSound()
        userFlag = isSoundOn ? 0 : 1
        authManager.userFlag = userFlag
        if let userID = authManager.currentUserId {
            authManager.updateUserFlag(userId: userID, userFlag: userFlag)
        }
    }

    private func openHelp() {
        generateHapticFeedback()
        showHomeModal = false
        if let onHelp { onHelp() }
        else {
            tutorialNum = 4
            authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 4) { _ in }
        }
        audioManager.playSound()
    }
    
    private func dismissModal() {
        generateHapticFeedback()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            showContent = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            isPresented = false
            resumeTimer()
            audioManager.playCancelSound()
        }
    }
}

// MARK: - メニューボタンコンポーネント
struct MenuButton: View {
    let icon: String
    let title: String
    let iconColor: Color
    var usesPracticeStyle = false
    var toggleState: Bool? = nil
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                // アイコン背景
                ZStack {
                    RoundedRectangle(cornerRadius: usesPracticeStyle ? 12 : 22)
                        .fill(iconColor.opacity(0.15))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(iconColor)
                }
                
                Text(title)
                    .font(usesPracticeStyle ? .system(size: 13, weight: .medium)
                          : .system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(usesPracticeStyle ? .primary : Color(hex: "2D3436"))
                
                Spacer()
                
                if let toggleState {
                    Toggle("", isOn: .constant(toggleState))
                        .labelsHidden()
                        .scaleEffect(0.8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(usesPracticeStyle ? Color(.systemGray3) : Color(hex: "B2BEC3"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, usesPracticeStyle ? 12 : 14)
            .background(
                RoundedRectangle(cornerRadius: usesPracticeStyle ? 16 : 14)
                    .fill(usesPracticeStyle ? Color(.systemGray6) : Color(hex: "F8F9FA"))
                    .shadow(color: .black.opacity(usesPracticeStyle ? 0 : 0.04), radius: 4, y: 2)
            )
        }
        .buttonStyle(ScaleButtonStyle())
        .accessibilityValue(toggleState.map { $0 ? "非表示" : "表示" } ?? "")
    }
}

// MARK: - Preview
#Preview {
    ModalView(
        isSoundOn: .constant(true),
        isPresented: .constant(true),
        isPresenting: .constant(true),
        audioManager: AudioManager.shared,
        showHomeModal: .constant(false),
        tutorialNum: .constant(0),
        pauseTimer: {},
        resumeTimer: {},
        userFlag: .constant(0)
    )
}
