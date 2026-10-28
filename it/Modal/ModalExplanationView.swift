//
//  ModalExplanationView.swift
//  moneyQuiz
//
//  Created by hashimo ryoya on 2023/12/11.
//

import SwiftUI
import Firebase

struct ModalExplanationView: View {
        @Binding var isPresented: Bool
        @Binding var selectedAnswerIndex: Int?
        @ObservedObject var authManager = AuthManager.shared
        @State private var isContentView: Bool = false
        @State private var isDaily: Bool = false
    @Binding var showAlert: Bool
    @ObservedObject var audioManager:AudioManager
        var question: String
        var userAnswer: String
        var correctAnswer: String
        var explanation: String
        @Binding var currentQuizIndex: Int
        @Binding var userFlag: Int
        var pauseTimer: () -> Void
        var startTimer: () -> Void
        var reviewQuestionCount: Int? = nil
        var allowsHidingExplanation = true
        var continueTitle = "次の問題へ"
        var onContinue: (() -> Void)? = nil
        var onHideExplanation: (() -> Void)? = nil
        /// 渡すと「正解/不正解」の横にブックマークボタンを出す。
        var bookmarkQuestion: QuizQuestion? = nil
        @ObservedObject private var bookmarkStore = QuestionBookmarkStore.shared
        
        var body: some View {
            ZStack {
                    VStack(spacing: 15) {
                        if allowsHidingExplanation {
                            HStack{
                              Spacer()
                              VStack{
                                  
                                  Button(action: {
                        generateHapticFeedback()
                                      if let onHideExplanation {
                                          userFlag = 1
                                          authManager.userFlag = 1
                                          if let userId = authManager.currentUserId {
                                              authManager.updateUserFlag(userId: userId, userFlag: 1)
                                          }
                                          audioManager.playCancelSound()
                                          onHideExplanation()
                                          return
                                      }
                                      currentQuizIndex += 1
                                      selectedAnswerIndex = nil
                                      startTimer()
                                      audioManager.playCancelSound()
                                      userFlag = 1
                                      authManager.userFlag = 1
                                      if let userId = authManager.currentUserId {
                                          authManager.updateUserFlag(userId: userId, userFlag: 1)
                                      }
                                      showAlert = true
                                      isPresented = false
                                  }) {
                                      HStack{
                                          Image(systemName: "eye.slash")
                                              .foregroundColor(.black)
                                          Text("解説画面を非表示にする")
                                              .foregroundColor(.black)
                                      }
                                  }
                              }
                              .padding(15)
                              .background(Color.white)
                              .cornerRadius(20)
                              .shadow(radius: 10)
                              .padding(.trailing,15)
      //                        .padding(5)
                          }
                        }
                      VStack{
                        if let reviewQuestionCount {
                            ReviewQuestionProgressView(
                                questionIndex: currentQuizIndex,
                                questionCount: reviewQuestionCount
                            )
                        }
                        HStack{
                            if userAnswer == correctAnswer {
                                Circle()
                                    .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                                    .opacity(0.7)
                                    .foregroundColor(.red)
                                    .frame(width: 25)
                                Text("正解")
                                    .font(.system(size:26))
                                    .foregroundColor(Color("fontGray"))
                            } else {
                                Image(systemName: "xmark")
                                    .resizable()
                                    .opacity(0.7)
                                    .foregroundColor(.blue)
                                    .frame(width: 25,height:25)
                                Text("不正解")
                                    .font(.system(size:26))
                                    .foregroundColor(Color("fontGray"))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .trailing) {
                            if let bookmarkQuestion {
                                bookmarkButton(for: bookmarkQuestion)
                            }
                        }
                        ScrollView {
                          VStack(spacing: 10) {
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("問題内容")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text(question)
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        Spacer()
                            .frame(height:10)
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("あなたの回答")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text("\(userAnswer)")
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("正解")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text("\(correctAnswer)")
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("解説")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                                Text("\(explanation)")
                                    .foregroundColor(Color("fontGray"))
                                    .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                          }
                        }
                        
                        HStack{
                            Spacer()
                            Button(action: { 
                        generateHapticFeedback()
                                if let onContinue {
                                    audioManager.playCancelSound()
                                    onContinue()
                                    return
                                }
                                currentQuizIndex += 1
                                isPresented = false
                                selectedAnswerIndex = nil
                                startTimer()
                                audioManager.playCancelSound()
                            }) {
                                HStack{
                                    Text(continueTitle)
                                    
                                }
                                .padding()
                                .foregroundColor(.black)
                                .background(Color.white)
                                .cornerRadius(8)
                                .shadow(radius: 5)
                            }
                            .accessibilityIdentifier("quiz.explanation.continue")
                        }
                        //                    NavigationLink("", destination: QuizManagerView(isPresenting: .constant(false)).navigationBarBackButtonHidden(true), isActive: $isContentView)
                        
                        //                    Button(action: { 
//                        generateHapticFeedback()
                        //                        authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 3) { success in
                        //                        }
                        //                    }) {
                        //                        HStack {
                        //                            Image(systemName: "questionmark.circle")
                        //                            Text("　ヘルプ　　")
                        //                        }
                        //                            .padding(20)
                        //                            .foregroundColor(.black)
                        //                            .background(Color.white)
                        //                            .cornerRadius(8)
                        //                            .shadow(radius: 1)
                        //                    }
                    }
                    .padding(20)
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(radius: 10)
                    .padding()
                    //                .overlay(
                    //                    // 「×」ボタンを右上に配置
                    //                    Button(action: { 
//                        generateHapticFeedback()
                    //                        isPresented = false
                    //                    }) {
                    //                        Image(systemName: "xmark.circle.fill")
                    //                            .resizable()
                    //                            .frame(width: 50, height: 50)
                    //                            .foregroundColor(.gray)
                    //                            .background(.white)
                    //                            .cornerRadius(30)
                    //                            .padding()
                    //                    }
                    //                    .offset(x: 35, y: -35), // この値を調整してボタンを正しい位置に移動させます
                    //                    alignment: .topTrailing // 枠の右上を基準に位置を調整します
                    //                )
                    }
                                    .padding()
            }
            .onAppear {
                pauseTimer()  // モーダルが表示されたときにタイマーを一時停止
                bookmarkStore.reloadIfUserChanged()
            }
        }

        private func bookmarkButton(for question: QuizQuestion) -> some View {
            let isBookmarked = bookmarkStore.isBookmarked(question)
            return Button(action: {
                generateHapticFeedback()
                bookmarkStore.toggle(question)
            }) {
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(isBookmarked ? .orange : Color("fontGray"))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isBookmarked ? "ブックマークを外す" : "ブックマークする")
            .accessibilityIdentifier("quiz.explanation.bookmark")
        }
    }

//#Preview {
////    func pauseTimer() {
////        timer?.invalidate()
////    }
//
//    ModalExplanationView(isPresented: .constant(false), selectedAnswerIndex: .constant(0), question: "ああああああああああああああああああああああああああああああああああああああああああああ", userAnswer: "ああああああああああああああああああああああああああああああああああああああああああああ", correctAnswer: "ああああああああああああああああああああああああああああああああああああああああああああ", explanation: "ああああああああああああああああああああああああああああああああああああああああああああ", currentQuizIndex: .constant(0))
//}
